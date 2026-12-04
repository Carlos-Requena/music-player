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
        #[qproperty(bool, loading)]
        #[qproperty(bool, searching)]
        #[qproperty(QString, error)]
        type Library = super::LibraryRust;

        /// Descarga las cuatro secciones; cada una aparece en cuanto llega.
        #[qinvokable]
        fn load(self: Pin<&mut Library>);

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
    detalle: QString,
    detalle_loading: bool,
    megusta: QString,
    historial: QString,
    /// Descarta historiales que llegan después de pedir otro.
    history_request: u64,
    /// Descarta detalles que llegan después de abrir otro.
    detail_request: u64,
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
    (!items.is_empty()).then_some(Zone { titulo: "Según tus «Me gusta»".to_owned(), items })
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
    titulo: &'a str,
    items: &'a [ytm::Item],
}

fn to_json(zones: &[Zone]) -> String {
    let trimmed: Vec<ZoneView> = zones
        .iter()
        .map(|zone| ZoneView { titulo: &zone.titulo, items: &zone.items[..zone.items.len().min(ZONE_LIMIT)] })
        .collect();
    serde_json::to_string(&trimmed).unwrap_or_default()
}

impl qobject::Library {
    fn load(mut self: Pin<&mut Self>) {
        let generation = {
            use cxx_qt::CxxQtType;
            let generation = self.load_generation + 1;
            self.as_mut().rust_mut().load_generation = generation;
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
            ("megusta", || Ok(if signed_in() { personal(ytm::liked_songs()) } else { Vec::new() }), |library, json| library.set_megusta(json)),
            ("historial", || Ok(personal(history())), |library, json| library.set_historial(json)),
        ];

        // Lo guardado la última vez se muestra ya; la red lo sustituye al llegar.
        let account = signed_in();
        for (name, _, set) in &sections {
            if let Some(json) = cache::read(name, account) {
                set(self.as_mut(), QString::from(&json));
            }
        }

        self.as_mut().load_explorar(generation);

        let qt = self.qt_thread();
        thread::spawn(move || {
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
        let Ok(zona) = serde_json::from_str::<Zone>(&zona.to_string()) else { return };
        // Anula lo que estuviera llegando de un detalle anterior.
        self.as_mut().rust_mut().detail_request += 1;
        let mut detail = ytm::Detail {
            title: zona.titulo.clone(),
            subtitle: "Explorar".to_owned(),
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

    fn close_detail(mut self: Pin<&mut Self>) {
        use cxx_qt::CxxQtType;
        self.as_mut().rust_mut().detail_request += 1;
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
            // La sección «Me gusta» ya no está completa: se pide otra vez.
            let Ok(zones) = ytm::liked_songs() else { return };
            let json = to_json(&zones);
            cache::write("megusta", true, &json);
            let _ = qt.queue(move |library| {
                if library.load_generation == generation {
                    library.set_megusta(QString::from(&json));
                }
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
    fn recomendados_delante_y_respaldos() {
        let rec = Zone { titulo: "Recomendados".into(), items: vec![song("r1", "A")] };
        let other = Zone { titulo: "Más".into(), items: vec![song("o1", "B")] };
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
    fn recorta_zonas_al_limite_y_semillas_variadas() {
        let many: Vec<ytm::Item> = (0..80).map(|i| song(&format!("v{i}"), "Artista")).collect();
        let json = to_json(&[Zone { titulo: "Grande".into(), items: many }]);
        let parsed: Vec<Zone> = serde_json::from_str(&json).unwrap();
        assert_eq!(parsed[0].items.len(), ZONE_LIMIT);

        let liked = vec![Zone {
            titulo: "Me gusta".into(),
            items: vec![song("v1", "YOASOBI"), song("v2", "YOASOBI"), song("v3", "Ado"), song("v4", "LiSA"), song("v5", "Eve")],
        }];
        let (seeds, ids) = pick_like_seeds(liked);
        assert_eq!(seeds, vec!["v1", "v3", "v4"]);
        assert_eq!(ids.len(), 5);
    }
}
