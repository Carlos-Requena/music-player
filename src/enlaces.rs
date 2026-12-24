//! Enlaces de YouTube Music y YouTube: qué abre uno pegado y cuál es el de cada elemento.

use crate::ytm::Item;

/// Un id de YouTube solo lleva letras, números, guion y subrayado.
fn id(texto: &str) -> Option<String> {
    let valido = !texto.is_empty() && texto.len() <= 128 && texto.bytes().all(|b| b.is_ascii_alphanumeric() || matches!(b, b'-' | b'_'));
    valido.then(|| texto.to_owned())
}

fn cancion(video: &str, lista: Option<String>) -> Option<Item> {
    // «RD…» es la radio de la canción: la app ya pone la suya. «RDCLAK…» sí son listas de YouTube Music.
    let playlist_id = lista.filter(|lista| !lista.starts_with("RD") || lista.starts_with("RDCLAK")).unwrap_or_default();
    Some(Item { kind: "song".into(), video_id: id(video)?, playlist_id, ..Item::default() })
}

fn lista(playlist: &str) -> Option<Item> {
    let playlist_id = id(playlist)?;
    // «OLAK5uy_…» es la lista de un álbum.
    let kind = if playlist_id.starts_with("OLAK") { "album" } else { "playlist" };
    let browse_id = if kind == "playlist" { format!("VL{playlist_id}") } else { String::new() };
    Some(Item { kind: kind.into(), playlist_id, browse_id, ..Item::default() })
}

/// Lo que abre `texto` si es un enlace de YouTube o YouTube Music: una canción (con su lista, si la
/// trae), una playlist, un álbum o un artista, solo con sus ids. `None` si es otra cosa.
pub fn analiza(texto: &str) -> Option<Item> {
    let texto = texto.trim();
    if texto.contains(char::is_whitespace) {
        return None;
    }
    let resto = texto.strip_prefix("https://").or_else(|| texto.strip_prefix("http://")).unwrap_or(texto);
    let (servidor, ruta) = resto.split_once('/')?;
    let servidor = servidor.to_ascii_lowercase();
    let ruta = ruta.split('#').next().unwrap_or_default();
    let (ruta, consulta) = ruta.split_once('?').unwrap_or((ruta, ""));
    let parametro = |nombre: &str| {
        consulta.split('&').filter_map(|par| par.split_once('=')).find(|(clave, _)| *clave == nombre).and_then(|(_, valor)| id(valor))
    };
    let mut partes = ruta.split('/').filter(|parte| !parte.is_empty());
    let (primera, segunda) = (partes.next().unwrap_or_default(), partes.next().unwrap_or_default());

    if servidor == "youtu.be" {
        return cancion(primera, parametro("list"));
    }
    if !matches!(servidor.as_str(), "music.youtube.com" | "www.youtube.com" | "youtube.com" | "m.youtube.com") {
        return None;
    }
    match primera {
        "watch" => match parametro("v") {
            Some(video) => cancion(&video, parametro("list")),
            None => lista(&parametro("list")?),
        },
        "playlist" => lista(&parametro("list")?),
        "shorts" | "live" | "embed" => cancion(segunda, None),
        "channel" => Some(Item { kind: "artist".into(), browse_id: id(segunda).filter(|canal| canal.starts_with("UC"))?, ..Item::default() }),
        "browse" => {
            let destino = id(segunda)?;
            if let Some(playlist) = destino.strip_prefix("VL") {
                return lista(playlist);
            }
            let kind = if destino.starts_with("MPREb_") { "album" } else if destino.starts_with("UC") { "artist" } else { return None };
            Some(Item { kind: kind.into(), browse_id: destino, ..Item::default() })
        }
        _ => None,
    }
}

/// Enlace de YouTube Music de un elemento (JSON de `Item` o de `Track`), o vacío si no tiene.
pub fn enlace(valor: &serde_json::Value) -> String {
    const BASE: &str = "https://music.youtube.com";
    let campo = |clave: &str| valor[clave].as_str().and_then(id);
    // Una canción de «Me gusta» lleva también su lista: manda la canción.
    if let Some(video) = campo("videoId") {
        return format!("{BASE}/watch?v={video}");
    }
    if let Some(playlist) = campo("playlistId") {
        return format!("{BASE}/playlist?list={playlist}");
    }
    match campo("browseId") {
        Some(canal) if canal.starts_with("UC") => format!("{BASE}/channel/{canal}"),
        Some(pagina) if pagina.starts_with("MPREb_") => format!("{BASE}/browse/{pagina}"),
        _ => String::new(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn partes(texto: &str) -> Option<(String, String, String, String)> {
        analiza(texto).map(|i| (i.kind, i.video_id, i.playlist_id, i.browse_id))
    }

    fn son(kind: &str, video: &str, lista: &str, browse: &str) -> Option<(String, String, String, String)> {
        Some((kind.into(), video.into(), lista.into(), browse.into()))
    }

    #[test]
    fn canciones() {
        assert_eq!(partes("https://music.youtube.com/watch?v=dQw4w9WgXcQ&si=abc"), son("song", "dQw4w9WgXcQ", "", ""));
        assert_eq!(partes(" https://youtu.be/dQw4w9WgXcQ?si=x&t=4 "), son("song", "dQw4w9WgXcQ", "", ""));
        assert_eq!(partes("https://www.youtube.com/watch?v=dQw4w9WgXcQ&list=PL123#t"), son("song", "dQw4w9WgXcQ", "PL123", ""));
        // La radio de la canción no es una lista de verdad.
        assert_eq!(partes("music.youtube.com/watch?v=dQw4w9WgXcQ&list=RDAMVMdQw4w9WgXcQ"), son("song", "dQw4w9WgXcQ", "", ""));
        assert_eq!(partes("https://music.youtube.com/watch?v=abc&list=RDCLAK5uy_1"), son("song", "abc", "RDCLAK5uy_1", ""));
        assert_eq!(partes("https://youtube.com/shorts/abc_-1"), son("song", "abc_-1", "", ""));
    }

    #[test]
    fn listas_albumes_y_artistas() {
        assert_eq!(partes("https://music.youtube.com/playlist?list=PL123&si=x"), son("playlist", "", "PL123", "VLPL123"));
        assert_eq!(partes("https://music.youtube.com/playlist?list=OLAK5uy_x"), son("album", "", "OLAK5uy_x", ""));
        assert_eq!(partes("https://music.youtube.com/browse/VLPL9"), son("playlist", "", "PL9", "VLPL9"));
        assert_eq!(partes("https://music.youtube.com/browse/MPREb_abc"), son("album", "", "", "MPREb_abc"));
        assert_eq!(partes("https://music.youtube.com/channel/UCabc"), son("artist", "", "", "UCabc"));
    }

    #[test]
    fn lo_que_no_es_un_enlace() {
        for texto in ["", "lisa gurenge", "https://example.com/watch?v=abc", "https://music.youtube.com/", "https://music.youtube.com/watch?v=",
                      "https://music.youtube.com/watch?v=a%20b", "https://music.youtube.com/library", "https://youtu.be/",
                      "https://evil.com/music.youtube.com/watch?v=abc"] {
            assert_eq!(partes(texto), None, "{texto}");
        }
    }

    #[test]
    fn ida_y_vuelta() {
        let de = |json: serde_json::Value| enlace(&json);
        assert_eq!(de(serde_json::json!({ "videoId": "abc", "playlistId": "LM" })), "https://music.youtube.com/watch?v=abc");
        assert_eq!(de(serde_json::json!({ "playlistId": "PL1", "videoId": "" })), "https://music.youtube.com/playlist?list=PL1");
        assert_eq!(de(serde_json::json!({ "browseId": "UCx" })), "https://music.youtube.com/channel/UCx");
        assert_eq!(de(serde_json::json!({ "title": "zona" })), "");
        assert_eq!(analiza(&de(serde_json::json!({ "browseId": "MPREb_1" }))).unwrap().browse_id, "MPREb_1");
    }
}
