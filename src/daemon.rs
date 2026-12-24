//! yt-dlp residente (`ytdlp_daemon.py`): resuelve sin pagar el arranque de Python y
//! reutilizando el código del reproductor de YouTube ya descargado.
//!
//! Se lanza con el mismo intérprete que usa el `yt-dlp` instalado (su línea `#!`; en Windows,
//! el Python embebido del instalador; en la app de macOS para distribuir, el Python que lleva
//! dentro). Si no lo hay (binario autónomo), `resolve` devuelve
//! `None` y el resolver usa un proceso por petición. El servidor se cierra solo tras un minuto sin uso y se puede
//! desactivar en Opciones (ocupa ~120 MB mientras vive).

use std::{
    collections::HashMap,
    io::{BufRead, BufReader, Write},
    path::PathBuf,
    process::{Child, ChildStdin, Stdio},
    sync::{
        atomic::{AtomicBool, Ordering},
        mpsc, Arc, LazyLock, Mutex,
    },
    thread,
    time::Duration,
};

use serde_json::{json, Value};

use crate::audio::{search_path, which};

const SCRIPT: &str = include_str!("ytdlp_daemon.py");
/// Más que esto y se da por perdida la petición (el resolver probará otra vía).
const TIMEOUT: Duration = Duration::from_secs(45);

type Reply = Result<String, String>;

struct Daemon {
    child: Child,
    stdin: ChildStdin,
    alive: Arc<AtomicBool>,
}

/// Opciones › Disposición › «yt-dlp residente».
static ENABLED: AtomicBool = AtomicBool::new(true);

pub fn set_enabled(enabled: bool) {
    ENABLED.store(enabled, Ordering::SeqCst);
    if !enabled {
        shutdown();
    }
}

static DAEMON: LazyLock<Mutex<Option<Daemon>>> = LazyLock::new(Default::default);
static WAITERS: LazyLock<Mutex<HashMap<String, Vec<mpsc::Sender<Reply>>>>> = LazyLock::new(Default::default);

/// Lo que el residente recuerda de una canción a otra (`remember`, en `ytdlp_daemon.py`), para dárselo al
/// siguiente: se cierra tras un minuto sin uso y volver a bajarlo es 1,6 s. Lleva datos de la sesión:
/// solo en memoria, y se olvida con ella (`shutdown`).
static RECORDADO: LazyLock<Mutex<HashMap<String, Value>>> = LazyLock::new(Default::default);

/// En Windows, el `yt-dlp.exe` lleva Python encerrado: el instalador añade un Python embebido
/// en `python\` con el yt-dlp en script (`yt-dlp.zip`, en su `._pth`). Se busca en las carpetas
/// de `search_path` (la del programa y la de la app instalada, que sirve a `cargo build`).
#[cfg(windows)]
pub fn interpreter(path: &str) -> Option<Vec<String>> {
    std::env::split_paths(path)
        .map(|dir| dir.join("python"))
        .find(|dir| dir.join("python.exe").is_file() && dir.join("yt-dlp.zip").is_file())
        .map(|dir| vec![dir.join("python.exe").to_string_lossy().into_owned()])
}

/// Intérprete de Python del yt-dlp instalado, leído de su línea `#!`. En la app de macOS para
/// distribuir, su propio Python (con yt-dlp instalado dentro); `-B` para que no escriba `.pyc`
/// dentro de la app firmada (ya los trae compilados).
#[cfg(not(windows))]
pub fn interpreter(path: &str) -> Option<Vec<String>> {
    if let Some(python) = crate::audio::bundled_python() {
        return Some(vec![python.to_string_lossy().into_owned(), "-B".to_owned()]);
    }
    let script = std::fs::canonicalize(which("yt-dlp", path)?).ok()?;
    let head = std::fs::read(&script).ok()?;
    let first = head.split(|&byte| byte == b'\n').next()?;
    let line = std::str::from_utf8(first).ok()?.strip_prefix("#!")?.trim();
    let parts: Vec<String> = line.split_whitespace().map(str::to_owned).collect();
    let program = parts.first()?;
    (program.contains("python") || parts.iter().any(|part| part.contains("python"))).then_some(parts)
}

fn options(path: &str) -> Value {
    let mut options = json!({
        "quiet": true,
        "no_warnings": true,
        "noplaylist": true,
        "format": "bestaudio/best",
    });
    // Los mismos clientes que `resolver::ytdlp_options` (ver allí el porqué).
    let clients = crate::resolver::ytdlp_clients();
    let list: Vec<&str> = clients.split(',').collect();
    options["extractor_args"] = json!({ "youtube": { "player_client": list } });
    if crate::account::cookies_file().is_some() {
        options["extractor_args"]["youtube"]["player_skip"] = json!([crate::resolver::SESSION_SKIP]);
    }
    if which("deno", path).is_none() && which("node", path).is_some() {
        options["js_runtimes"] = json!({ "node": {} });
    }
    if let Some(cookies) = crate::account::cookies_copy("daemon") {
        options["cookiefile"] = json!(cookies.display().to_string());
    }
    options
}

fn spawn() -> Option<Daemon> {
    let path = search_path();
    // El yt-dlp que actualiza la app es un paquete: el guion lo pone delante del instalado.
    let own = crate::ytdlp::residente();
    let mut command_line = match &own {
        Some((python, _)) => python.clone(),
        None => interpreter(&path)?,
    };
    let program = command_line.remove(0);
    let mut child = crate::audio::command(program)
        .args(command_line)
        .arg("-I")
        .arg("-c")
        .arg(SCRIPT)
        .arg(options(&path).to_string())
        .args(own.map(|(_, package)| package))
        .env("PATH", &path)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()
        .ok()?;
    let mut stdin = child.stdin.take()?;
    let mut lines = BufReader::new(child.stdout.take()?).lines();

    // Espera a que yt-dlp esté cargado.
    match lines.next() {
        Some(Ok(line)) if line.contains("\"ready\"") => {}
        _ => {
            let _ = child.kill();
            return None;
        }
    }

    let recordado: Vec<Value> = RECORDADO.lock().map(|datos| datos.values().cloned().collect()).unwrap_or_default();
    if !recordado.is_empty() {
        let _ = stdin.write_all(format!("{}\n", json!({ "recuerda": recordado })).as_bytes());
    }

    let alive = Arc::new(AtomicBool::new(true));
    let flag = alive.clone();
    thread::spawn(move || {
        for line in lines {
            let Ok(line) = line else { break };
            let Ok(mut message) = serde_json::from_str::<Value>(&line) else { continue };
            if let Some(dato) = message.get_mut("recuerda").map(Value::take) {
                if let Ok(mut datos) = RECORDADO.lock() {
                    datos.insert(format!("{}{}", dato[0], dato[1]), dato);
                }
                continue;
            }
            let Some(id) = message["id"].as_str() else { continue };
            let reply = match message["url"].as_str() {
                Some(url) => Ok(url.to_owned()),
                None => Err(format!("yt-dlp: {}", message["error"].as_str().unwrap_or("error desconocido"))),
            };
            let waiting = WAITERS.lock().ok().and_then(|mut waiters| waiters.remove(id)).unwrap_or_default();
            for sender in waiting {
                let _ = sender.send(reply.clone());
            }
        }
        // Se cerró (inactividad o fallo): quien esperaba recibe error y usará otra vía.
        flag.store(false, Ordering::SeqCst);
        if let Ok(mut waiters) = WAITERS.lock() {
            for (_, senders) in waiters.drain() {
                for sender in senders {
                    let _ = sender.send(Err("el servidor de yt-dlp se cerró".to_owned()));
                }
            }
        }
    });

    Some(Daemon { child, stdin, alive })
}

/// Resuelve `video_id` con el servidor residente. `None` si no se puede usar (y entonces
/// conviene un proceso de yt-dlp normal).
pub fn resolve(video_id: &str) -> Option<Reply> {
    if !ENABLED.load(Ordering::SeqCst) {
        return None;
    }
    let (sender, receiver) = mpsc::channel();
    {
        let mut daemon = DAEMON.lock().ok()?;
        if !daemon.as_ref().is_some_and(|d| d.alive.load(Ordering::SeqCst)) {
            if let Some(mut old) = daemon.take() {
                let _ = old.child.kill();
                let _ = old.child.wait();
            }
            *daemon = Some(spawn()?);
        }
        WAITERS.lock().ok()?.entry(video_id.to_owned()).or_default().push(sender);
        let line = format!("{}\n", json!({ "id": video_id }));
        if daemon.as_mut()?.stdin.write_all(line.as_bytes()).is_err() {
            daemon.take();
            return None;
        }
    }
    match receiver.recv_timeout(TIMEOUT) {
        Ok(Err(error)) if error.contains("se cerró") => None,
        Ok(reply) => Some(reply),
        Err(_) => None,
    }
}

/// Cierra el servidor (al cambiar de sesión sus cookies dejan de valer).
pub fn shutdown() {
    if let Ok(mut datos) = RECORDADO.lock() {
        datos.clear();
    }
    if let Ok(mut daemon) = DAEMON.lock() {
        if let Some(mut old) = daemon.take() {
            let _ = old.child.kill();
            let _ = old.child.wait();
        }
    }
}

/// Ruta del intérprete detectado, para diagnósticos (`--probe daemon`).
#[allow(dead_code)]
pub fn interpreter_path() -> Option<PathBuf> {
    crate::ytdlp::residente().map(|(python, _)| python).or_else(|| interpreter(&search_path())).map(|parts| PathBuf::from(&parts[0]))
}
