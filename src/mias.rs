//! Lo que escribe el propietario sobre su música, como singleton `Mias`: sus **etiquetas** (palabras suyas en
//! las canciones) y las **listas que se hacen solas** con sus reglas (ADR-46).
//!
//! Son datos suyos: `etiquetas.json` y `listas.json`, en `<config>/musicplayer/`. Se escriben de una vez en un
//! hilo, y un archivo que no se puede leer se aparta sin pisarlo. Una etiqueta se pone a la obra
//! (`clave_obra`), no al vídeo: vale para la misma canción en otra edición. Las canciones de una lista no se
//! guardan: se calculan al abrirla (`historia::analitica::reglas`).

use std::{
    collections::{HashMap, HashSet},
    fs,
    path::{Path, PathBuf},
    pin::Pin,
    sync::{LazyLock, Mutex},
    thread,
};

use cxx_qt::Threading;
use cxx_qt_lib::QString;
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};

use crate::{historia::fusion::clave_obra, ytm::Track};

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
    }

    #[auto_cxx_name]
    extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qml_singleton]
        /// Las etiquetas (JSON de `[{ nombre, cuantas }]`), por orden alfabético.
        #[qproperty(QString, etiquetas)]
        /// Las listas con reglas (JSON de `[Lista]`), en el orden en que se crearon.
        #[qproperty(QString, listas)]
        type Mias = super::MiasRust;

        /// Lee lo guardado.
        #[qinvokable]
        fn cargar(self: Pin<&mut Mias>);

        /// Las etiquetas de cada una de `pistas` (JSON de `[ytm::Track]`): JSON de `[[nombre…]…]`.
        #[qinvokable]
        fn etiquetas_de(self: &Mias, pistas: &QString) -> QString;

        /// Sitios de `pistas` que llevan `etiqueta` (JSON de `[número…]`).
        #[qinvokable]
        fn con_etiqueta(self: &Mias, pistas: &QString, etiqueta: &QString) -> QString;

        /// Pone o quita (`pon`) una etiqueta a unas canciones. Si no existe, la crea.
        #[qinvokable]
        fn etiquetar(self: Pin<&mut Mias>, pistas: &QString, etiqueta: &QString, pon: bool);

        /// Cambia el nombre de una etiqueta, también en las listas que la usan. Si ya hay otra que se llama
        /// así, se juntan.
        #[qinvokable]
        fn renombrar_etiqueta(self: Pin<&mut Mias>, vieja: &QString, nueva: &QString);

        /// Borra una etiqueta de todas sus canciones.
        #[qinvokable]
        fn borrar_etiqueta(self: Pin<&mut Mias>, nombre: &QString);

        /// Guarda una lista (JSON de `Lista`): nueva si no trae `id`. Devuelve su `id`.
        #[qinvokable]
        fn guardar_lista(self: Pin<&mut Mias>, lista: &QString) -> QString;

        #[qinvokable]
        fn borrar_lista(self: Pin<&mut Mias>, id: &QString);
    }

    impl cxx_qt::Threading for Mias {}
}

const ETIQUETAS: &str = "etiquetas.json";
const LISTAS: &str = "listas.json";
/// Lo que mide como mucho el nombre de una etiqueta o de una lista.
const NOMBRE_MAX: usize = 60;

#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Etiqueta {
    pub nombre: String,
    /// Lo justo para volver a poner cada canción.
    pub canciones: Vec<Track>,
}

/// Una lista que se hace sola. Lo que entra en ella lo lee `reglas::Lista` de aquí mismo.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Lista {
    pub id: String,
    pub nombre: String,
    pub reglas: Vec<Value>,
    pub orden: String,
    pub tope: u32,
    /// La carátula de la primera al guardarla, para su tarjeta.
    pub thumb: String,
}

#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
struct ArchivoEtiquetas {
    version: u32,
    etiquetas: Vec<Etiqueta>,
}

#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
struct ArchivoListas {
    version: u32,
    listas: Vec<Lista>,
}

/// Las dos cosas juntas: así van también en la copia de los ajustes (`copia.rs`).
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Mio {
    pub etiquetas: Vec<Etiqueta>,
    pub listas: Vec<Lista>,
}

static MIO: LazyLock<Mutex<Mio>> = LazyLock::new(|| Mutex::new(dir().map(|dir| lee(&dir)).unwrap_or_default()));

fn dir() -> Option<PathBuf> {
    dirs::config_dir().map(|dir| dir.join("musicplayer"))
}

/// Archivos que no se han podido leer ni apartar: en esta sesión no se escribe encima.
static INTOCABLES: Mutex<Vec<PathBuf>> = Mutex::new(Vec::new());

/// Lo guardado en `ruta`. Si está pero no se puede leer o entender, se aparta; y si ni eso, no se toca.
fn lee_archivo<T: Default + for<'a> Deserialize<'a>>(ruta: &Path) -> T {
    let leido = match fs::read_to_string(ruta) {
        // Solo esto es «aún no hay».
        Err(error) if error.kind() == std::io::ErrorKind::NotFound => return T::default(),
        Err(error) => Err(error.to_string()),
        Ok(texto) => serde_json::from_str(&texto).map_err(|error| error.to_string()),
    };
    leido.unwrap_or_else(|error| {
        eprintln!("{} ilegible, se aparta: {error}", ruta.display());
        // `symlink_metadata`: algo que no se deja mirar tampoco está libre.
        let libre = |otro: &PathBuf| fs::symlink_metadata(otro).is_err_and(|e| e.kind() == std::io::ErrorKind::NotFound);
        let apartado = (1..1000).map(|n| ruta.with_extension(format!("json.roto{n}"))).find(libre);
        if let Err(error) = apartado.ok_or_else(|| std::io::Error::other("no hay sitio")).and_then(|otro| fs::rename(ruta, otro)) {
            eprintln!("{} no se puede apartar; no se escribirá encima: {error}", ruta.display());
            if let Ok(mut intocables) = INTOCABLES.lock() {
                intocables.push(ruta.to_owned());
            }
        }
        T::default()
    })
}

fn lee(dir: &Path) -> Mio {
    Mio {
        etiquetas: lee_archivo::<ArchivoEtiquetas>(&dir.join(ETIQUETAS)).etiquetas,
        listas: lee_archivo::<ArchivoListas>(&dir.join(LISTAS)).listas,
    }
}

fn clave(pista: &Track) -> String {
    clave_obra(&pista.artist, &pista.title)
}

/// Un nombre como se guarda: sin espacios de sobra ni caracteres raros. `None` si no queda nada.
fn nombre_limpio(nombre: &str) -> Option<String> {
    let limpio = nombre.split_whitespace().collect::<Vec<_>>().join(" ");
    let limpio: String = limpio.chars().filter(|c| !c.is_control()).take(NOMBRE_MAX).collect();
    (!limpio.is_empty()).then_some(limpio)
}

impl Mio {
    fn etiqueta(&self, nombre: &str) -> Option<&Etiqueta> {
        self.etiquetas.iter().find(|e| igual(&e.nombre, nombre))
    }

    fn ordena(&mut self) {
        self.etiquetas.sort_by_cached_key(|e| e.nombre.to_lowercase());
    }

    fn etiqueta_a(&mut self, pistas: &[Track], nombre: &str, pon: bool) {
        let claves: HashSet<String> = pistas.iter().map(clave).collect();
        let sitio = self.etiquetas.iter().position(|e| igual(&e.nombre, nombre));
        if !pon {
            if let Some(sitio) = sitio {
                self.etiquetas[sitio].canciones.retain(|t| !claves.contains(&clave(t)));
            }
            return;
        }
        let Some(nombre) = nombre_limpio(nombre) else { return };
        let sitio = sitio.unwrap_or_else(|| {
            self.etiquetas.push(Etiqueta { nombre, canciones: Vec::new() });
            self.etiquetas.len() - 1
        });
        let etiqueta = &mut self.etiquetas[sitio];
        let mut ya: HashSet<String> = etiqueta.canciones.iter().map(clave).collect();
        for pista in pistas {
            if ya.insert(clave(pista)) {
                etiqueta.canciones.push(para_guardar(pista));
            }
        }
        self.ordena();
    }

    fn renombra(&mut self, vieja: &str, nueva: &str) {
        let Some(nueva) = nombre_limpio(nueva) else { return };
        let Some(sitio) = self.etiquetas.iter().position(|e| igual(&e.nombre, vieja)) else { return };
        let suyas = self.etiquetas.remove(sitio);
        // Si ya hay otra con ese nombre, se juntan.
        let nombre = self.etiqueta(&nueva).map_or(nueva, |otra| otra.nombre.clone());
        if self.etiqueta(&nombre).is_none() {
            self.etiquetas.push(Etiqueta { nombre: nombre.clone(), canciones: Vec::new() });
        }
        self.etiqueta_a(&suyas.canciones, &nombre, true);
        for regla in self.listas.iter_mut().flat_map(|lista| &mut lista.reglas) {
            if regla["que"] == "etiqueta" && regla["valor"].as_str().is_some_and(|valor| igual(valor, vieja)) {
                regla["valor"] = json!(nombre);
            }
        }
    }

    /// Añade lo que trae `otro` sin quitar ni cambiar nada de lo que hay, y devuelve lo añadido, para
    /// `quita`. Una lista que en los dos se llama igual por dentro (`id`) y ha cambiado entra aparte.
    fn fusiona(&mut self, otro: Mio) -> Mio {
        let mut nuevo = Mio::default();
        for etiqueta in otro.etiquetas {
            let Some(nombre) = nombre_limpio(&etiqueta.nombre) else { continue };
            let ya: HashSet<String> = self.etiqueta(&nombre).map(|e| e.canciones.iter().map(clave).collect()).unwrap_or_default();
            let faltan: Vec<Track> = etiqueta.canciones.into_iter().filter(|t| !ya.contains(&clave(t))).collect();
            if !faltan.is_empty() || self.etiqueta(&nombre).is_none() {
                self.etiqueta_a(&faltan, &nombre, true);
                nuevo.etiquetas.push(Etiqueta { nombre, canciones: faltan });
            }
        }
        for mut lista in otro.listas {
            if nombre_limpio(&lista.nombre).is_none() || self.listas.iter().any(|mia| Lista { id: lista.id.clone(), thumb: lista.thumb.clone(), ..mia.clone() } == lista) {
                continue;
            }
            if self.listas.iter().any(|mia| mia.id == lista.id) {
                lista.id = nuevo_id();
            }
            self.listas.push(lista.clone());
            nuevo.listas.push(lista);
        }
        nuevo
    }

    /// Quita lo que añadió `fusiona`, salvo lo que se haya cambiado después.
    fn quita(&mut self, nuevo: &Mio) {
        for etiqueta in &nuevo.etiquetas {
            self.etiqueta_a(&etiqueta.canciones, &etiqueta.nombre, false);
            // La que llegó entera y se queda sin nada, fuera.
            self.etiquetas.retain(|e| !igual(&e.nombre, &etiqueta.nombre) || !e.canciones.is_empty());
        }
        self.listas.retain(|lista| !nuevo.listas.contains(lista));
    }
}

fn igual(a: &str, b: &str) -> bool {
    a.to_lowercase() == b.to_lowercase()
}

/// Lo que se guarda de una canción: sin lo que solo vale en su lista ni una carátula de este equipo.
fn para_guardar(pista: &Track) -> Track {
    Track {
        set_video_id: String::new(),
        seccion: String::new(),
        invitada: None,
        thumb: crate::descargas::miniatura_publica(&pista.video_id, &pista.thumb),
        ..pista.clone()
    }
}

fn nuevo_id() -> String {
    static CUENTA: std::sync::atomic::AtomicU32 = std::sync::atomic::AtomicU32::new(0);
    let ahora = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_or(0, |d| d.as_micros());
    format!("l{ahora:x}{:x}", CUENTA.fetch_add(1, std::sync::atomic::Ordering::Relaxed))
}

/// Canciones de una etiqueta. La llama el hilo de la historia.
pub fn canciones_de(etiqueta: &str) -> Vec<Track> {
    MIO.lock().ok().and_then(|mio| mio.etiqueta(etiqueta).map(|e| e.canciones.clone())).unwrap_or_default()
}

/// Todo, para la copia de los ajustes.
pub fn todo() -> Mio {
    MIO.lock().map(|mio| mio.clone()).unwrap_or_default()
}

/// Añade lo de otro equipo y devuelve lo que era nuevo.
pub fn fusiona(otro: Mio) -> Mio {
    let nuevo = MIO.lock().map(|mut mio| mio.fusiona(otro)).unwrap_or_default();
    escribe();
    nuevo
}

/// Deshace `fusiona`.
pub fn quita(nuevo: &Mio) {
    if let Ok(mut mio) = MIO.lock() {
        mio.quita(nuevo);
    }
    escribe();
}

/// Lo último de cada archivo, por escribir, y si hay un hilo en ello.
static PENDIENTE: Mutex<(bool, bool)> = Mutex::new((false, false));

/// Escribe los dos archivos en un hilo; si cambian mientras tanto, otra vez.
fn escribe() {
    let Ok(mut pendiente) = PENDIENTE.lock() else { return };
    pendiente.0 = true;
    if std::mem::replace(&mut pendiente.1, true) {
        return;
    }
    thread::spawn(|| loop {
        let Ok(mut pendiente) = PENDIENTE.lock() else { return };
        if !std::mem::take(&mut pendiente.0) {
            pendiente.1 = false;
            return;
        }
        drop(pendiente);
        if let Some(dir) = dir() {
            guarda(&dir, &todo());
        }
    });
}

fn guarda(dir: &Path, mio: &Mio) {
    let archivos = [
        (ETIQUETAS, serde_json::to_string(&ArchivoEtiquetas { version: 1, etiquetas: mio.etiquetas.clone() })),
        (LISTAS, serde_json::to_string(&ArchivoListas { version: 1, listas: mio.listas.clone() })),
    ];
    for (nombre, texto) in archivos {
        let ruta = dir.join(nombre);
        let Ok(texto) = texto else { continue };
        if INTOCABLES.lock().map_or(true, |intocables| intocables.contains(&ruta)) {
            continue;
        }
        if fs::read_to_string(&ruta).is_ok_and(|actual| actual == texto) {
            continue;
        }
        if let Err(error) = crate::settings::write_atomic(&ruta, &texto) {
            eprintln!("guardar en {}: {error}", ruta.display());
        }
    }
}

#[derive(Default)]
pub struct MiasRust {
    etiquetas: QString,
    listas: QString,
}

fn pistas_de(json: &QString) -> Vec<Track> {
    serde_json::from_str(&json.to_string()).unwrap_or_default()
}

impl qobject::Mias {
    fn publica(mut self: Pin<&mut Self>) {
        let mio = todo();
        let etiquetas: Vec<Value> = mio.etiquetas.iter().map(|e| json!({ "nombre": e.nombre, "cuantas": e.canciones.len() })).collect();
        self.as_mut().set_etiquetas(QString::from(&Value::from(etiquetas).to_string()));
        self.set_listas(QString::from(&serde_json::to_string(&mio.listas).unwrap_or_default()));
    }

    fn cargar(self: Pin<&mut Self>) {
        let qt = self.qt_thread();
        // La primera vez lee el disco: en un hilo.
        thread::spawn(move || {
            let _ = todo();
            let _ = qt.queue(|mias| mias.publica());
        });
    }

    /// Cambia algo, lo publica y lo guarda.
    fn cambia(self: Pin<&mut Self>, cambio: impl FnOnce(&mut Mio)) {
        if let Ok(mut mio) = MIO.lock() {
            cambio(&mut mio);
        }
        escribe();
        self.publica();
    }

    fn etiquetas_de(&self, pistas: &QString) -> QString {
        let Ok(mio) = MIO.lock() else { return QString::from("[]") };
        let mut por_obra: HashMap<String, Vec<&str>> = HashMap::new();
        for etiqueta in &mio.etiquetas {
            for pista in &etiqueta.canciones {
                por_obra.entry(clave(pista)).or_default().push(&etiqueta.nombre);
            }
        }
        let suyas: Vec<Vec<&str>> = pistas_de(pistas).iter().map(|t| por_obra.get(&clave(t)).cloned().unwrap_or_default()).collect();
        QString::from(&serde_json::to_string(&suyas).unwrap_or_default())
    }

    fn con_etiqueta(&self, pistas: &QString, etiqueta: &QString) -> QString {
        let claves: HashSet<String> = canciones_de(&etiqueta.to_string()).iter().map(clave).collect();
        let sitios: Vec<usize> =
            pistas_de(pistas).iter().enumerate().filter(|(_, t)| claves.contains(&clave(t))).map(|(i, _)| i).collect();
        QString::from(&serde_json::to_string(&sitios).unwrap_or_default())
    }

    fn etiquetar(self: Pin<&mut Self>, pistas: &QString, etiqueta: &QString, pon: bool) {
        let (pistas, etiqueta) = (pistas_de(pistas), etiqueta.to_string());
        self.cambia(|mio| mio.etiqueta_a(&pistas, &etiqueta, pon));
    }

    fn renombrar_etiqueta(self: Pin<&mut Self>, vieja: &QString, nueva: &QString) {
        let (vieja, nueva) = (vieja.to_string(), nueva.to_string());
        self.cambia(|mio| mio.renombra(&vieja, &nueva));
    }

    fn borrar_etiqueta(self: Pin<&mut Self>, nombre: &QString) {
        let nombre = nombre.to_string();
        self.cambia(|mio| mio.etiquetas.retain(|e| !igual(&e.nombre, &nombre)));
    }

    fn guardar_lista(self: Pin<&mut Self>, lista: &QString) -> QString {
        let Ok(mut lista) = serde_json::from_str::<Lista>(&lista.to_string()) else { return QString::default() };
        let Some(nombre) = nombre_limpio(&lista.nombre) else { return QString::default() };
        lista.nombre = nombre;
        if lista.id.is_empty() {
            lista.id = nuevo_id();
        }
        let id = QString::from(&lista.id);
        self.cambia(|mio| match mio.listas.iter_mut().find(|otra| otra.id == lista.id) {
            Some(otra) => *otra = lista,
            None => mio.listas.push(lista),
        });
        id
    }

    fn borrar_lista(self: Pin<&mut Self>, id: &QString) {
        let id = id.to_string();
        self.cambia(|mio| mio.listas.retain(|lista| lista.id != id));
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn pista(id: &str, titulo: &str) -> Track {
        Track { video_id: id.into(), title: titulo.into(), artist: "Los Faros".into(), ..Default::default() }
    }

    fn nombres(mio: &Mio) -> Vec<(&str, usize)> {
        mio.etiquetas.iter().map(|e| (e.nombre.as_str(), e.canciones.len())).collect()
    }

    #[test]
    fn etiquetar_vale_para_la_obra() {
        let mut mio = Mio::default();
        mio.etiqueta_a(&[pista("a", "Marea baja"), pista("b", "Hora punta")], "  con   mamá ", true);
        // La misma en otra edición no entra dos veces, y el nombre no distingue mayúsculas.
        mio.etiqueta_a(&[pista("a2", "Marea baja (Remastered)")], "Con Mamá", true);
        mio.etiqueta_a(&[pista("a", "Marea baja")], "Gimnasio", true);
        assert_eq!(nombres(&mio), [("con mamá", 2), ("Gimnasio", 1)]);
        mio.etiqueta_a(&[pista("a2", "Marea baja")], "con mamá", false);
        assert_eq!(nombres(&mio), [("con mamá", 1), ("Gimnasio", 1)]);
        mio.etiqueta_a(&[pista("a", "Marea baja")], " \n ", true);
        assert_eq!(mio.etiquetas.len(), 2);
        // Lo que solo vale en su lista no se guarda.
        let suya = Track { set_video_id: "fila".into(), seccion: "2024-11".into(), ..pista("c", "Otra") };
        mio.etiqueta_a(&[suya], "Gimnasio", true);
        assert_eq!(mio.etiqueta("gimnasio").unwrap().canciones[1], pista("c", "Otra"));
    }

    #[test]
    fn renombrar_junta_y_llega_a_las_reglas() {
        let regla = |valor: &str| json!({ "que": "etiqueta", "modo": "si", "valor": valor });
        let mut mio = Mio { listas: vec![Lista { id: "1".into(), nombre: "L".into(), reglas: vec![regla("gym"), regla("otra")], ..Default::default() }], ..Default::default() };
        mio.etiqueta_a(&[pista("a", "Una"), pista("b", "Dos")], "gym", true);
        mio.etiqueta_a(&[pista("b", "Dos"), pista("c", "Tres")], "Gimnasio", true);
        mio.renombra("gym", "gimnasio");
        assert_eq!(nombres(&mio), [("Gimnasio", 3)]);
        assert_eq!(mio.listas[0].reglas, [regla("Gimnasio"), regla("otra")]);
        // Solo cambia las mayúsculas.
        mio.renombra("Gimnasio", "GIMNASIO");
        assert_eq!(nombres(&mio), [("GIMNASIO", 3)]);
        mio.renombra("GIMNASIO", "  ");
        assert_eq!(nombres(&mio), [("GIMNASIO", 3)]);
    }

    #[test]
    fn fusionar_suma_y_deshacer_quita_solo_lo_sumado() {
        let lista = |id: &str, nombre: &str| Lista { id: id.into(), nombre: nombre.into(), ..Default::default() };
        let mut mio = Mio { listas: vec![lista("1", "Mía"), lista("2", "Igual")], ..Default::default() };
        mio.etiqueta_a(&[pista("a", "Una")], "gym", true);
        let antes = mio.clone();
        let mut otro = Mio { listas: vec![lista("1", "Cambiada allí"), lista("2", "Igual"), lista("3", "Nueva")], ..Default::default() };
        otro.etiqueta_a(&[pista("a", "Una"), pista("b", "Dos")], "Gym", true);
        otro.etiqueta_a(&[pista("c", "Tres")], "openings", true);
        let nuevo = mio.fusiona(otro.clone());
        assert_eq!(nombres(&mio), [("gym", 2), ("openings", 1)]);
        let nombres_listas: Vec<&str> = mio.listas.iter().map(|l| l.nombre.as_str()).collect();
        assert_eq!(nombres_listas, ["Mía", "Igual", "Cambiada allí", "Nueva"]);
        assert_eq!(mio.listas.iter().map(|l| &l.id).collect::<HashSet<_>>().len(), 4);
        // Traer lo mismo otra vez no añade nada.
        assert_eq!(mio.fusiona(otro), Mio::default());
        // Lo que se etiqueta después se queda al deshacer.
        mio.etiqueta_a(&[pista("d", "Cuatro")], "openings", true);
        mio.quita(&nuevo);
        assert_eq!(nombres(&mio), [("gym", 1), ("openings", 1)]);
        assert_eq!(mio.listas, antes.listas);
    }

    #[cfg(unix)]
    #[test]
    fn lo_que_no_se_puede_apartar_no_se_pisa() {
        use std::os::unix::fs::PermissionsExt;
        let dir = std::env::temp_dir().join(format!("mp-mias-intocable-{}", std::process::id()));
        fs::create_dir_all(&dir).unwrap();
        fs::write(dir.join(ETIQUETAS), [0xff]).unwrap();
        let permisos = |modo| fs::set_permissions(&dir, fs::Permissions::from_mode(modo)).unwrap();
        // Con la carpeta de solo lectura no se puede renombrar.
        permisos(0o500);
        assert_eq!(lee(&dir), Mio::default());
        permisos(0o700);
        let mut mio = Mio { listas: vec![Lista { id: "1".into(), nombre: "L".into(), ..Default::default() }], ..Default::default() };
        mio.etiqueta_a(&[pista("a", "Una")], "gym", true);
        guarda(&dir, &mio);
        assert_eq!(fs::read(dir.join(ETIQUETAS)).unwrap(), [0xff]);
        // La otra, que estaba bien, sí se guarda.
        assert!(fs::read_to_string(dir.join(LISTAS)).unwrap().contains("\"L\""));
        fs::remove_dir_all(dir).unwrap();
    }

    #[test]
    fn se_guarda_y_un_archivo_roto_se_aparta() {
        let dir = std::env::temp_dir().join(format!("mp-mias-{}", std::process::id()));
        fs::create_dir_all(&dir).unwrap();
        let mut mio = Mio { listas: vec![Lista { id: "1".into(), nombre: "L".into(), reglas: vec![json!({ "que": "futura", "x": 1 })], ..Default::default() }], ..Default::default() };
        mio.etiqueta_a(&[pista("a", "Una")], "gym", true);
        guarda(&dir, &mio);
        assert_eq!(lee(&dir), mio);
        fs::write(dir.join(ETIQUETAS), "{ roto").unwrap();
        let queda = lee(&dir);
        assert!(queda.etiquetas.is_empty() && queda.listas == mio.listas);
        assert_eq!(fs::read_to_string(dir.join("etiquetas.json.roto1")).unwrap(), "{ roto");
        // Bytes que no son texto: tampoco se pisan.
        fs::write(dir.join(ETIQUETAS), [b'{', 0xff, 0xfe]).unwrap();
        assert!(lee(&dir).etiquetas.is_empty());
        assert_eq!(fs::read(dir.join("etiquetas.json.roto2")).unwrap(), [b'{', 0xff, 0xfe]);
        guarda(&dir, &mio);
        assert_eq!(lee(&dir), mio);
        fs::remove_dir_all(dir).unwrap();
    }
}
