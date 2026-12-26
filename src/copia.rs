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

use crate::historia::{almacen::dispositivo_etiqueta, fuentes::zip};

/// Opciones que van en la copia. Las que acaban en `:` son un prefijo. Una opción nueva se clasifica aquí o
/// en `SE_QUEDAN`; si no, falla una prueba.
const VIAJAN: &[&str] = &[
    "actualizar", "alAcabar", "ambiente", "ambienteMovimiento", "amplificador", "auriculares", "avisoCancion", "barra", "brillo",
    "calidad", "cancionesDetalle", "caratulaAnimada", "caratulaCalidad", "caratulas", "categorias", "cerrar", "clic", "compacto",
    "decoradoLado", "decoradoNocturno", "decoradoPresencia", "decoradoSitios", "decoradoTamano", "decoradoTranquila",
    "decoradoZona:", "descargaEfecto", "desenfoque", "detalleAlbum", "ecualizador", "ecualizadorBandas", "esquinas",
    "explorarFuente", "fichasAlbum", "fichasPlaylist", "fundido", "historia", "historial", "idioma", "inclinacion",
    "inicioProtagonista", "letraAlineacion", "letraAnimada", "letraCalidad", "letraFuente", "letraOrigen", "letraPeso",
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
}

/// Una copia de otro equipo, para la lista de Opciones.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Copia {
    pub ruta: String,
    pub equipo: String,
    pub fecha: u64,
}

/// Lo que se cambió al traer una copia, para deshacerlo.
#[derive(Default, Serialize, Deserialize)]
struct Cambio {
    ajustes: Ajustes,
    /// Elementos (`skins/x`) que han llegado y los que había en su sitio, ahora en `APARTADO`.
    llegados: Vec<String>,
    apartados: Vec<String>,
}

const APARTADO: &str = "antes-de-traer";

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
    let mut out = Vec::new();
    for carpeta in CARPETAS {
        recorre(&raiz.join(carpeta), carpeta, &mut out);
    }
    out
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
            let datos = fs::read(&ruta)?;
            total += datos.len() as u64;
            if datos.len() as u64 > ARCHIVO_MAX || total > TOTAL_MAX {
                return Err(std::io::Error::other(format!("{nombre} es demasiado grande")));
            }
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

/// Pone cada elemento de `llegada` en su sitio y aparta el que hubiera. Si uno falla, deja todo como estaba.
fn cambia(raiz: &Path, llegada: &Path, elementos: Vec<String>, antes: Ajustes) -> Result<(), String> {
    let apartado = raiz.join(APARTADO);
    let _ = fs::remove_dir_all(&apartado);
    let mut cambio = Cambio { ajustes: antes, ..Default::default() };
    let mueve = |de: PathBuf, a: PathBuf| -> std::io::Result<()> {
        if let Some(dir) = a.parent() {
            fs::create_dir_all(dir)?;
        }
        fs::rename(de, a)
    };
    let hecho = (|| {
        fs::create_dir_all(&apartado)?;
        for elemento in elementos {
            if fs::symlink_metadata(raiz.join(&elemento)).is_ok() {
                mueve(raiz.join(&elemento), apartado.join(&elemento))?;
                cambio.apartados.push(elemento.clone());
            }
            mueve(llegada.join(&elemento), raiz.join(&elemento))?;
            cambio.llegados.push(elemento);
        }
        fs::write(apartado.join("cambio.json"), serde_json::to_vec(&cambio)?)
    })();
    hecho.map_err(|error| {
        repone(raiz, &cambio);
        let _ = fs::remove_dir_all(&apartado);
        disco("traer")(error)
    })
}

/// Quita lo llegado y devuelve lo apartado.
fn repone(raiz: &Path, cambio: &Cambio) {
    let apartado = raiz.join(APARTADO);
    let borra = |ruta: PathBuf| if ruta.is_dir() { fs::remove_dir_all(ruta) } else { fs::remove_file(ruta) };
    for elemento in cambio.llegados.iter().filter(|e| elemento_valido(e)) {
        let _ = borra(raiz.join(elemento));
    }
    for elemento in cambio.apartados.iter().filter(|e| elemento_valido(e)) {
        if let Err(error) = fs::rename(apartado.join(elemento), raiz.join(elemento)) {
            eprintln!("ajustes: devolver {elemento}: {error}");
        }
    }
}

fn elemento_valido(elemento: &str) -> bool {
    elemento.split_once('/').is_some_and(|(carpeta, nombre)| CARPETAS.contains(&carpeta) && nombre_valido(nombre))
}

/// Hay una copia traída que se puede deshacer.
pub fn se_puede_deshacer(raiz: &Path) -> bool {
    raiz.join(APARTADO).join("cambio.json").is_file()
}

/// Vuelve a como estaba antes de `trae` y devuelve los ajustes de entonces.
pub fn deshace(raiz: &Path) -> Result<Ajustes, String> {
    let datos = fs::read(raiz.join(APARTADO).join("cambio.json")).map_err(ilegible)?;
    let cambio: Cambio = serde_json::from_slice(&datos).map_err(ilegible)?;
    repone(raiz, &cambio);
    let _ = fs::remove_dir_all(raiz.join(APARTADO));
    Ok(cambio.ajustes)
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
        let antes = Ajustes { skin: "suya".into(), opciones: opciones(&[("fundido", "6")]), ..Default::default() };
        let llega = trae(&ruta, &otro.0, antes.clone()).unwrap();
        assert_eq!((llega.skin.as_str(), &llega.opciones), ("mia", &opciones(&[("fundido", "3"), ("retraso:abc", "0.5")])));
        assert!(otro.lee("skins/mia/skin.json").unwrap().contains("Mía"));
        assert_eq!(otro.lee("skins/mia/propia.png"), None);
        assert!(otro.lee("skins/suya.json").is_some() && otro.lee("mascotas/gato/mascota.json").is_some());
        // Y deshacer deja todo como estaba.
        assert!(se_puede_deshacer(&otro.0));
        assert_eq!(deshace(&otro.0).unwrap(), antes);
        assert!(otro.lee("skins/mia/skin.json").unwrap().contains("Vieja"));
        assert!(otro.lee("skins/mia/propia.png").is_some() && otro.lee("mascotas/gato/mascota.json").is_none());
        assert!(!se_puede_deshacer(&otro.0) && !otro.0.join(".trayendo").exists());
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
