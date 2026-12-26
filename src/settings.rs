//! Preferencias persistentes expuestas a QML como singleton `AppSettings`.
//!
//! Guarda la vista de cada sección, la skin y las opciones de
//! disposición en `<config>/musicplayer/settings.json`.
//!
//! Las skins son archivos JSON: las incluidas (`skins/` del repositorio, dentro del
//! binario) y las del usuario en `<config>/musicplayer/skins/*.json`.

use std::{
    collections::{BTreeMap, HashMap},
    fs,
    path::PathBuf,
    pin::Pin,
    process::Command,
};

use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::QString;
use serde::{Deserialize, Serialize};

use crate::{
    audio::Profile,
    copia::{self, Ajustes},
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
        // Versión nueva hallada (vacío si no hay), si se puede instalar desde aquí, y cómo va.
        #[qproperty(QString, update_version)]
        #[qproperty(bool, update_installable)]
        #[qproperty(bool, update_busy)]
        #[qproperty(f64, update_progress)]
        // yt-dlp que se usa («2026.12.12», vacío si no se sabe aún), si es el que actualiza la app, lo
        // último que dijo el botón «Actualizar» y si está trabajando.
        #[qproperty(QString, ytdlp_version)]
        #[qproperty(bool, ytdlp_propio)]
        #[qproperty(QString, ytdlp_estado)]
        #[qproperty(bool, ytdlp_ocupado)]
        // Buscador de auriculares (`autoeq.rs`): los modelos hallados (JSON de `[autoeq::Modelo]`; vacío,
        // sin buscar), el motivo si algo falla y si está trabajando.
        #[qproperty(QString, auriculares_hallados)]
        #[qproperty(QString, auriculares_estado)]
        #[qproperty(bool, auriculares_ocupado)]
        // Llevarse los ajustes (`copia.rs`): las copias de otros equipos en la carpeta compartida (JSON de
        // `[copia::Copia]`), si se está leyendo o escribiendo una y si la última traída se puede deshacer.
        #[qproperty(QString, copias)]
        #[qproperty(bool, copia_ocupada)]
        #[qproperty(bool, copia_deshacer)]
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

        /// Mira si hay una versión más nueva en GitHub (`update_version`). `sola`: la pide la app al
        /// abrirse; como mucho una vez al día y sin avisar de los fallos.
        #[qinvokable]
        fn comprobar_actualizacion(self: Pin<&mut AppSettings>, sola: bool);

        /// Baja e instala la versión hallada. Termina con `actualizacion_lista` (hay que cerrar la
        /// app: se vuelve a abrir sola, sonando si `sonando`) o con `actualizacion_fallida`.
        #[qinvokable]
        fn instalar_actualizacion(self: Pin<&mut AppSettings>, sonando: bool);

        #[qsignal]
        fn actualizacion_lista(self: Pin<&mut AppSettings>);

        #[qsignal]
        fn actualizacion_fallida(self: Pin<&mut AppSettings>, mensaje: QString);

        /// Borra la versión anterior, guardada por si la nueva no arrancaba.
        #[qinvokable]
        fn limpiar_actualizacion(self: &AppSettings);

        /// Averigua qué versión de yt-dlp se usa (`ytdlp_version`).
        #[qinvokable]
        fn mirar_ytdlp(self: Pin<&mut AppSettings>);

        /// Baja el último yt-dlp si hay uno más nuevo. Termina con `ytdlp_estado`.
        #[qinvokable]
        fn actualizar_ytdlp(self: Pin<&mut AppSettings>);

        /// Hay un yt-dlp nuevo en uso.
        #[qsignal]
        fn ytdlp_cambiado(self: Pin<&mut AppSettings>);

        /// Busca un modelo de auriculares en AutoEq; vacío, olvida la búsqueda. Termina con
        /// `auriculares_hallados`.
        #[qinvokable]
        fn buscar_auriculares(self: Pin<&mut AppSettings>, texto: &QString);

        /// Baja la corrección de una medición (su `ruta`). Termina con `correccion_lista`.
        #[qinvokable]
        fn bajar_correccion(self: Pin<&mut AppSettings>, ruta: &QString);

        /// Busca copias de otros equipos en la carpeta compartida (`copias`).
        #[qinvokable]
        fn mirar_copias(self: Pin<&mut AppSettings>);

        /// Guarda una copia de los ajustes en `destino` o, si está vacío, en la carpeta compartida. Termina
        /// con `copia_hecha`.
        #[qinvokable]
        fn guardar_copia(self: Pin<&mut AppSettings>, destino: &QString);

        /// Aplica la copia de la ruta `origen`. Termina con `copia_hecha`.
        #[qinvokable]
        fn traer_copia(self: Pin<&mut AppSettings>, origen: &QString);

        /// Deja los ajustes como estaban antes de `traer_copia`.
        #[qinvokable]
        fn deshacer_copia(self: Pin<&mut AppSettings>);

        /// Resultado: el aviso, si es un error, si los ajustes han cambiado y si es por una copia traída.
        #[qsignal]
        fn copia_hecha(self: Pin<&mut AppSettings>, mensaje: QString, error: bool, cambiados: bool, traida: bool);

        /// La corrección pedida (JSON de `autoeq::Correccion`).
        #[qsignal]
        fn correccion_lista(self: Pin<&mut AppSettings>, ruta: QString, correccion: QString);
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
pub fn write_atomic(path: &std::path::Path, text: &str) -> std::io::Result<()> {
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
    update_version: QString,
    update_installable: bool,
    update_busy: bool,
    update_progress: f64,
    nueva: crate::actualizar::Nueva,
    ytdlp_version: QString,
    ytdlp_propio: bool,
    ytdlp_estado: QString,
    ytdlp_ocupado: bool,
    auriculares_hallados: QString,
    auriculares_estado: QString,
    auriculares_ocupado: bool,
    /// Cambia con cada búsqueda o descarga de una corrección; descarta las respuestas viejas.
    auriculares_token: u64,
    copias: QString,
    copia_ocupada: bool,
    copia_deshacer: bool,
    vistas: BTreeMap<String, String>,
    /// Sobrescrituras en memoria solo para pruebas (`--set-vista`); no se guardan ni pisan disco.
    vistas_sesion: BTreeMap<String, String>,
    opciones: BTreeMap<String, String>,
}

impl Default for AppSettingsRust {
    fn default() -> Self {
        let stored = load();
        crate::historia::set_carpeta_compartida(
            stored.opciones.get("historiaCarpeta").map(String::as_str).unwrap_or(""),
            false,
        );
        crate::oidas::set_tope(stored.opciones.get("guardarOido").map(String::as_str).unwrap_or(""), false);
        apply_output(&stored.opciones);
        apply_engine(&stored.opciones);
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
            update_version: QString::default(),
            update_installable: false,
            update_busy: false,
            update_progress: 0.0,
            nueva: Default::default(),
            ytdlp_version: QString::default(),
            ytdlp_propio: false,
            ytdlp_estado: QString::default(),
            ytdlp_ocupado: false,
            auriculares_hallados: QString::default(),
            auriculares_estado: QString::default(),
            auriculares_ocupado: false,
            auriculares_token: 0,
            copias: QString::default(),
            copia_ocupada: false,
            copia_deshacer: false,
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

    fn comprobar_actualizacion(mut self: Pin<&mut Self>, sola: bool) {
        if *self.update_busy() {
            return;
        }
        if !sola {
            self.as_mut().set_update_status(QString::from(&crate::i18n::t("Comprobando actualizaciones…")));
        }
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            // Sola, una vez al día y sin decir nada si no hay red o no hay nada nuevo.
            if sola && !crate::actualizar::toca() {
                return;
            }
            let hallada = crate::actualizar::busca();
            let _ = qt.queue(move |mut settings| {
                let actual = env!("CARGO_PKG_VERSION");
                let (nueva, estado) = match hallada {
                    Ok(Some(nueva)) => {
                        let estado = crate::i18n::tf("Hay una versión nueva disponible: {0}", &[&nueva.version]);
                        (nueva, estado)
                    }
                    Ok(None) => (Default::default(), crate::i18n::tf("Ya tienes la última versión ({0}).", &[actual])),
                    Err(error) => {
                        eprintln!("actualizar: {error}");
                        (Default::default(), crate::i18n::t("No se pudo comprobar si hay actualizaciones."))
                    }
                };
                settings.as_mut().set_update_version(QString::from(&nueva.version));
                settings.as_mut().set_update_url(QString::from(&nueva.pagina));
                settings.as_mut().set_update_installable(nueva.archivo.is_some());
                if !sola || !nueva.version.is_empty() {
                    settings.as_mut().set_update_status(QString::from(&estado));
                }
                settings.as_mut().rust_mut().nueva = nueva;
            });
        });
    }

    fn instalar_actualizacion(mut self: Pin<&mut Self>, sonando: bool) {
        if *self.update_busy() || self.nueva.archivo.is_none() {
            return;
        }
        self.as_mut().set_update_busy(true);
        self.as_mut().set_update_progress(0.0);
        self.as_mut().set_update_status(QString::from(&crate::i18n::t("Descargando la versión nueva…")));
        let nueva = self.nueva.clone();
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let hilo = qt.clone();
            let avance = move |parte: f64| {
                let _ = hilo.queue(move |mut settings| {
                    settings.as_mut().set_update_progress(parte);
                    if parte >= 1.0 {
                        settings.set_update_status(QString::from(&crate::i18n::t("Instalando…")));
                    }
                });
            };
            let hecha = crate::actualizar::instala(&nueva, sonando, &avance);
            let _ = qt.queue(move |mut settings| match hecha {
                Ok(()) => settings.actualizacion_lista(),
                Err(error) => {
                    settings.as_mut().set_update_busy(false);
                    settings.as_mut().set_update_status(QString::from(&error));
                    settings.actualizacion_fallida(QString::from(&error));
                }
            });
        });
    }

    fn limpiar_actualizacion(&self) {
        std::thread::spawn(crate::actualizar::limpia);
    }

    fn mirar_ytdlp(self: Pin<&mut Self>) {
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let (version, propio) = crate::ytdlp::en_uso();
            let _ = qt.queue(move |mut settings| {
                settings.as_mut().set_ytdlp_version(QString::from(&version));
                settings.set_ytdlp_propio(propio);
            });
        });
    }

    fn actualizar_ytdlp(mut self: Pin<&mut Self>) {
        if *self.ytdlp_ocupado() {
            return;
        }
        self.as_mut().set_ytdlp_ocupado(true);
        self.as_mut().set_ytdlp_estado(QString::from(&crate::i18n::t("Buscando la última versión…")));
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let (mensaje, cambio) = crate::ytdlp::actualiza().unwrap_or_else(|error| (error, false));
            let _ = qt.queue(move |mut settings| {
                settings.as_mut().set_ytdlp_ocupado(false);
                settings.as_mut().set_ytdlp_estado(QString::from(&mensaje));
                settings.as_mut().mirar_ytdlp();
                if cambio {
                    settings.ytdlp_cambiado();
                }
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
            "normalizar" => crate::audio::set_normalize(valor_str != "no"),
            "fundido" => crate::audio::set_crossfade(&valor_str),
            "reanudar" => crate::reanudar::set_modo(&valor_str),
            "alAcabar" => crate::player::set_seguir(&valor_str),
            "dj" => crate::dj::set_manera(&valor_str),
            "djCada" => crate::dj::set_cada(&valor_str),
            "guardarOido" => {
                let valor = valor_str.clone();
                std::thread::spawn(move || crate::oidas::set_tope(&valor, true));
            }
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
        if matches!(clave_str.as_str(), "ecualizador" | "ecualizadorBandas" | "amplificador" | "auriculares")
            || clave_str.starts_with(OUTPUT_EFFECTS)
        {
            apply_effects(&self.opciones);
        }
        if matches!(clave_str.as_str(), "salida" | "salidaNombre") {
            apply_output(&self.opciones);
        }
        let revision = *self.revision() + 1;
        self.as_mut().set_revision(revision);
        self.save();
    }

    fn buscar_auriculares(mut self: Pin<&mut Self>, texto: &QString) {
        let token = self.auriculares_token + 1;
        self.as_mut().rust_mut().auriculares_token = token;
        self.as_mut().set_auriculares_estado(QString::default());
        let texto = texto.to_string();
        if texto.trim().is_empty() {
            self.as_mut().set_auriculares_hallados(QString::default());
            self.set_auriculares_ocupado(false);
            return;
        }
        self.as_mut().set_auriculares_ocupado(true);
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let hallados = crate::autoeq::indice().map(|indice| crate::autoeq::busca(&indice, &texto));
            let _ = qt.queue(move |mut settings| {
                if settings.auriculares_token != token {
                    return;
                }
                settings.as_mut().set_auriculares_ocupado(false);
                let (json, estado) = match hallados {
                    Ok(hallados) => (serde_json::to_string(&hallados).unwrap_or_default(), String::new()),
                    Err(error) => (String::new(), error),
                };
                settings.as_mut().set_auriculares_hallados(QString::from(&json));
                settings.set_auriculares_estado(QString::from(&estado));
            });
        });
    }

    fn bajar_correccion(mut self: Pin<&mut Self>, ruta: &QString) {
        let token = self.auriculares_token + 1;
        self.as_mut().rust_mut().auriculares_token = token;
        self.as_mut().set_auriculares_estado(QString::default());
        self.as_mut().set_auriculares_ocupado(true);
        let ruta = ruta.to_string();
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let bajada = crate::autoeq::baja(&ruta);
            let _ = qt.queue(move |mut settings| {
                if settings.auriculares_token != token {
                    return;
                }
                settings.as_mut().set_auriculares_ocupado(false);
                match bajada {
                    Ok(correccion) => {
                        let json = serde_json::to_string(&correccion).unwrap_or_default();
                        settings.correccion_lista(QString::from(&ruta), QString::from(&json));
                    }
                    Err(error) => settings.set_auriculares_estado(QString::from(&error)),
                }
            });
        });
    }

    /// Los ajustes de ahora, para una copia. Lo que no viaja lo quita `copia`.
    fn ajustes(&self) -> Ajustes {
        Ajustes {
            skin: self.skin().to_string(),
            mascota: self.mascota().to_string(),
            decorado: self.decorado().to_string(),
            vistas: self.vistas.clone(),
            opciones: self.opciones.clone(),
            ..Default::default()
        }
    }

    /// Pone unos ajustes que vienen de una copia y deja como están los propios de este equipo.
    fn pon_ajustes(mut self: Pin<&mut Self>, nuevos: Ajustes) {
        {
            let mut rust = self.as_mut().rust_mut();
            rust.opciones.retain(|clave, _| !copia::viaja(clave));
            rust.opciones.extend(nuevos.opciones);
            rust.vistas = nuevos.vistas;
        }
        apply_engine(&self.opciones);
        self.as_mut().set_skin(QString::from(if nuevos.skin.is_empty() { "vidrio" } else { &nuevos.skin }));
        self.as_mut().set_mascota(QString::from(&nuevos.mascota));
        self.as_mut().set_decorado(QString::from(&nuevos.decorado));
        self.as_mut().recargar_skins();
        let revision = *self.revision() + 1;
        self.as_mut().set_revision(revision);
        self.save();
    }

    fn mirar_copias(self: Pin<&mut Self>) {
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let copias = crate::historia::carpeta_compartida_actual()
                .zip(crate::historia::este_equipo())
                .map(|(carpeta, equipo)| copia::lista(&carpeta, &equipo.id))
                .unwrap_or_default();
            let json = serde_json::to_string(&copias).unwrap_or_default();
            let deshacer = config_root().is_some_and(|raiz| copia::se_puede_deshacer(&raiz));
            let _ = qt.queue(move |mut settings| {
                settings.as_mut().set_copias(QString::from(&json));
                settings.set_copia_deshacer(deshacer);
            });
        });
    }

    /// Hace algo con una copia en un hilo: `trabajo` da el aviso y, si cambian, los ajustes por poner.
    fn con_copia(mut self: Pin<&mut Self>, traer: bool, trabajo: impl FnOnce(&std::path::Path) -> Result<(String, Option<Ajustes>), String> + Send + 'static) {
        if *self.copia_ocupada() {
            return;
        }
        self.as_mut().set_copia_ocupada(true);
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let resultado = config_root().ok_or_else(String::new).and_then(|raiz| trabajo(&raiz));
            let _ = qt.queue(move |mut settings| {
                settings.as_mut().set_copia_ocupada(false);
                match resultado {
                    Ok((mensaje, ajustes)) => {
                        let cambiados = ajustes.is_some();
                        if let Some(ajustes) = ajustes {
                            settings.as_mut().pon_ajustes(ajustes);
                        }
                        settings.as_mut().copia_hecha(QString::from(&mensaje), false, cambiados, traer);
                        settings.mirar_copias();
                    }
                    Err(error) => settings.copia_hecha(QString::from(&error), true, false, traer),
                }
            });
        });
    }

    fn guardar_copia(self: Pin<&mut Self>, destino: &QString) {
        let destino = destino.to_string();
        let mut ajustes = self.ajustes();
        self.con_copia(false, move |raiz| {
            let sin_carpeta = || crate::i18n::t("No se ha podido escribir la copia. Comprueba la carpeta y el espacio.");
            let equipo = crate::historia::este_equipo().ok_or_else(sin_carpeta)?;
            let ruta = if destino.is_empty() {
                let carpeta = crate::historia::carpeta_compartida_actual().filter(|dir| dir.is_dir()).ok_or_else(sin_carpeta)?;
                carpeta.join(copia::nombre_de(&equipo.id))
            } else {
                PathBuf::from(crate::historia::normalizar_ruta(&destino)).with_extension("zip")
            };
            (ajustes.equipo, ajustes.tipo) = (equipo.id, equipo.tipo);
            ajustes.mio = crate::mias::todo();
            copia::guarda(&ruta, raiz, ajustes)?;
            Ok((crate::i18n::t("Copia de los ajustes guardada"), None))
        });
    }

    fn traer_copia(self: Pin<&mut Self>, origen: &QString) {
        let ruta = crate::historia::normalizar_ruta(&origen.to_string());
        let antes = self.ajustes();
        self.con_copia(true, move |raiz| {
            let lo_de_aqui = antes.opciones.clone();
            let mut ajustes = copia::trae(std::path::Path::new(&ruta), raiz, antes)?;
            copia::respeta_lo_suyo(&mut ajustes.opciones, &lo_de_aqui);
            // Las etiquetas y las listas se suman: nunca sustituyen a las de aquí.
            copia::apunta_mio(raiz, crate::mias::fusiona(std::mem::take(&mut ajustes.mio)));
            Ok((crate::i18n::t("Ajustes traídos"), Some(ajustes)))
        });
    }

    fn deshacer_copia(self: Pin<&mut Self>) {
        self.con_copia(false, |raiz| {
            let (mut ajustes, entero) = copia::deshace(raiz)?;
            crate::mias::quita(&std::mem::take(&mut ajustes.mio));
            let mensaje = if entero { crate::i18n::t("Todo como estaba") } else { crate::i18n::t("Algo no se ha podido devolver: sigue guardado. Vuelve a pulsar «Deshacer».") };
            Ok((mensaje, Some(ajustes)))
        });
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

/// Pasa a cada pieza de Rust las opciones que le tocan y que pueden venir de otro equipo.
fn apply_engine(opciones: &BTreeMap<String, String>) {
    let get = |key: &str| opciones.get(key).map(String::as_str).unwrap_or("");
    crate::daemon::set_enabled(get("ytdlp") != "no");
    crate::resolver::set_premium(get("calidad") == "premium");
    crate::history::set_enabled(get("historial") != "no");
    crate::historia::set_activa(get("historia") != "no");
    crate::library::set_explorar_youtube(get("explorarFuente") == "youtube");
    crate::audio::set_normalize(get("normalizar") != "no");
    crate::audio::set_crossfade(get("fundido"));
    crate::reanudar::set_modo(get("reanudar"));
    crate::i18n::set_lang(opciones.get("idioma").map(String::as_str).unwrap_or("es"));
    crate::player::set_seguir(get("alAcabar"));
    crate::dj::set_manera(get("dj"));
    crate::dj::set_cada(get("djCada"));
    apply_effects(opciones);
}

/// Carpeta de la configuración (`<config>/musicplayer`).
fn config_root() -> Option<PathBuf> {
    dirs::config_dir().map(|dir| dir.join("musicplayer"))
}

/// Prefijo de la opción con el ecualizador propio de una salida (detrás, su id de mpv): JSON con `usa` y
/// las mismas claves que el general.
const OUTPUT_EFFECTS: &str = "ecualizadorSalida:";

/// Pasa al motor de audio los ecualizadores elegidos, el general y los de cada salida (los aplica
/// `Player`).
fn apply_effects(opciones: &BTreeMap<String, String>) {
    let get = |key: &str| opciones.get(key).map(String::as_str).unwrap_or("");
    let general = Profile::new(get("ecualizador"), get("ecualizadorBandas"), get("amplificador"), get("auriculares"));
    crate::audio::configure(general, output_profiles(opciones));
}

/// Los ecualizadores propios de las salidas que lo usan.
fn output_profiles(opciones: &BTreeMap<String, String>) -> HashMap<String, Profile> {
    opciones
        .iter()
        .filter_map(|(clave, valor)| {
            let salida = clave.strip_prefix(OUTPUT_EFFECTS)?;
            let suyo: serde_json::Value = serde_json::from_str(valor).ok()?;
            let get = |key: &str| suyo.get(key).and_then(serde_json::Value::as_str).unwrap_or("");
            (suyo.get("usa")?.as_bool()?).then(|| {
                (salida.to_owned(), Profile::new(get("ecualizador"), get("ecualizadorBandas"), get("amplificador"), get("auriculares")))
            })
        })
        .collect()
}

/// La salida elegida (`salida`, con su nombre en `salidaNombre`). La aplica `Player.aplicaSalida`.
fn apply_output(opciones: &BTreeMap<String, String>) {
    let get = |key: &str| opciones.get(key).map(String::as_str).unwrap_or("");
    crate::salidas::elige(get("salida"), get("salidaNombre"));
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

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn el_ecualizador_de_una_salida_solo_si_lo_usa() {
        let opciones = BTreeMap::from([
            ("ecualizadorSalida:coreaudio/B".to_owned(), r#"{"usa":true,"ecualizador":"si","ecualizadorBandas":"3"}"#.to_owned()),
            ("ecualizadorSalida:auto".to_owned(), r#"{"usa":false,"ecualizador":"si","ecualizadorBandas":"5"}"#.to_owned()),
            ("ecualizadorSalida:roto".to_owned(), "x".to_owned()),
            ("ecualizadorBandas".to_owned(), "1".to_owned()),
        ]);
        let perfiles = output_profiles(&opciones);
        assert_eq!(perfiles.len(), 1);
        assert_eq!(perfiles["coreaudio/B"].gains, [3.0]);
    }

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
    fn trae_la_skin_clara_papel() {
        assert!(BUILTIN_SKINS.iter().any(|(id, _)| *id == "papel"));
    }
}
