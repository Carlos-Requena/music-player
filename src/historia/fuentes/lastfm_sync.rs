//! Lectura incremental de Last.fm (F4): `user.getRecentTracks` con la clave de API de
//! `plugins.json` (sin firma ni sesión), 200 por página, desde el último `uts` guardado + 1.
//!
//! Las páginas van de lo más nuevo a lo más viejo, así que se recorren **al revés** (de la última
//! a la primera): cada página leída deja el cursor en su escucha más reciente y, si la lectura se
//! corta (`MAX_PAGINAS` por vez o un error), la siguiente sigue donde se quedó sin saltarse
//! nada. Una petición por segundo como mucho (Last.fm no publica su límite, «error 29»).

use std::time::Duration;

use serde_json::Value;

use super::{esperar_turno, takeout::desde_lastfm};
use crate::{historia::fusion::Escucha, listenbrainz::encode};

const API: &str = "https://ws.audioscrobbler.com/2.0/";
/// Páginas por sincronización (200 escuchas cada una).
pub const MAX_PAGINAS: u32 = 25;
pub const CLAVE_CURSOR: &str = "lastfm:ultimo_uts";

/// Escuchas de una respuesta y el total de páginas.
pub fn convertir(respuesta: &Value) -> (Vec<Escucha>, u32) {
    let pistas = respuesta.pointer("/recenttracks/track");
    // Con una sola pista, Last.fm devuelve un objeto en vez de un array.
    let lista: Vec<&Value> = match pistas {
        Some(Value::Array(lista)) => lista.iter().collect(),
        Some(objeto @ Value::Object(_)) => vec![objeto],
        _ => Vec::new(),
    };
    let total = respuesta
        .pointer("/recenttracks/@attr/totalPages")
        .and_then(|t| t.as_str().and_then(|t| t.parse().ok()).or_else(|| t.as_u64().map(|n| n as u32)))
        .unwrap_or(0);
    (lista.into_iter().filter_map(desde_lastfm).collect(), total)
}

fn pagina(clave: &str, usuario: &str, desde: i64, pagina: u32) -> Result<Value, String> {
    esperar_turno("lastfm", Duration::from_secs(1));
    let url = format!(
        "{API}?method=user.getrecenttracks&user={}&api_key={}&format=json&limit=200&from={desde}&page={pagina}",
        encode(usuario),
        encode(clave)
    );
    let mut respuesta = crate::ytm::http()
        .get(&url)
        .header("User-Agent", concat!("musicplayer/", env!("CARGO_PKG_VERSION")))
        .config()
        .http_status_as_error(false)
        .build()
        .call()
        .map_err(|error| format!("Last.fm no responde: {error}"))?;
    let valor: Value = respuesta.body_mut().read_json().map_err(|error| format!("Respuesta de Last.fm ilegible: {error}"))?;
    if let Some(mensaje) = valor["message"].as_str().filter(|_| valor["error"].is_number()) {
        return Err(format!("Last.fm: {mensaje}"));
    }
    Ok(valor)
}

/// Resultado de una lectura.
#[derive(Debug, Default)]
pub struct Descarga {
    pub escuchas: Vec<Escucha>,
    /// Nuevo cursor (el `uts` más reciente leído sin huecos por debajo).
    pub cursor: i64,
    /// Quedan páginas para la próxima vez.
    pub pendiente: bool,
}

/// Red: lee las escuchas posteriores a `cursor`. Se llama fuera del hilo de la historia.
pub fn descargar(clave: &str, usuario: &str, cursor: i64) -> Result<Descarga, String> {
    let desde = cursor + 1;
    let primera = pagina(clave, usuario, desde, 1)?;
    let (escuchas_primera, total) = convertir(&primera);
    let mut out = Descarga { cursor, ..Descarga::default() };
    if total <= 1 {
        out.cursor = escuchas_primera.iter().map(|e| e.inicio).max().unwrap_or(cursor).max(cursor);
        out.escuchas = escuchas_primera;
        return Ok(out);
    }
    // De la página más vieja a la más nueva.
    let mut leidas = 1;
    for numero in (1..=total).rev() {
        let escuchas = if numero == 1 {
            escuchas_primera.clone()
        } else {
            if leidas >= MAX_PAGINAS {
                out.pendiente = true;
                break;
            }
            leidas += 1;
            match pagina(clave, usuario, desde, numero) {
                Ok(valor) => convertir(&valor).0,
                Err(error) if out.escuchas.is_empty() => return Err(error),
                Err(error) => {
                    eprintln!("historia: Last.fm página {numero}: {error}");
                    out.pendiente = true;
                    break;
                }
            }
        };
        out.cursor = escuchas.iter().map(|e| e.inicio).max().unwrap_or(out.cursor).max(out.cursor);
        out.escuchas.extend(escuchas);
    }
    Ok(out)
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn convierte_paginas_e_ignora_lo_que_suena() {
        let respuesta = json!({ "recenttracks": {
            "@attr": { "totalPages": "3", "page": "1" },
            "track": [
                { "name": "Ahora", "artist": { "#text": "X" }, "@attr": { "nowplaying": "true" } },
                { "name": "Copenhague", "artist": { "#text": "Vetusta Morla" }, "album": { "#text": "Mapas" }, "date": { "uts": "1793000100" } },
                { "name": "Lemon", "artist": { "#text": "Kenshi Yonezu" }, "date": { "uts": "1793000000" } }
            ]
        }});
        let (escuchas, total) = convertir(&respuesta);
        assert_eq!(total, 3);
        assert_eq!(escuchas.len(), 2);
        assert_eq!((escuchas[0].inicio, escuchas[0].album.as_str()), (1_793_000_100, "Mapas"));
        assert!(escuchas[0].uid.starts_with("F:1793000100:"));
        // Una sola pista llega como objeto.
        let una = json!({ "recenttracks": { "@attr": { "totalPages": 1 }, "track": { "name": "Lemon", "artist": { "#text": "K" }, "date": { "uts": 5 } } } });
        assert_eq!(convertir(&una).0.len(), 1);
    }
}
