//! Actualizar la app desde ella misma (ADR-38): mira la última publicación de GitHub, la baja
//! comprobando su suma SHA-256 y la pone en lugar de esta. Solo instala cuando el usuario lo pide.
//!
//! - **macOS**, la app para distribuir: monta el `.dmg`, comprueba la firma y que la nueva arranca en
//!   este Mac, y cambia una por otra. La anterior se guarda al lado hasta que la nueva lleva un rato
//!   abierta; si algo falla antes, vuelve a su sitio.
//! - **Windows** instalado: lanza el instalador en silencio, que la vuelve a abrir.
//! - Lo demás (el `.zip` portátil, Linux, una copia compilada a mano): enseña la página de descarga.

use std::{
    fs,
    io::{Read, Write},
    path::{Path, PathBuf},
    time::{Duration, SystemTime},
};

use sha2::{Digest, Sha256};

use crate::i18n;

const ULTIMA: &str = "https://api.github.com/repos/Carlos-Requena/music-player/releases/latest";
const DESCARGAS: &str = "https://github.com/Carlos-Requena/music-player/releases/";
/// Cada cuánto se mira sola, como mucho.
const CADA: Duration = Duration::from_secs(20 * 3600);
/// Una publicación ronda los 230 MB.
const TOPE: u64 = 700 * 1024 * 1024;

/// Una versión más nueva que esta.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Nueva {
    pub version: String,
    /// Su página en GitHub.
    pub pagina: String,
    /// El archivo que la app puede instalar por su cuenta aquí, si lo hay.
    pub archivo: Option<Archivo>,
}

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Archivo {
    url: String,
    suma: String,
    bytes: u64,
}

/// Cómo se actualiza esta copia de la app.
#[derive(Clone, Debug, PartialEq)]
enum Medio {
    /// La app de macOS para distribuir, en esta ruta.
    App(PathBuf),
    /// La instalada en Windows con su instalador.
    Instalador,
    Ninguno,
}

/// Depuración: `MUSICPLAYER_DEBUG_RELEASES=http://127.0.0.1:puerto/…` hace de GitHub, solo en este
/// equipo.
fn de_pruebas() -> Option<String> {
    std::env::var("MUSICPLAYER_DEBUG_RELEASES").ok().filter(|url| url.starts_with("http://127.0.0.1:"))
}

/// Analiza una etiqueta semver (`v1.0.0`, `1.2.3-rc1`) a `(mayor, menor, parche)`.
pub fn semver(tag: &str) -> Option<(u32, u32, u32)> {
    let clean = tag.trim().trim_start_matches(['v', 'V']);
    let mut parts = clean.split('-').next()?.split('.');
    let major = parts.next()?.parse().ok()?;
    let minor = parts.next().unwrap_or("0").parse().ok()?;
    let patch = parts.next().unwrap_or("0").parse().ok()?;
    Some((major, minor, patch))
}

fn medio() -> Medio {
    let Ok(exe) = std::env::current_exe() else { return Medio::Ninguno };
    if cfg!(target_os = "macos") {
        // `Reproductor.app/Contents/MacOS/musicplayer`, y solo la que trae sus auxiliares: la que
        // depende de Homebrew se compila a mano.
        let app = exe.ancestors().nth(3).filter(|app| app.extension().is_some_and(|ext| ext == "app"));
        return match app {
            Some(app) if app.join("Contents/Helpers/bin").is_dir() => Medio::App(app.to_path_buf()),
            _ => Medio::Ninguno,
        };
    }
    if cfg!(windows) && exe.with_file_name("unins000.exe").is_file() {
        return Medio::Instalador;
    }
    Medio::Ninguno
}

/// Final del nombre del archivo que sirve aquí.
fn sufijo(medio: &Medio) -> Option<&'static str> {
    match medio {
        Medio::App(_) if cfg!(target_arch = "aarch64") => Some("-macos-arm64.dmg"),
        Medio::Instalador => Some("-instalador.exe"),
        _ => None,
    }
}

/// Lo que una respuesta de GitHub ofrece sobre la versión `actual`: `None` si no hay nada más nuevo.
fn lee(json: &serde_json::Value, actual: &str, sufijo: Option<&str>, origen: &str) -> Option<Nueva> {
    let tag = json["tag_name"].as_str()?;
    if semver(tag)? <= semver(actual)? {
        return None;
    }
    let pagina = json["html_url"].as_str().filter(|url| url.starts_with(DESCARGAS)).unwrap_or(DESCARGAS).to_owned();
    // Sin suma, o de otro sitio, no se instala: queda la página.
    let archivo = sufijo.and_then(|sufijo| {
        json["assets"].as_array()?.iter().find_map(|asset| {
            asset["name"].as_str().filter(|name| name.ends_with(sufijo))?;
            let url = asset["browser_download_url"].as_str().filter(|url| url.starts_with(origen))?;
            let suma = asset["digest"].as_str()?.strip_prefix("sha256:").filter(|suma| suma.len() == 64)?;
            let bytes = asset["size"].as_u64().filter(|bytes| (1..=TOPE).contains(bytes))?;
            Some(Archivo { url: url.to_owned(), suma: suma.to_ascii_lowercase(), bytes })
        })
    });
    Some(Nueva { version: tag.trim_start_matches(['v', 'V']).to_owned(), pagina, archivo })
}

/// Pregunta a GitHub por una versión más nueva. Bloquea: desde un hilo.
pub fn busca() -> Result<Option<Nueva>, String> {
    let pruebas = de_pruebas();
    let mut respuesta = crate::ytm::http()
        .get(pruebas.as_deref().unwrap_or(ULTIMA))
        .header("User-Agent", concat!("musicplayer/", env!("CARGO_PKG_VERSION")))
        .header("Accept", "application/vnd.github+json")
        .config()
        .timeout_global(Some(Duration::from_secs(8)))
        .build()
        .call()
        .map_err(|error| error.to_string())?;
    let json = respuesta.body_mut().read_json::<serde_json::Value>().map_err(|error| error.to_string())?;
    let origen = if pruebas.is_some() { "http://127.0.0.1:" } else { DESCARGAS };
    Ok(lee(&json, env!("CARGO_PKG_VERSION"), sufijo(&medio()), origen))
}

fn carpeta() -> Option<PathBuf> {
    dirs::cache_dir().map(|dir| dir.join("musicplayer").join("actualizacion"))
}

/// Si ya toca mirar otra vez, y apunta que se mira ahora.
pub fn toca() -> bool {
    let Some(marca) = carpeta().map(|dir| dir.join("mirado")) else { return false };
    let hace = fs::metadata(&marca).and_then(|meta| meta.modified()).ok().and_then(|cuando| SystemTime::now().duration_since(cuando).ok());
    if hace.is_some_and(|hace| hace < CADA) {
        return false;
    }
    let _ = marca.parent().map(fs::create_dir_all);
    let _ = fs::write(marca, "");
    true
}

/// Baja `archivo` a `destino` comprobando su tamaño y su suma; `avance` recibe la parte hecha (0–1).
fn baja(archivo: &Archivo, destino: &Path, avance: &dyn Fn(f64)) -> Result<(), String> {
    let red = |error: &dyn std::fmt::Display| {
        eprintln!("actualizar: {error}");
        i18n::t("No se pudo descargar la versión nueva. Comprueba la conexión.")
    };
    let mut respuesta = crate::ytm::http().get(&archivo.url).header("User-Agent", "musicplayer").call().map_err(|e| red(&e))?;
    let mut cuerpo = respuesta.body_mut().with_config().limit(TOPE).reader();
    let mut salida = fs::File::create(destino).map_err(|e| red(&e))?;
    let (mut suma, mut hecho, mut dicho) = (Sha256::new(), 0u64, 0.0);
    let mut trozo = vec![0u8; 256 * 1024];
    loop {
        let leidos = cuerpo.read(&mut trozo).map_err(|e| red(&e))?;
        if leidos == 0 {
            break;
        }
        suma.update(&trozo[..leidos]);
        salida.write_all(&trozo[..leidos]).map_err(|e| red(&e))?;
        hecho += leidos as u64;
        let parte = (hecho as f64 / archivo.bytes as f64).min(1.0);
        if parte - dicho >= 0.01 {
            dicho = parte;
            avance(parte);
        }
    }
    salida.sync_all().map_err(|e| red(&e))?;
    let suma: String = suma.finalize().iter().map(|byte| format!("{byte:02x}")).collect();
    if hecho != archivo.bytes || suma != archivo.suma {
        eprintln!("actualizar: llegaron {hecho} bytes de {} y la suma es {suma}", archivo.bytes);
        let _ = fs::remove_file(destino);
        return Err(i18n::t("La descarga llegó dañada y no se ha instalado."));
    }
    Ok(())
}

/// Baja `nueva` y la deja puesta. Al volver bien hay que cerrar la app: se abre sola en la versión
/// nueva, sonando si `sonando`. Bloquea minutos: desde un hilo.
pub fn instala(nueva: &Nueva, sonando: bool, avance: &dyn Fn(f64)) -> Result<(), String> {
    let fallo = || i18n::t("No se pudo instalar la versión nueva: sigues con la que tenías.");
    let archivo = nueva.archivo.as_ref().ok_or_else(fallo)?;
    let dir = carpeta().ok_or_else(fallo)?;
    fs::create_dir_all(&dir).map_err(|_| fallo())?;
    let medio = medio();
    let bajado = dir.join(if matches!(medio, Medio::App(_)) { "nueva.dmg" } else { "nueva.exe" });
    baja(archivo, &bajado, avance)?;
    let puesta = match medio {
        Medio::App(app) => pone_app(&app, &bajado, &nueva.version).and_then(|()| relanza(&app, sonando)),
        Medio::Instalador => lanza_instalador(&bajado, sonando),
        Medio::Ninguno => Err("esta copia no se instala sola".to_owned()),
    };
    if !matches!(medio_de(&bajado), Medio::Instalador) {
        let _ = fs::remove_file(&bajado);
    }
    puesta.map_err(|error| {
        eprintln!("actualizar: {error}");
        fallo()
    })
}

/// El `.exe` lo está usando el instalador; el `.dmg` ya no hace falta.
fn medio_de(bajado: &Path) -> Medio {
    if bajado.extension().is_some_and(|ext| ext == "exe") { Medio::Instalador } else { Medio::Ninguno }
}

/// Dónde espera la nueva y dónde se guarda la anterior: al lado de la app, en su mismo disco, para que
/// el cambio sea renombrar y no copiar.
fn vecinas(app: &Path) -> (PathBuf, PathBuf) {
    (app.with_file_name(".Reproductor-nueva.app"), app.with_file_name(".Reproductor-anterior.app"))
}

fn ejecuta(programa: &str, args: &[&std::ffi::OsStr]) -> Result<String, String> {
    let salida = crate::audio::command(programa).args(args).output().map_err(|error| format!("{programa}: {error}"))?;
    if !salida.status.success() {
        return Err(format!("{programa}: {}", String::from_utf8_lossy(&salida.stderr).trim()));
    }
    Ok(String::from_utf8_lossy(&salida.stdout).into_owned())
}

/// Cambia `app` por la del `.dmg`. Hasta el último paso no toca la que hay.
fn pone_app(app: &Path, dmg: &Path, version: &str) -> Result<(), String> {
    let texto = |error: std::io::Error| error.to_string();
    let (nueva, anterior) = vecinas(app);
    let _ = fs::remove_dir_all(&nueva);
    let punto = dmg.with_file_name("disco");
    let _ = fs::remove_dir_all(&punto);
    fs::create_dir_all(&punto).map_err(texto)?;
    ejecuta("/usr/bin/hdiutil", &["attach".as_ref(), "-nobrowse".as_ref(), "-readonly".as_ref(), "-noautoopen".as_ref(), "-mountpoint".as_ref(), punto.as_os_str(), dmg.as_os_str()])?;
    let copiada = ejecuta("/usr/bin/ditto", &[punto.join("Reproductor.app").as_os_str(), nueva.as_os_str()]);
    let _ = ejecuta("/usr/bin/hdiutil", &["detach".as_ref(), "-force".as_ref(), punto.as_os_str()]);
    let comprobada = copiada.and_then(|_| comprueba(&nueva, version));
    if let Err(error) = comprobada {
        let _ = fs::remove_dir_all(&nueva);
        return Err(error);
    }
    cambia(app, &nueva, &anterior).map_err(texto)
}

/// La app `nueva` está entera, es la versión que dice y arranca en este Mac con sus auxiliares.
fn comprueba(nueva: &Path, version: &str) -> Result<(), String> {
    ejecuta("/usr/bin/codesign", &["--verify".as_ref(), "--deep".as_ref(), "--strict".as_ref(), nueva.as_os_str()])?;
    let programa = nueva.join("Contents/MacOS/musicplayer");
    let dicho = ejecuta(&programa.to_string_lossy(), &["--probe".as_ref(), "salud".as_ref(), "local".as_ref()])?;
    if !dicho.lines().any(|linea| linea == format!("versión {version}")) {
        return Err(format!("la app descargada no es la {version}: {dicho}"));
    }
    Ok(())
}

/// Pone `nueva` donde está `app` y guarda la que había en `anterior`. Si la nueva no puede ocupar el
/// sitio, la de antes vuelve a él.
fn cambia(app: &Path, nueva: &Path, anterior: &Path) -> std::io::Result<()> {
    if anterior.exists() {
        fs::remove_dir_all(anterior)?;
    }
    fs::rename(app, anterior)?;
    fs::rename(nueva, app).inspect_err(|_| {
        if let Err(error) = fs::rename(anterior, app) {
            eprintln!("actualizar: la versión anterior quedó en {}: {error}", anterior.display());
        }
    })
}

/// Deja a la espera un proceso que abre `app` en cuanto se cierre esta.
#[cfg(unix)]
fn relanza(app: &Path, sonando: bool) -> Result<(), String> {
    use std::os::unix::process::CommandExt;
    const GUION: &str = r#"n=0; while kill -0 "$1" 2>/dev/null && [ $n -lt 150 ]; do sleep 0.2; n=$((n+1)); done; app=$2; shift 2; exec "$@""#;
    let mut orden = crate::audio::command("/bin/sh");
    orden.args(["-c", GUION, "sh", &std::process::id().to_string()]).arg(app);
    // Con el GitHub de pruebas, el programa a secas: `open` lo abriría con el entorno del usuario.
    if de_pruebas().is_some() {
        orden.arg(app.join("Contents/MacOS/musicplayer"));
    } else {
        orden.arg("/usr/bin/open").arg(app).arg("--args");
    }
    if sonando {
        orden.arg("--reanudar");
    }
    orden.process_group(0).stdin(std::process::Stdio::null()).spawn().map(|_| ()).map_err(|error| error.to_string())
}

#[cfg(not(unix))]
fn relanza(_app: &Path, _sonando: bool) -> Result<(), String> {
    Err("solo en macOS".to_owned())
}

/// El instalador espera a que esta se cierre, instala encima sin preguntar y la vuelve a abrir
/// (`/RELANZAR`, en `reproductor.iss`).
#[cfg(windows)]
fn lanza_instalador(exe: &Path, sonando: bool) -> Result<(), String> {
    use std::os::windows::process::CommandExt;
    // Fuera del «job» que cierra a los hijos con la app (`tuberia::kill_children_on_exit`).
    const CREATE_BREAKAWAY_FROM_JOB: u32 = 0x0100_0000;
    std::process::Command::new(exe)
        .args(["/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART", "/CLOSEAPPLICATIONS"])
        .arg(if sonando { "/RELANZAR=sonando" } else { "/RELANZAR=si" })
        .creation_flags(CREATE_BREAKAWAY_FROM_JOB)
        .spawn()
        .map(|_| ())
        .map_err(|error| error.to_string())
}

#[cfg(not(windows))]
fn lanza_instalador(_exe: &Path, _sonando: bool) -> Result<(), String> {
    Err("solo en Windows".to_owned())
}

/// Con la app ya un rato abierta, borra la versión anterior y lo descargado.
pub fn limpia() {
    if let Medio::App(app) = medio() {
        let (nueva, anterior) = vecinas(&app);
        for resto in [nueva, anterior] {
            if resto.exists() {
                let _ = fs::remove_dir_all(resto);
            }
        }
    }
    if let Some(dir) = carpeta() {
        for resto in ["nueva.dmg", "nueva.exe"] {
            let _ = fs::remove_file(dir.join(resto));
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    fn publicada(tag: &str, url: &str, digest: serde_json::Value) -> serde_json::Value {
        json!({ "tag_name": tag, "html_url": format!("{DESCARGAS}tag/{tag}"), "assets": [
            { "name": "Reproductor-9-instalador.exe", "browser_download_url": format!("{DESCARGAS}x.exe"), "digest": digest, "size": 5 },
            { "name": "Reproductor-9-macos-arm64.dmg", "browser_download_url": url, "digest": digest, "size": 10 },
        ] })
    }

    #[test]
    fn compara_versiones() {
        assert_eq!(semver("v1.0.0"), Some((1, 0, 0)));
        assert_eq!(semver("1.2.3-rc1"), Some((1, 2, 3)));
        assert!(semver("v1.10.0") > semver("1.9.0"));
        assert_eq!(semver("nada"), None);
    }

    #[test]
    fn solo_ofrece_lo_mas_nuevo_y_de_confianza() {
        let suma = json!(format!("sha256:{}", "a".repeat(64)));
        let dmg = format!("{DESCARGAS}download/v1.2.0/Reproductor-9-macos-arm64.dmg");
        let ver = |tag: &str, url: &str, digest: &serde_json::Value| lee(&publicada(tag, url, digest.clone()), "1.1.0", Some("-macos-arm64.dmg"), DESCARGAS);
        assert_eq!(ver("v1.1.0", &dmg, &suma), None);
        assert_eq!(ver("v1.0.9", &dmg, &suma), None);
        let nueva = ver("v1.2.0", &dmg, &suma).unwrap();
        assert_eq!((nueva.version.as_str(), nueva.archivo.unwrap().url), ("1.2.0", dmg.clone()));
        // Sin suma, o alojada en otro sitio: se avisa, pero no se instala sola.
        assert_eq!(ver("v1.2.0", &dmg, &json!(null)).unwrap().archivo, None);
        assert_eq!(ver("v1.2.0", "https://evil.com/x.dmg", &suma).unwrap().archivo, None);
        assert_eq!(lee(&publicada("v1.2.0", &dmg, suma), "1.1.0", None, DESCARGAS).unwrap().archivo, None);
    }

    #[test]
    fn el_cambio_vuelve_atras_si_falla() {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("target").join(format!("prueba-actualizar-{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        let app = dir.join("Reproductor.app");
        let (nueva, anterior) = vecinas(&app);
        let crea = |donde: &Path, que: &str| {
            fs::create_dir_all(donde).unwrap();
            fs::write(donde.join("v"), que).unwrap();
        };
        let lee = |donde: &Path| fs::read_to_string(donde.join("v")).unwrap();
        // Falta la nueva: la de antes sigue en su sitio.
        crea(&app, "1");
        assert!(cambia(&app, &nueva, &anterior).is_err());
        assert_eq!(lee(&app), "1");
        // Bien: cambia y guarda la anterior, aunque quedara otra más vieja.
        crea(&nueva, "2");
        crea(&anterior, "0");
        cambia(&app, &nueva, &anterior).unwrap();
        assert_eq!((lee(&app), lee(&anterior)), ("2".to_owned(), "1".to_owned()));
        assert!(!nueva.exists());
        let _ = fs::remove_dir_all(dir);
    }
}
