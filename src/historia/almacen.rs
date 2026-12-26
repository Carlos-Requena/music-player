//! Almacenamiento de la historia (S-A, [ADR-27](../../docs/decisions/ADR-27-historia-local-con-diario-y-sqlite.md)).
//!
//! En `<datos>/musicplayer/historia/`:
//!
//! - **Diarios de solo añadir**, uno por equipo y mes de escritura:
//!   `diario-<equipo>-AAAA-MM.jsonl`. Cada línea es un registro (`"t":"escucha"`, `"borrar"` o
//!   `"nota"`). Nunca se reescriben: son los datos del propietario, legibles y exportables, y se
//!   pueden compartir entre equipos con una carpeta sincronizada (cada equipo escribe el suyo).
//! - **Índice SQLite** `historia.sqlite`, derivado: escuchas fusionadas, obras, pistas, agregados
//!   por día, recopilaciones hechas, notas y cursores de sincronización. Se puede borrar y
//!   reconstruir siempre desde los diarios (`reconstruir`). Poca RAM: 1 MB de caché de páginas,
//!   sin `mmap`.
//!
//! Solo lo usa el hilo de la historia (`mod.rs`): la conexión no sale de él.

use std::{
    collections::{BTreeSet, HashMap, HashSet},
    fs::{self, File, OpenOptions},
    io::{self, BufRead, BufReader, Read, Seek, SeekFrom, Write},
    path::{Path, PathBuf},
};

use rusqlite::{params, Connection, OptionalExtension, Row};
use serde::{Deserialize, Serialize};

use super::{
    fusion::{self, Escucha, Precision},
    tiempo::{self, Fecha},
};

pub type Result<T> = std::result::Result<T, String>;

fn sql(error: rusqlite::Error) -> String {
    format!("historia (SQLite): {error}")
}

/// Una línea del diario.
#[derive(Debug, Serialize, Deserialize)]
#[serde(tag = "t", rename_all = "lowercase")]
pub enum Registro {
    Escucha(Box<Escucha>),
    /// Escuchas quitadas por el usuario (sus `uid` crudos): no vuelven al reimportar.
    Borrar { uids: Vec<String> },
    /// Nota personal de un mes o un día (`clave`: `AAAA-MM` o `AAAA-MM-DD`).
    Nota { clave: String, texto: String, ts: i64 },
    /// Lo que le falta a una canción importada (Takeout no trae carátula, álbum ni duración).
    Pista(Ficha),
}

/// Carátula, álbum y duración de una canción.
#[derive(Clone, Debug, Default, Serialize, Deserialize)]
pub struct Ficha {
    pub video_id: String,
    #[serde(default)]
    pub album: String,
    #[serde(default)]
    pub thumb: String,
    #[serde(default)]
    pub duracion: f64,
}

/// Este equipo: identificador para su diario y tipo (`mac`, `linux`, `windows`).
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct Equipo {
    pub id: String,
    pub tipo: String,
}

pub fn tipo_de_equipo() -> &'static str {
    if cfg!(target_os = "macos") {
        "mac"
    } else if cfg!(windows) {
        "windows"
    } else {
        "linux"
    }
}

/// Etiqueta e icono (clave de `Icon.qml`) de un dispositivo.
pub fn dispositivo_etiqueta(dispositivo: &str) -> (&'static str, &'static str) {
    match dispositivo {
        "mac" => ("Mac", "laptop"),
        "linux" => ("Linux", "laptop"),
        "windows" => ("Windows", "laptop"),
        "movil" => ("Móvil", "phone"),
        _ => ("Otro", "clock"),
    }
}

impl Equipo {
    pub fn cargar(dir: &Path) -> Self {
        let ruta = dir.join("equipo.json");
        if let Some(equipo) = fs::read_to_string(&ruta).ok().and_then(|texto| serde_json::from_str(&texto).ok()) {
            return equipo;
        }
        // Un identificador corto y estable para el nombre del diario.
        let semilla = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_or(0, |d| d.as_nanos())
            ^ (std::process::id() as u128) << 64;
        let id = format!("{}-{:06x}", tipo_de_equipo(), (semilla ^ (semilla >> 37)) as u32 & 0xff_ffff);
        let equipo = Self { id, tipo: tipo_de_equipo().to_owned() };
        if let Ok(texto) = serde_json::to_string_pretty(&equipo) {
            if let Err(error) = fs::write(&ruta, texto) {
                eprintln!("historia: guardar en {}: {error}", ruta.display());
            }
        }
        equipo
    }
}

/// Resultado de indexar un lote.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Importacion {
    /// Escuchas nuevas en el índice.
    pub nuevas: usize,
    /// Crudas unidas a una escucha que ya estaba (otra fuente de la misma escucha).
    pub fusionadas: usize,
    /// Crudas que ya estaban (mismo `uid`): no cambian nada.
    pub repetidas: usize,
}

/// Resultado de sincronizar diarios con una carpeta compartida (Google Drive, iCloud, OneDrive,
/// Syncthing).
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct SyncCarpeta {
    /// Hay carpeta compartida configurada.
    pub configurada: bool,
    /// La carpeta existe y es accesible en este momento.
    pub disponible: bool,
    /// Diarios de este equipo subidos o extendidos en la carpeta compartida.
    pub subidos: usize,
    /// Escuchas nuevas traídas de otros equipos.
    pub nuevas: usize,
    /// Escuchas traídas que enriquecieron una escucha ya conocida (p. ej. de YouTube Music).
    pub fusionadas: usize,
    /// Borrados de otros equipos aplicados en este índice.
    pub borradas: usize,
    /// Notas mensuales o diarias aplicadas desde otros equipos.
    pub notas: usize,
    /// Identificadores de equipo presentes en la carpeta compartida.
    pub equipos: Vec<String>,
}

pub struct Almacen {
    pub conn: Connection,
    dir: PathBuf,
    carpeta_compartida: Option<PathBuf>,
    pub equipo: Equipo,
    /// Fechas locales cuyos agregados hay que rehacer al cerrar el lote.
    tocadas: BTreeSet<String>,
}

const ESQUEMA: &str = "
CREATE TABLE IF NOT EXISTS obras (
    id INTEGER PRIMARY KEY, clave TEXT UNIQUE NOT NULL, titulo TEXT, artista TEXT, artista_n TEXT);
CREATE TABLE IF NOT EXISTS pistas (
    video_id TEXT PRIMARY KEY, obra_id INTEGER, titulo TEXT, artista TEXT, album TEXT, thumb TEXT, duracion REAL);
CREATE TABLE IF NOT EXISTS escuchas (
    id INTEGER PRIMARY KEY, inicio INTEGER NOT NULL, inicio_min INTEGER, inicio_max INTEGER, desfase INTEGER,
    precision INTEGER, fuentes INTEGER, fuente_hora INTEGER, fuente_nombre INTEGER, fuente_video INTEGER,
    obra_id INTEGER, video_id TEXT, titulo TEXT, artista TEXT, artista_n TEXT, album TEXT, thumb TEXT,
    duracion REAL, segundos INTEGER, segundos_ef INTEGER, completada INTEGER, saltada INTEGER,
    dispositivo TEXT, contexto TEXT, contexto_id TEXT, feedback_token TEXT, de_esta_app INTEGER,
    fecha TEXT, mes TEXT, hora INTEGER, dow INTEGER);
CREATE INDEX IF NOT EXISTS escuchas_inicio ON escuchas(inicio);
CREATE INDEX IF NOT EXISTS escuchas_fecha ON escuchas(fecha);
CREATE INDEX IF NOT EXISTS escuchas_mes ON escuchas(mes);
CREATE INDEX IF NOT EXISTS escuchas_obra ON escuchas(obra_id, inicio);
CREATE INDEX IF NOT EXISTS escuchas_artista ON escuchas(artista_n, inicio);
CREATE INDEX IF NOT EXISTS escuchas_video ON escuchas(video_id, inicio);
CREATE TABLE IF NOT EXISTS crudas (uid TEXT PRIMARY KEY, escucha_id INTEGER);
CREATE INDEX IF NOT EXISTS crudas_escucha ON crudas(escucha_id);
CREATE TABLE IF NOT EXISTS dias (
    fecha TEXT PRIMARY KEY, escuchas INTEGER, segundos INTEGER, obra_top_id INTEGER, thumb_top TEXT,
    color_top TEXT, tiene_movil INTEGER);
CREATE TABLE IF NOT EXISTS resumenes (clave TEXT PRIMARY KEY, json TEXT, calculado INTEGER);
CREATE TABLE IF NOT EXISTS notas (clave TEXT PRIMARY KEY, texto TEXT, actualizado INTEGER);
CREATE TABLE IF NOT EXISTS sync_estado (clave TEXT PRIMARY KEY, valor TEXT);
";

/// Versión de las reglas de fusión con que se hizo el índice (`indice:version`). Súbela cuando un
/// cambio de reglas deba aplicarse también a lo ya indexado (`Almacen::poner_al_dia`).
const VERSION_INDICE: i64 = 2;
const CLAVE_VERSION: &str = "indice:version";

/// Columnas de `escuchas` en el orden de `escucha_de_fila`.
pub const COLUMNAS: &str = "id, inicio, inicio_min, inicio_max, desfase, precision, fuentes, fuente_hora, \
    fuente_nombre, fuente_video, video_id, titulo, artista, album, thumb, duracion, segundos, completada, saltada, \
    dispositivo, contexto, contexto_id, feedback_token, de_esta_app";

pub fn escucha_de_fila(fila: &Row) -> rusqlite::Result<Escucha> {
    Ok(Escucha {
        id: fila.get(0)?,
        inicio: fila.get(1)?,
        inicio_min: fila.get(2)?,
        inicio_max: fila.get(3)?,
        desfase: fila.get(4)?,
        precision: Precision::de_numero(fila.get(5)?),
        fuentes: fila.get::<_, i64>(6)? as u8,
        fuente_hora: fila.get::<_, i64>(7)? as u8,
        fuente_nombre: fila.get::<_, i64>(8)? as u8,
        fuente_video: fila.get::<_, i64>(9)? as u8,
        video_id: fila.get(10)?,
        titulo: fila.get(11)?,
        artista: fila.get(12)?,
        album: fila.get(13)?,
        thumb: fila.get(14)?,
        duracion: fila.get(15)?,
        segundos: fila.get::<_, i64>(16)? as u32,
        completada: fila.get(17)?,
        saltada: fila.get(18)?,
        dispositivo: fila.get(19)?,
        contexto: fila.get(20)?,
        contexto_id: fila.get(21)?,
        feedback_token: fila.get(22)?,
        de_esta_app: fila.get(23)?,
        uid: String::new(),
    })
}

/// Color estable (`#rrggbb`) de una obra o un artista cuando no hay otro: un tono de su clave.
/// La interfaz puede sustituirlo por el de la carátula (`TintProbe`).
pub fn color_de(clave: &str) -> String {
    let hash = clave.bytes().fold(2_166_136_261u32, |h, b| (h ^ b as u32).wrapping_mul(16_777_619));
    let tono = (hash % 360) as f64;
    let (s, l) = (0.55, 0.52);
    let c = (1.0 - (2.0 * l - 1.0f64).abs()) * s;
    let x = c * (1.0 - ((tono / 60.0) % 2.0 - 1.0).abs());
    let m = l - c / 2.0;
    let (r, g, b) = match (tono / 60.0) as u32 {
        0 => (c, x, 0.0),
        1 => (x, c, 0.0),
        2 => (0.0, c, x),
        3 => (0.0, x, c),
        4 => (x, 0.0, c),
        _ => (c, 0.0, x),
    };
    let canal = |v: f64| ((v + m) * 255.0).round() as u8;
    format!("#{:02x}{:02x}{:02x}", canal(r), canal(g), canal(b))
}

impl Almacen {
    /// Abre (o crea) la historia de `dir`.
    pub fn abrir(dir: &Path) -> Result<Self> {
        fs::create_dir_all(dir).map_err(|error| format!("historia: crear {}: {error}", dir.display()))?;
        let conn = Connection::open(dir.join("historia.sqlite")).map_err(sql)?;
        Self::con_conexion(conn, dir)
    }

    fn con_conexion(conn: Connection, dir: &Path) -> Result<Self> {
        conn.execute_batch(
            "PRAGMA cache_size = -1024; PRAGMA journal_mode = WAL; PRAGMA synchronous = NORMAL; \
             PRAGMA mmap_size = 0; PRAGMA temp_store = MEMORY;",
        )
        .map_err(sql)?;
        conn.execute_batch(ESQUEMA).map_err(sql)?;
        Ok(Self {
            conn,
            dir: dir.to_owned(),
            carpeta_compartida: None,
            equipo: Equipo::cargar(dir),
            tocadas: BTreeSet::new(),
        })
    }

    pub fn dir(&self) -> &Path {
        &self.dir
    }

    pub fn carpeta_compartida(&self) -> Option<&Path> {
        self.carpeta_compartida.as_deref()
    }

    /// Configura (o quita, con `None`) la carpeta compartida para sincronizar los `diario-*.jsonl`.
    /// `historia.sqlite` y `equipo.json` permanecen siempre en local (`self.dir`).
    pub fn set_carpeta_compartida(&mut self, carpeta: Option<PathBuf>) {
        self.carpeta_compartida = carpeta.filter(|p| !p.as_os_str().is_empty());
    }

    fn es_misma_carpeta(&self, carpeta: &Path) -> bool {
        match (fs::canonicalize(&self.dir), fs::canonicalize(carpeta)) {
            (Ok(a), Ok(b)) => a == b,
            _ => self.dir == carpeta,
        }
    }

    /// Comprueba si la carpeta compartida existe y se puede leer ahora mismo (p. ej. si Google
    /// Drive ya está montado y online). Nunca crea la carpeta para no sombrear un punto de montaje.
    pub fn carpeta_disponible(&self) -> bool {
        self.carpeta_compartida.as_deref().is_some_and(carpeta_accesible)
    }

    /// Equipos detectados en la carpeta compartida (vacío si no hay carpeta o no está disponible).
    pub fn equipos_en_carpeta(&self) -> Vec<String> {
        let Some(carpeta) = self.carpeta_compartida.as_deref() else { return Vec::new() };
        if !carpeta_accesible(carpeta) {
            return Vec::new();
        }
        equipos_en_dir(carpeta)
    }

    // -----------------------------------------------------------------------------------------
    // Diario y carpeta compartida

    fn ruta_diario(&self) -> PathBuf {
        let mes = tiempo::local(tiempo::ahora(), 0).fecha.clave_mes();
        self.dir.join(format!("diario-{}-{mes}.jsonl", self.equipo.id))
    }

    /// Añade registros al diario local de este equipo (una sola escritura y `fsync`) y, si hay
    /// carpeta compartida disponible, replica el nuevo tramo allí sin fallar ni bloquear local.
    fn anotar(&self, registros: &[Registro]) -> Result<()> {
        if registros.is_empty() {
            return Ok(());
        }
        let mut texto = String::new();
        for registro in registros {
            if let Ok(linea) = serde_json::to_string(registro) {
                texto.push_str(&linea);
                texto.push('\n');
            }
        }
        let ruta = self.ruta_diario();
        let mut archivo = OpenOptions::new()
            .create(true)
            .append(true)
            .open(&ruta)
            .map_err(|error| format!("historia: abrir {}: {error}", ruta.display()))?;
        archivo.write_all(texto.as_bytes()).map_err(|error| format!("historia: guardar en {}: {error}", ruta.display()))?;
        let _ = archivo.sync_data();
        self.intentar_subir_diario(&ruta);
        Ok(())
    }

    /// Sube un diario local concreto a la carpeta compartida (mejor esfuerzo: si Drive está
    /// desconectado o falla la escritura, lo apunta en stderr y se pondrá al día luego).
    fn intentar_subir_diario(&self, ruta_local: &Path) {
        let Some(carpeta) = self.carpeta_compartida.as_deref() else { return };
        if self.es_misma_carpeta(carpeta) || !carpeta_accesible(carpeta) {
            return;
        }
        let Some(nombre) = ruta_local.file_name() else { return };
        let destino = carpeta.join(nombre);
        if let Err(error) = subir_diario_a(ruta_local, &destino) {
            eprintln!("historia: subir {} a {}: {error}", ruta_local.display(), destino.display());
        }
    }

    /// Diarios locales y (si está disponible) de la carpeta compartida, deduplicados por nombre
    /// (gana el archivo más grande) y ordenados por mes y equipo.
    pub fn diarios(&self) -> Vec<PathBuf> {
        let mut por_nombre: HashMap<String, (String, u64, PathBuf)> = HashMap::new();
        let mut recoger = |dir: &Path| {
            for entrada in fs::read_dir(dir).into_iter().flatten().flatten() {
                let nombre = entrada.file_name().to_string_lossy().into_owned();
                let Some((equipo, mes)) = parsear_nombre_diario(&nombre) else { continue };
                let tamano = entrada.metadata().map_or(0, |m| m.len());
                let orden = format!("{mes}-{equipo}");
                let ruta = entrada.path();
                match por_nombre.get(&nombre) {
                    Some((_, actual, _)) if *actual >= tamano => {}
                    _ => {
                        por_nombre.insert(nombre, (orden, tamano, ruta));
                    }
                }
            }
        };
        recoger(&self.dir);
        if let Some(carpeta) = self.carpeta_compartida.as_deref() {
            if !self.es_misma_carpeta(carpeta) && carpeta_accesible(carpeta) {
                recoger(carpeta);
            }
        }
        let mut rutas: Vec<(String, PathBuf)> = por_nombre.into_values().map(|(orden, _, ruta)| (orden, ruta)).collect();
        rutas.sort();
        rutas.into_iter().map(|(_, ruta)| ruta).collect()
    }

    /// Sincronización bidireccional incremental, atómica e idempotente con la carpeta compartida:
    ///
    /// 1. **Subida (local → compartida):** copia o extiende cada `diario-<mi-equipo>-*.jsonl`
    ///    local que sea más grande que el de la carpeta compartida (o no exista aún).
    /// 2. **Bajada (compartida → índice local):** lee solo desde `diario_offset:<nombre>` los
    ///    diarios de otros equipos (y los propios si el compartido es más grande) procesando solo
    ///    líneas completas terminadas en `\n`. Si un archivo no creció (`len <= offset`), no se
    ///    abre (0 ms, 0 % CPU).
    pub fn sincronizar_carpeta(&mut self) -> Result<SyncCarpeta> {
        let Some(carpeta) = self.carpeta_compartida.clone() else {
            return Ok(SyncCarpeta::default());
        };
        if self.es_misma_carpeta(&carpeta) {
            return Ok(SyncCarpeta {
                configurada: true,
                disponible: true,
                equipos: equipos_en_dir(&self.dir),
                ..SyncCarpeta::default()
            });
        }
        if !carpeta_accesible(&carpeta) {
            return Ok(SyncCarpeta { configurada: true, disponible: false, ..SyncCarpeta::default() });
        }
        let mut resumen = SyncCarpeta { configurada: true, disponible: true, ..SyncCarpeta::default() };

        // 1. Subida: diarios de este equipo.
        let prefijo = format!("diario-{}-", self.equipo.id);
        let mut locales: Vec<(String, PathBuf)> = fs::read_dir(&self.dir)
            .into_iter()
            .flatten()
            .flatten()
            .filter_map(|entrada| {
                let nombre = entrada.file_name().to_string_lossy().into_owned();
                if nombre.starts_with(&prefijo) && parsear_nombre_diario(&nombre).is_some() {
                    Some((nombre, entrada.path()))
                } else {
                    None
                }
            })
            .collect();
        locales.sort();
        for (nombre, origen) in locales {
            let destino = carpeta.join(&nombre);
            match subir_diario_a(&origen, &destino) {
                Ok(true) => resumen.subidos += 1,
                Ok(false) => {}
                Err(error) => {
                    eprintln!("historia: subir {} a {}: {error}", origen.display(), destino.display());
                    resumen.disponible = false;
                    return Ok(resumen);
                }
            }
        }

        // 2. Bajada: diarios en la carpeta compartida (otros equipos, o propios más grandes).
        let mut remotos: Vec<(String, String, String, PathBuf, u64)> = Vec::new();
        let mut equipos = BTreeSet::new();
        let Ok(entradas) = fs::read_dir(&carpeta) else {
            resumen.disponible = false;
            return Ok(resumen);
        };
        for entrada in entradas.flatten() {
            let nombre = entrada.file_name().to_string_lossy().into_owned();
            let Some((equipo, mes)) = parsear_nombre_diario(&nombre) else { continue };
            let orden = format!("{mes}-{equipo}");
            let equipo = equipo.to_owned();
            equipos.insert(equipo.clone());
            let tamano = entrada.metadata().map_or(0, |m| m.len());
            remotos.push((orden, nombre, equipo, entrada.path(), tamano));
        }
        remotos.sort();
        resumen.equipos = equipos.into_iter().collect();

        for (_, nombre, equipo, ruta, tamano) in remotos {
            let es_propio = equipo == self.equipo.id;
            if es_propio {
                let tamano_local = fs::metadata(self.dir.join(&nombre)).map_or(0, |m| m.len());
                if tamano <= tamano_local {
                    continue;
                }
            }
            let clave_offset = format!("diario_offset:{nombre}");
            let offset = self.estado_i64(&clave_offset).max(0) as u64;
            if tamano <= offset {
                continue;
            }
            let (registros, nuevo_offset) = match leer_lineas_completas_desde(&ruta, offset) {
                Ok(leido) => leido,
                Err(error) => {
                    eprintln!("historia: leer diario compartido {}: {error}", ruta.display());
                    continue;
                }
            };
            if nuevo_offset == offset {
                continue;
            }
            self.conn.execute_batch("BEGIN").map_err(sql)?;
            let mut fallo: Option<String> = None;
            let mut nuevas_archivo = 0usize;
            let mut fusionadas_archivo = 0usize;
            let mut borradas_archivo = 0usize;
            let mut notas_archivo = 0usize;
            for registro in registros {
                let paso = match registro {
                    Registro::Escucha(escucha) => {
                        if escucha.uid.is_empty() || self.ya_indexada(&escucha.uid).unwrap_or(false) {
                            Ok(())
                        } else {
                            self.indexar(&escucha).map(|(_, fusionada)| {
                                if fusionada {
                                    fusionadas_archivo += 1;
                                } else {
                                    nuevas_archivo += 1;
                                }
                            })
                        }
                    }
                    Registro::Borrar { uids } => self.aplicar_borrado(&uids).map(|n| borradas_archivo += n),
                    Registro::Pista(ficha) => self.aplicar_ficha(&ficha),
                    Registro::Nota { clave, texto, ts } => self.aplicar_nota(&clave, &texto, ts).map(|cambio| {
                        if cambio {
                            notas_archivo += 1;
                        }
                    }),
                };
                if let Err(error) = paso {
                    fallo = Some(error);
                    break;
                }
            }
            if fallo.is_none() {
                if let Err(error) = self.poner_estado(&clave_offset, &nuevo_offset.to_string()) {
                    fallo = Some(error);
                }
            }
            if let Some(error) = fallo {
                self.cerrar_lote(false)?;
                return Err(error);
            }
            self.cerrar_lote(true)?;
            resumen.nuevas += nuevas_archivo;
            resumen.fusionadas += fusionadas_archivo;
            resumen.borradas += borradas_archivo;
            resumen.notas += notas_archivo;
        }
        Ok(resumen)
    }

    // -----------------------------------------------------------------------------------------
    // Indexar

    fn ya_indexada(&self, uid: &str) -> Result<bool> {
        self.conn
            .prepare_cached("SELECT 1 FROM crudas WHERE uid = ?1")
            .and_then(|mut consulta| consulta.exists([uid]))
            .map_err(sql)
    }

    /// Registra una escucha cruda: al diario y al índice. `None` si ya estaba.
    pub fn registrar(&mut self, escucha: Escucha) -> Result<Option<i64>> {
        if escucha.uid.is_empty() || self.ya_indexada(&escucha.uid)? {
            return Ok(None);
        }
        self.anotar(&[Registro::Escucha(Box::new(escucha.clone()))])?;
        self.conn.execute_batch("BEGIN").map_err(sql)?;
        let resultado = self.indexar(&escucha);
        self.cerrar_lote(resultado.is_ok())?;
        resultado.map(|(id, _)| Some(id))
    }

    /// Registra un lote de crudas (una importación o una sincronización): las nuevas van al
    /// diario y todas al índice, en una sola transacción.
    pub fn importar(&mut self, lote: Vec<Escucha>) -> Result<Importacion> {
        let mut resumen = Importacion::default();
        let mut vistas = HashSet::new();
        let mut nuevas = Vec::new();
        for escucha in lote {
            if escucha.uid.is_empty() || !vistas.insert(escucha.uid.clone()) || self.ya_indexada(&escucha.uid)? {
                resumen.repetidas += 1;
                continue;
            }
            nuevas.push(escucha);
        }
        if nuevas.is_empty() {
            return Ok(resumen);
        }
        let registros: Vec<Registro> = nuevas.into_iter().map(|e| Registro::Escucha(Box::new(e))).collect();
        self.anotar(&registros)?;
        self.conn.execute_batch("BEGIN").map_err(sql)?;
        for registro in &registros {
            let Registro::Escucha(escucha) = registro else { continue };
            match self.indexar(escucha) {
                Ok((_, true)) => resumen.fusionadas += 1,
                Ok((_, false)) => resumen.nuevas += 1,
                Err(error) => {
                    self.cerrar_lote(false)?;
                    return Err(error);
                }
            }
        }
        self.cerrar_lote(true)?;
        Ok(resumen)
    }

    /// Termina la transacción y rehace los agregados de los días tocados.
    fn cerrar_lote(&mut self, ok: bool) -> Result<()> {
        if !ok {
            self.tocadas.clear();
            return self.conn.execute_batch("ROLLBACK").map_err(sql);
        }
        let tocadas = std::mem::take(&mut self.tocadas);
        let resultado = tocadas.iter().try_for_each(|fecha| self.rehacer_dia(fecha));
        if let Err(error) = resultado {
            let _ = self.conn.execute_batch("ROLLBACK");
            return Err(error);
        }
        // Las recopilaciones guardadas de esos meses (y las siguientes, que comparan con ellos)
        // se vuelven a calcular al pedirlas.
        if let Some(primera) = tocadas.iter().next() {
            let mes = primera.get(..7).unwrap_or(primera);
            let anio = primera.get(..4).unwrap_or(primera);
            self.conn
                .execute(
                    "DELETE FROM resumenes WHERE (clave LIKE 'mes:%' AND substr(clave, 5) >= ?1) \
                     OR (clave LIKE 'ano:%' AND substr(clave, 5) >= ?2) OR clave = 'hitos'",
                    params![mes, anio],
                )
                .map_err(sql)?;
        }
        self.conn.execute_batch("COMMIT").map_err(sql)
    }

    /// Candidatas a ser la misma escucha que `nueva` (ver `fusion::empareja`).
    fn candidatas(&self, nueva: &Escucha) -> Result<Vec<Escucha>> {
        let margen = nueva.duracion.max(240.0) as i64 + 180;
        let (bajo, alto) = (nueva.inicio_min - margen, nueva.inicio_max + margen);
        let artista = fusion::artista_normal(&nueva.artista);
        let mut vistas = HashSet::new();
        let mut out = Vec::new();
        let mut recoger = |consulta: &str, valores: &[&dyn rusqlite::ToSql]| -> Result<()> {
            let mut consulta = self.conn.prepare_cached(consulta).map_err(sql)?;
            let filas = consulta.query_map(valores, escucha_de_fila).map_err(sql)?;
            for fila in filas {
                let fila = fila.map_err(sql)?;
                if vistas.insert(fila.id) {
                    out.push(fila);
                }
            }
            Ok(())
        };
        let fuentes = nueva.fuentes as i64;
        let ancha = nueva.inicio_max - nueva.inicio_min > 2 * 86_400;
        if !ancha {
            recoger(
                &format!(
                    "SELECT {COLUMNAS} FROM escuchas WHERE inicio BETWEEN ?1 - 172800 AND ?2 + 172800 \
                     AND inicio_min <= ?2 AND inicio_max >= ?1 AND (fuentes & ?3) = 0"
                ),
                &[&bajo, &alto, &fuentes],
            )?;
        }
        // Las de intervalo largo (días, semanas o meses: su centro está a menos de 40 días) se
        // buscan por vídeo y por artista, cada consulta con su índice (`escuchas_video`,
        // `escuchas_artista`). Si la nueva es ancha, valen todas las precisiones.
        let (lejos, precision_minima) = if ancha { (40 * 86_400 + (alto - bajo), 0i64) } else { (40 * 86_400, 2i64) };
        if !nueva.video_id.is_empty() {
            recoger(
                &format!(
                    "SELECT {COLUMNAS} FROM escuchas WHERE video_id = ?3 AND inicio BETWEEN ?1 - ?5 AND ?2 + ?5 \
                     AND precision >= ?6 AND inicio_min <= ?2 AND inicio_max >= ?1 AND (fuentes & ?4) = 0"
                ),
                &[&bajo, &alto, &nueva.video_id, &fuentes, &lejos, &precision_minima],
            )?;
        }
        recoger(
            &format!(
                "SELECT {COLUMNAS} FROM escuchas WHERE artista_n = ?3 AND inicio BETWEEN ?1 - ?5 AND ?2 + ?5 \
                 AND precision >= ?6 AND inicio_min <= ?2 AND inicio_max >= ?1 AND (fuentes & ?4) = 0"
            ),
            &[&bajo, &alto, &artista, &fuentes, &lejos, &precision_minima],
        )?;
        Ok(out)
    }

    /// Apunta la pista de una escucha con `videoId` (o completa lo que le faltaba).
    fn anotar_pista(&self, escucha: &Escucha, obra: i64) -> Result<()> {
        self.conn
            .prepare_cached(
                "INSERT INTO pistas (video_id, obra_id, titulo, artista, album, thumb, duracion) \
                 VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7) ON CONFLICT(video_id) DO UPDATE SET \
                 obra_id = COALESCE(obra_id, excluded.obra_id), titulo = COALESCE(titulo, excluded.titulo), \
                 artista = COALESCE(artista, excluded.artista), \
                 album = CASE WHEN album = '' THEN excluded.album ELSE album END, \
                 thumb = CASE WHEN thumb = '' THEN excluded.thumb ELSE thumb END, \
                 duracion = CASE WHEN duracion <= 0 THEN excluded.duracion ELSE duracion END",
            )
            .and_then(|mut c| {
                c.execute(params![
                    escucha.video_id, obra, escucha.titulo, escucha.artista, escucha.album, escucha.thumb, escucha.duracion
                ])
            })
            .map(|_| ())
            .map_err(sql)
    }

    /// Rellena la carátula, el álbum y la duración que le falten con los de su pista.
    fn completar_con_ficha(&self, escucha: &mut Escucha) -> Result<()> {
        if escucha.video_id.is_empty() || !(escucha.thumb.is_empty() || escucha.album.is_empty() || escucha.duracion <= 0.0) {
            return Ok(());
        }
        let ficha: Option<(String, String, f64)> = self
            .conn
            .prepare_cached("SELECT album, thumb, duracion FROM pistas WHERE video_id = ?1")
            .and_then(|mut c| c.query_row([&escucha.video_id], |f| Ok((f.get(0)?, f.get(1)?, f.get(2)?))).optional())
            .map_err(sql)?;
        let Some((album, thumb, duracion)) = ficha else { return Ok(()) };
        if escucha.album.is_empty() {
            escucha.album = album;
        }
        if escucha.thumb.is_empty() {
            escucha.thumb = thumb;
        }
        if escucha.duracion <= 0.0 {
            escucha.duracion = duracion;
        }
        Ok(())
    }

    /// Canciones sin carátula (hasta `maximo`), las más escuchadas primero, y cuántas hay en total.
    pub fn sin_ficha(&self, maximo: usize) -> Result<(Vec<String>, usize)> {
        let total: i64 = self
            .conn
            .query_row("SELECT COUNT(DISTINCT video_id) FROM escuchas WHERE thumb = '' AND video_id <> ''", [], |f| f.get(0))
            .map_err(sql)?;
        let ids = self
            .conn
            .prepare_cached(
                "SELECT video_id FROM escuchas WHERE thumb = '' AND video_id <> '' \
                 GROUP BY video_id ORDER BY COUNT(*) DESC, video_id LIMIT ?1",
            )
            .and_then(|mut c| c.query_map([maximo as i64], |f| f.get(0))?.collect())
            .map_err(sql)?;
        Ok((ids, total as usize))
    }

    /// Guarda unas fichas en el diario (llegan así a los demás equipos) y completa sus escuchas.
    pub fn completar(&mut self, fichas: Vec<Ficha>) -> Result<()> {
        let registros: Vec<Registro> = fichas.into_iter().map(Registro::Pista).collect();
        self.anotar(&registros)?;
        self.conn.execute_batch("BEGIN").map_err(sql)?;
        for registro in &registros {
            let Registro::Pista(ficha) = registro else { continue };
            if let Err(error) = self.aplicar_ficha(ficha) {
                self.cerrar_lote(false)?;
                return Err(error);
            }
        }
        self.cerrar_lote(true)
    }

    /// Completa una pista y sus escuchas; lo que ya tenían no se toca.
    fn aplicar_ficha(&mut self, ficha: &Ficha) -> Result<()> {
        if ficha.video_id.is_empty() {
            return Ok(());
        }
        // Puede llegar antes que la escucha (en el diario de otro equipo): queda sin obra.
        self.conn
            .prepare_cached(
                "INSERT INTO pistas (video_id, album, thumb, duracion) VALUES (?1, ?2, ?3, ?4) \
                 ON CONFLICT(video_id) DO UPDATE SET \
                 album = CASE WHEN album = '' THEN excluded.album ELSE album END, \
                 thumb = CASE WHEN thumb = '' THEN excluded.thumb ELSE thumb END, \
                 duracion = CASE WHEN duracion <= 0 THEN excluded.duracion ELSE duracion END",
            )
            .and_then(|mut c| c.execute(params![ficha.video_id, ficha.album, ficha.thumb, ficha.duracion]))
            .map_err(sql)?;
        let incompletas: Vec<Escucha> = self
            .conn
            .prepare_cached(&format!(
                "SELECT {COLUMNAS} FROM escuchas WHERE video_id = ?1 AND (thumb = '' OR album = '' OR duracion <= 0)"
            ))
            .and_then(|mut c| c.query_map([&ficha.video_id], escucha_de_fila)?.collect())
            .map_err(sql)?;
        for mut escucha in incompletas {
            self.completar_con_ficha(&mut escucha)?;
            self.conn
                .prepare_cached("UPDATE escuchas SET thumb = ?1, album = ?2, duracion = ?3, segundos_ef = ?4 WHERE id = ?5")
                .and_then(|mut c| {
                    c.execute(params![
                        escucha.thumb, escucha.album, escucha.duracion, escucha.segundos_efectivos() as i64, escucha.id
                    ])
                })
                .map_err(sql)?;
            self.tocadas.insert(tiempo::local(escucha.inicio, escucha.desfase).fecha.iso());
        }
        Ok(())
    }

    /// Obra de una escucha: la de su pista si ya se conoce; si no, la de su clave (o una nueva).
    fn obra_de(&self, escucha: &Escucha) -> Result<i64> {
        if !escucha.video_id.is_empty() {
            let conocida: Option<i64> = self
                .conn
                .prepare_cached("SELECT obra_id FROM pistas WHERE video_id = ?1 AND obra_id IS NOT NULL")
                .and_then(|mut c| c.query_row([&escucha.video_id], |f| f.get(0)).optional())
                .map_err(sql)?;
            if let Some(obra) = conocida {
                return Ok(obra);
            }
        }
        let clave = escucha.clave_obra();
        let existente: Option<i64> = self
            .conn
            .prepare_cached("SELECT id FROM obras WHERE clave = ?1")
            .and_then(|mut c| c.query_row([&clave], |f| f.get(0)).optional())
            .map_err(sql)?;
        let obra = match existente {
            Some(obra) => obra,
            None => {
                self.conn
                    .prepare_cached("INSERT INTO obras (clave, titulo, artista, artista_n) VALUES (?1, ?2, ?3, ?4)")
                    .and_then(|mut c| {
                        c.execute(params![clave, escucha.titulo, escucha.artista, fusion::artista_normal(&escucha.artista)])
                    })
                    .map_err(sql)?;
                self.conn.last_insert_rowid()
            }
        };
        if !escucha.video_id.is_empty() {
            self.anotar_pista(escucha, obra)?;
        }
        Ok(obra)
    }

    /// Busca una escucha con fuente `Y` que sea **la misma entrada** del historial de YouTube Music
    /// vista en otra consulta: la de otro equipo, o un segundo relleno de este.
    ///
    /// Dos entradas de una misma consulta son dos escuchas. Y una consulta anterior a la escucha no
    /// pudo verla: por eso solo vale una fila vista por alguna consulta posterior a `inicio_min`
    /// (el margen cubre los 5 min de solape de `ytm_sync::aplicar` y los 3 de sus anclas exactas).
    fn buscar_y_duplicada(&self, nueva: &Escucha) -> Result<Option<Escucha>> {
        const MARGEN: i64 = 8 * 60;
        if nueva.fuentes != fusion::Y || nueva.video_id.is_empty() {
            return Ok(None);
        }
        let Some(consulta) = consulta_de_uid(&nueva.uid) else { return Ok(None) };
        let filas: Vec<Escucha> = self
            .conn
            .prepare_cached(&format!(
                "SELECT {COLUMNAS} FROM escuchas WHERE video_id = ?1 AND (fuentes & 2) != 0 \
                 AND inicio_min <= ?3 AND inicio_max >= ?2"
            ))
            .and_then(|mut c| {
                c.query_map(params![nueva.video_id, nueva.inicio_min - 180, nueva.inicio_max + 180], escucha_de_fila)?.collect()
            })
            .map_err(sql)?;
        let mut mejor: Option<((i64, i64), Escucha)> = None;
        for fila in filas {
            let consultas: Vec<i64> = self
                .conn
                .prepare_cached("SELECT uid FROM crudas WHERE escucha_id = ?1")
                .and_then(|mut c| c.query_map([fila.id], |f| f.get::<_, String>(0))?.collect::<rusqlite::Result<Vec<_>>>())
                .map_err(sql)?
                .iter()
                .filter_map(|uid| consulta_de_uid(uid))
                .collect();
            if consultas.contains(&consulta) || !consultas.iter().any(|c| *c > nueva.inicio_min + MARGEN) {
                continue;
            }
            let cercania = (fusion::distancia(nueva, &fila), (nueva.inicio - fila.inicio).abs());
            if mejor.as_ref().is_none_or(|(otra, _)| cercania < *otra) {
                mejor = Some((cercania, fila));
            }
        }
        Ok(mejor.map(|(_, escucha)| escucha))
    }

    /// Indexa una cruda: la une a la escucha que ya estaba o crea una. Devuelve `(id, fusionada)`.
    fn indexar(&mut self, cruda: &Escucha) -> Result<(i64, bool)> {
        let mut cruda = cruda.clone();
        cruda.marcar_origen();
        if cruda.fuentes == fusion::Y && cruda.precision == Precision::Semana {
            // La semana de YouTube Music empieza en domingo y `intervalo_de_grupo` cuenta desde el
            // lunes. Se amplía aquí para que valga también para los diarios ya escritos.
            cruda.inicio_min -= 86_400;
        }
        let vieja = match self.buscar_y_duplicada(&cruda)? {
            Some(vieja) => Some(vieja),
            None => {
                let mut candidatas = self.candidatas(&cruda)?;
                fusion::elegir(&cruda, &candidatas).map(|i| candidatas.swap_remove(i))
            }
        };
        let fusionada = vieja.is_some();
        let escucha = match vieja {
            Some(mut vieja) => {
                self.tocadas.insert(tiempo::local(vieja.inicio, vieja.desfase).fecha.iso());
                fusion::fusionar(&mut vieja, &cruda);
                vieja
            }
            None => cruda.clone(),
        };
        let mut escucha = escucha;
        self.completar_con_ficha(&mut escucha)?;
        let obra = if fusionada {
            self.conn
                .query_row("SELECT obra_id FROM escuchas WHERE id = ?1", [escucha.id], |f| f.get::<_, i64>(0))
                .map_err(sql)?
        } else {
            self.obra_de(&escucha)?
        };
        // Una pista con `videoId` que llega por la fusión también queda en la tabla de pistas.
        if fusionada && !escucha.video_id.is_empty() {
            self.anotar_pista(&escucha, obra)?;
        }
        let hora = tiempo::local(escucha.inicio, escucha.desfase);
        let fecha = hora.fecha.iso();
        self.tocadas.insert(fecha.clone());
        let valores = params![
            escucha.inicio,
            escucha.inicio_min,
            escucha.inicio_max,
            escucha.desfase,
            escucha.precision.numero(),
            escucha.fuentes as i64,
            escucha.fuente_hora as i64,
            escucha.fuente_nombre as i64,
            escucha.fuente_video as i64,
            obra,
            escucha.video_id,
            escucha.titulo,
            escucha.artista,
            fusion::artista_normal(&escucha.artista),
            escucha.album,
            escucha.thumb,
            escucha.duracion,
            escucha.segundos as i64,
            escucha.segundos_efectivos() as i64,
            escucha.completada,
            escucha.saltada,
            escucha.dispositivo,
            escucha.contexto,
            escucha.contexto_id,
            escucha.feedback_token,
            escucha.de_esta_app,
            fecha,
            hora.fecha.clave_mes(),
            hora.hora as i64,
            hora.fecha.dia_semana() as i64,
        ];
        let id = if fusionada {
            let mut consulta = self
                .conn
                .prepare_cached(
                    "UPDATE escuchas SET inicio=?1, inicio_min=?2, inicio_max=?3, desfase=?4, precision=?5, fuentes=?6, \
                     fuente_hora=?7, fuente_nombre=?8, fuente_video=?9, obra_id=?10, video_id=?11, titulo=?12, artista=?13, \
                     artista_n=?14, album=?15, thumb=?16, duracion=?17, segundos=?18, segundos_ef=?19, completada=?20, \
                     saltada=?21, dispositivo=?22, contexto=?23, contexto_id=?24, feedback_token=?25, de_esta_app=?26, \
                     fecha=?27, mes=?28, hora=?29, dow=?30 WHERE id=?31",
                )
                .map_err(sql)?;
            let mut todos: Vec<&dyn rusqlite::ToSql> = valores.to_vec();
            todos.push(&escucha.id);
            consulta.execute(todos.as_slice()).map_err(sql)?;
            escucha.id
        } else {
            self.conn
                .prepare_cached(
                    "INSERT INTO escuchas (inicio, inicio_min, inicio_max, desfase, precision, fuentes, fuente_hora, \
                     fuente_nombre, fuente_video, obra_id, video_id, titulo, artista, artista_n, album, thumb, duracion, \
                     segundos, segundos_ef, completada, saltada, dispositivo, contexto, contexto_id, feedback_token, \
                     de_esta_app, fecha, mes, hora, dow) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12, ?13, \
                     ?14, ?15, ?16, ?17, ?18, ?19, ?20, ?21, ?22, ?23, ?24, ?25, ?26, ?27, ?28, ?29, ?30)",
                )
                .and_then(|mut c| c.execute(valores))
                .map_err(sql)?;
            self.conn.last_insert_rowid()
        };
        self.conn
            .prepare_cached("INSERT OR REPLACE INTO crudas (uid, escucha_id) VALUES (?1, ?2)")
            .and_then(|mut c| c.execute(params![cruda.uid, id]))
            .map_err(sql)?;
        Ok((id, fusionada))
    }

    /// Rehace la fila de `dias` de una fecha local.
    fn rehacer_dia(&self, fecha: &str) -> Result<()> {
        let (escuchas, segundos, movil): (i64, i64, bool) = self
            .conn
            .prepare_cached(
                "SELECT COUNT(*), COALESCE(SUM(segundos_ef), 0), COALESCE(MAX(dispositivo = 'movil'), 0) \
                 FROM escuchas WHERE fecha = ?1",
            )
            .and_then(|mut c| c.query_row([fecha], |f| Ok((f.get(0)?, f.get(1)?, f.get(2)?))))
            .map_err(sql)?;
        if escuchas == 0 {
            self.conn.execute("DELETE FROM dias WHERE fecha = ?1", [fecha]).map_err(sql)?;
            return Ok(());
        }
        let top: Option<(i64, String, String)> = self
            .conn
            .prepare_cached(
                "SELECT e.obra_id, MAX(e.thumb), o.clave FROM escuchas e JOIN obras o ON o.id = e.obra_id \
                 WHERE e.fecha = ?1 GROUP BY e.obra_id ORDER BY COUNT(*) DESC, SUM(e.segundos_ef) DESC LIMIT 1",
            )
            .and_then(|mut c| c.query_row([fecha], |f| Ok((f.get(0)?, f.get(1)?, f.get(2)?))).optional())
            .map_err(sql)?;
        let (obra, thumb, clave) = top.unwrap_or_default();
        self.conn
            .prepare_cached(
                "INSERT OR REPLACE INTO dias (fecha, escuchas, segundos, obra_top_id, thumb_top, color_top, tiene_movil) \
                 VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7)",
            )
            .and_then(|mut c| c.execute(params![fecha, escuchas, segundos, obra, thumb, color_de(&clave), movil]))
            .map_err(sql)?;
        Ok(())
    }

    // -----------------------------------------------------------------------------------------
    // Reconstruir, borrar, notas y estado

    /// Rehace el índice una vez si se hizo con reglas de fusión anteriores. Devuelve si lo rehízo.
    /// Espera a otra ocasión si falta o no se puede leer entero algún diario ya indexado (la
    /// carpeta compartida sin conexión): rehacerlo sin él quitaría las escuchas de ese equipo.
    pub fn poner_al_dia(&mut self) -> Result<bool> {
        if self.estado_i64(CLAVE_VERSION) >= VERSION_INDICE {
            return Ok(false);
        }
        let hay_crudas: bool =
            self.conn.query_row("SELECT EXISTS(SELECT 1 FROM crudas)", [], |f| f.get(0)).map_err(sql)?;
        if hay_crudas {
            let legibles: HashMap<String, u64> = self
                .diarios()
                .iter()
                .filter_map(|ruta| Some((ruta.file_name()?.to_string_lossy().into_owned(), offset_lineas_completas(ruta).ok()?)))
                .collect();
            let indexados: Vec<(String, String)> = self
                .conn
                .prepare("SELECT substr(clave, 15), valor FROM sync_estado WHERE clave LIKE 'diario_offset:%'")
                .and_then(|mut c| c.query_map([], |f| Ok((f.get(0)?, f.get(1)?)))?.collect())
                .map_err(sql)?;
            let falta = |(nombre, offset): &(String, String)| {
                legibles.get(nombre).is_none_or(|tamano| *tamano < offset.parse().unwrap_or(0))
            };
            if legibles.is_empty() || indexados.iter().any(falta) {
                return Ok(false);
            }
            self.reconstruir()?;
        }
        self.poner_estado(CLAVE_VERSION, &VERSION_INDICE.to_string())?;
        Ok(hay_crudas)
    }

    /// Vacía el índice y lo rehace desde todos los diarios (locales y de la carpeta compartida si
    /// está disponible). Devuelve cuántas crudas se leyeron. Los cursores de fuentes en red
    /// (`sync_estado`) se conservan y los offsets de diarios compartidos se actualizan.
    pub fn reconstruir(&mut self) -> Result<usize> {
        let diarios = self.diarios();
        // Primera pasada: lo borrado no vuelve (en ningún equipo).
        let mut borradas = HashSet::new();
        for ruta in &diarios {
            leer_diario(ruta, |registro| {
                if let Registro::Borrar { uids } = registro {
                    borradas.extend(uids);
                }
            });
        }
        self.conn
            .execute_batch(
                "BEGIN; DELETE FROM escuchas; DELETE FROM obras; DELETE FROM pistas; DELETE FROM crudas; \
                 DELETE FROM dias; DELETE FROM resumenes; DELETE FROM notas; \
                 DELETE FROM sync_estado WHERE clave LIKE 'diario_offset:%';",
            )
            .map_err(sql)?;
        let mut leidas = 0;
        let mut error = None;
        for ruta in &diarios {
            let nombre = ruta.file_name().map(|n| n.to_string_lossy().into_owned()).unwrap_or_default();
            // Registro a registro, sin guardar el diario en memoria.
            leer_diario(ruta, |registro| {
                if error.is_some() {
                    return;
                }
                let resultado = match registro {
                    Registro::Escucha(escucha) if borradas.contains(&escucha.uid) => self
                        .conn
                        .execute("INSERT OR REPLACE INTO crudas (uid, escucha_id) VALUES (?1, NULL)", [&escucha.uid])
                        .map(|_| ())
                        .map_err(sql),
                    Registro::Escucha(escucha) => {
                        leidas += 1;
                        if self.ya_indexada(&escucha.uid).unwrap_or(false) {
                            Ok(())
                        } else {
                            self.indexar(&escucha).map(|_| ())
                        }
                    }
                    Registro::Nota { clave, texto, ts } => self.poner_nota(&clave, &texto, ts).map(|_| ()),
                    Registro::Pista(ficha) => self.aplicar_ficha(&ficha),
                    Registro::Borrar { .. } => Ok(()),
                };
                if let Err(fallo) = resultado {
                    error = Some(fallo);
                }
            });
            if error.is_none() {
                // Si el diario leído viene de la carpeta compartida, anotamos su offset de líneas
                // completas para que la siguiente sincronización no relea lo ya indexado.
                if let Some(carpeta) = self.carpeta_compartida.as_deref() {
                    if ruta.parent() == Some(carpeta) {
                        if let Ok(offset) = offset_lineas_completas(ruta) {
                            if let Err(fallo) = self.poner_estado(&format!("diario_offset:{nombre}"), &offset.to_string()) {
                                error = Some(fallo);
                            }
                        }
                    }
                }
            }
        }
        if let Some(error) = error {
            self.cerrar_lote(false)?;
            return Err(error);
        }
        self.cerrar_lote(true)?;
        Ok(leidas)
    }

    /// Aplica un `Registro::Borrar` recibido desde otro equipo (sin volver a anotarlo en el diario
    /// local). Devuelve cuántas escuchas se quitaron del índice.
    fn aplicar_borrado(&mut self, uids: &[String]) -> Result<usize> {
        let mut ids = BTreeSet::new();
        for uid in uids {
            if uid.is_empty() {
                continue;
            }
            let existente: Option<Option<i64>> = self
                .conn
                .prepare_cached("SELECT escucha_id FROM crudas WHERE uid = ?1")
                .and_then(|mut c| c.query_row([uid], |f| f.get(0)).optional())
                .map_err(sql)?;
            if let Some(Some(id)) = existente {
                ids.insert(id);
            }
            self.conn
                .prepare_cached("INSERT OR REPLACE INTO crudas (uid, escucha_id) VALUES (?1, NULL)")
                .and_then(|mut c| c.execute([uid]))
                .map_err(sql)?;
        }
        let mut borradas = 0usize;
        for id in ids {
            let fila: Option<(i64, i32)> = self
                .conn
                .query_row("SELECT inicio, desfase FROM escuchas WHERE id = ?1", [id], |f| Ok((f.get(0)?, f.get(1)?)))
                .optional()
                .map_err(sql)?;
            if let Some((inicio, desfase)) = fila {
                self.tocadas.insert(tiempo::local(inicio, desfase).fecha.iso());
                self.conn.execute("DELETE FROM escuchas WHERE id = ?1", [id]).map_err(sql)?;
                self.conn.execute("UPDATE crudas SET escucha_id = NULL WHERE escucha_id = ?1", [id]).map_err(sql)?;
                borradas += 1;
            }
        }
        Ok(borradas)
    }

    /// Quita una escucha del índice y lo apunta en el diario (no vuelve al reimportar). Devuelve
    /// su `feedbackToken` de YouTube Music, si lo tiene, para quitarla también de allí.
    pub fn borrar(&mut self, id: i64) -> Result<Option<String>> {
        let fila: Option<(i64, i32, String)> = self
            .conn
            .query_row("SELECT inicio, desfase, feedback_token FROM escuchas WHERE id = ?1", [id], |f| {
                Ok((f.get(0)?, f.get(1)?, f.get(2)?))
            })
            .optional()
            .map_err(sql)?;
        let Some((inicio, desfase, token)) = fila else { return Ok(None) };
        let uids: Vec<String> = {
            let mut consulta = self.conn.prepare("SELECT uid FROM crudas WHERE escucha_id = ?1").map_err(sql)?;
            let filas = consulta.query_map([id], |f| f.get(0)).map_err(sql)?;
            filas.collect::<rusqlite::Result<_>>().map_err(sql)?
        };
        self.anotar(&[Registro::Borrar { uids }])?;
        self.conn.execute_batch("BEGIN").map_err(sql)?;
        let resultado = self
            .conn
            .execute("DELETE FROM escuchas WHERE id = ?1", [id])
            .and_then(|_| self.conn.execute("UPDATE crudas SET escucha_id = NULL WHERE escucha_id = ?1", [id]))
            .map_err(sql);
        self.tocadas.insert(tiempo::local(inicio, desfase).fecha.iso());
        self.cerrar_lote(resultado.is_ok())?;
        resultado?;
        Ok(Some(token).filter(|t| !t.is_empty()))
    }

    /// Aplica una nota si `ts` es igual o más reciente que la guardada (LWW). Una nota vacía se
    /// guarda como `""` con su `ts` para que un borrado reciente gane a notas más antiguas al
    /// sincronizar o reconstruir. Devuelve `true` si cambió el texto.
    fn poner_nota(&self, clave: &str, texto: &str, ts: i64) -> Result<bool> {
        let actual: Option<(String, i64)> = self
            .conn
            .query_row("SELECT texto, actualizado FROM notas WHERE clave = ?1", [clave], |f| Ok((f.get(0)?, f.get(1)?)))
            .optional()
            .map_err(sql)?;
        if let Some((_, prev_ts)) = &actual {
            if ts < *prev_ts {
                return Ok(false);
            }
        }
        let limpia = if texto.trim().is_empty() { "" } else { texto };
        self.conn
            .execute("INSERT OR REPLACE INTO notas (clave, texto, actualizado) VALUES (?1, ?2, ?3)", params![clave, limpia, ts])
            .map_err(sql)?;
        Ok(actual.as_ref().map(|(t, _)| t.as_str()) != Some(limpia))
    }

    fn aplicar_nota(&self, clave: &str, texto: &str, ts: i64) -> Result<bool> {
        let cambio = self.poner_nota(clave, texto, ts)?;
        if cambio {
            self.conn
                .execute("DELETE FROM resumenes WHERE clave = ?1", [format!("mes:{}", &clave[..clave.len().min(7)])])
                .map_err(sql)?;
        }
        Ok(cambio)
    }

    /// Guarda la nota de un mes (`AAAA-MM`) o un día (`AAAA-MM-DD`); vacía la quita.
    pub fn guardar_nota(&mut self, clave: &str, texto: &str) -> Result<()> {
        let ts = tiempo::ahora();
        self.anotar(&[Registro::Nota { clave: clave.to_owned(), texto: texto.to_owned(), ts }])?;
        self.poner_nota(clave, texto, ts)?;
        // La recopilación del mes lleva la nota.
        self.conn.execute("DELETE FROM resumenes WHERE clave = ?1", [format!("mes:{}", &clave[..clave.len().min(7)])]).map_err(sql)?;
        Ok(())
    }

    pub fn estado(&self, clave: &str) -> Option<String> {
        self.conn
            .query_row("SELECT valor FROM sync_estado WHERE clave = ?1", [clave], |f| f.get(0))
            .optional()
            .ok()
            .flatten()
    }

    pub fn poner_estado(&self, clave: &str, valor: &str) -> Result<()> {
        self.conn
            .execute("INSERT OR REPLACE INTO sync_estado (clave, valor) VALUES (?1, ?2)", params![clave, valor])
            .map(|_| ())
            .map_err(sql)
    }

    pub fn estado_i64(&self, clave: &str) -> i64 {
        self.estado(clave).and_then(|valor| valor.parse().ok()).unwrap_or(0)
    }

    /// Recopilación guardada (`mes:AAAA-MM`, `ano:AAAA`).
    pub fn resumen_guardado(&self, clave: &str) -> Option<String> {
        self.conn
            .query_row("SELECT json FROM resumenes WHERE clave = ?1", [clave], |f| f.get(0))
            .optional()
            .ok()
            .flatten()
    }

    pub fn guardar_resumen(&self, clave: &str, json: &str) -> Result<()> {
        self.conn
            .execute(
                "INSERT OR REPLACE INTO resumenes (clave, json, calculado) VALUES (?1, ?2, ?3)",
                params![clave, json, tiempo::ahora()],
            )
            .map(|_| ())
            .map_err(sql)
    }

    /// Escucha exacta (de una fuente con hora) de `video_id` entre `desde` y `hasta`, si la hay.
    pub fn exacta_de_video(&self, video_id: &str, desde: i64, hasta: i64, excluir: &HashSet<i64>) -> Option<(i64, i64)> {
        let mut consulta = self
            .conn
            .prepare_cached(
                "SELECT id, inicio FROM escuchas WHERE video_id = ?1 AND precision = 0 AND inicio BETWEEN ?2 AND ?3 \
                 ORDER BY inicio DESC",
            )
            .ok()?;
        let filas: Vec<(i64, i64)> =
            consulta.query_map(params![video_id, desde, hasta], |f| Ok((f.get(0)?, f.get(1)?))).ok()?.flatten().collect();
        filas.into_iter().find(|(id, _)| !excluir.contains(id))
    }

    pub fn total_escuchas(&self) -> i64 {
        self.conn.query_row("SELECT COUNT(*) FROM escuchas", [], |f| f.get(0)).unwrap_or(0)
    }

    pub fn primera_fecha(&self) -> Option<Fecha> {
        self.conn
            .query_row("SELECT MIN(fecha) FROM dias", [], |f| f.get::<_, Option<String>>(0))
            .ok()
            .flatten()
            .and_then(|texto| Fecha::parse(&texto))
    }

    /// Recuento de crudas por fuente (para el estado).
    pub fn por_fuente(&self) -> HashMap<u8, i64> {
        let mut out = HashMap::new();
        if let Ok(mut consulta) = self.conn.prepare("SELECT fuentes, COUNT(*) FROM escuchas GROUP BY fuentes") {
            if let Ok(filas) = consulta.query_map([], |f| Ok((f.get::<_, i64>(0)? as u8, f.get::<_, i64>(1)?))) {
                for (mascara, n) in filas.flatten() {
                    for bit in [fusion::L, fusion::Y, fusion::T, fusion::F, fusion::B] {
                        if mascara & bit != 0 {
                            *out.entry(bit).or_insert(0) += n;
                        }
                    }
                }
            }
        }
        out
    }
}

/// Extrae `(equipo, mes)` de un nombre de archivo `diario-<equipo>-AAAA-MM.jsonl`.
fn parsear_nombre_diario(nombre: &str) -> Option<(&str, &str)> {
    let resto = nombre.strip_prefix("diario-")?.strip_suffix(".jsonl")?;
    // `<equipo>-AAAA-MM`: los últimos 8 caracteres son `-AAAA-MM`.
    if resto.len() <= 8 {
        return None;
    }
    let corte = resto.len() - 8;
    if resto.as_bytes()[corte] != b'-' {
        return None;
    }
    let equipo = &resto[..corte];
    let mes = &resto[corte + 1..];
    if mes.len() == 7 && mes.as_bytes()[4] == b'-' && mes.bytes().enumerate().all(|(i, b)| i == 4 || b.is_ascii_digit()) {
        Some((equipo, mes))
    } else {
        None
    }
}

fn carpeta_accesible(carpeta: &Path) -> bool {
    carpeta.is_dir() && fs::read_dir(carpeta).is_ok()
}

fn equipos_en_dir(dir: &Path) -> Vec<String> {
    let mut equipos = BTreeSet::new();
    for entrada in fs::read_dir(dir).into_iter().flatten().flatten() {
        let nombre = entrada.file_name().to_string_lossy().into_owned();
        if let Some((equipo, _)) = parsear_nombre_diario(&nombre) {
            equipos.insert(equipo.to_owned());
        }
    }
    equipos.into_iter().collect()
}

/// Comprueba byte a byte si `destino` (de tamaño `len`) es prefijo exacto de `origen`.
fn es_prefijo(origen: &Path, destino: &Path, len: u64) -> io::Result<bool> {
    let mut a = File::open(origen)?;
    let mut b = File::open(destino)?;
    let mut restante = len;
    let mut buf_a = [0u8; 8192];
    let mut buf_b = [0u8; 8192];
    while restante > 0 {
        let pedir = (restante as usize).min(buf_a.len());
        a.read_exact(&mut buf_a[..pedir])?;
        b.read_exact(&mut buf_b[..pedir])?;
        if buf_a[..pedir] != buf_b[..pedir] {
            return Ok(false);
        }
        restante -= pedir as u64;
    }
    Ok(true)
}

/// Copia atómicamente `origen` a `destino` escribiendo primero en un temporal oculto `.tmp-*.part`
/// (que nunca coincide con `diario-*.jsonl`) y renombrándolo al terminar.
fn copiar_atomico(origen: &Path, destino: &Path) -> io::Result<()> {
    let nombre = destino.file_name().map(|n| n.to_string_lossy().into_owned()).unwrap_or_else(|| "diario".to_owned());
    let tmp = destino.with_file_name(format!(".tmp-{nombre}-{}.part", std::process::id()));
    let resultado = (|| -> io::Result<()> {
        let mut src = File::open(origen)?;
        let mut dst = File::create(&tmp)?;
        io::copy(&mut src, &mut dst)?;
        dst.sync_data()?;
        drop(dst);
        fs::rename(&tmp, destino)?;
        Ok(())
    })();
    if resultado.is_err() {
        let _ = fs::remove_file(&tmp);
    }
    resultado
}

/// Sube o extiende `origen` en `destino`. Devuelve `Ok(true)` si se escribieron bytes nuevos.
/// Nunca trunca `destino` si ya es igual o más grande que `origen`.
fn subir_diario_a(origen: &Path, destino: &Path) -> io::Result<bool> {
    let src_len = fs::metadata(origen)?.len();
    if src_len == 0 {
        return Ok(false);
    }
    match fs::metadata(destino) {
        Err(err) if err.kind() == io::ErrorKind::NotFound => {
            copiar_atomico(origen, destino)?;
            Ok(true)
        }
        Err(err) => Err(err),
        Ok(dst_meta) => {
            let dst_len = dst_meta.len();
            if dst_len >= src_len {
                return Ok(false);
            }
            if es_prefijo(origen, destino, dst_len)? {
                let mut src = File::open(origen)?;
                src.seek(SeekFrom::Start(dst_len))?;
                let mut dst = OpenOptions::new().append(true).open(destino)?;
                io::copy(&mut src, &mut dst)?;
                dst.sync_data()?;
            } else {
                copiar_atomico(origen, destino)?;
            }
            Ok(true)
        }
    }
}

/// Lee desde `offset` todas las líneas completas terminadas en `\n` de un diario y devuelve los
/// registros válidos junto con el nuevo desplazamiento en bytes. Una última línea sin `\n` (p. ej.
/// Google Drive aún sincronizando) se deja sin consumir para la próxima pasada.
fn leer_lineas_completas_desde(ruta: &Path, offset: u64) -> io::Result<(Vec<Registro>, u64)> {
    let mut archivo = File::open(ruta)?;
    archivo.seek(SeekFrom::Start(offset))?;
    let mut lector = BufReader::new(archivo);
    let mut buf = Vec::new();
    let mut pos = offset;
    let mut registros = Vec::new();
    loop {
        buf.clear();
        let n = lector.read_until(b'\n', &mut buf)?;
        if n == 0 {
            break;
        }
        if !buf.ends_with(b"\n") {
            // Línea incompleta: no avanzamos el offset para reintentar cuando termine de llegar.
            break;
        }
        let linea_pos = pos;
        pos += n as u64;
        let texto = match std::str::from_utf8(&buf) {
            Ok(t) => t.trim(),
            Err(error) => {
                eprintln!("historia: {} (offset {linea_pos}): UTF-8 inválido: {error}", ruta.display());
                continue;
            }
        };
        if texto.is_empty() {
            continue;
        }
        match serde_json::from_str::<Registro>(texto) {
            Ok(registro) => registros.push(registro),
            Err(error) => eprintln!("historia: {} (offset {linea_pos}): {error}", ruta.display()),
        }
    }
    Ok((registros, pos))
}

/// Desplazamiento en bytes hasta el final de la última línea terminada en `\n`.
fn offset_lineas_completas(ruta: &Path) -> io::Result<u64> {
    let mut lector = BufReader::new(File::open(ruta)?);
    let mut buf = Vec::new();
    let mut pos = 0u64;
    loop {
        buf.clear();
        let n = lector.read_until(b'\n', &mut buf)?;
        if n == 0 || !buf.ends_with(b"\n") {
            break;
        }
        pos += n as u64;
    }
    Ok(pos)
}

/// Instante de la consulta de una cruda `Y` (`Y:<consulta>:<posición>:<vídeo>`).
fn consulta_de_uid(uid: &str) -> Option<i64> {
    uid.strip_prefix("Y:")?.split(':').next()?.parse().ok()
}

/// Lee un diario línea a línea; las líneas ilegibles (p. ej. una escritura cortada) se saltan.
pub fn leer_diario(ruta: &Path, mut cada: impl FnMut(Registro)) {
    let Ok(archivo) = File::open(ruta) else { return };
    for (n, linea) in BufReader::new(archivo).lines().enumerate() {
        let Ok(linea) = linea else { break };
        if linea.trim().is_empty() {
            continue;
        }
        match serde_json::from_str(&linea) {
            Ok(registro) => cada(registro),
            Err(error) => eprintln!("historia: {} línea {}: {error}", ruta.display(), n + 1),
        }
    }
}

#[cfg(test)]
pub mod tests {
    use super::*;
    use crate::historia::fusion::{L, Y};

    /// Carpeta temporal propia de cada prueba (se borra al acabar).
    pub struct Temporal(pub PathBuf);

    impl Temporal {
        pub fn new(nombre: &str) -> Self {
            let ruta = std::env::temp_dir().join(format!("musicplayer-prueba-{nombre}-{}", std::process::id()));
            let _ = fs::remove_dir_all(&ruta);
            fs::create_dir_all(&ruta).unwrap();
            Self(ruta)
        }
    }

    impl Drop for Temporal {
        fn drop(&mut self) {
            let _ = fs::remove_dir_all(&self.0);
        }
    }

    pub fn cruda(fuente: u8, uid: &str, inicio: i64, titulo: &str, artista: &str, video: &str) -> Escucha {
        let mut e = Escucha::exacta(fuente, uid.into(), inicio, 60);
        e.titulo = titulo.into();
        e.artista = artista.into();
        e.video_id = video.into();
        e.duracion = 200.0;
        e.segundos = if fuente == L { 180 } else { 0 };
        e.dispositivo = if fuente == L { "mac".into() } else { "movil".into() };
        e
    }

    #[test]
    fn indexa_fusiona_y_no_repite() {
        let dir = Temporal::new("almacen");
        let mut almacen = Almacen::abrir(&dir.0).unwrap();
        let t = tiempo::parse_iso("2026-11-03T20:00:00Z").unwrap();
        assert!(almacen.registrar(cruda(L, "L:1", t, "Lemon", "Kenshi Yonezu", "v1")).unwrap().is_some());
        // La misma cruda otra vez: nada.
        assert!(almacen.registrar(cruda(L, "L:1", t, "Lemon", "Kenshi Yonezu", "v1")).unwrap().is_none());
        // YouTube Music la ve en un intervalo: se une.
        let mut y = cruda(Y, "Y:1", t, "Lemon", "Kenshi Yonezu", "v1");
        y.inicio_min = t - 3600;
        y.inicio_max = t + 600;
        y.precision = Precision::Intervalo;
        let resumen = almacen.importar(vec![y.clone(), y]).unwrap();
        assert_eq!(resumen, Importacion { nuevas: 0, fusionadas: 1, repetidas: 1 });
        assert_eq!(almacen.total_escuchas(), 1);
        let (fuentes, fecha): (i64, String) =
            almacen.conn.query_row("SELECT fuentes, fecha FROM escuchas", [], |f| Ok((f.get(0)?, f.get(1)?))).unwrap();
        assert_eq!((fuentes as u8, fecha.as_str()), (L | Y, "2026-11-03"));
        let (n, segundos): (i64, i64) =
            almacen.conn.query_row("SELECT escuchas, segundos FROM dias WHERE fecha = '2026-11-03'", [], |f| Ok((f.get(0)?, f.get(1)?))).unwrap();
        assert_eq!((n, segundos), (1, 180));
    }

    #[test]
    fn reconstruye_igual_desde_los_diarios() {
        let dir = Temporal::new("reconstruir");
        let mut almacen = Almacen::abrir(&dir.0).unwrap();
        let t = tiempo::parse_iso("2026-06-10T18:00:00Z").unwrap();
        let mut lote = Vec::new();
        for i in 0..40 {
            lote.push(cruda(L, &format!("L:{i}"), t + i * 400, &format!("Canción {}", i % 7), "Vaundy", &format!("v{}", i % 7)));
            if i % 3 == 0 {
                lote.push(cruda(fusion::F, &format!("F:{i}"), t + i * 400 + 1, &format!("Canción {}", i % 7), "Vaundy", ""));
            }
        }
        almacen.importar(lote).unwrap();
        let borrar: i64 = almacen.conn.query_row("SELECT MIN(id) FROM escuchas", [], |f| f.get(0)).unwrap();
        almacen.borrar(borrar).unwrap();
        almacen.guardar_nota("2026-06", "Mes de exámenes").unwrap();
        let foto = |a: &Almacen| -> Vec<(i64, i64, String, i64)> {
            let mut c = a.conn.prepare("SELECT inicio, fuentes, titulo, segundos_ef FROM escuchas ORDER BY inicio").unwrap();
            c.query_map([], |f| Ok((f.get(0)?, f.get(1)?, f.get(2)?, f.get(3)?))).unwrap().flatten().collect()
        };
        let antes = foto(&almacen);
        assert_eq!(antes.len(), 39);
        assert!(antes.iter().filter(|e| e.1 as u8 == L | fusion::F).count() >= 13);
        // Se borra el índice entero y se rehace: queda igual (también la nota y lo borrado).
        drop(almacen);
        for sobra in ["historia.sqlite", "historia.sqlite-wal", "historia.sqlite-shm"] {
            let _ = fs::remove_file(dir.0.join(sobra));
        }
        let mut almacen = Almacen::abrir(&dir.0).unwrap();
        assert_eq!(almacen.total_escuchas(), 0);
        almacen.reconstruir().unwrap();
        assert_eq!(foto(&almacen), antes);
        let nota: String = almacen.conn.query_row("SELECT texto FROM notas WHERE clave = '2026-06'", [], |f| f.get(0)).unwrap();
        assert_eq!(nota, "Mes de exámenes");
        // Reimportar lo borrado no lo resucita.
        let otra = almacen.importar(vec![cruda(L, "L:0", t, "Canción 0", "Vaundy", "v0")]).unwrap();
        assert_eq!(otra.repetidas, 1);
        // Y reconstruir dos veces da lo mismo (idempotente).
        almacen.reconstruir().unwrap();
        assert_eq!(foto(&almacen), antes);
    }

    #[test]
    fn colores_estables() {
        assert_eq!(color_de("yoasobi"), color_de("yoasobi"));
        assert_eq!(color_de("x").len(), 7);
    }

    /// Carpeta temporal dentro de `target/` (aislada de `TMPDIR`, que tocan las pruebas de Discord).
    struct TemporalTarget(PathBuf);

    impl TemporalTarget {
        fn new(nombre: &str) -> Self {
            static SEQ: std::sync::atomic::AtomicUsize = std::sync::atomic::AtomicUsize::new(0);
            let seq = SEQ.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
            let base = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("target").join("test-historia-sync");
            let ruta = base.join(format!("{nombre}-{}-{seq}", std::process::id()));
            let _ = fs::remove_dir_all(&ruta);
            fs::create_dir_all(&ruta).unwrap();
            Self(ruta)
        }
    }

    impl Drop for TemporalTarget {
        fn drop(&mut self) {
            let _ = fs::remove_dir_all(&self.0);
        }
    }

    fn abrir_equipo(dir: &Path, id: &str, tipo: &str) -> Almacen {
        fs::create_dir_all(dir).unwrap();
        let equipo = Equipo { id: id.to_owned(), tipo: tipo.to_owned() };
        fs::write(dir.join("equipo.json"), serde_json::to_string_pretty(&equipo).unwrap()).unwrap();
        Almacen::abrir(dir).unwrap()
    }

    fn escucha_en_equipo(
        equipo_id: &str,
        dispositivo: &str,
        inicio: i64,
        titulo: &str,
        artista: &str,
        video: &str,
        segundos: u32,
        saltada: bool,
        contexto: &str,
    ) -> Escucha {
        let mut e = Escucha::exacta(L, format!("L:{equipo_id}:{inicio}:{video}"), inicio, 60);
        e.titulo = titulo.into();
        e.artista = artista.into();
        e.video_id = video.into();
        e.duracion = 210.0;
        e.segundos = segundos;
        e.saltada = saltada;
        e.completada = !saltada || segundos >= 105;
        e.dispositivo = dispositivo.into();
        e.contexto = contexto.into();
        e.contexto_id = format!("ctx-{contexto}");
        e.marcar_origen();
        e
    }

    #[test]
    fn sync_mac_y_windows_sin_duplicar_y_conservando_campos() {
        let raiz = TemporalTarget::new("mac-win");
        let dir_mac = raiz.0.join("local-mac");
        let dir_win = raiz.0.join("local-win");
        let drive = raiz.0.join("google-drive");
        fs::create_dir_all(&drive).unwrap();

        let mut mac = abrir_equipo(&dir_mac, "mac-aaaaaa", "mac");
        let mut win = abrir_equipo(&dir_win, "windows-bbbbbb", "windows");

        // Escucha en Mac ANTES de activar carpeta compartida (verifica copia inicial completa).
        let t0 = tiempo::parse_iso("2026-12-01T10:00:00Z").unwrap();
        mac.registrar(escucha_en_equipo("mac-aaaaaa", "mac", t0, "Lemon", "Kenshi Yonezu", "v1", 205, false, "album"))
            .unwrap();
        // Escucha en Windows ANTES de activar carpeta compartida (con salto y contexto radio).
        let t1 = tiempo::parse_iso("2026-12-01T14:30:00Z").unwrap();
        win.registrar(escucha_en_equipo("windows-bbbbbb", "windows", t1, "アイドル", "YOASOBI", "v2", 42, true, "radio"))
            .unwrap();

        // Ambos activan la misma carpeta compartida.
        mac.set_carpeta_compartida(Some(drive.clone()));
        win.set_carpeta_compartida(Some(drive.clone()));

        let r_mac1 = mac.sincronizar_carpeta().unwrap();
        assert!(r_mac1.configurada && r_mac1.disponible);
        assert_eq!(r_mac1.subidos, 1);
        assert_eq!(r_mac1.nuevas, 0);

        let r_win1 = win.sincronizar_carpeta().unwrap();
        assert_eq!(r_win1.subidos, 1);
        assert_eq!(r_win1.nuevas, 1);
        assert_eq!(r_win1.equipos, vec!["mac-aaaaaa", "windows-bbbbbb"]);

        let r_mac2 = mac.sincronizar_carpeta().unwrap();
        assert_eq!(r_mac2.subidos, 0);
        assert_eq!(r_mac2.nuevas, 1);

        // Segunda sincronización sin cambios: 0 ms, 0 cambios.
        let r_mac3 = mac.sincronizar_carpeta().unwrap();
        assert_eq!((r_mac3.subidos, r_mac3.nuevas, r_mac3.fusionadas), (0, 0, 0));

        // En Google Drive SOLO viven archivos `diario-*.jsonl`, nunca SQLite ni `equipo.json`.
        assert!(!drive.join("historia.sqlite").exists());
        assert!(!drive.join("equipo.json").exists());
        let en_drive: Vec<String> = fs::read_dir(&drive)
            .unwrap()
            .flatten()
            .map(|e| e.file_name().to_string_lossy().into_owned())
            .collect();
        assert_eq!(en_drive.len(), 2);
        assert!(en_drive.iter().all(|n| n.starts_with("diario-") && n.ends_with(".jsonl")));

        // Ambos índices tienen exactamente las 2 escuchas con sus metadatos intactos.
        let foto = |a: &Almacen| -> Vec<(i64, String, String, i64, bool, String)> {
            let mut c = a
                .conn
                .prepare("SELECT inicio, titulo, dispositivo, segundos, saltada, contexto FROM escuchas ORDER BY inicio")
                .unwrap();
            c.query_map([], |f| Ok((f.get(0)?, f.get(1)?, f.get(2)?, f.get(3)?, f.get(4)?, f.get(5)?)))
                .unwrap()
                .flatten()
                .collect()
        };
        let esperado = vec![
            (t0, "Lemon".to_owned(), "mac".to_owned(), 205, false, "album".to_owned()),
            (t1, "アイドル".to_owned(), "windows".to_owned(), 42, true, "radio".to_owned()),
        ];
        assert_eq!(foto(&mac), esperado);
        assert_eq!(foto(&win), esperado);
    }

    #[test]
    fn sync_fusiona_con_youtube_music_de_ambos_equipos_sin_duplicar() {
        let raiz = TemporalTarget::new("mac-win-ytm");
        let drive = raiz.0.join("google-drive");
        fs::create_dir_all(&drive).unwrap();

        let mut mac = abrir_equipo(&raiz.0.join("mac"), "mac-aaaaaa", "mac");
        let mut win = abrir_equipo(&raiz.0.join("win"), "windows-bbbbbb", "windows");
        mac.set_carpeta_compartida(Some(drive.clone()));
        win.set_carpeta_compartida(Some(drive.clone()));

        let t = tiempo::parse_iso("2026-12-02T19:00:00Z").unwrap();

        // 1) Mac consulta YouTube Music ANTES de que llegue el diario de Windows y ve la escucha
        //    como un intervalo estimado (dispositivo "movil").
        let mut y_mac = cruda(Y, &format!("Y:{}:0:v1", t + 300), t - 60, "夜に駆ける", "YOASOBI", "v1");
        y_mac.inicio_min = t - 900;
        y_mac.inicio_max = t + 300;
        y_mac.precision = Precision::Intervalo;
        y_mac.feedback_token = "tok-shared-1".into();
        mac.importar(vec![y_mac]).unwrap();
        assert_eq!(mac.total_escuchas(), 1);

        // 2) En realidad esa canción sonó en Windows (exacta, 195 s, playlist) y Windows también
        //    consultó YouTube Music (con otro timestamp de consulta en su `uid`).
        win.registrar(escucha_en_equipo("windows-bbbbbb", "windows", t, "夜に駆ける", "YOASOBI", "v1", 195, false, "playlist"))
            .unwrap();
        let mut y_win = cruda(Y, &format!("Y:{}:0:v1", t + 420), t, "夜に駆ける", "YOASOBI", "v1");
        y_win.inicio_min = t - 600;
        y_win.inicio_max = t + 420;
        y_win.precision = Precision::Intervalo;
        y_win.feedback_token = "tok-shared-1".into();
        win.importar(vec![y_win]).unwrap();
        assert_eq!(win.total_escuchas(), 1);

        // 3) Ambos sincronizan con Drive: Mac recibe la escucha exacta de Windows y la fusiona
        //    sobre su `Y` (sin duplicar con la `Y` de Windows); Windows recibe la `Y` de Mac sin
        //    duplicar tampoco.
        let r_mac = mac.sincronizar_carpeta().unwrap();
        assert_eq!(r_mac.nuevas, 0);
        assert!(r_mac.fusionadas >= 1);
        assert_eq!(mac.total_escuchas(), 1);

        let r_win = win.sincronizar_carpeta().unwrap();
        assert_eq!(r_win.nuevas, 0);
        assert_eq!(win.total_escuchas(), 1);

        // Comprobar que Mac enriqueció la escucha con todos los datos exactos de Windows.
        let (inicio, precision, fuentes, dispositivo, segundos, contexto): (i64, i64, i64, String, i64, String) = mac
            .conn
            .query_row(
                "SELECT inicio, precision, fuentes, dispositivo, segundos, contexto FROM escuchas",
                [],
                |f| Ok((f.get(0)?, f.get(1)?, f.get(2)?, f.get(3)?, f.get(4)?, f.get(5)?)),
            )
            .unwrap();
        assert_eq!(inicio, t);
        assert_eq!(precision, Precision::Exacta.numero());
        assert_eq!(fuentes as u8, L | Y);
        assert_eq!(dispositivo, "windows");
        assert_eq!(segundos, 195);
        assert_eq!(contexto, "playlist");

        // Y reconstruir en cualquiera de los dos equipos mantiene 1 sola escucha idéntica.
        mac.reconstruir().unwrap();
        win.reconstruir().unwrap();
        assert_eq!(mac.total_escuchas(), 1);
        assert_eq!(win.total_escuchas(), 1);
    }

    #[test]
    fn sync_propaga_notas_y_borrados_entre_equipos() {
        let raiz = TemporalTarget::new("mac-win-notas-borrar");
        let drive = raiz.0.join("google-drive");
        fs::create_dir_all(&drive).unwrap();

        let mut mac = abrir_equipo(&raiz.0.join("mac"), "mac-aaaaaa", "mac");
        let mut win = abrir_equipo(&raiz.0.join("win"), "windows-bbbbbb", "windows");
        mac.set_carpeta_compartida(Some(drive.clone()));
        win.set_carpeta_compartida(Some(drive.clone()));

        let t0 = tiempo::parse_iso("2026-12-03T11:00:00Z").unwrap();
        let t1 = t0 + 600;
        mac.registrar(escucha_en_equipo("mac-aaaaaa", "mac", t0, "Canción A", "Artista", "vA", 180, false, "album"))
            .unwrap();
        mac.registrar(escucha_en_equipo("mac-aaaaaa", "mac", t1, "Canción B", "Artista", "vB", 190, false, "album"))
            .unwrap();

        // Windows sincroniza y recibe las 2 escuchas de Mac.
        win.sincronizar_carpeta().unwrap();
        assert_eq!(win.total_escuchas(), 2);

        // En Windows borramos la primera escucha y escribimos una nota del mes.
        let id_primera: i64 = win.conn.query_row("SELECT id FROM escuchas WHERE video_id = 'vA'", [], |f| f.get(0)).unwrap();
        win.borrar(id_primera).unwrap();
        win.guardar_nota("2026-12", "Escuchado en diciembre desde Windows").unwrap();
        assert_eq!(win.total_escuchas(), 1);

        // Mac sincroniza: la escucha borrada en Windows también desaparece en Mac y llega la nota.
        let r_mac = mac.sincronizar_carpeta().unwrap();
        assert_eq!(r_mac.borradas, 1);
        assert_eq!(r_mac.notas, 1);
        assert_eq!(mac.total_escuchas(), 1);
        let titulo_restante: String = mac.conn.query_row("SELECT titulo FROM escuchas", [], |f| f.get(0)).unwrap();
        assert_eq!(titulo_restante, "Canción B");
        let nota_mac: String = mac.conn.query_row("SELECT texto FROM notas WHERE clave = '2026-12'", [], |f| f.get(0)).unwrap();
        assert_eq!(nota_mac, "Escuchado en diciembre desde Windows");

        // Una nota más antigua no sobrescribe una más reciente.
        assert!(!mac.poner_nota("2026-12", "Nota vieja", 1).unwrap());
        let nota_sigue: String = mac.conn.query_row("SELECT texto FROM notas WHERE clave = '2026-12'", [], |f| f.get(0)).unwrap();
        assert_eq!(nota_sigue, "Escuchado en diciembre desde Windows");
    }

    #[test]
    fn sync_incremental_linea_incompleta_y_carpeta_offline() {
        let raiz = TemporalTarget::new("mac-win-offline-parcial");
        let drive_inexistente = raiz.0.join("drive-aun-no-montado");

        let mut mac = abrir_equipo(&raiz.0.join("mac"), "mac-aaaaaa", "mac");
        mac.set_carpeta_compartida(Some(drive_inexistente.clone()));

        // Con Google Drive no montado / offline: registrar localmente funciona y no crea el montaje.
        let t0 = tiempo::parse_iso("2026-12-03T18:00:00Z").unwrap();
        mac.registrar(escucha_en_equipo("mac-aaaaaa", "mac", t0, "Offline 1", "Eve", "vOff1", 170, false, "lista"))
            .unwrap();
        assert!(!drive_inexistente.exists(), "no debe crear una carpeta falsa sobre un montaje desmontado");
        assert!(!mac.carpeta_disponible());
        let r_off = mac.sincronizar_carpeta().unwrap();
        assert!(r_off.configurada && !r_off.disponible);
        assert_eq!(r_off.subidos, 0);

        // Google Drive se monta ahora: Mac sube automáticamente lo acumulado offline.
        fs::create_dir_all(&drive_inexistente).unwrap();
        assert!(mac.carpeta_disponible());
        let r_on = mac.sincronizar_carpeta().unwrap();
        assert!(r_on.disponible);
        assert_eq!(r_on.subidos, 1);

        // Simulamos que Google Drive está a mitad de sincronizar un diario de Windows: una línea
        // completa con `\n` seguida de una segunda línea cortada SIN `\n`.
        let diario_win = drive_inexistente.join("diario-windows-bbbbbb-2026-12.jsonl");
        let e1 = escucha_en_equipo("windows-bbbbbb", "windows", t0 + 300, "Completa", "Vaundy", "vC1", 200, false, "album");
        let e2 = escucha_en_equipo("windows-bbbbbb", "windows", t0 + 600, "A medias", "Vaundy", "vC2", 180, false, "album");
        let l1 = format!("{}\n", serde_json::to_string(&Registro::Escucha(Box::new(e1))).unwrap());
        let l2_completa = format!("{}\n", serde_json::to_string(&Registro::Escucha(Box::new(e2))).unwrap());
        let corte = l2_completa.len() / 2;
        fs::write(&diario_win, format!("{l1}{}", &l2_completa[..corte])).unwrap();

        // Primera sincronización: lee solo la línea 1 completa y deja el offset justo tras `\n`.
        let r1 = mac.sincronizar_carpeta().unwrap();
        assert_eq!(r1.nuevas, 1);
        assert_eq!(mac.total_escuchas(), 2);
        assert_eq!(mac.estado_i64("diario_offset:diario-windows-bbbbbb-2026-12.jsonl") as usize, l1.len());

        // Sin cambios: no avanza ni falla.
        let r2 = mac.sincronizar_carpeta().unwrap();
        assert_eq!(r2.nuevas, 0);

        // Google Drive termina de entregar el resto de la línea 2 (incluido el `\n`): ahora sí entra.
        let mut f = OpenOptions::new().append(true).open(&diario_win).unwrap();
        f.write_all(&l2_completa.as_bytes()[corte..]).unwrap();
        drop(f);

        let r3 = mac.sincronizar_carpeta().unwrap();
        assert_eq!(r3.nuevas, 1);
        assert_eq!(mac.total_escuchas(), 3);
        assert_eq!(
            mac.estado_i64("diario_offset:diario-windows-bbbbbb-2026-12.jsonl") as usize,
            l1.len() + l2_completa.len()
        );
    }

    #[test]
    fn reconstruir_recupera_el_cien_por_cien_de_ambos_equipos() {
        let raiz = TemporalTarget::new("mac-win-reconstruir");
        let drive = raiz.0.join("google-drive");
        fs::create_dir_all(&drive).unwrap();

        let mut mac = abrir_equipo(&raiz.0.join("mac"), "mac-aaaaaa", "mac");
        let mut win = abrir_equipo(&raiz.0.join("win"), "windows-bbbbbb", "windows");
        mac.set_carpeta_compartida(Some(drive.clone()));
        win.set_carpeta_compartida(Some(drive.clone()));

        let base = tiempo::parse_iso("2026-11-15T12:00:00Z").unwrap();
        for i in 0..5 {
            mac.registrar(escucha_en_equipo("mac-aaaaaa", "mac", base + i * 500, &format!("Mac {i}"), "YOASOBI", &format!("vm{i}"), 180, false, "album"))
                .unwrap();
            win.registrar(escucha_en_equipo("windows-bbbbbb", "windows", base + 250 + i * 500, &format!("Win {i}"), "Eve", &format!("vw{i}"), 160, i == 2, "playlist"))
                .unwrap();
        }
        win.guardar_nota("2026-11", "Nota compartida").unwrap();
        mac.sincronizar_carpeta().unwrap();
        win.sincronizar_carpeta().unwrap();
        assert_eq!(mac.total_escuchas(), 10);

        // Borramos una escucha en Mac y sincronizamos.
        let borrar_id: i64 = mac.conn.query_row("SELECT id FROM escuchas WHERE video_id = 'vw0'", [], |f| f.get(0)).unwrap();
        mac.borrar(borrar_id).unwrap();
        win.sincronizar_carpeta().unwrap();
        assert_eq!(mac.total_escuchas(), 9);
        assert_eq!(win.total_escuchas(), 9);

        // Simulamos pérdida total de `historia.sqlite` en Mac y reconstruimos desde diarios locales + Drive.
        let dir_mac = raiz.0.join("mac");
        drop(mac);
        for sobra in ["historia.sqlite", "historia.sqlite-wal", "historia.sqlite-shm"] {
            let _ = fs::remove_file(dir_mac.join(sobra));
        }
        let mut mac = Almacen::abrir(&dir_mac).unwrap();
        mac.set_carpeta_compartida(Some(drive.clone()));
        assert_eq!(mac.total_escuchas(), 0);

        let leidas = mac.reconstruir().unwrap();
        assert_eq!(leidas, 9);
        assert_eq!(mac.total_escuchas(), 9);
        let dispositivos: Vec<(String, i64)> = {
            let mut c = mac.conn.prepare("SELECT dispositivo, COUNT(*) FROM escuchas GROUP BY dispositivo ORDER BY dispositivo").unwrap();
            c.query_map([], |f| Ok((f.get(0)?, f.get(1)?))).unwrap().flatten().collect()
        };
        assert_eq!(dispositivos, vec![("mac".to_owned(), 5), ("windows".to_owned(), 4)]);
        let nota: String = mac.conn.query_row("SELECT texto FROM notas WHERE clave = '2026-11'", [], |f| f.get(0)).unwrap();
        assert_eq!(nota, "Nota compartida");
        // Tras reconstruir, el offset del diario de Windows ya quedó apuntado: la siguiente sync no relee nada.
        let r = mac.sincronizar_carpeta().unwrap();
        assert_eq!((r.nuevas, r.fusionadas, r.borradas, r.notas), (0, 0, 0, 0));
    }

    /// Cruda `Y` de una consulta, con su ventana.
    fn y_de(consulta: i64, puesto: usize, desde: i64, hasta: i64, video: &str) -> Escucha {
        let mut e = cruda(Y, &format!("Y:{consulta}:{puesto}:{video}"), desde + (hasta - desde) / 2, video, "Eve", video);
        e.inicio_min = desde;
        e.inicio_max = hasta;
        e.precision = Precision::Intervalo;
        e
    }

    #[test]
    fn consultas_propias_no_repiten_lo_visto_en_otra() {
        let raiz = TemporalTarget::new("y-propias");
        let drive = raiz.0.join("drive");
        fs::create_dir_all(&drive).unwrap();
        let mut mac = abrir_equipo(&raiz.0.join("mac"), "mac-aaaaaa", "mac");
        let mut win = abrir_equipo(&raiz.0.join("win"), "windows-bbbbbb", "windows");
        mac.set_carpeta_compartida(Some(drive.clone()));
        win.set_carpeta_compartida(Some(drive.clone()));
        let t = tiempo::parse_iso("2026-12-10T12:00:00Z").unwrap();
        // Windows consulta primero y su diario llega al Mac antes de que el Mac consulte.
        win.importar(vec![y_de(t + 3600, 0, t, t + 3600, "va")]).unwrap();
        win.sincronizar_carpeta().unwrap();
        mac.sincronizar_carpeta().unwrap();
        mac.importar(vec![y_de(t + 5400, 0, t + 1800, t + 5400, "vb"), y_de(t + 5400, 1, t, t + 5400, "va")]).unwrap();
        assert_eq!(mac.total_escuchas(), 2);
        // Un segundo relleno del Mac vuelve a ver las dos: no añade nada.
        mac.importar(vec![y_de(t + 9000, 0, t - 86_400, t + 9000, "vb"), y_de(t + 9000, 1, t - 86_400, t + 9000, "va")]).unwrap();
        assert_eq!(mac.total_escuchas(), 2);
        // Una reescucha posterior a todas esas consultas sí es otra, y dos de la misma consulta, dos.
        mac.importar(vec![y_de(t + 20_000, 0, t + 8700, t + 20_000, "va"), y_de(t + 20_000, 1, t + 8700, t + 20_000, "va")]).unwrap();
        assert_eq!(mac.total_escuchas(), 4);
        mac.sincronizar_carpeta().unwrap();
        win.sincronizar_carpeta().unwrap();
        assert_eq!(win.total_escuchas(), 4);
        mac.reconstruir().unwrap();
        assert_eq!(mac.total_escuchas(), 4);
    }

    #[test]
    fn pone_al_dia_el_indice_solo_con_todos_los_diarios() {
        let raiz = TemporalTarget::new("y-version");
        let drive = raiz.0.join("drive");
        fs::create_dir_all(&drive).unwrap();
        let mut mac = abrir_equipo(&raiz.0.join("mac"), "mac-aaaaaa", "mac");
        assert!(!mac.poner_al_dia().unwrap(), "una historia vacía no se rehace");
        let mut win = abrir_equipo(&raiz.0.join("win"), "windows-bbbbbb", "windows");
        mac.set_carpeta_compartida(Some(drive.clone()));
        win.set_carpeta_compartida(Some(drive.clone()));
        let t = tiempo::parse_iso("2026-12-10T12:00:00Z").unwrap();
        mac.registrar(escucha_en_equipo("mac-aaaaaa", "mac", t, "Lemon", "Kenshi Yonezu", "v1", 200, false, "album")).unwrap();
        win.registrar(escucha_en_equipo("windows-bbbbbb", "windows", t + 900, "Drama", "Eve", "v2", 200, false, "album")).unwrap();
        win.sincronizar_carpeta().unwrap();
        mac.sincronizar_carpeta().unwrap();
        // Un índice de antes, con una fila repetida.
        mac.conn
            .execute_batch(
                "DELETE FROM sync_estado WHERE clave = 'indice:version'; \
                 CREATE TEMP TABLE copia AS SELECT * FROM escuchas LIMIT 1; UPDATE copia SET id = 99; \
                 INSERT INTO escuchas SELECT * FROM copia; DROP TABLE copia;",
            )
            .unwrap();
        let fuera = raiz.0.join("sin-conexion");
        fs::rename(&drive, &fuera).unwrap();
        assert!(!mac.poner_al_dia().unwrap());
        assert_eq!(mac.total_escuchas(), 3);
        fs::rename(&fuera, &drive).unwrap();
        assert!(mac.poner_al_dia().unwrap());
        assert_eq!(mac.total_escuchas(), 2);
        assert!(!mac.poner_al_dia().unwrap());
    }

    #[test]
    fn las_fichas_completan_lo_importado_y_viajan_en_el_diario() {
        let raiz = TemporalTarget::new("fichas");
        let drive = raiz.0.join("drive");
        fs::create_dir_all(&drive).unwrap();
        let mut mac = abrir_equipo(&raiz.0.join("mac"), "mac-aaaaaa", "mac");
        let mut win = abrir_equipo(&raiz.0.join("win"), "windows-bbbbbb", "windows");
        mac.set_carpeta_compartida(Some(drive.clone()));
        win.set_carpeta_compartida(Some(drive.clone()));
        let t = tiempo::parse_iso("2026-03-10T12:00:00Z").unwrap();
        let importada = |uid: &str, inicio: i64| {
            let mut e = cruda(fusion::T, uid, inicio, "Lemon", "Kenshi Yonezu", "v1");
            e.album.clear();
            e.thumb.clear();
            e.duracion = 0.0;
            e
        };
        mac.importar(vec![importada("T:1", t), importada("T:2", t + 90_000)]).unwrap();
        assert_eq!(mac.sin_ficha(10).unwrap(), (vec!["v1".to_owned()], 1));
        mac.completar(vec![Ficha { video_id: "v1".into(), album: "Lemon".into(), thumb: "p.jpg".into(), duracion: 256.0 }]).unwrap();
        assert_eq!(mac.sin_ficha(10).unwrap(), (vec![], 0));
        // Una importada después ya sale completa, y también en el otro equipo y al reconstruir.
        mac.importar(vec![importada("T:3", t + 200_000)]).unwrap();
        let foto = |a: &Almacen| -> (i64, i64, i64) {
            a.conn
                .query_row(
                    "SELECT COUNT(*), SUM(segundos_ef), (SELECT SUM(segundos) FROM dias) FROM escuchas \
                     WHERE thumb = 'p.jpg' AND album = 'Lemon'",
                    [],
                    |f| Ok((f.get(0)?, f.get(1)?, f.get(2)?)),
                )
                .unwrap()
        };
        assert_eq!(foto(&mac), (3, 768, 768));
        mac.sincronizar_carpeta().unwrap();
        win.sincronizar_carpeta().unwrap();
        assert_eq!(foto(&win), (3, 768, 768));
        mac.reconstruir().unwrap();
        assert_eq!(foto(&mac), (3, 768, 768));
        // La ficha puede llegar antes que su escucha.
        win.completar(vec![Ficha { video_id: "v9".into(), album: "X".into(), thumb: "x.jpg".into(), duracion: 100.0 }]).unwrap();
        win.registrar(cruda(fusion::T, "T:9", t + 400_000, "Nueva", "Eve", "v9")).unwrap();
        assert_eq!(win.total_escuchas(), 4);
    }
}
