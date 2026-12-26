// Windows: sin ventana de consola detrás de la app (en depuración se deja, para ver stderr).
#![cfg_attr(all(windows, not(debug_assertions)), windows_subsystem = "windows")]

mod account;
mod actualizar;
mod analisis;
mod animada;
mod audio;
mod autoeq;
mod copia;
mod daemon;
mod descargas;
mod ediciones;
mod enlaces;
mod historia;
mod history;
mod i18n;
mod library;
mod listenbrainz;
mod lyrics;
mod barra_tareas;
mod dj;
mod sonido;
mod inicio;
mod mezclas;
mod mias;
mod novedades;
mod oidas;
mod player;
mod plugins;
mod reanudar;
mod rechazadas;
mod resolver;
mod salidas;
mod settings;
mod stream;
mod tintes;
#[cfg(windows)]
mod tuberia;
mod ytdlp;
mod ytm;

use cxx_qt_lib::{QGuiApplication, QQmlApplicationEngine, QUrl};

/// `--probe <qué> [argumento]`: consulta la red sin abrir la ventana e imprime un
/// resumen. Sirve para comprobar el cliente de YouTube Music desde la terminal.
fn probe(args: &[String]) -> bool {
    let Some(at) = args.iter().position(|arg| arg == "--probe") else { return false };
    let what = args.get(at + 1).map(String::as_str).unwrap_or("home");
    let argument = args.get(at + 2).map(String::as_str).unwrap_or_default();

    let zones = match what {
        "home" => ytm::browse("FEmusic_home"),
        // Primera categoría de Explorar: las filas de canciones del Inicio.
        "recomendados" => ytm::recomendados().map(|zone| vec![zone]),
        // Explorar de ListenBrainz; `argumento`: un usuario de ListenBrainz (si no, el conectado).
        "explore" => {
            let user = if argument.is_empty() { plugins::listenbrainz_user() } else { Some(argument.to_owned()) };
            listenbrainz::explorar(user.as_deref(), |_| {})
        }
        "albums" => ytm::browse("FEmusic_new_releases_albums"),
        // Explorar de YouTube Music (la otra fuente de Explorar) y el historial (con sesión).
        "explore-youtube" => ytm::browse("FEmusic_explore"),
        "history" => ytm::browse("FEmusic_history"),
        "playlists" => ytm::mood_playlists(3),
        "search" => ytm::search(argument),
        "queue" | "album" => {
            let tracks = if what == "queue" { ytm::queue(argument, "") } else { ytm::playlist_tracks(argument) };
            match tracks {
                Ok(tracks) => {
                    for track in tracks.iter().take(8) {
                        println!("{} — {} ({} s) {}", track.title, track.artist, track.duration, track.video_id);
                    }
                    println!("{} pistas", tracks.len());
                }
                Err(error) => eprintln!("{error}"),
            }
            return true;
        }
        // Álbum y artista de una canción (y la lista del álbum), como «Ir al álbum» del menú.
        "links" => {
            match ytm::song_links(argument) {
                Ok(links) => {
                    println!("álbum: {:?}", links.album.as_ref().map(|a| (&a.title, &a.browse_id)));
                    println!("artista: {:?}", links.artist.as_ref().map(|a| (&a.title, &a.browse_id)));
                    if let Some(album) = links.album {
                        match ytm::album_info(&album.browse_id) {
                            Ok((album, artist)) => println!(
                                "lista del álbum: {} «{}»; artista del álbum: {:?}",
                                album.playlist_id, album.title, artist.map(|a| a.browse_id)
                            ),
                            Err(error) => eprintln!("{error}"),
                        }
                    }
                }
                Err(error) => eprintln!("{error}"),
            }
            return true;
        }
        // La edición de aquí de cada canción (`id1,id2,…`) que solo hay en la de otro país.
        "edicion" => {
            for id in argument.split(',').filter(|id| !id.is_empty()) {
                let start = std::time::Instant::now();
                match ytm::ficha(id) {
                    Ok(ficha) => println!("{id}: «{}» de {} · {} ({}) · {} s", ficha.pista.title, ficha.pista.artist, ficha.titulo_disco, ficha.ano, ficha.pista.duration),
                    Err(error) => println!("{id}: {error}"),
                }
                match resolver::alternative(id, "", "", 0.0) {
                    Ok((otra, _)) => println!(
                        "  → {otra} «{}», en {} ms",
                        ytm::ficha(&otra).map(|ficha| ficha.pista.title).unwrap_or_default(),
                        start.elapsed().as_millis()
                    ),
                    Err(error) => println!("  → pareja {:?}; {}, en {} ms", ediciones::de(id), resolver::user_error(&error, false), start.elapsed().as_millis()),
                }
            }
            return true;
        }
        "cookies" => {
            // Diagnóstico del inicio de sesión: solo cuenta y nombra cookies, no guarda nada.
            print!("{}", account::diagnose(if argument.is_empty() { "chrome" } else { argument }));
            return true;
        }
        "playable" => {
            // Qué dice el reproductor de YouTube Music (con la sesión guardada) de cada pista.
            for id in argument.split(',').filter(|id| !id.is_empty()) {
                println!("{id}: {:?}", ytm::playability(id));
            }
            return true;
        }
        "account" => {
            // ¿YouTube reconoce la sesión guardada? Solo imprime el nombre de la cuenta.
            println!("sesión guardada: {}", account::cookies_file().is_some());
            println!("cuenta según YouTube: {:?}", ytm::account_name());
            return true;
        }
        "fast" => {
            // Prueba la vía rápida con varias pistas (`id1,id2,…`) e imprime por qué falla.
            for id in argument.split(',').filter(|id| !id.is_empty()) {
                let start = std::time::Instant::now();
                match stream::resolve(id) {
                    Ok(_) => println!("{id}: ok en {} ms", start.elapsed().as_millis()),
                    Err(error) => println!("{id}: FALLO {error}"),
                }
            }
            return true;
        }
        "url" => {
            match stream::resolve(argument) {
                Ok(url) => println!("{url}"),
                Err(error) => eprintln!("{error}"),
            }
            return true;
        }
        "resolve" => {
            // Mide la resolución con el yt-dlp residente: la primera arranca el servidor.
            println!("intérprete: {:?}", daemon::interpreter_path());
            for id in argument.split(',') {
                let start = std::time::Instant::now();
                // Directo al residente, sin la vía rápida (que respondería antes).
                match daemon::resolve(id) {
                    Some(Ok(_)) => println!("{id}: {} ms ok", start.elapsed().as_millis()),
                    Some(Err(error)) => println!("{id}: {} ms ERROR {error}", start.elapsed().as_millis()),
                    None => println!("{id}: {} ms sin residente", start.elapsed().as_millis()),
                }
            }
            return true;
        }
        "play" => {
            // Reproduce un vídeo 25 s e imprime lo que cuenta el motor de audio.
            use audio::{Event, Mpv};
            let start = std::time::Instant::now();
            let engine = Mpv::spawn(move |event| match event {
                Event::Started => println!("sonando a los {} ms", start.elapsed().as_millis()),
                Event::Failed => println!("FALLO a los {} ms", start.elapsed().as_millis()),
                Event::Position(at) if at.fract() < 0.1 && (at as u64) % 5 == 0 => println!("posición {at:.0} s"),
                Event::Paused(paused) => println!("pausa {paused}"),
                Event::Ended => println!("fin a los {} ms", start.elapsed().as_millis()),
                _ => {}
            });
            match engine {
                Ok(mut mpv) => {
                    // Mismo camino que la app: resolver con yt-dlp y cargar la URL directa.
                    let resolved = std::time::Instant::now();
                    match resolver::resolve(argument) {
                        Ok(url) => {
                            println!("resuelta en {} ms", resolved.elapsed().as_millis());
                            if let Err(error) = mpv.load(&url, 0.0, "") {
                                eprintln!("{error}");
                            }
                        }
                        Err(error) => println!("{error}"),
                    }
                    std::thread::sleep(std::time::Duration::from_secs(25));
                }
                Err(error) => eprintln!("{error}"),
            }
            return true;
        }
        "lyrics" => {
            // `--probe lyrics <título> <artista> [segundos]`: qué tiene cada fuente.
            let artist = args.get(at + 3).map(String::as_str).unwrap_or_default();
            let duration = args.get(at + 4).and_then(|d| d.parse().ok()).unwrap_or(0.0);
            let query = lyrics::Query::new(argument, artist, duration);
            println!("buscando «{}» de «{}»", query.title, query.artist);
            for source in lyrics::SOURCES {
                match lyrics::fetch(source, &query) {
                    Some(found) => {
                        let delta = found.delta.map_or("?".to_owned(), |d| format!("{d:.1} s"));
                        let kind = if found.words { "por palabra" } else { "por línea" };
                        let roma_n = found.lines.iter().filter(|l| !l.roma.is_empty()).count();
                        let tr_n = found.lines.iter().filter(|l| !l.tr.is_empty()).count();
                        println!(
                            "{}: {} líneas, {kind}, romaji {roma_n}, trad {tr_n}, diferencia de duración {delta}",
                            found.label,
                            found.lines.len()
                        );
                        for line in found.lines.iter().filter(|line| !line.text.is_empty()).take(3) {
                            println!("  [{:.2}] {} ({} palabras)", line.t, line.text, line.w.len());
                            if !line.roma.is_empty() {
                                println!("         roma: {}", line.roma);
                            }
                            if !line.tr.is_empty() {
                                println!("         trad: {}", line.tr);
                            }
                        }
                    }
                    None => println!("{}: sin letra sincronizada", source.id()),
                }
            }
            return true;
        }
        "related" => {
            // `--probe related <videoId>`: la pestaña «Relacionado» de una canción.
            match ytm::related(argument) {
                Ok(detail) => {
                    println!("{}: {} canciones", detail.subtitle, detail.tracks.len());
                    for track in detail.tracks.iter().take(3) {
                        println!("   {} — {}", track.title, track.artist);
                    }
                    for zone in &detail.zonas {
                        println!("{} ({}): {}", zone.titulo, zone.items.len(), zone.items.first().map(|i| format!("{} [{}]", i.title, i.kind)).unwrap_or_default());
                    }
                }
                Err(error) => println!("error: {error}"),
            }
            return true;
        }
        "radio" => {
            // `--probe radio <videoId> [páginas]`: la radio de una canción y sus continuaciones.
            let pages: usize = args.get(at + 3).and_then(|n| n.parse().ok()).unwrap_or(3);
            let mut seen = std::collections::HashSet::new();
            let mut page = ytm::queue_page(argument, "");
            for n in 0..=pages {
                match page {
                    Ok(ytm::QueuePage { tracks, radio: more, .. }) => {
                        let new = tracks.iter().filter(|t| seen.insert(t.video_id.clone())).count();
                        let first = tracks.first().map(|t| format!("{} — {}", t.title, t.artist)).unwrap_or_default();
                        println!("página {n}: {} pistas ({new} nuevas), primera: {first}", tracks.len());
                        let Some(more) = more.filter(|_| n < pages) else { break };
                        page = ytm::queue_more(&more);
                    }
                    Err(error) => {
                        println!("error: {error}");
                        break;
                    }
                }
            }
            return true;
        }
        "analisis" => {
            // `--probe analisis <archivo> [otro]`: la forma de un audio y, con dos, cómo se fundirían.
            analisis::sonda(&args[(at + 2).min(args.len())..]);
            return true;
        }
        "historia" => {
            // `--probe historia [archivo]`: el motor de la historia en una carpeta temporal (con
            // datos de demostración o importando el archivo), con tiempos. No toca la historia real.
            historia::sonda(argument);
            return true;
        }
        "descarga" => {
            // `--probe descarga <videoId>`: baja el audio a una carpeta temporal y lo borra.
            descargas::sonda(argument);
            return true;
        }
        "premium" => {
            // `--probe premium [videoId]`: por qué suena o no suena en 256 kbps, con la sesión guardada.
            resolver::probe_premium(argument);
            return true;
        }
        "salud" => {
            // `--probe salud [local]`: la app y sus auxiliares funcionan aquí. Sale con error si no.
            // La pasan la app antes de actualizarse (`local`) y GitHub antes de publicar.
            std::process::exit(if salud(argument == "local") { 0 } else { 1 });
        }
        "ytdlp" => {
            // `--probe ytdlp [actualiza]`: qué yt-dlp se usa y, con «actualiza», como el botón de Opciones.
            println!("en uso: {:?}", ytdlp::en_uso());
            if argument == "actualiza" {
                println!("{:?}", ytdlp::actualiza());
                println!("en uso: {:?} en {:?}", ytdlp::en_uso(), ytdlp::activa());
            }
            return true;
        }
        "animada" => {
            // `--probe animada <título> <artista> [videoId]`: carátula animada de Apple Music, si la tiene.
            let artist = args.get(at + 3).map(String::as_str).unwrap_or_default();
            let video_id = args.get(at + 4).map(String::as_str).unwrap_or_default();
            let started = std::time::Instant::now();
            match animada::find(argument, artist, video_id) {
                Some(path) => println!("animada: {} ({:.1} s)", path.display(), started.elapsed().as_secs_f64()),
                None => println!("sin carátula animada ({:.1} s)", started.elapsed().as_secs_f64()),
            }
            return true;
        }
        other => Err(format!("sonda desconocida: {other}")),
    };

    match zones {
        Ok(zones) => {
            for zone in zones {
                println!("== {} ({})", zone.titulo, zone.items.len());
                for item in zone.items.iter().take(3) {
                    println!(
                        "   [{}] {} · {} · v={} p={}",
                        item.kind, item.title, item.subtitle, item.video_id, item.playlist_id
                    );
                }
            }
        }
        Err(error) => eprintln!("{error}"),
    }
    true
}

/// Comprueba que mpv arranca y suena, y que yt-dlp y deno responden. Con red (`local` falso), también que
/// mpv abre audio por HTTPS con sus dos vías: la de ffmpeg falló en la 1.1.0 por falta de certificados,
/// y con ella todo Premium.
fn salud(local: bool) -> bool {
    println!("versión {}", env!("CARGO_PKG_VERSION"));
    let path = audio::search_path();
    let mut bien = true;
    let mut dice = |que: &str, va: bool| {
        println!("{} {que}", if va { "bien" } else { "MAL " });
        bien &= va;
    };
    for programa in ["yt-dlp", "deno"] {
        let responde = match audio::which(programa, &path) {
            Some(ruta) => match audio::command(&ruta).arg("--version").env("PATH", &path).output() {
                Ok(salida) if salida.status.success() => Ok(()),
                Ok(salida) => Err(format!("{}: {}", salida.status, String::from_utf8_lossy(&salida.stderr).trim())),
                Err(error) => Err(error.to_string()),
            },
            None => Err("no está".to_owned()),
        };
        if let Err(motivo) = &responde {
            println!("     {programa}: {motivo}");
        }
        dice(programa, responde.is_ok());
    }
    let suena = |url: &str| {
        let (avisa, espera) = std::sync::mpsc::channel();
        let motor = audio::Mpv::spawn(move |event| {
            let suena = match event {
                audio::Event::Started => true,
                audio::Event::Failed | audio::Event::Exited => false,
                _ => return,
            };
            let _ = avisa.send(suena);
        });
        let mut mpv = match motor {
            Ok(mpv) => mpv,
            Err(error) => {
                println!("     mpv: {error}");
                return false;
            }
        };
        mpv.load(url, 0.0, "").is_ok() && espera.recv_timeout(std::time::Duration::from_secs(25)).unwrap_or(false)
    };
    dice("mpv suena", suena("av://lavfi:sine=duration=2"));
    if !local {
        const AUDIO: &str = "https://upload.wikimedia.org/wikipedia/commons/c/c8/Example.ogg";
        dice("mpv por HTTPS", suena(AUDIO));
        dice("mpv por HTTPS con ffmpeg (Premium)", suena(&format!("lavf://{AUDIO}")));
    }
    bien
}

fn login_window(out_path: &str) -> i32 {
    #[cfg(target_os = "macos")]
    if let Ok(path) = std::ffi::CString::new(out_path) {
        // SAFETY: cadena C válida durante toda la llamada; la función no la guarda.
        return unsafe { musicplayer_login(path.as_ptr()) };
    }
    let _ = out_path;
    eprintln!("la ventana de inicio de sesión solo existe en macOS");
    2
}

extern "C" {
    /// `src/window.cpp`: libera los recursos gráficos de las ventanas minimizadas u ocultas.
    fn musicplayer_tune_windows();
    /// `src/window.cpp`: no usar el proxy automático del sistema (WPAD) en Qt.
    fn musicplayer_configure_network();
    /// `src/window.cpp`: avisa a las ventanas de que la app sale de verdad.
    fn musicplayer_watch_quit();
    /// `src/window.cpp`: `false` si la app ya estaba abierta (y le pide que se enseñe).
    fn musicplayer_single_instance() -> bool;
    /// `src/signals.cpp`: SIGTERM, SIGINT y SIGHUP cierran la app como salir de la ventana.
    fn musicplayer_handle_signals();
}

#[cfg(target_os = "macos")]
extern "C" {
    /// `src/login_mac.mm`: ventana de inicio de sesión; escribe las cookies en `out_path`.
    fn musicplayer_login(out_path: *const std::os::raw::c_char) -> i32;
}

fn main() {
    #[cfg(windows)]
    tuberia::kill_children_on_exit();
    let args: Vec<String> = std::env::args().collect();
    // `--login <archivo>`: proceso aparte que solo muestra la ventana de inicio de sesión
    // (lo lanza `Account.signInWeb`). No arranca Qt.
    if let Some(at) = args.iter().position(|arg| arg == "--login") {
        let code = login_window(args.get(at + 1).map(String::as_str).unwrap_or_default());
        std::process::exit(code);
    }
    if probe(&args) {
        return;
    }
    if args.iter().any(|arg| arg == "--reanudar") {
        reanudar::sigue_sonando();
    }
    // `--demo-historia`: la Historia con datos sintéticos en una carpeta temporal (para capturas).
    if args.iter().any(|arg| arg == "--demo-historia") {
        historia::activar_demo();
    }

    cxx_qt::init_crate!(musicplayer);
    cxx_qt::init_qml_module!("app.musicplayer");

    let mut app = QGuiApplication::new();
    // SAFETY: función C++ sin argumentos; con la aplicación de Qt ya creada, en su hilo. Así
    // un `kill` también destruye el `Player` y cierra mpv en vez de dejarlo huérfano.
    unsafe { musicplayer_handle_signals() };
    // Sin argumentos (los de depuración abren la suya): si ya está abierta, quizá solo en la bandeja, se
    // enseña esa.
    // SAFETY: función C++ sin argumentos; con la aplicación de Qt ya creada, en su hilo.
    let depurando = args.iter().skip(1).any(|arg| arg != "--reanudar");
    if !depurando && !unsafe { musicplayer_single_instance() } {
        return;
    }
    // SAFETY: como la anterior.
    unsafe { musicplayer_watch_quit() };
    // SAFETY: función C++ sin argumentos; antes de que QML empiece a descargar imágenes.
    unsafe { musicplayer_configure_network() };
    let mut engine = QQmlApplicationEngine::new();

    if let Some(engine) = engine.as_mut() {
        engine.load(&QUrl::from("qrc:/qt/qml/app/musicplayer/qml/Main.qml"));
    }
    // SAFETY: función C++ sin argumentos; se llama en el hilo de Qt tras crear las ventanas.
    unsafe { musicplayer_tune_windows() };

    if let Some(app) = app.as_mut() {
        app.exec();
    }
    // Destruye el motor QML antes de salir para que `PlayerRust::drop` cierre la pista en curso
    // y el hilo de Historia alcance a escribir su diario y SQLite.
    drop(engine);
    historia::volcar();
    reanudar::volcar();
    // Los tintes de carátula que aún esperaban su escritura agrupada.
    tintes::guardar_ya();
}
