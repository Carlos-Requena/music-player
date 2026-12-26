//! Motor de audio: un proceso `mpv` sin vídeo controlado por su socket IPC JSON (en Windows,
//! una tubería con nombre: `tuberia.rs`).
//!
//! mpv resuelve las URL de YouTube con su gancho de `yt-dlp`, así que aquí basta
//! con pedirle que cargue `https://www.youtube.com/watch?v=…`.

use std::{
    env,
    ffi::OsStr,
    io::{self, BufRead, BufReader, Write},
    path::{Path, PathBuf},
    process::{Child, Command, Stdio},
    thread,
    time::{Duration, Instant},
};

/// Conexión con mpv: socket Unix o, en Windows, tubería con nombre.
#[cfg(unix)]
type Ipc = std::os::unix::net::UnixStream;
#[cfg(windows)]
type Ipc = crate::tuberia::Tuberia;

use serde_json::{json, Value};

/// Lo que el reproductor necesita saber del motor.
pub enum Event {
    /// Códec del audio que suena (`opus`, `aac`…).
    Codec(String),
    /// Tasa de bits del audio, en kbps.
    Bitrate(f64),
    Position(f64),
    Duration(f64),
    Paused(bool),
    /// El audio empezó a sonar (o se reanudó tras un salto).
    Started,
    /// La pista terminó de forma natural.
    Ended,
    /// mpv no pudo abrir o reproducir la pista.
    Failed,
    /// El proceso mpv cerró su conexión IPC inesperadamente.
    Exited,
    /// Nivel del audio que suena, de 0 (silencio) a 1 (muy fuerte); solo llega mientras se
    /// pide con `Mpv::watch_level`.
    Level(f64),
    /// Salidas de audio que hay (id de mpv y nombre): al arrancar y al enchufar o quitar algo.
    Outputs(Vec<(String, String)>),
    /// Respuesta a una de las preguntas de `Mpv::ask`: cuál y su valor (nulo si no lo tiene).
    Answer(usize, Value),
    /// `false`: mpv no ha podido abrir la salida y sigue adelante en silencio.
    Audible(bool),
}

/// Frecuencias (Hz) de las diez bandas del ecualizador: una por octava, como los clásicos.
pub const EQ_BANDS: [u32; 10] = [31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000];
/// Ganancia máxima de cada banda y del amplificador, en dB (hacia arriba y, las bandas, abajo).
pub const EQ_LIMIT: f64 = 12.0;

/// Un ecualizador: ganancia de cada banda (vacío, apagado), amplificador y ganancia previa de la
/// corrección de unos auriculares (dB, nunca positiva).
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Profile {
    pub gains: Vec<f64>,
    pub boost: f64,
    pub preamp: f64,
    /// Modelo de esos auriculares.
    pub model: String,
}

impl Profile {
    /// A partir de las opciones `ecualizador` ("si" lo activa), `ecualizadorBandas` (ganancias separadas
    /// por comas), `amplificador` (dB) y `auriculares` (JSON con su `previo`).
    pub fn new(eq: &str, bands: &str, boost: &str, headphones: &str) -> Self {
        let number = |text: &str| text.trim().parse::<f64>().ok().filter(|value| value.is_finite()).unwrap_or(0.0);
        let on = eq == "si";
        let headphones = serde_json::from_str::<Value>(headphones).unwrap_or_default();
        Self {
            gains: if on { bands.split(',').map(number).collect() } else { Vec::new() },
            boost: number(boost),
            preamp: if on { headphones["previo"].as_f64().unwrap_or(0.0).clamp(-24.0, 0.0) } else { 0.0 },
            model: headphones["modelo"].as_str().filter(|_| on).unwrap_or_default().to_owned(),
        }
    }
}

/// El ecualizador general y los de las salidas que tienen el suyo (por su id de mpv). Los pone
/// `settings` y los aplica `Player` al cargar cada pista, al cambiarlos y al cambiar de salida.
type Profiles = (Profile, std::collections::HashMap<String, Profile>);
static EFFECTS: std::sync::LazyLock<std::sync::Mutex<Profiles>> = std::sync::LazyLock::new(Default::default);

/// Normalizar el volumen (opción `normalizar`).
static NORMALIZE: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(true);
/// Lo más que se baja una pista fuerte y lo más que se sube una floja (dB). Subir mucho aplastaría
/// los picos contra el limitador.
const NORMALIZE_DOWN: f64 = 20.0;
const NORMALIZE_UP: f64 = 6.0;

pub fn set_normalize(on: bool) {
    NORMALIZE.store(on, std::sync::atomic::Ordering::Relaxed);
}

/// Velocidad (centésimas) y tono (semitonos) de todo lo que suena. Son de la sesión: no se guardan.
static SPEED: std::sync::atomic::AtomicU32 = std::sync::atomic::AtomicU32::new(100);
static TONE: std::sync::atomic::AtomicI32 = std::sync::atomic::AtomicI32::new(0);

/// Guarda la velocidad (0,5–2) y el tono (−6…+6); devuelve cómo quedan.
pub fn set_pace(speed: f64, tone: i32) -> (f64, i32) {
    let speed = if speed.is_finite() { (speed * 100.0).round().clamp(50.0, 200.0) } else { 100.0 };
    SPEED.store(speed as u32, std::sync::atomic::Ordering::Relaxed);
    TONE.store(tone.clamp(-6, 6), std::sync::atomic::Ordering::Relaxed);
    pace()
}

pub fn pace() -> (f64, i32) {
    (f64::from(SPEED.load(std::sync::atomic::Ordering::Relaxed)) / 100.0, TONE.load(std::sync::atomic::Ordering::Relaxed))
}

/// ¿Sabe este mpv cambiar el tono? Uno compilado sin `rubberband` no abriría ninguna canción con él puesto. Lanza
/// mpv la primera vez: desde un hilo.
pub fn tone_supported() -> bool {
    static KNOWN: std::sync::OnceLock<bool> = std::sync::OnceLock::new();
    *KNOWN.get_or_init(|| {
        let path = search_path();
        let help = which("mpv", &path).and_then(|mpv| command(mpv).args(["--no-config", "--af=help"]).env("PATH", &path).stdin(Stdio::null()).output().ok());
        help.is_some_and(|out| String::from_utf8_lossy(&out.stdout).contains("rubberband"))
    })
}

/// Lo que multiplica las frecuencias un cambio de tono.
fn pitch_scale(tone: i32) -> f64 {
    2f64.powf(f64::from(tone) / 12.0)
}

/// Los filtros que recibe mpv (`af`): los efectos, el medidor y, si hay cambio de tono, su filtro. Va el último
/// porque también se queda con la velocidad, y a mpv se le va el tiempo si detrás queda un `lavfi`. Sin cambio de
/// tono, los de siempre. La velocidad es una propiedad de mpv, no un filtro.
pub fn full_chain(chain: &str, tone: i32) -> String {
    let filters = with_meter(chain);
    if tone == 0 { filters } else { format!("{filters},@tono:rubberband=pitch-scale={:.6}", pitch_scale(tone)) }
}

/// Segundos de fundido entre canciones (opción `fundido`); 0, ninguno.
static CROSSFADE: std::sync::atomic::AtomicU8 = std::sync::atomic::AtomicU8::new(0);

/// El de «según la canción».
const CROSSFADE_AUTO: u8 = u8::MAX;

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Crossfade {
    No,
    Seconds(f64),
    /// Lo decide el final de cada una (`analisis::cruce`).
    Auto,
}

pub fn set_crossfade(value: &str) {
    let stored = if value == "cancion" { CROSSFADE_AUTO } else { value.parse::<u8>().unwrap_or(0).min(15) };
    CROSSFADE.store(stored, std::sync::atomic::Ordering::Relaxed);
}

pub fn crossfade() -> Crossfade {
    match CROSSFADE.load(std::sync::atomic::Ordering::Relaxed) {
        0 => Crossfade::No,
        CROSSFADE_AUTO => Crossfade::Auto,
        seconds => Crossfade::Seconds(f64::from(seconds)),
    }
}

/// Volumen de la que entra y de la que sale cuando va hecha la parte `done` (0–1) del fundido, sobre
/// `volume`. Las dos suman siempre la misma potencia, así que no hay bache en medio; la raíz cúbica
/// deshace la curva que mpv aplica a su volumen.
pub fn crossfade_volumes(volume: f64, done: f64) -> (f64, f64) {
    let angle = done.clamp(0.0, 1.0) * std::f64::consts::FRAC_PI_2;
    (volume * angle.sin().cbrt(), volume * angle.cos().max(0.0).cbrt())
}

/// Volumen de cada motor al relevar una canción por ella misma en mejor calidad. Es la misma señal en
/// los dos, así que lo constante es la suma de las amplitudes y no la de las potencias.
pub fn relay_volumes(volume: f64, done: f64) -> (f64, f64) {
    let done = done.clamp(0.0, 1.0);
    (volume * done.cbrt(), volume * (1.0 - done).cbrt())
}

/// Ganancia (dB) que deja una pista a la sonoridad de referencia de YouTube, a partir de lo que se
/// aparta de ella (`loudnessDb`: positivo, más fuerte). 0 si no se sabe o no se normaliza.
pub fn normal_gain(loudness: Option<f64>) -> f64 {
    let on = NORMALIZE.load(std::sync::atomic::Ordering::Relaxed);
    loudness.filter(|db| on && db.is_finite()).map_or(0.0, |db| (-db).clamp(-NORMALIZE_DOWN, NORMALIZE_UP))
}

/// Medidor de nivel que va siempre al final de los filtros de audio, con su etiqueta: así la
/// respiración del modo Zen lee el nivel (`af-metadata/nivel`) sin cambiar `af` en caliente,
/// que reiniciaría la cadena del ecualizador. Mide cada 4 bloques de audio (~12 veces por
/// segundo); mpv solo lo manda por el socket mientras se observa.
const LEVEL_METER: &str = "@nivel:lavfi=[astats=metadata=1:reset=4:measure_perchannel=none:measure_overall=RMS_level]";

/// La cadena de efectos (`effects_chain`, puede estar vacía) con el medidor de nivel detrás.
pub fn with_meter(chain: &str) -> String {
    if chain.is_empty() {
        LEVEL_METER.to_owned()
    } else {
        format!("{chain},{LEVEL_METER}")
    }
}

/// Nivel de 0 a 1 a partir del RMS en dB que da el medidor: -36 dB (casi silencio) es 0 y
/// -6 dB (un pasaje muy fuerte) es 1. El silencio total (`-inf`) también es 0.
pub fn level_from_db(db: f64) -> f64 {
    if db.is_finite() {
        ((db + 36.0) / 30.0).clamp(0.0, 1.0)
    } else {
        0.0
    }
}

/// Cadena de filtros para unas ganancias por banda (dB, en el orden de `EQ_BANDS`; las que
/// falten cuentan como 0), un amplificador (dB) y la ganancia de normalizar la pista (`normal_gain`).
/// Las bandas a 0 no se añaden; si algo sube el nivel, un limitador al final evita la distorsión por
/// saturación. La ganancia previa de unos auriculares va delante de las bandas: hace sitio a lo que
/// ellas suben.
///
/// Si detrás se va a cambiar el tono (`tone`), las bandas se corren al revés, para que caigan en su sitio al salir:
/// la corrección de unos auriculares es para lo que llega a ellos.
pub fn effects_chain(Profile { gains, boost, preamp, .. }: &Profile, normal_db: f64, tone: i32) -> String {
    let band = |freq: u32| if tone == 0 { freq.to_string() } else { format!("{:.0}", (f64::from(freq) / pitch_scale(tone)).min(20000.0)) };
    let mut filters = Vec::new();
    if *preamp <= -0.05 {
        filters.push(format!("volume=volume={preamp:.1}dB"));
    }
    filters.extend(
        EQ_BANDS
            .iter()
            .zip(gains)
            .map(|(freq, gain)| (freq, gain.clamp(-EQ_LIMIT, EQ_LIMIT)))
            .filter(|(_, gain)| gain.abs() >= 0.05)
            .map(|(freq, gain)| format!("equalizer=f={}:t=o:w=1:g={gain:.1}", band(*freq))),
    );
    let volume = boost.clamp(0.0, EQ_LIMIT) + normal_db;
    if volume.abs() >= 0.05 {
        filters.push(format!("volume=volume={volume:.1}dB"));
    }
    if volume >= 0.05 || gains.iter().any(|gain| *gain >= 0.05) {
        filters.push("alimiter=limit=0.97:level=disabled".to_owned());
    }
    if filters.is_empty() {
        String::new()
    } else {
        format!("lavfi=[{}]", filters.join(","))
    }
}

/// Guarda el ecualizador general y los de cada salida.
pub fn configure(general: Profile, outputs: std::collections::HashMap<String, Profile>) {
    if let Ok(mut effects) = EFFECTS.lock() {
        *effects = (general, outputs);
    }
}

/// El de una salida, si tiene el suyo, o el general.
fn profile_for<'a>((general, outputs): &'a Profiles, output: &str) -> &'a Profile {
    outputs.get(output).unwrap_or(general)
}

/// Dos salidas suenan con ecualizadores distintos.
pub fn effects_differ(one: &str, other: &str) -> bool {
    EFFECTS.lock().is_ok_and(|effects| profile_for(&effects, one) != profile_for(&effects, other))
}

/// La cadena de efectos vigente (ver `configure`) para una pista con la ganancia `normal_db`, en la
/// salida por la que suena.
pub fn effects(normal_db: f64) -> String {
    effects_chain(&profile().0, normal_db, pace().1)
}

/// El ecualizador que toca en la salida por la que suena, y si es suyo o el general.
pub fn profile() -> (Profile, bool) {
    let output = crate::salidas::efectiva();
    EFFECTS.lock().map(|effects| (profile_for(&effects, &output).clone(), effects.1.contains_key(&output))).unwrap_or_default()
}

/// Rutas donde suelen vivir mpv y yt-dlp y que una app gráfica no hereda en su PATH.
#[cfg(not(windows))]
fn extra_paths() -> Vec<PathBuf> {
    ["/opt/homebrew/bin", "/usr/local/bin"].iter().map(PathBuf::from).collect()
}

/// En Windows: la app instalada (su instalador lleva mpv, yt-dlp y deno; así los encuentra
/// también `target\debug\musicplayer.exe`) y las carpetas de winget, Scoop y Chocolatey.
#[cfg(windows)]
fn extra_paths() -> Vec<PathBuf> {
    let var = |name: &str| env::var_os(name).map(PathBuf::from);
    [
        var("LOCALAPPDATA").map(|dir| dir.join(r"Programs\Reproductor")),
        var("LOCALAPPDATA").map(|dir| dir.join(r"Microsoft\WinGet\Links")),
        var("USERPROFILE").map(|dir| dir.join(r"scoop\shims")),
        var("ProgramData").map(|dir| dir.join(r"chocolatey\bin")),
    ]
    .into_iter()
    .flatten()
    .collect()
}

/// `Contents/Helpers` de la app de macOS para distribuir (`scripts/crear-app-macos.sh
/// --distribuible`): lleva mpv (`mpv.app`) y, en `bin/`, deno y yt-dlp. `None` fuera de esa app:
/// con `cargo run` o con la app que usa Homebrew. La primera vez quita la cuarentena de los
/// auxiliares (`release_quarantine`).
#[cfg(target_os = "macos")]
pub fn bundled_helpers() -> Option<PathBuf> {
    static HELPERS: std::sync::OnceLock<Option<PathBuf>> = std::sync::OnceLock::new();
    HELPERS
        .get_or_init(|| {
            let exe = env::current_exe().ok()?;
            let contents = exe.parent()?.parent()?;
            let helpers = contents.join("Helpers");
            if !helpers.is_dir() {
                return None;
            }
            release_quarantine(&[helpers.clone(), contents.join("Resources/python")]);
            Some(helpers)
        })
        .clone()
}

#[cfg(not(target_os = "macos"))]
pub fn bundled_helpers() -> Option<PathBuf> {
    None
}

/// Python de la app de macOS para distribuir (`Contents/Resources/python`, con yt-dlp instalado
/// dentro): el del yt-dlp residente y el del guion `Helpers/bin/yt-dlp`. Va en `Resources` y no
/// en `Helpers` porque `codesign` toma su carpeta `lib/python3.x` por un paquete mal formado.
#[cfg(not(windows))]
pub fn bundled_python() -> Option<PathBuf> {
    let helpers = bundled_helpers()?;
    Some(helpers.with_file_name("Resources").join("python/bin/python3")).filter(|python| python.is_file())
}

/// Al descargar la app, macOS pone en cuarentena cada archivo y mata cualquier programa auxiliar
/// sin firma de Apple que se lance, aunque la app ya se haya abierto con «Abrir igualmente». La
/// app, aprobada ya por el usuario, quita la cuarentena de sus propios auxiliares (mpv, deno y
/// Python) (ADR-30). Solo recorre las
/// carpetas si `bin/deno` la tiene: una vez, tras instalar o actualizar.
#[cfg(target_os = "macos")]
fn release_quarantine(dirs: &[PathBuf]) {
    use std::{
        ffi::{c_char, c_int, c_void, CStr, CString},
        os::unix::ffi::OsStrExt,
    };
    extern "C" {
        fn getxattr(path: *const c_char, name: *const c_char, value: *mut c_void, size: usize, position: u32, options: c_int) -> isize;
        fn removexattr(path: *const c_char, name: *const c_char, options: c_int) -> c_int;
    }
    const XATTR_NOFOLLOW: c_int = 0x0001;
    const NAME: &CStr = c"com.apple.quarantine";
    let c_path = |path: &Path| CString::new(path.as_os_str().as_bytes()).ok();

    let Some(marker) = dirs.first().and_then(|dir| c_path(&dir.join("bin/deno"))) else { return };
    // SAFETY: rutas y nombre son cadenas C válidas; sin búfer, getxattr solo dice si existe.
    if unsafe { getxattr(marker.as_ptr(), NAME.as_ptr(), std::ptr::null_mut(), 0, 0, XATTR_NOFOLLOW) } < 0 {
        return;
    }
    let mut pending: Vec<PathBuf> = dirs.to_vec();
    let mut count = 0;
    while let Some(path) = pending.pop() {
        if let Some(c) = c_path(&path) {
            // SAFETY: como arriba; si el archivo no la tiene, removexattr falla sin más.
            if unsafe { removexattr(c.as_ptr(), NAME.as_ptr(), XATTR_NOFOLLOW) } == 0 {
                count += 1;
            }
        }
        let is_dir = std::fs::symlink_metadata(&path).map(|meta| meta.is_dir()).unwrap_or(false);
        if is_dir {
            if let Ok(entries) = std::fs::read_dir(&path) {
                pending.extend(entries.flatten().map(|entry| entry.path()));
            }
        }
    }
    eprintln!("auxiliares: cuarentena quitada de {count} archivos de la app");
}

/// El PATH del sistema con `extra_paths` detrás y, delante, lo que trae la propia app: en
/// Windows, la carpeta del ejecutable (el instalador deja allí mpv, yt-dlp, deno y ffmpeg); en la
/// app de macOS para distribuir, sus `Contents/Helpers` (`bundled_helpers`). Lo primero de todo, el
/// yt-dlp que actualiza la propia app, si vale más que el instalado (`ytdlp.rs`).
pub fn search_path() -> String {
    let base = base_path();
    let Some(own) = crate::ytdlp::activa() else { return base };
    let dirs = std::iter::once(own).chain(env::split_paths(&base));
    env::join_paths(dirs).map(|path| path.to_string_lossy().into_owned()).unwrap_or(base)
}

/// `search_path` sin el yt-dlp de la app: donde está el instalado.
pub fn base_path() -> String {
    let mut dirs: Vec<PathBuf> = env::var_os("PATH").map(|path| env::split_paths(&path).collect()).unwrap_or_default();
    let mut own: Vec<PathBuf> = Vec::new();
    if cfg!(windows) {
        own.extend(env::current_exe().ok().and_then(|exe| exe.parent().map(Path::to_path_buf)));
    }
    if let Some(helpers) = bundled_helpers() {
        own.push(helpers.join("bin"));
        own.push(helpers.join("mpv.app/Contents/MacOS"));
    }
    for dir in own.into_iter().rev() {
        dirs.retain(|other| *other != dir);
        dirs.insert(0, dir);
    }
    for extra in extra_paths() {
        if !dirs.contains(&extra) {
            dirs.push(extra);
        }
    }
    env::join_paths(dirs).map(|path| path.to_string_lossy().into_owned()).unwrap_or_default()
}

/// Ruta de `program` en `path` (en Windows, con `.exe` si no lleva extensión).
pub fn which(program: &str, path: &str) -> Option<PathBuf> {
    let name = if cfg!(windows) && Path::new(program).extension().is_none() {
        format!("{program}.exe")
    } else {
        program.to_owned()
    };
    env::split_paths(path).map(|dir| dir.join(&name)).find(|candidate| candidate.is_file())
}

/// `Command::new` para los procesos auxiliares (mpv, yt-dlp, ffmpeg…). En Windows, sin la
/// ventana de consola que abriría cada uno al lanzarlo desde una app gráfica.
pub fn command(program: impl AsRef<OsStr>) -> Command {
    #[allow(unused_mut)]
    let mut command = Command::new(program);
    #[cfg(windows)]
    {
        use std::os::windows::process::CommandExt;
        const CREATE_NO_WINDOW: u32 = 0x0800_0000;
        command.creation_flags(CREATE_NO_WINDOW);
    }
    command
}

/// Motivo que se muestra si no hay mpv en ninguna carpeta de `search_path`.
#[cfg(not(windows))]
const NO_MPV: &str = "no se encuentra mpv";
#[cfg(windows)]
const NO_MPV: &str = "no se encuentra mpv.exe (instala la app o ponlo junto al programa o en el PATH)";

/// Identificador de la observación del nivel (las demás propiedades usan del 1 al 5).
const LEVEL_ID: u64 = 6;
/// La de la lista de salidas; la siguiente es la del motor de audio en uso.
const OUTPUTS_ID: u64 = 7;

pub struct Mpv {
    child: Child,
    socket: Ipc,
    socket_path: PathBuf,
}

impl Mpv {
    /// Arranca mpv en reposo y entrega sus eventos a `on_event` desde un hilo propio.
    pub fn spawn(on_event: impl Fn(Event) + Send + 'static) -> io::Result<Self> {
        let path = search_path();
        let mpv = which("mpv", &path)
            .ok_or_else(|| io::Error::new(io::ErrorKind::NotFound, NO_MPV))?;
        let socket_path = socket_path();
        remove_socket(&socket_path);

        let mut command = command(mpv);
        command
            .arg("--idle=yes")
            .arg("--no-video")
            .arg("--no-terminal")
            .arg("--no-config")
            .arg("--audio-display=no")
            // Las canciones guardadas llevan al lado su carátula y su letra: mpv no las necesita.
            .args(["--cover-art-auto=no", "--sub-auto=no", "--audio-file-auto=no"])
            // Sin los scripts de interfaz de mpv (no hay ventana) y con una caché acorde a
            // pistas de audio: ~10 MB menos.
            .args(["--osc=no", "--load-stats-overlay=no", "--load-console=no", "--load-auto-profiles=no"])
            .args(["--load-select=no", "--load-positioning=no", "--load-commands=no", "--load-context-menu=no"])
            .args(["--demuxer-max-bytes=16MiB", "--demuxer-max-back-bytes=4MiB"])
            // La siguiente de su cola interna (`append`) se abre antes de acabar la que suena: así
            // empalman sin hueco.
            .arg("--prefetch-playlist=yes")
            .arg(format!("--audio-device={}", crate::salidas::efectiva()))
            // Si la salida desaparece, la canción sigue (en silencio) hasta que `Player` ponga otra; sin
            // esto mpv la da por fallida y se pierde el punto.
            .arg("--audio-fallback-to-null=yes")
            .arg("--ytdl-format=bestaudio/best")
            // Si YouTube rechaza una URL directa, yt-dlp no la arregla y son dos segundos perdidos: la
            // app pide otra (`Event::Failed`).
            .arg("--script-opts-append=ytdl_hook-exclude=googlevideo.com/")
            .arg(format!("--input-ipc-server={}", socket_path.display()))
            .env("PATH", &path)
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null());
        if let Some(certificates) = system_certificates() {
            command.arg(format!("--tls-ca-file={certificates}"));
        }
        // Plan B cuando no hay URL resuelta: el gancho de yt-dlp de mpv, con las mismas
        // opciones que usa `resolver`.
        for option in crate::resolver::ytdlp_options(&path) {
            command.arg(format!("--ytdl-raw-options-append={}", option.trim_start_matches("--").replacen(' ', "=", 1)));
        }
        // Las cookies van en una copia: yt-dlp reescribe el archivo al terminar.
        if let Some(copy) = crate::account::cookies_copy("mpv") {
            command.arg(format!("--ytdl-raw-options-append=cookies={}", copy.display()));
        }
        // Para pruebas automáticas: reproduce sin enviar sonido a los altavoces.
        let silent = env::var_os("MUSICPLAYER_SILENT").is_some();
        if silent {
            command.arg("--ao=null");
        }
        let speed = pace().0;
        if speed != 1.0 {
            command.arg(format!("--speed={speed}"));
        }
        let mut child = command.spawn()?;

        let socket = match connect(&socket_path, Duration::from_secs(5)) {
            Ok(socket) => socket,
            Err(error) => {
                // Si mpv se cerró solo, su código dice más que «no hay tubería»: en Windows, 0xc0000135 es
                // que le falta una DLL.
                let salida = child.try_wait().ok().flatten();
                let _ = child.kill();
                return Err(salida.map_or(error, |salida| io::Error::other(format!("mpv se cerró al arrancar ({salida})"))));
            }
        };
        let reader = clone_socket(&socket)?;
        thread::spawn(move || read_events(reader, on_event));

        let mut mpv = Self { child, socket, socket_path };
        for (id, property) in [(1, "time-pos"), (2, "duration"), (3, "pause"), (4, "audio-codec-name"), (5, "audio-bitrate")] {
            mpv.command(json!(["observe_property", id, property]))?;
        }
        mpv.command(json!(["observe_property", OUTPUTS_ID, "audio-device-list"]))?;
        if !silent {
            mpv.command(json!(["observe_property", OUTPUTS_ID + 1, "current-ao"]))?;
        }
        // Los errores de mpv y de yt-dlp salen por stderr para poder diagnosticarlos.
        mpv.command(json!(["request_log_messages", "error"]))?;
        Ok(mpv)
    }

    fn command(&mut self, args: Value) -> io::Result<()> {
        let mut line = json!({ "command": args }).to_string();
        line.push('\n');
        self.socket.write_all(line.as_bytes())
    }

    /// Indica si el proceso mpv sigue vivo.
    pub fn alive(&mut self) -> bool {
        matches!(self.child.try_wait(), Ok(None))
    }

    /// Carga una URL y la hace sonar desde `start` segundos: la de audio ya resuelta, tal cual la
    /// dejó `resolver` (con `lavf://` delante si debe leerla ffmpeg), o la de la página (la resuelve
    /// el gancho de yt-dlp de mpv: lento). `chain`: los efectos de esta pista (`effects`).
    pub fn load(&mut self, url: &str, start: f64, chain: &str) -> io::Result<()> {
        self.command(loadfile(url, "replace", start, chain))?;
        self.set_pause(false)
    }

    /// Abre `url` en `start` y la deja en pausa; `Event::Started` dice cuándo está lista para sonar.
    pub fn load_paused(&mut self, url: &str, start: f64, chain: &str) -> io::Result<()> {
        self.set_pause(true)?;
        self.command(loadfile(url, "replace", start, chain))
    }

    /// Deja `url` lista para sonar en cuanto acabe la que suena, sin hueco. Al empalmar, mpv avisa
    /// con `Event::Ended` de la que acaba y `Event::Started` de esta.
    pub fn append(&mut self, url: &str, chain: &str) -> io::Result<()> {
        self.command(loadfile(url, "append", 0.0, chain))
    }

    /// Quita lo que `append` dejó esperando; la que suena sigue.
    pub fn forget_next(&mut self) -> io::Result<()> {
        self.command(json!(["playlist-clear"]))
    }

    /// Velocidad de reproducción, con el tono de siempre (mpv lo corrige). Sigue puesta al cargar otra pista.
    pub fn set_speed(&mut self, speed: f64) -> io::Result<()> {
        self.command(json!(["set_property", "speed", speed]))
    }

    /// Cambia el tono con el filtro ya puesto, sin rehacer la cadena.
    pub fn set_tone(&mut self, tone: i32) -> io::Result<()> {
        self.command(json!(["af-command", "tono", "set-pitch", format!("{:.6}", pitch_scale(tone))]))
    }

    /// Pregunta estas propiedades; cada una contesta con `Event::Answer`.
    pub fn ask(&mut self, properties: &[&str]) -> io::Result<()> {
        for (i, property) in properties.iter().enumerate() {
            let mut line = json!({ "command": ["get_property", property], "request_id": i + 1 }).to_string();
            line.push('\n');
            self.socket.write_all(line.as_bytes())?;
        }
        Ok(())
    }

    /// Silencia o devuelve el sonido sin tocar el volumen.
    pub fn set_mute(&mut self, on: bool) -> io::Result<()> {
        self.command(json!(["set_property", "mute", on]))
    }

    pub fn set_pause(&mut self, paused: bool) -> io::Result<()> {
        self.command(json!(["set_property", "pause", paused]))
    }

    pub fn seek(&mut self, seconds: f64) -> io::Result<()> {
        self.command(json!(["seek", seconds, "absolute"]))
    }

    /// Repite el archivo actual sin fin (sin huecos ni volver a resolver la URL). Es una
    /// opción global de mpv: sigue puesta al cargar otra pista hasta que se quite.
    pub fn set_loop_file(&mut self, on: bool) -> io::Result<()> {
        self.command(json!(["set_property", "loop-file", if on { "inf" } else { "no" }]))
    }

    /// Pone los filtros de audio (`af`): la cadena de `effects_chain` (vacía si no hay efectos)
    /// y, siempre, el medidor de nivel detrás.
    pub fn set_effects(&mut self, chain: &str) -> io::Result<()> {
        self.command(json!(["set_property", "af", full_chain(chain, pace().1)]))
    }

    /// Empieza o deja de mandar el nivel del audio (`Event::Level`). Mientras no se pide, mpv no
    /// escribe nada en el socket por él.
    pub fn watch_level(&mut self, on: bool) -> io::Result<()> {
        if on {
            self.command(json!(["observe_property", LEVEL_ID, "af-metadata/nivel"]))
        } else {
            self.command(json!(["unobserve_property", LEVEL_ID]))
        }
    }

    /// Cambia de salida sin parar la canción (`salidas::efectiva`).
    pub fn set_output(&mut self, id: &str) -> io::Result<()> {
        self.command(json!(["set_property", "audio-device", id]))
    }

    /// Vuelve a abrir la salida: si mpv se quedó sin ninguna, no lo intenta por su cuenta.
    pub fn reload_output(&mut self) -> io::Result<()> {
        self.command(json!(["ao-reload"]))
    }

    /// Volumen de 0 a 100.
    pub fn set_volume(&mut self, volume: f64) -> io::Result<()> {
        self.command(json!(["set_property", "volume", volume]))
    }
}

impl Drop for Mpv {
    fn drop(&mut self) {
        let _ = self.child.kill();
        let _ = self.child.wait();
        remove_socket(&self.socket_path);
    }
}

/// Orden `loadfile` con las opciones de esta pista. Los filtros van por pista y no como opción
/// global: así la ganancia de cada una cambia justo en el empalme. Con nombres y no por posición,
/// que cambió de una versión de mpv a otra.
fn loadfile(url: &str, flags: &str, start: f64, chain: &str) -> Value {
    let mut options = json!({ "af": full_chain(chain, pace().1) });
    if start > 0.0 {
        options["start"] = json!(format!("{start:.2}"));
    }
    json!({ "name": "loadfile", "url": url, "flags": flags, "options": options })
}

/// Certificados con los que mpv comprueba las conexiones. El mpv oficial que lleva la app de macOS no
/// trae ninguno y su ffmpeg los exige: sin esto no abre nada con `lavf://`, que es todo lo de yt-dlp
/// (Premium). El de Homebrew y los de Linux y Windows ya encuentran los suyos.
fn system_certificates() -> Option<&'static str> {
    const MACOS: &str = "/etc/ssl/cert.pem";
    (cfg!(target_os = "macos") && Path::new(MACOS).is_file()).then_some(MACOS)
}

/// Dónde escucha mpv. Los sockets Unix admiten rutas de ~104 bytes: con una carpeta temporal
/// larga se usa /tmp. En Windows es una tubería con nombre, que no deja nada en disco.
fn socket_path() -> PathBuf {
    // Uno por motor: en un fundido hay dos a la vez.
    static NUMBER: std::sync::atomic::AtomicU32 = std::sync::atomic::AtomicU32::new(0);
    let number = NUMBER.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
    let name = format!("musicplayer-mpv-{}-{number}", std::process::id());
    if cfg!(windows) {
        return PathBuf::from(format!(r"\\.\pipe\{name}"));
    }
    let name = format!("{name}.sock");
    let socket_path = env::temp_dir().join(&name);
    if socket_path.as_os_str().len() > 100 {
        return PathBuf::from("/tmp").join(&name);
    }
    socket_path
}

fn remove_socket(path: &Path) {
    if cfg!(unix) {
        let _ = std::fs::remove_file(path);
    }
}

#[cfg(unix)]
fn open_socket(path: &Path) -> io::Result<Ipc> {
    Ipc::connect(path)
}

#[cfg(windows)]
fn open_socket(path: &Path) -> io::Result<Ipc> {
    Ipc::open(path)
}

#[cfg(unix)]
fn clone_socket(socket: &Ipc) -> io::Result<Ipc> {
    socket.try_clone()
}

#[cfg(windows)]
fn clone_socket(socket: &Ipc) -> io::Result<Ipc> {
    Ok(socket.clone())
}

/// mpv crea el socket poco después de arrancar; se reintenta hasta `timeout`.
fn connect(path: &Path, timeout: Duration) -> io::Result<Ipc> {
    let deadline = Instant::now() + timeout;
    loop {
        match open_socket(path) {
            Ok(socket) => return Ok(socket),
            Err(error) if Instant::now() >= deadline => return Err(error),
            Err(_) => thread::sleep(Duration::from_millis(50)),
        }
    }
}

/// Un mensaje de mpv con solo los campos que se miran. Los nombres se toman prestados de la
/// línea leída (nunca llevan escapes): mpv manda la posición muchas veces por segundo y así cada
/// mensaje no crea un árbol JSON con sus claves. El texto de los avisos sí puede llevarlos.
#[derive(serde::Deserialize)]
struct Message<'a> {
    #[serde(default)]
    event: Option<&'a str>,
    #[serde(default)]
    name: Option<&'a str>,
    #[serde(default)]
    data: Value,
    #[serde(default)]
    reason: Option<&'a str>,
    #[serde(default)]
    prefix: Option<&'a str>,
    #[serde(default)]
    text: Option<String>,
    /// La de `Mpv::ask`; las demás órdenes no llevan (mpv contesta 0).
    #[serde(default)]
    request_id: Option<u64>,
}

fn read_events(socket: Ipc, on_event: impl Fn(Event)) {
    let mut last_position = f64::MIN;
    let mut last_bitrate = f64::MIN;
    let mut reader = BufReader::new(socket);
    // Una sola línea que se reutiliza para cada mensaje.
    let mut line = String::new();
    loop {
        line.clear();
        match reader.read_line(&mut line) {
            Ok(0) | Err(_) => {
                on_event(Event::Exited);
                break;
            }
            Ok(_) => {}
        }
        let Ok(message) = serde_json::from_str::<Message>(&line) else { continue };
        match message.event {
            None => {
                if let Some(which) = message.request_id.filter(|id| *id > 0) {
                    on_event(Event::Answer(which as usize - 1, message.data));
                }
            }
            Some("property-change") => {
                let data = &message.data;
                match message.name {
                    Some("time-pos") => {
                        // mpv informa muchas veces por segundo; a la interfaz le bastan diez.
                        if let Some(position) = data.as_f64() {
                            if (position - last_position).abs() >= 0.1 {
                                last_position = position;
                                on_event(Event::Position(position));
                            }
                        }
                    }
                    Some("duration") => {
                        if let Some(duration) = data.as_f64() {
                            on_event(Event::Duration(duration));
                        }
                    }
                    Some("pause") => {
                        if let Some(paused) = data.as_bool() {
                            on_event(Event::Paused(paused));
                        }
                    }
                    Some("audio-codec-name") => {
                        if let Some(codec) = data.as_str() {
                            on_event(Event::Codec(codec.to_owned()));
                        }
                    }
                    Some("audio-bitrate") => {
                        // Varía a cada momento (VBR): solo se avisa de cambios apreciables.
                        if let Some(bitrate) = data.as_f64() {
                            let kbps = (bitrate / 1000.0).round();
                            if (kbps - last_bitrate).abs() >= 8.0 {
                                last_bitrate = kbps;
                                on_event(Event::Bitrate(kbps));
                            }
                        }
                    }
                    Some("audio-device-list") => {
                        let text = |device: &Value, key: &str| device.get(key).and_then(Value::as_str).unwrap_or_default().to_owned();
                        if let Some(devices) = data.as_array() {
                            on_event(Event::Outputs(devices.iter().map(|d| (text(d, "name"), text(d, "description"))).collect()));
                        }
                    }
                    Some("current-ao") => {
                        if let Some(driver) = data.as_str() {
                            on_event(Event::Audible(driver != "null"));
                        }
                    }
                    Some("af-metadata/nivel") => {
                        // `{"lavfi.astats.Overall.RMS_level": "-23.6"}`; al parar, null.
                        let db = data
                            .get("lavfi.astats.Overall.RMS_level")
                            .and_then(Value::as_str)
                            .and_then(|db| db.parse::<f64>().ok())
                            .unwrap_or(f64::NEG_INFINITY);
                        on_event(Event::Level(level_from_db(db)));
                    }
                    _ => {}
                }
            }
            Some("log-message") => eprintln!(
                "mpv[{}] {}",
                message.prefix.unwrap_or_default(),
                message.text.as_deref().unwrap_or_default().trim_end()
            ),
            Some("playback-restart") => on_event(Event::Started),
            Some("end-file") => match message.reason {
                Some("eof") => on_event(Event::Ended),
                Some("error") => on_event(Event::Failed),
                // "stop" y "redirect" ocurren al cambiar de pista o al resolver la URL.
                _ => {}
            },
            _ => {}
        }
    }
}

#[cfg(test)]
mod tests {
    use super::{level_from_db, loadfile, normal_gain, profile_for, with_meter, Message, Profile};

    fn effects_chain(gains: &[f64], boost: f64, normal_db: f64) -> String {
        super::effects_chain(&Profile { gains: gains.to_vec(), boost, ..Default::default() }, normal_db, 0)
    }

    #[test]
    fn la_correccion_baja_antes_de_las_bandas() {
        let auriculares = r#"{"modelo":"X","previo":-5.8}"#;
        let perfil = Profile::new("si", "-4.3,0,6", "", auriculares);
        assert_eq!(
            super::effects_chain(&perfil, 0.0, 0),
            "lavfi=[volume=volume=-5.8dB,equalizer=f=31:t=o:w=1:g=-4.3,equalizer=f=125:t=o:w=1:g=6.0,alimiter=limit=0.97:level=disabled]"
        );
        // Con el ecualizador apagado no queda nada de ella; el amplificador es aparte.
        assert_eq!(Profile::new("", "6", "3", auriculares), Profile { gains: vec![], boost: 3.0, ..Default::default() });
        // Una ganancia previa que sube o que no es un número no cuenta.
        assert_eq!(Profile::new("si", "", "", r#"{"previo":9}"#).preamp, 0.0);
        assert_eq!(Profile::new("si", "x,inf,2", "NaN", "roto"), Profile { gains: vec![0.0, 0.0, 2.0], ..Default::default() });
    }

    #[test]
    fn cada_salida_con_el_suyo_o_el_general() {
        let general = Profile::new("si", "1", "", "");
        let suyo = Profile::new("si", "2", "", "");
        let todos = (general.clone(), std::collections::HashMap::from([("coreaudio/B".to_owned(), suyo.clone())]));
        assert_eq!(profile_for(&todos, "coreaudio/B"), &suyo);
        assert_eq!(profile_for(&todos, "auto"), &general);
    }

    #[test]
    fn sin_efectos_no_hay_filtros() {
        assert_eq!(effects_chain(&[], 0.0, 0.0), "");
        assert_eq!(effects_chain(&[0.0; 10], 0.0, 0.0), "");
    }

    #[test]
    fn bandas_y_amplificador() {
        assert_eq!(
            effects_chain(&[6.0, 0.0, -3.0], 4.0, 0.0),
            "lavfi=[equalizer=f=31:t=o:w=1:g=6.0,equalizer=f=125:t=o:w=1:g=-3.0,volume=volume=4.0dB,alimiter=limit=0.97:level=disabled]"
        );
    }

    #[test]
    fn solo_recortes_sin_limitador_y_limites() {
        assert_eq!(effects_chain(&[-4.0], 0.0, 0.0), "lavfi=[equalizer=f=31:t=o:w=1:g=-4.0]");
        // El medidor de nivel va siempre, detrás de los efectos o solo.
        assert_eq!(level_from_db(-36.0), 0.0);
        assert_eq!(level_from_db(f64::NEG_INFINITY), 0.0);
        assert!((level_from_db(-21.0) - 0.5).abs() < 1e-9);
        assert_eq!(level_from_db(0.0), 1.0);
        assert!(with_meter("").starts_with("@nivel:lavfi=[astats"));
        assert!(with_meter("lavfi=[x]").starts_with("lavfi=[x],@nivel:"));
        assert!(effects_chain(&[40.0], 99.0, 0.0).contains("g=12.0"));
        assert!(effects_chain(&[40.0], 99.0, 0.0).contains("volume=12.0dB"));
    }

    #[test]
    fn normaliza_bajando_lo_fuerte_y_subiendo_poco_lo_flojo() {
        // `normal_gain` no toca nada sin dato; el resto depende de la opción, activada por defecto.
        assert_eq!(normal_gain(None), 0.0);
        assert_eq!(normal_gain(Some(f64::NAN)), 0.0);
        assert_eq!(normal_gain(Some(8.07)), -8.07);
        assert_eq!(normal_gain(Some(-3.0)), 3.0);
        assert_eq!(normal_gain(Some(-15.0)), 6.0);
        // Solo bajar no necesita limitador; subir, sí. Se suma al amplificador en un solo filtro.
        assert_eq!(effects_chain(&[], 0.0, -8.07), "lavfi=[volume=volume=-8.1dB]");
        assert_eq!(effects_chain(&[], 0.0, 3.0), "lavfi=[volume=volume=3.0dB,alimiter=limit=0.97:level=disabled]");
        assert_eq!(effects_chain(&[], 4.0, -4.0), "");
    }

    #[test]
    fn a_velocidad_y_tono_normales_la_cadena_es_la_de_siempre() {
        // Letra por letra lo que recibe mpv sin velocidad ni tono, con y sin efectos.
        let con_todo = effects_chain(&[6.0, 0.0, -3.0], 4.0, -1.5);
        assert_eq!(super::pace(), (1.0, 0));
        for (cadena, af) in [
            (String::new(), "@nivel:lavfi=[astats=metadata=1:reset=4:measure_perchannel=none:measure_overall=RMS_level]"),
            (con_todo, "lavfi=[equalizer=f=31:t=o:w=1:g=6.0,equalizer=f=125:t=o:w=1:g=-3.0,volume=volume=2.5dB,alimiter=limit=0.97:level=disabled],@nivel:lavfi=[astats=metadata=1:reset=4:measure_perchannel=none:measure_overall=RMS_level]"),
        ] {
            let orden = loadfile("u", "replace", 0.0, &cadena);
            assert_eq!(orden, serde_json::json!({ "name": "loadfile", "url": "u", "flags": "replace", "options": { "af": af } }));
            assert_eq!(super::full_chain(&cadena, 0), af);
        }
        // Con tono, su filtro el último y las bandas corridas: una octava arriba, la de 1000 Hz se corrige en 500.
        assert!(super::full_chain("lavfi=[x]", -6).starts_with("lavfi=[x],@nivel:"));
        assert!(super::full_chain("", 6).ends_with(",@tono:rubberband=pitch-scale=1.414214"));
        let perfil = Profile { gains: vec![0.0, 0.0, 0.0, 0.0, 0.0, 3.0], ..Default::default() };
        assert!(super::effects_chain(&perfil, 0.0, 12).contains("equalizer=f=500:"));
    }

    #[test]
    fn el_fundido_mantiene_la_potencia() {
        assert_eq!(super::crossfade_volumes(80.0, 0.0), (0.0, 80.0));
        let (entra, sale) = super::crossfade_volumes(80.0, 1.0);
        assert!((entra - 80.0).abs() < 1e-9 && sale < 0.01);
        // mpv eleva el volumen al cubo: la suma de los cuadrados de esa amplitud es constante.
        for done in [0.1, 0.5, 0.8] {
            let (entra, sale) = super::crossfade_volumes(1.0, done);
            assert!((entra.powi(3).powi(2) + sale.powi(3).powi(2) - 1.0).abs() < 1e-9);
        }
    }

    #[test]
    fn el_relevo_mantiene_la_amplitud() {
        assert_eq!(super::relay_volumes(80.0, 0.0), (0.0, 80.0));
        assert_eq!(super::relay_volumes(80.0, 1.0), (80.0, 0.0));
        for done in [0.1, 0.5, 0.8] {
            let (entra, sale) = super::relay_volumes(1.0, done);
            assert!((entra.powi(3) + sale.powi(3) - 1.0).abs() < 1e-9);
        }
    }

    #[test]
    fn cada_pista_lleva_sus_filtros_y_su_inicio() {
        let desde = loadfile("u", "replace", 61.5, "lavfi=[x]");
        assert_eq!((desde["name"].as_str(), desde["flags"].as_str()), (Some("loadfile"), Some("replace")));
        assert_eq!(desde["options"]["start"], "61.50");
        assert!(desde["options"]["af"].as_str().unwrap().starts_with("lavfi=[x],@nivel:"));
        assert!(loadfile("u", "append", 0.0, "")["options"].get("start").is_none());
    }

    #[test]
    fn lee_los_mensajes_de_mpv() {
        let position: Message = serde_json::from_str(r#"{"event":"property-change","id":1,"name":"time-pos","data":12.5}"#).unwrap();
        assert_eq!((position.event, position.name, position.data.as_f64()), (Some("property-change"), Some("time-pos"), Some(12.5)));
        // El texto de un aviso lleva escapes (el salto de línea final).
        let log: Message = serde_json::from_str(r#"{"event":"log-message","prefix":"ffmpeg","level":"error","text":"fallo \"x\"\n"}"#).unwrap();
        assert_eq!(log.text.as_deref(), Some("fallo \"x\"\n"));
        let end: Message = serde_json::from_str(r#"{"event":"end-file","reason":"eof","playlist_entry_id":1}"#).unwrap();
        assert_eq!(end.reason, Some("eof"));
        // Las respuestas a las órdenes no tienen evento.
        let reply: Message = serde_json::from_str(r#"{"request_id":0,"error":"success"}"#).unwrap();
        assert!(reply.event.is_none() && reply.data.is_null());
    }
}
