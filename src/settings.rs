//! Preferencias persistentes expuestas a QML como singleton `AppSettings`.
//!
//! Guarda la vista de cada sección, la skin y las opciones de
//! disposición en `<config>/musicplayer/settings.json`.
//!
//! Las skins son archivos JSON: las incluidas (`skins/` del repositorio, dentro del
//! binario) y las del usuario en `<config>/musicplayer/skins/*.json`.

use std::{collections::BTreeMap, fs, path::PathBuf, pin::Pin, process::Command, time::Duration};

use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::QString;
use serde::{Deserialize, Serialize};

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
        // `revision` cambia cada vez que cambia la vista de alguna sección (para enlazar en QML).
        #[qproperty(i32, revision)]
        // Skin elegida (nombre de archivo sin `.json`), su contenido y la lista disponible.
        #[qproperty(QString, skin)]
        #[qproperty(QString, skin_data)]
        #[qproperty(QString, skins)]
        // Mascota elegida (nombre de su carpeta; vacío = ninguna), su contenido y la lista.
        // Van aparte de las skins: cualquier mascota sirve con cualquier skin.
        #[qproperty(QString, mascota)]
        #[qproperty(QString, mascota_data)]
        #[qproperty(QString, mascotas)]
        // Decorado elegido (nombre de su carpeta; vacío = ninguno), su contenido y la lista. Es
        // escenario: una ilustración quieta en los vacíos y en Opciones, aparte de skin y mascota.
        #[qproperty(QString, decorado)]
        #[qproperty(QString, decorado_data)]
        #[qproperty(QString, decorados)]
        // Versión de la app y estado de la comprobación manual de actualizaciones («Acerca de»).
        #[qproperty(QString, app_version)]
        #[qproperty(QString, update_status)]
        #[qproperty(QString, update_url)]
        type AppSettings = super::AppSettingsRust;

        /// Valor de una opción de disposición ("" si no se ha elegido).
        ///
        /// `revision` no se usa: se pide para que cada vinculación de QML lea
        /// `AppSettings.revision` y se recalcule al cambiar una opción. Un `void AppSettings.revision`
        /// suelto no sirve: el compilador de QML lo descarta (ver TRAMPAS).
        #[qinvokable]
        fn opcion(self: &AppSettings, clave: &QString, revision: i32) -> QString;

        /// Cambia una opción de disposición y guarda.
        #[qinvokable]
        fn set_opcion(self: Pin<&mut AppSettings>, clave: &QString, valor: &QString);

        /// Aplica la skin `id` y guarda.
        #[qinvokable]
        fn elegir_skin(self: Pin<&mut AppSettings>, id: &QString);

        /// Vuelve a leer las skins (p. ej. tras añadir un archivo a la carpeta).
        #[qinvokable]
        fn recargar_skins(self: Pin<&mut AppSettings>);

        /// Pone la mascota `id` ("" = ninguna) y guarda.
        #[qinvokable]
        fn elegir_mascota(self: Pin<&mut AppSettings>, id: &QString);

        /// Carpeta donde el usuario deja sus mascotas (se crea si falta).
        #[qinvokable]
        fn carpeta_mascotas(self: &AppSettings) -> QString;

        /// Pone el decorado `id` ("" = ninguno) y guarda.
        #[qinvokable]
        fn elegir_decorado(self: Pin<&mut AppSettings>, id: &QString);

        /// Carpeta donde el usuario deja sus decorados (se crea si falta).
        #[qinvokable]
        fn carpeta_decorados(self: &AppSettings) -> QString;

        /// Carpeta donde el usuario puede dejar sus skins (se crea si falta).
        #[qinvokable]
        fn carpeta_skins(self: &AppSettings) -> QString;

        /// Devuelve la vista ("muro", "lomos", "mesa" o "cubeta") de una sección. `revision`,
        /// como en `opcion`.
        #[qinvokable]
        fn vista(self: &AppSettings, seccion: &QString, revision: i32) -> QString;

        /// Cambia la vista de una sección y guarda las preferencias.
        #[qinvokable]
        fn set_vista(self: Pin<&mut AppSettings>, seccion: &QString, vista: &QString);

        /// Tintes de carátula ya medidos, como JSON `{ "clave": "#rrggbb" }` (la clave, la URL
        /// de la miniatura sin su tamaño). Los comparte toda la sesión y se guardan en disco
        /// (`src/tintes.rs`).
        #[qinvokable]
        fn tintes(self: &AppSettings) -> QString;

        /// Guarda el tinte `color` (`#rrggbb`) de la miniatura `clave`; se escribe en un hilo.
        #[qinvokable]
        fn guardar_tinte(self: &AppSettings, clave: &QString, color: &QString);

        /// Diccionario JSON de traducciones para `idioma` ("es" devuelve "{}").
        #[qinvokable]
        fn traducciones(self: &AppSettings, idioma: &QString) -> QString;

        /// Resumen de diagnóstico (versiones de la app, mpv, yt-dlp y ffmpeg; sin credenciales).
        #[qinvokable]
        fn diagnostico(self: &AppSettings) -> QString;

        /// Consulta bajo demanda la última publicación en GitHub Releases (nunca en segundo plano).
        #[qinvokable]
        fn comprobar_actualizacion(self: Pin<&mut AppSettings>);
    }

    impl cxx_qt::Threading for AppSettings {}
}

/// Vista fija de cada sección; Playlists y Álbumes se eligen en Opciones (`vistaColecciones`:
/// «mesa» por defecto, «baldas» o «lomos»).
const FIXED_VIEWS: &[(&str, &str)] = &[
    ("inicio", "muro"),
    ("explorar", "muro"),
    ("playlists", "mesa"),
    ("albumes", "mesa"),
    ("megusta", "muro"),
    ("descargas", "muro"),
    ("historial", "muro"),
    ("buscar", "muro"),
];

/// Forma en disco de las preferencias; los campos ausentes toman su valor por defecto.
#[derive(Serialize, Deserialize)]
#[serde(default)]
struct Stored {
    vistas: BTreeMap<String, String>,
    skin: String,
    mascota: String,
    decorado: String,
    opciones: BTreeMap<String, String>,
    // Formato anterior (una clave por sección); se migra al leer.
    #[serde(skip_serializing)]
    vista_inicio: Option<String>,
    #[serde(skip_serializing)]
    vista_explorar: Option<String>,
    #[serde(skip_serializing)]
    vista_playlists: Option<String>,
    #[serde(skip_serializing)]
    vista_albumes: Option<String>,
}

impl Default for Stored {
    fn default() -> Self {
        Self {
            vistas: BTreeMap::new(),
            skin: "vidrio".into(),
            mascota: String::new(),
            decorado: String::new(),
            opciones: BTreeMap::new(),
            vista_inicio: None,
            vista_explorar: None,
            vista_playlists: None,
            vista_albumes: None,
        }
    }
}

fn settings_path() -> Option<PathBuf> {
    dirs::config_dir().map(|dir| dir.join("musicplayer").join("settings.json"))
}

/// Última versión de las preferencias por escribir y si hay un hilo escribiéndolas. Un solo hilo
/// escribe, y siempre la última: varios cambios seguidos (el retraso de la letra, clic a clic) no
/// pueden llegar al disco en desorden.
static PENDING: std::sync::Mutex<(Option<String>, bool)> = std::sync::Mutex::new((None, false));

fn write_settings(text: String) {
    let Ok(mut pending) = PENDING.lock() else { return };
    pending.0 = Some(text);
    if pending.1 {
        return;
    }
    pending.1 = true;
    std::thread::spawn(|| loop {
        let text = match PENDING.lock() {
            Ok(mut pending) => match pending.0.take() {
                Some(text) => text,
                None => {
                    pending.1 = false;
                    return;
                }
            },
            Err(_) => return,
        };
        let Some(path) = settings_path() else { return };
        if let Err(error) = write_atomic(&path, &text) {
            eprintln!("No se pudieron guardar las preferencias en {}: {error}", path.display());
        }
    });
}

/// Escribe en un archivo aparte y lo pone en su sitio de una vez: si la app se cierra a mitad,
/// queda el archivo anterior entero, nunca uno cortado.
fn write_atomic(path: &std::path::Path, text: &str) -> std::io::Result<()> {
    if let Some(dir) = path.parent() {
        fs::create_dir_all(dir)?;
    }
    let partial = path.with_extension("json.nuevo");
    fs::write(&partial, text)?;
    fs::rename(&partial, path)
}

fn load() -> Stored {
    let mut stored: Stored = settings_path()
        .and_then(|path| fs::read_to_string(path).ok())
        .and_then(|text| serde_json::from_str(&text).ok())
        .unwrap_or_default();
    for (section, old) in [
        ("inicio", stored.vista_inicio.take()),
        ("explorar", stored.vista_explorar.take()),
        ("playlists", stored.vista_playlists.take()),
        ("albumes", stored.vista_albumes.take()),
    ] {
        if let Some(view) = old {
            stored.vistas.entry(section.to_owned()).or_insert(view);
        }
    }
    stored
}

/// Skins incluidas en el binario.
const BUILTIN_SKINS: &[(&str, &str)] = &[
    ("vidrio", include_str!("../skins/vidrio.json")),
    ("medianoche", include_str!("../skins/medianoche.json")),
    ("grafito", include_str!("../skins/grafito.json")),
    ("neon", include_str!("../skins/neon.json")),
    ("papel", include_str!("../skins/papel.json")),
];

fn skins_dir() -> Option<PathBuf> {
    dirs::config_dir().map(|dir| dir.join("musicplayer").join("skins"))
}

/// Convierte una carpeta local en una URL `file://` terminada en `/` válida también en Windows.
fn dir_url(folder: impl AsRef<std::path::Path>) -> String {
    let mut url = crate::animada::file_url(folder.as_ref());
    if !url.ends_with('/') {
        url.push('/');
    }
    url
}

/// Todas las skins válidas: `(id, JSON)`. Una del usuario con el mismo id que una incluida
/// la sustituye. Las del usuario pueden ser un archivo `<id>.json` o una carpeta `<id>/` con
/// `skin.json` y sus imágenes (fondo, poses de la mascota); a estas se les añade la clave
/// `carpeta` (URL `file://` terminada en `/`) para que QML resuelva las rutas relativas.
fn all_skins() -> Vec<(String, String)> {
    let mut skins: Vec<(String, String)> =
        BUILTIN_SKINS.iter().map(|(id, json)| (id.to_string(), json.to_string())).collect();
    let Some(entries) = skins_dir().and_then(|dir| fs::read_dir(dir).ok()) else { return skins };
    let mut user: Vec<_> = entries.flatten().map(|entry| entry.path()).collect();
    user.sort();
    for path in user {
        let (file, folder) = if path.is_dir() {
            (path.join("skin.json"), Some(path.clone()))
        } else if path.extension().and_then(|ext| ext.to_str()) == Some("json") {
            (path.clone(), None)
        } else {
            continue;
        };
        let id = if folder.is_some() { path.file_name() } else { path.file_stem() };
        let (Some(id), Ok(text)) = (id.and_then(|s| s.to_str()), fs::read_to_string(&file)) else {
            continue;
        };
        // Solo cuenta si es JSON con nombre y colores; si no, se ignora y se avisa.
        match serde_json::from_str::<serde_json::Value>(&text) {
            Ok(mut value) if value["nombre"].is_string() && value["colores"].is_object() => {
                if let Some(folder) = &folder {
                    value["carpeta"] = dir_url(folder).into();
                }
                skins.retain(|(existing, _)| existing != id);
                skins.push((id.to_owned(), value.to_string()));
            }
            _ => eprintln!("skin ignorada (falta «nombre» o «colores», o no es JSON): {}", file.display()),
        }
    }
    skins
}

fn mascots_dir() -> Option<PathBuf> {
    dirs::config_dir().map(|dir| dir.join("musicplayer").join("mascotas"))
}

/// Mascotas del usuario: `(id, JSON)`, una por carpeta `mascotas/<id>/` con `mascota.json` y
/// sus imágenes. Se añade `carpeta` (URL `file://` terminada en `/`) para resolver las poses.
fn all_mascots() -> Vec<(String, String)> {
    let Some(entries) = mascots_dir().and_then(|dir| fs::read_dir(dir).ok()) else { return Vec::new() };
    let mut folders: Vec<_> = entries.flatten().map(|entry| entry.path()).filter(|path| path.is_dir()).collect();
    folders.sort();
    folders
        .into_iter()
        .filter_map(|folder| {
            let id = folder.file_name()?.to_str()?.to_owned();
            let file = folder.join("mascota.json");
            let text = fs::read_to_string(&file).ok()?;
            match serde_json::from_str::<serde_json::Value>(&text) {
                Ok(mut value) if value["nombre"].is_string() && !value["poses"]["reposo"].is_null() => {
                    value["carpeta"] = dir_url(folder).into();
                    Some((id, value.to_string()))
                }
                _ => {
                    eprintln!("mascota ignorada (falta «nombre» o la pose «reposo», o no es JSON): {}", file.display());
                    None
                }
            }
        })
        .collect()
}

fn decorados_dir() -> Option<PathBuf> {
    dirs::config_dir().map(|dir| dir.join("musicplayer").join("decorados"))
}

/// Decorados del usuario: `(id, JSON)`, uno por carpeta `decorados/<id>/` con `decorado.json` y
/// su imagen. Cuenta si trae `nombre` e `imagen` (texto); se añade `carpeta` como en las mascotas.
/// Sin carpeta, ninguno.
fn decorados_en(dir: Option<PathBuf>) -> Vec<(String, String)> {
    let Some(entries) = dir.and_then(|dir| fs::read_dir(dir).ok()) else { return Vec::new() };
    let mut folders: Vec<_> = entries.flatten().map(|entry| entry.path()).filter(|path| path.is_dir()).collect();
    folders.sort();
    folders
        .into_iter()
        .filter_map(|folder| {
            let id = folder.file_name()?.to_str()?.to_owned();
            let file = folder.join("decorado.json");
            let text = fs::read_to_string(&file).ok()?;
            match serde_json::from_str::<serde_json::Value>(&text) {
                Ok(mut value) if value["nombre"].is_string() && value["imagen"].is_string() => {
                    value["carpeta"] = dir_url(folder).into();
                    Some((id, value.to_string()))
                }
                _ => {
                    eprintln!("decorado ignorado (falta «nombre» o «imagen», o no es JSON): {}", file.display());
                    None
                }
            }
        })
        .collect()
}

fn all_decorados() -> Vec<(String, String)> {
    decorados_en(decorados_dir())
}

/// Lista de decorados para el selector de Opciones y para las zonas con otro decorado
/// (`decoradoZona:<zona>`): `[{ id, nombre, autor, imagen, imagenes, mezcla, umbral, alto,
/// prisma, recortes }]`, con las imágenes ya con su carpeta delante (la miniatura se recorta
/// igual que el decorado). `imagenes` es la imagen propia de cada zona, si el `decorado.json` la
/// trae (`{ "<zona>": "otra.png" }`).
fn decorados_list(decorados: &[(String, String)]) -> String {
    let list: Vec<serde_json::Value> = decorados
        .iter()
        .filter_map(|(id, json)| {
            let value: serde_json::Value = serde_json::from_str(json).ok()?;
            Some(serde_json::json!({
                "id": id,
                "nombre": value["nombre"],
                "autor": value["autor"],
                "imagen": preview_image(&value),
                "imagenes": zone_images(&value),
                "mezcla": value["mezcla"],
                "umbral": value["umbral"],
                "alto": value["alto"],
                "prisma": value["prisma"],
                "recortes": value["recortes"],
            }))
        })
        .collect();
    serde_json::to_string(&list).unwrap_or_default()
}

/// Imágenes por zona de un decorado (`"imagenes": { "<zona>": "archivo" }`), con su carpeta
/// delante; las entradas que no son texto se ignoran.
fn zone_images(value: &serde_json::Value) -> serde_json::Value {
    let carpeta = value["carpeta"].as_str().unwrap_or_default();
    let map: serde_json::Map<String, serde_json::Value> = value["imagenes"]
        .as_object()
        .map(|images| {
            images
                .iter()
                .filter_map(|(zone, file)| Some((zone.clone(), format!("{carpeta}{}", file.as_str()?).into())))
                .collect()
        })
        .unwrap_or_default();
    serde_json::Value::Object(map)
}

/// Ruta de una carpeta del usuario, creándola si falta (Opciones la abre en el gestor de
/// archivos).
fn existing(dir: Option<PathBuf>) -> String {
    let Some(dir) = dir else { return String::new() };
    let _ = fs::create_dir_all(&dir);
    dir.display().to_string()
}

/// JSON de la mascota o el decorado `id` de la lista, o vacío si no está (o `id` es "").
fn mascot_json(mascots: &[(String, String)], id: &str) -> String {
    mascots.iter().find(|(mascot, _)| mascot == id).map(|(_, json)| json.clone()).unwrap_or_default()
}

/// Lista para QML: `[{ id, nombre, descripcion, colores, radio, imagen }]`. `colores` y `radio`
/// pintan la miniatura de cada skin en Opciones; `imagen` es la URL de su fondo (skins de
/// carpeta) o de la pose «reposo» (mascotas), o vacía si no hay.
fn skins_list(skins: &[(String, String)]) -> String {
    let list: Vec<serde_json::Value> = skins
        .iter()
        .filter_map(|(id, json)| {
            let value: serde_json::Value = serde_json::from_str(json).ok()?;
            Some(serde_json::json!({
                "id": id,
                "nombre": value["nombre"],
                "descripcion": value["descripcion"],
                "colores": value["colores"],
                "radio": value["radio"],
                "imagen": preview_image(&value),
            }))
        })
        .collect();
    serde_json::to_string(&list).unwrap_or_default()
}

/// Imagen que representa una skin (su fondo), una mascota (su pose «reposo», que puede ser
/// el nombre del archivo o `{ "imagen": … }`) o un decorado (su `imagen`), con la ruta de su
/// carpeta delante.
fn preview_image(value: &serde_json::Value) -> String {
    let Some(carpeta) = value["carpeta"].as_str() else { return String::new() };
    let reposo = &value["poses"]["reposo"];
    value["fondo"]
        .as_str()
        .or_else(|| reposo.as_str())
        .or_else(|| reposo["imagen"].as_str())
        .or_else(|| value["imagen"].as_str())
        .map(|file| format!("{carpeta}{file}"))
        .unwrap_or_default()
}

fn skin_json(skins: &[(String, String)], id: &str) -> String {
    skins
        .iter()
        .find(|(skin, _)| skin == id)
        .or_else(|| skins.first())
        .map(|(_, json)| json.clone())
        .unwrap_or_default()
}

pub struct AppSettingsRust {
    revision: i32,
    skin: QString,
    skin_data: QString,
    skins: QString,
    mascota: QString,
    mascota_data: QString,
    mascotas: QString,
    decorado: QString,
    decorado_data: QString,
    decorados: QString,
    app_version: QString,
    update_status: QString,
    update_url: QString,
    vistas: BTreeMap<String, String>,
    /// Sobrescrituras en memoria solo para pruebas (`--set-vista`); no se guardan ni pisan disco.
    vistas_sesion: BTreeMap<String, String>,
    opciones: BTreeMap<String, String>,
}

impl Default for AppSettingsRust {
    fn default() -> Self {
        let stored = load();
        crate::daemon::set_enabled(stored.opciones.get("ytdlp").map(String::as_str) != Some("no"));
        crate::resolver::set_premium(stored.opciones.get("calidad").map(String::as_str) == Some("premium"));
        crate::history::set_enabled(stored.opciones.get("historial").map(String::as_str) != Some("no"));
        crate::historia::set_activa(stored.opciones.get("historia").map(String::as_str) != Some("no"));
        crate::historia::set_carpeta_compartida(
            stored.opciones.get("historiaCarpeta").map(String::as_str).unwrap_or(""),
            false,
        );
        crate::library::set_explorar_youtube(stored.opciones.get("explorarFuente").map(String::as_str) == Some("youtube"));
        crate::i18n::set_lang(stored.opciones.get("idioma").map(String::as_str).unwrap_or("es"));
        apply_effects(&stored.opciones);
        crate::tintes::precargar();
        let skins = all_skins();
        let mascots = all_mascots();
        let decorados = all_decorados();
        Self {
            revision: 0,
            skin: QString::from(&stored.skin),
            skin_data: QString::from(&skin_json(&skins, &stored.skin)),
            skins: QString::from(&skins_list(&skins)),
            mascota: QString::from(&stored.mascota),
            mascota_data: QString::from(&mascot_json(&mascots, &stored.mascota)),
            mascotas: QString::from(&skins_list(&mascots)),
            decorado: QString::from(&stored.decorado),
            decorado_data: QString::from(&mascot_json(&decorados, &stored.decorado)),
            decorados: QString::from(&decorados_list(&decorados)),
            app_version: QString::from(env!("CARGO_PKG_VERSION")),
            update_status: QString::default(),
            update_url: QString::default(),
            vistas: stored.vistas,
            vistas_sesion: BTreeMap::new(),
            opciones: stored.opciones,
        }
    }
}

impl qobject::AppSettings {
    fn vista(&self, seccion: &QString, _revision: i32) -> QString {
        let seccion = seccion.to_string();
        let chosen = self
            .vistas_sesion
            .get(&seccion)
            .map(String::as_str)
            .or_else(|| {
                if matches!(seccion.as_str(), "playlists" | "albumes") {
                    match self.opciones.get("vistaColecciones").map(String::as_str) {
                        Some("baldas") => Some("baldas"),
                        Some("mesa") => Some("mesa"),
                        Some("lomos") => Some("lomos"),
                        _ => None,
                    }
                } else {
                    None
                }
            })
            .or_else(|| FIXED_VIEWS.iter().find(|(name, _)| *name == seccion).map(|(_, view)| *view));
        QString::from(chosen.unwrap_or("muro"))
    }

    fn set_vista(mut self: Pin<&mut Self>, seccion: &QString, vista: &QString) {
        self.as_mut().rust_mut().vistas_sesion.insert(seccion.to_string(), vista.to_string());
        let revision = *self.revision() + 1;
        self.as_mut().set_revision(revision);
    }

    fn tintes(&self) -> QString {
        QString::from(&crate::tintes::mapa())
    }

    fn guardar_tinte(&self, clave: &QString, color: &QString) {
        crate::tintes::guardar(&clave.to_string(), &color.to_string());
    }

    fn traducciones(&self, idioma: &QString) -> QString {
        QString::from(crate::i18n::catalog_json(&idioma.to_string()))
    }

    fn diagnostico(&self) -> QString {
        let lang = self.opciones.get("idioma").map(String::as_str).unwrap_or("es");
        let colecciones = self.opciones.get("vistaColecciones").map(String::as_str).unwrap_or("mesa");
        let summary = format!(
            "Reproductor de música v{}\nSO: {} ({})\nIdioma: {} · Skin: {} · Colecciones: {}\nmpv: {}\nyt-dlp: {}\nffmpeg: {}",
            env!("CARGO_PKG_VERSION"),
            std::env::consts::OS,
            std::env::consts::ARCH,
            lang,
            self.skin().to_string(),
            colecciones,
            tool_version("mpv", &["--version"]),
            tool_version("yt-dlp", &["--version"]),
            tool_version("ffmpeg", &["-version"]),
        );
        QString::from(&summary)
    }

    fn comprobar_actualizacion(mut self: Pin<&mut Self>) {
        self.as_mut().set_update_url(QString::default());
        self.as_mut().set_update_status(QString::from(&crate::i18n::t("Comprobando actualizaciones…")));
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let (status, url) = check_github_release(env!("CARGO_PKG_VERSION"));
            let _ = qt.queue(move |mut settings| {
                settings.as_mut().set_update_status(QString::from(&status));
                settings.as_mut().set_update_url(QString::from(&url));
            });
        });
    }

    fn opcion(&self, clave: &QString, _revision: i32) -> QString {
        QString::from(self.opciones.get(&clave.to_string()).map(String::as_str).unwrap_or(""))
    }

    fn set_opcion(mut self: Pin<&mut Self>, clave: &QString, valor: &QString) {
        let clave_str = clave.to_string();
        let valor_str = if clave_str == "historiaCarpeta" {
            crate::historia::normalizar_ruta(&valor.to_string())
        } else {
            valor.to_string()
        };
        match clave_str.as_str() {
            "ytdlp" => crate::daemon::set_enabled(valor_str != "no"),
            "calidad" => crate::resolver::set_premium(valor_str == "premium"),
            "historial" => crate::history::set_enabled(valor_str != "no"),
            "historia" => crate::historia::set_activa(valor_str != "no"),
            "historiaCarpeta" => crate::historia::set_carpeta_compartida(&valor_str, true),
            "explorarFuente" => crate::library::set_explorar_youtube(valor_str == "youtube"),
            "idioma" => crate::i18n::set_lang(&valor_str),
            _ => {}
        }
        // Vacío = valor por defecto: se borra la clave (así no se acumulan, p. ej., los retrasos
        // de letra a cero de cada canción).
        if valor_str.is_empty() {
            self.as_mut().rust_mut().opciones.remove(&clave_str);
        } else {
            self.as_mut().rust_mut().opciones.insert(clave_str.clone(), valor_str);
        }
        if matches!(clave_str.as_str(), "ecualizador" | "ecualizadorBandas" | "amplificador") {
            apply_effects(&self.opciones);
        }
        let revision = *self.revision() + 1;
        self.as_mut().set_revision(revision);
        self.save();
    }

    fn elegir_skin(mut self: Pin<&mut Self>, id: &QString) {
        let skins = all_skins();
        self.as_mut().set_skin_data(QString::from(&skin_json(&skins, &id.to_string())));
        self.as_mut().set_skin(id.clone());
        self.save();
    }

    fn recargar_skins(mut self: Pin<&mut Self>) {
        let skins = all_skins();
        let current = self.skin().to_string();
        self.as_mut().set_skins(QString::from(&skins_list(&skins)));
        self.as_mut().set_skin_data(QString::from(&skin_json(&skins, &current)));
        let mascots = all_mascots();
        let current = self.mascota().to_string();
        self.as_mut().set_mascotas(QString::from(&skins_list(&mascots)));
        self.as_mut().set_mascota_data(QString::from(&mascot_json(&mascots, &current)));
        let decorados = all_decorados();
        let current = self.decorado().to_string();
        self.as_mut().set_decorados(QString::from(&decorados_list(&decorados)));
        self.as_mut().set_decorado_data(QString::from(&mascot_json(&decorados, &current)));
    }

    fn elegir_mascota(mut self: Pin<&mut Self>, id: &QString) {
        let mascots = all_mascots();
        self.as_mut().set_mascota_data(QString::from(&mascot_json(&mascots, &id.to_string())));
        self.as_mut().set_mascota(id.clone());
        self.save();
    }

    fn carpeta_mascotas(&self) -> QString {
        QString::from(&existing(mascots_dir()))
    }

    fn elegir_decorado(mut self: Pin<&mut Self>, id: &QString) {
        let decorados = all_decorados();
        self.as_mut().set_decorado_data(QString::from(&mascot_json(&decorados, &id.to_string())));
        self.as_mut().set_decorado(id.clone());
        self.save();
    }

    fn carpeta_decorados(&self) -> QString {
        QString::from(&existing(decorados_dir()))
    }

    fn carpeta_skins(&self) -> QString {
        QString::from(&existing(skins_dir()))
    }

    /// Guarda las preferencias. El texto se prepara aquí y el disco se toca en un hilo
    /// (`write_settings`): el hilo de Qt no espera al disco.
    fn save(&self) {
        let stored = Stored {
            vistas: self.vistas.clone(),
            skin: self.skin().to_string(),
            mascota: self.mascota().to_string(),
            decorado: self.decorado().to_string(),
            opciones: self.opciones.clone(),
            ..Stored::default()
        };
        if let Ok(text) = serde_json::to_string_pretty(&stored) {
            write_settings(text);
        }
    }
}

/// Pasa al motor de audio el ecualizador y el amplificador elegidos (los aplica `Player`).
fn apply_effects(opciones: &BTreeMap<String, String>) {
    let get = |key: &str| opciones.get(key).map(String::as_str).unwrap_or("");
    crate::audio::configure(get("ecualizador") == "si", get("ecualizadorBandas"), get("amplificador"));
}

/// Primera línea de versión de una herramienta auxiliar (mpv, yt-dlp, ffmpeg), sin rutas privadas.
fn tool_version(program: &str, args: &[&str]) -> String {
    let mut cmd = Command::new(program);
    cmd.args(args).env("PATH", crate::audio::search_path());
    #[cfg(windows)]
    {
        use std::os::windows::process::CommandExt;
        cmd.creation_flags(0x0800_0000);
    }
    match cmd.output() {
        Ok(out) if out.status.success() => String::from_utf8_lossy(&out.stdout)
            .lines()
            .next()
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .unwrap_or("ok")
            .to_owned(),
        _ => crate::i18n::t("No disponible"),
    }
}

/// Analiza una etiqueta semver (`v1.0.0`, `1.2.3-rc1`) a `(mayor, menor, parche)`.
fn parse_semver(tag: &str) -> Option<(u32, u32, u32)> {
    let clean = tag.trim().trim_start_matches(['v', 'V']);
    let core = clean.split('-').next()?;
    let mut parts = core.split('.');
    let major = parts.next()?.parse().ok()?;
    let minor = parts.next().unwrap_or("0").parse().ok()?;
    let patch = parts.next().unwrap_or("0").parse().ok()?;
    Some((major, minor, patch))
}

fn check_github_release(current: &str) -> (String, String) {
    const LATEST_URL: &str = "https://api.github.com/repos/Carlos-Requena/music-player/releases/latest";
    let req = crate::ytm::http()
        .get(LATEST_URL)
        .header("User-Agent", concat!("musicplayer/", env!("CARGO_PKG_VERSION")))
        .header("Accept", "application/vnd.github+json")
        .config()
        .timeout_global(Some(Duration::from_secs(6)))
        .build();
    let Ok(mut resp) = req.call() else {
        return (crate::i18n::t("No se pudo comprobar si hay actualizaciones."), String::new());
    };
    let Ok(json) = resp.body_mut().read_json::<serde_json::Value>() else {
        return (crate::i18n::t("No se pudo comprobar si hay actualizaciones."), String::new());
    };
    let Some(tag) = json["tag_name"].as_str() else {
        return (crate::i18n::tf("Ya tienes la última versión ({0}).", &[current]), String::new());
    };
    let html_url = json["html_url"]
        .as_str()
        .unwrap_or("https://github.com/Carlos-Requena/music-player/releases")
        .to_owned();
    match (parse_semver(tag), parse_semver(current)) {
        (Some(latest), Some(now)) if latest > now => {
            (crate::i18n::tf("Hay una versión nueva disponible: {0}", &[tag]), html_url)
        }
        _ => (crate::i18n::tf("Ya tienes la última versión ({0}).", &[current]), String::new()),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn miniatura_de_skins_y_mascotas() {
        let carpeta = "file:///x/";
        let skin = serde_json::json!({ "carpeta": carpeta, "fondo": "fondo.jpg", "colores": {} });
        assert_eq!(preview_image(&skin), "file:///x/fondo.jpg");
        let corta = serde_json::json!({ "carpeta": carpeta, "poses": { "reposo": "quieta.png" } });
        assert_eq!(preview_image(&corta), "file:///x/quieta.png");
        let larga = serde_json::json!({ "carpeta": carpeta, "poses": { "reposo": { "imagen": "reojo.png", "alto": 180 } } });
        assert_eq!(preview_image(&larga), "file:///x/reojo.png");
        // Las incluidas no tienen carpeta: sin imagen.
        assert_eq!(preview_image(&serde_json::json!({ "fondo": "fondo.jpg" })), "");
    }

    #[test]
    fn guarda_de_una_vez_sin_dejar_el_temporal() {
        let dir = std::env::temp_dir().join(format!("musicplayer-prueba-{}", std::process::id()));
        let path = dir.join("settings.json");
        write_atomic(&path, "{\"skin\": \"vidrio\"}").unwrap();
        write_atomic(&path, "{\"skin\": \"neon\"}").unwrap();
        assert_eq!(fs::read_to_string(&path).unwrap(), "{\"skin\": \"neon\"}");
        assert!(!path.with_extension("json.nuevo").exists());
        let _ = fs::remove_dir_all(dir);
    }

    #[test]
    fn decorados_de_carpeta() {
        // Dentro de `target/`, no en `temp_dir()`: la prueba de Discord cambia `TMPDIR` mientras
        // corren las demás (TRAMPAS).
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
            .join("target")
            .join(format!("prueba-decorados-{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        // Sin carpeta: ninguno, sin fallar.
        assert!(decorados_en(Some(dir.clone())).is_empty());
        assert!(decorados_en(None).is_empty());

        let bueno = dir.join("ralsei-llama");
        fs::create_dir_all(&bueno).unwrap();
        fs::write(
            bueno.join("decorado.json"),
            r##"{ "nombre": "Ralsei", "imagen": "arte.jpg", "mezcla": "luz", "umbral": 0.06,
                 "autor": "Artista", "prisma": ["#FFB3D9", "#9EF0FF"],
                 "imagenes": { "muro": "fin.png", "roto": 3 },
                 "recortes": { "llama": [0, 0.12, 0.44, 0.44] } }"##,
        )
        .unwrap();
        // Sin «imagen», sin JSON válido o sin decorado.json: se ignoran.
        let sin_imagen = dir.join("a-sin-imagen");
        fs::create_dir_all(&sin_imagen).unwrap();
        fs::write(sin_imagen.join("decorado.json"), r#"{ "nombre": "x" }"#).unwrap();
        let roto = dir.join("b-roto");
        fs::create_dir_all(&roto).unwrap();
        fs::write(roto.join("decorado.json"), "no es json").unwrap();
        fs::create_dir_all(dir.join("c-vacio")).unwrap();

        let found = decorados_en(Some(dir.clone()));
        assert_eq!(found.len(), 1);
        assert_eq!(found[0].0, "ralsei-llama");
        let value: serde_json::Value = serde_json::from_str(&found[0].1).unwrap();
        assert_eq!(value["prisma"][1], "#9EF0FF");
        assert!(value["carpeta"].as_str().unwrap().ends_with("/ralsei-llama/"));

        let list: serde_json::Value = serde_json::from_str(&decorados_list(&found)).unwrap();
        assert_eq!(list[0]["id"], "ralsei-llama");
        assert_eq!(list[0]["mezcla"], "luz");
        assert_eq!(list[0]["umbral"], 0.06);
        assert!(list[0]["imagen"].as_str().unwrap().ends_with("/ralsei-llama/arte.jpg"));
        assert!(list[0]["imagenes"]["muro"].as_str().unwrap().ends_with("/ralsei-llama/fin.png"));
        assert!(list[0]["imagenes"].get("roto").is_none());
        assert_eq!(list[0]["recortes"]["llama"][2], 0.44);

        assert_eq!(mascot_json(&found, ""), "");
        assert_eq!(mascot_json(&found, "otro"), "");
        assert_eq!(mascot_json(&found, "ralsei-llama"), found[0].1);
        let _ = fs::remove_dir_all(dir);
    }

    #[test]
    fn preferencias_antiguas_sin_decorado() {
        let stored: Stored = serde_json::from_str(r#"{ "skin": "neon", "mascota": "ralsei" }"#).unwrap();
        assert_eq!(stored.decorado, "");
        assert_eq!(stored.mascota, "ralsei");
    }

    #[test]
    fn la_lista_lleva_colores_y_radio() {
        let skins = vec![("vidrio".to_owned(), BUILTIN_SKINS[0].1.to_owned())];
        let list: serde_json::Value = serde_json::from_str(&skins_list(&skins)).unwrap();
        assert_eq!(list[0]["id"], "vidrio");
        assert!(list[0]["colores"]["fondo"].is_string());
        assert!(list[0]["radio"].is_number());
        assert_eq!(list[0]["imagen"], "");
    }

    #[test]
    fn compara_versiones_semver_y_skin_clara_papel() {
        assert_eq!(parse_semver("v1.0.0"), Some((1, 0, 0)));
        assert_eq!(parse_semver("1.2.3-rc1"), Some((1, 2, 3)));
        assert!(parse_semver("v1.1.0") > parse_semver("1.0.0"));
        assert!(parse_semver("v0.9.0") < parse_semver("1.0.0"));
        assert!(BUILTIN_SKINS.iter().any(|(id, _)| *id == "papel"));
    }
}
