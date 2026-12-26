//! El orden de las filas de Inicio y lo que el propietario ha fijado encima (opciones `inicioFilas` y
//! `inicioAccesos`). Son datos suyos escritos como opciones: lo que no se entiende no se toca.

use serde::{Deserialize, Serialize};
use serde_json::Value;

/// Las opciones que son listas del propietario: una copia vieja o ilegible no las borra (`copia`).
pub const SUYAS: [&str; 2] = ["inicioAccesos", "inicioFilas"];

/// `valor` es una lista de objetos, la forma de las `SUYAS`.
pub fn se_entiende(valor: &str) -> bool {
    serde_json::from_str::<Vec<Value>>(valor).is_ok_and(|lista| lista.iter().all(Value::is_object))
}

#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Fila {
    /// `ytm::Zone::clave`; vacía si YouTube no da con qué reconocerla.
    pub clave: String,
    pub titulo: String,
    #[serde(skip_serializing_if = "std::ops::Not::not")]
    pub oculta: bool,
}

/// Lo guardado; `None` si no se entiende.
fn lee(guardado: &str) -> Option<Vec<Fila>> {
    if guardado.is_empty() {
        return Some(Vec::new());
    }
    se_entiende(guardado).then(|| serde_json::from_str(guardado).ok()).flatten()
}

/// Qué fila guardada es cada una de `filas`: por su clave o, si no, por su rótulo.
fn empareja(filas: &[Fila], guardadas: &[Fila]) -> Vec<Option<usize>> {
    let mut usadas = vec![false; guardadas.len()];
    let mut out = vec![None; filas.len()];
    let por_clave = |a: &Fila, b: &Fila| !a.clave.is_empty() && a.clave == b.clave;
    let por_rotulo = |a: &Fila, b: &Fila| !a.titulo.is_empty() && a.titulo.to_lowercase() == b.titulo.to_lowercase();
    // Dos filas pueden compartir clave: primero las que coinciden en todo.
    let pasadas: [&dyn Fn(&Fila, &Fila) -> bool; 3] = [&|a, b| por_clave(a, b) && por_rotulo(a, b), &por_clave, &por_rotulo];
    for igual in pasadas {
        for (i, fila) in filas.iter().enumerate().filter(|(i, _)| out[*i].is_none()).map(|(i, f)| (i, f)).collect::<Vec<_>>() {
            if let Some(j) = (0..guardadas.len()).find(|&j| !usadas[j] && igual(fila, &guardadas[j])) {
                usadas[j] = true;
                out[i] = Some(j);
            }
        }
    }
    out
}

/// Mete cada elemento de `todos` que falta en `orden` justo detrás del que llevaba delante.
fn tras_su_vecino(orden: &mut Vec<usize>, todos: usize) {
    for i in 0..todos {
        if !orden.contains(&i) {
            let sitio = if i == 0 { 0 } else { orden.iter().position(|&j| j == i - 1).map_or(orden.len(), |p| p + 1) };
            orden.insert(sitio, i);
        }
    }
}

/// Las filas que ha dado YouTube, en el orden guardado y con las ocultas marcadas. Las que no se conocen, donde
/// vengan: detrás de la que llevaban delante.
fn ordenadas(filas: &[Fila], guardadas: &[Fila]) -> Vec<Fila> {
    let pares = empareja(filas, guardadas);
    let mut orden: Vec<usize> = (0..filas.len()).filter(|&i| pares[i].is_some()).collect();
    orden.sort_by_key(|&i| pares[i]);
    tras_su_vecino(&mut orden, filas.len());
    orden.into_iter().map(|i| Fila { oculta: pares[i].is_some_and(|j| guardadas[j].oculta), ..filas[i].clone() }).collect()
}

/// Como `ordenadas`, en JSON. Si lo guardado no se entiende, tal como vienen.
pub fn ordena(filas: &str, guardado: &str) -> String {
    let filas: Vec<Fila> = serde_json::from_str(filas).unwrap_or_default();
    serde_json::to_string(&ordenadas(&filas, &lee(guardado).unwrap_or_default())).unwrap_or_default()
}

/// Lo que hay que guardar tras hacer `que` (`sube`, `baja`, `oculta` o `muestra`) con la fila de sitio `cual` de
/// las que da `ordena`. Las guardadas que hoy no han venido no se pierden. Vacío si no se puede.
pub fn cambia(filas: &str, guardado: &str, cual: usize, que: &str) -> String {
    let Some(guardadas) = lee(guardado) else { return String::new() };
    let filas: Vec<Fila> = serde_json::from_str(filas).unwrap_or_default();
    let mut nuevas = ordenadas(&filas, &guardadas);
    if cual >= nuevas.len() {
        return String::new();
    }
    // Subir y bajar saltan las ocultas: si no, no se vería nada.
    let vecina = match que {
        "sube" => nuevas[..cual].iter().rposition(|f| !f.oculta),
        "baja" => nuevas[cual + 1..].iter().position(|f| !f.oculta).map(|p| cual + 1 + p),
        "oculta" | "muestra" => {
            nuevas[cual].oculta = que == "oculta";
            None
        }
        _ => return String::new(),
    };
    if let Some(sitio) = vecina {
        let fila = nuevas.remove(cual);
        nuevas.insert(sitio, fila);
    }
    // Las que faltan hoy, detrás de la que llevaban delante.
    let pares = empareja(&nuevas, &guardadas);
    let mut out: Vec<(Option<usize>, Fila)> = pares.into_iter().zip(nuevas).collect();
    for (j, fila) in guardadas.iter().enumerate() {
        if !out.iter().any(|(par, _)| *par == Some(j)) {
            let sitio = if j == 0 { 0 } else { out.iter().position(|(par, _)| *par == Some(j - 1)).map_or(out.len(), |p| p + 1) };
            out.insert(sitio, (Some(j), fila.clone()));
        }
    }
    serde_json::to_string(&out.into_iter().map(|(_, fila)| fila).collect::<Vec<_>>()).unwrap_or_default()
}

#[cfg(test)]
mod tests {
    use super::*;

    /// `a b -c`: filas con esa clave y rótulo; con guion, ocultas.
    fn filas(texto: &str) -> Vec<Fila> {
        texto
            .split(' ')
            .map(|f| {
                let clave = f.trim_start_matches('-');
                Fila { clave: format!("p:{clave}"), titulo: format!("Fila {clave}"), oculta: f.starts_with('-') }
            })
            .collect()
    }

    fn json(texto: &str) -> String {
        serde_json::to_string(&filas(texto)).unwrap()
    }

    fn nombres(json: &str) -> String {
        let filas: Vec<Fila> = serde_json::from_str(json).unwrap();
        filas.iter().map(|f| format!("{}{}", if f.oculta { "-" } else { "" }, f.titulo.trim_start_matches("Fila "))).collect::<Vec<_>>().join(" ")
    }

    #[test]
    fn las_nuevas_se_quedan_donde_vienen() {
        assert_eq!(nombres(&ordena(&json("a b c"), "")), "a b c");
        assert_eq!(nombres(&ordena(&json("a b c"), &json("c a -b"))), "c a -b");
        // `n` venía detrás de `a`; `m`, la primera.
        assert_eq!(nombres(&ordena(&json("m a n b c"), &json("c a b"))), "m c a n b");
        assert_eq!(nombres(&ordena(&json("a b"), &json("x b y a"))), "b a");
    }

    #[test]
    fn se_reconoce_por_la_clave_o_por_el_rotulo() {
        let guardadas = [Fila { clave: "n:761".into(), titulo: "Mixes".into(), oculta: true }, Fila { clave: "n:9".into(), titulo: "Vuelve a escucharlo".into(), oculta: false }];
        let guardado = serde_json::to_string(&guardadas).unwrap();
        // El rótulo cambió en una y la clave en la otra.
        let hoy = [Fila { clave: "n:10".into(), titulo: "Vuelve a escucharlo".into(), oculta: false }, Fila { clave: "n:761".into(), titulo: "Song mixes".into(), oculta: false }];
        let queda: Vec<Fila> = serde_json::from_str(&ordena(&serde_json::to_string(&hoy).unwrap(), &guardado)).unwrap();
        assert_eq!(queda.iter().map(|f| (f.titulo.as_str(), f.oculta)).collect::<Vec<_>>(), [("Song mixes", true), ("Vuelve a escucharlo", false)]);
    }

    #[test]
    fn subir_bajar_y_ocultar() {
        let hoy = json("a b c d");
        let tras = |guardado: &str, cual: usize, que: &str| cambia(&hoy, guardado, cual, que);
        assert_eq!(nombres(&tras("", 2, "sube")), "a c b d");
        assert_eq!(nombres(&tras("", 0, "sube")), "a b c d");
        assert_eq!(nombres(&tras("", 3, "baja")), "a b c d");
        assert_eq!(nombres(&tras("", 1, "oculta")), "a -b c d");
        // Las ocultas se saltan.
        assert_eq!(nombres(&tras(&json("a -b c d"), 2, "sube")), "c a -b d");
        assert_eq!(nombres(&tras(&json("a -b c d"), 0, "baja")), "-b c a d");
        assert_eq!(nombres(&tras(&json("a -b c d"), 1, "muestra")), "a b c d");
        // La que hoy no viene conserva su sitio, y oculta sigue.
        assert_eq!(nombres(&tras(&json("a -x b c d"), 3, "sube")), "a -x b d c");
        assert_eq!(cambia(&hoy, "", 9, "sube"), "");
    }

    #[test]
    fn lo_que_no_se_entiende_no_se_toca() {
        for raro in ["{", "7", r#"{"filas":[]}"#, "[1,2]", r#"[{"clave":7}]"#] {
            assert_eq!(nombres(&ordena(&json("a b"), raro)), "a b");
            assert_eq!(cambia(&json("a b"), raro, 0, "oculta"), "");
        }
        assert!(se_entiende("[]") && se_entiende(r#"[{"kind":"futuro"}]"#) && !se_entiende("") && !se_entiende("null"));
    }
}
