//! Por dónde suena: las salidas de audio que ve mpv, la elegida en Opciones (`salida`) y la que se
//! usa de verdad. Si la elegida no está enchufada, o no se deja abrir, se usa la del sistema hasta que
//! vuelva. Todos los motores arrancan con `efectiva()`; `Player` se la cambia cuando varía.

use std::sync::Mutex;

use serde::Serialize;

/// La del sistema, como la llama mpv.
pub const SISTEMA: &str = "auto";

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Salida {
    pub id: String,
    pub nombre: String,
}

/// Una fila de la lista para QML.
#[derive(Debug, PartialEq, Serialize)]
pub struct Fila {
    /// Vacío, la del sistema.
    pub id: String,
    pub nombre: String,
    pub elegida: bool,
    /// Por la que suena ahora.
    pub activa: bool,
    /// Elegida, pero no está o no se ha podido abrir.
    pub falta: bool,
}

#[derive(Default)]
struct Estado {
    /// `None` hasta que un mpv la da por primera vez.
    lista: Option<Vec<Salida>>,
    /// Vacía, la del sistema.
    elegida: String,
    /// Nombre de la elegida, para enseñarlo aunque no esté.
    nombre: String,
    /// mpv no ha podido abrir la elegida aunque está en la lista: no se insiste hasta que cambie algo.
    caida: bool,
}

static ESTADO: Mutex<Estado> =
    Mutex::new(Estado { lista: None, elegida: String::new(), nombre: String::new(), caida: false });

impl Estado {
    fn esta(&self) -> bool {
        // Sin lista todavía se confía en que siga ahí: empezar por los altavoces y saltar a los
        // auriculares se oiría.
        self.lista.as_ref().is_none_or(|lista| lista.iter().any(|salida| salida.id == self.elegida))
    }

    fn efectiva(&self) -> &str {
        if self.elegida.is_empty() || self.caida || !self.esta() {
            SISTEMA
        } else {
            &self.elegida
        }
    }

    fn filas(&self) -> Vec<Fila> {
        let activa = self.efectiva();
        let mut filas = vec![Fila {
            id: String::new(),
            nombre: String::new(),
            elegida: self.elegida.is_empty(),
            activa: activa == SISTEMA,
            falta: false,
        }];
        let lista = self.lista.as_deref().unwrap_or_default();
        filas.extend(lista.iter().map(|salida| {
            let elegida = salida.id == self.elegida;
            Fila { id: salida.id.clone(), nombre: salida.nombre.clone(), elegida, activa: salida.id == activa, falta: elegida && self.caida }
        }));
        if !self.elegida.is_empty() && !lista.iter().any(|salida| salida.id == self.elegida) {
            let nombre = if self.nombre.is_empty() { &self.elegida } else { &self.nombre };
            filas.push(Fila { id: self.elegida.clone(), nombre: nombre.clone(), elegida: true, activa: activa == self.elegida, falta: self.lista.is_some() });
        }
        filas
    }
}

/// Nombre de la salida por la que suena; vacío si es la del sistema.
pub fn nombre() -> String {
    ESTADO.lock().ok().and_then(|estado| estado.filas().into_iter().find(|fila| fila.activa)).map(|fila| fila.nombre).unwrap_or_default()
}

/// Las salidas de un solo motor de audio a partir de `audio-device-list`. mpv las repite por cada uno
/// que sabe usar (`coreaudio/…` y `avfoundation/…`) en su orden de preferencia: vale el primero que
/// tenga alguna. Las que no llevan `motor/` son «la que ese motor tenga por defecto»: es la del sistema.
/// Dos aparatos con el mismo nombre se numeran.
pub fn filtra(todas: &[(String, String)]) -> Vec<Salida> {
    let motor = |id: &str| id.split_once('/').map(|(motor, _)| motor.to_owned());
    let Some(primero) = todas.iter().find_map(|(id, _)| motor(id)) else { return Vec::new() };
    let mut salidas: Vec<Salida> = Vec::new();
    for (id, nombre) in todas.iter().filter(|(id, _)| motor(id).as_deref() == Some(&primero)) {
        if salidas.iter().any(|salida| salida.id == *id) {
            continue;
        }
        let base = match nombre.trim() {
            "" => id.split_once('/').map_or(id.as_str(), |(_, resto)| resto),
            nombre => nombre,
        };
        let mut nombre = base.to_owned();
        let mut n = 2;
        while salidas.iter().any(|salida| salida.nombre == nombre) {
            nombre = format!("{base} ({n})");
            n += 1;
        }
        salidas.push(Salida { id: id.clone(), nombre });
    }
    salidas
}

/// Cambia el estado y dice si la salida efectiva ya no es la misma.
fn cambia(f: impl FnOnce(&mut Estado)) -> bool {
    let Ok(mut estado) = ESTADO.lock() else { return false };
    let antes = estado.efectiva().to_owned();
    f(&mut estado);
    antes != estado.efectiva()
}

/// La elegida en Opciones (vacía, la del sistema) y su nombre.
pub fn elige(id: &str, nombre: &str) {
    cambia(|estado| {
        if estado.elegida != id {
            estado.caida = false;
        }
        estado.elegida = id.to_owned();
        estado.nombre = nombre.to_owned();
    });
}

/// mpv da la lista, al arrancar y cada vez que se enchufa o desenchufa algo. `true` si hay que cambiar
/// de salida.
pub fn llegan(todas: &[(String, String)]) -> bool {
    let lista = filtra(todas);
    cambia(|estado| {
        if estado.lista.as_ref() != Some(&lista) {
            estado.caida = false;
        }
        estado.lista = Some(lista);
    })
}

/// mpv se ha quedado sin salida. `true` si queda la del sistema por probar.
pub fn cae() -> bool {
    cambia(|estado| estado.caida = !estado.elegida.is_empty())
}

/// La que deben usar los motores, tal como la quiere `audio-device`.
pub fn efectiva() -> String {
    ESTADO.lock().map_or_else(|_| SISTEMA.to_owned(), |estado| estado.efectiva().to_owned())
}

/// Las filas como JSON para QML.
pub fn json() -> String {
    ESTADO.lock().ok().and_then(|estado| serde_json::to_string(&estado.filas()).ok()).unwrap_or_else(|| "[]".to_owned())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn pares(ids: &[(&str, &str)]) -> Vec<(String, String)> {
        ids.iter().map(|(id, nombre)| (id.to_string(), nombre.to_string())).collect()
    }

    fn estado(elegida: &str, lista: Option<&[(&str, &str)]>) -> Estado {
        Estado { lista: lista.map(|l| filtra(&pares(l))), elegida: elegida.into(), nombre: "Cascos".into(), caida: false }
    }

    #[test]
    fn se_queda_con_un_motor_y_numera_las_repetidas() {
        let mac = pares(&[
            ("auto", "Autoselect device"),
            ("coreaudio/A", "Altavoces"),
            ("coreaudio/B", "DAC"),
            ("coreaudio/C", "DAC"),
            ("avfoundation/A", "Altavoces"),
        ]);
        let nombres: Vec<String> = filtra(&mac).into_iter().map(|s| s.nombre).collect();
        assert_eq!(nombres, ["Altavoces", "DAC", "DAC (2)"]);
        // Linux: «pipewire» a secas es la de por defecto; sin nombre se enseña el id.
        let linux = pares(&[("auto", ""), ("pipewire", "Default (pipewire)"), ("pipewire/alsa.x", ""), ("alsa", "Default (alsa)"), ("alsa/hw", "HW")]);
        assert_eq!(filtra(&linux), [Salida { id: "pipewire/alsa.x".into(), nombre: "alsa.x".into() }]);
        assert!(filtra(&pares(&[("auto", "x")])).is_empty());
    }

    #[test]
    fn si_la_elegida_se_pierde_suena_la_del_sistema_y_vuelve_con_ella() {
        let con: &[(&str, &str)] = &[("auto", ""), ("coreaudio/A", "Altavoces"), ("coreaudio/B", "Cascos")];
        let sin = &con[..2];
        assert_eq!(estado("", Some(con)).efectiva(), SISTEMA);
        assert_eq!(estado("coreaudio/B", Some(con)).efectiva(), "coreaudio/B");
        assert_eq!(estado("coreaudio/B", Some(sin)).efectiva(), SISTEMA);
        // Antes de saber la lista, la elegida.
        assert_eq!(estado("coreaudio/B", None).efectiva(), "coreaudio/B");
        // La perdida sigue en la lista, marcada y con su nombre.
        let filas = estado("coreaudio/B", Some(sin)).filas();
        let ultima = filas.last().unwrap();
        assert!(filas[0].activa && !filas[0].elegida);
        assert!(ultima.elegida && ultima.falta && !ultima.activa && ultima.nombre == "Cascos");
    }

    #[test]
    fn la_que_no_se_abre_no_se_reintenta_hasta_que_cambie_algo() {
        let mut e = estado("coreaudio/B", Some(&[("coreaudio/B", "Cascos")]));
        e.caida = true;
        assert_eq!(e.efectiva(), SISTEMA);
        let filas = e.filas();
        assert!(filas[1].falta && filas[0].activa && filas.len() == 2);
    }
}
