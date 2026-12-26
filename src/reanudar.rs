//! Lo que sonaba al cerrar, para seguir al reabrir: volumen, cola, canción y posición.
//!
//! Dos archivos en `<config>/musicplayer/`: `reproduccion.json` (volumen, canción, posición y
//! modo de repetición: pequeño, se escribe a menudo) y `cola.json` (las pistas: solo cuando cambian).
//! Los escribe un único hilo y siempre lo último, así que el de Qt no espera al disco. Lo usa
//! `Player`; qué se hace al abrir lo dice la opción `reanudar`.

use std::{
    fs,
    path::PathBuf,
    sync::{
        atomic::{AtomicU8, Ordering},
        Condvar, LazyLock, Mutex,
    },
    thread,
    time::Duration,
};

use serde::{Deserialize, Serialize};

use crate::ytm::Track;

/// Qué se hace con la cola guardada al abrir (opción `reanudar`). El volumen se recupera siempre.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Modo {
    /// La cola y la canción donde estaban, en pausa.
    Pausa,
    /// Lo mismo, y sigue sonando.
    Sonando,
    /// Empezar de cero.
    No,
}

static MODO: AtomicU8 = AtomicU8::new(0);

pub fn set_modo(valor: &str) {
    MODO.store(match valor { "sonando" => 1, "no" => 2, _ => 0 }, Ordering::Relaxed);
}

/// La app se abre tras actualizarse con música puesta (`--reanudar`): sigue sonando.
static SIGUE: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);

pub fn sigue_sonando() {
    SIGUE.store(true, Ordering::Relaxed);
}

pub fn modo() -> Modo {
    if SIGUE.load(Ordering::Relaxed) {
        return Modo::Sonando;
    }
    match MODO.load(Ordering::Relaxed) {
        1 => Modo::Sonando,
        2 => Modo::No,
        _ => Modo::Pausa,
    }
}

/// Lo que cambia mientras suena.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct Momento {
    pub volumen: f64,
    pub mudo: bool,
    pub repetir: bool,
    pub repetir_una: bool,
    /// Canción que sonaba: su sitio en la cola y su id, para comprobar que la cola es la misma.
    pub indice: usize,
    pub video_id: String,
    pub posicion: f64,
}

impl Default for Momento {
    fn default() -> Self {
        Self { volumen: 100.0, mudo: false, repetir: false, repetir_una: false, indice: 0, video_id: String::new(), posicion: 0.0 }
    }
}

/// La cola y de dónde salió.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct Cola {
    pub pistas: Vec<Track>,
    pub contexto: (String, String),
    /// Continuación de la radio, para que siga sin fin.
    pub radio: Option<String>,
    /// Lo que falta por traer de una lista larga.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub resto: Option<String>,
    /// Desde dónde es música añadida al acabar lo elegido.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub parecidas: Option<Parecidas>,
    /// Se vació a propósito: no se llena sola hasta el final de la canción.
    #[serde(skip_serializing_if = "std::ops::Not::not")]
    pub quieta: bool,
    /// Canciones tras las que el DJ no pone nada (`dj::veta`).
    #[serde(skip_serializing_if = "Vec::is_empty")]
    pub vetadas: Vec<String>,
}

/// El tramo final de la cola que ha añadido la app para seguir con música parecida: va de `desde` al
/// final.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct Parecidas {
    pub desde: usize,
    /// Canción a la que se parecen.
    pub titulo: String,
    pub video_id: String,
}

impl Parecidas {
    /// La pista `de` de la cola pasa a `a`.
    pub fn mueve(&mut self, de: usize, a: usize) {
        if de < self.desde && a >= self.desde {
            self.desde -= 1;
        } else if de >= self.desde && a < self.desde {
            self.desde += 1;
        }
    }

    /// Entran `cuantas` pistas en `sitio`. Justo en el límite son de lo elegido.
    pub fn entran(&mut self, sitio: usize, cuantas: usize) {
        if sitio <= self.desde {
            self.desde += cuantas;
        }
    }

    pub fn sale(&mut self, sitio: usize) {
        if sitio < self.desde {
            self.desde -= 1;
        }
    }
}

/// Al final de una canción no queda nada que oír: se vuelve al principio.
const FINAL: f64 = 5.0;

impl Momento {
    /// Pista de `cola` y segundo por donde seguir, o `None` si no hay cola. Si la canción no está
    /// donde se apuntó (los dos archivos se escribieron a destiempo), se busca por su id.
    pub fn punto(&self, cola: &Cola) -> Option<(usize, f64)> {
        let es = |i: usize| cola.pistas.get(i).is_some_and(|p| p.video_id == self.video_id);
        let indice = if es(self.indice) { Some(self.indice) } else { (0..cola.pistas.len()).find(|&i| es(i)) };
        let Some(indice) = indice else { return (!cola.pistas.is_empty()).then_some((0, 0.0)) };
        let duracion = cola.pistas[indice].duration;
        let valida = self.posicion.is_finite() && self.posicion > 0.0 && (duracion <= 0.0 || self.posicion < duracion - FINAL);
        Some((indice, if valida { self.posicion } else { 0.0 }))
    }
}

fn ruta(nombre: &str) -> Option<PathBuf> {
    dirs::config_dir().map(|dir| dir.join("musicplayer").join(nombre))
}

fn lee<T: Default + for<'a> Deserialize<'a>>(nombre: &str) -> T {
    ruta(nombre)
        .and_then(|path| fs::read_to_string(path).ok())
        .and_then(|texto| serde_json::from_str(&texto).inspect_err(|error| eprintln!("reanudar: {nombre}: {error}")).ok())
        .unwrap_or_default()
}

/// Lo guardado la última vez. Lee del disco: desde un hilo.
pub fn leer() -> (Momento, Cola) {
    let mut momento: Momento = lee("reproduccion.json");
    if !momento.volumen.is_finite() {
        momento.volumen = 100.0;
    }
    momento.volumen = momento.volumen.clamp(0.0, 100.0);
    (momento, lee("cola.json"))
}

#[derive(Default)]
struct Pendiente {
    momento: Option<Momento>,
    cola: Option<Cola>,
    escribiendo: bool,
    /// La app se cierra: no se espera a agrupar cambios.
    prisa: bool,
}

/// Cambios seguidos (arrastrar el volumen) se escriben una vez.
const AGRUPA: Duration = Duration::from_millis(300);

static PENDIENTE: LazyLock<(Mutex<Pendiente>, Condvar)> = LazyLock::new(Default::default);

fn escribe(nombre: &str, valor: &impl Serialize) {
    let Some(path) = ruta(nombre) else { return };
    let texto = serde_json::to_string(valor).unwrap_or_default();
    if let Err(error) = crate::settings::write_atomic(&path, &texto) {
        eprintln!("reanudar: guardar en {}: {error}", path.display());
    }
}

fn encola(cambia: impl FnOnce(&mut Pendiente)) {
    let Ok(mut pendiente) = PENDIENTE.0.lock() else { return };
    cambia(&mut pendiente);
    if pendiente.escribiendo {
        return;
    }
    pendiente.escribiendo = true;
    thread::spawn(|| loop {
        let (momento, cola) = {
            let Ok(pendiente) = PENDIENTE.0.lock() else { return };
            let Ok((mut pendiente, _)) = PENDIENTE.1.wait_timeout_while(pendiente, AGRUPA, |p| !p.prisa) else { return };
            if pendiente.momento.is_none() && pendiente.cola.is_none() {
                pendiente.escribiendo = false;
                PENDIENTE.1.notify_all();
                return;
            }
            (pendiente.momento.take(), pendiente.cola.take())
        };
        if let Some(cola) = cola {
            escribe("cola.json", &cola);
        }
        if let Some(momento) = momento {
            escribe("reproduccion.json", &momento);
        }
    });
}

pub fn guarda_momento(momento: Momento) {
    encola(|pendiente| pendiente.momento = Some(momento));
}

pub fn guarda_cola(cola: Cola) {
    encola(|pendiente| pendiente.cola = Some(cola));
}

/// Espera a que lo pendiente esté en disco (al salir), un par de segundos como mucho.
pub fn volcar() {
    let Ok(mut pendiente) = PENDIENTE.0.lock() else { return };
    pendiente.prisa = true;
    PENDIENTE.1.notify_all();
    let _ = PENDIENTE.1.wait_timeout_while(pendiente, Duration::from_secs(2), |p| p.escribiendo);
}

#[cfg(test)]
mod tests {
    use super::*;

    fn cola() -> Cola {
        let pista = |id: &str| Track { video_id: id.into(), duration: 200.0, ..Track::default() };
        Cola { pistas: vec![pista("a"), pista("b"), pista("c")], ..Cola::default() }
    }

    fn en(indice: usize, id: &str, posicion: f64) -> Momento {
        Momento { indice, video_id: id.into(), posicion, ..Momento::default() }
    }

    #[test]
    fn sigue_por_donde_iba() {
        assert_eq!(en(1, "b", 42.5).punto(&cola()), Some((1, 42.5)));
        // La cola cambió de sitio: se busca por el id.
        assert_eq!(en(0, "c", 10.0).punto(&cola()), Some((2, 10.0)));
        // Ya no está: desde el principio de la cola.
        assert_eq!(en(1, "z", 10.0).punto(&cola()), Some((0, 0.0)));
        // Acabada o con una posición imposible: desde su principio.
        assert_eq!(en(2, "c", 197.0).punto(&cola()), Some((2, 0.0)));
        assert_eq!(en(2, "c", f64::NAN).punto(&cola()), Some((2, 0.0)));
        assert_eq!(en(0, "a", 5.0).punto(&Cola::default()), None);
    }

    #[test]
    fn lee_archivos_viejos_o_incompletos() {
        let momento: Momento = serde_json::from_str(r#"{ "volumen": 35 }"#).unwrap();
        assert_eq!((momento.volumen, momento.mudo, momento.indice), (35.0, false, 0));
        let entera = Cola { contexto: ("radio".into(), "a".into()), radio: Some("mas".into()), ..cola() };
        let otra: Cola = serde_json::from_str(&serde_json::to_string(&entera).unwrap()).unwrap();
        assert_eq!(otra, entera);
    }
}
