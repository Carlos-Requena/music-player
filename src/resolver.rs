//! Resolución de URLs de audio con yt-dlp, con caché y precarga.
//!
//! Obtener la URL de una pista cuesta ~0,3 s por la API del reproductor (`stream.rs`) y
//! 2,5–4 s si hay que recurrir a yt-dlp; reproducir una URL ya resuelta, unos 0,2 s. Por eso se resuelven por adelantado la siguiente pista de la cola y el
//! elemento sobre el que el usuario deja el foco, y al hacer clic la URL ya está aquí.

use std::{
    collections::{HashMap, HashSet},
    process::Stdio,
    sync::{
        atomic::{AtomicBool, AtomicU64, Ordering},
        Condvar, LazyLock, Mutex,
    },
    thread,
    time::{Duration, SystemTime, UNIX_EPOCH},
};

use crate::audio::{search_path, which};

/// Opciones › Disposición › «Calidad del audio» = Premium.
static PREMIUM: AtomicBool = AtomicBool::new(false);

/// Cambia la calidad pedida; las URLs ya resueltas se descartan.
pub fn set_premium(premium: bool) {
    if PREMIUM.swap(premium, Ordering::SeqCst) != premium {
        PREMIUM_FAILED_AT.store(0, Ordering::Relaxed);
        clear();
    }
}

/// Calidad Premium (256 kbps): pedida por el usuario y con sesión iniciada.
pub fn premium_mode() -> bool {
    PREMIUM.load(Ordering::SeqCst) && crate::account::cookies_file().is_some()
}

/// Momento (segundos UNIX) en que la vía Premium falló con una pista que la vía rápida sí dio.
static PREMIUM_FAILED_AT: AtomicU64 = AtomicU64::new(0);
/// Tiempo que se usa la vía rápida tras ese fallo antes de volver a probar Premium.
const PREMIUM_PAUSE: u64 = 10 * 60;

/// yt-dlp no está dando Premium (p. ej. una versión que ya no resuelve los retos de YouTube):
/// mientras dure la pausa, la calidad normal de la vía rápida, en décimas en vez de ~5 s.
fn premium_paused() -> bool {
    now().saturating_sub(PREMIUM_FAILED_AT.load(Ordering::Relaxed)) < PREMIUM_PAUSE
}

fn pause_premium() {
    if !premium_paused() {
        eprintln!("calidad Premium: YouTube no la da ahora; vía rápida durante {} min", PREMIUM_PAUSE / 60);
        PREMIUM_NOTICE.store(true, Ordering::Relaxed);
    }
    PREMIUM_FAILED_AT.store(now(), Ordering::Relaxed);
}

/// Premium va a tardar con esta pista (yt-dlp) y la vía rápida puede sonar mientras: hay que pedirla
/// por las dos (`Player::load_at`).
pub fn fast_meanwhile(video_id: &str) -> bool {
    let set_has = |set: &Mutex<HashSet<String>>| set.lock().is_ok_and(|set| set.contains(video_id));
    premium_mode() && !premium_paused() && !set_has(&FAST_ONLY) && !set_has(&NEEDS_ACCOUNT) && !set_has(&UNAVAILABLE)
}

/// La URL viene de yt-dlp con la sesión, que es de donde sale Premium.
pub fn is_premium(url: &str) -> bool {
    url.starts_with(YTDLP_URL)
}

/// Numera las copias de cookies de cada yt-dlp para que no se pisen.
static COPY_COUNTER: AtomicU64 = AtomicU64::new(0);

/// Procesos de yt-dlp simultáneos como máximo (cada uno es un intérprete de Python).
const MAX_WORKERS: usize = 2;
/// Margen antes de la caducidad que anuncia YouTube en la URL (`expire=`).
const EXPIRY_MARGIN: u64 = 10 * 60;

/// Opciones de yt-dlp compartidas con el gancho de mpv (formato `--opción valor`).
/// Depuración: `MUSICPLAYER_YTDLP_CLIENTS=web_music,…` fuerza los clientes de yt-dlp.
pub fn clients_override() -> Option<String> {
    std::env::var("MUSICPLAYER_YTDLP_CLIENTS").ok().filter(|clients| !clients.is_empty())
}

/// Clientes de YouTube que usa yt-dlp:
/// - Sin sesión, YouTube exige comprobaciones anti-bot a sus clientes por defecto en las
///   pistas de YouTube Music; `web_embedded,mweb` las sirven sin ellas.
/// - Con sesión, `web_music`, el cliente de YouTube Music: es el único que da las pistas que
///   YouTube reserva a cuentas («Art Tracks» de muchos sellos; los demás responden «Video
///   unavailable» aun con cookies) y los formatos Premium de 256 kbps (itags 774 y 141).
pub fn ytdlp_clients() -> String {
    clients_override().unwrap_or_else(|| {
        if crate::account::cookies_file().is_some() { "web_music" } else { "web_embedded,mweb" }.to_owned()
    })
}

/// Con sesión, lo que yt-dlp se ahorra: la página del vídeo (los datos de la cuenta llegan por la
/// API). La configuración del cliente (`configs`) **no**: sin ella, desde 2026.12.12 se queda sin
/// reproductor con el que descifrar y descarta todos los audios, los de Premium también.
pub const SESSION_SKIP: &str = "webpage";

/// La URL es el formato 18, un vídeo de 360p con el audio a ~96 kbps: lo que queda cuando yt-dlp ha
/// tenido que descartar los de solo audio.
fn video_only(url: &str) -> bool {
    url.split(['?', '&']).any(|pair| pair == "itag=18")
}

/// Hay que contarle al usuario que Premium ha dejado de sonar (una vez por pausa).
static PREMIUM_NOTICE: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);

/// Si Premium acaba de aparcarse y aún no se ha dicho. Con la calidad elegida, bajar a la normal en
/// silencio parece que funciona cuando no.
pub fn take_premium_notice() -> bool {
    PREMIUM_NOTICE.swap(false, Ordering::Relaxed)
}

pub fn ytdlp_options(path: &str) -> Vec<String> {
    let mut options = Vec::new();
    let skip = if crate::account::cookies_file().is_some() { format!(";player_skip={SESSION_SKIP}") } else { String::new() };
    options.push(format!("--extractor-args youtube:player_client={}{skip}", ytdlp_clients()));
    // yt-dlp necesita un runtime de JavaScript; usa deno por defecto y hay que
    // indicarle node si es lo único instalado.
    if which("deno", path).is_none() && which("node", path).is_some() {
        options.push("--js-runtimes node".to_owned());
    }
    options
}

enum Entry {
    /// URL lista y momento (segundos UNIX) a partir del cual ya no se usa.
    Ready { url: String, until: u64 },
    /// Hay un yt-dlp trabajando en ella.
    Pending,
}

struct State {
    entries: HashMap<String, Entry>,
    workers: usize,
}

static STATE: LazyLock<(Mutex<State>, Condvar)> = LazyLock::new(|| {
    (Mutex::new(State { entries: HashMap::new(), workers: 0 }), Condvar::new())
});

fn now() -> u64 {
    SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |d| d.as_secs())
}

/// Caducidad de la URL según su parámetro `expire`, o una hora si no lo trae.
fn valid_until(url: &str) -> u64 {
    url.split(['?', '&'])
        .find_map(|pair| pair.strip_prefix("expire="))
        .and_then(|value| value.parse::<u64>().ok())
        .map_or(now() + 3600, |expire| expire.saturating_sub(EXPIRY_MARGIN))
}

/// URL ya resuelta y vigente, sin esperar; de una canción descargada, la ruta de su archivo.
pub fn cached(video_id: &str) -> Option<String> {
    if let Some(path) = crate::descargas::archivo(video_id) {
        return Some(path);
    }
    // Lo guardado al oírlo, salvo que ahora se pida Premium y no lo sea: entonces suena mientras llega ella
    // (`Player::suena_mientras`).
    if let Some((path, premium)) = crate::oidas::archivo(video_id) {
        if premium || !fast_meanwhile(video_id) {
            return Some(path);
        }
    }
    fresca(video_id)
}

/// URL de la red ya resuelta y vigente, sin mirar lo que hay en el equipo.
pub fn fresca(video_id: &str) -> Option<String> {
    let state = STATE.0.lock().ok()?;
    match state.entries.get(video_id) {
        Some(Entry::Ready { url, until }) if *until > now() => Some(url.clone()),
        _ => None,
    }
}

/// Lo que `video_id` se aparta de la sonoridad de referencia (dB), si ya se sabe: la guardada con su
/// descarga o la que dio `/player`.
pub fn loudness(video_id: &str) -> Option<f64> {
    crate::descargas::sonoridad(video_id).or_else(|| crate::oidas::sonoridad(video_id)).or_else(|| crate::stream::loudness(video_id))
}

/// Averigua en segundo plano la sonoridad que falte, sin retrasar la pista: si no llega a tiempo de
/// empezar, sirve para la próxima vez (cambiar los filtros a mitad corta el audio un instante).
pub fn measure_loudness(video_id: &str) {
    if video_id.is_empty() || loudness(video_id).is_some() {
        return;
    }
    let video_id = video_id.to_owned();
    thread::spawn(move || {
        if let Some(db) = crate::stream::measure(&video_id) {
            crate::descargas::apunta_sonoridad(&video_id, db);
        }
    });
}

/// Olvida todas las URLs (al cambiar de sesión cambian los formatos disponibles).
pub fn clear() {
    if let Ok(mut state) = STATE.0.lock() {
        state.entries.retain(|_, entry| matches!(entry, Entry::Pending));
    }
    crate::daemon::shutdown();
}

/// Hay otro yt-dlp: lo que se dio por perdido con el anterior se vuelve a probar.
pub fn ytdlp_changed() {
    PREMIUM_FAILED_AT.store(0, Ordering::Relaxed);
    for known in [&UNAVAILABLE, &FAST_ONLY] {
        if let Ok(mut set) = known.lock() {
            set.clear();
        }
    }
}

/// Olvida una URL (por ejemplo, porque mpv no pudo abrirla).
pub fn forget(video_id: &str) {
    if let Ok(mut state) = STATE.0.lock() {
        state.entries.remove(video_id);
    }
}

/// mpv no pudo abrir la URL de `video_id` y la pista no llegó a empezar. Si era de la vía Premium
/// (yt-dlp da la dirección, pero YouTube la rechaza con un 403 al abrirla), pedirla otra vez por
/// el mismo camino daría otra igual: Premium se aparca como cuando falla yt-dlp y se olvidan las
/// demás URLs de esa vía, precargadas y rechazadas también. Devuelve `true` si, con eso, vale la
/// pena volver a cargarla (una vez por pausa: con Premium ya aparcado devuelve `false`).
pub fn rejected(video_id: &str) -> bool {
    let from_ytdlp = STATE.0.lock().is_ok_and(|state| {
        matches!(state.entries.get(video_id), Some(Entry::Ready { url, .. }) if url.starts_with(YTDLP_URL))
    });
    forget(video_id);
    if !from_ytdlp || !premium_mode() || premium_paused() {
        return false;
    }
    pause_premium();
    if let Ok(mut state) = STATE.0.lock() {
        state.entries.retain(|_, entry| !matches!(entry, Entry::Ready { url, .. } if url.starts_with(YTDLP_URL)));
    }
    true
}

/// Devuelve la URL de audio de `video_id` para reproducirla ya (un clic, pasar de pista),
/// resolviéndola si hace falta. Bloquea: hay que llamarla desde un hilo de trabajo. Si otra
/// llamada ya la está resolviendo (una precarga), espera a esa en vez de lanzar otra.
pub fn resolve(video_id: &str) -> Result<String, String> {
    resolve_with(video_id, true)
}

/// `urgent`: la pide el usuario. No espera a que acaben las precargas (`MAX_WORKERS` solo
/// limita a estas) y, si falla, lo reintenta una vez. Una precarga no reintenta: si YouTube está
/// rechazando, insistir empeora el rechazo, y el clic ya reintentará.
fn resolve_with(video_id: &str, urgent: bool) -> Result<String, String> {
    let (lock, signal) = &*STATE;
    let mut state = lock.lock().map_err(|_| "caché envenenada".to_owned())?;
    loop {
        match state.entries.get(video_id) {
            Some(Entry::Ready { url, until }) if *until > now() => return Ok(url.clone()),
            Some(Entry::Pending) => {
                state = signal.wait(state).map_err(|_| "caché envenenada".to_owned())?;
            }
            _ if !urgent && state.workers >= MAX_WORKERS => {
                state = signal.wait(state).map_err(|_| "caché envenenada".to_owned())?;
            }
            _ => break,
        }
    }
    state.entries.insert(video_id.to_owned(), Entry::Pending);
    state.workers += 1;
    drop(state);

    // YouTube responde de forma irregular a peticiones sin sesión: el mismo vídeo puede
    // salir sin formatos y, un momento después, con ellos. Un segundo intento suele bastar.
    // Si la pista necesita sesión, repetir no cambia nada.
    let result = run_ytdlp(video_id).or_else(|error| {
        if error == NEEDS_SESSION || !urgent || unavailable(&error) {
            return Err(error);
        }
        thread::sleep(Duration::from_millis(400));
        run_ytdlp(video_id)
    });

    let mut state = lock.lock().map_err(|_| "caché envenenada".to_owned())?;
    state.workers -= 1;
    match &result {
        Ok(url) => {
            state.entries.insert(video_id.to_owned(), Entry::Ready { url: url.clone(), until: valid_until(url) });
        }
        Err(_) => {
            state.entries.remove(video_id);
        }
    }
    signal.notify_all();
    result
}

/// YouTube dice que el vídeo no existe aquí (bloqueado en esta región o retirado): repetir no
/// cambia nada.
pub fn unavailable(error: &str) -> bool {
    // «Requested format is not available» no cuenta: es yt-dlp sin formatos, no la pista.
    ["no está disponible", "Video unavailable", "video is not available"].iter().any(|text| error.contains(text))
}

/// Edición equivalente de cada pista que no se pudo resolver (`videoId` original → otro).
static ALTERNATIVES: LazyLock<Mutex<HashMap<String, String>>> = LazyLock::new(Default::default);

/// Otra edición ya encontrada para `video_id`, si se buscó antes.
pub fn known_alternative(video_id: &str) -> Option<String> {
    ALTERNATIVES.lock().ok().and_then(|map| map.get(video_id).cloned())
}

/// Otra edición de la misma canción que sí suena, para una pista que no se pudo resolver.
///
/// Con la sesión, YouTube Music puede dar la edición de otra región (la japonesa de un single
/// de HOYO-MiX, por ejemplo), que solo suena con yt-dlp y las cookies: en calidad normal, o si
/// yt-dlp falla, no suena. Se busca la canción sin la cuenta y se toma el primer resultado que
/// sea la misma canción (`same_song`) y que sí se resuelva. Devuelve `(videoId, URL)`.
/// Bloquea (una búsqueda y una o varias resoluciones): desde un hilo de trabajo.
pub fn alternative(video_id: &str, title: &str, artist: &str, duration: f64) -> Option<(String, String)> {
    if let Some(other) = known_alternative(video_id) {
        return resolve(&other).ok().map(|url| (other, url));
    }
    let first_artist = main_artist(artist);
    let found = crate::ytm::search_songs_anonymous(&format!("{title} {first_artist}"))
        .map_err(|error| eprintln!("otra edición de {video_id}: {error}"))
        .ok()?;
    // Con el título traducido solo cuentan los primeros resultados: más abajo, la misma
    // duración y el mismo artista pueden ser otra canción del mismo disco.
    let matches = found
        .iter()
        .enumerate()
        .filter(|(index, track)| track.video_id != video_id && same_song(title, artist, duration, track, *index < 5))
        .map(|(_, track)| track);
    for candidate in matches.take(3) {
        if let Ok(url) = resolve(&candidate.video_id) {
            eprintln!("{video_id} no está disponible: suena otra edición, {}", candidate.video_id);
            if let Ok(mut map) = ALTERNATIVES.lock() {
                map.insert(video_id.to_owned(), candidate.video_id.clone());
            }
            return Some((candidate.video_id.clone(), url));
        }
    }
    eprintln!("{video_id} no está disponible y no se encontró otra edición");
    None
}

/// Palabras de un título o artista, en minúsculas y sin signos (los kanji y kana cuentan).
fn words(text: &str) -> Vec<String> {
    text.to_lowercase().split(|c: char| !c.is_alphanumeric()).filter(|word| !word.is_empty()).map(str::to_owned).collect()
}

/// Primer artista de «A y B», «A & B», «A, B» o «A feat. B».
fn main_artist(artist: &str) -> &str {
    [" y ", " & ", ", ", " feat", " ft.", " x "]
        .iter()
        .filter_map(|separator| artist.find(separator))
        .min()
        .map_or(artist, |end| &artist[..end])
        .trim()
}

/// Si `candidate` es la misma canción, sin que una sea otra versión (instrumental, remix…):
/// - las palabras de un título dentro de las del otro («さざ波 La vaguelette» y «La vaguelette»)
///   y, o el mismo artista principal con la duración a ±3 s, o, si el artista viene traducido
///   («物語シリーズ» y «MONOGATARI Series»), la duración a ±1 s;
/// - o, con el título traducido («終焉のフィナーレ» y «Caelestinum Finale Termini»), el mismo
///   artista principal y la duración a ±1 s, solo entre los primeros resultados (`top`).
fn same_song(title: &str, artist: &str, duration: f64, candidate: &crate::ytm::Track, top: bool) -> bool {
    let (ours, theirs) = (words(title), words(&candidate.title));
    let variants = ["instrumental", "inst", "remix", "live", "karaoke", "acoustic", "cover", "sped", "slowed"];
    if variants.iter().any(|variant| ours.iter().any(|w| w == variant) != theirs.iter().any(|w| w == variant)) {
        return false;
    }
    let difference = (duration > 0.0 && candidate.duration > 0.0).then(|| (duration - candidate.duration).abs());
    let exact = difference.is_some_and(|d| d <= 1.0);
    let same_artist = words(main_artist(artist)) == words(main_artist(&candidate.artist));
    let (short, long) = if ours.len() <= theirs.len() { (&ours, &theirs) } else { (&theirs, &ours) };
    let same_title = !short.is_empty() && short.iter().all(|word| long.contains(word));
    if same_title {
        exact || (same_artist && difference.is_none_or(|d| d <= 3.0))
    } else {
        top && same_artist && exact
    }
}

/// Última pista que la interfaz pidió precargar y si hay un hilo atendiéndolas.
static WANTED: LazyLock<Mutex<(Option<String>, bool)>> = LazyLock::new(Default::default);

/// Precarga pedida por la interfaz (foco o ratón). Solo cuenta la última: si el usuario
/// recorre veinte carátulas no se lanzan veinte yt-dlp, se resuelve donde se detiene.
pub fn hint(video_id: &str) {
    if video_id.is_empty() || cached(video_id).is_some() {
        return;
    }
    let Ok(mut wanted) = WANTED.lock() else { return };
    wanted.0 = Some(video_id.to_owned());
    if wanted.1 {
        return;
    }
    wanted.1 = true;
    thread::spawn(|| loop {
        let next = match WANTED.lock() {
            Ok(mut wanted) => match wanted.0.take() {
                Some(id) => id,
                None => {
                    wanted.1 = false;
                    return;
                }
            },
            Err(_) => return,
        };
        let _ = resolve_with(&next, false);
    });
}

/// Resuelve en segundo plano ya, si no está hecho o en curso (p. ej. la pista siguiente).
pub fn prefetch(video_id: &str) {
    if video_id.is_empty() || cached(video_id).is_some() {
        return;
    }
    if let Ok(state) = STATE.0.lock() {
        if matches!(state.entries.get(video_id), Some(Entry::Pending)) {
            return;
        }
    }
    let video_id = video_id.to_owned();
    thread::spawn(move || {
        let _ = resolve_with(&video_id, false);
    });
}

/// Prefijo de las URLs que vienen de yt-dlp (ver `run_ytdlp`).
const YTDLP_URL: &str = "lavf://";

/// Cómo debe leer mpv cada URL: las de la API del reproductor, con su cliente HTTP (con
/// ffmpeg algunas se atascan al empezar); las de yt-dlp, con ffmpeg (`lavf://`), porque el
/// cliente de mpv recibe 403 con ellas.
fn run_ytdlp(video_id: &str) -> Result<String, String> {
    fast_or_ytdlp(video_id).map(|(url, from_ytdlp)| if from_ytdlp { format!("{YTDLP_URL}{url}") } else { url })
}

/// Traduce un error técnico de resolución o `yt-dlp` a un aviso breve y accionable en el idioma activo.
pub fn user_error(raw: &str, signed_in: bool) -> String {
    if raw == NEEDS_SESSION {
        return crate::i18n::t("YouTube solo deja escuchar esta canción con tu cuenta. Inicia sesión en Opciones › Cuenta.");
    }
    let lower = raw.to_lowercase();
    if lower.contains("no se encuentra yt-dlp") {
        return crate::i18n::t("No se encuentra yt-dlp para reproducir esta pista.");
    }
    if signed_in
        && (lower.contains("cookies are no longer valid")
            || lower.contains("sign in to confirm")
            || lower.contains("login_required")
            || lower.contains("http error 401"))
    {
        return crate::i18n::t("Tu sesión de YouTube Music puede haber caducado o YouTube pide verificarla. Vuelve a iniciar sesión en Opciones › Cuenta.");
    }
    if lower.contains("sign in to confirm") || lower.contains("not a bot") {
        return crate::i18n::t("YouTube pidió verificación temporal en esta red. Espera unos minutos o inicia sesión en Opciones › Cuenta.");
    }
    if lower.contains("requested format is not available")
        || lower.contains("http error 403")
        || lower.contains("unable to extract")
        || lower.contains("nsig")
        || lower.contains("signature")
    {
        return crate::i18n::t("YouTube rechazó la descarga de audio. Puede que haga falta actualizar yt-dlp o esperar unos minutos.");
    }
    crate::i18n::t("No se pudo reproducir esta pista.")
}

/// Marca de error: YouTube solo da esta pista con la sesión iniciada.
pub const NEEDS_SESSION: &str = "\u{0}necesita-sesion";

/// Pistas que la vía rápida rechazó y solo llegan con la sesión: no se vuelve a probar con ellas.
static NEEDS_ACCOUNT: LazyLock<Mutex<HashSet<String>>> = LazyLock::new(Default::default);

/// Pistas que YouTube da por no disponibles por todas las vías (la vía rápida y yt-dlp con la
/// sesión): no se vuelven a pedir, y `alternative` busca otra edición al momento.
static UNAVAILABLE: LazyLock<Mutex<HashSet<String>>> = LazyLock::new(Default::default);

/// Pistas que yt-dlp con la sesión da por no disponibles y la vía rápida sí da (la cuenta ve otra
/// región): en Premium van directas a la vía rápida, sin esperar a otro yt-dlp.
static FAST_ONLY: LazyLock<Mutex<HashSet<String>>> = LazyLock::new(Default::default);

fn fast_or_ytdlp(video_id: &str) -> Result<(String, bool), String> {
    if UNAVAILABLE.lock().is_ok_and(|set| set.contains(video_id)) {
        return Err("no está disponible (ya comprobado)".to_owned());
    }
    let known = NEEDS_ACCOUNT.lock().is_ok_and(|set| set.contains(video_id));
    // Directo a yt-dlp con la sesión: en modo Premium (los 256 kbps solo llegan así; salvo si
    // acaba de fallar, `premium_paused`) y con las pistas que ya se sabe que la vía rápida rechaza.
    let fast_only = FAST_ONLY.lock().is_ok_and(|set| set.contains(video_id));
    let premium = premium_mode() && !premium_paused() && !fast_only;
    let session_first = premium || (known && crate::account::cookies_file().is_some());
    let mark_unavailable = |fast: &str, ytdlp: &str| {
        if unavailable(fast) && unavailable(ytdlp) {
            if let Ok(mut set) = UNAVAILABLE.lock() {
                set.insert(video_id.to_owned());
            }
        }
    };
    // Calidad normal: 1) la API del reproductor (~0,3 s, Opus ~160 kbps, lo máximo sin
    // Premium). Premium: los formatos de 256 kbps solo llegan con la sesión, vía yt-dlp.
    if !session_first {
        let fast_error = match crate::stream::resolve(video_id) {
            Ok(url) => return Ok((url, false)),
            // Algunas pistas (muchas «Art Tracks» de sellos japoneses, por ejemplo) YouTube
            // solo las da con sesión: ni la web de YouTube Music las reproduce sin ella. Sin
            // sesión no hay nada que probar; con ella se piden con tus cookies.
            Err(error) if crate::stream::refused(&error) && crate::account::cookies_file().is_none() => {
                eprintln!("{video_id}: {error}; necesita la sesión");
                return Err(NEEDS_SESSION.to_owned());
            }
            Err(error) => {
                if crate::stream::refused(&error) {
                    if let Ok(mut set) = NEEDS_ACCOUNT.lock() {
                        set.insert(video_id.to_owned());
                    }
                }
                eprintln!("vía rápida no disponible para {video_id}: {error}; se usa yt-dlp con la sesión");
                error
            }
        };
        return ytdlp(video_id, false).map(|url| (url, true)).inspect_err(|error| mark_unavailable(&fast_error, error));
    }
    // yt-dlp no da la sonoridad: se pide aparte mientras tanto (~0,3 s frente a ~1,7).
    measure_loudness(video_id);
    // Un vídeo no es Premium: suena peor que la calidad normal. Solo vale si no hay otra cosa.
    let (ytdlp_error, video) = match ytdlp(video_id, true) {
        Ok(url) if video_only(&url) => ("yt-dlp no dio ningún audio".to_owned(), Some(url)),
        Ok(url) => return Ok((url, true)),
        Err(error) => (error, None),
    };
    eprintln!("{video_id}: {ytdlp_error}; se prueba la vía rápida");
    // Si la vía Premium falla, mejor sonar en calidad normal que no sonar. Si la vía rápida sí
    // da la pista: con «no disponible», la cuenta no la ve (esa pista irá por la vía rápida);
    // con otro error, el fallo es de yt-dlp y Premium se aparca un rato para que las siguientes
    // no esperen a otro yt-dlp fallido.
    let fast = crate::stream::resolve(video_id).map(|url| (url, false));
    match &fast {
        Ok(_) if premium && unavailable(&ytdlp_error) => {
            if let Ok(mut set) = FAST_ONLY.lock() {
                set.insert(video_id.to_owned());
            }
        }
        Ok(_) if premium => pause_premium(),
        Err(error) => mark_unavailable(error, &ytdlp_error),
        Ok(_) => {}
    }
    if let (Err(_), Some(url)) = (&fast, video) {
        return Ok((url, true));
    }
    fast
}

/// 2) El yt-dlp residente; 3) si no está disponible (o, con `process`, si falla), un proceso
/// nuevo. Si el residente dice que el vídeo no está disponible, otro yt-dlp diría lo mismo.
fn ytdlp(video_id: &str, process: bool) -> Result<String, String> {
    match crate::daemon::resolve(video_id) {
        Some(Ok(url)) => Ok(url),
        Some(Err(error)) if !process || unavailable(&error) => Err(error),
        _ => run_ytdlp_process(video_id),
    }
}

fn run_ytdlp_process(video_id: &str) -> Result<String, String> {
    let path = search_path();
    let ytdlp = which("yt-dlp", &path).ok_or("no se encuentra yt-dlp")?;
    let mut command = crate::audio::command(ytdlp);
    command.env("PATH", &path).args(["--no-warnings", "--no-playlist", "-f", "bestaudio/best", "-g"]);
    for option in ytdlp_options(&path) {
        command.args(option.splitn(2, ' '));
    }
    // Con sesión, yt-dlp usa las cookies (calidad Premium y menos rechazos). Recibe una
    // copia propia: al terminar reescribe el archivo y no debe tocar el original.
    let cookies = crate::account::cookies_copy(&format!("ytdlp-{}", COPY_COUNTER.fetch_add(1, Ordering::Relaxed)));
    if let Some(copy) = &cookies {
        command.arg("--cookies").arg(copy);
    }
    let output = command
        .arg(format!("https://www.youtube.com/watch?v={video_id}"))
        .stdin(Stdio::null())
        .stderr(Stdio::piped())
        .output();
    if let Some(copy) = cookies {
        let _ = std::fs::remove_file(copy);
    }
    let output = output.map_err(|error| format!("no se pudo ejecutar yt-dlp: {error}"))?;
    if !output.status.success() {
        let stderr = String::from_utf8_lossy(&output.stderr);
        let reason = stderr.lines().rev().find(|line| line.starts_with("ERROR")).unwrap_or("error desconocido");
        return Err(format!("yt-dlp: {reason}"));
    }
    String::from_utf8_lossy(&output.stdout)
        .lines()
        .next()
        .filter(|url| url.starts_with("http"))
        .map(str::to_owned)
        .ok_or_else(|| "yt-dlp no devolvió ninguna URL".to_owned())
}

/// `--probe premium [videoId]`: con la sesión guardada, qué da yt-dlp de cada manera de pedirlo y si
/// YouTube deja leer esa URL, al principio y más allá del primer mega (sin permiso, corta ahí). No
/// escribe cookies, direcciones ni el nombre de la cuenta: su salida se puede compartir.
pub fn probe_premium(video_id: &str) {
    let video_id = if video_id.is_empty() { "dQw4w9WgXcQ" } else { video_id };
    let path = search_path();
    println!("yt-dlp {:?} · deno {}", crate::ytdlp::en_uso(), if which("deno", &path).is_some() { "sí" } else { "no" });
    if crate::account::cookies_file().is_none() {
        println!("no hay sesión guardada: inicia sesión en Opciones › Cuenta");
        return;
    }
    println!("sesión reconocida por YouTube Music: {}", crate::ytm::account_name().is_ok_and(|name| !name.is_empty()));
    let Some(ytdlp) = which("yt-dlp", &path) else { return };
    let variants = [
        ("la de la app", "youtube:player_client=web_music;player_skip=webpage"),
        ("sin saltar nada", "youtube:player_client=web_music"),
        ("la de yt-dlp por defecto", ""),
    ];
    for (name, extractor) in variants {
        let mut command = crate::audio::command(&ytdlp);
        command.env("PATH", &path).args(["-v", "--no-playlist", "--dump-json", "-f", "bestaudio/best"]);
        if !extractor.is_empty() {
            command.args(["--extractor-args", extractor]);
        }
        let Some(cookies) = crate::account::cookies_copy("sonda") else { return };
        command.arg("--cookies").arg(&cookies);
        let started = std::time::Instant::now();
        let output = command.arg(format!("https://music.youtube.com/watch?v={video_id}")).stdin(Stdio::null()).output();
        let _ = std::fs::remove_file(&cookies);
        let Ok(output) = output else { continue };
        println!("\n== {name} ({:.1} s)", started.elapsed().as_secs_f64());
        let log = String::from_utf8_lossy(&output.stderr);
        println!("  yt-dlp reconoce Premium: {}", log.contains("Detected YouTube Premium"));
        for line in log.lines().filter(|line| line.starts_with("WARNING") || line.starts_with("ERROR")) {
            println!("  {}", line.chars().take(260).collect::<String>());
        }
        let Ok(info) = serde_json::from_slice::<serde_json::Value>(&output.stdout) else { continue };
        let audio: Vec<String> = info["formats"]
            .as_array()
            .into_iter()
            .flatten()
            .filter(|f| f["vcodec"] == "none" && f["acodec"] != "none")
            .map(|f| format!("{}({:.0}k)", f["format_id"].as_str().unwrap_or("?"), f["abr"].as_f64().unwrap_or(0.0)))
            .collect();
        println!("  audio: {} · elige {}", audio.join(" "), info["format_id"].as_str().unwrap_or("?"));
        let url = info["url"].as_str().unwrap_or_default();
        println!("  la URL: con pot {} · cliente {}", url.contains("pot="), url.split(['?', '&']).find(|p| p.starts_with("c=")).unwrap_or("?"));
        for agent in [info["http_headers"]["User-Agent"].as_str().unwrap_or("Mozilla/5.0"), "Lavf/61.7.100"] {
            let status = |from: u64| {
                crate::ytm::http()
                    .get(url)
                    .header("User-Agent", agent)
                    .header("Range", format!("bytes={from}-{}", from + 1023))
                    .call()
                    .map_or_else(|error| error.to_string(), |response| response.status().as_u16().to_string())
            };
            println!("  leer como {}: principio {} · 1,5 MB {} · 3 MB {}", agent.chars().take(8).collect::<String>(), status(0), status(1_500_000), status(3_000_000));
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::ytm::Track;

    fn track(title: &str, artist: &str, duration: f64) -> Track {
        Track { title: title.into(), artist: artist.into(), duration, ..Default::default() }
    }

    #[test]
    fn un_video_no_es_premium() {
        assert!(video_only("https://x.googlevideo.com/videoplayback?expire=1&itag=18&mime=video%2Fmp4"));
        assert!(!video_only("https://x.googlevideo.com/videoplayback?expire=1&itag=774&mime=audio%2Fwebm"));
        assert!(!video_only("https://x.googlevideo.com/videoplayback?itag=180&x=itag=18a"));
    }

    #[test]
    fn reconoce_otra_edicion_de_la_misma_cancion() {
        let original = ("さざ波 La vaguelette", "HOYO-MiX y Cécilia Cara", 150.0);
        let same = |candidate: &Track| same_song(original.0, original.1, original.2, candidate, true);
        assert!(same(&track("La vaguelette", "HOYO-MiX y Cécilia Cara", 150.0)));
        assert!(same(&track("La vaguelette", "HOYO-MiX", 151.0)));
        // Otra canción, otra duración, otro artista u otra versión: no.
        assert!(!same(&track("Comme il vous plaira", "HOYO-MiX", 115.0)));
        assert!(!same(&track("La vaguelette", "HOYO-MiX", 180.0)));
        assert!(!same(&track("La vaguelette", "Otro", 155.0)));
        assert!(!same(&track("La vaguelette (Instrumental)", "HOYO-MiX", 150.0)));
        // Artista traducido: vale con la misma duración, no con otra.
        assert!(same_song("リスキーな真似", "物語シリーズ", 160.0, &track("リスキーな真似 - Risukina Mane", "MONOGATARI Series", 160.0), false));
        assert!(!same_song("リスキーな真似", "物語シリーズ", 160.0, &track("リスキーな真似", "MONOGATARI Series", 175.0), true));
        assert!(!same_song("Intro", "Uno", 0.0, &track("Intro", "Otro", 90.0), true));
        // Título traducido: mismo artista y duración, y solo entre los primeros resultados.
        let finale = track("Caelestinum Finale Termini", "Yu-Peng Chen y HOYO-MiX", 208.0);
        assert!(same_song("終焉のフィナーレ", "Yu-Peng Chen", 208.0, &finale, true));
        assert!(!same_song("終焉のフィナーレ", "Yu-Peng Chen", 208.0, &finale, false));
        assert!(!same_song("終焉のフィナーレ", "Yu-Peng Chen", 215.0, &finale, true));
        assert!(!same_song("終焉のフィナーレ", "HOYO-MiX", 208.0, &finale, true));
    }

    #[test]
    fn artista_principal() {
        assert_eq!(main_artist("HOYO-MiX y Cécilia Cara"), "HOYO-MiX");
        assert_eq!(main_artist("Yu-Peng Chen & HOYO-MiX"), "Yu-Peng Chen");
        assert_eq!(main_artist("HOYO-MiX"), "HOYO-MiX");
    }

    #[test]
    fn no_disponible() {
        assert!(unavailable("player (UNPLAYABLE): Este vídeo no está disponible"));
        assert!(unavailable("yt-dlp: ERROR: [youtube] x: Video unavailable. This video is not available"));
        assert!(!unavailable("yt-dlp: ERROR: HTTP Error 403"));
        assert!(!unavailable("yt-dlp: ERROR: [youtube] x: Requested format is not available. Use --list-formats"));
    }

    #[test]
    fn traduce_errores_de_resolucion_a_avisos_claros() {
        assert!(user_error(NEEDS_SESSION, false).contains("Opciones › Cuenta"));
        assert!(user_error("yt-dlp: ERROR: Sign in to confirm you're not a bot", true).contains("caducado"));
        assert!(user_error("yt-dlp: ERROR: Sign in to confirm you're not a bot", false).contains("verificación temporal"));
        assert!(user_error("yt-dlp: ERROR: Requested format is not available", false).contains("actualizar yt-dlp"));
        assert!(user_error("no se encuentra yt-dlp", false).contains("No se encuentra yt-dlp"));
        assert_eq!(user_error("", false), "No se pudo reproducir esta pista.");
    }

    #[test]
    fn caducidad_y_cache_en_memoria() {
        let future = now() + 7200;
        assert_eq!(valid_until(&format!("https://x/videoplayback?expire={future}&itag=251")), future - EXPIRY_MARGIN);
        assert!(valid_until("https://x/sin-expire") >= now() + 3500);

        let key = "__test_cached_url__";
        {
            let mut state = STATE.0.lock().unwrap();
            state.entries.insert(key.to_owned(), Entry::Ready { url: "https://audio/ok".into(), until: now() + 600 });
        }
        assert_eq!(cached(key).as_deref(), Some("https://audio/ok"));
        forget(key);
        assert_eq!(cached(key), None);
    }
}
