//! Canciones que no te gustan: no vuelven a salir en la radio. Se guardan en este equipo
//! (`<config>/musicplayer/no-me-gusta.json`), así que funcionan también sin sesión; con ella, además se
//! le dice a la cuenta (`ytm::dislike`), que las tiene en cuenta en sus recomendaciones.

use std::{
    collections::HashSet,
    fs,
    path::PathBuf,
    sync::{LazyLock, Mutex},
};

use crate::ytm::Track;

static RECHAZADAS: LazyLock<Mutex<HashSet<String>>> = LazyLock::new(|| {
    let leidas = ruta().and_then(|path| fs::read_to_string(path).ok()).and_then(|texto| serde_json::from_str(&texto).ok());
    Mutex::new(leidas.unwrap_or_default())
});

fn ruta() -> Option<PathBuf> {
    dirs::config_dir().map(|dir| dir.join("musicplayer").join("no-me-gusta.json"))
}

/// Rechaza `video_id` o le quita el rechazo, y lo guarda. Toca el disco: desde un hilo.
pub fn marca(video_id: &str, rechazada: bool) {
    let Ok(mut rechazadas) = RECHAZADAS.lock() else { return };
    let cambia = if rechazada { rechazadas.insert(video_id.to_owned()) } else { rechazadas.remove(video_id) };
    if !cambia {
        return;
    }
    let mut lista: Vec<&String> = rechazadas.iter().collect();
    lista.sort();
    let Some(path) = ruta() else { return };
    if let Err(error) = crate::settings::write_atomic(&path, &serde_json::to_string(&lista).unwrap_or_default()) {
        eprintln!("no me gusta: guardar en {}: {error}", path.display());
    }
}

/// Todas, como JSON `["videoId", …]`.
pub fn json() -> String {
    RECHAZADAS.lock().ok().and_then(|rechazadas| serde_json::to_string(&*rechazadas).ok()).unwrap_or_else(|| "[]".to_owned())
}

/// Quita de una radio las rechazadas. La que se ha elegido (`salvo`) se queda: la has pedido tú.
pub fn filtra(tracks: &mut Vec<Track>, salvo: &str) {
    if let Ok(rechazadas) = RECHAZADAS.lock() {
        tracks.retain(|track| track.video_id == salvo || !rechazadas.contains(&track.video_id));
    }
}
