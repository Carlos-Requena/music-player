//! Catálogo expuesto a QML como singleton `Library`.
//!
//! Cada sección se publica como JSON (`[{ titulo, items: [...] }]`) que la interfaz
//! convierte en sus zonas. Explorar sale de ListenBrainz (`listenbrainz.rs`); las demás, de
//! YouTube Music. Sin sesión de usuario no hay biblioteca personal: «Álbumes»
//! muestra solo las novedades y «Playlists» y «Me gusta» quedan vacías.

use std::{pin::Pin, thread};

use cxx_qt::Threading;
use cxx_qt_lib::QString;

use crate::{listenbrainz, ytm::{self, Zone}};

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
        #[qproperty(QString, inicio)]
        #[qproperty(QString, explorar)]
        #[qproperty(QString, playlists)]
        #[qproperty(QString, albumes)]
        #[qproperty(QString, busqueda)]
        #[qproperty(QString, megusta)]
        /// Historial de escucha de la cuenta de YouTube Music (zonas por día); vacío sin sesión.
        #[qproperty(QString, historial)]
        /// JSON de `ytm::Detail` del álbum, playlist o artista abierto; vacío si no hay.
        #[qproperty(QString, detalle)]
        #[qproperty(bool, detalle_loading)]
        /// Canciones que encajarían en la playlist propia abierta (JSON de `[ytm::Track]`; vacío, sin pedir) y si
        /// se están pidiendo (`load_sugerencias`).
        #[qproperty(QString, sugerencias)]
        #[qproperty(bool, sugerencias_loading)]
        /// Artistas que ha encontrado `buscar_artistas` (JSON de `[ytm::Item]`).
        #[qproperty(QString, artistas)]
        #[qproperty(bool, loading)]
        #[qproperty(bool, searching)]
        #[qproperty(QString, error)]
        /// Todas las canciones de «Me gusta» (JSON de `[ytm::Track]`): la sección solo trae las
        /// primeras. Vacío hasta que las pide `load_megusta_todas` (al entrar en la sección).
        #[qproperty(QString, megusta_todas)]
        /// Los `videoId` de todas, separados por espacios: el corazón los mira sin tener la lista en memoria.
        #[qproperty(QString, megusta_ids)]
        #[qproperty(bool, megusta_loading)]
        /// Discos nuevos de los artistas que sigues (JSON de `[ytm::Item]`) y si hay alguno sin ver.
        #[qproperty(QString, novedades)]
        #[qproperty(bool, novedades_sin_ver)]
        /// Canciones con «No me gusta» en este equipo (JSON `["videoId", …]`).
        #[qproperty(QString, rechazadas)]
        type Library = super::LibraryRust;

        /// Descarga las cuatro secciones; cada una aparece en cuanto llega.
        #[qinvokable]
        fn load(self: Pin<&mut Library>);

        /// Vuelve a pedir las secciones: siempre si lo pide el usuario (`ya`) y, si no, solo si hace media hora
        /// que no se piden. Lo que hay se queda a la vista hasta que llega lo nuevo.
        #[qinvokable]
        fn refresca(self: Pin<&mut Library>, ya: bool) -> bool;

        /// Vuelve a pedir solo el historial de escucha (al abrir su sección: cambia al escuchar).
        #[qinvokable]
        fn load_historial(self: Pin<&mut Library>);

        /// Abre el detalle de un elemento del catálogo (JSON de `ytm::Item`).
        #[qinvokable]
        fn open_detail(self: Pin<&mut Library>, item: &QString);

        /// Abre el álbum (`que` = "album"), el artista (`que` = "artist") o los relacionados
        /// (`que` = "related", solo de una canción) de `item` (JSON de una canción, una pista o
        /// un álbum). Se muestra al momento lo que se sabe; el álbum o el
        /// artista se buscan en un hilo. Si no hay, cierra el detalle y avisa con `aviso`.
        #[qinvokable]
        fn open_related(self: Pin<&mut Library>, item: &QString, que: &QString);

        /// Aviso breve para el usuario (lo muestra el menú contextual).
        #[qsignal]
        fn aviso(self: Pin<&mut Library>, mensaje: QString);

        /// Abre como detalle una categoría de Explorar (`zona`: JSON de `ytm::Zone`): si son
        /// canciones, como una lista con Reproducir y Aleatorio; si no, sus elementos en
        /// cuadrícula. No pide nada a la red.
        #[qinvokable]
        fn open_zona(self: Pin<&mut Library>, zona: &QString);

        /// Pide canciones que encajarían en la playlist propia abierta, y otras cada vez que se repite.
        #[qinvokable]
        fn load_sugerencias(self: Pin<&mut Library>);

        /// Vuelve a pedir el detalle abierto sin quitarlo de la vista (tras añadirle canciones).
        #[qinvokable]
        fn refresca_detalle(self: Pin<&mut Library>);

        /// Busca artistas por su nombre y los deja en `artistas`; vacío, los quita.
        #[qinvokable]
        fn buscar_artistas(self: Pin<&mut Library>, texto: &QString);

        /// Monta una cola con los artistas `elegidos` (JSON de `[mezclas::Elegido]`) y los que se les
        /// parecen. Termina con `mezcla_hecha`.
        #[qinvokable]
        fn mezclar_artistas(self: Pin<&mut Library>, elegidos: &QString);

        /// Las pistas de la mezcla (JSON de `[ytm::Track]`) o, si no hay, por qué.
        #[qsignal]
        fn mezcla_hecha(self: Pin<&mut Library>, pistas: QString, error: QString);

        /// Abre como detalle una lista que ya está hecha (JSON de `ytm::Detail`). No pide nada a la red.
        #[qinvokable]
        fn open_lista(self: Pin<&mut Library>, detalle: &QString);

        /// Las filas de Inicio (JSON de `[inicio::Fila]`) en el orden guardado (opción `inicioFilas`).
        #[qinvokable]
        fn ordena_filas(self: &Library, filas: &QString, guardado: &QString) -> QString;

        /// Lo que hay que guardar en `inicioFilas` tras subir, bajar, ocultar o mostrar la de sitio `cual` de
        /// `ordena_filas`; vacío si lo guardado no se entiende.
        #[qinvokable]
        fn cambia_filas(self: &Library, filas: &QString, guardado: &QString, cual: i32, que: &QString) -> QString;

        /// Cierra el detalle.
        #[qinvokable]
        fn close_detail(self: Pin<&mut Library>);

        /// Busca canciones, álbumes y playlists y deja el resultado en `busqueda`.
        #[qinvokable]
        fn search(self: Pin<&mut Library>, query: &QString);

        /// Sube la imagen `path` (ruta local o `file://`) como portada de la playlist
        /// `playlist_id` de la cuenta. Termina con `portada_lista`.
        #[qinvokable]
        fn set_playlist_cover(self: Pin<&mut Library>, playlist_id: &QString, path: &QString);

        /// Resultado de `set_playlist_cover`: `error` vacío si la portada cambió.
        #[qsignal]
        fn portada_lista(self: Pin<&mut Library>, playlist_id: QString, error: QString);

        /// Guarda en la playlist propia `playlist_id` (de título `titulo`) una canción, o todas
        /// las de un álbum o playlist (`item`: JSON de `ytm::Item` o de `ytm::Track`).
        /// Termina con `guardado`.
        #[qinvokable]
        fn add_to_playlist(self: Pin<&mut Library>, playlist_id: &QString, titulo: &QString, item: &QString);

        /// Resultado de `add_to_playlist`: el aviso para el usuario y si fue un error.
        #[qsignal]
        fn guardado(self: Pin<&mut Library>, mensaje: QString, error: bool);

        /// Da (`gusta` verdadero) o quita «Me gusta» a la canción `video_id` (de título `titulo`)
        /// en la cuenta y vuelve a pedir la sección «Me gusta». Termina con `gustado`.
        #[qinvokable]
        fn like(self: Pin<&mut Library>, video_id: &QString, titulo: &QString, gusta: bool);

        /// Resultado de `like`: el aviso para el usuario, si fue un error, la canción y si ahora
        /// tiene (o tendría, si falló) «Me gusta».
        #[qsignal]
        fn gustado(self: Pin<&mut Library>, mensaje: QString, error: bool, video_id: QString, gusta: bool);

        /// Guarda (`guardar` verdadero) o quita un álbum (`playlist_id`) de la biblioteca de la
        /// cuenta y recarga la sección «Álbumes». Termina con `album_guardado`.
        #[qinvokable]
        fn save_album(self: Pin<&mut Library>, playlist_id: &QString, titulo: &QString, guardar: bool);

        /// Resultado de `save_album`: el aviso para el usuario, si fue un error, el álbum y su
        /// nuevo estado.
        #[qsignal]
        fn album_guardado(self: Pin<&mut Library>, mensaje: QString, error: bool, playlist_id: QString, guardado: bool);
    }

    #[auto_cxx_name]
    extern "RustQt" {
        /// Sigue (`seguir`) o deja de seguir al artista del detalle abierto, de canal `canal`. Se ve al
        /// momento; termina con `aviso`.
        #[qinvokable]
        fn seguir_artista(self: Pin<&mut Library>, canal: &QString, nombre: &QString, seguir: bool);

        /// Ya se han visto los discos nuevos: fuera el punto.
        #[qinvokable]
        fn ver_novedades(self: Pin<&mut Library>);

        /// Marca (`rechazar`) o desmarca «No me gusta» en la canción `video_id`: en este equipo siempre y,
        /// con sesión, en la cuenta. Termina con `aviso`.
        #[qinvokable]
        fn rechazar(self: Pin<&mut Library>, video_id: &QString, titulo: &QString, rechazar: bool);

        /// Pide todas las canciones de «Me gusta», si aún no están (`megusta_todas`).
        #[qinvokable]
        fn load_megusta_todas(self: Pin<&mut Library>);

        /// Crea una playlist en la cuenta (`privacidad`: "PRIVATE", "UNLISTED" o "PUBLIC"), con la
        /// canción o las del álbum o playlist `item` dentro (JSON, o vacío). `cuenta`: el nombre de
        /// la cuenta, para su tarjeta. Termina con `playlist_cambiada`.
        #[qinvokable]
        fn create_playlist(self: Pin<&mut Library>, titulo: &QString, descripcion: &QString, privacidad: &QString, item: &QString, cuenta: &QString);

        /// Cambia una playlist propia (`cambios`: JSON con `titulo`, `descripcion` o `privacidad`,
        /// solo lo que cambia). Termina con `playlist_cambiada`.
        #[qinvokable]
        fn edit_playlist(self: Pin<&mut Library>, playlist_id: &QString, cambios: &QString);

        /// Borra de la cuenta una playlist propia. Termina con `playlist_cambiada`.
        #[qinvokable]
        fn delete_playlist(self: Pin<&mut Library>, playlist_id: &QString, titulo: &QString);

        /// Quita `pistas` (JSON de `[ytm::Track]`, con su `setVideoId`) de la playlist propia
        /// `playlist_id`. Termina con `playlist_cambiada`.
        #[qinvokable]
        fn remove_from_playlist(self: Pin<&mut Library>, playlist_id: &QString, titulo: &QString, pistas: &QString);

        /// Guarda `pistas` (JSON de `[ytm::Track]`) en la playlist propia `playlist_id`. Termina con
        /// `guardado`.
        #[qinvokable]
        fn add_tracks_to_playlist(self: Pin<&mut Library>, playlist_id: &QString, titulo: &QString, pistas: &QString);

        /// Lleva las filas `filas` (JSON de sus `setVideoId`, en orden) delante de la fila `antes` de la
        /// playlist abierta `playlist_id`, o al final si está vacía. Se ve al momento; si YouTube Music
        /// no lo acepta, vuelve a como estaba y avisa con `playlist_cambiada`.
        #[qinvokable]
        fn move_in_playlist(self: Pin<&mut Library>, playlist_id: &QString, filas: &QString, antes: &QString);

        /// Quita «Me gusta» a `pistas` (JSON de `[ytm::Track]`). Termina con `gustado` de cada una.
        #[qinvokable]
        fn remove_likes(self: Pin<&mut Library>, pistas: &QString);

        /// Resultado de crear, cambiar, borrar o quitar: el aviso, si fue un error, la playlist y qué
        /// se hizo ("creada", "cambiada", "borrada", "quitada" o
        /// "movida").
        #[qsignal]
        fn playlist_cambiada(self: Pin<&mut Library>, mensaje: QString, error: bool, playlist_id: QString, que: QString);

        /// `texto` es un enlace de YouTube o YouTube Music que se puede abrir.
        #[qinvokable]
        fn es_enlace(self: &Library, texto: &QString) -> bool;

        /// Abre el enlace `texto`: averigua qué es y termina con `enlace_listo` (o con `aviso`).
        #[qinvokable]
        fn open_link(self: Pin<&mut Library>, texto: &QString);

        /// Busca por su nombre una canción (`que`: `song`), un artista (`artist`) o un álbum (`album`) de
        /// los que solo se sabe eso (una escucha importada de Last.fm, un puesto de un resumen) y termina
        /// con `enlace_listo`, como un enlace (o con `aviso`).
        #[qinvokable]
        fn abrir_nombre(self: Pin<&mut Library>, que: &QString, nombre: &QString, artista: &QString);

        /// Lo que abre el enlace, con su título y su carátula (JSON de `ytm::Item`).
        #[qsignal]
        fn enlace_listo(self: Pin<&mut Library>, item: QString);

        /// Enlace de YouTube Music de `item` (JSON de `ytm::Item` o `ytm::Track`), o vacío.
        #[qinvokable]
        fn enlace_de(self: &Library, item: &QString) -> QString;
    }

    impl cxx_qt::Threading for Library {}
}

#[derive(Default)]
pub struct LibraryRust {
    inicio: QString,
    explorar: QString,
    playlists: QString,
    albumes: QString,
    busqueda: QString,
    loading: bool,
    searching: bool,
    error: QString,

    /// Descarta los resultados de búsquedas anteriores a la última.
    search_request: u64,
    /// Cambia con cada carga; descarta resultados de cargas anteriores (p. ej. sin sesión).
    load_generation: u64,
    /// Cuándo se pidieron las secciones por última vez.
    cargada: Option<std::time::SystemTime>,
    detalle: QString,
    detalle_loading: bool,
    sugerencias: QString,
    sugerencias_loading: bool,
    /// Descarta las sugerencias de otra lista, y cuántas veces se han pedido para esta.
    sugerencias_request: u64,
    sugerencias_vuelta: usize,
    /// Con qué se piden a YouTube Music las siguientes.
    sugerencias_mas: Option<String>,
    artistas: QString,
    artistas_request: u64,
    megusta: QString,
    historial: QString,
    /// Descarta historiales que llegan después de pedir otro.
    history_request: u64,
    /// Descarta detalles que llegan después de abrir otro.
    detail_request: u64,
    megusta_todas: QString,
    megusta_ids: QString,
    megusta_loading: bool,
    novedades: QString,
    novedades_sin_ver: bool,
    rechazadas: QString,
    /// Descarta los enlaces que llegan después de pegar otro.
    link_request: u64,
}

/// Lo que cambió en las playlists de la cuenta: se ve al momento, sin esperar a que YouTube Music lo
/// refleje en la biblioteca (tarda unos segundos).
#[derive(Clone, Debug)]
enum Cambio {
    Creada(ytm::Item),
    Titulo(String, String),
    Borrada(String),
}

impl Cambio {
    fn aplica(&self, zones: &mut Vec<Zone>) {
        match self {
            Cambio::Creada(item) => {
                if zones.iter().flat_map(|zone| &zone.items).any(|other| other.playlist_id == item.playlist_id) {
                    return;
                }
                if zones.is_empty() {
                    zones.push(Zone { clave: String::new(), titulo: "Tus playlists".to_owned(), items: Vec::new() });
                }
                zones[0].items.insert(0, item.clone());
            }
            Cambio::Titulo(id, titulo) => {
                for item in zones.iter_mut().flat_map(|zone| &mut zone.items).filter(|item| item.playlist_id == *id) {
                    item.title = titulo.clone();
                }
            }
            Cambio::Borrada(id) => zones.iter_mut().for_each(|zone| zone.items.retain(|item| item.playlist_id != *id)),
        }
    }
}

/// Lleva las filas `filas`, en ese orden, delante de la fila `antes` (o al final si está vacía).
fn mueve(tracks: &mut Vec<ytm::Track>, filas: &[String], antes: &str) {
    let (movidas, mut resto): (Vec<ytm::Track>, Vec<ytm::Track>) =
        std::mem::take(tracks).into_iter().partition(|track| !track.set_video_id.is_empty() && filas.contains(&track.set_video_id));
    let mut en_orden = movidas;
    en_orden.sort_by_key(|track| filas.iter().position(|fila| *fila == track.set_video_id));
    let at = resto.iter().position(|track| !antes.is_empty() && track.set_video_id == antes).unwrap_or(resto.len());
    resto.splice(at..at, en_orden);
    *tracks = resto;
}

/// Lo que se espera tras cargar las secciones para mirar si hay discos nuevos.
const NOVEDADES_ESPERAN: std::time::Duration = std::time::Duration::from_secs(45);

/// Lo que tarda YouTube Music en reflejar un cambio en la lista de playlists.
const REFLEJO: std::time::Duration = std::time::Duration::from_secs(4);

/// Completa con la red lo que un enlace no dice: título, artista y carátula. Una canción pide su
/// cola, que trae las tres cosas; un álbum, un artista o una playlist los pone su detalle.
fn resuelve_enlace(mut item: ytm::Item) -> ytm::Result<ytm::Item> {
    if item.kind == "song" {
        // Su audio se va resolviendo a la vez: al llegar los datos, suena al momento.
        crate::resolver::prefetch(&item.video_id);
        let tracks = ytm::queue(&item.video_id, &item.playlist_id)?;
        let track = tracks
            .iter()
            .find(|track| track.video_id == item.video_id)
            .or(tracks.first())
            .ok_or_else(|| "La canción del enlace no está disponible.".to_owned())?;
        item.title = track.title.clone();
        item.subtitle = track.artist.clone();
        item.thumb = track.thumb.clone();
    } else if item.kind == "album" && item.playlist_id.is_empty() {
        item = ytm::album_info(&item.browse_id)?.0;
    }
    Ok(item)
}

/// Lo que en YouTube Music se llama `nombre` (ver `abrir_nombre`); el error va vacío si no está.
fn resuelve_nombre(que: &str, nombre: &str, artista: &str) -> ytm::Result<ytm::Item> {
    use crate::listenbrainz::{main_artist, same_name};
    if que == "artist" {
        let hallados = ytm::search_artists(main_artist(nombre))?;
        let mismo = hallados.iter().find(|item| same_name(main_artist(nombre), &item.title)).or(hallados.first());
        return mismo.cloned().ok_or_else(String::new);
    }
    let hallados = ytm::search_one_kind(&format!("{} {nombre}", main_artist(artista)), que == "album")?;
    let mut item = la_que_es(hallados, nombre, artista).ok_or_else(String::new)?;
    if que != "album" {
        item.kind = "song".to_owned();
    }
    Ok(item)
}

/// De lo que ha encontrado una búsqueda, lo que se llama `nombre` y es de `artista`; si nada coincide en las
/// dos cosas, lo que más se le parece (un mismo nombre puede venir en otro alfabeto).
fn la_que_es(hallados: Vec<ytm::Item>, nombre: &str, artista: &str) -> Option<ytm::Item> {
    use crate::listenbrainz::{main_artist, normalize, pick, same_name};
    let de = normalize(main_artist(artista));
    let exacta = hallados.iter().take(5).find(|item| same_name(nombre, &item.title) && normalize(&item.subtitle).contains(&de));
    exacta.cloned().or_else(|| pick(hallados, nombre, artista))
}

/// Copia en disco de cada sección para mostrar algo al instante al abrir la app.
/// Las de la cuenta se guardan aparte y se borran al cerrar sesión.
pub mod cache {
    use std::{fs, path::PathBuf};

    fn dir() -> Option<PathBuf> {
        dirs::cache_dir().map(|dir| dir.join("musicplayer"))
    }

    fn path(section: &str, account: bool) -> Option<PathBuf> {
        let scope = if account { "cuenta" } else { "anonimo" };
        dir().map(|dir| dir.join(format!("{scope}-{section}.json")))
    }

    pub fn read(section: &str, account: bool) -> Option<String> {
        fs::read_to_string(path(section, account)?).ok().filter(|text| !text.is_empty())
    }

    pub fn write(section: &str, account: bool, json: &str) {
        let Some(path) = path(section, account) else { return };
        if let Some(dir) = path.parent() {
            let _ = fs::create_dir_all(dir);
        }
        let _ = fs::write(path, json);
    }

    /// Borra las copias con datos de la cuenta.
    pub fn forget_account() {
        let Some(dir) = dir() else { return };
        let Ok(entries) = fs::read_dir(dir) else { return };
        for entry in entries.flatten() {
            if entry.file_name().to_string_lossy().starts_with("cuenta-") {
                let _ = fs::remove_file(entry.path());
            }
        }
    }
}

/// Lo que valen las secciones con la app abierta: pasado este tiempo, se piden otra vez al volver a ella.
const CADUCAN: std::time::Duration = std::time::Duration::from_secs(1800);
/// Copia de la lista entera de «Me gusta» (la de la sección son las primeras).
const MEGUSTA_TODAS: &str = "megusta-todas";

/// Publica y guarda la lista entera de «Me gusta» si ha cambiado.
fn guarda_todas(qt: &cxx_qt::CxxQtThread<qobject::Library>, generation: u64, tracks: &[ytm::Track]) {
    let json = serde_json::to_string(tracks).unwrap_or_default();
    cache::write(MEGUSTA_TODAS, true, &json);
    let ids = ids_de(tracks);
    let _ = qt.queue(move |mut library| {
        if library.load_generation == generation {
            library.as_mut().set_megusta_ids(QString::from(&ids));
            // Solo quien ya ha entrado en la sección la tiene en memoria.
            if !library.megusta_todas().is_empty() {
                library.set_megusta_todas(QString::from(&json));
            }
        }
    });
}

fn todas_guardadas() -> Vec<ytm::Track> {
    cache::read(MEGUSTA_TODAS, true).and_then(|json| serde_json::from_str(&json).ok()).unwrap_or_default()
}

fn ids_de(tracks: &[ytm::Track]) -> String {
    tracks.iter().map(|track| track.video_id.as_str()).filter(|id| !id.is_empty()).collect::<Vec<_>>().join(" ")
}

/// `todas` sin las `quitadas` y con las `primeras` que le falten delante, en su orden.
fn megusta_al_dia(mut todas: Vec<ytm::Track>, primeras: &[Zone], quitadas: &[String]) -> Vec<ytm::Track> {
    todas.retain(|track| !quitadas.contains(&track.video_id));
    let ya: std::collections::HashSet<String> = todas.iter().map(|track| track.video_id.clone()).collect();
    let nuevas = primeras
        .iter()
        .flat_map(|zone| &zone.items)
        // YouTube Music puede tardar en reflejar lo que se acaba de quitar.
        .filter(|item| !item.video_id.is_empty() && !ya.contains(&item.video_id) && !quitadas.contains(&item.video_id))
        .map(|item| ytm::item_track(item.clone()))
        .collect::<Vec<_>>();
    todas.splice(0..0, nuevas);
    todas
}

/// Biblioteca de la cuenta; si falla (sesión caducada) se sigue con lo público.
fn personal(result: ytm::Result<Vec<Zone>>) -> Vec<Zone> {
    result.unwrap_or_else(|error| {
        eprintln!("biblioteca personal: {error}");
        Vec::new()
    })
}

fn signed_in() -> bool {
    crate::account::with_session(|_| ()).is_some()
}

type Setter = fn(Pin<&mut qobject::Library>, QString);

/// Explorar sale de YouTube Music en vez de ListenBrainz (opción `explorarFuente`).
static EXPLORAR_YOUTUBE: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);

/// Lo fija `AppSettings` al arrancar y al cambiar la opción `explorarFuente`.
pub fn set_explorar_youtube(on: bool) {
    EXPLORAR_YOUTUBE.store(on, std::sync::atomic::Ordering::Relaxed);
}

/// Nombre de la copia en disco de Explorar según su fuente. La de ListenBrainz no depende de la
/// sesión de YouTube, sino del usuario de ListenBrainz.
fn explorar_cache(youtube: bool) -> &'static str {
    if youtube { "explorar" } else { "explorar-listenbrainz" }
}

/// Explorar con «Recomendados» delante ([catalogo](../docs/areas/catalogo.md)). Si no llegan, se
/// queda el resto (el detalle, a stderr); si falla el resto, al menos Recomendados.
fn with_recomendados(recomendados: ytm::Result<Zone>, rest: ytm::Result<Vec<Zone>>) -> ytm::Result<Vec<Zone>> {
    let recomendados = match recomendados {
        Ok(zone) if !zone.items.is_empty() => Some(zone),
        Ok(_) => None,
        Err(error) => {
            eprintln!("recomendados: {error}");
            None
        }
    };
    match (recomendados, rest) {
        (Some(zone), Ok(rest)) => Ok(std::iter::once(zone).chain(rest).collect()),
        (Some(zone), Err(error)) => {
            eprintln!("explorar: {error}");
            Ok(vec![zone])
        }
        (None, rest) => rest,
    }
}

/// Zonas de Álbumes: con sesión, los guardados primero y después las novedades.
fn albums_zones() -> ytm::Result<Vec<Zone>> {
    let mut zones = if signed_in() { personal(ytm::library_albums()) } else { Vec::new() };
    let mut news = ytm::browse("FEmusic_new_releases_albums")?;
    for zone in &mut news {
        zone.titulo = "Novedades".to_owned();
    }
    zones.extend(news);
    Ok(zones)
}

/// Selecciona hasta tres canciones de artistas distintos de «Me gusta» como semillas y devuelve
/// también el conjunto de todos los `video_id` ya marcados para no repetirlos en Explorar.
fn pick_like_seeds(liked: Vec<Zone>) -> (Vec<String>, std::collections::HashSet<String>) {
    let mut liked_ids = std::collections::HashSet::new();
    let mut seeds = Vec::new();
    let mut seen_artists = std::collections::HashSet::new();
    for item in liked.into_iter().flat_map(|zone| zone.items) {
        if item.video_id.is_empty() {
            continue;
        }
        liked_ids.insert(item.video_id.clone());
        if seeds.len() < 3 {
            let artist = item.subtitle.split(" • ").next().unwrap_or_default().to_lowercase();
            if artist.is_empty() || seen_artists.insert(artist) {
                seeds.push(item.video_id);
            }
        }
    }
    (seeds, liked_ids)
}

/// Sin cuenta de ListenBrainz pero con sesión de YouTube Music, siembra una zona de Explorar
/// a partir de hasta tres canciones variadas de «Me gusta» pidiendo sus relacionadas.
fn seeded_from_likes() -> Option<Zone> {
    if !signed_in() {
        return None;
    }
    let liked: Vec<Zone> = cache::read("megusta", true)
        .and_then(|json| serde_json::from_str(&json).ok())
        .filter(|zones: &Vec<Zone>| zones.iter().any(|z| !z.items.is_empty()))
        .or_else(|| ytm::liked_songs().ok())?;
    let (seeds, mut seen) = pick_like_seeds(liked);
    if seeds.is_empty() {
        return None;
    }
    let mut items = Vec::new();
    for video_id in seeds {
        let Ok(detail) = ytm::related(&video_id) else { continue };
        for track in detail.tracks {
            if track.video_id.is_empty() || !seen.insert(track.video_id.clone()) {
                continue;
            }
            items.push(ytm::Item {
                title: track.title,
                subtitle: if track.album.is_empty() {
                    track.artist
                } else {
                    format!("{} • {}", track.artist, track.album)
                },
                thumb: track.thumb,
                kind: "song".to_owned(),
                video_id: track.video_id,
                ..ytm::Item::default()
            });
            if items.len() >= 25 {
                break;
            }
        }
        if items.len() >= 25 {
            break;
        }
    }
    (!items.is_empty()).then_some(Zone { clave: String::new(), titulo: "Según tus «Me gusta»".to_owned(), items })
}

/// Historial de escucha de la cuenta; sin sesión, vacío.
fn history() -> ytm::Result<Vec<Zone>> {
    if signed_in() { ytm::browse("FEmusic_history") } else { Ok(Vec::new()) }
}

/// Elementos por zona que se envían a la interfaz; las páginas traen cientos.
const ZONE_LIMIT: usize = 60;

/// Una zona recortada a `ZONE_LIMIT` elementos, sin copiarlos: solo se escribe como JSON.
#[derive(serde::Serialize)]
struct ZoneView<'a> {
    #[serde(skip_serializing_if = "str::is_empty")]
    clave: &'a str,
    titulo: &'a str,
    items: &'a [ytm::Item],
}

fn to_json(zones: &[Zone]) -> String {
    let trimmed: Vec<ZoneView> = zones
        .iter()
        .map(|zone| ZoneView { clave: &zone.clave, titulo: &zone.titulo, items: &zone.items[..zone.items.len().min(ZONE_LIMIT)] })
        .collect();
    serde_json::to_string(&trimmed).unwrap_or_default()
}

impl qobject::Library {
    fn load(self: Pin<&mut Self>) {
        self.carga(true);
    }

    fn refresca(self: Pin<&mut Self>, ya: bool) -> bool {
        let reciente = self.cargada.is_some_and(|cuando| cuando.elapsed().is_ok_and(|hace| hace < CADUCAN));
        if *self.loading() || (!ya && reciente) {
            return false;
        }
        self.carga(false);
        true
    }

    /// `copia`: enseña primero lo guardado la última vez (al arrancar y al cambiar de cuenta).
    fn carga(mut self: Pin<&mut Self>, copia: bool) {
        let generation = {
            use cxx_qt::CxxQtType;
            let generation = self.load_generation + 1;
            let mut rust = self.as_mut().rust_mut();
            rust.load_generation = generation;
            rust.cargada = Some(std::time::SystemTime::now());
            generation
        };
        self.as_mut().set_loading(true);
        self.as_mut().set_error(QString::default());

        let sections: [(&str, fn() -> ytm::Result<Vec<Zone>>, Setter); 5] = [
            ("inicio", || ytm::browse("FEmusic_home"), |library, json| library.set_inicio(json)),
            ("albumes", albums_zones, |library, json| library.set_albumes(json)),
            (
                "playlists",
                // Solo las de tu biblioteca de YouTube Music; sin sesión queda vacía. Si falla la
                // red se queda la copia guardada (y con ella sus categorías) en vez de vaciarse.
                || if signed_in() { ytm::library_playlists() } else { Ok(Vec::new()) },
                |library, json| library.set_playlists(json),
            ),
            // Secciones solo con sesión; sin ella quedan vacías y la interfaz lo explica.
            // Si falla la red, como las demás: se queda la copia.
            ("megusta", || if signed_in() { ytm::liked_songs() } else { Ok(Vec::new()) }, |library, json| library.set_megusta(json)),
            ("historial", history, |library, json| library.set_historial(json)),
        ];

        // Lo guardado la última vez se muestra ya; la red lo sustituye al llegar.
        let account = signed_in();
        if copia {
            for (name, _, set) in &sections {
                if let Some(json) = cache::read(name, account) {
                    set(self.as_mut(), QString::from(&json));
                }
            }
            self.as_mut().set_megusta_todas(QString::default());
            self.as_mut().set_megusta_ids(QString::default());
        }

        self.as_mut().load_explorar(generation);
        self.as_mut().set_rechazadas(QString::from(&crate::rechazadas::json()));
        self.as_mut().load_novedades(generation);

        let qt = self.qt_thread();
        thread::spawn(move || {
            if copia && account {
                let todas = todas_guardadas();
                let ids = QString::from(&ids_de(&todas));
                let _ = qt.queue(move |library| {
                    if library.load_generation == generation {
                        library.set_megusta_ids(ids);
                    }
                });
            }
            for (name, fetch, set) in sections {
                let result = fetch();
                let json = result.as_ref().ok().map(|zones| to_json(zones));
                if let Some(json) = &json {
                    cache::write(name, account, json);
                }
                let _ = qt.queue(move |mut library| {
                    if library.load_generation != generation {
                        return;
                    }
                    match (json, result) {
                        (Some(json), _) => set(library.as_mut(), QString::from(&json)),
                        (None, Err(error)) => library.as_mut().set_error(QString::from(&error)),
                        (None, Ok(_)) => {}
                    }
                });
            }
            let _ = qt.queue(move |library| {
                if library.load_generation == generation {
                    library.set_loading(false);
                }
            });
            // Todos tus «Me gusta»: sin ellos, el corazón de lo que te gustó hace tiempo saldría vacío.
            if account {
                match ytm::playlist_tracks("LM") {
                    Ok(tracks) => guarda_todas(&qt, generation, &tracks),
                    Err(error) => eprintln!("me gusta, entera: {error}"),
                }
            }
        });
    }

    /// Los discos nuevos que ya se conocían, al momento, y los que hayan salido, según se encuentran.
    /// Empieza al rato de abrir la app: no compite con la primera canción ni con las secciones.
    fn load_novedades(mut self: Pin<&mut Self>, generation: u64) {
        if !signed_in() {
            self.as_mut().set_novedades(QString::default());
            self.set_novedades_sin_ver(false);
            return;
        }
        let qt = self.qt_thread();
        thread::spawn(move || {
            // Generación de la carga en curso, para dejarlo si cambia la sesión.
            let vigente = std::sync::Arc::new(std::sync::atomic::AtomicBool::new(true));
            let marca = vigente.clone();
            let publica = |estado: &crate::novedades::Estado| {
                let (json, sin_ver) = (serde_json::to_string(&estado.discos()).unwrap_or_default(), estado.sin_ver);
                let marca = marca.clone();
                let _ = qt.queue(move |mut library| {
                    if library.load_generation == generation {
                        library.as_mut().set_novedades(QString::from(&json));
                        library.set_novedades_sin_ver(sin_ver);
                    } else {
                        marca.store(false, std::sync::atomic::Ordering::Relaxed);
                    }
                });
            };
            publica(&crate::novedades::Estado::lee());
            thread::sleep(NOVEDADES_ESPERAN);
            let sigue = || signed_in() && vigente.load(std::sync::atomic::Ordering::Relaxed);
            if sigue() {
                crate::novedades::mira(&sigue, &publica);
            }
        });
    }

    fn ver_novedades(mut self: Pin<&mut Self>) {
        if !*self.novedades_sin_ver() {
            return;
        }
        self.as_mut().set_novedades_sin_ver(false);
        thread::spawn(|| {
            let mut estado = crate::novedades::Estado::lee();
            estado.sin_ver = false;
            estado.guarda();
        });
    }

    fn seguir_artista(mut self: Pin<&mut Self>, canal: &QString, nombre: &QString, seguir: bool) {
        let (canal, nombre) = (canal.to_string(), nombre.to_string());
        if canal.is_empty() {
            return;
        }
        self.as_mut().marca_seguido(&canal, seguir);
        let qt = self.qt_thread();
        thread::spawn(move || {
            let result = ytm::follow(&canal, seguir);
            let mensaje = match &result {
                Ok(()) if seguir => crate::i18n::tf("Sigues a {0}", &[&nombre]),
                Ok(()) => crate::i18n::tf("Ya no sigues a {0}", &[&nombre]),
                Err(error) => {
                    eprintln!("seguir a {nombre}: {error}");
                    error.clone()
                }
            };
            let _ = qt.queue(move |mut library| {
                if result.is_err() {
                    library.as_mut().marca_seguido(&canal, !seguir);
                }
                library.aviso(QString::from(&mensaje));
            });
        });
    }

    fn marca_seguido(self: Pin<&mut Self>, canal: &str, seguido: bool) {
        let Ok(mut detail) = serde_json::from_str::<ytm::Detail>(&self.detalle().to_string()) else { return };
        if detail.canal == canal {
            detail.seguido = seguido;
            self.set_detalle(QString::from(&serde_json::to_string(&detail).unwrap_or_default()));
        }
    }

    fn rechazar(self: Pin<&mut Self>, video_id: &QString, titulo: &QString, rechazar: bool) {
        let (video_id, titulo) = (video_id.to_string(), titulo.to_string());
        let qt = self.qt_thread();
        thread::spawn(move || {
            crate::rechazadas::marca(&video_id, rechazar);
            let json = crate::rechazadas::json();
            if signed_in() {
                let result = if rechazar { ytm::dislike(&video_id) } else { ytm::remove_like(&video_id) };
                // En el equipo ya está hecho: si la cuenta falla no se deshace.
                if let Err(error) = result {
                    eprintln!("no me gusta {video_id}: {error}");
                }
            }
            let mensaje = if rechazar {
                crate::i18n::tf("«{0}» no volverá a salir en la radio", &[&titulo])
            } else {
                crate::i18n::tf("«{0}» puede volver a salir en la radio", &[&titulo])
            };
            let _ = qt.queue(move |mut library| {
                library.as_mut().set_rechazadas(QString::from(&json));
                if rechazar {
                    // En YouTube Music, «No me gusta» quita el «Me gusta».
                    library.as_mut().gustado(QString::default(), false, QString::from(&video_id), false);
                }
                library.aviso(QString::from(&mensaje));
            });
        });
    }

    /// Explorar sale de ListenBrainz ([ADR-19](../docs/decisions/ADR-19-explorar-con-listenbrainz.md))
    /// o, si se elige en Opciones, de YouTube Music ([ADR-20](../docs/decisions/ADR-20-fuente-de-explorar-a-elegir.md)).
    /// Va en su propio hilo: la primera vez ListenBrainz busca cada canción recomendada en YouTube
    /// Music y tarda, y no debe retrasar las demás secciones. Cada zona aparece en cuanto está lista.
    fn load_explorar(mut self: Pin<&mut Self>, generation: u64) {
        let youtube = EXPLORAR_YOUTUBE.load(std::sync::atomic::Ordering::Relaxed);
        let name = explorar_cache(youtube);
        // Sin copia de esta fuente se vacía: no se muestra la de la otra mientras llega.
        let stored = cache::read(name, false).unwrap_or_default();
        self.as_mut().set_explorar(QString::from(&stored));
        // Si Recomendados no llega, se queda la de la copia: si no, las tarjetas se correrían
        // un sitio bajo el ratón.
        let previous = serde_json::from_str::<Vec<Zone>>(&stored)
            .ok()
            .and_then(|zones| zones.into_iter().next())
            .filter(|zone| zone.titulo == ytm::RECOMENDADOS);
        let recomendados = move || {
            ytm::recomendados().or_else(|error| match &previous {
                Some(zone) => {
                    eprintln!("recomendados: {error}; se queda la copia guardada");
                    Ok(zone.clone())
                }
                None => Err(error),
            })
        };
        let qt = self.qt_thread();
        thread::spawn(move || {
            let partial = qt.clone();
            let publish = move |zones: &[Zone]| {
                let json = to_json(zones);
                let _ = partial.queue(move |library| {
                    if library.load_generation == generation {
                        library.set_explorar(QString::from(&json));
                    }
                });
            };
            let result = if youtube {
                // Recomendados (Inicio) y Explorar a la vez: tarda lo que la más lenta.
                let (recomendados, explore) = thread::scope(|scope| {
                    let recomendados = scope.spawn(&recomendados);
                    let explore = ytm::browse("FEmusic_explore");
                    (recomendados.join().unwrap_or_else(|_| Err("Recomendados falló.".to_owned())), explore)
                });
                with_recomendados(recomendados, explore)
            } else {
                // ListenBrainz tarda segundos: Recomendados se ve antes, sola.
                let mut first: Vec<Zone> = with_recomendados(recomendados(), Ok(Vec::new())).unwrap_or_default();
                if !first.is_empty() {
                    publish(&first);
                }
                let user = crate::plugins::listenbrainz_user();
                // Sin cuenta de ListenBrainz pero con sesión, añade una zona sembrada con «Me gusta».
                if user.as_deref().unwrap_or_default().is_empty() {
                    if let Some(zone) = seeded_from_likes() {
                        first.push(zone);
                        publish(&first);
                    }
                }
                listenbrainz::explorar(user.as_deref(), |zones| publish(&[first.as_slice(), zones].concat()))
                    .map(|zones| [first.clone(), zones].concat())
                    .or_else(|error| if first.is_empty() { Err(error) } else { Ok(first.clone()) })
            };
            match result {
                Ok(zones) => {
                    let json = to_json(&zones);
                    cache::write(name, false, &json);
                    let _ = qt.queue(move |library| {
                        if library.load_generation == generation {
                            library.set_explorar(QString::from(&json));
                        }
                    });
                }
                Err(error) => {
                    let _ = qt.queue(move |library| {
                        if library.load_generation == generation {
                            library.set_error(QString::from(&error));
                        }
                    });
                }
            }
        });
    }

    fn load_historial(mut self: Pin<&mut Self>) {
        use cxx_qt::CxxQtType;
        let request = self.history_request + 1;
        self.as_mut().rust_mut().history_request = request;
        let qt = self.qt_thread();
        thread::spawn(move || {
            let result = history();
            let json = result.as_ref().ok().map(|zones| to_json(zones));
            if let Some(json) = &json {
                cache::write("historial", true, json);
            }
            if let Err(error) = &result {
                eprintln!("historial de escucha: {error}");
            }
            let _ = qt.queue(move |library| {
                if library.history_request == request {
                    if let Some(json) = json {
                        library.set_historial(QString::from(&json));
                    }
                }
            });
        });
    }

    fn open_detail(mut self: Pin<&mut Self>, item: &QString) {
        use cxx_qt::CxxQtType;
        let Ok(item) = serde_json::from_str::<ytm::Item>(&item.to_string()) else { return };
        let request = self.detail_request + 1;
        self.as_mut().rust_mut().detail_request = request;
        self.as_mut().olvida_sugerencias();
        // Se muestra al momento lo que ya se sabe; las canciones llegan después.
        let preview = ytm::Detail {
            title: item.title.clone(),
            subtitle: item.subtitle.clone(),
            thumb: item.thumb.clone(),
            kind: item.kind.clone(),
            playlist_id: item.playlist_id.clone(),
            ..ytm::Detail::default()
        };
        self.as_mut().set_detalle(QString::from(&serde_json::to_string(&preview).unwrap_or_default()));
        self.as_mut().set_detalle_loading(true);

        let qt = self.qt_thread();
        thread::spawn(move || {
            let result = if item.browse_id.starts_with(listenbrainz::PLAYLIST_PREFIX) {
                listenbrainz::detail(&item)
            } else {
                ytm::detail(&item)
            };
            let _ = qt.queue(move |mut library| {
                if library.detail_request != request {
                    return;
                }
                match result {
                    Ok(detail) => library.as_mut().set_detalle(QString::from(&serde_json::to_string(&detail).unwrap_or_default())),
                    Err(error) => library.as_mut().set_error(QString::from(&error)),
                }
                library.set_detalle_loading(false);
            });
        });
    }

    fn open_related(mut self: Pin<&mut Self>, item: &QString, que: &QString) {
        use cxx_qt::CxxQtType;
        let Ok(value) = serde_json::from_str::<serde_json::Value>(&item.to_string()) else { return };
        let field = |key: &str| value.get(key).and_then(serde_json::Value::as_str).unwrap_or_default().to_owned();
        let artist_wanted = que.to_string() == "artist";
        let related = que.to_string() == "related";
        let (kind, video_id, browse_id, title) = (field("kind"), field("videoId"), field("browseId"), field("title"));
        // Nombre del artista que ya se conoce: el de la pista o el primero del subtítulo.
        let known_artist = {
            let artist = field("artist");
            let artist = if artist.is_empty() { field("subtitle") } else { artist };
            // Los resultados de búsqueda empiezan por el tipo («Canción • Artista • …»).
            artist
                .split(" • ")
                .map(str::trim)
                .find(|part| !matches!(*part, "Canción" | "Vídeo" | "Video" | "Song" | "Episodio"))
                .unwrap_or_default()
                .to_owned()
        };
        if video_id.is_empty() && !(artist_wanted && kind == "album" && !browse_id.is_empty()) {
            return;
        }
        if related {
            self.open_song_related(video_id, title, field("thumb"), known_artist);
            return;
        }
        let request = self.detail_request + 1;
        self.as_mut().rust_mut().detail_request = request;
        self.as_mut().olvida_sugerencias();
        let preview = ytm::Detail {
            title: if artist_wanted { known_artist } else { String::new() },
            kind: if artist_wanted { "artist".to_owned() } else { "album".to_owned() },
            ..ytm::Detail::default()
        };
        self.as_mut().set_detalle(QString::from(&serde_json::to_string(&preview).unwrap_or_default()));
        self.as_mut().set_detalle_loading(true);

        let qt = self.qt_thread();
        thread::spawn(move || {
            let target: Result<ytm::Item, String> = (|| {
                if artist_wanted {
                    let artist = if kind == "album" && video_id.is_empty() {
                        ytm::album_info(&browse_id)?.1
                    } else {
                        ytm::song_links(&video_id)?.artist
                    };
                    artist.ok_or_else(|| format!("«{title}» no tiene página de artista"))
                } else {
                    let album = ytm::song_links(&video_id)?.album
                        .ok_or_else(|| format!("«{title}» no tiene álbum en YouTube Music"))?;
                    Ok(ytm::album_info(&album.browse_id)?.0)
                }
            })();
            let result = target.and_then(|target| {
                ytm::detail(&target).map(|mut detail| {
                    if detail.thumb.is_empty() {
                        detail.thumb = target.thumb.clone();
                    }
                    detail
                })
            });
            let _ = qt.queue(move |mut library| {
                if library.detail_request != request {
                    return;
                }
                match result {
                    Ok(detail) => {
                        library.as_mut().set_detalle(QString::from(&serde_json::to_string(&detail).unwrap_or_default()));
                        library.set_detalle_loading(false);
                    }
                    Err(error) => {
                        eprintln!("ir al {}: {error}", if artist_wanted { "artista" } else { "álbum" });
                        library.as_mut().close_detail();
                        let mensaje = if error.starts_with('«') { error } else if artist_wanted {
                            "No se pudo abrir el artista".to_owned()
                        } else {
                            "No se pudo abrir el álbum".to_owned()
                        };
                        library.aviso(QString::from(&mensaje));
                    }
                }
            });
        });
    }

    /// «Relacionado» de una canción (`ytm::related`): su carátula y su título se ven al momento,
    /// las filas llegan del hilo.
    fn open_song_related(mut self: Pin<&mut Self>, video_id: String, title: String, thumb: String, artist: String) {
        use cxx_qt::CxxQtType;
        let request = self.detail_request + 1;
        self.as_mut().rust_mut().detail_request = request;
        self.as_mut().olvida_sugerencias();
        let heading = if artist.is_empty() { format!("Como «{title}»") } else { format!("Como «{title}» · {artist}") };
        let preview = ytm::Detail {
            title: "Relacionado".to_owned(),
            subtitle: heading.clone(),
            thumb: thumb.clone(),
            kind: "related".to_owned(),
            ..ytm::Detail::default()
        };
        self.as_mut().set_detalle(QString::from(&serde_json::to_string(&preview).unwrap_or_default()));
        self.as_mut().set_detalle_loading(true);
        let qt = self.qt_thread();
        thread::spawn(move || {
            let result = ytm::related(&video_id).map(|mut detail| {
                detail.title = "Relacionado".to_owned();
                detail.subtitle = heading;
                detail.thumb = thumb;
                detail
            });
            let _ = qt.queue(move |mut library| {
                if library.detail_request != request {
                    return;
                }
                match result {
                    Ok(detail) => {
                        library.as_mut().set_detalle(QString::from(&serde_json::to_string(&detail).unwrap_or_default()));
                        library.set_detalle_loading(false);
                    }
                    Err(error) => {
                        eprintln!("relacionado: {error}");
                        library.as_mut().close_detail();
                        library.aviso(QString::from(&crate::i18n::t("No se pudieron cargar los relacionados")));
                    }
                }
            });
        });
    }

    fn open_zona(mut self: Pin<&mut Self>, zona: &QString) {
        use cxx_qt::CxxQtType;
        let texto = zona.to_string();
        let Ok(zona) = serde_json::from_str::<Zone>(&texto) else { return };
        // De dónde viene, si no es de Explorar (una mezcla de la Historia).
        let detalle = serde_json::from_str::<serde_json::Value>(&texto).ok().and_then(|z| z["detalle"].as_str().map(str::to_owned));
        // Anula lo que estuviera llegando de un detalle anterior.
        self.as_mut().rust_mut().detail_request += 1;
        self.as_mut().olvida_sugerencias();
        let mut detail = ytm::Detail {
            title: zona.titulo.clone(),
            subtitle: detalle.unwrap_or_else(|| "Explorar".to_owned()),
            thumb: zona.items.first().map(|item| item.thumb.clone()).unwrap_or_default(),
            kind: "zona".to_owned(),
            ..ytm::Detail::default()
        };
        if ytm::all_songs(&zona.items) {
            detail.tracks = zona.items.into_iter().map(ytm::item_track).collect();
        } else {
            // El detalle cuenta las canciones él mismo; lo demás, aquí.
            let first = zona.items.first().map(|item| item.kind.as_str()).unwrap_or_default();
            let same = zona.items.iter().all(|item| item.kind == first);
            let name = match (same, first) {
                (true, "album") => "álbumes",
                (true, "playlist") => "listas",
                (true, "artist") => "artistas",
                _ => "elementos",
            };
            detail.subtitle = format!("Explorar · {} {name}", zona.items.len());
            detail.zonas = vec![zona];
        }
        self.as_mut().set_detalle_loading(false);
        self.as_mut().set_detalle(QString::from(&serde_json::to_string(&detail).unwrap_or_default()));
    }

    fn load_sugerencias(mut self: Pin<&mut Self>) {
        use cxx_qt::CxxQtType;
        let Ok(detail) = serde_json::from_str::<ytm::Detail>(&self.detalle().to_string()) else { return };
        if !detail.propia || detail.tracks.is_empty() || self.sugerencias_loading {
            return;
        }
        let request = self.sugerencias_request + 1;
        let vuelta = self.sugerencias_vuelta;
        let primera = Some(detail.sugerencias).filter(|token| vuelta == 0 && !token.is_empty());
        let continuacion = self.sugerencias_mas.clone().or(primera);
        self.as_mut().rust_mut().sugerencias_request = request;
        self.as_mut().rust_mut().sugerencias_vuelta = vuelta + 1;
        self.as_mut().set_sugerencias_loading(true);
        let qt = self.qt_thread();
        thread::spawn(move || {
            let resultado = crate::mezclas::sugerencias(&detail.tracks, continuacion.as_deref(), vuelta);
            let _ = qt.queue(move |mut library| {
                if library.sugerencias_request != request {
                    return;
                }
                library.as_mut().set_sugerencias_loading(false);
                // Sin sugerencias no hay nada que enseñar, y tampoco es un error que contar.
                let (pistas, mas) = resultado.inspect_err(|error| eprintln!("sugerencias: {error}")).unwrap_or_default();
                library.as_mut().rust_mut().sugerencias_mas = mas;
                library.set_sugerencias(QString::from(&serde_json::to_string(&pistas).unwrap_or_default()));
            });
        });
    }

    fn open_lista(mut self: Pin<&mut Self>, detalle: &QString) {
        use cxx_qt::CxxQtType;
        let Ok(detail) = serde_json::from_str::<ytm::Detail>(&detalle.to_string()) else { return };
        // Anula lo que estuviera llegando de un detalle anterior.
        self.as_mut().rust_mut().detail_request += 1;
        self.as_mut().olvida_sugerencias();
        self.as_mut().set_detalle_loading(false);
        self.set_detalle(QString::from(&serde_json::to_string(&detail).unwrap_or_default()));
    }

    /// Se abre otro detalle: lo sugerido para el anterior no vale.
    fn olvida_sugerencias(mut self: Pin<&mut Self>) {
        use cxx_qt::CxxQtType;
        {
            let mut rust = self.as_mut().rust_mut();
            rust.sugerencias_request += 1;
            rust.sugerencias_vuelta = 0;
            rust.sugerencias_mas = None;
        }
        self.as_mut().set_sugerencias_loading(false);
        self.set_sugerencias(QString::default());
    }

    fn refresca_detalle(self: Pin<&mut Self>) {
        let Ok(detail) = serde_json::from_str::<ytm::Detail>(&self.detalle().to_string()) else { return };
        if detail.playlist_id.is_empty() {
            return;
        }
        let request = self.detail_request;
        let item = ytm::Item {
            title: detail.title,
            subtitle: detail.subtitle,
            thumb: detail.thumb,
            kind: detail.kind,
            playlist_id: detail.playlist_id,
            ..ytm::Item::default()
        };
        let qt = self.qt_thread();
        thread::spawn(move || {
            let Ok(detail) = ytm::detail(&item).inspect_err(|error| eprintln!("detalle: {error}")) else { return };
            let _ = qt.queue(move |library| {
                if library.detail_request == request {
                    library.set_detalle(QString::from(&serde_json::to_string(&detail).unwrap_or_default()));
                }
            });
        });
    }

    fn buscar_artistas(mut self: Pin<&mut Self>, texto: &QString) {
        use cxx_qt::CxxQtType;
        let request = self.artistas_request + 1;
        self.as_mut().rust_mut().artistas_request = request;
        let texto = texto.to_string().trim().to_owned();
        if texto.is_empty() {
            self.set_artistas(QString::default());
            return;
        }
        let qt = self.qt_thread();
        thread::spawn(move || {
            let hallados = ytm::search_artists(&texto).inspect_err(|error| eprintln!("buscar artistas: {error}")).unwrap_or_default();
            let hallados: Vec<ytm::Item> = hallados.into_iter().filter(|item| item.kind == "artist").take(8).collect();
            let _ = qt.queue(move |library| {
                if library.artistas_request == request {
                    library.set_artistas(QString::from(&serde_json::to_string(&hallados).unwrap_or_default()));
                }
            });
        });
    }

    fn mezclar_artistas(mut self: Pin<&mut Self>, elegidos: &QString) {
        use cxx_qt::CxxQtType;
        let Ok(elegidos) = serde_json::from_str::<Vec<crate::mezclas::Elegido>>(&elegidos.to_string()) else { return };
        if elegidos.is_empty() || elegidos.len() > 5 {
            return;
        }
        // Comparte contador con la búsqueda de artistas: las dos son de la misma hoja.
        let request = self.artistas_request + 1;
        self.as_mut().rust_mut().artistas_request = request;
        let qt = self.qt_thread();
        thread::spawn(move || {
            let mezcla = crate::mezclas::de_artistas(&elegidos);
            let _ = qt.queue(move |library| {
                if library.artistas_request != request {
                    return;
                }
                let (pistas, error) = match mezcla {
                    Ok(pistas) => (serde_json::to_string(&pistas).unwrap_or_default(), String::new()),
                    Err(error) if error.is_empty() => (String::new(), crate::i18n::t("No hay canciones suyas en YouTube Music.")),
                    Err(error) => (String::new(), error),
                };
                library.mezcla_hecha(QString::from(&pistas), QString::from(&error));
            });
        });
    }

    fn ordena_filas(&self, filas: &QString, guardado: &QString) -> QString {
        QString::from(&crate::inicio::ordena(&filas.to_string(), &guardado.to_string()))
    }

    fn cambia_filas(&self, filas: &QString, guardado: &QString, cual: i32, que: &QString) -> QString {
        let Ok(cual) = usize::try_from(cual) else { return QString::default() };
        QString::from(&crate::inicio::cambia(&filas.to_string(), &guardado.to_string(), cual, &que.to_string()))
    }

    fn close_detail(mut self: Pin<&mut Self>) {
        use cxx_qt::CxxQtType;
        self.as_mut().rust_mut().detail_request += 1;
        self.as_mut().olvida_sugerencias();
        self.as_mut().set_detalle_loading(false);
        self.set_detalle(QString::default());
    }

    fn set_playlist_cover(self: Pin<&mut Self>, playlist_id: &QString, path: &QString) {
        let playlist_id = playlist_id.to_string();
        let path = crate::historia::ruta_local(&path.to_string());
        let qt = self.qt_thread();
        thread::spawn(move || {
            // YouTube rechaza imágenes enormes; con 10 MB sobra para una portada.
            let result = match std::fs::read(&path) {
                Ok(bytes) if bytes.len() > 10 * 1024 * 1024 => {
                    Err(crate::i18n::t("La imagen pesa demasiado (máximo 10 MB)."))
                }
                Ok(bytes) => ytm::set_playlist_cover(&playlist_id, &bytes),
                Err(error) => Err(crate::i18n::tf("No se pudo leer la imagen: {0}", &[&error.to_string()])),
            };
            if let Err(error) = &result {
                eprintln!("portada de {playlist_id}: {error}");
            }
            let error = result.err().unwrap_or_default();
            let _ = qt.queue(move |library| {
                library.portada_lista(QString::from(&playlist_id), QString::from(&error));
            });
        });
    }

    fn add_to_playlist(self: Pin<&mut Self>, playlist_id: &QString, titulo: &QString, item: &QString) {
        let playlist_id = playlist_id.to_string();
        let titulo = titulo.to_string();
        let Ok(value) = serde_json::from_str::<serde_json::Value>(&item.to_string()) else { return };
        let field = |key: &str| value[key].as_str().unwrap_or_default().to_owned();
        let (video_id, source, name) = (field("videoId"), field("playlistId"), field("title"));
        // Una pista de la cola o una canción suelta llevan `videoId`; un álbum o playlist, solo
        // su lista. (Las canciones de «Me gusta» llevan también `playlistId`: manda la canción.)
        if video_id.is_empty() && source.is_empty() {
            return;
        }
        let qt = self.qt_thread();
        thread::spawn(move || {
            let result = ytm::add_to_playlist(&playlist_id, &video_id, if video_id.is_empty() { &source } else { "" });
            let (mensaje, error) = match result {
                Ok(true) => {
                    // La cola guardada de esa playlist ya no está completa.
                    crate::player::forget_queue(&playlist_id);
                    (crate::i18n::tf("«{0}» guardada en «{1}»", &[&name, &titulo]), false)
                }
                Ok(false) => (crate::i18n::tf("«{0}» ya estaba en «{1}»", &[&name, &titulo]), false),
                Err(error) => {
                    eprintln!("guardar en {playlist_id}: {error}");
                    (error, true)
                }
            };
            let _ = qt.queue(move |library| library.guardado(QString::from(&mensaje), error));
        });
    }

    fn like(self: Pin<&mut Self>, video_id: &QString, titulo: &QString, gusta: bool) {
        let video_id = video_id.to_string();
        let titulo = titulo.to_string();
        let generation = self.load_generation;
        let qt = self.qt_thread();
        thread::spawn(move || {
            let result = if gusta { ytm::like(&video_id) } else { ytm::remove_like(&video_id) };
            if let Err(error) = &result {
                eprintln!("me gusta {video_id} ({gusta}): {error}");
            }
            let (mensaje, error) = match &result {
                Ok(()) if gusta => (crate::i18n::tf("«{0}» está en tus «Me gusta»", &[&titulo]), false),
                Ok(()) => (crate::i18n::tf("«{0}» ya no está en tus «Me gusta»", &[&titulo]), false),
                Err(error) => (error.clone(), true),
            };
            let id = video_id.clone();
            let _ = qt.queue(move |library| {
                library.gustado(QString::from(&mensaje), error, QString::from(&id), gusta)
            });
            if result.is_err() {
                return;
            }
            // Las primeras se piden otra vez; la lista entera, si estaba, se pone al día con ellas.
            let zones = ytm::liked_songs();
            let _ = qt.queue(move |mut library| {
                if library.load_generation != generation {
                    return;
                }
                if let Ok(zones) = &zones {
                    let json = to_json(zones);
                    cache::write("megusta", true, &json);
                    library.as_mut().set_megusta(QString::from(&json));
                }
                let quitadas = if gusta { Vec::new() } else { vec![video_id] };
                library.pon_al_dia_todas(zones.unwrap_or_default(), quitadas);
            });
        });
    }

    fn save_album(self: Pin<&mut Self>, playlist_id: &QString, titulo: &QString, guardar: bool) {
        let playlist_id = playlist_id.to_string();
        let titulo = titulo.to_string();
        let generation = self.load_generation;
        let qt = self.qt_thread();
        thread::spawn(move || {
            let result = if guardar { ytm::save_album(&playlist_id) } else { ytm::remove_album(&playlist_id) };
            if let Err(error) = &result {
                eprintln!("guardar álbum {playlist_id} ({guardar}): {error}");
            }
            let (mensaje, error) = match &result {
                Ok(()) if guardar => (crate::i18n::tf("«{0}» guardado en tu biblioteca", &[&titulo]), false),
                Ok(()) => (crate::i18n::tf("«{0}» quitado de tu biblioteca", &[&titulo]), false),
                Err(error) => (error.clone(), true),
            };
            let id = playlist_id.clone();
            let _ = qt.queue(move |library| {
                library.album_guardado(QString::from(&mensaje), error, QString::from(&id), guardar)
            });
            if result.is_err() {
                return;
            }
            let Ok(zones) = albums_zones() else { return };
            let json = to_json(&zones);
            cache::write("albumes", true, &json);
            let _ = qt.queue(move |library| {
                if library.load_generation == generation {
                    library.set_albumes(QString::from(&json));
                }
            });
        });
    }

    /// La lista entera de «Me gusta» tras dar o quitar alguno, sin volver a pedirla.
    fn pon_al_dia_todas(self: Pin<&mut Self>, primeras: Vec<Zone>, quitadas: Vec<String>) {
        let generation = self.load_generation;
        let qt = self.qt_thread();
        thread::spawn(move || {
            let todas = todas_guardadas();
            if !todas.is_empty() {
                guarda_todas(&qt, generation, &megusta_al_dia(todas, &primeras, &quitadas));
            }
        });
    }

    fn load_megusta_todas(mut self: Pin<&mut Self>) {
        if *self.megusta_loading() || !self.megusta_todas().is_empty() || !signed_in() {
            return;
        }
        self.as_mut().set_megusta_loading(true);
        let generation = self.load_generation;
        let qt = self.qt_thread();
        thread::spawn(move || {
            // La copia se pone al día en cada carga: entrar en la sección no pide nada a la red.
            let guardadas = todas_guardadas();
            let result = if guardadas.is_empty() { ytm::playlist_tracks("LM") } else { Ok(guardadas) };
            let _ = qt.queue(move |mut library| {
                library.as_mut().set_megusta_loading(false);
                if library.load_generation != generation {
                    return;
                }
                match result {
                    Ok(tracks) => {
                        let json = serde_json::to_string(&tracks).unwrap_or_default();
                        cache::write(MEGUSTA_TODAS, true, &json);
                        library.as_mut().set_megusta_ids(QString::from(&ids_de(&tracks)));
                        library.set_megusta_todas(QString::from(&json));
                    }
                    Err(error) => {
                        eprintln!("me gusta, entera: {error}");
                        library.aviso(QString::from(&crate::i18n::t("No se pudieron cargar todas tus canciones de «Me gusta»")));
                    }
                }
            });
        });
    }

    fn create_playlist(self: Pin<&mut Self>, titulo: &QString, descripcion: &QString, privacidad: &QString, item: &QString, cuenta: &QString) {
        let (titulo, descripcion, privacidad) = (titulo.to_string().trim().to_owned(), descripcion.to_string(), privacidad.to_string());
        if titulo.is_empty() {
            return;
        }
        let cuenta = cuenta.to_string();
        let value: serde_json::Value = serde_json::from_str(&item.to_string()).unwrap_or_default();
        let field = |key: &str| value[key].as_str().unwrap_or_default().to_owned();
        // Varias canciones elegidas llegan en `pistas`; una suelta, en la raíz.
        let varias: Vec<ytm::Track> = serde_json::from_value(value["pistas"].clone()).unwrap_or_default();
        let thumb = varias.first().map_or_else(|| field("thumb"), |track| track.thumb.clone());
        let videos: Vec<String> =
            varias.into_iter().map(|track| track.video_id).chain([field("videoId")]).filter(|id| !id.is_empty()).collect();
        let source = field("playlistId");
        self.cambia_playlists("creada", move || {
            let id = ytm::create_playlist(&titulo, &descripcion, &privacidad, &videos)?;
            let mut mensaje = crate::i18n::tf("Playlist «{0}» creada", &[&titulo]);
            if videos.is_empty() && !source.is_empty() {
                // La playlist ya existe: si sus canciones no entran, se dice y se queda vacía.
                if let Err(error) = ytm::add_to_playlist(&id, "", &source) {
                    eprintln!("canciones de {source} en {id}: {error}");
                    mensaje = crate::i18n::tf("«{0}» se creó, pero sin sus canciones", &[&titulo]);
                }
            }
            let item = ytm::Item {
                title: titulo,
                // Como las demás: empieza por la cuenta, que es como se sabe que es propia.
                subtitle: if cuenta.is_empty() { String::new() } else { format!("{cuenta} • Playlist") },
                thumb,
                kind: "playlist".to_owned(),
                browse_id: format!("VL{id}"),
                playlist_id: id.clone(),
                ..ytm::Item::default()
            };
            Ok((id, mensaje, Some(Cambio::Creada(item))))
        });
    }

    fn edit_playlist(self: Pin<&mut Self>, playlist_id: &QString, cambios: &QString) {
        let id = playlist_id.to_string();
        let Ok(cambios) = serde_json::from_str::<ytm::Changes>(&cambios.to_string()) else { return };
        if id.is_empty() || cambios.titulo.as_ref().is_some_and(|titulo| titulo.trim().is_empty()) {
            return;
        }
        let en_detalle = cambios.clone();
        let abierta = id.clone();
        self.cambia_playlists_y("cambiada", move || {
            ytm::edit_playlist(&id, &cambios)?;
            let cambio = cambios.titulo.map(|titulo| Cambio::Titulo(id.clone(), titulo));
            Ok((id, crate::i18n::t("Playlist guardada"), cambio))
        }, move |library| {
            library.cambia_detalle(&abierta, |detail| {
                if let Some(titulo) = en_detalle.titulo {
                    detail.title = titulo;
                }
                if let Some(descripcion) = en_detalle.descripcion {
                    detail.descripcion = descripcion;
                }
                if let Some(privacidad) = en_detalle.privacidad {
                    detail.privacidad = privacidad;
                }
            });
        });
    }

    fn delete_playlist(self: Pin<&mut Self>, playlist_id: &QString, titulo: &QString) {
        let (id, titulo) = (playlist_id.to_string(), titulo.to_string());
        if id.is_empty() {
            return;
        }
        self.cambia_playlists("borrada", move || {
            ytm::delete_playlist(&id)?;
            crate::player::forget_queue(&id);
            Ok((id.clone(), crate::i18n::tf("Playlist «{0}» borrada", &[&titulo]), Some(Cambio::Borrada(id))))
        });
    }

    fn remove_from_playlist(self: Pin<&mut Self>, playlist_id: &QString, titulo: &QString, pistas: &QString) {
        let (id, titulo) = (playlist_id.to_string(), titulo.to_string());
        let Ok(tracks) = serde_json::from_str::<Vec<ytm::Track>>(&pistas.to_string()) else { return };
        let abierta = id.clone();
        let filas: std::collections::HashSet<String> = tracks.iter().map(|track| track.set_video_id.clone()).collect();
        self.cambia_playlists_y("quitada", move || {
            ytm::remove_from_playlist(&id, &tracks)?;
            crate::player::forget_queue(&id);
            let mensaje = match tracks.as_slice() {
                [track] => crate::i18n::tf("«{0}» quitada de «{1}»", &[&track.title, &titulo]),
                _ => crate::i18n::tf("{0} canciones quitadas de «{1}»", &[&tracks.len().to_string(), &titulo]),
            };
            Ok((id, mensaje, None))
        }, move |library| library.cambia_detalle(&abierta, |detail| detail.tracks.retain(|track| !filas.contains(&track.set_video_id))));
    }

    fn add_tracks_to_playlist(self: Pin<&mut Self>, playlist_id: &QString, titulo: &QString, pistas: &QString) {
        let (id, titulo) = (playlist_id.to_string(), titulo.to_string());
        let Ok(tracks) = serde_json::from_str::<Vec<ytm::Track>>(&pistas.to_string()) else { return };
        let ids: Vec<String> = tracks.into_iter().map(|track| track.video_id).filter(|id| !id.is_empty()).collect();
        let qt = self.qt_thread();
        thread::spawn(move || {
            let (mensaje, error) = match ytm::add_tracks(&id, &ids) {
                Ok(()) => {
                    crate::player::forget_queue(&id);
                    (crate::i18n::tf("{0} canciones guardadas en «{1}»", &[&ids.len().to_string(), &titulo]), false)
                }
                Err(error) => {
                    eprintln!("guardar varias en {id}: {error}");
                    (error, true)
                }
            };
            let _ = qt.queue(move |library| library.guardado(QString::from(&mensaje), error));
        });
    }

    fn move_in_playlist(mut self: Pin<&mut Self>, playlist_id: &QString, filas: &QString, antes: &QString) {
        let (id, antes) = (playlist_id.to_string(), antes.to_string());
        let Ok(filas) = serde_json::from_str::<Vec<String>>(&filas.to_string()) else { return };
        if filas.is_empty() || filas.contains(&antes) {
            return;
        }
        let como_estaba = self.detalle().clone();
        self.as_mut().cambia_detalle(&id, |detail| mueve(&mut detail.tracks, &filas, &antes));
        let qt = self.qt_thread();
        thread::spawn(move || {
            let result = ytm::move_in_playlist(&id, &filas, &antes);
            crate::player::forget_queue(&id);
            let Err(error) = result else { return };
            eprintln!("ordenar {id}: {error}");
            let _ = qt.queue(move |mut library| {
                // Solo si sigue abierta la misma.
                library.as_mut().cambia_detalle(&id, |detail| {
                    if let Ok(antes) = serde_json::from_str::<ytm::Detail>(&como_estaba.to_string()) {
                        *detail = antes;
                    }
                });
                library.playlist_cambiada(QString::from(&error), true, QString::from(&id), QString::from("movida"));
            });
        });
    }

    fn remove_likes(self: Pin<&mut Self>, pistas: &QString) {
        let Ok(tracks) = serde_json::from_str::<Vec<ytm::Track>>(&pistas.to_string()) else { return };
        let generation = self.load_generation;
        let qt = self.qt_thread();
        thread::spawn(move || {
            let mut quitadas = 0;
            let mut fallo = String::new();
            for track in &tracks {
                match ytm::remove_like(&track.video_id) {
                    Ok(()) => quitadas += 1,
                    Err(error) => {
                        eprintln!("quitar me gusta {}: {error}", track.video_id);
                        fallo = error;
                        break;
                    }
                }
            }
            let zones = ytm::liked_songs();
            let _ = qt.queue(move |mut library| {
                for track in &tracks[..quitadas] {
                    library.as_mut().gustado(QString::default(), false, QString::from(&track.video_id), false);
                }
                if let (Ok(zones), true) = (zones, library.load_generation == generation) {
                    let json = to_json(&zones);
                    cache::write("megusta", true, &json);
                    library.as_mut().set_megusta(QString::from(&json));
                    let fuera: Vec<String> = tracks[..quitadas].iter().map(|track| track.video_id.clone()).collect();
                    library.as_mut().pon_al_dia_todas(zones, fuera);
                }
                if fallo.is_empty() {
                    let mensaje = crate::i18n::tf("{0} canciones fuera de tus «Me gusta»", &[&quitadas.to_string()]);
                    library.aviso(QString::from(&mensaje));
                } else {
                    library.gustado(QString::from(&fallo), true, QString::default(), false);
                }
            });
        });
    }

    fn cambia_playlists(self: Pin<&mut Self>, que: &'static str, trabajo: impl FnOnce() -> ytm::Result<(String, String, Option<Cambio>)> + Send + 'static) {
        self.cambia_playlists_y(que, trabajo, |_| {});
    }

    /// Hace `trabajo` (una orden a la cuenta) en un hilo, avisa con `playlist_cambiada` y, si salió
    /// bien, llama a `despues` y refleja el cambio en la sección Playlists: al momento en lo que ya se
    /// ve y, unos segundos más tarde, con lo que diga YouTube Music.
    fn cambia_playlists_y(
        self: Pin<&mut Self>,
        que: &'static str,
        trabajo: impl FnOnce() -> ytm::Result<(String, String, Option<Cambio>)> + Send + 'static,
        despues: impl FnOnce(Pin<&mut Self>) + Send + 'static,
    ) {
        let generation = self.load_generation;
        let qt = self.qt_thread();
        thread::spawn(move || {
            let (id, mensaje, cambio) = match trabajo() {
                Ok(hecho) => hecho,
                Err(error) => {
                    eprintln!("playlist ({que}): {error}");
                    let _ = qt.queue(move |library| library.playlist_cambiada(QString::from(&error), true, QString::default(), QString::from(que)));
                    return;
                }
            };
            let ya = cambio.clone();
            let _ = qt.queue(move |mut library| {
                if library.load_generation == generation {
                    if let Some(cambio) = ya {
                        let mut zones: Vec<Zone> = serde_json::from_str(&library.playlists().to_string()).unwrap_or_default();
                        cambio.aplica(&mut zones);
                        library.as_mut().set_playlists(QString::from(&to_json(&zones)));
                    }
                    despues(library.as_mut());
                }
                library.playlist_cambiada(QString::from(&mensaje), false, QString::from(&id), QString::from(que));
            });
            thread::sleep(REFLEJO);
            let Ok(mut zones) = ytm::library_playlists() else { return };
            if let Some(cambio) = cambio {
                cambio.aplica(&mut zones);
            }
            let json = to_json(&zones);
            let _ = qt.queue(move |library| {
                if library.load_generation == generation {
                    cache::write("playlists", true, &json);
                    library.set_playlists(QString::from(&json));
                }
            });
        });
    }

    /// Aplica `cambia` al detalle abierto, si es el de la playlist `playlist_id`.
    fn cambia_detalle(self: Pin<&mut Self>, playlist_id: &str, cambia: impl FnOnce(&mut ytm::Detail)) {
        let Ok(mut detail) = serde_json::from_str::<ytm::Detail>(&self.detalle().to_string()) else { return };
        if detail.playlist_id == playlist_id {
            cambia(&mut detail);
            self.set_detalle(QString::from(&serde_json::to_string(&detail).unwrap_or_default()));
        }
    }

    fn es_enlace(&self, texto: &QString) -> bool {
        crate::enlaces::analiza(&texto.to_string()).is_some()
    }

    fn enlace_de(&self, item: &QString) -> QString {
        let value = serde_json::from_str(&item.to_string()).unwrap_or_default();
        QString::from(&crate::enlaces::enlace(&value))
    }

    fn open_link(self: Pin<&mut Self>, texto: &QString) {
        let Some(item) = crate::enlaces::analiza(&texto.to_string()) else {
            self.aviso(QString::from(&crate::i18n::t("Eso no es un enlace de YouTube Music")));
            return;
        };
        self.abre_lo_que(move || {
            resuelve_enlace(item).map_err(|error| {
                eprintln!("enlace: {error}");
                crate::i18n::t("No se pudo abrir el enlace")
            })
        });
    }

    fn abrir_nombre(self: Pin<&mut Self>, que: &QString, nombre: &QString, artista: &QString) {
        let (que, nombre, artista) = (que.to_string(), nombre.to_string(), artista.to_string());
        if nombre.trim().is_empty() {
            return;
        }
        self.abre_lo_que(move || {
            resuelve_nombre(&que, &nombre, &artista).map_err(|error| {
                eprintln!("buscar por nombre: {error}");
                if error.is_empty() {
                    crate::i18n::tf("No se encontró «{0}» en YouTube Music", &[&nombre])
                } else {
                    crate::i18n::t("YouTube Music no responde. Prueba otra vez en un momento.")
                }
            })
        });
    }

    /// Averigua en un hilo qué hay que abrir y termina con `enlace_listo`, o con `aviso` si no se pudo.
    /// Solo cuenta lo último que se pidió.
    fn abre_lo_que(mut self: Pin<&mut Self>, resuelve: impl FnOnce() -> Result<ytm::Item, String> + Send + 'static) {
        use cxx_qt::CxxQtType;
        let request = self.link_request + 1;
        self.as_mut().rust_mut().link_request = request;
        let qt = self.qt_thread();
        thread::spawn(move || {
            let result = resuelve();
            let _ = qt.queue(move |library| {
                if library.link_request != request {
                    return;
                }
                match result {
                    Ok(item) => library.enlace_listo(QString::from(&serde_json::to_string(&item).unwrap_or_default())),
                    Err(mensaje) => library.aviso(QString::from(&mensaje)),
                }
            });
        });
    }

    fn search(mut self: Pin<&mut Self>, query: &QString) {
        let query = query.to_string().trim().to_owned();
        if query.is_empty() {
            return;
        }
        let request = self.search_request + 1;
        {
            use cxx_qt::CxxQtType;
            self.as_mut().rust_mut().search_request = request;
        }
        self.as_mut().set_searching(true);
        self.as_mut().set_error(QString::default());

        let qt = self.qt_thread();
        thread::spawn(move || {
            let result = ytm::search(&query);
            let _ = qt.queue(move |mut library| {
                if library.search_request != request {
                    return;
                }
                match result {
                    Ok(zones) => library.as_mut().set_busqueda(QString::from(&to_json(&zones))),
                    Err(error) => library.as_mut().set_error(QString::from(&error)),
                }
                library.set_searching(false);
            });
        });
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn song(id: &str, artist: &str) -> ytm::Item {
        ytm::Item { title: id.into(), subtitle: format!("{artist} • 3:00"), kind: "song".into(), video_id: id.into(), ..ytm::Item::default() }
    }

    #[test]
    fn la_cancion_que_se_busca_por_su_nombre() {
        let hallados = || vec![song("Lemon Tree", "Fool's Garden"), song("Lemon", "Otro"), song("Lemon", "Kenshi Yonezu")];
        assert!(la_que_es(hallados(), "Lemon", "Kenshi Yonezu feat. X").unwrap().subtitle.starts_with("Kenshi"));
        // Sin artista, la primera que se llama así; con el título en otro alfabeto, la de su artista.
        assert_eq!(la_que_es(hallados(), "Lemon", "").unwrap().title, "Lemon Tree");
        assert_eq!(la_que_es(vec![song("Gunjou", "YOASOBI")], "群青", "YOASOBI").unwrap().title, "Gunjou");
        assert!(la_que_es(vec![song("Nada", "Nadie")], "Lemon", "Kenshi Yonezu").is_none());
    }

    #[test]
    fn la_lista_entera_de_me_gusta_se_pone_al_dia() {
        let pista = |id: &str| ytm::Track { video_id: id.into(), title: id.into(), ..Default::default() };
        let ids = |tracks: Vec<ytm::Track>| tracks.into_iter().map(|t| t.video_id).collect::<Vec<_>>();
        let primeras = [Zone { clave: String::new(), titulo: "Me gusta".into(), items: vec![song("nueva", "A"), song("a", "B")] }];
        let todas = || vec![pista("a"), pista("b"), pista("c")];
        assert_eq!(ids(megusta_al_dia(todas(), &primeras, &[])), ["nueva", "a", "b", "c"]);
        // La que se acaba de quitar no vuelve aunque YouTube Music aún la traiga.
        assert_eq!(ids(megusta_al_dia(todas(), &primeras, &["a".into(), "nueva".into()])), ["b", "c"]);
        // Sin red se queda lo que había.
        assert_eq!(ids(megusta_al_dia(todas(), &[], &[])), ["a", "b", "c"]);
    }

    #[test]
    fn recomendados_delante_y_respaldos() {
        let rec = Zone { clave: String::new(), titulo: "Recomendados".into(), items: vec![song("r1", "A")] };
        let other = Zone { clave: String::new(), titulo: "Más".into(), items: vec![song("o1", "B")] };
        let both = with_recomendados(Ok(rec.clone()), Ok(vec![other.clone()])).unwrap();
        assert_eq!(both.len(), 2);
        assert_eq!(both[0].titulo, "Recomendados");

        let only_rec = with_recomendados(Ok(rec), Err("fallo".into())).unwrap();
        assert_eq!(only_rec.len(), 1);
        assert_eq!(only_rec[0].titulo, "Recomendados");

        let only_rest = with_recomendados(Err("sin rec".into()), Ok(vec![other])).unwrap();
        assert_eq!(only_rest.len(), 1);
        assert_eq!(only_rest[0].titulo, "Más");
    }

    #[test]
    fn los_cambios_de_playlists_se_ven_al_momento() {
        let lista = |id: &str| ytm::Item { title: id.into(), kind: "playlist".into(), playlist_id: id.into(), ..ytm::Item::default() };
        let ids = |zones: &[Zone]| zones.iter().flat_map(|z| &z.items).map(|i| i.playlist_id.clone()).collect::<Vec<_>>();
        let mut zones = vec![Zone { clave: String::new(), titulo: "Tus playlists".into(), items: vec![lista("a"), lista("b")] }];
        Cambio::Creada(lista("c")).aplica(&mut zones);
        // Si YouTube Music ya la trae, no sale dos veces.
        Cambio::Creada(lista("c")).aplica(&mut zones);
        assert_eq!(ids(&zones), ["c", "a", "b"]);
        Cambio::Titulo("a".into(), "Nuevo".into()).aplica(&mut zones);
        assert_eq!(zones[0].items[1].title, "Nuevo");
        Cambio::Borrada("b".into()).aplica(&mut zones);
        assert_eq!(ids(&zones), ["c", "a"]);
        let mut vacia = Vec::new();
        Cambio::Creada(lista("c")).aplica(&mut vacia);
        assert_eq!(ids(&vacia), ["c"]);
    }

    #[test]
    fn mover_filas_de_una_playlist() {
        let lista = || ["a", "b", "c", "d"].map(|id| ytm::Track { set_video_id: id.into(), ..Default::default() }).to_vec();
        let tras = |filas: &[&str], antes: &str| {
            let mut tracks = lista();
            mueve(&mut tracks, &filas.iter().map(|f| f.to_string()).collect::<Vec<_>>(), antes);
            tracks.into_iter().map(|t| t.set_video_id).collect::<String>()
        };
        assert_eq!(tras(&["c"], "a"), "cabd");
        assert_eq!(tras(&["a"], "d"), "bcad");
        assert_eq!(tras(&["a", "c"], ""), "bdac");
        assert_eq!(tras(&["b", "d"], "a"), "bdac");
        assert_eq!(tras(&["z"], "a"), "abcd");
    }

    #[test]
    fn recorta_zonas_al_limite_y_semillas_variadas() {
        let many: Vec<ytm::Item> = (0..80).map(|i| song(&format!("v{i}"), "Artista")).collect();
        let json = to_json(&[Zone { clave: String::new(), titulo: "Grande".into(), items: many }]);
        let parsed: Vec<Zone> = serde_json::from_str(&json).unwrap();
        assert_eq!(parsed[0].items.len(), ZONE_LIMIT);

        let liked = vec![Zone {
            clave: String::new(),
            titulo: "Me gusta".into(),
            items: vec![song("v1", "YOASOBI"), song("v2", "YOASOBI"), song("v3", "Ado"), song("v4", "LiSA"), song("v5", "Eve")],
        }];
        let (seeds, ids) = pick_like_seeds(liked);
        assert_eq!(seeds, vec!["v1", "v3", "v4"]);
        assert_eq!(ids.len(), 5);
    }
}
