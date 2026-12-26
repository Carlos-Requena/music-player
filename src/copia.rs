//! Llevarse los ajustes a otro equipo: un ZIP con las opciones, la skin, la mascota y el decorado elegidos
//! y sus carpetas (ADR-44).
//!
//! Solo va lo que está en `VIAJAN`: la cuenta, las claves y lo propio de cada equipo no salen de él. Al
//! traer una copia, lo que llega es de fuera: se desempaqueta aparte, se comprueba y solo entonces se cambia,
//! guardando lo que había (`deshace`). Todo toca el disco: desde un hilo.

use std::{
    collections::BTreeMap,
    fs::{self, File},
    io::{Read, Write},
    path::{Component, Path, PathBuf},
    time::{SystemTime, UNIX_EPOCH},
};

use serde::{Deserialize, Serialize};

use crate::{
    historia::{almacen::dispositivo_etiqueta, fuentes::zip},
    mias::Mio,
};

/// Opciones que van en la copia. Las que acaban en `:` son un prefijo. Una opción nueva se clasifica aquí o
/// en `SE_QUEDAN`; si no, falla una prueba.
const VIAJAN: &[&str] = &[
    "actualizar", "alAcabar", "ambiente", "ambienteMovimiento", "amplificador", "auriculares", "avisoCancion", "barra", "brillo",
    "calidad", "cancionesDetalle", "caratulaAnimada", "caratulaCalidad", "caratulas", "categorias", "cerrar", "clic", "compacto",
    "decoradoLado", "decoradoNocturno", "decoradoPresencia", "decoradoSitios", "decoradoTamano", "decoradoTranquila",
    "decoradoZona:", "descargaEfecto", "desenfoque", "detalleAlbum", "dj", "djCada", "ecualizador", "ecualizadorBandas", "esquinas",
    "explorarFuente", "fichasAlbum", "fichasPlaylist", "fundido", "historia", "historial", "idioma", "inclinacion",
    "inicioAccesos", "inicioFilas", "inicioProtagonista", "letraAlineacion", "letraAnimada", "letraCalidad", "letraFuente", "letraOrigen", "letraPeso",
    "letraSinTiempos", "letraTamano", "letraTraduccion", "mascotaContenido", "movimiento", "normalizar", "orden:", "origen:",
    "panel", "prisma", "reanudar", "reproductor", "retraso:", "rioFlujo", "sonando", "sonandoTitulo", "tuAnoMusica",
    "vistaColecciones", "ytdlp", "zenRespiracion", "zenRitmo",
];
/// Las propias de cada equipo: sus aparatos, sus carpetas, su disco y lo que ya se ha visto en él.
#[cfg(test)]
const SE_QUEDAN: &[&str] =
    &["actualizarOmitida", "categoria", "ecualizadorSalida:", "guardarOido", "historiaCarpeta", "salida", "salidaNombre", "versionVista"];

/// Carpetas de `<config>/musicplayer/` que van enteras.
const CARPETAS: [&str; 3] = ["skins", "mascotas", "decorados"];
const EXTENSIONES: &[&str] = &["json", "png", "jpg", "jpeg", "webp", "gif", "txt", "md"];
const AJUSTES: &str = "ajustes.json";
const ARCHIVO_MAX: u64 = 32 * 1024 * 1024;
const TOTAL_MAX: u64 = 300 * 1024 * 1024;
const ENTRADAS_MAX: usize = 3000;
const OPCION_MAX: usize = 64 * 1024;

#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Ajustes {
    pub version: u32,
    /// Identificador y tipo (`mac`, `windows`, `linux`) del equipo del que salen.
    pub equipo: String,
    pub tipo: String,
    /// Segundos desde 1970.
    pub fecha: u64,
    pub skin: String,
    pub mascota: String,
    pub decorado: String,
    pub vistas: BTreeMap<String, String>,
    pub opciones: BTreeMap<String, String>,
    /// Etiquetas y listas con reglas. Al traerlas se suman a las que haya.
    pub mio: Mio,
}

/// Una copia de otro equipo, para la lista de Opciones.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Copia {
    pub ruta: String,
    pub equipo: String,
    pub fecha: u64,
}

/// Lo que cambia al traer una copia, para deshacerlo. Se escribe antes de tocar nada.
#[derive(Default, Serialize, Deserialize)]
struct Cambio {
    /// Los de antes; en `mio`, las etiquetas y listas que ha añadido la copia (`apunta_mio`).
    ajustes: Ajustes,
    elementos: Vec<Elemento>,
}

/// Una skin, mascota o decorado (`skins/x`) que llega.
#[derive(Clone, Default, Serialize, Deserialize)]
struct Elemento {
    ruta: String,
    /// Huella de lo que llega: si después se ha editado, deshacer no lo borra.
    huella: String,
    /// Había otro distinto en su sitio, que se aparta.
    habia: bool,
}

/// Aquí queda lo que había en el sitio de lo traído, una carpeta por vez y sin caducar: puede ser lo único
/// que quede de una skin del usuario. Dentro de cada una, su `cambio.json`.
const APARTADO: &str = "antes-de-traer";
const CAMBIO: &str = "cambio.json";
/// Dentro de la carpeta de una vez: lo traído que se quita al deshacer.
const QUITADO: &str = "quitado";

fn esta(lista: &[&str], clave: &str) -> bool {
    lista.iter().any(|una| if una.ends_with(':') { clave.starts_with(una) } else { clave == *una })
}

/// La opción `clave` se lleva a otro equipo.
pub fn viaja(clave: &str) -> bool {
    esta(VIAJAN, clave)
}

fn limpia(ajustes: &mut Ajustes) {
    ajustes.opciones.retain(|clave, valor| viaja(clave) && clave.len() < 200 && valor.len() <= OPCION_MAX);
    ajustes.vistas.retain(|clave, valor| clave.len() < 64 && valor.len() < 64);
    for id in [&mut ajustes.skin, &mut ajustes.mascota, &mut ajustes.decorado] {
        if !id.is_empty() && !nombre_valido(id) {
            id.clear();
        }
    }
}

/// Un nombre de archivo o carpeta sin sorpresas en ningún sistema.
fn nombre_valido(nombre: &str) -> bool {
    !nombre.is_empty()
        && nombre.len() <= 120
        && !nombre.starts_with('.')
        && !nombre.ends_with(['.', ' '])
        && !nombre.chars().any(|c| c.is_control() || matches!(c, '/' | '\\' | ':' | '*' | '?' | '"' | '<' | '>' | '|'))
        && !reservado(nombre)
}

/// Nombres que Windows da a sus dispositivos, también con extensión (`nul.png`).
fn reservado(nombre: &str) -> bool {
    let base = nombre.split('.').next().unwrap_or_default().trim_end().to_ascii_uppercase();
    matches!(base.as_str(), "CON" | "PRN" | "AUX" | "NUL")
        || base.strip_prefix("COM").or_else(|| base.strip_prefix("LPT")).is_some_and(|n| n.chars().count() == 1 && n.chars().all(|c| c.is_ascii_digit() || "¹²³".contains(c)))
}

fn extension_valida(nombre: &str) -> bool {
    nombre.rsplit_once('.').is_some_and(|(_, ext)| EXTENSIONES.contains(&ext.to_ascii_lowercase().as_str()))
}

/// `skins/<id>/…/archivo.png`: dentro de una de las tres carpetas y con una extensión de las esperadas.
fn ruta_valida(ruta: &str) -> bool {
    let partes: Vec<&str> = ruta.split('/').collect();
    (2..=6).contains(&partes.len())
        && CARPETAS.contains(&partes[0])
        && partes.iter().all(|parte| nombre_valido(parte))
        && extension_valida(partes[partes.len() - 1])
}

fn ahora() -> u64 {
    SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |d| d.as_secs())
}

fn disco(que: &str) -> impl Fn(std::io::Error) -> String + '_ {
    move |error| {
        eprintln!("ajustes: {que}: {error}");
        crate::i18n::t("No se ha podido escribir la copia. Comprueba la carpeta y el espacio.")
    }
}

/// Archivos de las tres carpetas, con su ruta dentro de la copia. Sin enlaces: no se sabe adónde llevan.
fn archivos(raiz: &Path) -> Vec<(String, PathBuf)> {
    let mut out = Vec::new();
    for carpeta in CARPETAS {
        recorre(&raiz.join(carpeta), carpeta, &mut out);
    }
    out
}

/// Los archivos que pueden viajar bajo `dir`, con `prefijo` delante y en orden.
fn recorre(dir: &Path, prefijo: &str, out: &mut Vec<(String, PathBuf)>) {
    let mut entradas: Vec<_> = fs::read_dir(dir).into_iter().flatten().flatten().collect();
    entradas.sort_by_key(fs::DirEntry::file_name);
    for entrada in entradas {
        let Ok(tipo) = entrada.file_type() else { continue };
        let nombre = format!("{prefijo}/{}", entrada.file_name().to_string_lossy());
        if tipo.is_dir() && nombre.split('/').count() < 6 {
            recorre(&entrada.path(), &nombre, out);
        } else if tipo.is_file() && ruta_valida(&nombre) {
            out.push((nombre, entrada.path()));
        }
    }
}

/// Resumen de los nombres y el contenido de un elemento (`skins/x` o `skins/x.json`) de `raiz`. Vacía si no
/// se puede leer entero: así nunca se toma por igual a otro.
fn huella(raiz: &Path, elemento: &str) -> String {
    use sha2::{Digest, Sha256};
    let ruta = raiz.join(elemento);
    let mut archivos = Vec::new();
    if ruta.is_dir() {
        recorre(&ruta, elemento, &mut archivos);
    } else {
        archivos.push((elemento.to_owned(), ruta));
    }
    let mut suma = Sha256::new();
    for (nombre, ruta) in archivos {
        let Ok(datos) = fs::read(ruta) else { return String::new() };
        suma.update((nombre.len() as u64).to_le_bytes());
        suma.update(nombre);
        suma.update((datos.len() as u64).to_le_bytes());
        suma.update(datos);
    }
    suma.finalize().iter().map(|byte| format!("{byte:02x}")).collect()
}

/// Nombre de la copia de este equipo en la carpeta compartida.
pub fn nombre_de(equipo: &str) -> String {
    format!("ajustes-{equipo}.zip")
}

/// Escribe en `destino` los ajustes y las carpetas de `raiz` (`<config>/musicplayer`). Hasta estar entera
/// no tiene su nombre.
pub fn guarda(destino: &Path, raiz: &Path, mut ajustes: Ajustes) -> Result<(), String> {
    limpia(&mut ajustes);
    ajustes.version = 1;
    ajustes.fecha = ahora();
    let parcial = destino.with_extension("nuevo");
    let escribe = || -> std::io::Result<()> {
        let mut salida = zip::Escritor::new(std::io::BufWriter::new(File::create(&parcial)?));
        salida.mete(AJUSTES, &serde_json::to_vec_pretty(&ajustes)?)?;
        let mut total = 0;
        for (nombre, ruta) in archivos(raiz) {
            let largo = fs::metadata(&ruta)?.len();
            total += largo;
            if largo > ARCHIVO_MAX || total > TOTAL_MAX {
                return Err(std::io::Error::other(format!("{nombre} es demasiado grande")));
            }
            let datos = fs::read(&ruta)?;
            salida.mete(&nombre, &datos)?;
        }
        salida.acaba()?.into_inner().map_err(|e| e.into_error())?.sync_all()?;
        fs::rename(&parcial, destino)
    };
    escribe().map_err(disco("guardar la copia")).inspect_err(|_| {
        let _ = fs::remove_file(&parcial);
    })
}

fn ilegible(error: impl std::fmt::Display) -> String {
    eprintln!("ajustes: copia ilegible: {error}");
    crate::i18n::t("Ese archivo no es una copia de los ajustes o está dañado.")
}

fn contenido(archivo: &mut File, entrada: &zip::Entrada) -> Result<Vec<u8>, String> {
    let mut datos = Vec::new();
    // El tamaño que dice el ZIP puede mentir: manda lo que sale.
    zip::abrir(archivo, entrada)?.take(ARCHIVO_MAX + 1).read_to_end(&mut datos).map_err(|e| e.to_string())?;
    if datos.len() as u64 > ARCHIVO_MAX {
        return Err(format!("{} es demasiado grande", entrada.nombre));
    }
    Ok(datos)
}

fn abre(ruta: &Path) -> Result<(File, Vec<zip::Entrada>, Ajustes), String> {
    let mut archivo = File::open(ruta).map_err(ilegible)?;
    if archivo.metadata().map_err(ilegible)?.len() > TOTAL_MAX {
        return Err(ilegible("demasiado grande"));
    }
    let entradas = zip::entradas(&mut archivo).map_err(ilegible)?;
    if entradas.len() > ENTRADAS_MAX {
        return Err(ilegible("demasiados archivos"));
    }
    let cabecera = entradas.iter().find(|e| e.nombre == AJUSTES).ok_or_else(|| ilegible("sin ajustes.json"))?;
    let datos = contenido(&mut archivo, cabecera).map_err(ilegible)?;
    let mut ajustes: Ajustes = serde_json::from_slice(&datos).map_err(ilegible)?;
    if ajustes.version != 1 {
        return Err(ilegible(format!("versión {}", ajustes.version)));
    }
    limpia(&mut ajustes);
    Ok((archivo, entradas, ajustes))
}

/// Las copias que otros equipos han dejado en `carpeta`, la más nueva primero.
pub fn lista(carpeta: &Path, este: &str) -> Vec<Copia> {
    let propia = nombre_de(este);
    let mut copias: Vec<(String, Copia)> = fs::read_dir(carpeta)
        .into_iter()
        .flatten()
        .flatten()
        .filter_map(|entrada| {
            let nombre = entrada.file_name().into_string().ok()?;
            if nombre == propia || !nombre.starts_with("ajustes-") || !nombre.ends_with(".zip") {
                return None;
            }
            let (_, _, ajustes) = abre(&entrada.path()).ok()?;
            let equipo = dispositivo_etiqueta(&ajustes.tipo).0.to_owned();
            Some((ajustes.equipo, Copia { ruta: entrada.path().to_string_lossy().into_owned(), equipo, fecha: ajustes.fecha }))
        })
        .collect();
    copias.sort_by_key(|(_, copia)| std::cmp::Reverse(copia.fecha));
    // Dos del mismo tipo se distinguen por el final de su identificador.
    let tipos: Vec<String> = copias.iter().map(|(_, copia)| copia.equipo.clone()).collect();
    copias
        .into_iter()
        .map(|(id, mut copia)| {
            if tipos.iter().filter(|tipo| **tipo == copia.equipo).count() > 1 {
                copia.equipo = format!("{} ({})", copia.equipo, id.rsplit('-').next().unwrap_or_default());
            }
            copia
        })
        .collect()
}

/// Un JSON de skin, mascota o decorado: que se lea y que sus imágenes estén en su carpeta. Una dirección de
/// internet solo vale en los campos que no se abren (la web del autor).
fn json_valido(datos: &[u8]) -> bool {
    const CREDITOS: &[&str] = &["autor", "web", "url", "fuente", "licencia", "descripcion"];
    fn recorre(valor: &serde_json::Value) -> bool {
        match valor {
            serde_json::Value::String(texto) => {
                !texto.contains("://")
                    && (!extension_valida(texto)
                        || !texto.contains(['\\', ':']) && Path::new(texto).components().all(|c| matches!(c, Component::Normal(_) | Component::CurDir)))
            }
            serde_json::Value::Array(lista) => lista.iter().all(recorre),
            serde_json::Value::Object(campos) => campos.iter().all(|(clave, valor)| CREDITOS.contains(&clave.as_str()) || recorre(valor)),
            _ => true,
        }
    }
    serde_json::from_slice(datos).is_ok_and(|valor| recorre(&valor))
}

/// Trae la copia `ruta` a `raiz`: deja allí sus skins, mascotas y decorados y devuelve los ajustes por
/// aplicar. `antes`, los de ahora, para `deshace`. Si algo falla, no cambia nada.
pub fn trae(ruta: &Path, raiz: &Path, mut antes: Ajustes) -> Result<Ajustes, String> {
    let (mut archivo, entradas, ajustes) = abre(ruta)?;
    let llegada = raiz.join(".trayendo");
    let _ = fs::remove_dir_all(&llegada);
    let resultado = (|| {
        // Se desempaqueta aparte, contando.
        let mut total = 0;
        let mut elementos: Vec<String> = Vec::new();
        for entrada in entradas.iter().filter(|e| e.nombre != AJUSTES && !e.nombre.ends_with('/')) {
            if !ruta_valida(&entrada.nombre) {
                return Err(ilegible(format!("ruta inesperada: {}", entrada.nombre)));
            }
            let datos = contenido(&mut archivo, entrada).map_err(ilegible)?;
            total += datos.len() as u64;
            if total > TOTAL_MAX {
                return Err(ilegible("demasiado grande"));
            }
            if entrada.nombre.to_ascii_lowercase().ends_with(".json") && !json_valido(&datos) {
                return Err(ilegible(format!("{} no vale", entrada.nombre)));
            }
            let destino = llegada.join(&entrada.nombre);
            destino.parent().map_or(Ok(()), fs::create_dir_all).map_err(disco("traer"))?;
            File::create_new(&destino).and_then(|mut f| f.write_all(&datos)).map_err(disco("traer"))?;
            let elemento = entrada.nombre.split('/').take(2).collect::<Vec<_>>().join("/");
            if !elementos.contains(&elemento) {
                elementos.push(elemento);
            }
        }
        limpia(&mut antes);
        cambia(raiz, &llegada, elementos, antes)
    })();
    let _ = fs::remove_dir_all(&llegada);
    resultado.map(|()| ajustes)
}

fn mueve(de: &Path, a: &Path) -> std::io::Result<()> {
    if let Some(dir) = a.parent() {
        fs::create_dir_all(dir)?;
    }
    fs::rename(de, a)
}

fn existe(ruta: &Path) -> bool {
    fs::symlink_metadata(ruta).is_ok()
}

/// Pone cada elemento de `llegada` en su sitio y aparta el que hubiera, si es distinto. Si uno falla, deja
/// todo como estaba.
fn cambia(raiz: &Path, llegada: &Path, elementos: Vec<String>, antes: Ajustes) -> Result<(), String> {
    let elementos: Vec<Elemento> = elementos
        .into_iter()
        .map(|ruta| Elemento { huella: huella(llegada, &ruta), habia: existe(&raiz.join(&ruta)), ruta })
        // Lo que ya está igual no se toca.
        .filter(|e| !e.habia || e.huella.is_empty() || huella(raiz, &e.ruta) != e.huella)
        .collect();
    let cambio = Cambio { ajustes: antes, elementos };
    let vez = (0..1000).map(|n| raiz.join(APARTADO).join(format!("{}-{n:03}", ahora()))).find(|dir| !existe(dir)).unwrap_or_default();
    let hecho = (|| {
        fs::create_dir_all(&vez)?;
        fs::write(vez.join(CAMBIO), serde_json::to_vec(&cambio)?)?;
        for e in &cambio.elementos {
            if e.habia {
                mueve(&raiz.join(&e.ruta), &vez.join(&e.ruta))?;
            }
            mueve(&llegada.join(&e.ruta), &raiz.join(&e.ruta))?;
        }
        Ok(())
    })();
    hecho.map_err(|error| {
        repone(raiz, &vez, cambio);
        disco("traer")(error)
    })
}

/// Quita lo que se trajo en `vez` y devuelve lo que había. Solo borra la carpeta de esa vez si todo ha vuelto a
/// su sitio; si no, queda en ella lo pendiente, para intentarlo otra vez. `false` si queda algo.
fn repone(raiz: &Path, vez: &Path, mut cambio: Cambio) -> bool {
    let mut editado = false;
    cambio.elementos.retain(|e| {
        let (sitio, apartado, quitado) = (raiz.join(&e.ruta), vez.join(&e.ruta), vez.join(QUITADO).join(&e.ruta));
        if !elemento_valido(&e.ruta) || (e.habia && !existe(&apartado)) {
            // No llegó a cambiarse, o ya se devolvió.
            return false;
        }
        let vuelve = || {
            if existe(&sitio) {
                mueve(&sitio, &quitado)?;
            }
            if e.habia {
                mueve(&apartado, &sitio).inspect_err(|_| {
                    let _ = mueve(&quitado, &sitio);
                })?;
            }
            Ok::<(), std::io::Error>(())
        };
        if let Err(error) = vuelve() {
            eprintln!("ajustes: devolver {}: {error}", e.ruta);
            return true;
        }
        editado |= existe(&quitado) && huella(&vez.join(QUITADO), &e.ruta) != e.huella;
        false
    });
    let entero = cambio.elementos.is_empty();
    if entero && !editado {
        let _ = fs::remove_dir_all(vez);
    } else if entero {
        // Lo traído se había editado: se queda ahí, pero ya no hay nada que deshacer.
        let _ = fs::remove_file(vez.join(CAMBIO));
        eprintln!("ajustes: lo que se había editado queda en {}", vez.join(QUITADO).display());
    } else if let Err(error) = serde_json::to_vec(&cambio).map_err(Into::into).and_then(|datos| fs::write(vez.join(CAMBIO), datos)) {
        eprintln!("ajustes: apuntar lo pendiente: {error}");
    }
    entero
}

fn elemento_valido(elemento: &str) -> bool {
    elemento.split_once('/').is_some_and(|(carpeta, nombre)| CARPETAS.contains(&carpeta) && nombre_valido(nombre))
}

/// La carpeta de la última vez que se trajo una copia, si se puede deshacer.
fn ultima(raiz: &Path) -> Option<PathBuf> {
    fs::read_dir(raiz.join(APARTADO)).ok()?.flatten().map(|entrada| entrada.path()).filter(|dir| dir.join(CAMBIO).is_file()).max()
}

/// Hay una copia traída que se puede deshacer.
pub fn se_puede_deshacer(raiz: &Path) -> bool {
    ultima(raiz).is_some()
}

/// Lo fijado en Inicio y el orden de sus filas se escriben a mano: si la copia no los trae o no se entienden,
/// se quedan los de aquí.
pub fn respeta_lo_suyo(llegan: &mut BTreeMap<String, String>, de_aqui: &BTreeMap<String, String>) {
    for clave in crate::inicio::SUYAS {
        if llegan.get(clave).is_some_and(|valor| crate::inicio::se_entiende(valor)) {
            continue;
        }
        llegan.remove(clave);
        if let Some(valor) = de_aqui.get(clave) {
            llegan.insert(clave.to_owned(), valor.clone());
        }
    }
}

/// Apunta qué etiquetas y listas ha añadido el último `trae`, para quitarlas al deshacerlo.
pub fn apunta_mio(raiz: &Path, nuevo: Mio) {
    let Some(ruta) = ultima(raiz).map(|vez| vez.join(CAMBIO)) else { return };
    let cambio = fs::read(&ruta).ok().and_then(|datos| serde_json::from_slice::<Cambio>(&datos).ok());
    let Some(mut cambio) = cambio else { return };
    cambio.ajustes.mio = nuevo;
    if let Err(error) = serde_json::to_vec(&cambio).map_err(Into::into).and_then(|datos| fs::write(ruta, datos)) {
        eprintln!("ajustes: apuntar lo traído: {error}");
    }
}

/// Vuelve a como estaba antes del último `trae`: los ajustes de entonces y si ha vuelto todo. Lo que no se
/// pueda devolver (un archivo abierto, en Windows) sigue apartado.
pub fn deshace(raiz: &Path) -> Result<(Ajustes, bool), String> {
    let vez = ultima(raiz).ok_or_else(|| ilegible("no hay nada que deshacer"))?;
    let datos = fs::read(vez.join(CAMBIO)).map_err(ilegible)?;
    let cambio: Cambio = serde_json::from_slice(&datos).map_err(ilegible)?;
    let ajustes = cambio.ajustes.clone();
    let entero = repone(raiz, &vez, cambio);
    Ok((ajustes, entero))
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::BTreeSet;

    struct Temporal(PathBuf);
    impl Temporal {
        fn new(nombre: &str) -> Self {
            let dir = std::env::temp_dir().join(format!("mp-copia-{nombre}-{}", std::process::id()));
            let _ = fs::remove_dir_all(&dir);
            fs::create_dir_all(&dir).unwrap();
            Self(dir)
        }
        fn pon(&self, ruta: &str, datos: &[u8]) {
            let ruta = self.0.join(ruta);
            fs::create_dir_all(ruta.parent().unwrap()).unwrap();
            fs::write(ruta, datos).unwrap();
        }
        fn lee(&self, ruta: &str) -> Option<String> {
            fs::read_to_string(self.0.join(ruta)).ok()
        }
    }
    impl Drop for Temporal {
        fn drop(&mut self) {
            let _ = fs::remove_dir_all(&self.0);
        }
    }

    fn opciones(pares: &[(&str, &str)]) -> BTreeMap<String, String> {
        pares.iter().map(|(k, v)| (k.to_string(), v.to_string())).collect()
    }

    /// Toda clave de opción que usa el código está clasificada: si aparece una nueva, hay que decidir si va.
    #[test]
    fn todas_las_opciones_estan_clasificadas() {
        let raiz = Path::new(env!("CARGO_MANIFEST_DIR"));
        let mut claves = BTreeSet::new();
        for carpeta in ["src", "qml"] {
            for entrada in fs::read_dir(raiz.join(carpeta)).unwrap().flatten() {
                let ruta = entrada.path();
                let Ok(texto) = fs::read_to_string(&ruta) else { continue };
                // El código de las pruebas inventa claves.
                let texto = texto.split("#[cfg(test)]\nmod tests").next().unwrap_or_default();
                let mut marcas = vec!["opcion(\"", "setOpcion(\"", "opciones.get(\""];
                if ruta.ends_with("SettingsSheet.qml") {
                    marcas.push(" key: \"");
                }
                for marca in marcas {
                    for trozo in texto.split(marca).skip(1) {
                        let clave = trozo.split('"').next().unwrap_or_default();
                        if !clave.is_empty() && clave.chars().all(|c| c.is_ascii_alphanumeric() || c == ':') {
                            claves.insert(clave.to_owned());
                        }
                    }
                }
            }
        }
        assert!(claves.len() > 50, "no se han encontrado las opciones: {claves:?}");
        let sueltas: Vec<_> = claves.iter().filter(|c| !viaja(c) && !esta(SE_QUEDAN, c)).collect();
        assert!(sueltas.is_empty(), "sin clasificar en `VIAJAN` o `SE_QUEDAN` (src/copia.rs): {sueltas:?}");
        assert!(SE_QUEDAN.iter().all(|c| !viaja(c)));
    }

    #[test]
    fn va_y_vuelve_sin_lo_privado() {
        let (uno, otro) = (Temporal::new("uno"), Temporal::new("otro"));
        for (ruta, datos) in [
            ("skins/mia/skin.json", r##"{"nombre":"Mía","imagen":"fondo.png","web":"https://autor.example"}"##),
            ("skins/mia/fondo.png", "imagen"),
            ("mascotas/gato/mascota.json", r#"{"nombre":"Gato","poses":{"reposo":"quieto.png"}}"#),
            ("skins/mia/.DS_Store", "x"),
            ("skins/mia/programa.exe", "x"),
            ("cookies.txt", "SECRETO"),
            ("account.json", "SECRETO"),
            ("plugins.json", "SECRETO"),
        ] {
            uno.pon(ruta, datos.as_bytes());
        }
        let ajustes = Ajustes {
            equipo: "windows-1a2b3c".into(),
            tipo: "windows".into(),
            skin: "mia".into(),
            opciones: opciones(&[("fundido", "3"), ("retraso:abc", "0.5"), ("salida", "wasapi/x"), ("ecualizadorSalida:auto", "{}"),
                                 ("historiaCarpeta", "G:/x"), ("guardarOido", "10"), ("inventada", "1")]),
            mio: Mio { etiquetas: vec![crate::mias::Etiqueta { nombre: "gimnasio".into(), ..Default::default() }], ..Default::default() },
            ..Default::default()
        };
        let carpeta = Temporal::new("nube");
        let ruta = carpeta.0.join(nombre_de("windows-1a2b3c"));
        guarda(&ruta, &uno.0, ajustes).unwrap();
        // Nada privado, tampoco mirando los bytes.
        let (mut archivo, entradas, _) = abre(&ruta).unwrap();
        let nombres: Vec<&str> = entradas.iter().map(|e| e.nombre.as_str()).collect();
        assert_eq!(nombres, ["ajustes.json", "skins/mia/fondo.png", "skins/mia/skin.json", "mascotas/gato/mascota.json"]);
        let texto = String::from_utf8(contenido(&mut archivo, &entradas[0]).unwrap()).unwrap();
        for privado in ["SECRETO", "wasapi", "ecualizadorSalida", "G:/x", "guardarOido", "inventada"] {
            assert!(!texto.contains(privado), "{privado}");
        }
        // La propia no se ofrece; la de los demás, con su nombre.
        assert!(lista(&carpeta.0, "windows-1a2b3c").is_empty());
        let copias = lista(&carpeta.0, "mac-000000");
        assert_eq!((copias.len(), copias[0].equipo.as_str()), (1, "Windows"));

        // En el otro equipo había una skin con el mismo nombre y otra suya.
        otro.pon("skins/mia/skin.json", br#"{"nombre":"Vieja"}"#);
        otro.pon("skins/mia/propia.png", b"p");
        otro.pon("skins/suya.json", br#"{"nombre":"Suya"}"#);
        let etiqueta = |nombre: &str| Mio { etiquetas: vec![crate::mias::Etiqueta { nombre: nombre.into(), ..Default::default() }], ..Default::default() };
        let mut antes = Ajustes { skin: "suya".into(), opciones: opciones(&[("fundido", "6")]), ..Default::default() };
        let llega = trae(&ruta, &otro.0, antes.clone()).unwrap();
        assert_eq!((llega.skin.as_str(), &llega.opciones), ("mia", &opciones(&[("fundido", "3"), ("retraso:abc", "0.5")])));
        assert_eq!(llega.mio, etiqueta("gimnasio"));
        // Lo que se ha sumado se apunta, y deshacer lo devuelve para quitarlo.
        apunta_mio(&otro.0, etiqueta("gimnasio"));
        antes.mio = etiqueta("gimnasio");
        assert!(otro.lee("skins/mia/skin.json").unwrap().contains("Mía"));
        assert_eq!(otro.lee("skins/mia/propia.png"), None);
        assert!(otro.lee("skins/suya.json").is_some() && otro.lee("mascotas/gato/mascota.json").is_some());
        // Y deshacer deja todo como estaba.
        assert!(se_puede_deshacer(&otro.0));
        assert_eq!(deshace(&otro.0).unwrap(), (antes, true));
        assert!(otro.lee("skins/mia/skin.json").unwrap().contains("Vieja"));
        assert!(otro.lee("skins/mia/propia.png").is_some() && otro.lee("mascotas/gato/mascota.json").is_none());
        assert!(!se_puede_deshacer(&otro.0) && !otro.0.join(".trayendo").exists());
    }

    #[test]
    fn una_copia_vieja_o_rara_no_borra_lo_fijado() {
        let de_aqui = opciones(&[("inicioAccesos", r#"[{"kind":"song"}]"#), ("inicioFilas", "[]"), ("fundido", "6")]);
        let tras = |llegan: &[(&str, &str)]| {
            let mut llegan = opciones(llegan);
            respeta_lo_suyo(&mut llegan, &de_aqui);
            (llegan.get("inicioAccesos").cloned().unwrap_or_default(), llegan.get("fundido").cloned())
        };
        assert_eq!(tras(&[]).0, r#"[{"kind":"song"}]"#);
        assert_eq!(tras(&[("inicioAccesos", "{roto")]).0, r#"[{"kind":"song"}]"#);
        assert_eq!(tras(&[("inicioAccesos", r#"[{"kind":"otro"}]"#)]).0, r#"[{"kind":"otro"}]"#);
        // Lo demás, como siempre: lo de la copia.
        assert_eq!(tras(&[]).1, None);
    }

    /// Una copia con la skin `mia` de ese nombre.
    fn copia_de(dir: &Temporal, nombre: &str) -> PathBuf {
        let ruta = dir.0.join(format!("{nombre}.zip"));
        let skin = format!(r#"{{"nombre":"{nombre}"}}"#);
        let ajustes: &[u8] = br#"{"version":1,"skin":"mia"}"#;
        fs::write(&ruta, zip::tests::crear_zip(&[("ajustes.json", ajustes, true), ("skins/mia/skin.json", skin.as_bytes(), true)])).unwrap();
        ruta
    }

    #[test]
    fn traer_dos_veces_no_pierde_el_original() {
        let (aqui, copias) = (Temporal::new("dos"), Temporal::new("dos-copias"));
        aqui.pon("skins/mia/skin.json", br#"{"nombre":"Original"}"#);
        aqui.pon("skins/mia/apuntes.psd", b"a mano");
        let nombre = || aqui.lee("skins/mia/skin.json").unwrap();
        let uno = copia_de(&copias, "Uno");
        trae(&uno, &aqui.0, Ajustes { skin: "suya".into(), ..Default::default() }).unwrap();
        // La misma otra vez: es idéntica y no aparta nada.
        trae(&uno, &aqui.0, Ajustes { skin: "uno".into(), ..Default::default() }).unwrap();
        trae(&copia_de(&copias, "Dos"), &aqui.0, Ajustes { skin: "dos".into(), ..Default::default() }).unwrap();
        assert!(nombre().contains("Dos"));
        // Deshacer es el último, y detrás de él, los anteriores, hasta el original con todo lo suyo.
        assert_eq!(deshace(&aqui.0).unwrap().0.skin, "dos");
        assert!(nombre().contains("Uno"));
        assert_eq!(deshace(&aqui.0).unwrap().0.skin, "uno");
        assert!(nombre().contains("Uno"));
        let (ajustes, entero) = deshace(&aqui.0).unwrap();
        assert_eq!((ajustes.skin.as_str(), entero), ("suya", true));
        assert!(nombre().contains("Original"));
        assert_eq!(aqui.lee("skins/mia/apuntes.psd").as_deref(), Some("a mano"));
        assert!(!se_puede_deshacer(&aqui.0) && deshace(&aqui.0).is_err());
    }

    #[test]
    fn lo_traido_y_editado_no_se_borra_al_deshacer() {
        let (aqui, copias) = (Temporal::new("editado"), Temporal::new("editado-copias"));
        trae(&copia_de(&copias, "Uno"), &aqui.0, Ajustes::default()).unwrap();
        aqui.pon("skins/mia/skin.json", br#"{"nombre":"Editada"}"#);
        assert!(deshace(&aqui.0).unwrap().1);
        assert_eq!(aqui.lee("skins/mia/skin.json"), None);
        assert!(!se_puede_deshacer(&aqui.0));
        let mut quedan = Vec::new();
        for vez in fs::read_dir(aqui.0.join(APARTADO)).unwrap().flatten() {
            quedan.push(fs::read_to_string(vez.path().join("quitado/skins/mia/skin.json")).unwrap());
        }
        assert_eq!(quedan, [r#"{"nombre":"Editada"}"#]);
    }

    /// Lo que en Windows hace una imagen abierta: no se puede mover.
    #[cfg(unix)]
    #[test]
    fn si_no_se_puede_devolver_sigue_apartado() {
        use std::os::unix::fs::PermissionsExt;
        let (aqui, copias) = (Temporal::new("falla"), Temporal::new("falla-copias"));
        aqui.pon("skins/mia/skin.json", br#"{"nombre":"Original"}"#);
        trae(&copia_de(&copias, "Uno"), &aqui.0, Ajustes::default()).unwrap();
        let permisos = |modo| fs::set_permissions(aqui.0.join("skins"), fs::Permissions::from_mode(modo)).unwrap();
        permisos(0o555);
        let (_, entero) = deshace(&aqui.0).unwrap();
        permisos(0o755);
        assert!(!entero && se_puede_deshacer(&aqui.0));
        assert!(aqui.lee("skins/mia/skin.json").unwrap().contains("Uno"));
        // Al segundo intento vuelve.
        assert!(deshace(&aqui.0).unwrap().1);
        assert!(aqui.lee("skins/mia/skin.json").unwrap().contains("Original"));
        // Y si es traer lo que falla, todo se queda como estaba.
        permisos(0o555);
        assert!(trae(&copia_de(&copias, "Dos"), &aqui.0, Ajustes::default()).is_err());
        permisos(0o755);
        assert!(aqui.lee("skins/mia/skin.json").unwrap().contains("Original") && !se_puede_deshacer(&aqui.0));
    }

    #[test]
    fn una_copia_con_trampas_no_cambia_nada() {
        let aqui = Temporal::new("trampas");
        aqui.pon("skins/mia/skin.json", b"{}");
        let ajustes = br#"{"version":1,"opciones":{"fundido":"3"}}"#;
        let trampas: &[(&str, &[u8])] = &[
            ("../fuera.json", b"{}"),
            ("/etc/x.json", b"{}"),
            ("skins/../../x.json", b"{}"),
            ("skins\\x.json", b"{}"),
            ("skins/x/C:evil.png", b"x"),
            ("skins/x/a.sh", b"x"),
            ("skins/NUL/a.png", b"x"),
            ("skins/x/com1.png", b"x"),
            ("otra/x.json", b"{}"),
            ("cookies.txt", b"x"),
            ("skins/x/skin.json", b"{ roto"),
            ("skins/x/skin.json", br#"{"imagen":"../../cookies.png"}"#),
            ("skins/x/skin.json", br#"{"imagen":"/etc/x.png"}"#),
            ("skins/x/skin.json", br#"{"imagen":"https://malo.example/x.png"}"#),
        ];
        for (nombre, datos) in trampas {
            let ruta = aqui.0.join("trampa.zip");
            // Delante, una entrada buena: tampoco ella debe quedarse.
            let buena: (&str, &[u8], bool) = ("skins/mia/skin.json", b"{\"nombre\":\"Nueva\"}", true);
            fs::write(&ruta, zip::tests::crear_zip(&[("ajustes.json", ajustes, true), buena, (nombre, datos, false)])).unwrap();
            assert!(trae(&ruta, &aqui.0, Ajustes::default()).is_err(), "{nombre}");
            assert_eq!(aqui.lee("skins/mia/skin.json").as_deref(), Some("{}"), "{nombre}");
            assert!(!se_puede_deshacer(&aqui.0));
        }
        for malo in [&b"no es un zip"[..], &b""[..], &zip::tests::crear_zip(&[("ajustes.json", b"{", false)]), &zip::tests::crear_zip(&[("ajustes.json", b"{\"version\":9}", false)])] {
            let ruta = aqui.0.join("trampa.zip");
            fs::write(&ruta, malo).unwrap();
            assert!(trae(&ruta, &aqui.0, Ajustes::default()).is_err());
        }
    }
}
