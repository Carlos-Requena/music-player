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
    io::{BufRead, BufReader, Write},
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
    fn cargar(dir: &Path) -> Self {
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

pub struct Almacen {
    pub conn: Connection,
    dir: PathBuf,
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
        Ok(Self { conn, dir: dir.to_owned(), equipo: Equipo::cargar(dir), tocadas: BTreeSet::new() })
    }

    pub fn dir(&self) -> &Path {
        &self.dir
    }

    // -----------------------------------------------------------------------------------------
    // Diario

    fn ruta_diario(&self) -> PathBuf {
        let mes = tiempo::local(tiempo::ahora(), 0).fecha.clave_mes();
        self.dir.join(format!("diario-{}-{mes}.jsonl", self.equipo.id))
    }

    /// Añade registros al diario de este equipo (una sola escritura y `fsync`).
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
        Ok(())
    }

    /// Diarios de la carpeta (de todos los equipos), ordenados por mes y equipo.
    pub fn diarios(&self) -> Vec<PathBuf> {
        let mut rutas: Vec<(String, PathBuf)> = fs::read_dir(&self.dir)
            .into_iter()
            .flatten()
            .flatten()
            .filter_map(|entrada| {
                let nombre = entrada.file_name().to_string_lossy().into_owned();
                let resto = nombre.strip_prefix("diario-")?.strip_suffix(".jsonl")?;
                // `<equipo>-AAAA-MM`: el mes son los 7 últimos caracteres.
                let mes = resto.get(resto.len().checked_sub(7)?..)?.to_owned();
                Some((format!("{mes}{resto}"), entrada.path()))
            })
            .collect();
        rutas.sort();
        rutas.into_iter().map(|(_, ruta)| ruta).collect()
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

    /// Obra de una escucha: la de su pista si ya se conoce; si no, la de su clave (o una nueva).
    fn obra_de(&self, escucha: &Escucha) -> Result<i64> {
        if !escucha.video_id.is_empty() {
            let conocida: Option<i64> = self
                .conn
                .prepare_cached("SELECT obra_id FROM pistas WHERE video_id = ?1")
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
            self.conn
                .prepare_cached(
                    "INSERT OR IGNORE INTO pistas (video_id, obra_id, titulo, artista, album, thumb, duracion) \
                     VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7)",
                )
                .and_then(|mut c| {
                    c.execute(params![
                        escucha.video_id, obra, escucha.titulo, escucha.artista, escucha.album, escucha.thumb, escucha.duracion
                    ])
                })
                .map_err(sql)?;
        }
        Ok(obra)
    }

    /// Indexa una cruda: la une a la escucha que ya estaba o crea una. Devuelve `(id, fusionada)`.
    fn indexar(&mut self, cruda: &Escucha) -> Result<(i64, bool)> {
        let mut cruda = cruda.clone();
        cruda.marcar_origen();
        let candidatas = self.candidatas(&cruda)?;
        let (escucha, fusionada) = match fusion::elegir(&cruda, &candidatas) {
            Some(i) => {
                let mut vieja = candidatas[i].clone();
                let fecha_vieja = tiempo::local(vieja.inicio, vieja.desfase).fecha.iso();
                self.tocadas.insert(fecha_vieja);
                fusion::fusionar(&mut vieja, &cruda);
                (vieja, true)
            }
            None => (cruda.clone(), false),
        };
        let obra = if fusionada {
            self.conn
                .query_row("SELECT obra_id FROM escuchas WHERE id = ?1", [escucha.id], |f| f.get::<_, i64>(0))
                .map_err(sql)?
        } else {
            self.obra_de(&escucha)?
        };
        // Una pista con `videoId` que llega por la fusión también queda en la tabla de pistas.
        if fusionada && !escucha.video_id.is_empty() {
            self.conn
                .prepare_cached(
                    "INSERT OR IGNORE INTO pistas (video_id, obra_id, titulo, artista, album, thumb, duracion) \
                     VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7)",
                )
                .and_then(|mut c| {
                    c.execute(params![
                        escucha.video_id, obra, escucha.titulo, escucha.artista, escucha.album, escucha.thumb, escucha.duracion
                    ])
                })
                .map_err(sql)?;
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

    /// Vacía el índice y lo rehace desde todos los diarios de la carpeta. Devuelve cuántas
    /// crudas se leyeron. Los cursores de sincronización (`sync_estado`) se conservan.
    pub fn reconstruir(&mut self) -> Result<usize> {
        let diarios = self.diarios();
        // Primera pasada: lo borrado no vuelve.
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
                 DELETE FROM dias; DELETE FROM resumenes; DELETE FROM notas;",
            )
            .map_err(sql)?;
        let mut leidas = 0;
        let mut error = None;
        for ruta in &diarios {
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
                        if self.ya_indexada(&escucha.uid).unwrap_or(false) { Ok(()) } else { self.indexar(&escucha).map(|_| ()) }
                    }
                    Registro::Nota { clave, texto, ts } => self.poner_nota(&clave, &texto, ts),
                    Registro::Borrar { .. } => Ok(()),
                };
                if let Err(fallo) = resultado {
                    error = Some(fallo);
                }
            });
        }
        if let Some(error) = error {
            self.cerrar_lote(false)?;
            return Err(error);
        }
        self.cerrar_lote(true)?;
        Ok(leidas)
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

    fn poner_nota(&self, clave: &str, texto: &str, ts: i64) -> Result<()> {
        if texto.trim().is_empty() {
            self.conn.execute("DELETE FROM notas WHERE clave = ?1", [clave]).map_err(sql)?;
        } else {
            self.conn
                .execute(
                    "INSERT OR REPLACE INTO notas (clave, texto, actualizado) VALUES (?1, ?2, ?3)",
                    params![clave, texto, ts],
                )
                .map_err(sql)?;
        }
        Ok(())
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
}
