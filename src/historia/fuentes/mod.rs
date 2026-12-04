//! Fuentes de escuchas además de la propia app (F1, que llega por el hilo de plugins):
//!
//! - `ytm_sync` (F2): el historial de la cuenta de YouTube Music, por diferencias con un ancla.
//! - `takeout` (F3, F6): importadores en streaming de Google Takeout, Last.fm y ListenBrainz.
//! - `lastfm_sync` (F4) y `listenbrainz_sync` (F5): lectura incremental de sus escuchas.
//!
//! Cada fuente separa la red (en un hilo aparte) de lo que toca el índice (en el hilo de la
//! historia), para que una descarga lenta no frene las consultas de la interfaz.

pub mod lastfm_sync;
pub mod listenbrainz_sync;
pub mod takeout;
pub mod ytm_sync;
pub mod zip;

use std::{
    sync::{LazyLock, Mutex},
    thread,
    time::{Duration, Instant},
};

static TURNOS: LazyLock<Mutex<Vec<(&'static str, Instant)>>> = LazyLock::new(Default::default);

/// Espera hasta que hayan pasado `separacion` desde la última petición a `servicio` (de cualquier
/// hilo). Last.fm: 1 s; YouTube Music: 2 s en el relleno. ListenBrainz usa el suyo
/// (`listenbrainz::get`).
pub fn esperar_turno(servicio: &'static str, separacion: Duration) {
    // El turno se reserva con el cerrojo puesto y se espera fuera, sin frenar a otros servicios.
    let espera = {
        let Ok(mut turnos) = TURNOS.lock() else { return };
        let ahora = Instant::now();
        let siguiente = turnos
            .iter()
            .find(|(nombre, _)| *nombre == servicio)
            .map_or(ahora, |(_, ultima)| (*ultima + separacion).max(ahora));
        turnos.retain(|(nombre, _)| *nombre != servicio);
        turnos.push((servicio, siguiente));
        siguiente - ahora
    };
    if !espera.is_zero() {
        thread::sleep(espera);
    }
}
