//! Descargas: canciones guardadas en el equipo para oírlas sin conexión o aunque YouTube las retire.
//!
//! Cada canción son hasta tres archivos en `<datos>/musicplayer/descargas/`: el audio
//! (`<videoId>.webm` o `.m4a`, tal cual lo da YouTube, sin recodificar), su carátula
//! (`<videoId>.jpg`) y su letra (`<videoId>.letra.json`). `indice.json` dice cuáles hay y
//! `pendientes.json`, lo que falta por bajar: si se cierra la app, sigue al abrirla.
//!
//! Se baja de una en una y a trozos, con un respiro entre canciones: la reproducción va primero y
//! YouTube rechaza las ráfagas. El reproductor no sabe nada de esto: `resolver::cached` da la ruta
//! del archivo como si fuera una URL ya resuelta.
use std::{
    collections::HashMap,
    fs,
    io::{Read, Write},
    path::{Path, PathBuf},
    pin::Pin,
    process::Command,
    sync::{LazyLock, Mutex},
    thread,
    time::{Duration, Instant, SystemTime, UNIX_EPOCH},
};

use cxx_qt::Threading;
use cxx_qt_lib::QString;
use serde::{Deserialize, Serialize};

use crate::{
    lyrics, player, resolver,
    ytm::{self, Track},
};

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
        /// Canciones guardadas, la más nueva primero (JSON de `Guardada`).
        #[qproperty(QString, lista)]
        /// Lo que falta por bajar, en orden (JSON de `ytm::Track`); la primera es la que baja.
        #[qproperty(QString, pendientes)]
        /// `videoId` de la que se está bajando, o vacío.
        #[qproperty(QString, activa)]
        /// Parte ya bajada de `activa`, de 0 a 1.
        #[qproperty(f64, progreso)]
        /// Lo que se ha guardado solo al oírlo, lo último primero (JSON de `Guardada`); solo mientras se mira
        /// (`mirar_oidas`).
        #[qproperty(QString, oidas)]
        type Descargas = super::DescargasRust;

        /// Lee lo guardado y sigue con lo que quedó a medias.
        #[qinvokable]
        fn cargar(self: Pin<&mut Descargas>);

        /// Baja una canción, o todas las de un álbum o playlist (`item`: JSON de `ytm::Item` o de
        /// `ytm::Track`). Las que ya están no se repiten.
        #[qinvokable]
        fn descargar(self: Pin<&mut Descargas>, item: &QString);

        /// Baja estas pistas (JSON de `[ytm::Track]`).
        #[qinvokable]
        fn descargar_pistas(self: Pin<&mut Descargas>, pistas: &QString);

        /// Borra del equipo la canción `video_id`, o la quita de la espera si aún no ha bajado.
        #[qinvokable]
        fn quitar(self: Pin<&mut Descargas>, video_id: &QString);

        /// Vacía la espera y deja la que se está bajando. No borra lo guardado.
        #[qinvokable]
        fn cancelar(self: Pin<&mut Descargas>);

        /// La interfaz enseña o deja de enseñar lo guardado al oírlo (`oidas`); mientras, está al día.
        #[qinvokable]
        fn mirar_oidas(self: Pin<&mut Descargas>, mira: bool);

        /// Borra todo lo guardado al oírlo.
        #[qinvokable]
        fn vaciar_oidas(self: Pin<&mut Descargas>);

        /// Abre la carpeta de las descargas.
        #[qinvokable]
        fn abrir_carpeta(self: &Descargas);

        /// La canción `video_id` ya está en el equipo.
        #[qsignal]
        fn guardada(self: Pin<&mut Descargas>, video_id: QString, titulo: QString);

        /// Aviso breve para el usuario.
        #[qsignal]
        fn aviso(self: Pin<&mut Descargas>, mensaje: QString, error: bool);
    }

    impl cxx_qt::Threading for Descargas {}
}

/// Bytes que se piden de cada vez: googlevideo limita la velocidad de una petición sin rango.
const TROZO: u64 = 1024 * 1024;
/// Respiro entre una canción y la siguiente.
const RESPIRO: Duration = Duration::from_millis(1200);
/// Un audio más grande que esto no es una canción.
const TOPE: u64 = 400 * 1024 * 1024;
/// Esperas antes de volver a intentar una canción cuando falla la red.
const REINTENTOS: [u64; 3] = [4, 15, 45];

/// Canción guardada en el equipo.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct Guardada {
    pub video_id: String,
    pub title: String,
    pub artist: String,
    pub album: String,
    /// Miniatura de YouTube Music (la local se añade al publicar la lista).
    pub thumb: String,
    pub duration: f64,
    /// Nombre del archivo de audio, dentro de la carpeta.
    pub archivo: String,
    pub bytes: u64,
    /// Cuándo se guardó (segundos desde 1970).
    pub fecha: u64,
    /// Lo que se aparta de la sonoridad de referencia (dB), para normalizar también sin conexión.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub sonoridad: Option<f64>,
}

#[derive(Default)]
struct Estado {
    cargado: bool,
    guardadas: Vec<Guardada>,
    /// `videoId` → posición en `guardadas`.
    donde: HashMap<String, usize>,
    pendientes: Vec<Track>,
    trabajando: bool,
}

impl Estado {
    fn reindexa(&mut self) {
        self.donde = self.guardadas.iter().enumerate().map(|(i, g)| (g.video_id.clone(), i)).collect();
    }
}

static ESTADO: LazyLock<Mutex<Estado>> = LazyLock::new(Default::default);

/// Carpeta de las descargas.
pub fn carpeta() -> Option<PathBuf> {
    dirs::data_dir().map(|dir| dir.join("musicplayer").join("descargas"))
}

/// Un `videoId` va en el nombre de un archivo: solo letras, números, guion y subrayado.
pub fn valido(video_id: &str) -> bool {
    !video_id.is_empty() && video_id.len() <= 64 && video_id.bytes().all(|b| b.is_ascii_alphanumeric() || b == b'-' || b == b'_')
}

fn lee<T: Default + for<'a> Deserialize<'a>>(path: &Path) -> T {
    let Ok(texto) = fs::read_to_string(path) else { return T::default() };
    serde_json::from_str(&texto).unwrap_or_else(|error| {
        // Un índice roto no se pisa: se aparta, y las canciones siguen en la carpeta.
        eprintln!("descargas: {} ilegible: {error}", path.display());
        let _ = fs::rename(path, path.with_extension("json.roto"));
        T::default()
    })
}

pub fn escribe(path: &Path, texto: &[u8]) -> std::io::Result<()> {
    let parcial = path.with_extension("nuevo");
    fs::write(&parcial, texto)?;
    fs::rename(&parcial, path)
}

fn con_estado<R>(f: impl FnOnce(&mut Estado) -> R) -> Option<R> {
    let mut estado = ESTADO.lock().ok()?;
    if !estado.cargado {
        estado.cargado = true;
        if let Some(dir) = carpeta() {
            estado.guardadas = lee::<Vec<Guardada>>(&dir.join("indice.json"));
            estado.guardadas.retain(|g| valido(&g.video_id) && !g.archivo.contains(['/', '\\']) && dir.join(&g.archivo).is_file());
            estado.pendientes = lee::<Vec<Track>>(&dir.join("pendientes.json"));
            estado.pendientes.retain(|t| valido(&t.video_id));
            estado.reindexa();
        }
    }
    Some(f(&mut estado))
}

fn guarda_indice(estado: &Estado) {
    let Some(dir) = carpeta() else { return };
    let texto = serde_json::to_vec_pretty(&estado.guardadas).unwrap_or_default();
    if let Err(error) = fs::create_dir_all(&dir).and_then(|()| escribe(&dir.join("indice.json"), &texto)) {
        eprintln!("descargas: guardar el índice: {error}");
    }
}

fn guarda_pendientes(estado: &Estado) {
    let Some(dir) = carpeta() else { return };
    let path = dir.join("pendientes.json");
    if estado.pendientes.is_empty() {
        let _ = fs::remove_file(path);
        return;
    }
    let texto = serde_json::to_vec(&estado.pendientes).unwrap_or_default();
    if let Err(error) = fs::create_dir_all(&dir).and_then(|()| escribe(&path, &texto)) {
        eprintln!("descargas: guardar la espera: {error}");
    }
}

/// Ruta del audio de `video_id`, si está guardado. La pregunta el resolutor antes que a la red.
pub fn archivo(video_id: &str) -> Option<String> {
    let nombre = con_estado(|e| e.donde.get(video_id).map(|&i| e.guardadas[i].archivo.clone()))??;
    let path = carpeta()?.join(nombre);
    path.is_file().then(|| path.to_string_lossy().into_owned())
}

/// Todas las canciones descargadas.
pub fn pistas() -> Vec<Track> {
    con_estado(|e| {
        let pista = |g: &Guardada| Track {
            title: g.title.clone(),
            artist: g.artist.clone(),
            album: g.album.clone(),
            thumb: g.thumb.clone(),
            video_id: g.video_id.clone(),
            duration: g.duration,
            ..Track::default()
        };
        e.guardadas.iter().map(pista).collect()
    })
    .unwrap_or_default()
}

/// Sonoridad guardada de `video_id` (ver `stream::loudness`).
pub fn sonoridad(video_id: &str) -> Option<f64> {
    con_estado(|e| e.donde.get(video_id).and_then(|&i| e.guardadas[i].sonoridad))?
}

/// Apunta la sonoridad de una canción guardada que aún no la tenía. Toca el disco: desde un hilo.
pub fn apunta_sonoridad(video_id: &str, db: f64) {
    con_estado(|e| {
        let Some(&i) = e.donde.get(video_id) else { return };
        if e.guardadas[i].sonoridad.is_none() {
            e.guardadas[i].sonoridad = Some(db);
            guarda_indice(e);
        }
    });
}

/// Letra guardada de `video_id` (el mismo JSON que publica el reproductor).
pub fn letra(video_id: &str) -> Option<String> {
    con_estado(|e| e.donde.contains_key(video_id)).filter(|esta| *esta)?;
    fs::read_to_string(carpeta()?.join(format!("{video_id}.letra.json"))).ok()
}

/// Miniatura de internet de una canción guardada: Discord y la historia no pueden usar la local.
pub fn miniatura_publica(video_id: &str, thumb: &str) -> String {
    if !thumb.starts_with("file:") {
        return thumb.to_owned();
    }
    con_estado(|e| e.donde.get(video_id).map(|&i| e.guardadas[i].thumb.clone()))
        .flatten()
        .or_else(|| crate::oidas::miniatura(video_id))
        // Se borró sola: la del vídeo.
        .unwrap_or_else(|| format!("https://i.ytimg.com/vi/{video_id}/hqdefault.jpg"))
}

/// Tipo de archivo según el `mime` de la URL de YouTube.
fn extension(url: &str, tipo: &str) -> &'static str {
    if url.contains("mime=audio%2Fwebm") || url.contains("mime=audio/webm") || tipo.contains("webm") {
        "webm"
    } else {
        "m4a"
    }
}

/// Tamaño total según `Content-Range: bytes 0-99/1234`.
fn total_de(rango: &str) -> Option<u64> {
    rango.rsplit('/').next()?.trim().parse().ok()
}

/// Depuración: `MUSICPLAYER_DESCARGA_LENTA=ms` espera eso cada 64 KB, para capturar el efecto a medias.
static LENTA: LazyLock<Option<Duration>> =
    LazyLock::new(|| std::env::var("MUSICPLAYER_DESCARGA_LENTA").ok()?.parse().ok().map(Duration::from_millis));

pub enum Fallo {
    /// YouTube no la da: insistir no sirve.
    Imposible(String),
    /// No se puede escribir: disco lleno o sin permiso.
    SinSitio(String),
    /// La red u otro tropiezo: se vuelve a intentar.
    Pasajero(String),
}

/// Baja `url` a `destino` a trozos; `avance` recibe la parte hecha (0–1) y dice si sigue.
fn baja(url: &str, destino: &Path, avance: &mut dyn FnMut(f64) -> bool) -> Result<(u64, String), Fallo> {
    let pasajero = |error: &dyn std::fmt::Display| Fallo::Pasajero(error.to_string());
    let mut salida = fs::File::create(destino).map_err(|e| Fallo::SinSitio(format!("no se puede escribir: {e}")))?;
    let (mut hecho, mut total, mut tipo) = (0u64, u64::MAX, String::new());
    while hecho < total {
        let hasta = hecho + TROZO - 1;
        let mut respuesta = ytm::http()
            .get(url)
            .header("Range", format!("bytes={hecho}-{hasta}"))
            .header("User-Agent", "Mozilla/5.0")
            .call()
            .map_err(|e| pasajero(&e))?;
        let cabecera = |nombre: &str| respuesta.headers().get(nombre).and_then(|v| v.to_str().ok()).unwrap_or_default().to_owned();
        if hecho == 0 {
            tipo = cabecera("content-type");
            if tipo.starts_with("text/") {
                return Err(Fallo::Pasajero(format!("respuesta inesperada ({tipo})")));
            }
            total = total_de(&cabecera("content-range")).or_else(|| cabecera("content-length").parse().ok()).unwrap_or(0);
            if total == 0 || total > TOPE {
                return Err(Fallo::Imposible("tamaño desconocido".into()));
            }
        }
        let antes = hecho;
        let mut cuerpo = respuesta.body_mut().with_config().limit(TOPE).reader();
        let mut trozo = [0u8; 64 * 1024];
        loop {
            let leidos = cuerpo.read(&mut trozo).map_err(|e| pasajero(&e))?;
            if leidos == 0 {
                break;
            }
            salida.write_all(&trozo[..leidos]).map_err(|e| Fallo::SinSitio(format!("no se puede escribir: {e}")))?;
            hecho += leidos as u64;
            if let Some(pausa) = *LENTA {
                thread::sleep(pausa);
            }
            if !avance((hecho as f64 / total as f64).min(1.0)) {
                return Err(Fallo::Imposible(String::new()));
            }
        }
        if hecho == antes {
            return Err(Fallo::Pasajero("la descarga se cortó".into()));
        }
    }
    salida.sync_all().map_err(|e| Fallo::SinSitio(format!("no se puede escribir: {e}")))?;
    if hecho != total {
        return Err(Fallo::Pasajero(format!("llegaron {hecho} bytes de {total}")));
    }
    Ok((hecho, tipo))
}

/// Baja una canción entera (audio, carátula y letra) y la devuelve lista para el índice.
fn baja_cancion(pista: &Track, avance: &mut dyn FnMut(f64) -> bool) -> Result<Guardada, Fallo> {
    let dir = carpeta().ok_or_else(|| Fallo::Imposible("no hay carpeta de datos".into()))?;
    fs::create_dir_all(&dir).map_err(|e| Fallo::Imposible(format!("{}: {e}", dir.display())))?;
    let id = &pista.video_id;
    // Ya guardada por haberla oído: se muda. Si ahora se pide Premium y no lo es, se baja la buena.
    if !resolver::premium_mode() || crate::oidas::es_premium(id) == Some(true) {
        if let Some(mut guardada) = crate::oidas::cede(id, &dir) {
            guardada.fecha = SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |d| d.as_secs());
            avance(1.0);
            baja_adornos(pista, &dir);
            return Ok(guardada);
        }
    }
    // De otro país: se guarda el audio de la edición de aquí, con el nombre de la que se eligió.
    let otra = resolver::known_alternative(id);
    let resuelta = resolver::resolve(otra.as_deref().unwrap_or(id)).or_else(|error| {
        if otra.is_some() || !resolver::not_here(id, &error) {
            return Err(error);
        }
        resolver::alternative(id, &pista.title, &pista.artist, pista.duration).map(|(_, url)| url)
    });
    let url = resuelta.map_err(|error| {
        if error == resolver::NEEDS_SESSION || resolver::unavailable(&error) {
            Fallo::Imposible(resolver::user_error(&error, crate::account::cookies_file().is_some()))
        } else {
            Fallo::Pasajero(error)
        }
    })?;
    // La URL pudo caducar: el siguiente intento pide otra.
    let mut guardada = baja_audio(pista, &url, &dir, avance).inspect_err(|_| resolver::forget(id))?;
    guardada.sonoridad = crate::stream::measure(id);
    baja_adornos(pista, &dir);
    Ok(guardada)
}

/// Baja el audio de `url` a `dir` con el nombre de la canción. A medias no cuenta: hasta estar entero no
/// tiene su nombre.
pub fn baja_audio(pista: &Track, url: &str, dir: &Path, avance: &mut dyn FnMut(f64) -> bool) -> Result<Guardada, Fallo> {
    let id = &pista.video_id;
    let url = url.strip_prefix("lavf://").unwrap_or(url);
    let parcial = dir.join(format!("{id}.parcial"));
    let (bytes, tipo) = baja(url, &parcial, avance).inspect_err(|_| {
        let _ = fs::remove_file(&parcial);
    })?;
    let nombre = format!("{id}.{}", extension(url, &tipo));
    fs::rename(&parcial, dir.join(&nombre)).map_err(|e| Fallo::Imposible(format!("no se puede guardar: {e}")))?;
    Ok(Guardada {
        video_id: id.clone(),
        title: pista.title.clone(),
        artist: pista.artist.clone(),
        album: pista.album.clone(),
        thumb: pista.thumb.clone(),
        duration: pista.duration,
        archivo: nombre,
        bytes,
        fecha: SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |d| d.as_secs()),
        sonoridad: crate::stream::loudness(id),
    })
}

pub fn baja_imagen(url: &str, destino: &Path) {
    let imagen = ytm::http().get(url).call().ok().and_then(|mut r| r.body_mut().with_config().limit(12 * 1024 * 1024).read_to_vec().ok());
    if let Some(imagen) = imagen.filter(|i| i.len() > 100) {
        let _ = escribe(destino, &imagen);
    }
}

/// Carátula en grande y letra: si fallan, la canción vale igual.
fn baja_adornos(pista: &Track, dir: &Path) {
    let id = &pista.video_id;
    let miniatura = pista.thumb.replace("w544-h544", "w1200-h1200");
    if miniatura.starts_with("https://") {
        baja_imagen(&miniatura, &dir.join(format!("{id}.jpg")));
    }
    if dir.join(format!("{id}.letra.json")).is_file() {
        return;
    }
    let busca = lyrics::Query::new(&pista.title, &pista.artist, pista.duration);
    let mut letras: Vec<_> = lyrics::SOURCES.into_iter().filter_map(|fuente| lyrics::fetch(fuente, &busca)).collect();
    if !letras.is_empty() {
        lyrics::rank(&mut letras);
        let _ = escribe(&dir.join(format!("{id}.letra.json")), &serde_json::to_vec(&letras).unwrap_or_default());
    }
}

/// Borra los archivos de una canción (solo los suyos).
fn borra_archivos(g: &Guardada) {
    let Some(dir) = carpeta() else { return };
    if !valido(&g.video_id) {
        return;
    }
    for nombre in [g.archivo.clone(), format!("{}.jpg", g.video_id), format!("{}.letra.json", g.video_id)] {
        let _ = fs::remove_file(dir.join(nombre));
    }
}

/// La lista que ve la interfaz: con la carátula del equipo si la hay.
fn json_lista(estado: &Estado) -> String {
    let dir = carpeta();
    let lista: Vec<Guardada> = estado
        .guardadas
        .iter()
        .rev()
        .map(|g| {
            let mut g = g.clone();
            if let Some(local) = dir.as_ref().map(|d| d.join(format!("{}.jpg", g.video_id))).filter(|p| p.is_file()) {
                g.thumb = crate::animada::file_url(&local);
            }
            g
        })
        .collect();
    serde_json::to_string(&lista).unwrap_or_default()
}

#[derive(Default)]
pub struct DescargasRust {
    lista: QString,
    pendientes: QString,
    activa: QString,
    progreso: f64,
    oidas: QString,
    /// Cambia al empezar o dejar de mirar `oidas`: el hilo que las sigue acaba con ella.
    mirando: std::sync::Arc<std::sync::atomic::AtomicU64>,
}

impl qobject::Descargas {
    fn publica(mut self: Pin<&mut Self>) {
        let Some((lista, pendientes)) =
            con_estado(|e| (json_lista(e), serde_json::to_string(&e.pendientes).unwrap_or_default()))
        else {
            return;
        };
        self.as_mut().set_lista(QString::from(&lista));
        self.set_pendientes(QString::from(&pendientes));
    }

    fn cargar(self: Pin<&mut Self>) {
        let qt = self.qt_thread();
        // Leer el índice toca el disco: en un hilo.
        thread::spawn(move || {
            let _ = con_estado(|_| ());
            crate::oidas::carga();
            let _ = qt.queue(|mut d| {
                d.as_mut().publica();
                d.trabaja();
            });
        });
    }

    fn descargar(self: Pin<&mut Self>, item: &QString) {
        let Ok(valor) = serde_json::from_str::<serde_json::Value>(&item.to_string()) else { return };
        if let Some(pista) = player::track_from(&valor) {
            self.espera(vec![pista]);
            return;
        }
        let Ok(item) = serde_json::from_value::<ytm::Item>(valor) else { return };
        if item.playlist_id.is_empty() {
            return;
        }
        let qt = self.qt_thread();
        thread::spawn(move || {
            let resultado = player::album_queue(&item.playlist_id);
            let _ = qt.queue(move |d| match resultado {
                Ok(mut pistas) if !pistas.is_empty() => {
                    // Las de un álbum no traen carátula propia.
                    for pista in &mut pistas {
                        if pista.thumb.is_empty() {
                            pista.thumb = item.thumb.clone();
                        }
                        if pista.album.is_empty() && item.kind == "album" {
                            pista.album = item.title.clone();
                        }
                    }
                    d.espera(pistas);
                }
                Ok(_) => d.aviso(QString::from(&crate::i18n::t("No se encontraron canciones.")), true),
                Err(error) => d.aviso(QString::from(&error), true),
            });
        });
    }

    fn descargar_pistas(self: Pin<&mut Self>, pistas: &QString) {
        if let Ok(pistas) = serde_json::from_str::<Vec<Track>>(&pistas.to_string()) {
            self.espera(pistas);
        }
    }

    /// Pone pistas a la espera y despierta al hilo.
    fn espera(mut self: Pin<&mut Self>, pistas: Vec<Track>) {
        let nuevas = con_estado(|e| {
            let antes = e.pendientes.len();
            for mut pista in pistas {
                if !valido(&pista.video_id)
                    || e.donde.contains_key(&pista.video_id)
                    || e.pendientes.iter().any(|p| p.video_id == pista.video_id)
                {
                    continue;
                }
                pista.thumb = crate::oidas::miniatura(&pista.video_id).filter(|_| pista.thumb.starts_with("file:")).unwrap_or(pista.thumb);
                if pista.thumb.starts_with("file:") {
                    pista.thumb.clear();
                }
                e.pendientes.push(pista);
            }
            guarda_pendientes(e);
            e.pendientes[antes..].iter().map(|p| p.title.clone()).collect::<Vec<_>>()
        })
        .unwrap_or_default();
        let mensaje = match nuevas.as_slice() {
            [] => crate::i18n::t("Ya está en tus descargas"),
            [una] => crate::i18n::tf("Descargando «{0}»", &[una]),
            varias => crate::i18n::tf("Descargando {0} canciones", &[&varias.len().to_string()]),
        };
        self.as_mut().aviso(QString::from(&mensaje), false);
        self.as_mut().publica();
        self.trabaja();
    }

    /// Arranca el hilo que baja la espera, si no está ya en marcha.
    fn trabaja(self: Pin<&mut Self>) {
        let arranca = con_estado(|e| {
            let arranca = !e.trabajando && !e.pendientes.is_empty();
            e.trabajando |= arranca;
            arranca
        });
        if arranca != Some(true) {
            return;
        }
        let qt = self.qt_thread();
        thread::spawn(move || {
            let mut intento = 0;
            loop {
                let siguiente = con_estado(|e| {
                    let siguiente = e.pendientes.first().cloned();
                    e.trabajando = siguiente.is_some();
                    siguiente
                })
                .flatten();
                let Some(pista) = siguiente else { break };
                let id = pista.video_id.clone();
                let activa = id.clone();
                let _ = qt.queue(move |mut d| {
                    d.as_mut().set_progreso(0.0);
                    d.set_activa(QString::from(&activa));
                });
                let (mut ultimo, mut enviado) = (Instant::now(), 0.0);
                let resultado = baja_cancion(&pista, &mut |parte| {
                    if parte - enviado >= 0.01 && ultimo.elapsed() >= Duration::from_millis(110) || parte >= 1.0 {
                        (ultimo, enviado) = (Instant::now(), parte);
                        let _ = qt.queue(move |d| d.set_progreso(parte));
                    }
                    // Quitada de la espera mientras bajaba: se deja.
                    con_estado(|e| e.pendientes.iter().any(|p| p.video_id == id)).unwrap_or(false)
                });
                let id = pista.video_id.clone();
                let termina = |guardada: Option<Guardada>| {
                    con_estado(|e| {
                        e.pendientes.retain(|p| p.video_id != id);
                        guarda_pendientes(e);
                        if let Some(g) = guardada {
                            e.guardadas.retain(|otra| otra.video_id != id);
                            e.guardadas.push(g);
                            e.reindexa();
                            guarda_indice(e);
                        }
                    });
                };
                match resultado {
                    Ok(guardada) => {
                        intento = 0;
                        termina(Some(guardada));
                        let (id, titulo) = (pista.video_id.clone(), pista.title.clone());
                        let _ = qt.queue(move |mut d| {
                            d.as_mut().publica();
                            d.as_mut().set_activa(QString::default());
                            d.guardada(QString::from(&id), QString::from(&titulo));
                        });
                    }
                    Err(Fallo::Pasajero(error)) if intento < REINTENTOS.len() => {
                        eprintln!("descargas: «{}»: {error}; se reintenta", pista.title);
                        thread::sleep(Duration::from_secs(REINTENTOS[intento]));
                        intento += 1;
                        continue;
                    }
                    Err(Fallo::Pasajero(error)) => {
                        // Sin red: se queda a la espera y sigue al abrir la app o al pedir otra.
                        eprintln!("descargas: «{}»: {error}", pista.title);
                        con_estado(|e| e.trabajando = false);
                        let _ = qt.queue(|mut d| {
                            d.as_mut().set_activa(QString::default());
                            let mensaje = crate::i18n::t("Las descargas se han parado: seguirán cuando haya conexión.");
                            d.aviso(QString::from(&mensaje), true);
                        });
                        return;
                    }
                    Err(Fallo::Imposible(error) | Fallo::SinSitio(error)) => {
                        intento = 0;
                        termina(None);
                        let titulo = pista.title.clone();
                        let _ = qt.queue(move |mut d| {
                            d.as_mut().publica();
                            d.as_mut().set_activa(QString::default());
                            if !error.is_empty() {
                                eprintln!("descargas: «{titulo}»: {error}");
                                let mensaje = crate::i18n::tf("No se pudo descargar «{0}»", &[&titulo]);
                                d.aviso(QString::from(&mensaje), true);
                            }
                        });
                    }
                }
                thread::sleep(RESPIRO);
            }
        });
    }

    fn quitar(self: Pin<&mut Self>, video_id: &QString) {
        let id = video_id.to_string();
        con_estado(|e| {
            e.pendientes.retain(|p| p.video_id != id);
            guarda_pendientes(e);
            if let Some(&i) = e.donde.get(&id) {
                let g = e.guardadas.remove(i);
                e.reindexa();
                guarda_indice(e);
                borra_archivos(&g);
            }
        });
        self.publica();
    }

    fn cancelar(self: Pin<&mut Self>) {
        let activa = self.activa().to_string();
        con_estado(|e| {
            e.pendientes.retain(|p| p.video_id == activa);
            guarda_pendientes(e);
        });
        self.publica();
    }

    fn mirar_oidas(mut self: Pin<&mut Self>, mira: bool) {
        use std::sync::atomic::Ordering;
        let mirando = self.mirando.clone();
        let turno = mirando.fetch_add(1, Ordering::Relaxed) + 1;
        if !mira {
            crate::oidas::avisa();
            self.as_mut().set_oidas(QString::default());
            return;
        }
        let qt = self.qt_thread();
        thread::spawn(move || {
            let mut version = 0;
            loop {
                version = crate::oidas::espera_cambio(version);
                if mirando.load(Ordering::Relaxed) != turno {
                    return;
                }
                let lista = crate::oidas::json();
                let _ = qt.queue(move |d| {
                    if d.mirando.load(Ordering::Relaxed) == turno {
                        d.set_oidas(QString::from(&lista));
                    }
                });
            }
        });
    }

    fn vaciar_oidas(self: Pin<&mut Self>) {
        thread::spawn(crate::oidas::vacia);
    }

    fn abrir_carpeta(&self) {
        let Some(dir) = carpeta() else { return };
        let _ = fs::create_dir_all(&dir);
        #[cfg(target_os = "macos")]
        let programa = "open";
        #[cfg(target_os = "windows")]
        let programa = "explorer";
        #[cfg(not(any(target_os = "macos", target_os = "windows")))]
        let programa = "xdg-open";
        if let Err(error) = Command::new(programa).arg(&dir).spawn() {
            eprintln!("descargas: abrir la carpeta: {error}");
        }
    }
}

/// `--probe descarga <videoId>`: baja el audio a una carpeta temporal y dice cuánto tarda.
pub fn sonda(video_id: &str) {
    let inicio = Instant::now();
    let url = match resolver::resolve(video_id) {
        Ok(url) => url,
        Err(error) => return println!("error: {error}"),
    };
    let destino = std::env::temp_dir().join(format!("musicplayer-descarga-{}", std::process::id()));
    match baja(url.strip_prefix("lavf://").unwrap_or(&url), &destino, &mut |_| true) {
        Ok((bytes, tipo)) => println!("{bytes} bytes, {tipo}, .{} ({:.1} s)", extension(&url, &tipo), inicio.elapsed().as_secs_f64()),
        Err(Fallo::Imposible(error) | Fallo::Pasajero(error) | Fallo::SinSitio(error)) => println!("error: {error}"),
    }
    let _ = fs::remove_file(destino);
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn nombres_de_archivo_seguros() {
        assert!(valido("TqyfmFaZlqw") && valido("a-_9"));
        for malo in ["", "../x", "a/b", "a\\b", "a.b", "ñ"] {
            assert!(!valido(malo), "{malo}");
        }
    }

    #[test]
    fn tipo_y_tamano_segun_la_respuesta() {
        assert_eq!(extension("https://x/videoplayback?mime=audio%2Fwebm&a=1", ""), "webm");
        assert_eq!(extension("https://x/videoplayback?mime=audio%2Fmp4", ""), "m4a");
        assert_eq!(extension("https://x", "audio/webm"), "webm");
        assert_eq!(total_de("bytes 0-99/1234"), Some(1234));
        assert_eq!(total_de("bytes 0-99/*"), None);
    }

    #[test]
    fn un_indice_roto_se_aparta_sin_perderlo() {
        let dir = std::env::temp_dir().join(format!("mp-descargas-{}", std::process::id()));
        fs::create_dir_all(&dir).unwrap();
        let path = dir.join("indice.json");
        fs::write(&path, "{ roto").unwrap();
        assert!(lee::<Vec<Guardada>>(&path).is_empty());
        assert!(!path.exists() && dir.join("indice.json.roto").exists());
        let g = Guardada { video_id: "a1".into(), title: "T".into(), bytes: 7, ..Guardada::default() };
        escribe(&path, &serde_json::to_vec(&vec![g.clone()]).unwrap()).unwrap();
        assert_eq!(lee::<Vec<Guardada>>(&path), vec![g]);
        fs::remove_dir_all(dir).unwrap();
    }
}
