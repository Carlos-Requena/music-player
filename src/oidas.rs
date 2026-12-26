//! Lo que vas oyendo: las canciones escuchadas de verdad se guardan solas para que, la próxima vez, suenen
//! al momento y sin red (ADR-43).
//!
//! No son descargas (`descargas.rs`): van en `<caché>/musicplayer/oidas/`, con un tope (opción
//! `guardarOido`), y se borran solas las que llevan más tiempo sin sonar. `Player` avisa al acabar cada
//! escucha (`escuchada`) y un único hilo baja el audio con la URL que ya había resuelta: si no la hay, no
//! se pide otra. `resolver::cached` da el archivo después de mirar en las descargas y antes que en la red.

use std::{
    collections::VecDeque,
    fs,
    path::{Path, PathBuf},
    sync::{
        atomic::{AtomicU64, Ordering},
        Condvar, LazyLock, Mutex,
    },
    thread,
    time::Duration,
};

use serde::{Deserialize, Serialize};

use crate::{
    descargas::{self, Guardada},
    resolver,
    ytm::Track,
};

const GB: u64 = 1024 * 1024 * 1024;
/// Tope por defecto.
const POR_DEFECTO: u64 = 2 * GB;
/// Lo que se espera tras acabar una canción: la siguiente va primero.
const ESPERA: Duration = Duration::from_secs(4);
/// Canciones a la espera de guardarse como mucho; con más, sobran las más antiguas.
const COLA: usize = 6;
/// Cada escucha de más cuenta como haber sonado estos segundos más tarde (una semana), hasta `PRORROGAS`.
const PRORROGA: u64 = 7 * 24 * 3600;
const PRORROGAS: u32 = 10;

#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct Oida {
    #[serde(flatten)]
    pub cancion: Guardada,
    pub veces: u32,
    /// La última vez que sonó (segundos desde 1970).
    pub ultima: u64,
    /// Calidad Premium.
    pub premium: bool,
}

/// Una canción por guardar.
struct Pendiente {
    pista: Track,
    url: String,
    /// La que publicó el reproductor (JSON), si la había.
    letra: String,
}

#[derive(Default)]
struct Estado {
    cargado: bool,
    oidas: Vec<Oida>,
    pendientes: VecDeque<Pendiente>,
    trabajando: bool,
    /// Cambios del índice sin escribir.
    sucio: bool,
    /// El disco no admite más: no se insiste hasta que cambie el tope o se vacíe.
    lleno: bool,
    /// La que suena: no se borra.
    suena: String,
}

static ESTADO: LazyLock<Mutex<Estado>> = LazyLock::new(Default::default);
/// Tope en bytes; 0, no se guarda nada.
static TOPE: AtomicU64 = AtomicU64::new(POR_DEFECTO);
/// Cambia cuando se quita algo de la lista: la interfaz la relee si la está enseñando (`espera_cambio`). Lo que
/// se añade solo no avisa: con la sección a la vista, la lista daría un salto a cada canción.
static VERSION: (Mutex<u64>, Condvar) = (Mutex::new(1), Condvar::new());

/// La lista ha cambiado, o quien la miraba ya no la mira.
pub fn avisa() {
    if let Ok(mut version) = VERSION.0.lock() {
        *version += 1;
    }
    VERSION.1.notify_all();
}

/// Espera a que la versión no sea `vista` y la devuelve. Desde un hilo.
pub fn espera_cambio(vista: u64) -> u64 {
    let Ok(version) = VERSION.0.lock() else { return vista + 1 };
    VERSION.1.wait_while(version, |version| *version == vista).map_or(vista + 1, |version| *version)
}

/// Opción `guardarOido`: «no» o los GB. Con `recorta`, borra ya lo que pase del tope, en un hilo.
pub fn set_tope(valor: &str, recorta: bool) {
    let tope = tope_de(valor);
    TOPE.store(tope, Ordering::Relaxed);
    if recorta {
        con_estado(|e| {
            e.lleno = false;
            e.sucio = true;
        });
        trabaja();
    }
}

fn tope_de(valor: &str) -> u64 {
    match valor {
        "no" => 0,
        "" => POR_DEFECTO,
        gigas => gigas.parse::<u64>().map_or(POR_DEFECTO, |gigas| gigas.min(100) * GB),
    }
}

fn carpeta() -> Option<PathBuf> {
    dirs::cache_dir().map(|dir| dir.join("musicplayer").join("oidas"))
}

fn ahora() -> u64 {
    std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_or(0, |d| d.as_secs())
}

/// Las del índice que siguen enteras en `dir`, y borra de la carpeta lo que no sea de ninguna (una
/// descarga a medias). Un índice roto no importa: es caché.
fn lee(dir: &Path) -> Vec<Oida> {
    let mut oidas: Vec<Oida> =
        fs::read_to_string(dir.join("indice.json")).ok().and_then(|texto| serde_json::from_str(&texto).ok()).unwrap_or_default();
    oidas.retain(|o| entera(dir, o));
    for entrada in fs::read_dir(dir).into_iter().flatten().flatten() {
        let nombre = entrada.file_name().to_string_lossy().into_owned();
        let id = nombre.split('.').next().unwrap_or_default();
        if nombre != "indice.json" && !oidas.iter().any(|o| o.cancion.video_id == id) {
            let _ = fs::remove_file(entrada.path());
        }
    }
    oidas
}

/// El audio está y mide lo que debe.
fn entera(dir: &Path, o: &Oida) -> bool {
    descargas::valido(&o.cancion.video_id)
        && !o.cancion.archivo.contains(['/', '\\'])
        && o.cancion.archivo.starts_with(&o.cancion.video_id)
        && fs::metadata(dir.join(&o.cancion.archivo)).is_ok_and(|meta| meta.is_file() && meta.len() == o.cancion.bytes)
}

fn con_estado<R>(f: impl FnOnce(&mut Estado) -> R) -> Option<R> {
    let mut estado = ESTADO.lock().ok()?;
    if !estado.cargado {
        estado.cargado = true;
        estado.oidas = carpeta().map(|dir| lee(&dir)).unwrap_or_default();
    }
    Some(f(&mut estado))
}

/// Lee el índice. Toca el disco: desde un hilo, al arrancar.
pub fn carga() {
    con_estado(|_| ());
}

fn borra(dir: &Path, o: &Oida) {
    for nombre in [o.cancion.archivo.clone(), format!("{}.jpg", o.cancion.video_id), format!("{}.letra.json", o.cancion.video_id)] {
        let _ = fs::remove_file(dir.join(nombre));
    }
}

/// Ruta del audio guardado de `video_id` y si es Premium. Si falta o no está entero, se olvida.
pub fn archivo(video_id: &str) -> Option<(String, bool)> {
    let dir = carpeta()?;
    con_estado(|e| {
        let sitio = e.oidas.iter().position(|o| o.cancion.video_id == video_id)?;
        if entera(&dir, &e.oidas[sitio]) {
            let o = &e.oidas[sitio];
            return Some((dir.join(&o.cancion.archivo).to_string_lossy().into_owned(), o.premium));
        }
        e.oidas.remove(sitio);
        e.sucio = true;
        avisa();
        None
    })?
}

/// `ruta` es de una canción guardada aquí.
pub fn es_suya(ruta: &str) -> bool {
    carpeta().is_some_and(|dir| Path::new(ruta).starts_with(dir))
}

/// mpv no ha podido con el archivo: se borra y la canción vuelve a ir por la red.
pub fn descarta(video_id: &str) {
    let Some(dir) = carpeta() else { return };
    con_estado(|e| {
        e.oidas.retain(|o| {
            let fuera = o.cancion.video_id == video_id;
            if fuera {
                borra(&dir, o);
            }
            !fuera
        });
        e.sucio = true;
        avisa();
    });
    trabaja();
}

pub fn sonoridad(video_id: &str) -> Option<f64> {
    con_estado(|e| e.oidas.iter().find(|o| o.cancion.video_id == video_id).and_then(|o| o.cancion.sonoridad))?
}

pub fn letra(video_id: &str) -> Option<String> {
    con_estado(|e| e.oidas.iter().any(|o| o.cancion.video_id == video_id)).filter(|esta| *esta)?;
    fs::read_to_string(carpeta()?.join(format!("{video_id}.letra.json"))).ok()
}

/// Miniatura de internet de una canción guardada.
pub fn miniatura(video_id: &str) -> Option<String> {
    con_estado(|e| e.oidas.iter().find(|o| o.cancion.video_id == video_id).map(|o| o.cancion.thumb.clone()))?
}

/// Empieza a sonar `video_id`: mientras suene no se borra.
pub fn suena(video_id: &str) {
    if let Ok(mut estado) = ESTADO.lock() {
        estado.suena = video_id.to_owned();
    }
}

/// Se ha escuchado `pista` de verdad (la misma regla que Last.fm; ni incógnito ni una muestra). Si ya está,
/// se apunta la escucha; si no, se guarda con la URL que tenga el resolutor. No espera a nada.
pub fn escuchada(pista: &Track, letra: &str) {
    if TOPE.load(Ordering::Relaxed) == 0 || !descargas::valido(&pista.video_id) || descargas::archivo(&pista.video_id).is_some() {
        return;
    }
    let url = resolver::fresca(&pista.video_id);
    let hay = con_estado(|e| {
        let guardada = e.oidas.iter_mut().find(|o| o.cancion.video_id == pista.video_id);
        let mejora = guardada.as_ref().is_none_or(|o| !o.premium && url.as_deref().is_some_and(resolver::is_premium));
        if let Some(o) = guardada {
            o.veces += 1;
            o.ultima = ahora();
            e.sucio = true;
        }
        if let Some(url) = url.filter(|_| mejora && !e.lleno) {
            e.pendientes.retain(|p| p.pista.video_id != pista.video_id);
            e.pendientes.push_back(Pendiente { pista: pista.clone(), url, letra: letra.to_owned() });
            if e.pendientes.len() > COLA {
                e.pendientes.pop_front();
            }
        }
        e.sucio || !e.pendientes.is_empty()
    });
    if hay == Some(true) {
        trabaja();
    }
}

/// Las que sobran para no pasar de `tope`, de la que menos falta hace a la que más.
fn sobran(oidas: &[Oida], tope: u64, suena: &str) -> Vec<String> {
    let mut total: u64 = oidas.iter().map(|o| o.cancion.bytes).sum();
    let mut orden: Vec<&Oida> = oidas.iter().filter(|o| o.cancion.video_id != suena).collect();
    orden.sort_by_key(|o| o.ultima + u64::from(o.veces.saturating_sub(1).min(PRORROGAS)) * PRORROGA);
    let mut fuera = Vec::new();
    for o in orden {
        if total <= tope {
            break;
        }
        total -= o.cancion.bytes;
        fuera.push(o.cancion.video_id.clone());
    }
    fuera
}

/// Recorta hasta el tope y escribe el índice. El disco se toca sin el candado: el hilo de Qt también lo
/// pide.
fn ordena() {
    let Some(dir) = carpeta() else { return };
    let hecho = con_estado(|e| {
        let fuera = sobran(&e.oidas, TOPE.load(Ordering::Relaxed), &e.suena);
        let (borradas, quedan) = std::mem::take(&mut e.oidas).into_iter().partition(|o: &Oida| fuera.contains(&o.cancion.video_id));
        e.oidas = quedan;
        e.sucio = false;
        (borradas, serde_json::to_vec(&e.oidas).unwrap_or_default(), e.oidas.is_empty())
    });
    let Some((borradas, texto, nada)): Option<(Vec<Oida>, _, _)> = hecho else { return };
    for o in &borradas {
        borra(&dir, o);
    }
    if nada && !dir.is_dir() {
        return;
    }
    if let Err(error) = fs::create_dir_all(&dir).and_then(|()| descargas::escribe(&dir.join("indice.json"), &texto)) {
        eprintln!("oídas: guardar el índice: {error}");
    }
}

/// Arranca el hilo que guarda, si no está ya en marcha.
fn trabaja() {
    let arranca = con_estado(|e| !std::mem::replace(&mut e.trabajando, true));
    if arranca != Some(true) {
        return;
    }
    thread::spawn(|| loop {
        if con_estado(|e| e.sucio) == Some(true) {
            ordena();
        }
        let siguiente = con_estado(|e| {
            e.trabajando = e.sucio || !e.pendientes.is_empty();
            e.trabajando
        });
        if siguiente != Some(true) {
            return;
        }
        if con_estado(|e| !e.pendientes.is_empty()) == Some(true) {
            thread::sleep(ESPERA);
        }
        let Some(Some(pendiente)) = con_estado(|e| e.pendientes.pop_front()) else { continue };
        if TOPE.load(Ordering::Relaxed) == 0 {
            continue;
        }
        let resultado = guarda(&pendiente);
        con_estado(|e| match resultado {
            Ok(mut nueva) => {
                e.sucio = true;
                // Descargada mientras tanto: esta sobra.
                if descargas::archivo(&nueva.cancion.video_id).is_some() {
                    if let Some(dir) = carpeta() {
                        borra(&dir, &nueva);
                    }
                    return;
                }
                if let Some(sitio) = e.oidas.iter().position(|o| o.cancion.video_id == nueva.cancion.video_id) {
                    let vieja = e.oidas.remove(sitio);
                    nueva.veces = vieja.veces;
                    if let Some(dir) = carpeta().filter(|_| vieja.cancion.archivo != nueva.cancion.archivo) {
                        let _ = fs::remove_file(dir.join(&vieja.cancion.archivo));
                    }
                }
                e.oidas.push(nueva);
            }
            Err(descargas::Fallo::SinSitio(error)) => {
                eprintln!("oídas: {error}; no se guardan más por ahora");
                e.lleno = true;
                e.pendientes.clear();
            }
            Err(descargas::Fallo::Imposible(error) | descargas::Fallo::Pasajero(error)) => {
                eprintln!("oídas: «{}»: {error}", pendiente.pista.title);
            }
        });
    });
}

/// Baja el audio con la URL que ya había, y con él su carátula y la letra que ya se tenía.
fn guarda(Pendiente { pista, url, letra }: &Pendiente) -> Result<Oida, descargas::Fallo> {
    let dir = carpeta().ok_or_else(|| descargas::Fallo::Imposible("no hay carpeta de caché".into()))?;
    fs::create_dir_all(&dir).map_err(|e| descargas::Fallo::SinSitio(e.to_string()))?;
    let id = &pista.video_id;
    let cancion = descargas::baja_audio(pista, url, &dir, &mut |_| true)?;
    if pista.thumb.starts_with("https://") {
        descargas::baja_imagen(&pista.thumb, &dir.join(format!("{id}.jpg")));
    }
    if letra.len() > 2 {
        let _ = descargas::escribe(&dir.join(format!("{id}.letra.json")), letra.as_bytes());
    }
    Ok(Oida { cancion, veces: 1, ultima: ahora(), premium: resolver::is_premium(url) })
}

/// Pasa la canción a `destino` (las descargas) sin bajarla otra vez. Se queda allí con su nombre; la
/// carátula y la letra, también si estaban.
pub fn cede(video_id: &str, destino: &Path) -> Option<Guardada> {
    let dir = carpeta()?;
    let cedida = con_estado(|e| {
        let sitio = e.oidas.iter().position(|o| o.cancion.video_id == video_id && entera(&dir, o))?;
        let cancion = e.oidas[sitio].cancion.clone();
        let parcial = destino.join(format!("{video_id}.parcial"));
        // La caché y los datos pueden estar en discos distintos.
        if fs::rename(dir.join(&cancion.archivo), &parcial).is_err() {
            fs::copy(dir.join(&cancion.archivo), &parcial).ok().filter(|bytes| *bytes == cancion.bytes)?;
        }
        fs::rename(&parcial, destino.join(&cancion.archivo)).ok()?;
        for resto in ["jpg", "letra.json"] {
            let nombre = format!("{video_id}.{resto}");
            let _ = fs::copy(dir.join(&nombre), destino.join(&nombre));
        }
        let o = e.oidas.remove(sitio);
        borra(&dir, &o);
        e.sucio = true;
        avisa();
        Some(cancion)
    })?;
    trabaja();
    cedida
}

/// La calidad de la guardada, si está.
pub fn es_premium(video_id: &str) -> Option<bool> {
    con_estado(|e| e.oidas.iter().find(|o| o.cancion.video_id == video_id).map(|o| o.premium))?
}

/// Borra todas.
pub fn vacia() {
    let todas = con_estado(|e| {
        e.pendientes.clear();
        e.lleno = false;
        e.sucio = true;
        std::mem::take(&mut e.oidas)
    });
    if let Some(dir) = carpeta() {
        for o in todas.iter().flatten() {
            borra(&dir, o);
        }
    }
    avisa();
    trabaja();
}

/// La lista que ve la interfaz, la última oída primero y con la carátula del equipo si la hay.
pub fn json() -> String {
    let dir = carpeta();
    con_estado(|e| {
        let mut oidas: Vec<&Oida> = e.oidas.iter().collect();
        oidas.sort_by_key(|o| std::cmp::Reverse(o.ultima));
        let lista: Vec<Guardada> = oidas
            .into_iter()
            .map(|o| {
                let mut cancion = o.cancion.clone();
                cancion.fecha = o.ultima;
                if let Some(local) = dir.as_ref().map(|d| d.join(format!("{}.jpg", cancion.video_id))).filter(|p| p.is_file()) {
                    cancion.thumb = crate::animada::file_url(&local);
                }
                cancion
            })
            .collect();
        serde_json::to_string(&lista).unwrap_or_default()
    })
    .unwrap_or_default()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn oida(id: &str, bytes: u64, ultima: u64, veces: u32) -> Oida {
        Oida { cancion: Guardada { video_id: id.into(), archivo: format!("{id}.webm"), bytes, ..Default::default() }, veces, ultima, premium: false }
    }

    #[test]
    fn el_tope_sale_de_la_opcion() {
        assert_eq!((tope_de("no"), tope_de(""), tope_de("5"), tope_de("raro")), (0, 2 * GB, 5 * GB, 2 * GB));
    }

    #[test]
    fn sobra_lo_que_lleva_mas_sin_sonar_y_lo_muy_oido_aguanta() {
        let dia = 24 * 3600;
        let oidas = [oida("vieja", 10, 100 * dia, 1), oida("favorita", 10, 95 * dia, 5), oida("nueva", 10, 110 * dia, 1)];
        assert!(sobran(&oidas, 30, "").is_empty());
        // La favorita sonó antes, pero cuatro escuchas más le dan cuatro semanas.
        assert_eq!(sobran(&oidas, 25, ""), ["vieja"]);
        assert_eq!(sobran(&oidas, 10, ""), ["vieja", "nueva"]);
        // La que suena no se borra; con tope 0, todo lo demás.
        assert_eq!(sobran(&oidas, 25, "vieja"), ["nueva"]);
        assert_eq!(sobran(&oidas, 0, "vieja").len(), 2);
    }

    #[test]
    fn solo_cuenta_lo_entero_y_se_limpia_el_resto() {
        let dir = std::env::temp_dir().join(format!("mp-oidas-{}", std::process::id()));
        fs::create_dir_all(&dir).unwrap();
        for (nombre, bytes) in [("buena.webm", 4), ("corta.webm", 2), ("media.parcial", 3), ("suelta.jpg", 1)] {
            fs::write(dir.join(nombre), vec![0; bytes]).unwrap();
        }
        let mut fuera = oida("fuera", 4, 1, 1);
        fuera.cancion.archivo = "../fuera.webm".into();
        let indice = vec![oida("buena", 4, 1, 1), oida("corta", 4, 1, 1), oida("borrada", 4, 1, 1), fuera];
        fs::write(dir.join("indice.json"), serde_json::to_vec(&indice).unwrap()).unwrap();
        assert_eq!(lee(&dir), indice[..1]);
        let mut quedan: Vec<_> = fs::read_dir(&dir).unwrap().flatten().map(|e| e.file_name().into_string().unwrap()).collect();
        quedan.sort();
        assert_eq!(quedan, ["buena.webm", "indice.json"]);
        fs::write(dir.join("indice.json"), "{ roto").unwrap();
        assert!(lee(&dir).is_empty());
        fs::remove_dir_all(dir).unwrap();
    }
}
