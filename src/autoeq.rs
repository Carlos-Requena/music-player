//! Corrección de auriculares de AutoEq (<https://github.com/jaakkopasanen/AutoEq>, licencia MIT).
//!
//! El índice (unos 850 KB) se baja la primera vez que se busca un modelo y se guarda en la caché; de
//! cada modelo elegido se baja su `FixedBandEQ.txt`, que trae las mismas diez bandas que el ecualizador
//! (`audio::EQ_BANDS`) y la ganancia previa que evita saturar. Todo lo que llega se trata como datos de
//! fuera: tamaño limitado, números finitos y dentro de los márgenes. Las funciones de red y disco se
//! llaman desde un hilo.

use std::{fs, path::PathBuf, time::Duration};

use serde::Serialize;

use crate::audio::{EQ_BANDS, EQ_LIMIT};

const RAIZ: &str = "https://raw.githubusercontent.com/jaakkopasanen/AutoEq/master/results/";
/// Los modelos nuevos llegan despacio: el índice vale un mes, y más si no hay red.
const CADUCA: Duration = Duration::from_secs(30 * 24 * 3600);
const INDICE_MAX: u64 = 8 * 1024 * 1024;
const FICHA_MAX: u64 = 16 * 1024;
/// Modelos que se enseñan de una búsqueda.
const RESULTADOS: usize = 12;
/// Lo más que baja la ganancia previa (dB).
const PREVIO_MAX: f64 = 24.0;

/// Una medición de un modelo.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Medicion {
    /// Quién la hizo y con qué: «crinacle on 711».
    pub fuente: String,
    /// Carpeta dentro de `results/`, tal como viene en el índice (con `%20`).
    pub ruta: String,
}

/// Un modelo con sus mediciones, la mejor delante.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Modelo {
    pub modelo: String,
    pub mediciones: Vec<Medicion>,
}

/// Lo que se carga en el ecualizador.
#[derive(Debug, PartialEq, Serialize)]
pub struct Correccion {
    pub bandas: Vec<f64>,
    pub previo: f64,
}

/// Solo letras y cifras, en minúsculas: «WH-1000XM4» y «wh1000 xm4» quedan igual.
fn llano(texto: &str) -> String {
    texto.chars().filter(|c| c.is_alphanumeric()).flat_map(char::to_lowercase).collect()
}

/// La ruta viene de fuera y acaba en una dirección: solo carpetas dentro de `results/`.
fn ruta_valida(ruta: &str) -> bool {
    !ruta.is_empty()
        && ruta.len() < 400
        && ruta.split('/').all(|parte| !parte.is_empty() && parte != "." && parte != "..")
        && ruta.chars().all(|c| !c.is_control() && !matches!(c, '\\' | '?' | '#' | ':' | ' '))
        // Ni un punto ni una barra escondidos (`%2e`, `%2f`).
        && !["%2e", "%2f", "%5c", "%25"].iter().any(|escondido| ruta.to_ascii_lowercase().contains(escondido))
}

/// Una línea del índice: `- [Modelo](./quien/con%20que/Modelo) by quien on aparato`.
fn linea(linea: &str) -> Option<(&str, &str, &str)> {
    let (modelo, resto) = linea.trim().strip_prefix("- [")?.split_once("](")?;
    // La ruta puede llevar paréntesis: cierra el último antes de « by ».
    let corte = resto.rfind(") by ")?;
    let ruta = resto[..corte].trim_start_matches("./");
    let fuente = resto[corte + 5..].trim();
    (!modelo.is_empty() && !fuente.is_empty() && ruta_valida(ruta)).then_some((modelo, ruta, fuente))
}

/// De quién fiarse antes: oratory1990, crinacle y el resto por orden alfabético.
fn rango(fuente: &str) -> u8 {
    let fuente = fuente.to_lowercase();
    if fuente.starts_with("oratory1990") {
        0
    } else if fuente.starts_with("crinacle") {
        1
    } else {
        2
    }
}

/// Modelos del índice que contienen todas las palabras de `texto`, cada uno con sus mediciones. Delante,
/// los que empiezan así y los de nombre más corto.
pub fn busca(indice: &str, texto: &str) -> Vec<Modelo> {
    let palabras: Vec<String> = texto.split_whitespace().map(llano).filter(|palabra| !palabra.is_empty()).collect();
    if palabras.is_empty() {
        return Vec::new();
    }
    let mut hallados: Vec<(String, Modelo)> = Vec::new();
    for (modelo, ruta, fuente) in indice.lines().filter_map(linea) {
        let clave = llano(modelo);
        if !palabras.iter().all(|palabra| clave.contains(palabra)) {
            continue;
        }
        let medicion = Medicion { fuente: fuente.to_owned(), ruta: ruta.to_owned() };
        match hallados.iter_mut().find(|(otra, _)| *otra == clave) {
            Some((_, grupo)) => grupo.mediciones.push(medicion),
            None => hallados.push((clave, Modelo { modelo: modelo.to_owned(), mediciones: vec![medicion] })),
        }
    }
    hallados.sort_by_cached_key(|(clave, _)| (!clave.starts_with(&palabras[0]), clave.chars().count(), clave.clone()));
    hallados.truncate(RESULTADOS);
    hallados
        .into_iter()
        .map(|(_, mut modelo)| {
            modelo.mediciones.sort_by_cached_key(|medicion| (rango(&medicion.fuente), medicion.fuente.to_lowercase()));
            modelo
        })
        .collect()
}

/// Lee un `FixedBandEQ.txt`. `None` si no trae las diez bandas del ecualizador o algo no es un número.
pub fn lee(texto: &str) -> Option<Correccion> {
    let numero = |campos: &[&str], nombre: &str| -> Option<f64> {
        let sitio = campos.iter().position(|campo| *campo == nombre)?;
        campos.get(sitio + 1)?.parse::<f64>().ok().filter(|valor| valor.is_finite())
    };
    let mut previo = None;
    let mut bandas: [Option<f64>; EQ_BANDS.len()] = [None; EQ_BANDS.len()];
    for linea in texto.lines().take(64) {
        let campos: Vec<&str> = linea.split_whitespace().collect();
        match campos.first() {
            Some(&"Preamp:") => previo = Some(numero(&campos, "Preamp:")?),
            Some(&"Filter") if campos.contains(&"ON") && campos.contains(&"PK") => {
                let frecuencia = numero(&campos, "Fc")?;
                let sitio = EQ_BANDS.iter().position(|banda| (f64::from(*banda) - frecuencia).abs() < 1.0)?;
                bandas[sitio] = Some(numero(&campos, "Gain")?.clamp(-EQ_LIMIT, EQ_LIMIT));
            }
            _ => {}
        }
    }
    let bandas = bandas.into_iter().collect::<Option<Vec<f64>>>()?;
    Some(Correccion { bandas, previo: previo?.clamp(-PREVIO_MAX, 0.0) })
}

/// Dirección del `FixedBandEQ.txt` de una medición: se llama como su carpeta.
fn direccion(ruta: &str) -> Option<String> {
    let nombre = ruta.rsplit('/').next()?;
    ruta_valida(ruta).then(|| format!("{RAIZ}{ruta}/{nombre}%20FixedBandEQ.txt"))
}

fn archivo() -> Option<PathBuf> {
    dirs::cache_dir().map(|dir| dir.join("musicplayer").join("autoeq-indice.md"))
}

fn pide(url: &str, tope: u64) -> Result<String, String> {
    crate::ytm::http()
        .get(url)
        .config()
        .timeout_global(Some(Duration::from_secs(30)))
        .build()
        .header("User-Agent", "musicplayer")
        .call()
        .and_then(|mut respuesta| respuesta.body_mut().with_config().limit(tope).read_to_string())
        .map_err(|error| {
            eprintln!("autoeq: {url}: {error}");
            crate::i18n::t("No se ha podido llegar a AutoEq. Comprueba la conexión.")
        })
}

/// El índice, de la caché o de la red.
pub fn indice() -> Result<String, String> {
    let ruta = archivo();
    let guardado = ruta.as_ref().and_then(|ruta| fs::read_to_string(ruta).ok()).filter(|texto| !texto.is_empty());
    let reciente = ruta
        .as_ref()
        .and_then(|ruta| fs::metadata(ruta).ok()?.modified().ok()?.elapsed().ok())
        .is_some_and(|edad| edad < CADUCA);
    if let (Some(texto), true) = (&guardado, reciente) {
        return Ok(texto.clone());
    }
    match pide(&format!("{RAIZ}INDEX.md"), INDICE_MAX) {
        Ok(texto) if texto.lines().any(|l| linea(l).is_some()) => {
            if let Some(ruta) = ruta {
                if let Err(error) = crate::settings::write_atomic(&ruta, &texto) {
                    eprintln!("autoeq: guardar en {}: {error}", ruta.display());
                }
            }
            Ok(texto)
        }
        Ok(_) => guardado.ok_or_else(|| crate::i18n::t("AutoEq ha cambiado su lista y no se puede leer.")),
        Err(error) => guardado.ok_or(error),
    }
}

/// Baja la corrección de una medición.
pub fn baja(ruta: &str) -> Result<Correccion, String> {
    let ilegible = || crate::i18n::t("AutoEq no tiene una corrección de diez bandas para ese modelo.");
    let texto = pide(&direccion(ruta).ok_or_else(ilegible)?, FICHA_MAX)?;
    lee(&texto).ok_or_else(ilegible)
}

#[cfg(test)]
mod tests {
    use super::*;

    const INDICE: &str = "# Index\nThis is a list\n\n\
        - [Sony WF-1000XM4](./Super%20Review/in-ear/Sony%20WF-1000XM4) by Super Review\n\
        - [Sony WH-1000XM4](./Rtings/over-ear/Sony%20WH-1000XM4) by Rtings\n\
        - [Sony WH-1000XM4](./crinacle/EARS%20+%20711%20over-ear/Sony%20WH-1000XM4) by crinacle on EARS + 711\n\
        - [Sony WH-1000XM4](./oratory1990/over-ear/Sony%20WH-1000XM4) by oratory1990\n\
        - [1MORE Aero (ANC On)](./HypetheSonics/GRAS%20in-ear/1MORE%20Aero%20(ANC%20On)) by HypetheSonics on GRAS RA0045\n\
        - [Malo](../../otro/Malo) by nadie\n\
        - [Malo 2](https://x.example/Malo) by nadie\n\
        - [Malo 3](./a/%2e%2e/Malo) by nadie\n\
        - roto\n";

    const FICHA: &str = "Preamp: -5.8 dB\n\
        Filter 1: ON PK Fc 31 Hz Gain -4.3 dB Q 1.41\nFilter 2: ON PK Fc 62 Hz Gain -1.8 dB Q 1.41\n\
        Filter 3: ON PK Fc 125 Hz Gain -5.8 dB Q 1.41\nFilter 4: ON PK Fc 250 Hz Gain -1.4 dB Q 1.41\n\
        Filter 5: ON PK Fc 500 Hz Gain 0.5 dB Q 1.41\nFilter 6: ON PK Fc 1000 Hz Gain -0.6 dB Q 1.41\n\
        Filter 7: ON PK Fc 2000 Hz Gain 6.0 dB Q 1.41\nFilter 8: ON PK Fc 4000 Hz Gain -0.8 dB Q 1.41\n\
        Filter 9: ON PK Fc 8000 Hz Gain 1.0 dB Q 1.41\nFilter 10: ON PK Fc 16000 Hz Gain -2.2 dB Q 1.41";

    #[test]
    fn busca_sin_signos_y_agrupa_las_mediciones() {
        let hallados = busca(INDICE, "xm4");
        assert_eq!(hallados.iter().map(|m| m.modelo.as_str()).collect::<Vec<_>>(), ["Sony WF-1000XM4", "Sony WH-1000XM4"]);
        // La mejor delante.
        let fuentes: Vec<&str> = hallados[1].mediciones.iter().map(|m| m.fuente.as_str()).collect();
        assert_eq!(fuentes, ["oratory1990", "crinacle on EARS + 711", "Rtings"]);
        assert_eq!(busca(INDICE, "wh1000 SONY").len(), 1);
        assert_eq!(busca(INDICE, "WH-1000XM4").len(), 1);
        assert!(busca(INDICE, " - ").is_empty() && busca(INDICE, "").is_empty());
    }

    #[test]
    fn rutas_con_parentesis_y_rutas_que_no_valen() {
        let aero = &busca(INDICE, "aero")[0].mediciones[0];
        assert_eq!(aero.ruta, "HypetheSonics/GRAS%20in-ear/1MORE%20Aero%20(ANC%20On)");
        assert_eq!(
            direccion(&aero.ruta).unwrap(),
            format!("{RAIZ}HypetheSonics/GRAS%20in-ear/1MORE%20Aero%20(ANC%20On)/1MORE%20Aero%20(ANC%20On)%20FixedBandEQ.txt")
        );
        assert!(busca(INDICE, "malo").is_empty());
        assert!(direccion("../x").is_none() && direccion("a//b").is_none() && direccion("").is_none());
    }

    #[test]
    fn lee_las_diez_bandas_y_el_previo() {
        let correccion = lee(FICHA).unwrap();
        assert_eq!(correccion.bandas, [-4.3, -1.8, -5.8, -1.4, 0.5, -0.6, 6.0, -0.8, 1.0, -2.2]);
        assert_eq!(correccion.previo, -5.8);
    }

    #[test]
    fn lo_que_llega_mal_no_entra() {
        assert!(lee("").is_none() && lee("<html>404</html>").is_none());
        // Falta una banda, un número que no lo es o una frecuencia que no es de las nuestras.
        assert!(lee(&FICHA.replace("Filter 4: ON", "Filter 4: OFF")).is_none());
        assert!(lee(&FICHA.replace("Gain 6.0", "Gain NaN")).is_none());
        assert!(lee(&FICHA.replace("Fc 62 Hz", "Fc 80 Hz")).is_none());
        assert!(lee(&FICHA.replace("Preamp: -5.8", "Preamp: inf")).is_none());
        // Fuera de márgenes, se recorta; el previo nunca sube.
        let pasada = lee(&FICHA.replace("Gain 6.0", "Gain 90").replace("Preamp: -5.8", "Preamp: 9")).unwrap();
        assert_eq!((pasada.bandas[6], pasada.previo), (12.0, 0.0));
    }
}
