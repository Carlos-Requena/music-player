//! Cliente mínimo de la API interna de YouTube Music (InnerTube), sin sesión.
//!
//! Solo extrae lo que la interfaz necesita: zonas de elementos para explorar y la
//! cola de reproducción de una canción, álbum o playlist. Las respuestas de InnerTube
//! son árboles muy profundos y cambian a menudo, así que se recorren buscando los
//! "renderers" por nombre en vez de fijar rutas completas.

use serde::{Deserialize, Serialize};
use serde_json::{json, Value};

const ENDPOINT: &str = "https://music.youtube.com/youtubei/v1";
pub const USER_AGENT: &str = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 \
     (KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36";
pub const CLIENT_VERSION: &str = "1.20251101.01.00";

/// Filtros de búsqueda (parámetro `params` de InnerTube).
const SEARCH_ARTISTS: &str = "EgWKAQIgAWoMEA4QChADEAQQCRAF";
const SEARCH_SONGS: &str = "EgWKAQIIAWoMEA4QChADEAQQCRAF";
const SEARCH_ALBUMS: &str = "EgWKAQIYAWoMEA4QChADEAQQCRAF";
const SEARCH_PLAYLISTS: &str = "EgeKAQQoAEABagwQDhAKEAMQBBAJEAU%3D";

pub type Result<T> = std::result::Result<T, String>;

/// Cliente HTTP de toda la app (catálogo, vía rápida, letra, historial, Last.fm). Guarda unos
/// segundos las conexiones abiertas y las reutiliza: `ureq::get` y `ureq::post` crean un cliente
/// de un solo uso, y cada petición pagaba una conexión TLS nueva (~50–150 ms).
pub fn http() -> &'static ureq::Agent {
    static AGENT: std::sync::LazyLock<ureq::Agent> = std::sync::LazyLock::new(ureq::Agent::new_with_defaults);
    &AGENT
}

/// Elemento navegable: canción, álbum o playlist.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct Item {
    pub title: String,
    pub subtitle: String,
    pub thumb: String,
    /// "song", "album" o "playlist".
    pub kind: String,
    pub video_id: String,
    pub browse_id: String,
    pub playlist_id: String,
}

/// Grupo de elementos con título ("Selecciones rápidas", "Novedades"…).
#[derive(Clone, Debug, Default, Serialize, Deserialize)]
#[serde(default)]
pub struct Zone {
    /// Lo que distingue a la fila de las demás de Inicio (`clave_de_fila`); vacía en las otras páginas.
    #[serde(skip_serializing_if = "String::is_empty")]
    pub clave: String,
    pub titulo: String,
    pub items: Vec<Item>,
}

/// Pista de la cola de reproducción.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct Track {
    pub title: String,
    pub artist: String,
    pub album: String,
    pub thumb: String,
    pub video_id: String,
    pub duration: f64,
    /// Su fila en una playlist propia: hace falta para quitarla (la misma canción puede estar dos
    /// veces). Vacío en lo demás.
    #[serde(skip_serializing_if = "String::is_empty")]
    pub set_video_id: String,
    /// Tramo de la cola al que pertenece («2024-11», un mes; «2026-12-21», la semana de ese día): lleva su
    /// etiqueta encima. Vacío en lo demás.
    #[serde(skip_serializing_if = "String::is_empty")]
    pub seccion: String,
    /// La ha metido el DJ (`dj.rs`), y por qué.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub invitada: Option<crate::dj::Invitada>,
    /// El `videoId` que se eligió, si suena la edición de aquí en su lugar (`ediciones.rs`). Vacío en lo demás.
    #[serde(skip_serializing_if = "String::is_empty")]
    pub edicion_de: String,
}

impl Track {
    /// Suena con otra edición (`ediciones.rs`): conserva su título y recuerda la que se eligió.
    pub fn pasa_a(&mut self, video_id: &str) {
        let elegida = if self.edicion_de.is_empty() { self.video_id.clone() } else { std::mem::take(&mut self.edicion_de) };
        // Volver a la elegida no es una sustitución.
        self.edicion_de = if elegida == video_id { String::new() } else { elegida };
        self.video_id = video_id.to_owned();
    }
}

/// Dónde se piden las cosas. Depuración: `MUSICPLAYER_DEBUG_API=http://127.0.0.1:puerto` usa un
/// servidor de pruebas (probar las playlists sin tocar ninguna cuenta); solo vale en este equipo,
/// porque las peticiones llevan la sesión.
fn endpoint() -> &'static str {
    static BASE: std::sync::LazyLock<String> = std::sync::LazyLock::new(|| {
        std::env::var("MUSICPLAYER_DEBUG_API").ok().filter(|url| local_api(url)).unwrap_or_else(|| ENDPOINT.to_owned())
    });
    &BASE
}

fn local_api(url: &str) -> bool {
    url.strip_prefix("http://127.0.0.1:").is_some_and(|port| port.parse::<u16>().is_ok())
}

fn post(endpoint: &str, body: Value) -> Result<Value> {
    post_as(endpoint, body, true)
}

/// Como `post`; con `session` falso, la petición va sin la cuenta aunque haya sesión.
fn post_as(endpoint: &str, body: Value, session: bool) -> Result<Value> {
    post_client(endpoint, body, session, Value::Null)
}

/// Como `post_as`, con campos de más en `context.client` (p. ej. la zona horaria).
fn post_client(endpoint: &str, mut body: Value, session: bool, extra: Value) -> Result<Value> {
    body["context"] = json!({
        "client": { "clientName": "WEB_REMIX", "clientVersion": CLIENT_VERSION, "hl": "es", "gl": "ES" }
    });
    if let Value::Object(campos) = extra {
        for (clave, valor) in campos {
            body["context"]["client"][clave] = valor;
        }
    }
    let mut request = http().post(format!("{}/{endpoint}?prettyPrint=false", self::endpoint()))
        .header("User-Agent", USER_AGENT)
        .header("Origin", "https://music.youtube.com");
    // Con sesión, las mismas peticiones devuelven el contenido de la cuenta.
    let headers = if session { crate::account::with_session(|session| session.headers()) } else { None };
    let signed = headers.is_some();
    if let Some((cookie, authorization)) = headers {
        request = request
            .header("Cookie", cookie)
            .header("Authorization", authorization)
            .header("X-Origin", "https://music.youtube.com")
            .header("X-Goog-AuthUser", "0");
    }
    let mut response = request.send_json(&body).map_err(|error| {
        if signed && matches!(error, ureq::Error::StatusCode(401 | 403)) {
            eprintln!("ytm/{endpoint}: {error} (sesión caducada)");
            "Tu sesión de YouTube Music ha caducado. Vuelve a iniciar sesión en Opciones › Cuenta.".to_owned()
        } else {
            eprintln!("ytm/{endpoint}: {error}");
            crate::i18n::t("YouTube Music no responde. Prueba otra vez en un momento.")
        }
    })?;
    let json: Value = response
        .body_mut()
        .with_config()
        .limit(32 * 1024 * 1024)
        .read_json()
        .map_err(|error| {
            eprintln!("ytm/{endpoint}: respuesta ilegible: {error}");
            crate::i18n::t("YouTube Music no responde. Prueba otra vez en un momento.")
        })?;
    if signed && matches!(json.pointer("/error/code").and_then(Value::as_i64), Some(401 | 403)) {
        return Err("Tu sesión de YouTube Music ha caducado. Vuelve a iniciar sesión en Opciones › Cuenta.".to_owned());
    }
    Ok(json)
}

/// Estado de reproducción de una pista según el reproductor de YouTube Music (con la
/// sesión si la hay): `(status, motivo, tipo de vídeo, hay formatos)`. Para diagnosticar.
pub fn playability(video_id: &str) -> Result<(String, String, String, bool)> {
    let player = post("player", json!({ "videoId": video_id }))?;
    let status = &player["playabilityStatus"];
    Ok((
        status["status"].as_str().unwrap_or_default().to_owned(),
        status["reason"].as_str().unwrap_or_default().to_owned(),
        player["videoDetails"]["musicVideoType"].as_str().unwrap_or_default().to_owned(),
        player["streamingData"]["adaptiveFormats"].as_array().is_some_and(|formats| !formats.is_empty()),
    ))
    .inspect(|_| {
        // Detalle de los formatos de audio (sin URLs): ¿directos o cifrados?
        for format in player["streamingData"]["adaptiveFormats"].as_array().into_iter().flatten() {
            if format["mimeType"].as_str().is_some_and(|mime| mime.starts_with("audio")) {
                eprintln!(
                    "  itag {} {} kbps url:{} cifrada:{}",
                    format["itag"],
                    format["bitrate"].as_u64().unwrap_or(0) / 1000,
                    format.get("url").is_some(),
                    format.get("signatureCipher").is_some()
                );
            }
        }
        eprintln!("  serverAbrStreamingUrl: {}", player["streamingData"].get("serverAbrStreamingUrl").is_some());
    })
}

/// Direcciones con las que el reproductor de YouTube Music registra una escucha en la cuenta
/// (`history`): `(inicio, tiempo escuchado)`. Necesita la sesión.
pub fn tracking_urls(video_id: &str) -> Result<(String, String)> {
    let player = post("player", json!({ "videoId": video_id }))?;
    let tracking = &player["playbackTracking"];
    let url = |key: &str| tracking[key]["baseUrl"].as_str().unwrap_or_default().to_owned();
    let (playback, watchtime) = (url("videostatsPlaybackUrl"), url("videostatsWatchtimeUrl"));
    if playback.is_empty() || watchtime.is_empty() {
        return Err("YouTube Music no dio cómo registrar la escucha.".to_owned());
    }
    Ok((playback, watchtime))
}

/// Añade a la playlist propia `playlist_id` una canción (`video_id`) o todas las de otra
/// lista (`source_playlist`), como «Guardar en playlist» de YouTube Music. Si la canción ya
/// estaba, no la duplica y devuelve `Ok(false)`.
pub fn add_to_playlist(playlist_id: &str, video_id: &str, source_playlist: &str) -> Result<bool> {
    if crate::account::with_session(|_| ()).is_none() {
        return Err("Hace falta iniciar sesión para guardar en una playlist.".to_owned());
    }
    let action = if !video_id.is_empty() {
        json!({ "action": "ACTION_ADD_VIDEO", "addedVideoId": video_id, "dedupeOption": "DEDUPE_OPTION_CHECK" })
    } else {
        json!({ "action": "ACTION_ADD_PLAYLIST", "addedFullListId": source_playlist })
    };
    let edit = post("browse/edit_playlist", json!({ "playlistId": playlist_id, "actions": [action] }))?;
    match edit["status"].as_str() {
        Some(status) if status.contains("SUCCEEDED") => Ok(true),
        // Con DEDUPE_OPTION_CHECK, si ya estaba YouTube responde con un diálogo de
        // confirmación en vez de añadirla otra vez.
        _ if find(&edit, "confirmDialogRenderer").is_some() || find(&edit, "confirmDialogEndpoint").is_some() => Ok(false),
        Some(status) => Err(format!("YouTube Music no la guardó ({status}).")),
        None => Err("YouTube Music no la guardó.".to_owned()),
    }
}

/// Añade varias canciones a la playlist propia `playlist_id`. Las que ya están no se repiten.
pub fn add_tracks(playlist_id: &str, video_ids: &[String]) -> Result<()> {
    need_session("guardar en una playlist")?;
    for tanda in video_ids.chunks(LOTE) {
        let actions: Vec<Value> = tanda
            .iter()
            .map(|id| json!({ "action": "ACTION_ADD_VIDEO", "addedVideoId": id, "dedupeOption": "DEDUPE_OPTION_SKIP" }))
            .collect();
        edit(playlist_id, json!(actions), "YouTube Music no las guardó")?;
    }
    Ok(())
}

/// Cambios que caben en una sola petición.
const LOTE: usize = 100;

fn need_session(para: &str) -> Result<()> {
    if crate::account::with_session(|_| ()).is_none() {
        return Err(format!("Hace falta iniciar sesión para {para}."));
    }
    Ok(())
}

/// Privacidad de una playlist tal como la llama YouTube Music; lo que no se reconoce, privada.
fn privacy(value: &str) -> &'static str {
    match value {
        "PUBLIC" => "PUBLIC",
        "UNLISTED" => "UNLISTED",
        _ => "PRIVATE",
    }
}

/// Crea una playlist en la cuenta, con `video_ids` dentro, y devuelve su id.
pub fn create_playlist(title: &str, description: &str, privacidad: &str, video_ids: &[String]) -> Result<String> {
    need_session("crear una playlist")?;
    let answer = post("playlist/create", create_body(title, description, privacidad, video_ids))?;
    match string(answer.get("playlistId")) {
        id if !id.is_empty() => Ok(id),
        _ => Err("YouTube Music no creó la playlist.".to_owned()),
    }
}

fn create_body(title: &str, description: &str, privacidad: &str, video_ids: &[String]) -> Value {
    let mut body = json!({ "title": title, "description": description, "privacyStatus": privacy(privacidad) });
    if !video_ids.is_empty() {
        body["videoIds"] = json!(video_ids);
    }
    body
}

/// Cambios de una playlist propia. Lo que falta no se toca: así un dato que YouTube no dio (la
/// privacidad, por ejemplo) no se pisa con uno inventado.
#[derive(Clone, Debug, Default, Deserialize)]
#[serde(default)]
pub struct Changes {
    pub titulo: Option<String>,
    pub descripcion: Option<String>,
    pub privacidad: Option<String>,
}

/// Aplica `changes` a una playlist propia.
pub fn edit_playlist(playlist_id: &str, changes: &Changes) -> Result<()> {
    need_session("editar una playlist")?;
    let actions = edit_actions(changes);
    if actions.is_empty() {
        return Ok(());
    }
    edit(playlist_id, json!(actions), "YouTube Music no cambió la playlist")
}

fn edit_actions(changes: &Changes) -> Vec<Value> {
    [
        changes.titulo.as_ref().map(|title| json!({ "action": "ACTION_SET_PLAYLIST_NAME", "playlistName": title })),
        changes
            .descripcion
            .as_ref()
            .map(|description| json!({ "action": "ACTION_SET_PLAYLIST_DESCRIPTION", "playlistDescription": description })),
        changes.privacidad.as_ref().map(|value| json!({ "action": "ACTION_SET_PLAYLIST_PRIVACY", "playlistPrivacy": privacy(value) })),
    ]
    .into_iter()
    .flatten()
    .collect()
}

/// Quita de una playlist propia las filas de `tracks` (cada una con su `set_video_id`).
pub fn remove_from_playlist(playlist_id: &str, tracks: &[Track]) -> Result<()> {
    need_session("quitar canciones de una playlist")?;
    if tracks.is_empty() || tracks.iter().any(|track| track.set_video_id.is_empty()) {
        return Err("Esta canción no se puede quitar de la playlist.".to_owned());
    }
    for tanda in tracks.chunks(LOTE) {
        let actions: Vec<Value> = tanda
            .iter()
            .map(|t| json!({ "action": "ACTION_REMOVE_VIDEO", "removedVideoId": t.video_id, "setVideoId": t.set_video_id }))
            .collect();
        edit(playlist_id, json!(actions), "YouTube Music no la quitó")?;
    }
    Ok(())
}

/// Lleva las filas `rows` (`set_video_id`), en ese orden, justo delante de la fila `before`; con ella
/// vacía, al final.
pub fn move_in_playlist(playlist_id: &str, rows: &[String], before: &str) -> Result<()> {
    need_session("ordenar una playlist")?;
    for tanda in rows.chunks(LOTE) {
        edit(playlist_id, json!(move_actions(tanda, before)), "YouTube Music no cambió el orden")?;
    }
    Ok(())
}

fn move_actions(rows: &[String], before: &str) -> Vec<Value> {
    rows.iter()
        .map(|row| {
            let mut action = json!({ "action": "ACTION_MOVE_VIDEO_BEFORE", "setVideoId": row });
            if !before.is_empty() {
                action["movedSetVideoIdSuccessor"] = json!(before);
            }
            action
        })
        .collect()
}

fn edit(playlist_id: &str, actions: Value, fallo: &str) -> Result<()> {
    let answer = post("browse/edit_playlist", json!({ "playlistId": playlist_id, "actions": actions }))?;
    match answer["status"].as_str() {
        Some(status) if status.contains("SUCCEEDED") => Ok(()),
        status => Err(format!("{fallo} ({}).", status.unwrap_or("sin respuesta"))),
    }
}

/// Borra de la cuenta una playlist propia. No se puede deshacer.
pub fn delete_playlist(playlist_id: &str) -> Result<()> {
    need_session("borrar una playlist")?;
    post("playlist/delete", json!({ "playlistId": playlist_id })).map(|_| ())
}

/// Marca la canción `video_id` con «Me gusta» en la cuenta. Repetirlo no cambia nada.
pub fn like(video_id: &str) -> Result<()> {
    rate_target("videoId", video_id, "like/like", "Hace falta iniciar sesión para dar «Me gusta».", "No hay ninguna canción sonando.")
}

/// Quita el «Me gusta» de la canción `video_id` en la cuenta (la deja sin valorar, no en «No me
/// gusta»). Repetirlo no cambia nada.
pub fn remove_like(video_id: &str) -> Result<()> {
    rate_target("videoId", video_id, "like/removelike", "Hace falta iniciar sesión para quitar «Me gusta».", "No hay ninguna canción sonando.")
}

/// Marca la canción `video_id` con «No me gusta» en la cuenta. Quitarlo es `remove_like`.
pub fn dislike(video_id: &str) -> Result<()> {
    rate_target("videoId", video_id, "like/dislike", "Hace falta iniciar sesión para marcar «No me gusta».", "No hay ninguna canción sonando.")
}

/// Sigue (`on`) o deja de seguir al artista del canal `channel_id` (`Detail::canal`).
pub fn follow(channel_id: &str, on: bool) -> Result<()> {
    need_session("seguir a un artista")?;
    let endpoint = if on { "subscription/subscribe" } else { "subscription/unsubscribe" };
    post(endpoint, json!({ "channelIds": [channel_id] })).map(|_| ())
}

/// Artistas que sigue la cuenta.
pub fn followed_artists() -> Result<Vec<Item>> {
    need_session("ver a quién sigues")?;
    let mut page = post("browse", json!({ "browseId": "FEmusic_library_corpus_artists" }))?;
    let mut artists: Vec<Item> = Vec::new();
    // De 25 en 25.
    for _ in 0..20 {
        let mut rows = Vec::new();
        find_all(&page, "musicResponsiveListItemRenderer", &mut rows);
        artists.extend(rows.into_iter().filter_map(followed_artist));
        let Some(token) = find(&page, "nextContinuationData").map(|data| string(data.get("continuation"))).filter(|t| !t.is_empty()) else { break };
        page = post("browse", json!({ "continuation": token }))?;
    }
    Ok(artists)
}

fn followed_artist(row: &Value) -> Option<Item> {
    let browse_id = string(row.pointer("/navigationEndpoint/browseEndpoint/browseId"));
    let title = text(row.pointer("/flexColumns/0/musicResponsiveListItemFlexColumnRenderer/text"));
    let id = browse_id.trim_start_matches("MPLA").to_owned();
    (id.starts_with("UC") && !title.is_empty()).then(|| Item { title, thumb: thumb(row), kind: "artist".to_owned(), browse_id: id, ..Item::default() })
}

/// Discos (álbumes, singles y EP) de la página de un artista, de cada fila los más nuevos primero.
pub fn releases(browse_id: &str) -> Result<Vec<Item>> {
    let page = post("browse", json!({ "browseId": browse_id }))?;
    Ok(own_releases(zones(&page)))
}

/// De las filas de la página de un artista, las suyas: las primeras con discos con su año. Más abajo, en
/// «Destacado en», hay discos de otros.
fn own_releases(zones: Vec<Zone>) -> Vec<Item> {
    let with_year = |item: &Item| item.subtitle.split(" • ").any(|part| part.trim().len() == 4 && part.trim().parse::<u32>().is_ok());
    zones.into_iter().flat_map(|zone| zone.items).filter(|item| item.kind == "album" && with_year(item)).collect()
}

/// Guarda el álbum (su `playlistId`, p. ej. `OLAK5uy_...`) en la biblioteca de la cuenta.
pub fn save_album(playlist_id: &str) -> Result<()> {
    rate_target(
        "playlistId",
        playlist_id,
        "like/like",
        "Hace falta iniciar sesión para guardar álbumes en tu biblioteca.",
        "Este álbum no tiene lista asociada.",
    )
}

/// Quita un álbum guardado de la biblioteca de la cuenta.
pub fn remove_album(playlist_id: &str) -> Result<()> {
    rate_target(
        "playlistId",
        playlist_id,
        "like/removelike",
        "Hace falta iniciar sesión para quitar álbumes de tu biblioteca.",
        "Este álbum no tiene lista asociada.",
    )
}

fn rate_target(key: &str, id: &str, endpoint: &str, sin_sesion: &str, vacio: &str) -> Result<()> {
    if crate::account::with_session(|_| ()).is_none() {
        return Err(sin_sesion.to_owned());
    }
    if id.is_empty() {
        return Err(vacio.to_owned());
    }
    post(endpoint, json!({ "target": { key: id } }))?;
    Ok(())
}

/// Primera aparición de `key` en profundidad.
fn find<'a>(value: &'a Value, key: &str) -> Option<&'a Value> {
    match value {
        Value::Object(map) => map
            .get(key)
            .or_else(|| map.values().find_map(|child| find(child, key))),
        Value::Array(list) => list.iter().find_map(|child| find(child, key)),
        _ => None,
    }
}

/// Todas las apariciones de `key`, en orden de documento.
fn find_all<'a>(value: &'a Value, key: &str, out: &mut Vec<&'a Value>) {
    match value {
        Value::Object(map) => {
            for (name, child) in map {
                if name == key {
                    out.push(child);
                }
                find_all(child, key, out);
            }
        }
        Value::Array(list) => list.iter().for_each(|child| find_all(child, key, out)),
        _ => {}
    }
}

/// Une los fragmentos `runs[].text` de un texto con formato.
fn text(value: Option<&Value>) -> String {
    value
        .and_then(|v| v.get("runs"))
        .and_then(Value::as_array)
        .map(|runs| {
            runs.iter()
                .filter_map(|run| run.get("text").and_then(Value::as_str))
                .collect()
        })
        .unwrap_or_default()
}

fn string(value: Option<&Value>) -> String {
    value.and_then(Value::as_str).unwrap_or_default().to_owned()
}

/// URL de la miniatura más grande, pidiendo 544 px a los servidores de carátulas.
fn thumb(value: &Value) -> String {
    let url = find(value, "thumbnails")
        .and_then(Value::as_array)
        .and_then(|list| list.last())
        .map(|last| string(last.get("url")))
        .unwrap_or_default();
    match url.rfind("=w") {
        Some(at) if url.contains("googleusercontent.com") => {
            format!("{}=w544-h544-l90-rj", &url[..at])
        }
        _ => url,
    }
}

/// Carátula de la cabecera de un álbum o playlist. No vale `thumb(header)`: las claves se
/// recorren en orden alfabético y `straplineThumbnail` (la foto del artista) va antes.
fn header_thumb(header: &Value) -> String {
    thumb(header.get("thumbnail").unwrap_or(header))
}

fn kind_of(page_type: &str) -> &'static str {
    match page_type {
        "MUSIC_PAGE_TYPE_ALBUM" => "album",
        "MUSIC_PAGE_TYPE_PLAYLIST" => "playlist",
        "MUSIC_PAGE_TYPE_ARTIST" => "artist",
        _ => "",
    }
}

/// Convierte un `musicTwoRowItemRenderer` o `musicResponsiveListItemRenderer` en `Item`.
/// Devuelve `None` para lo que aún no sabemos abrir (artistas, categorías…).
fn item(entry: &Value) -> Option<Item> {
    let (renderer, title, subtitle) = if let Some(two_row) = entry.get("musicTwoRowItemRenderer") {
        (two_row, text(two_row.get("title")), text(two_row.get("subtitle")))
    } else if let Some(row) = entry.get("musicResponsiveListItemRenderer") {
        let column = |index: usize| {
            text(row.pointer(&format!(
                "/flexColumns/{index}/musicResponsiveListItemFlexColumnRenderer/text"
            )))
        };
        (row, column(0), column(1))
    } else {
        return None;
    };

    let mut out = Item { title, subtitle, thumb: thumb(renderer), ..Item::default() };

    out.video_id = string(renderer.pointer("/playlistItemData/videoId"));
    if out.video_id.is_empty() {
        // En las filas de canción el enlace de reproducción cuelga del título.
        let watch = renderer
            .pointer("/navigationEndpoint/watchEndpoint")
            .or_else(|| find(renderer.get("flexColumns").unwrap_or(&Value::Null), "watchEndpoint"));
        out.video_id = string(watch.and_then(|w| w.get("videoId")));
    }

    if out.video_id.is_empty() {
        let browse = renderer.pointer("/navigationEndpoint/browseEndpoint")?;
        out.browse_id = string(browse.get("browseId"));
        out.kind = kind_of(&string(find(browse, "pageType"))).to_owned();
        out.playlist_id = string(
            find(renderer, "watchPlaylistEndpoint").and_then(|w| w.get("playlistId")),
        );
        if out.playlist_id.is_empty() && out.kind == "playlist" {
            out.playlist_id = out.browse_id.trim_start_matches("VL").to_owned();
        }
        let playable = matches!(out.kind.as_str(), "album" | "playlist") && !out.playlist_id.is_empty();
        if !playable && out.kind != "artist" {
            return None;
        }
    } else {
        out.kind = "song".to_owned();
    }

    (!out.title.is_empty()).then_some(out)
}

/// Extrae las zonas de una página (inicio, explorar, novedades, resultados de búsqueda).
fn zones(root: &Value) -> Vec<Zone> {
    let sections = find(root, "sectionListRenderer")
        .and_then(|list| list.get("contents"))
        .and_then(Value::as_array);
    let mut out = Vec::new();
    for section in sections.into_iter().flatten() {
        // Las páginas de la biblioteca envuelven la cuadrícula en un `itemSectionRenderer`.
        let section = section
            .pointer("/itemSectionRenderer/contents/0")
            .unwrap_or(section);
        let mut clave = String::new();
        let (entries, title) = if let Some(shelf) = section.get("musicCarouselShelfRenderer") {
            clave = clave_de_fila(shelf.get("header").unwrap_or(&Value::Null));
            (shelf.get("contents"), find(shelf.get("header").unwrap_or(&Value::Null), "title"))
        } else if let Some(grid) = section.get("gridRenderer") {
            (grid.get("items"), find(grid.get("header").unwrap_or(&Value::Null), "title"))
        } else if let Some(shelf) = section.get("musicShelfRenderer") {
            (shelf.get("contents"), shelf.get("title"))
        } else if let Some(shelf) = section.get("musicPlaylistShelfRenderer") {
            (shelf.get("contents"), None)
        } else {
            continue;
        };
        let items: Vec<Item> = entries
            .and_then(Value::as_array)
            .into_iter()
            .flatten()
            .filter_map(item)
            .collect();
        if !items.is_empty() {
            out.push(Zone { clave, titulo: text(title), items });
        }
    }
    out
}

/// Lo más estable que identifica una fila de Inicio, que el rótulo no es (cambia con el idioma y cuando YouTube
/// quiere): la página que abre su «Más» o, en las de «Reproducir todo», el número que YouTube da a esa clase de
/// fila. `shelfId` no vale: es distinto en cada petición. Vacía si no trae ninguna de las dos.
fn clave_de_fila(header: &Value) -> String {
    let pagina = find(header, "browseEndpoint").map(|e| string(e.get("browseId"))).unwrap_or_default();
    if !pagina.is_empty() {
        return format!("p:{pagina}");
    }
    let boton = find(header, "moreContentButton").and_then(|b| find(b, "clickTrackingParams")).and_then(Value::as_str);
    boton.and_then(clase_de_fila).map_or(String::new(), |clase| format!("n:{clase}"))
}

/// El campo 19.8 de un `clickTrackingParams` (protobuf en base64).
fn clase_de_fila(params: &str) -> Option<u64> {
    use base64::Engine;
    let limpio = params.replace("%3D", "=").replace('-', "+").replace('_', "/");
    let datos = base64::engine::general_purpose::STANDARD_NO_PAD.decode(limpio.trim_end_matches('=')).ok()?;
    let mensaje = campo(&datos, 19)?.1?;
    Some(campo(mensaje, 8)?.0)
}

/// El campo `cual` de un mensaje protobuf: su número o, si es de los que llevan largo, sus bytes.
fn campo(mut datos: &[u8], cual: u64) -> Option<(u64, Option<&[u8]>)> {
    fn numero(datos: &mut &[u8]) -> Option<u64> {
        let mut out = 0;
        for i in 0..10 {
            let (byte, resto) = datos.split_first()?;
            *datos = resto;
            out |= u64::from(byte & 0x7f) << (7 * i);
            if byte & 0x80 == 0 {
                return Some(out);
            }
        }
        None
    }
    while !datos.is_empty() {
        let etiqueta = numero(&mut datos)?;
        let (valor, bytes) = match etiqueta & 7 {
            0 => (numero(&mut datos)?, None),
            tipo @ (1 | 2 | 5) => {
                let largo = match tipo { 1 => 8, 5 => 4, _ => usize::try_from(numero(&mut datos)?).ok()? };
                let bytes = datos.get(..largo)?;
                datos = &datos[largo..];
                (largo as u64, Some(bytes))
            }
            _ => return None,
        };
        if etiqueta >> 3 == cual {
            return Some((valor, bytes));
        }
    }
    None
}

/// Pestaña «Relacionado» de una canción, como en YouTube Music: «También te puede interesar»
/// (canciones, que pasan a `tracks` para reproducirlas), «Listas recomendadas», «Artistas
/// similares» y «Más de <artista>» (en `zonas`). La página sale de la pestaña cuyo
/// `browseEndpoint` empieza por `MPTR` en la respuesta de `next`.
pub fn related(video_id: &str) -> Result<Detail> {
    let page = post("next", json!({ "videoId": video_id, "isAudioOnly": true }))?;
    let mut tabs = Vec::new();
    find_all(&page, "tabRenderer", &mut tabs);
    let browse_id = tabs
        .iter()
        .filter_map(|tab| tab.pointer("/endpoint/browseEndpoint/browseId").and_then(Value::as_str))
        .find(|id| id.starts_with("MPTR"))
        .ok_or_else(|| "YouTube Music no tiene relacionados para esta canción".to_owned())?;
    let mut zonas = zones(&post("browse", json!({ "browseId": browse_id }))?);
    let mut detail = Detail { kind: "related".to_owned(), ..Detail::default() };
    // La primera fila de solo canciones es la lista principal: se reproduce como un álbum.
    if let Some(at) = zonas.iter().position(|zone| all_songs(&zone.items)) {
        let songs = zonas.remove(at);
        detail.subtitle = songs.titulo.clone();
        detail.tracks = songs.items.into_iter().map(item_track).collect();
    }
    detail.zonas = zonas;
    Ok(detail)
}

/// Todos los elementos son canciones que se pueden reproducir (y hay alguno).
pub fn all_songs(items: &[Item]) -> bool {
    !items.is_empty() && items.iter().all(|item| item.kind == "song" && !item.video_id.is_empty())
}

/// Pista de la cola a partir de una canción de una zona. El subtítulo es «Canción • Artista •
/// Álbum • 3:45» o parte de eso: el artista es la primera parte que no es el tipo ni la duración, y
/// el álbum la siguiente que tampoco sea año ni conteo de reproducciones.
pub fn item_track(item: Item) -> Track {
    let parts: Vec<&str> = item.subtitle.split(" • ").map(str::trim).filter(|part| !part.is_empty()).collect();
    let clock = |part: &str| part.contains(':') && part.chars().all(|c| c.is_ascii_digit() || c == ':');
    let year = |part: &str| part.len() == 4 && part.chars().all(|c| c.is_ascii_digit());
    let views = |part: &str| {
        let lower = part.to_lowercase();
        lower.contains("reproduccion") || lower.contains("views") || lower.contains("visitas") || lower.contains("plays")
    };
    let mut useful = parts.iter().copied().filter(|part| {
        !clock(part)
            && !year(part)
            && !views(part)
            && !matches!(*part, "Canción" | "Vídeo" | "Video" | "Song" | "Episodio" | "Single" | "Álbum" | "Album" | "EP")
    });
    let artist = useful.next().unwrap_or_default().to_owned();
    let album = useful.next().unwrap_or_default().to_owned();
    Track {
        artist,
        album,
        duration: parts.iter().rev().find(|part| clock(part)).map_or(0.0, |part| seconds(part)),
        title: item.title,
        thumb: item.thumb,
        video_id: item.video_id,
        ..Track::default()
    }
}

/// Título de la zona de `recomendados`.
pub const RECOMENDADOS: &str = "Recomendados";

/// «Recomendados» de Explorar: las canciones que YouTube Music propone en su Inicio en filas
/// de canción («Selecciones rápidas», personalizadas con la sesión). Se reconocen por su forma y
/// no por su título, que cambia con el idioma: un carrusel en columnas (`numItemsPerColumn`) de
/// filas `musicResponsiveListItemRenderer`. «Vuelve a escucharlo» y las listas van en tarjetas y
/// no cuentan. Sin repetidas.
pub fn recomendados() -> Result<Zone> {
    let home = post("browse", json!({ "browseId": "FEmusic_home" }))?;
    let mut shelves = Vec::new();
    find_all(&home, "musicCarouselShelfRenderer", &mut shelves);
    let mut seen = std::collections::HashSet::new();
    let items = shelves
        .iter()
        .filter(|shelf| shelf.get("numItemsPerColumn").is_some())
        .flat_map(|shelf| shelf.get("contents").and_then(Value::as_array).into_iter().flatten())
        .filter(|entry| entry.get("musicResponsiveListItemRenderer").is_some())
        .filter_map(item)
        .filter(|item| item.kind == "song" && seen.insert(item.video_id.clone()))
        .collect();
    Ok(Zone { clave: String::new(), titulo: RECOMENDADOS.to_owned(), items })
}

/// Nombre de la cuenta con sesión; vacío si YouTube no reconoce la sesión.
pub fn account_name() -> Result<String> {
    let menu = post("account/account_menu", json!({}))?;
    Ok(text(find(&menu, "accountName")))
}

/// Cambia la portada de una playlist propia por la imagen `image` (bytes de un JPEG o PNG),
/// como el botón «Editar › Cambiar miniatura» de YouTube Music: se sube la imagen por el
/// protocolo «resumable» de Google y después se asigna a la playlist con `edit_playlist`.
/// El cambio queda en la cuenta, así que se ve también en el móvil.
pub fn set_playlist_cover(playlist_id: &str, image: &[u8]) -> Result<()> {
    let Some((cookie, authorization)) = crate::account::with_session(|session| session.headers()) else {
        return Err("Hace falta iniciar sesión para cambiar la portada.".to_owned());
    };
    const UPLOAD: &str = "https://music.youtube.com/playlist_image_upload/playlist_custom_thumbnail";
    let authed = |request: ureq::RequestBuilder<ureq::typestate::WithBody>| {
        request
            .header("User-Agent", USER_AGENT)
            .header("Origin", "https://music.youtube.com")
            .header("X-Origin", "https://music.youtube.com")
            .header("Cookie", &cookie)
            .header("Authorization", &authorization)
            .header("X-Goog-AuthUser", "0")
    };

    // 1. Abre la subida y recibe la URL a la que mandar los bytes.
    let start = authed(http().post(format!("{UPLOAD}?authuser=0")))
        .header("Content-Type", "text/plain; charset=utf-8")
        .header("X-Goog-Upload-Command", "start")
        .header("X-Goog-Upload-Header-Content-Length", image.len().to_string())
        .header("X-Goog-Upload-Protocol", "resumable")
        .send(&[][..])
        .map_err(|error| format!("YouTube Music rechazó la subida de la imagen: {error}"))?;
    let upload_url = start
        .headers()
        .get("x-goog-upload-url")
        .and_then(|value| value.to_str().ok())
        .ok_or("YouTube Music no dio dónde subir la imagen.")?
        .to_owned();

    // 2. Sube la imagen entera de una vez; la respuesta trae el identificador del archivo.
    // El tipo es el que usa la implementación de ytmusicapi (PR #866): con otros, el servidor
    // de subidas respondía 400.
    let mut uploaded = authed(http().post(&upload_url))
        .header("Content-Type", "text/html; charset=UTF-8")
        .header("X-Goog-Upload-Command", "upload, finalize")
        .header("X-Goog-Upload-Offset", "0")
        .send(image)
        .map_err(|error| format!("No se pudo subir la imagen: {error}"))?;
    let answer: Value = uploaded
        .body_mut()
        .read_json()
        .map_err(|error| format!("Respuesta de la subida ilegible: {error}"))?;
    let blob = ["playlistScottyEncryptedBlobId", "encryptedBlobId"]
        .iter()
        .find_map(|key| answer[*key].as_str())
        .ok_or("YouTube Music no aceptó la imagen.")?;

    // 3. Asigna la imagen subida a la playlist.
    let edit = post(
        "browse/edit_playlist",
        json!({
            "playlistId": playlist_id,
            "actions": [{
                "action": "ACTION_SET_CUSTOM_THUMBNAIL",
                "addedCustomThumbnail": {
                    "imageKey": { "type": "PLAYLIST_IMAGE_TYPE_CUSTOM_THUMBNAIL", "name": "studio_square_thumbnail" },
                    "playlistScottyEncryptedBlobId": blob,
                },
            }],
        }),
    )?;
    match edit["status"].as_str() {
        Some("STATUS_SUCCEEDED") | None => Ok(()),
        Some(status) => Err(format!("YouTube Music no cambió la portada ({status}).")),
    }
}

/// Playlists guardadas en la biblioteca de la cuenta (incluye «Música que te gusta»).
pub fn library_playlists() -> Result<Vec<Zone>> {
    titled(browse("FEmusic_liked_playlists")?, "Tus playlists")
}

/// Álbumes guardados en la biblioteca de la cuenta.
pub fn library_albums() -> Result<Vec<Zone>> {
    titled(browse("FEmusic_liked_albums")?, "Tus álbumes")
}

/// Canciones marcadas con «Me gusta». Llevan la playlist `LM` para que, al elegir una,
/// suene el resto de la lista detrás.
pub fn liked_songs() -> Result<Vec<Zone>> {
    let mut zones = titled(browse("VLLM")?, "Me gusta")?;
    for zone in &mut zones {
        for item in &mut zone.items {
            item.playlist_id = "LM".to_owned();
        }
    }
    Ok(zones)
}

/// Página de detalle de un álbum, playlist o artista.
#[derive(Clone, Debug, Default, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct Detail {
    pub title: String,
    pub subtitle: String,
    pub thumb: String,
    pub kind: String,
    pub playlist_id: String,
    pub tracks: Vec<Track>,
    /// Otras zonas de la página (álbumes y singles de un artista).
    pub zonas: Vec<Zone>,
    /// Playlist de la cuenta: se puede editar y quitarle canciones.
    pub propia: bool,
    pub descripcion: String,
    /// "PRIVATE", "UNLISTED" o "PUBLIC" (solo si es propia; vacío si no se sabe).
    pub privacidad: String,
    /// De un artista: el canal con el que se le sigue (no es su `browseId`) y si ya se le sigue.
    pub canal: String,
    pub seguido: bool,
    /// De una playlist propia: cómo pedir lo que YouTube Music sugiere para ella.
    #[serde(skip_serializing_if = "String::is_empty")]
    pub sugerencias: String,
}

/// Detalle de `item`: las canciones de un álbum o playlist, o las de un artista y su
/// discografía.
pub fn detail(target: &Item) -> Result<Detail> {
    let mut out = Detail {
        title: target.title.clone(),
        subtitle: target.subtitle.clone(),
        thumb: target.thumb.clone(),
        kind: target.kind.clone(),
        playlist_id: target.playlist_id.clone(),
        ..Detail::default()
    };
    if target.kind != "artist" {
        // De un enlace puede llegar solo la página del álbum, sin la lista de sus canciones.
        if out.playlist_id.is_empty() && !target.browse_id.is_empty() {
            let (album, _) = album_info(&target.browse_id)?;
            out.playlist_id = album.playlist_id;
            out.subtitle = album.subtitle;
        }
        let page = playlist_page(&out.playlist_id)?;
        out.tracks = page.tracks;
        // Lo que no se sabía al abrirla (un enlace pegado), de su cabecera.
        for (known, found) in [(&mut out.title, page.title), (&mut out.subtitle, page.subtitle), (&mut out.thumb, page.thumb)] {
            if known.is_empty() {
                *known = found;
            }
        }
        if let Some(own) = page.own {
            out.propia = true;
            out.descripcion = own.description;
            out.privacidad = own.privacy;
            out.sugerencias = page.suggestions.unwrap_or_default();
        }
        return Ok(out);
    }

    let page = post("browse", json!({ "browseId": target.browse_id }))?;
    if let Some(header) = page.get("header") {
        let title = text(find(header, "title"));
        if !title.is_empty() {
            out.title = title;
        }
        let picture = thumb(header);
        if !picture.is_empty() {
            out.thumb = picture;
        }
        out.subtitle = text(find(header, "monthlyListenerCount"));
        if let Some(button) = find(header, "subscribeButtonRenderer") {
            out.canal = string(button.get("channelId"));
            out.seguido = button.get("subscribed").and_then(Value::as_bool).unwrap_or(false);
        }
    }
    // «Canciones más escuchadas» enlaza con una playlist con todas las del artista.
    let mut shelves = Vec::new();
    find_all(&page, "musicShelfRenderer", &mut shelves);
    if let Some(shelf) = shelves.first() {
        let all = string(shelf.pointer("/bottomEndpoint/browseEndpoint/browseId"));
        if let Some(id) = all.strip_prefix("VL") {
            out.playlist_id = id.to_owned();
            out.tracks = queue("", id).unwrap_or_default();
        }
        if out.tracks.is_empty() {
            out.tracks = shelf
                .get("contents")
                .and_then(Value::as_array)
                .into_iter()
                .flatten()
                .filter_map(item)
                .map(|song| {
                    let mut track = item_track(song);
                    if track.artist.is_empty() {
                        track.artist = out.title.clone();
                    }
                    track
                })
                .collect();
        }
    }
    out.zonas = zones(&page).into_iter().filter(|zone| !zone.titulo.is_empty()).collect();
    Ok(out)
}

/// Álbum y artista de una canción, para «Ir al álbum» y «Ver artista» del menú. Las pistas y
/// las canciones del catálogo no los traen: se piden solo al elegir la entrada.
#[derive(Clone, Debug, Default)]
pub struct Links {
    pub album: Option<Item>,
    pub artist: Option<Item>,
}

/// Recoge los enlaces a álbum y artista de unos `runs` («Artista • Álbum • 2024»).
fn collect_links(runs: Option<&Value>, links: &mut Links) {
    for run in runs.and_then(Value::as_array).into_iter().flatten() {
        let Some(browse) = run.pointer("/navigationEndpoint/browseEndpoint") else { continue };
        let kind = kind_of(&string(find(browse, "pageType")));
        let found = Item {
            title: string(run.get("text")),
            kind: kind.to_owned(),
            browse_id: string(browse.get("browseId")),
            ..Item::default()
        };
        match kind {
            "album" if links.album.is_none() => links.album = Some(found),
            "artist" if links.artist.is_none() => links.artist = Some(found),
            _ => {}
        }
    }
}

/// Álbum y artista de la canción `video_id`, sacados de su ficha en la cola (`next`).
pub fn song_links(video_id: &str) -> Result<Links> {
    let page = post("next", json!({ "videoId": video_id, "isAudioOnly": true }))?;
    let mut renderers = Vec::new();
    find_all(&page, "playlistPanelVideoRenderer", &mut renderers);
    let mut links = Links::default();
    let Some(renderer) = renderers
        .iter()
        .find(|renderer| string(renderer.get("videoId")) == video_id)
        .or_else(|| renderers.first())
    else {
        return Ok(links);
    };
    collect_links(renderer.pointer("/longBylineText/runs"), &mut links);
    collect_links(renderer.pointer("/shortBylineText/runs"), &mut links);
    if links.album.is_some() {
        return Ok(links);
    }
    // Los videoclips no llevan álbum: se busca la versión de audio de la misma canción (mismo
    // título y artista) y se toma el suyo.
    let title = text(renderer.get("title"));
    let artist = links.artist.as_ref().map(|a| a.title.clone()).unwrap_or_default();
    if title.is_empty() {
        return Ok(links);
    }
    let same = |a: &str, b: &str| a.trim().to_lowercase() == b.trim().to_lowercase();
    let found = search_one_kind(&format!("{title} {artist}"), false)
        .unwrap_or_default()
        .into_iter()
        .take(5)
        .find(|song| same(&song.title, &title) && (artist.is_empty() || song.subtitle.to_lowercase().contains(&artist.to_lowercase())));
    if let Some(song) = found.filter(|song| song.video_id != video_id) {
        let page = post("next", json!({ "videoId": song.video_id, "isAudioOnly": true }))?;
        let mut renderers = Vec::new();
        find_all(&page, "playlistPanelVideoRenderer", &mut renderers);
        if let Some(audio) = renderers.iter().find(|r| string(r.get("videoId")) == song.video_id) {
            let mut other = Links::default();
            collect_links(audio.pointer("/longBylineText/runs"), &mut other);
            links.album = other.album;
        }
    }
    Ok(links)
}

/// Completa un álbum conocido solo por su `browse_id` (título, carátula y la playlist de sus
/// canciones) y devuelve también su artista.
pub fn album_info(browse_id: &str) -> Result<(Item, Option<Item>)> {
    let page = post("browse", json!({ "browseId": browse_id }))?;
    let header = find(&page, "musicResponsiveHeaderRenderer").or_else(|| find(&page, "musicDetailHeaderRenderer"));
    let mut album = Item { kind: "album".to_owned(), browse_id: browse_id.to_owned(), ..Item::default() };
    let mut links = Links::default();
    if let Some(header) = header {
        album.title = text(header.get("title"));
        album.subtitle = text(header.get("straplineTextOne"));
        album.thumb = header_thumb(header);
        collect_links(header.pointer("/straplineTextOne/runs"), &mut links);
        collect_links(header.pointer("/subtitle/runs"), &mut links);
        // La playlist con las canciones del álbum (`OLAK5uy_…`): la del botón de reproducir de
        // la cabecera. En el resto de la página hay otras («otras versiones» del artista).
        album.playlist_id = string(find(header, "watchPlaylistEndpoint").and_then(|w| w.get("playlistId")));
    }
    if album.playlist_id.is_empty() {
        album.playlist_id = string(find(&page, "audioPlaylistId"));
    }
    if album.playlist_id.is_empty() {
        return Err("no se encontró la lista de canciones del álbum".to_owned());
    }
    Ok((album, links.artist))
}

/// Une las zonas de una página de biblioteca en una sola con título.
fn titled(zones: Vec<Zone>, titulo: &str) -> Result<Vec<Zone>> {
    let items: Vec<Item> = zones.into_iter().flat_map(|zone| zone.items).collect();
    Ok(if items.is_empty() { Vec::new() } else { vec![Zone { clave: String::new(), titulo: titulo.to_owned(), items }] })
}

/// Zonas de una página de exploración (`FEmusic_home`, `FEmusic_explore`…).
pub fn browse(browse_id: &str) -> Result<Vec<Zone>> {
    Ok(zones(&post("browse", json!({ "browseId": browse_id }))?))
}

/// Una fila del historial de escucha de la cuenta (`FEmusic_history`).
#[derive(Clone, Debug, Default, PartialEq)]
pub struct HistoryItem {
    pub video_id: String,
    pub title: String,
    pub artist: String,
    pub album: String,
    pub thumb: String,
    /// Segundos; 0 si no se sabe.
    pub duration: f64,
    /// Grupo de tiempo de la estantería («Hoy», «Ayer», «Esta semana», «Noviembre de 2026»…).
    pub group: String,
    /// Token para quitarla del historial (`remove_history`).
    pub feedback_token: String,
}

/// Una página del historial de escucha (con sesión), de lo más reciente a lo más viejo, y la
/// continuación para la siguiente. Envía la zona horaria (`utcOffsetMinutes`, `timeZone`) para
/// que los grupos «Hoy» y «Ayer» corten a medianoche local.
pub fn history_page(continuation: Option<&str>, utc_offset_minutes: i32, time_zone: Option<&str>) -> Result<(Vec<HistoryItem>, Option<String>)> {
    if crate::account::with_session(|_| ()).is_none() {
        return Err("Hace falta iniciar sesión para leer el historial de YouTube Music.".to_owned());
    }
    let body = match continuation {
        Some(token) => json!({ "continuation": token }),
        None => json!({ "browseId": "FEmusic_history" }),
    };
    let mut extra = json!({ "utcOffsetMinutes": utc_offset_minutes });
    if let Some(zone) = time_zone {
        extra["timeZone"] = json!(zone);
    }
    Ok(history_rows(&post_client("browse", body, true, extra)?))
}

/// Filas y continuación de una página (o continuación) del historial.
pub fn history_rows(page: &Value) -> (Vec<HistoryItem>, Option<String>) {
    let mut shelves = Vec::new();
    find_all(page, "musicShelfRenderer", &mut shelves);
    find_all(page, "musicShelfContinuation", &mut shelves);
    let mut out = Vec::new();
    for shelf in shelves {
        let group = text(shelf.get("title"));
        for entry in shelf.get("contents").and_then(Value::as_array).into_iter().flatten() {
            let Some(row) = entry.get("musicResponsiveListItemRenderer") else { continue };
            let Some(track) = track_row(row, "", "", "") else { continue };
            let column = |index: usize| {
                row.pointer(&format!("/flexColumns/{index}/musicResponsiveListItemFlexColumnRenderer/text"))
                    .map(|value| text(Some(value)))
                    .unwrap_or_default()
            };
            let mut tokens = Vec::new();
            find_all(row.get("menu").unwrap_or(&Value::Null), "feedbackEndpoint", &mut tokens);
            let byline = column(1);
            let mut parts = byline.split(" • ");
            let artist = parts.next().unwrap_or_default().trim().to_owned();
            let album = match column(2) {
                album if !album.is_empty() => album,
                _ => parts.next().unwrap_or_default().trim().to_owned(),
            };
            out.push(HistoryItem {
                video_id: track.video_id,
                title: track.title,
                artist,
                album,
                thumb: track.thumb,
                duration: track.duration,
                group: group.clone(),
                feedback_token: tokens.first().map(|token| string(token.get("feedbackToken"))).unwrap_or_default(),
            });
        }
    }
    let continuation = find(page, "nextContinuationData")
        .map(|data| string(data.get("continuation")))
        .or_else(|| find(page, "continuationItemRenderer").map(|more| string(find(more, "token"))))
        .filter(|token| !token.is_empty());
    (out, continuation)
}

/// Quita una escucha del historial de la cuenta con su `feedbackToken` (`HistoryItem`).
pub fn remove_history(feedback_token: &str) -> Result<()> {
    if crate::account::with_session(|_| ()).is_none() {
        return Err("Hace falta iniciar sesión para quitarla del historial de YouTube Music.".to_owned());
    }
    let answer = post("feedback", json!({ "feedbackTokens": [feedback_token] }))?;
    let processed = find(&answer, "isProcessed").and_then(Value::as_bool).unwrap_or(true);
    if processed { Ok(()) } else { Err("YouTube Music no quitó la escucha del historial.".to_owned()) }
}

/// Playlists de las primeras categorías de "Ánimo y géneros": lo más parecido a una
/// biblioteca de playlists que ofrece la API sin sesión.
pub fn mood_playlists(categories: usize) -> Result<Vec<Zone>> {
    let explore = post("browse", json!({ "browseId": "FEmusic_explore" }))?;
    let mut buttons = Vec::new();
    find_all(&explore, "musicNavigationButtonRenderer", &mut buttons);

    let mut out = Vec::new();
    for button in buttons {
        let Some(endpoint) = button.pointer("/clickCommand/browseEndpoint") else { continue };
        if string(endpoint.get("browseId")) != "FEmusic_moods_and_genres_category" {
            continue;
        }
        let page = post("browse", json!({
            "browseId": "FEmusic_moods_and_genres_category",
            "params": string(endpoint.get("params")),
        }))?;
        let items: Vec<Item> = zones(&page)
            .into_iter()
            .flat_map(|zone| zone.items)
            .filter(|item| item.kind == "playlist")
            .collect();
        if !items.is_empty() {
            out.push(Zone { clave: String::new(), titulo: text(button.get("buttonText")), items });
        }
        if out.len() == categories {
            break;
        }
    }
    Ok(out)
}

/// Búsqueda de artistas, canciones, álbumes y playlists. Las cuatro peticiones van a la vez:
/// la búsqueda tarda lo que la más lenta, no la suma.
pub fn search(query: &str) -> Result<Vec<Zone>> {
    let kinds = [
        ("Artistas", SEARCH_ARTISTS),
        ("Canciones", SEARCH_SONGS),
        ("Álbumes", SEARCH_ALBUMS),
        ("Playlists", SEARCH_PLAYLISTS),
    ];
    let pages: Vec<Result<Value>> = std::thread::scope(|scope| {
        let running: Vec<_> = kinds
            .iter()
            .map(|(_, params)| scope.spawn(move || post("search", json!({ "query": query, "params": params }))))
            .collect();
        running
            .into_iter()
            .map(|handle| handle.join().unwrap_or_else(|_| Err("La búsqueda falló.".to_owned())))
            .collect()
    });
    let mut out = Vec::new();
    for ((titulo, _), page) in kinds.iter().zip(pages) {
        let items: Vec<Item> = zones(&page?).into_iter().flat_map(|zone| zone.items).collect();
        if !items.is_empty() {
            out.push(Zone { clave: String::new(), titulo: (*titulo).to_owned(), items });
        }
    }
    Ok(out)
}

/// Primeros resultados de una búsqueda de canciones (`albums` falso) o de álbumes, en su orden.
/// La usa ListenBrainz para encontrar en YouTube Music lo que recomienda.
pub fn search_one_kind(query: &str, albums: bool) -> Result<Vec<Item>> {
    let params = if albums { SEARCH_ALBUMS } else { SEARCH_SONGS };
    let page = post("search", json!({ "query": query, "params": params }))?;
    Ok(zones(&page).into_iter().flat_map(|zone| zone.items).collect())
}

/// Primeros resultados de una búsqueda de artistas.
pub fn search_artists(query: &str) -> Result<Vec<Item>> {
    let page = post("search", json!({ "query": query, "params": SEARCH_ARTISTS }))?;
    Ok(zones(&page).into_iter().flat_map(|zone| zone.items).collect())
}

/// Canciones de una búsqueda hecha sin la cuenta, con el `browseId` de su disco: lo que YouTube Music da a
/// cualquiera desde esta red, que es lo que aquí se puede escuchar.
pub fn busca_canciones(query: &str) -> Result<Vec<(Track, String)>> {
    let page = post_as("search", json!({ "query": query, "params": SEARCH_SONGS }), false)?;
    let mut filas = Vec::new();
    find_all(&page, "musicResponsiveListItemRenderer", &mut filas);
    let canciones = filas.into_iter().filter_map(|fila| {
        let pista = item_track(item(&json!({ "musicResponsiveListItemRenderer": fila }))?);
        Some((pista, enlaces_de(fila.get("flexColumns")?).album.map(|disco| disco.browse_id).unwrap_or_default()))
    });
    Ok(canciones.filter(|(pista, _)| !pista.video_id.is_empty()).collect())
}

/// Álbum y artista de todos los `runs` que haya dentro de `nodo`.
fn enlaces_de(nodo: &Value) -> Links {
    let mut textos = Vec::new();
    find_all(nodo, "runs", &mut textos);
    let mut links = Links::default();
    textos.into_iter().for_each(|runs| collect_links(Some(runs), &mut links));
    links
}

/// Una canción según su ficha en la cola: también la dan de lo que no se puede escuchar aquí.
#[derive(Clone, Debug, Default)]
pub struct Ficha {
    pub pista: Track,
    /// `browseId` del artista principal y de su disco (vacíos si no los trae).
    pub artista: String,
    pub disco: String,
    pub titulo_disco: String,
    pub ano: String,
}

/// Ficha de `video_id`, sin la cuenta.
pub fn ficha(video_id: &str) -> Result<Ficha> {
    let page = post_as("next", json!({ "videoId": video_id, "isAudioOnly": true }), false)?;
    let mut renderers = Vec::new();
    find_all(&page, "playlistPanelVideoRenderer", &mut renderers);
    let renderer = renderers.into_iter().find(|renderer| string(renderer.get("videoId")) == video_id).ok_or("YouTube no da su ficha")?;
    Ok(ficha_de(renderer))
}

fn ficha_de(renderer: &Value) -> Ficha {
    let autoria = text(renderer.get("longBylineText"));
    let links = renderer.get("longBylineText").map(enlaces_de).unwrap_or_default();
    let mut pista = panel_track(renderer);
    // «HOYO-MiX y Cécilia Cara • Disco • 2023»: los artistas, enteros.
    pista.artist = autoria.split(" • ").next().unwrap_or_default().trim().to_owned();
    let (disco, titulo_disco) = links.album.map(|disco| (disco.browse_id, disco.title)).unwrap_or_default();
    Ficha {
        pista,
        artista: links.artist.map(|artista| artista.browse_id).unwrap_or_default(),
        disco,
        titulo_disco,
        ano: autoria.rsplit(" • ").map(str::trim).find(|parte| es_ano(parte)).unwrap_or_default().to_owned(),
    }
}

fn es_ano(parte: &str) -> bool {
    parte.len() == 4 && parte.chars().all(|letra| letra.is_ascii_digit())
}

/// La lista de un disco, lo justo para compararlo con otro.
#[derive(Clone, Debug, Default)]
pub struct Disco {
    pub titulo: String,
    pub filas: Vec<Fila>,
}

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Fila {
    pub video_id: String,
    pub duracion: f64,
    /// YouTube la pinta en gris: no se puede escuchar aquí.
    pub gris: bool,
}

/// El disco `browse_id` (`MPREb_…`), sin la cuenta.
pub fn disco(browse_id: &str) -> Result<Disco> {
    Ok(disco_de(&post_as("browse", json!({ "browseId": browse_id }), false)?))
}

fn disco_de(page: &Value) -> Disco {
    let mut filas = Vec::new();
    find_all(find(page, "musicShelfRenderer").unwrap_or(&Value::Null), "musicResponsiveListItemRenderer", &mut filas);
    let fila = |fila: &Value| Fila {
        video_id: string(fila.pointer("/playlistItemData/videoId")),
        duracion: seconds(&text(fila.pointer("/fixedColumns/0/musicResponsiveListItemFixedColumnRenderer/text"))),
        gris: string(fila.get("musicItemRendererDisplayPolicy")).ends_with("GREY_OUT"),
    };
    Disco {
        titulo: find(page, "musicResponsiveHeaderRenderer").map(|cabecera| text(cabecera.get("title"))).unwrap_or_default(),
        filas: filas.into_iter().map(fila).collect(),
    }
}

/// Los discos y los singles de un artista (su subtítulo dice el año), sin la cuenta.
pub fn discografia(artista: &str) -> Result<Vec<Item>> {
    if artista.is_empty() {
        return Ok(Vec::new());
    }
    // Las dos listas de «Ver todo» de su página: álbumes, y singles y EP.
    let pide = |params: &str| {
        let page = post_as("browse", json!({ "browseId": format!("MPAD{artista}"), "params": params }), false)?;
        Ok::<_, String>(zones(&page).into_iter().flat_map(|zone| zone.items).filter(|item| item.kind == "album").collect::<Vec<_>>())
    };
    let (discos, singles) = std::thread::scope(|hilos| {
        let singles = hilos.spawn(|| pide("ggMIegYIAhoCAQI%3D"));
        (pide("ggMIegYIARoCAQI%3D"), singles.join().unwrap_or_else(|_| Ok(Vec::new())))
    });
    let todos: Vec<Item> = discos.unwrap_or_default().into_iter().chain(singles.unwrap_or_default()).collect();
    if !todos.is_empty() {
        return Ok(todos);
    }
    // Con pocos discos no hay «Ver todo»: están en su página.
    Ok(own_releases(zones(&post_as("browse", json!({ "browseId": artista }), false)?)))
}

fn seconds(clock: &str) -> f64 {
    clock
        .split(':')
        .filter_map(|part| part.trim().parse::<f64>().ok())
        .fold(0.0, |total, part| total * 60.0 + part)
}

/// Pistas de un álbum o playlist tal como las muestra YouTube Music: la página `VL<id>`,
/// siguiendo sus continuaciones hasta el final. Solo la lista principal (no las «canciones
/// sugeridas» de debajo) y en su orden, con los duplicados que tenga la propia lista.
///
/// Antes se usaba la cola de reproducción (`next`), que no sirve para esto: junto a cada
/// canción trae su versión en vídeo (otra pista, con otra duración), se corta en ~50 y puede
/// añadir canciones que no están en la lista.
pub fn playlist_tracks(playlist_id: &str) -> Result<Vec<Track>> {
    playlist_page(playlist_id).map(|page| page.tracks)
}

/// Página de un álbum o playlist: lo que dice su cabecera y sus pistas.
#[derive(Clone, Debug, Default)]
pub struct ListPage {
    pub title: String,
    pub subtitle: String,
    pub thumb: String,
    pub tracks: Vec<Track>,
    /// Solo de las playlists propias, que se pueden editar.
    pub own: Option<Own>,
    /// Continuación con la que se piden las canciones que YouTube Music sugiere bajo una lista propia.
    pub suggestions: Option<String>,
}

/// Lo que se puede editar de una playlist propia.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Own {
    pub description: String,
    /// "PRIVATE", "UNLISTED" o "PUBLIC"; vacío si YouTube no lo dice.
    pub privacy: String,
}

/// Datos de edición de la página de una playlist, si es de la cuenta: solo entonces trae la cabecera
/// editable.
fn own_playlist(page: &Value) -> Option<Own> {
    let editable = find(page, "musicEditablePlaylistDetailHeaderRenderer")?;
    let form = find(editable, "musicPlaylistEditHeaderRenderer");
    let description = form
        .map(|form| text(form.get("description")))
        .filter(|description| !description.is_empty())
        .or_else(|| find(editable, "musicDescriptionShelfRenderer").map(|shelf| text(shelf.get("description"))))
        .unwrap_or_default();
    let privacidad = form.and_then(|form| form.get("privacy")).and_then(Value::as_str).unwrap_or_default();
    Some(Own { description, privacy: privacidad.to_owned() })
}

/// Como `playlist_tracks`, con la cabecera de la página.
pub fn playlist_page(playlist_id: &str) -> Result<ListPage> {
    let page = post("browse", json!({ "browseId": format!("VL{playlist_id}") }))?;

    // Artista, álbum y carátula de la cabecera: las filas de un álbum no traen ninguno de los tres.
    let header = find(&page, "musicResponsiveHeaderRenderer").or_else(|| find(&page, "musicDetailHeaderRenderer"));
    let album_artist = header.map(|h| text(h.get("straplineTextOne"))).unwrap_or_default();
    let album_thumb = header.map(header_thumb).unwrap_or_default();
    let is_album = playlist_id.starts_with("OLAK")
        || header
            .map(|h| text(h.get("subtitle")))
            .is_some_and(|sub| {
                let first = sub.split(" • ").next().unwrap_or_default().trim();
                matches!(first, "Álbum" | "Album" | "EP" | "Sencillo" | "Single")
            });
    let album_title = if is_album {
        header.map(|h| text(h.get("title"))).unwrap_or_default()
    } else {
        String::new()
    };

    // La lista principal: la primera estantería de la página.
    let shelf = find(&page, "musicPlaylistShelfRenderer").or_else(|| find(&page, "musicShelfRenderer"));
    let mut items: Vec<Value> = shelf
        .and_then(|shelf| shelf.get("contents"))
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();

    let mut tracks = Vec::new();
    for _ in 0..60 {
        let mut token = String::new();
        for entry in &items {
            if let Some(row) = entry.get("musicResponsiveListItemRenderer") {
                if let Some(track) = track_row(row, &album_artist, &album_thumb, &album_title) {
                    tracks.push(track);
                }
            } else if let Some(more) = entry.get("continuationItemRenderer") {
                token = string(find(more, "token"));
            }
        }
        if token.is_empty() {
            break;
        }
        let next = post("browse", json!({ "continuation": token }))?;
        let mut appended = Vec::new();
        find_all(&next, "continuationItems", &mut appended);
        items = appended.first().and_then(|list| list.as_array()).cloned().unwrap_or_default();
    }
    Ok(ListPage {
        title: header.map(|h| text(h.get("title"))).unwrap_or_default(),
        subtitle: if album_artist.is_empty() { header.map(|h| text(h.get("subtitle"))).unwrap_or_default() } else { album_artist },
        thumb: album_thumb,
        tracks,
        own: own_playlist(&page),
        suggestions: suggestions_token(&page),
    })
}

/// La continuación de lo que va debajo de la lista principal (las sugerencias, solo en las propias).
fn suggestions_token(page: &Value) -> Option<String> {
    page.pointer("/contents/twoColumnBrowseResultsRenderer/secondaryContents/sectionListRenderer/continuations/0/nextContinuationData/continuation")
        .and_then(Value::as_str)
        .map(str::to_owned)
}

/// Canciones que YouTube Music sugiere para una playlist propia, a partir de su continuación
/// (`ListPage::suggestions`), y la que trae otras. Vacío si no da ninguna.
pub fn suggestions(continuation: &str) -> Result<(Vec<Track>, Option<String>)> {
    Ok(suggested(&post("browse", json!({ "continuation": continuation }))?))
}

fn suggested(page: &Value) -> (Vec<Track>, Option<String>) {
    // La primera vez, una estantería dentro de la continuación de la página; al recargar, ella sola.
    let Some(shelf) = find(page, "musicShelfRenderer").or_else(|| find(page, "musicShelfContinuation")) else { return Default::default() };
    let rows = shelf.get("contents").and_then(Value::as_array).into_iter().flatten();
    let tracks = rows.filter_map(|entry| track_row(entry.get("musicResponsiveListItemRenderer")?, "", "", "")).collect();
    let more = ["reloadContinuationData", "nextContinuationData"]
        .iter()
        .find_map(|kind| shelf.pointer(&format!("/continuations/0/{kind}/continuation")))
        .and_then(Value::as_str);
    (tracks, more.map(str::to_owned))
}

/// Una fila (`musicResponsiveListItemRenderer`) de un álbum o playlist como pista.
fn track_row(row: &Value, album_artist: &str, album_thumb: &str, album_title: &str) -> Option<Track> {
    let mut video_id = string(row.pointer("/playlistItemData/videoId"));
    if video_id.is_empty() {
        video_id = string(find(row, "watchEndpoint").and_then(|endpoint| endpoint.get("videoId")));
    }
    if video_id.is_empty() {
        return None;
    }
    let column = |index: usize| {
        row.pointer(&format!("/flexColumns/{index}/musicResponsiveListItemFlexColumnRenderer/text"))
            .map(|value| text(Some(value)))
            .unwrap_or_default()
    };
    // En un álbum la segunda columna suele estar vacía o traer las reproducciones.
    let artist = column(1);
    let artist = if artist.is_empty() || artist.chars().next().is_some_and(|c| c.is_ascii_digit()) {
        album_artist.to_owned()
    } else {
        artist
    };
    let col2 = column(2);
    let col2_is_views = col2.to_lowercase().contains("reproduccion")
        || col2.to_lowercase().contains("views")
        || col2.to_lowercase().contains("plays");
    let album = if !col2.is_empty() && !col2_is_views {
        col2
    } else {
        album_title.to_owned()
    };
    let picture = thumb(row);
    Some(Track {
        title: column(0),
        artist,
        album,
        thumb: if picture.is_empty() { album_thumb.to_owned() } else { picture },
        video_id,
        duration: seconds(&text(row.pointer("/fixedColumns/0/musicResponsiveListItemFixedColumnRenderer/text"))),
        set_video_id: string(row.pointer("/playlistItemData/playlistSetVideoId")),
        seccion: String::new(),
        invitada: None,
        edicion_de: String::new(),
    })
}

/// Cola de reproducción: la radio de una canción o las pistas de un álbum o playlist.
pub fn queue(video_id: &str, playlist_id: &str) -> Result<Vec<Track>> {
    queue_page(video_id, playlist_id).map(|page| page.tracks)
}

/// Una página de la cola que da YouTube Music.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct QueuePage {
    pub tracks: Vec<Track>,
    /// Cómo seguir una radio, que no se acaba (`nextRadioContinuationData`).
    pub radio: Option<String>,
    /// Cómo traer el resto de una lista, si no cabe en la página (`nextContinuationData`).
    pub rest: Option<String>,
}

/// Como `queue`, con la continuación si la hay: con ella, `queue_more` trae las siguientes canciones,
/// como hace YouTube Music al acercarse al final de la cola.
pub fn queue_page(video_id: &str, playlist_id: &str) -> Result<QueuePage> {
    let mut body = json!({ "isAudioOnly": true, "enablePersistentPlaylistPanel": true });
    if !video_id.is_empty() {
        body["videoId"] = json!(video_id);
        // Sin playlist se pide la radio automática de la canción.
        let radio = format!("RDAMVM{video_id}");
        body["playlistId"] = json!(if playlist_id.is_empty() { radio.as_str() } else { playlist_id });
    } else {
        body["playlistId"] = json!(playlist_id);
    }
    let page = post("next", body)?;
    let mut panels = Vec::new();
    find_all(&page, "playlistPanelRenderer", &mut panels);
    Ok(panels.first().map(|panel| panel_tracks(panel)).unwrap_or_default())
}

/// Las siguientes canciones de una radio o de una lista a partir de su continuación, con la nueva.
pub fn queue_more(continuation: &str) -> Result<QueuePage> {
    let page = post(
        "next",
        json!({ "continuation": continuation, "isAudioOnly": true, "enablePersistentPlaylistPanel": true }),
    )?;
    let mut panels = Vec::new();
    find_all(&page, "playlistPanelContinuation", &mut panels);
    Ok(panels.first().map(|panel| panel_tracks(panel)).unwrap_or_default())
}

/// Canciones por petición de `track_details`.
pub const DETAILS_PER_REQUEST: usize = 100;

/// Carátula, álbum y duración de unas canciones conocidas solo por su `videoId`, en el orden
/// pedido (hasta `DETAILS_PER_REQUEST`). Sin la cuenta: no hace falta. Las que ya no están
/// disponibles vuelven con la miniatura de su vídeo, y sin álbum ni duración.
pub fn track_details(video_ids: &[String]) -> Result<Vec<Track>> {
    let page = post_as("music/get_queue", json!({ "videoIds": video_ids }), false)?;
    queue_details(&page, video_ids)
}

fn queue_details(page: &Value, video_ids: &[String]) -> Result<Vec<Track>> {
    let rows = page.get("queueDatas").and_then(Value::as_array).map(Vec::as_slice).unwrap_or_default();
    // Una canción reeditada vuelve con otro `videoId`: solo la posición dice cuál es.
    if rows.len() != video_ids.len() {
        return Err(format!("YouTube Music devolvió {} fichas de {}", rows.len(), video_ids.len()));
    }
    Ok(rows
        .iter()
        .zip(video_ids)
        .map(|(row, id)| {
            let renderer = row.get("content").and_then(panel_renderer);
            let mut track = renderer.map(panel_track).unwrap_or_default();
            if track.thumb.is_empty() || track.thumb.contains("//s.ytimg.com/") {
                // Las pistas de álbum (`ATV`) tienen siempre la grande, con la portada en el centro;
                // de los demás vídeos solo es segura la mediana.
                let album_track = renderer
                    .and_then(|r| find(r, "musicVideoType"))
                    .is_some_and(|kind| kind.as_str() == Some("MUSIC_VIDEO_TYPE_ATV"));
                let size = if album_track { "maxresdefault" } else { "mqdefault" };
                track.thumb = format!("https://i.ytimg.com/vi/{id}/{size}.jpg");
            }
            track.video_id = id.clone();
            track
        })
        .collect())
}

/// La pista de un elemento de la cola, suelta o en un envoltorio con su versión en vídeo.
fn panel_renderer(entry: &Value) -> Option<&Value> {
    entry
        .get("playlistPanelVideoRenderer")
        .or_else(|| entry.pointer("/playlistPanelVideoWrapperRenderer/primaryRenderer/playlistPanelVideoRenderer"))
}

fn panel_track(renderer: &Value) -> Track {
    Track {
        title: text(renderer.get("title")),
        artist: renderer
            .pointer("/longBylineText/runs/0/text")
            .or_else(|| renderer.pointer("/shortBylineText/runs/0/text"))
            .and_then(Value::as_str)
            .unwrap_or_default()
            .to_owned(),
        album: panel_track_album(renderer),
        thumb: thumb(renderer),
        video_id: string(renderer.get("videoId")),
        duration: seconds(&text(renderer.get("lengthText"))),
        ..Track::default()
    }
}

/// Pistas de un panel de cola (`playlistPanelRenderer` o su continuación) y su continuación.
fn panel_tracks(panel: &Value) -> QueuePage {
    // Cada elemento es una pista o un envoltorio con la pista (`primaryRenderer`) y su
    // versión en vídeo (`counterpart`): solo cuenta la principal, o saldría duplicada.
    let tracks = panel
        .get("contents")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter_map(panel_renderer)
        .map(panel_track)
        .filter(|track| !track.video_id.is_empty())
        .collect();
    let continuation =
        |kind: &str| panel.pointer(&format!("/continuations/0/{kind}/continuation")).and_then(Value::as_str).map(str::to_owned);
    QueuePage { tracks, radio: continuation("nextRadioContinuationData"), rest: continuation("nextContinuationData") }
}

/// Álbum en el `longBylineText` de una pista del panel de cola (`playlistPanelVideoRenderer`).
fn panel_track_album(renderer: &Value) -> String {
    let Some(runs) = renderer.pointer("/longBylineText/runs").and_then(Value::as_array) else {
        return String::new();
    };
    // El enlace al álbum trae `browseId` `MPREb_...` o tipo `MUSIC_PAGE_TYPE_ALBUM`.
    for run in runs {
        let page_type = run
            .pointer("/navigationEndpoint/browseEndpoint/browseEndpointContextSupportedConfigs/browseEndpointContextMusicConfig/pageType")
            .and_then(Value::as_str)
            .unwrap_or_default();
        let browse_id = run
            .pointer("/navigationEndpoint/browseEndpoint/browseId")
            .and_then(Value::as_str)
            .unwrap_or_default();
        if page_type == "MUSIC_PAGE_TYPE_ALBUM" || browse_id.starts_with("MPREb_") {
            return run.get("text").and_then(Value::as_str).unwrap_or_default().trim().to_owned();
        }
    }
    String::new()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn fichas_por_posicion_y_con_miniatura_de_reserva() {
        let ids: Vec<String> = ["pedida", "bloqueada", "clip"].map(str::to_owned).to_vec();
        let vacia = |id: &str, tipo: &str| {
            json!({ "content": { "playlistPanelVideoRenderer": {
                "videoId": id, "thumbnail": { "thumbnails": [{ "url": "https://s.ytimg.com/yts/img/meh_mini.png" }] },
                "navigationEndpoint": { "watchEndpoint": { "musicVideoType": tipo } } } } })
        };
        let page = json!({ "queueDatas": [
            { "content": { "playlistPanelVideoRenderer": {
                "videoId": "reeditada", "title": { "runs": [{ "text": "Lemon" }] }, "lengthText": { "runs": [{ "text": "4:16" }] },
                "thumbnail": { "thumbnails": [{ "url": "https://yt3.googleusercontent.com/abc=w60-h60-l90-rj" }] } } } },
            vacia("bloqueada", "MUSIC_VIDEO_TYPE_ATV"),
            vacia("clip", "MUSIC_VIDEO_TYPE_UGC"),
        ] });
        let fichas = queue_details(&page, &ids).unwrap();
        assert_eq!((fichas[0].video_id.as_str(), fichas[0].duration), ("pedida", 256.0));
        assert_eq!(fichas[0].thumb, "https://yt3.googleusercontent.com/abc=w544-h544-l90-rj");
        assert_eq!(fichas[1].thumb, "https://i.ytimg.com/vi/bloqueada/maxresdefault.jpg");
        assert_eq!(fichas[2].thumb, "https://i.ytimg.com/vi/clip/mqdefault.jpg");
        assert!(queue_details(&page, &ids[..2]).is_err());
    }

    #[test]
    fn peticiones_de_playlists() {
        let body = create_body("Openings", "", "algo raro", &["abc".to_owned()]);
        assert_eq!(body, json!({ "title": "Openings", "description": "", "privacyStatus": "PRIVATE", "videoIds": ["abc"] }));
        assert!(create_body("x", "", "PUBLIC", &[]).get("videoIds").is_none());
        // Solo se envía lo que cambia; vaciar la descripción también es un cambio.
        let changes: Changes = serde_json::from_value(json!({ "titulo": "Nuevo", "descripcion": "" })).unwrap();
        let actions = edit_actions(&changes);
        assert_eq!(actions.len(), 2);
        assert_eq!((&actions[0]["playlistName"], &actions[1]["playlistDescription"]), (&json!("Nuevo"), &json!("")));
        assert!(edit_actions(&Changes::default()).is_empty());
        // Varias delante de la misma quedan en su orden; sin ella, al final.
        let mueve = move_actions(&["S2".to_owned(), "S5".to_owned()], "S1");
        assert_eq!((&mueve[0]["setVideoId"], &mueve[1]["setVideoId"]), (&json!("S2"), &json!("S5")));
        assert_eq!(mueve[1]["movedSetVideoIdSuccessor"], "S1");
        assert!(move_actions(&["S2".to_owned()], "")[0].get("movedSetVideoIdSuccessor").is_none());
        // La API de pruebas, solo en este equipo.
        assert!(local_api("http://127.0.0.1:8123"));
        for url in ["http://127.0.0.1.evil.com:80", "http://127.0.0.1:80/@evil.com", "https://evil.com", "http://127.0.0.1:"] {
            assert!(!local_api(url), "{url}");
        }
    }

    #[test]
    fn artistas_seguidos_y_sus_discos() {
        let row = json!({
            "navigationEndpoint": { "browseEndpoint": { "browseId": "MPLAUC123" } },
            "flexColumns": [{ "musicResponsiveListItemFlexColumnRenderer": { "text": { "runs": [{ "text": "LiSA" }] } } }],
        });
        let artist = followed_artist(&row).unwrap();
        assert_eq!((artist.title.as_str(), artist.browse_id.as_str()), ("LiSA", "UC123"));
        assert!(followed_artist(&json!({})).is_none());
        let item = |kind: &str, subtitle: &str| Item { kind: kind.into(), subtitle: subtitle.into(), ..Item::default() };
        let zone = Zone { clave: String::new(), titulo: "Singles".into(), items: vec![item("album", "Single • 2026"), item("song", "2026"), item("album", "Rick Astley")] };
        assert_eq!(own_releases(vec![zone]).len(), 1);
    }

    #[test]
    fn solo_las_playlists_propias_se_editan() {
        let texto = |t: &str| json!({ "runs": [{ "text": t }] });
        let page = json!({ "contents": [{ "musicEditablePlaylistDetailHeaderRenderer": {
            "header": { "musicResponsiveHeaderRenderer": {
                "title": texto("Gym"),
                "description": { "musicDescriptionShelfRenderer": { "description": texto("Para entrenar") } } } },
            "editHeader": { "musicPlaylistEditHeaderRenderer": { "privacy": "UNLISTED" } },
        } }] });
        assert_eq!(own_playlist(&page), Some(Own { description: "Para entrenar".into(), privacy: "UNLISTED".into() }));
        assert_eq!(own_playlist(&json!({ "header": { "musicResponsiveHeaderRenderer": {} } })), None);
    }

    #[test]
    fn la_fila_de_una_playlist_lleva_su_id() {
        let row = json!({ "playlistItemData": { "videoId": "abc", "playlistSetVideoId": "S1" } });
        assert_eq!(track_row(&row, "", "", "").unwrap().set_video_id, "S1");
        // Y no ensucia el JSON de las demás.
        assert!(serde_json::to_value(Track::default()).unwrap().get("setVideoId").is_none());
    }

    #[test]
    fn pista_de_una_cancion_de_zona() {
        let song = |subtitle: &str| Item { title: "Idol".into(), subtitle: subtitle.into(), video_id: "x".into(), kind: "song".into(), ..Item::default() };
        let track = item_track(song("Canción • YOASOBI • THE BOOK 2 • 3:33"));
        assert_eq!((track.artist.as_str(), track.album.as_str(), track.duration), ("YOASOBI", "THE BOOK 2", 213.0));
        // Un año no es una duración ni un álbum, y sin tipo el artista va primero.
        let track = item_track(song("YOASOBI • 2023"));
        assert_eq!((track.artist.as_str(), track.album.as_str(), track.duration), ("YOASOBI", "", 0.0));
        assert!(all_songs(&[song("")]));
        assert!(!all_songs(&[]));
        // Álbum desde `playlistPanelVideoRenderer` (`longBylineText`).
        let panel = json!({
            "contents": [{
                "playlistPanelVideoRenderer": {
                    "videoId": "abc",
                    "title": { "runs": [{ "text": "Idol" }] },
                    "longBylineText": { "runs": [
                        { "text": "YOASOBI" },
                        { "text": " • " },
                        { "text": "THE BOOK 3", "navigationEndpoint": { "browseEndpoint": { "browseId": "MPREb_123" } } },
                        { "text": " • " },
                        { "text": "2023" }
                    ]},
                    "lengthText": { "runs": [{ "text": "3:33" }] }
                }
            }]
        });
        let tracks = panel_tracks(&panel).tracks;
        assert_eq!(tracks.len(), 1);
        assert_eq!(tracks[0].album, "THE BOOK 3");
        assert!(!all_songs(&[Item { kind: "album".into(), ..Item::default() }]));
    }

    #[test]
    fn filas_del_historial() {
        let fila = |id: &str, titulo: &str, token: &str| json!({ "musicResponsiveListItemRenderer": {
            "playlistItemData": { "videoId": id },
            "flexColumns": [
                { "musicResponsiveListItemFlexColumnRenderer": { "text": { "runs": [{ "text": titulo }] } } },
                { "musicResponsiveListItemFlexColumnRenderer": { "text": { "runs": [{ "text": "YOASOBI" }] } } },
                { "musicResponsiveListItemFlexColumnRenderer": { "text": { "runs": [{ "text": "THE BOOK" }] } } }
            ],
            "fixedColumns": [{ "musicResponsiveListItemFixedColumnRenderer": { "text": { "runs": [{ "text": "4:21" }] } } }],
            "menu": { "menuRenderer": { "items": [{ "menuServiceItemRenderer": { "serviceEndpoint": { "feedbackEndpoint": { "feedbackToken": token } } } }] } }
        }});
        let page = json!({ "contents": { "sectionListRenderer": {
            "contents": [
                { "musicShelfRenderer": { "title": { "runs": [{ "text": "Hoy" }] }, "contents": [fila("a", "アイドル", "t1")] } },
                { "musicShelfRenderer": { "title": { "runs": [{ "text": "Ayer" }] }, "contents": [fila("b", "夜に駆ける", "t2")] } }
            ],
            "continuations": [{ "nextContinuationData": { "continuation": "MAS" } }]
        }}});
        let (filas, mas) = history_rows(&page);
        assert_eq!(mas.as_deref(), Some("MAS"));
        assert_eq!(filas.len(), 2);
        assert_eq!(filas[0], HistoryItem {
            video_id: "a".into(), title: "アイドル".into(), artist: "YOASOBI".into(), album: "THE BOOK".into(),
            thumb: String::new(), duration: 261.0, group: "Hoy".into(), feedback_token: "t1".into(),
        });
        assert_eq!(filas[1].group, "Ayer");
    }

    #[test]
    fn zonas_de_inicio_carrusel_y_estanterias() {
        let page = json!({
            "contents": { "sectionListRenderer": { "contents": [
                { "musicCarouselShelfRenderer": {
                    "header": { "musicCarouselShelfBasicHeaderRenderer": { "title": { "runs": [{ "text": "Novedades" }] } } },
                    "contents": [
                        { "musicTwoRowItemRenderer": {
                            "title": { "runs": [{ "text": "THE BOOK 3" }] },
                            "subtitle": { "runs": [{ "text": "Álbum • YOASOBI" }] },
                            "thumbnailRenderer": { "musicThumbnailRenderer": { "thumbnail": { "thumbnails": [
                                { "url": "https://lh3.googleusercontent.com/abc=w226-h226-l90-rj" }
                            ] } } },
                            "navigationEndpoint": { "browseEndpoint": {
                                "browseId": "MPREb_123",
                                "browseEndpointContextSupportedConfigs": { "browseEndpointContextMusicConfig": { "pageType": "MUSIC_PAGE_TYPE_ALBUM" } }
                            } },
                            "thumbnailOverlay": { "musicItemThumbnailOverlayRenderer": { "content": { "musicPlayButtonRenderer": {
                                "playNavigationEndpoint": { "watchPlaylistEndpoint": { "playlistId": "OLAK5uy_abc" } }
                            } } } }
                        } },
                        { "musicTwoRowItemRenderer": {
                            "title": { "runs": [{ "text": "YOASOBI" }] },
                            "subtitle": { "runs": [{ "text": "Artista" }] },
                            "navigationEndpoint": { "browseEndpoint": {
                                "browseId": "UCartist1",
                                "browseEndpointContextSupportedConfigs": { "browseEndpointContextMusicConfig": { "pageType": "MUSIC_PAGE_TYPE_ARTIST" } }
                            } }
                        } },
                        { "musicTwoRowItemRenderer": {
                            "title": { "runs": [{ "text": "Podcast ignorado" }] },
                            "navigationEndpoint": { "browseEndpoint": {
                                "browseId": "MPSPP_x",
                                "browseEndpointContextSupportedConfigs": { "browseEndpointContextMusicConfig": { "pageType": "MUSIC_PAGE_TYPE_PODCAST_SHOW_DETAIL_PAGE" } }
                            } }
                        } }
                    ]
                } },
                { "itemSectionRenderer": { "contents": [
                    { "gridRenderer": {
                        "header": { "gridHeaderRenderer": { "title": { "runs": [{ "text": "Tus playlists" }] } } },
                        "items": [
                            { "musicTwoRowItemRenderer": {
                                "title": { "runs": [{ "text": "Anime OST" }] },
                                "subtitle": { "runs": [{ "text": "Playlist • Carlos" }] },
                                "navigationEndpoint": { "browseEndpoint": {
                                    "browseId": "VLPLxyz",
                                    "browseEndpointContextSupportedConfigs": { "browseEndpointContextMusicConfig": { "pageType": "MUSIC_PAGE_TYPE_PLAYLIST" } }
                                } }
                            } }
                        ]
                    } }
                ] } }
            ] } }
        });
        let found = zones(&page);
        assert_eq!(found.len(), 2);
        assert_eq!(found[0].titulo, "Novedades");
        assert_eq!(found[0].items.len(), 2);
        assert_eq!(found[0].items[0].kind, "album");
        assert_eq!(found[0].items[0].playlist_id, "OLAK5uy_abc");
        assert!(found[0].items[0].thumb.ends_with("=w544-h544-l90-rj"));
        assert_eq!(found[0].items[1].kind, "artist");
        assert_eq!(found[1].titulo, "Tus playlists");
        assert_eq!(found[1].items[0].playlist_id, "PLxyz");
    }

    #[test]
    fn pistas_de_album_y_playlist_en_filas() {
        // Fila de álbum: columna 1 son reproducciones, columna 2 vacía → hereda cabecera.
        let album_row = json!({
            "playlistItemData": { "videoId": "v1" },
            "flexColumns": [
                { "musicResponsiveListItemFlexColumnRenderer": { "text": { "runs": [{ "text": "Yoru ni Kakeru" }] } } },
                { "musicResponsiveListItemFlexColumnRenderer": { "text": { "runs": [{ "text": "450 M reproducciones" }] } } }
            ],
            "fixedColumns": [{ "musicResponsiveListItemFixedColumnRenderer": { "text": { "runs": [{ "text": "4:21" }] } } }]
        });
        let t = track_row(&album_row, "YOASOBI", "https://t/a.jpg", "THE BOOK").unwrap();
        assert_eq!((t.title.as_str(), t.artist.as_str(), t.album.as_str(), t.thumb.as_str(), t.duration),
                   ("Yoru ni Kakeru", "YOASOBI", "THE BOOK", "https://t/a.jpg", 261.0));

        // Fila de playlist: artista propio en col 1 y álbum en col 2.
        let pl_row = json!({
            "playlistItemData": { "videoId": "v2" },
            "flexColumns": [
                { "musicResponsiveListItemFlexColumnRenderer": { "text": { "runs": [{ "text": "Kick Back" }] } } },
                { "musicResponsiveListItemFlexColumnRenderer": { "text": { "runs": [{ "text": "Kenshi Yonezu" }] } } },
                { "musicResponsiveListItemFlexColumnRenderer": { "text": { "runs": [{ "text": "LOST CORNER" }] } } }
            ],
            "fixedColumns": [{ "musicResponsiveListItemFixedColumnRenderer": { "text": { "runs": [{ "text": "3:13" }] } } }]
        });
        let t2 = track_row(&pl_row, "", "", "").unwrap();
        assert_eq!((t2.artist.as_str(), t2.album.as_str(), t2.duration), ("Kenshi Yonezu", "LOST CORNER", 193.0));
    }

    #[test]
    fn cola_con_envoltorio_continuacion_y_enlaces() {
        let panel = json!({
            "contents": [
                { "playlistPanelVideoWrapperRenderer": {
                    "primaryRenderer": { "playlistPanelVideoRenderer": {
                        "videoId": "vid1",
                        "title": { "runs": [{ "text": "Gurenge" }] },
                        "longBylineText": { "runs": [
                            { "text": "LiSA", "navigationEndpoint": { "browseEndpoint": {
                                "browseId": "UC_lisa",
                                "browseEndpointContextSupportedConfigs": { "browseEndpointContextMusicConfig": { "pageType": "MUSIC_PAGE_TYPE_ARTIST" } }
                            } } },
                            { "text": " • " },
                            { "text": "LEO-NiNE", "navigationEndpoint": { "browseEndpoint": {
                                "browseId": "MPREb_leo",
                                "browseEndpointContextSupportedConfigs": { "browseEndpointContextMusicConfig": { "pageType": "MUSIC_PAGE_TYPE_ALBUM" } }
                            } } }
                        ] },
                        "lengthText": { "runs": [{ "text": "3:57" }] }
                    } },
                    "counterpart": [{ "counterpartRenderer": { "playlistPanelVideoRenderer": { "videoId": "vid1_mv" } } }]
                } }
            ],
            "continuations": [{ "nextRadioContinuationData": { "continuation": "CONT_RADIO_1" } }]
        });
        let QueuePage { tracks, radio, rest } = panel_tracks(&panel);
        assert_eq!(tracks.len(), 1);
        assert_eq!((tracks[0].video_id.as_str(), tracks[0].artist.as_str(), tracks[0].album.as_str()), ("vid1", "LiSA", "LEO-NiNE"));
        assert_eq!((radio.as_deref(), rest), (Some("CONT_RADIO_1"), None));
        // La de una lista es otra: no es una radio, es lo que falta de ella.
        let lista = json!({ "contents": [], "continuations": [{ "nextContinuationData": { "continuation": "RESTO" } }] });
        assert_eq!(panel_tracks(&lista), QueuePage { rest: Some("RESTO".into()), ..Default::default() });

        let mut links = Links::default();
        collect_links(panel.pointer("/contents/0/playlistPanelVideoWrapperRenderer/primaryRenderer/playlistPanelVideoRenderer/longBylineText/runs"), &mut links);
        assert_eq!(links.artist.as_ref().map(|a| a.browse_id.as_str()), Some("UC_lisa"));
        assert_eq!(links.album.as_ref().map(|a| a.browse_id.as_str()), Some("MPREb_leo"));
    }

    #[test]
    fn sugerencias_de_una_lista_propia() {
        let fila = |id: &str, titulo: &str| {
            let columna = |texto: &str| json!({ "musicResponsiveListItemFlexColumnRenderer": { "text": { "runs": [{ "text": texto }] } } });
            json!({ "musicResponsiveListItemRenderer": {
                "playlistItemData": { "videoId": id }, "flexColumns": [columna(titulo), columna("Artista"), columna("Álbum")] } })
        };
        // La página de la lista solo trae con qué pedirlas.
        let pagina = json!({ "contents": { "twoColumnBrowseResultsRenderer": { "secondaryContents": { "sectionListRenderer": {
            "contents": [{ "musicPlaylistShelfRenderer": { "contents": [fila("mia", "Mía")] } }],
            "continuations": [{ "nextContinuationData": { "continuation": "ABAJO" } }] } } } } });
        assert_eq!(suggestions_token(&pagina).as_deref(), Some("ABAJO"));
        assert_eq!(suggestions_token(&json!({ "contents": {} })), None);
        let primera = json!({ "continuationContents": { "sectionListContinuation": { "contents": [{ "musicShelfRenderer": {
            "contents": [fila("a", "Una"), { "otraCosa": {} }, fila("b", "Otra")],
            "continuations": [{ "reloadContinuationData": { "continuation": "OTRAS" } }] } }] } } });
        let (pistas, mas) = suggested(&primera);
        assert_eq!(pistas.iter().map(|t| (t.video_id.as_str(), t.artist.as_str())).collect::<Vec<_>>(), [("a", "Artista"), ("b", "Artista")]);
        assert_eq!(mas.as_deref(), Some("OTRAS"));
        let recarga = json!({ "continuationContents": { "musicShelfContinuation": { "contents": [fila("c", "Tercera")] } } });
        assert_eq!((suggested(&recarga).0.len(), suggested(&recarga).1), (1, None));
        assert_eq!(suggested(&json!({})), (vec![], None));
    }

    #[test]
    fn cada_fila_de_inicio_se_reconoce_sin_su_rotulo() {
        let boton = |params: &str| json!({ "x": { "title": { "runs": [{ "text": "Da igual" }] }, "moreContentButton": { "buttonRenderer": {
            "navigationEndpoint": { "clickTrackingParams": params, "watchEndpoint": { "videoId": "a" } } } } } });
        // De respuestas de verdad: la misma fila en español, en inglés y en japonés, y otra.
        for params in ["COQIEI_wCiITCN2x8veC8JgDFTMz8QUd63YonJoBA0D5BcoBBKMO50Y=", "CMoIEI_wCiITCJSMlviC8JgDFX1QTwQdYd4W05oBA0D5BcoBBNctTpA=",
                       "CK0IEI_wCiITCKGGtPiC8JgDFQIC8QUdJHoCEZoBA0D5BcoBBDwfnzE="] {
            assert_eq!(clave_de_fila(&boton(params)), "n:761");
        }
        assert_eq!(clave_de_fila(&boton("CMsCEI_wCiITCN2x8veC8JgDFTMz8QUd63YonJoBA0D6CMoBBKMO50Y=")), "n:1146");
        let pagina = json!({ "x": { "title": { "runs": [{ "navigationEndpoint": { "browseEndpoint": { "browseId": "FEmusic_new_releases_albums" } } }] } } });
        assert_eq!(clave_de_fila(&pagina), "p:FEmusic_new_releases_albums");
        for raro in ["", "%%%", "mgE", "CMsC", "//////////////////"] {
            assert_eq!(clave_de_fila(&boton(raro)), "");
        }
    }

    #[test]
    fn pasar_a_otra_edicion_y_volver() {
        let mut pista = Track { title: "フォンテーヌ".into(), video_id: "japonesa".into(), ..Track::default() };
        pista.pasa_a("de_aqui");
        assert_eq!((pista.video_id.as_str(), pista.edicion_de.as_str(), pista.title.as_str()), ("de_aqui", "japonesa", "フォンテーヌ"));
        pista.pasa_a("otra");
        assert_eq!((pista.video_id.as_str(), pista.edicion_de.as_str()), ("otra", "japonesa"));
        pista.pasa_a("japonesa");
        assert_eq!((pista.video_id.as_str(), pista.edicion_de.as_str()), ("japonesa", ""));
    }

    #[test]
    fn ficha_y_disco_de_otro_pais() {
        let enlace = |texto: &str, id: &str, tipo: &str| json!({ "text": texto, "navigationEndpoint": { "browseEndpoint": { "browseId": id,
            "browseEndpointContextSupportedConfigs": { "browseEndpointContextMusicConfig": { "pageType": tipo } } } } });
        let ficha = ficha_de(&json!({ "videoId": "x", "title": { "runs": [{ "text": "さざ波 La vaguelette" }] }, "lengthText": { "runs": [{ "text": "2:30" }] },
            "longBylineText": { "runs": [enlace("HOYO-MiX", "UC1", "MUSIC_PAGE_TYPE_ARTIST"), { "text": " y " }, { "text": "Cécilia Cara" }, { "text": " • " },
                enlace("原神-さざ波 La vaguelette", "MPREb_1", "MUSIC_PAGE_TYPE_ALBUM"), { "text": " • " }, { "text": "2023" }] } }));
        assert_eq!((ficha.pista.artist.as_str(), ficha.pista.duration), ("HOYO-MiX y Cécilia Cara", 150.0));
        assert_eq!((ficha.artista.as_str(), ficha.disco.as_str(), ficha.ano.as_str()), ("UC1", "MPREb_1", "2023"));
        let fila = |id: &str, dura: &str, gris: bool| {
            let mut fila = json!({ "playlistItemData": { "videoId": id }, "fixedColumns": [{ "musicResponsiveListItemFixedColumnRenderer": { "text": { "runs": [{ "text": dura }] } } }] });
            if gris {
                fila["musicItemRendererDisplayPolicy"] = json!("MUSIC_ITEM_RENDERER_DISPLAY_POLICY_GREY_OUT");
            }
            json!({ "musicResponsiveListItemRenderer": fila })
        };
        let disco = disco_de(&json!({ "contents": { "musicShelfRenderer": { "contents": [fila("a", "1:57", true), fila("b", "5:06", false)] } } }));
        assert_eq!(disco.filas, [Fila { video_id: "a".into(), duracion: 117.0, gris: true }, Fila { video_id: "b".into(), duracion: 306.0, gris: false }]);
    }

    #[test]
    fn cabecera_elige_caratula_no_foto_artista() {
        let header = json!({
            "straplineThumbnail": { "musicThumbnailRenderer": { "thumbnail": { "thumbnails": [{ "url": "https://img/artista.jpg" }] } } },
            "thumbnail": { "musicThumbnailRenderer": { "thumbnail": { "thumbnails": [{ "url": "https://img/disco.jpg" }] } } }
        });
        assert_eq!(header_thumb(&header), "https://img/disco.jpg");
    }
}
