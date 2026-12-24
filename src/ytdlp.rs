//! yt-dlp puesto al día por la propia app (ADR-36): el botón «Actualizar» de Opciones baja el
//! oficial de GitHub, sin pasar por Homebrew, pacman ni el instalador y sin permisos de
//! administrador.
//!
//! Vive en `<datos>/musicplayer/ytdlp/<versión>/` y `estado.json` dice cuál vale. Si ya hay un Python
//! con yt-dlp (el de Homebrew, el de la app de macOS o el embebido de Windows), se baja el paquete
//! que corre con él (3 MB), que sirve también al residente (`daemon.rs`); si no, el ejecutable
//! autónomo (~40 MB). `audio::search_path` lo pone delante del instalado mientras no sea más viejo:
//! si actualizas el del sistema y lo adelanta, gana el del sistema.

use std::{
    fs,
    path::{Path, PathBuf},
    sync::{
        atomic::{AtomicBool, Ordering},
        LazyLock, Mutex,
    },
    thread,
    time::{Duration, UNIX_EPOCH},
};

use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};

use crate::{
    audio::{base_path, command, which},
    i18n,
};

const ULTIMA: &str = "https://api.github.com/repos/yt-dlp/yt-dlp/releases/latest";
/// El mayor de los oficiales ronda los 60 MB.
const TOPE: u64 = 120 * 1024 * 1024;
/// El paquete de yt-dlp que corre con un Python ya instalado.
const PAQUETE: &str = "yt-dlp.zip";

/// Lo guardado en `estado.json`.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
struct Estado {
    version: String,
    /// Python con el que corre el paquete, y sus argumentos; vacío con el ejecutable autónomo.
    python: Vec<String>,
    /// El yt-dlp del sistema con el que se comparó: ruta, fecha del archivo y versión.
    sistema: Option<Sistema>,
}

#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
struct Sistema {
    ruta: PathBuf,
    fecha: u64,
    version: String,
}

static ESTADO: LazyLock<Mutex<Estado>> = LazyLock::new(|| {
    let leido = carpeta().and_then(|dir| fs::read_to_string(dir.join("estado.json")).ok());
    Mutex::new(leido.and_then(|texto| serde_json::from_str(&texto).ok()).unwrap_or_default())
});

fn carpeta() -> Option<PathBuf> {
    dirs::data_dir().map(|dir| dir.join("musicplayer").join("ytdlp"))
}

/// Nombre del ejecutable en este sistema.
fn ejecutable() -> &'static str {
    if cfg!(windows) { "yt-dlp.exe" } else { "yt-dlp" }
}

/// «2026.12.12» (o con más partes, las compilaciones de prueba) en números comparables.
fn partes(version: &str) -> Vec<u32> {
    version.trim().split('.').map_while(|parte| parte.parse().ok()).collect()
}

/// Una versión publicada va en el nombre de una carpeta: solo números y puntos.
fn valida(version: &str) -> bool {
    partes(version).len() >= 3 && version.bytes().all(|b| b.is_ascii_digit() || b == b'.')
}

/// El yt-dlp instalado en el sistema, sin preguntarle la versión (eso lanza Python).
fn del_sistema() -> Option<Sistema> {
    let ruta = fs::canonicalize(which("yt-dlp", &base_path())?).ok()?;
    let fecha = fs::metadata(&ruta).ok()?.modified().ok()?.duration_since(UNIX_EPOCH).ok()?.as_secs();
    Some(Sistema { ruta, fecha, version: String::new() })
}

/// Versión que dice `programa`. Lanza un proceso: desde un hilo.
fn version_de(programa: &Path) -> Option<String> {
    let salida = command(programa).arg("--version").env("PATH", base_path()).output().ok()?;
    let texto = String::from_utf8_lossy(&salida.stdout).lines().next()?.trim().to_owned();
    (salida.status.success() && !partes(&texto).is_empty()).then_some(texto)
}

/// Carpeta del yt-dlp de la app, si lo hay y vale más que el instalado. La mira `search_path`, a
/// veces desde el hilo de Qt: no lanza ningún proceso. Si el instalado ha cambiado desde la última
/// comparación, se usa ese y se compara en segundo plano.
pub fn activa() -> Option<PathBuf> {
    let estado = ESTADO.lock().ok()?.clone();
    if !valida(&estado.version) {
        return None;
    }
    let dir = carpeta()?.join(&estado.version);
    let entera = dir.join(ejecutable()).is_file() && estado.python.first().is_none_or(|python| Path::new(python).is_file());
    let ahora = del_sistema();
    let mismo = match (&ahora, &estado.sistema) {
        (None, _) => return entera.then_some(dir),
        (Some(ahora), Some(antes)) => ahora.ruta == antes.ruta && ahora.fecha == antes.fecha,
        (Some(_), None) => false,
    };
    if !mismo || !entera {
        compara();
        return None;
    }
    let sistema = estado.sistema.map(|sistema| partes(&sistema.version)).unwrap_or_default();
    (partes(&estado.version) >= sistema).then_some(dir)
}

/// Apunta la versión del yt-dlp instalado y el Python que hay ahora (al actualizarlo, Homebrew borra
/// el anterior). Una vez por ejecución: si no se arregla así, no se arregla repitiendo.
fn compara() {
    static HECHO: AtomicBool = AtomicBool::new(false);
    if HECHO.swap(true, Ordering::SeqCst) {
        return;
    }
    thread::spawn(|| {
        let Some(mut sistema) = del_sistema() else { return };
        sistema.version = version_de(&sistema.ruta).unwrap_or_default();
        let Ok(mut estado) = ESTADO.lock() else { return };
        if !estado.python.is_empty() {
            let python = crate::daemon::interpreter(&base_path()).unwrap_or_default();
            if let Some(dir) = carpeta().map(|dir| dir.join(&estado.version)) {
                if !python.is_empty() && lanzador(&dir, &python).is_ok() {
                    estado.python = python;
                }
            }
        }
        estado.sistema = Some(sistema);
        guarda(&estado);
    });
}

fn guarda(estado: &Estado) {
    let Some(path) = carpeta().map(|dir| dir.join("estado.json")) else { return };
    let texto = serde_json::to_string_pretty(estado).unwrap_or_default();
    if let Err(error) = crate::settings::write_atomic(&path, &texto) {
        eprintln!("yt-dlp: guardar en {}: {error}", path.display());
    }
}

/// Python y paquete para el residente (`daemon.rs`), si manda el yt-dlp de la app y corre con Python.
pub fn residente() -> Option<(Vec<String>, PathBuf)> {
    let paquete = activa()?.join(PAQUETE);
    let python = ESTADO.lock().ok()?.python.clone();
    (!python.is_empty() && paquete.is_file()).then_some((python, paquete))
}

/// En macOS y Linux, el `yt-dlp` que lanza el paquete con ese Python (lo buscan en el `PATH` mpv y el
/// resolutor). En Windows ese papel lo hace el `.exe` oficial.
#[cfg(unix)]
fn lanzador(dir: &Path, python: &[String]) -> std::io::Result<()> {
    use std::os::unix::fs::PermissionsExt;
    let entre_comillas = |texto: &str| format!("'{}'", texto.replace('\'', r"'\''"));
    let mut orden: Vec<String> = python.iter().map(|parte| entre_comillas(parte)).collect();
    orden.push(entre_comillas(&dir.join(PAQUETE).to_string_lossy()));
    let path = dir.join(ejecutable());
    fs::write(&path, format!("#!/bin/sh\nexec {} \"$@\"\n", orden.join(" ")))?;
    fs::set_permissions(&path, fs::Permissions::from_mode(0o755))
}

#[cfg(not(unix))]
fn lanzador(_dir: &Path, _python: &[String]) -> std::io::Result<()> {
    Ok(())
}

/// Archivos de la publicación que hacen falta aquí: `(nombre en GitHub, nombre local)`.
fn archivos(sistema: &str, arquitectura: &str, con_python: bool) -> Result<Vec<(&'static str, &'static str)>, String> {
    const ZIP: (&str, &str) = ("yt-dlp", PAQUETE);
    match (sistema, arquitectura, con_python) {
        ("windows", "aarch64", true) => Ok(vec![("yt-dlp_arm64.exe", "yt-dlp.exe"), ZIP]),
        ("windows", "aarch64", false) => Ok(vec![("yt-dlp_arm64.exe", "yt-dlp.exe")]),
        ("windows", _, true) => Ok(vec![("yt-dlp.exe", "yt-dlp.exe"), ZIP]),
        ("windows", _, false) => Ok(vec![("yt-dlp.exe", "yt-dlp.exe")]),
        (_, _, true) => Ok(vec![ZIP]),
        ("macos", _, false) => Ok(vec![("yt-dlp_macos", "yt-dlp")]),
        ("linux", "x86_64", false) => Ok(vec![("yt-dlp_linux", "yt-dlp")]),
        ("linux", "aarch64", false) => Ok(vec![("yt-dlp_linux_aarch64", "yt-dlp")]),
        _ => Err(i18n::t("No hay un yt-dlp oficial para este equipo.")),
    }
}

/// Suma SHA-256 de `nombre` en un `SHA2-256SUMS` («suma  nombre» por línea).
fn suma_de<'a>(sumas: &'a str, nombre: &str) -> Option<&'a str> {
    sumas.lines().filter_map(|linea| linea.split_once("  ")).find(|(_, archivo)| archivo.trim() == nombre).map(|(suma, _)| suma.trim())
}

fn pide(url: &str) -> Result<Vec<u8>, String> {
    let mut respuesta = crate::ytm::http()
        .get(url)
        .header("User-Agent", concat!("musicplayer/", env!("CARGO_PKG_VERSION")))
        .config()
        .timeout_global(Some(Duration::from_secs(180)))
        .build()
        .call()
        .map_err(|error| format!("{url}: {error}"))?;
    respuesta.body_mut().with_config().limit(TOPE).read_to_vec().map_err(|error| format!("{url}: {error}"))
}

/// Versión que se está usando y si es la de la app; vacía si no hay ninguna.
pub fn en_uso() -> (String, bool) {
    if activa().is_some() {
        return (ESTADO.lock().map(|estado| estado.version.clone()).unwrap_or_default(), true);
    }
    (del_sistema().and_then(|sistema| version_de(&sistema.ruta)).unwrap_or_default(), false)
}

/// Baja el último yt-dlp si es más nuevo que el que se usa. Devuelve el aviso para el usuario y si
/// ha cambiado algo. Bloquea (red y procesos): desde un hilo.
pub fn actualiza() -> Result<(String, bool), String> {
    let red = |error: String| {
        eprintln!("yt-dlp: {error}");
        i18n::t("No se pudo descargar yt-dlp. Comprueba la conexión.")
    };
    let ultima: serde_json::Value = serde_json::from_slice(&pide(ULTIMA).map_err(red)?).map_err(|error| red(error.to_string()))?;
    let version = ultima["tag_name"].as_str().unwrap_or_default().to_owned();
    if !valida(&version) {
        return Err(red(format!("versión inesperada: «{version}»")));
    }
    let (actual, _) = en_uso();
    if partes(&actual) >= partes(&version) {
        return Ok((i18n::tf("Ya tienes la última versión ({0}).", &[&actual]), false));
    }

    let disco = |error: std::io::Error| {
        eprintln!("yt-dlp: {error}");
        i18n::t("No se pudo guardar yt-dlp en este equipo.")
    };
    let python = crate::daemon::interpreter(&base_path()).unwrap_or_default();
    let base = carpeta().ok_or_else(|| i18n::t("No se pudo guardar yt-dlp en este equipo."))?;
    let dir = base.join(&version);
    // Restos de un intento cortado.
    let _ = fs::remove_dir_all(&dir);
    fs::create_dir_all(&dir).map_err(disco)?;

    // Todo de la misma publicación y con su suma comprobada antes de ejecutar nada.
    let publicada = format!("https://github.com/yt-dlp/yt-dlp/releases/download/{version}");
    let sumas = String::from_utf8_lossy(&pide(&format!("{publicada}/SHA2-256SUMS")).map_err(red)?).into_owned();
    for (nombre, local) in archivos(std::env::consts::OS, std::env::consts::ARCH, !python.is_empty())? {
        let datos = pide(&format!("{publicada}/{nombre}")).map_err(red)?;
        let suma: String = Sha256::digest(&datos).iter().map(|byte| format!("{byte:02x}")).collect();
        if suma_de(&sumas, nombre) != Some(suma.as_str()) {
            eprintln!("yt-dlp: la suma de {nombre} no coincide ({suma})");
            let _ = fs::remove_dir_all(&dir);
            return Err(i18n::t("La descarga de yt-dlp llegó dañada y no se ha instalado."));
        }
        fs::write(dir.join(local), datos).map_err(disco)?;
    }
    if python.is_empty() {
        #[cfg(unix)]
        {
            use std::os::unix::fs::PermissionsExt;
            fs::set_permissions(dir.join(ejecutable()), fs::Permissions::from_mode(0o755)).map_err(disco)?;
        }
    } else {
        lanzador(&dir, &python).map_err(disco)?;
    }

    // Se prueba antes de ponerlo: un Python demasiado viejo, por ejemplo, no puede con él.
    if version_de(&dir.join(ejecutable())).is_none_or(|dicha| partes(&dicha) != partes(&version)) {
        let _ = fs::remove_dir_all(&dir);
        return Err(i18n::t("El yt-dlp nuevo no funciona en este equipo: se queda el que había."));
    }
    let mut sistema = del_sistema();
    if let Some(sistema) = &mut sistema {
        sistema.version = version_de(&sistema.ruta).unwrap_or_default();
    }
    let estado = Estado { version: version.clone(), python, sistema };
    guarda(&estado);
    if let Ok(mut actual) = ESTADO.lock() {
        *actual = estado;
    }
    // El residente sigue con el viejo cargado; el resolutor, con lo que aprendió de sus fallos.
    crate::daemon::shutdown();
    crate::resolver::ytdlp_changed();
    for vieja in fs::read_dir(&base).into_iter().flatten().flatten().map(|entrada| entrada.path()) {
        if vieja.is_dir() && vieja != dir {
            let _ = fs::remove_dir_all(vieja);
        }
    }
    Ok((i18n::tf("yt-dlp actualizado a la versión {0}.", &[&version]), true))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn compara_versiones() {
        assert!(partes("2026.12.12") > partes("2026.10.26"));
        assert!(partes("2026.12.12.232901") > partes("2026.12.12"));
        assert_eq!(partes("2026.12.12\n"), [2026, 12, 12]);
        assert!(partes("no hay").is_empty());
        assert!(valida("2026.12.12"));
        for mala in ["", "2026", "../../x", "2026.12.12/..", "2026.12.12-rc1"] {
            assert!(!valida(mala), "{mala}");
        }
    }

    #[test]
    fn elige_los_archivos_y_su_suma() {
        assert_eq!(archivos("macos", "aarch64", true).unwrap(), [("yt-dlp", PAQUETE)]);
        assert_eq!(archivos("linux", "x86_64", false).unwrap(), [("yt-dlp_linux", "yt-dlp")]);
        assert_eq!(archivos("windows", "x86_64", true).unwrap().len(), 2);
        assert!(archivos("linux", "riscv64", false).is_err());
        let sumas = "aa11  yt-dlp\nbb22  yt-dlp.exe\n";
        assert_eq!(suma_de(sumas, "yt-dlp"), Some("aa11"));
        assert_eq!(suma_de(sumas, "yt-dlp.exe"), Some("bb22"));
        assert_eq!(suma_de(sumas, "yt-dlp_macos"), None);
    }

    #[cfg(unix)]
    #[test]
    fn el_lanzador_aguanta_rutas_con_espacios_y_comillas() {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("target").join(format!("prueba-ytdlp-l'app {}", std::process::id()));
        fs::create_dir_all(&dir).unwrap();
        fs::write(dir.join(PAQUETE), "").unwrap();
        // `echo` hace de Python: devuelve lo que recibiría.
        lanzador(&dir, &["/bin/echo".to_owned(), "-B".to_owned()]).unwrap();
        let salida = std::process::Command::new(dir.join("yt-dlp")).arg("a b").output().unwrap();
        assert_eq!(String::from_utf8_lossy(&salida.stdout).trim(), format!("-B {} a b", dir.join(PAQUETE).display()));
        let _ = fs::remove_dir_all(dir);
    }
}
