//! Lectura incremental de ListenBrainz (F5): `/1/user/{u}/listens` (con `listenbrainz::get`, que
//! espacia las peticiones). ListenBrainz pide no recorrer el historial entero por aquí: la
//! primera vez solo se leen los últimos 30 días y el resto entra con su exportación (ZIP,
//! `takeout.rs`). Las escuchas que envió esta app (`submission_client = "musicplayer"`) se
//! reconocen y se unen a la escucha local (regla de identidad de `fusion`).
//!
//! También guarda, como mucho una vez por semana, las estadísticas del año («year in music»),
//! que solo ListenBrainz sabe calcular (géneros, eras, usuarios parecidos).

use serde_json::Value;

use super::takeout::desde_listenbrainz;
use crate::{
    historia::fusion::Escucha,
    listenbrainz::{encode, get},
};

/// Escuchas por petición (el máximo de la API).
const POR_PAGINA: usize = 1000;
/// Peticiones por sincronización.
const MAX_PAGINAS: usize = 10;
/// Días que se leen la primera vez.
pub const DIAS_INICIALES: i64 = 30;
pub const CLAVE_CURSOR: &str = "listenbrainz:ultimo_ts";

pub fn convertir(respuesta: &Value) -> Vec<Escucha> {
    respuesta
        .pointer("/payload/listens")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter_map(desde_listenbrainz)
        .collect()
}

/// Resultado de una lectura.
#[derive(Debug, Default)]
pub struct Descarga {
    pub escuchas: Vec<Escucha>,
    pub cursor: i64,
    /// Había más de las que se leyeron (se avisa: el resto, con la exportación).
    pub incompleta: bool,
}

/// Red: las escuchas posteriores a `cursor`, de las más nuevas hacia atrás (`max_ts`).
pub fn descargar(usuario: &str, cursor: i64, ahora: i64) -> Result<Descarga, String> {
    let mut out = Descarga { cursor, ..Descarga::default() };
    let mut tope = ahora + 1;
    for _ in 0..MAX_PAGINAS {
        let ruta = format!("/user/{}/listens?max_ts={tope}&count={POR_PAGINA}", encode(usuario));
        let Some(respuesta) = get(&ruta, None)? else { break };
        let lote = convertir(&respuesta);
        let leidas = respuesta.pointer("/payload/listens").and_then(Value::as_array).map_or(0, Vec::len);
        let mas_vieja = lote.iter().map(|e| e.inicio).min();
        let nuevas: Vec<Escucha> = lote.into_iter().filter(|e| e.inicio > cursor).collect();
        let llego_al_cursor = mas_vieja.is_none_or(|t| t <= cursor);
        out.cursor = nuevas.iter().map(|e| e.inicio).max().unwrap_or(out.cursor).max(out.cursor);
        out.escuchas.extend(nuevas);
        if llego_al_cursor || leidas < POR_PAGINA {
            return Ok(out);
        }
        tope = mas_vieja.unwrap_or(cursor);
    }
    out.incompleta = true;
    Ok(out)
}

/// Estadísticas del año de ListenBrainz («year in music»); `None` si aún no las tiene.
pub fn estadisticas_del_ano(usuario: &str, anio: i32) -> Result<Option<Value>, String> {
    let respuesta = get(&format!("/stats/user/{}/year-in-music/{anio}", encode(usuario)), None)?;
    Ok(respuesta.map(|valor| valor.get("payload").cloned().unwrap_or(valor)))
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn convierte_y_reconoce_las_de_esta_app() {
        let respuesta = json!({ "payload": { "count": 2, "listens": [
            { "listened_at": 1793000300, "track_metadata": { "artist_name": "Eve", "track_name": "廻廻奇譚",
              "additional_info": { "submission_client": "Pano Scrobbler" } } },
            { "listened_at": 1793000000, "track_metadata": { "artist_name": "Ado", "track_name": "唱",
              "additional_info": { "submission_client": "musicplayer", "origin_url": "https://music.youtube.com/watch?v=abc" } } }
        ]}});
        let escuchas = convertir(&respuesta);
        assert_eq!(escuchas.len(), 2);
        assert!(!escuchas[0].de_esta_app && escuchas[1].de_esta_app);
        assert_eq!(escuchas[1].video_id, "abc");
    }
}
