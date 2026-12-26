//! El camino que sigue el sonido, en palabras («Ver qué le pasa al sonido»). Solo cuenta lo que dice mpv (las
//! propiedades de `PREGUNTAS`) y el cambio de canción que `Player` tiene calculado; lo que la app cree haber
//! puesto solo sirve para ponerle nombre a un filtro, y solo si coincide con el que mpv tiene de verdad.

use serde::Serialize;
use serde_json::Value;

use crate::{
    audio::{self, Profile},
    i18n,
};

/// Lo que se le pregunta a mpv, en el orden de `Medido::de`.
pub const PREGUNTAS: [&str; 11] = [
    "path", "audio-codec-name", "audio-bitrate", "af", "speed", "audio-params", "audio-out-params", "current-ao", "audio-device", "volume", "mute",
];

/// De dónde sale el audio que mpv tiene abierto.
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Origen {
    Red { premium: bool },
    /// La página: la resuelve el gancho de yt-dlp de mpv y no se sabe qué ha elegido.
    Gancho,
    Descargada,
    /// Se quedó al oírla.
    Oida { premium: bool },
    Otro,
}

/// Lo que hay al otro lado del final de la canción.
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Paso {
    /// Segundos reales de solape y si lo ha decidido el final de cada canción.
    Fundido { segundos: f64, segun: bool, ahora: bool },
}

/// Con qué se compuso la cadena, para nombrar lo que haya en mpv.
#[derive(Clone, Debug, Default)]
pub struct Puesto {
    pub perfil: Profile,
    pub normal: f64,
    /// Semitonos con los que se compuso: corren las bandas del ecualizador.
    pub tono: i32,
    /// Modelo de auriculares de la corrección, si la hay.
    pub modelo: String,
    /// Nombre de la salida, si se conoce, y si tiene un ecualizador suyo.
    pub salida: String,
    pub propio: bool,
}

/// Una línea del panel. `opcion` es adónde lleva (`HojaSonido.qml`).
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Linea {
    pub que: &'static str,
    pub titulo: String,
    pub detalle: String,
    pub opcion: &'static str,
}

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Camino {
    pub lineas: Vec<Linea>,
    pub final_: String,
}

fn numero(valor: &Value) -> Option<f64> {
    valor.as_f64().filter(|n| n.is_finite())
}

/// Un número con una cifra decimal como mucho, y con coma donde toca.
fn cifra(n: f64) -> String {
    let texto = format!("{n:.1}");
    let texto = texto.strip_suffix(".0").map_or(texto.clone(), str::to_owned);
    let texto = if texto == "-0" { "0".to_owned() } else { texto.replace('-', "−") };
    if i18n::current() == i18n::Lang::Es { texto.replace('.', ",") } else { texto }
}

fn con_signo(n: f64) -> String {
    if n > 0.0 { format!("+{}", cifra(n)) } else { cifra(n) }
}

fn kilohercios(params: &Value) -> Option<f64> {
    numero(&params["samplerate"]).filter(|hz| *hz > 0.0).map(|hz| hz / 1000.0)
}

/// Los filtros de `lavfi` de la cadena que mpv tiene puesta, sin el medidor, y el tono en semitonos.
fn filtros(af: &Value) -> (Vec<String>, f64) {
    let (mut grafo, mut tono) = (Vec::new(), 0.0);
    for filtro in af.as_array().into_iter().flatten().filter(|f| f["enabled"].as_bool() != Some(false)) {
        match filtro["name"].as_str() {
            Some("lavfi") if filtro["label"].as_str() != Some("nivel") => {
                grafo.extend(filtro["params"]["graph"].as_str().unwrap_or_default().split(',').map(str::to_owned));
            }
            Some("rubberband") => {
                let escala = filtro["params"]["pitch-scale"].as_str().and_then(|e| e.parse::<f64>().ok()).filter(|e| *e > 0.0).unwrap_or(1.0);
                tono = 12.0 * escala.log2();
            }
            _ => {}
        }
    }
    (grafo, tono)
}

/// Los decibelios de un `volume=volume=−3.2dB`.
fn decibelios(filtro: &str) -> Option<f64> {
    filtro.strip_prefix("volume=volume=")?.strip_suffix("dB")?.parse().ok()
}

/// Compone el camino con las respuestas de mpv (`PREGUNTAS`).
pub fn camino(mpv: &[Value], origen: Origen, puesto: &Puesto, paso: Option<Paso>) -> Camino {
    let nada = Value::Null;
    let de = |cual: &str| PREGUNTAS.iter().position(|p| *p == cual).and_then(|i| mpv.get(i)).unwrap_or(&nada);
    let mut lineas = Vec::new();
    let mut cambios = 0;
    let mut pon = |que, titulo: String, detalle: String, opcion| lineas.push(Linea { que, titulo, detalle, opcion });

    // ---- De dónde viene ----
    let titulo = match origen {
        Origen::Red { premium: true } | Origen::Oida { premium: true } => "YouTube Music Premium".to_owned(),
        Origen::Red { .. } | Origen::Gancho | Origen::Descargada | Origen::Oida { .. } => "YouTube Music".to_owned(),
        Origen::Otro => i18n::t("Archivo de este equipo"),
    };
    let codec = match de("audio-codec-name").as_str().unwrap_or_default() {
        "opus" => "Opus".to_owned(),
        "aac" => "AAC".to_owned(),
        otro => otro.to_uppercase(),
    };
    let tasa = numero(de("audio-bitrate")).filter(|b| *b > 0.0).map(|b| format!("{} kbps", (b / 1000.0).round()));
    let formato = [Some(codec).filter(|c| !c.is_empty()), tasa].into_iter().flatten().collect::<Vec<_>>().join(" ");
    let sitio = match origen {
        Origen::Descargada => i18n::t("descargada en el equipo"),
        Origen::Oida { .. } => i18n::t("guardada en el equipo"),
        Origen::Red { .. } | Origen::Gancho => i18n::t("por internet"),
        Origen::Otro => String::new(),
    };
    pon("origen", titulo, [formato, sitio].into_iter().filter(|p| !p.is_empty()).collect::<Vec<_>>().join(" · "), "calidad");

    // ---- La cadena ----
    let (grafo, tono) = filtros(de("af"));
    if !grafo.is_empty() {
        // Solo si es exactamente la que se compuso se sabe qué parte es de quién.
        let esperada = audio::effects_chain(&puesto.perfil, puesto.normal, puesto.tono);
        let conocida = esperada == format!("lavfi=[{}]", grafo.join(","));
        let bandas = grafo.iter().filter(|f| f.starts_with("equalizer=")).count();
        let limitador = grafo.iter().any(|f| f.starts_with("alimiter="));
        if conocida {
            // En la cadena van sumados: si se anulan, no hay nada puesto.
            if puesto.normal.abs() >= 0.05 {
                cambios += 1;
                let que = if puesto.normal < 0.0 { i18n::t("Venía más fuerte que las demás") } else { i18n::t("Venía más floja que las demás") };
                pon("normalizar", i18n::tf("Volumen igualado: {0} dB", &[&con_signo(puesto.normal)]), que, "normalizar");
            }
            let propio = if puesto.propio { i18n::tf("Solo para {0}", &[&puesto.salida]) } else { String::new() };
            if !puesto.modelo.is_empty() && (bandas > 0 || puesto.perfil.preamp <= -0.05) {
                cambios += 1;
                let previo = if puesto.perfil.preamp <= -0.05 { i18n::tf("{0} dB antes, para hacer sitio", &[&cifra(puesto.perfil.preamp)]) } else { String::new() };
                pon("auriculares", i18n::tf("Corrección para {0}", &[&puesto.modelo]), junta(&[previo, propio]), "auriculares");
            } else if bandas > 0 {
                cambios += 1;
                let cuantas = if bandas == 1 { i18n::t("1 banda") } else { i18n::tf("{0} bandas", &[&bandas.to_string()]) };
                pon("ecualizador", i18n::t("Ecualizador"), junta(&[cuantas, propio]), "ecualizador");
            }
            if puesto.perfil.boost >= 0.05 {
                cambios += 1;
                pon("amplificador", i18n::tf("Amplificador: {0} dB", &[&con_signo(puesto.perfil.boost.min(audio::EQ_LIMIT))]), String::new(), "amplificador");
            }
        } else {
            // Filtros que no son los de ahora: se dice lo que hay, sin ponerle dueño.
            let volumen: f64 = grafo.iter().filter_map(|f| decibelios(f)).sum();
            if volumen.abs() >= 0.05 {
                cambios += 1;
                pon("volumen", i18n::tf("Volumen: {0} dB", &[&con_signo(volumen)]), String::new(), "normalizar");
            }
            if bandas > 0 {
                cambios += 1;
                pon("ecualizador", i18n::t("Ecualizador"), if bandas == 1 { i18n::t("1 banda") } else { i18n::tf("{0} bandas", &[&bandas.to_string()]) }, "ecualizador");
            }
        }
        if limitador {
            pon("limitador", i18n::t("Limitador"), i18n::t("Solo actúa en los picos que se pasarían"), "ecualizador");
        }
    }

    // ---- Velocidad y tono ----
    let velocidad = numero(de("speed")).unwrap_or(1.0);
    let (otra, otro) = ((velocidad - 1.0).abs() >= 0.005, tono.abs() >= 0.05);
    if otra {
        cambios += 1;
        pon("velocidad", i18n::tf("Velocidad: {0}×", &[&ritmo(velocidad)]), if otro { String::new() } else { i18n::t("Sin cambiar el tono") }, "ritmo");
    }
    if otro {
        cambios += 1;
        let semitonos = if (tono.abs() - 1.0).abs() < 0.05 { i18n::tf("Tono: {0} semitono", &[&con_signo(tono)]) } else { i18n::tf("Tono: {0} semitonos", &[&con_signo(tono)]) };
        pon("tono", semitonos, if otra { String::new() } else { i18n::t("Sin cambiar la velocidad") }, "ritmo");
    }

    // ---- El final ----
    if let Some(Paso::Fundido { segundos, segun, ahora }) = paso {
        cambios += 1;
        let titulo = if ahora { i18n::tf("Fundido de {0} s, ahora mismo", &[&cifra(segundos)]) } else { i18n::tf("Al acabar, fundido de {0} s", &[&cifra(segundos)]) };
        pon("fundido", titulo, if segun { i18n::t("Según cómo acaba esta y empieza la siguiente") } else { String::new() }, "fundido");
    }

    // ---- La salida ----
    let (entra, sale) = (kilohercios(de("audio-params")), kilohercios(de("audio-out-params")));
    let mudo_de_verdad = de("current-ao").as_str() == Some("null");
    let titulo = if mudo_de_verdad {
        i18n::t("Sin salida de audio")
    } else if puesto.salida.is_empty() {
        i18n::t("La salida del sistema")
    } else {
        puesto.salida.clone()
    };
    let canales = |cual| numero(&de(cual)["channel-count"]).unwrap_or(0.0) as i64;
    let (c_entra, c_sale) = (canales("audio-params"), canales("audio-out-params"));
    let convierte = matches!((entra, sale), (Some(a), Some(b)) if (a - b).abs() > 0.01);
    let mezcla = c_entra > 0 && c_sale > 0 && c_entra != c_sale;
    let mut detalle = vec![match (entra, sale) {
        (Some(a), Some(b)) if convierte => i18n::tf("Se convierte de {0} a {1} kHz", &[&cifra(a), &cifra(b)]),
        (_, Some(b)) => format!("{} kHz", cifra(b)),
        _ => String::new(),
    }];
    if mezcla {
        detalle.push(i18n::tf("De {0} a {1} canales", &[&c_entra.to_string(), &c_sale.to_string()]));
    }
    pon("salida", titulo, junta(&detalle), "salida");

    // ---- En una frase ----
    let volumen = numero(de("volume")).unwrap_or(100.0);
    let mudo = de("mute").as_bool() == Some(true);
    let mut final_ = match cambios {
        0 if convierte || mezcla => i18n::t("Sin cambios tuyos: solo la conversión de la salida"),
        0 => i18n::t("Tal como viene"),
        1 => i18n::t("Con 1 cambio tuyo"),
        n => i18n::tf("Con {0} cambios tuyos", &[&n.to_string()]),
    };
    if mudo {
        final_ = i18n::tf("{0}, y en silencio", &[&final_]);
    } else if volumen < 99.5 {
        final_ = i18n::tf("{0}, con el volumen al {1} %", &[&final_, &volumen.round().to_string()]);
    }
    Camino { lineas, final_ }
}

fn junta(partes: &[String]) -> String {
    partes.iter().filter(|p| !p.is_empty()).cloned().collect::<Vec<_>>().join(" · ")
}

/// «1,25», «0,5».
fn ritmo(velocidad: f64) -> String {
    let texto = format!("{velocidad:.2}");
    let texto = texto.trim_end_matches('0').trim_end_matches('.').to_owned();
    if i18n::current() == i18n::Lang::Es { texto.replace('.', ",") } else { texto }
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::*;

    /// Lo que contesta mpv, con la cadena `af` como se la da la app.
    fn mpv(af: &str, hz: (u32, u32)) -> Vec<Value> {
        mpv_con(af, 0, hz)
    }

    fn mpv_con(af: &str, tono: i32, hz: (u32, u32)) -> Vec<Value> {
        let mut filtros = Vec::new();
        // Como lo devuelve de verdad: el nombre, la etiqueta y sus parámetros.
        for parte in audio::full_chain(af, tono).split_inclusive(']') {
            if let Some(escala) = parte.split_once("rubberband=pitch-scale=").map(|(_, escala)| escala) {
                filtros.push(json!({ "name": "rubberband", "label": "tono", "enabled": true, "params": { "pitch-scale": escala } }));
            } else if let Some(grafo) = grafo_de(parte.trim_start_matches(',')) {
                filtros.push(grafo);
            }
        }
        let params = |hz: u32| json!({ "samplerate": hz, "channel-count": 2, "format": "floatp" });
        vec![json!("https://rr1.googlevideo.com/x"), json!("opus"), json!(160_200.0), Value::from(filtros), json!(1.0), params(hz.0), params(hz.1),
             json!("coreaudio"), json!("auto"), json!(100.0), json!(false)]
    }

    fn grafo_de(texto: &str) -> Option<Value> {
        let (cabeza, grafo) = texto.split_once("lavfi=[")?;
        let mut filtro = json!({ "name": "lavfi", "enabled": true, "params": { "graph": grafo.trim_end_matches(']') } });
        if cabeza.starts_with("@nivel") {
            filtro["label"] = json!("nivel");
        }
        Some(filtro)
    }

    fn textos(c: &Camino) -> Vec<String> {
        c.lineas.iter().map(|l| if l.detalle.is_empty() { l.titulo.clone() } else { format!("{} | {}", l.titulo, l.detalle) }).collect()
    }

    const RED: Origen = Origen::Red { premium: false };

    #[test]
    fn sin_tocar_nada() {
        let c = camino(&mpv("", (48000, 48000)), RED, &Puesto::default(), None);
        assert_eq!(textos(&c), ["YouTube Music | Opus 160 kbps · por internet", "La salida del sistema | 48 kHz"]);
        assert_eq!(c.final_, "Tal como viene");
    }

    #[test]
    fn premium_guardada_y_descargada() {
        let origen = |o| camino(&mpv("", (48000, 48000)), o, &Puesto::default(), None).lineas[0].clone();
        let texto = |o| format!("{} | {}", origen(o).titulo, origen(o).detalle);
        assert_eq!(texto(Origen::Red { premium: true }), "YouTube Music Premium | Opus 160 kbps · por internet");
        assert_eq!(texto(Origen::Oida { premium: true }), "YouTube Music Premium | Opus 160 kbps · guardada en el equipo");
        assert_eq!(texto(Origen::Oida { premium: false }), "YouTube Music | Opus 160 kbps · guardada en el equipo");
        // De una descarga no se apunta si era Premium: no se dice.
        assert_eq!(texto(Origen::Descargada), "YouTube Music | Opus 160 kbps · descargada en el equipo");
        assert_eq!(texto(Origen::Otro), "Archivo de este equipo | Opus 160 kbps");
    }

    #[test]
    fn ecualizador_de_una_salida_con_todo() {
        let perfil = Profile { gains: vec![-4.3, 0.0, 6.0], boost: 2.0, preamp: -5.8, ..Default::default() };
        let cadena = audio::effects_chain(&perfil, -3.2, 0);
        let mut puesto = Puesto { perfil, normal: -3.2, modelo: "HD 600".into(), salida: "Auriculares".into(), propio: true, tono: 0 };
        let c = camino(&mpv(&cadena, (48000, 48000)), RED, &puesto, None);
        assert_eq!(textos(&c)[1..], [
            "Volumen igualado: −3,2 dB | Venía más fuerte que las demás",
            "Corrección para HD 600 | −5,8 dB antes, para hacer sitio · Solo para Auriculares",
            "Amplificador: +2 dB",
            "Limitador | Solo actúa en los picos que se pasarían",
            "Auriculares | 48 kHz",
        ]);
        assert_eq!(c.final_, "Con 3 cambios tuyos");
        // Sin modelo son bandas a secas.
        puesto.modelo.clear();
        assert_eq!(textos(&camino(&mpv(&cadena, (48000, 48000)), RED, &puesto, None))[2], "Ecualizador | 2 bandas · Solo para Auriculares");
    }

    #[test]
    fn manda_lo_que_tiene_mpv_y_no_lo_que_se_cree() {
        // La app cree que hay corrección y ganancia, pero mpv no tiene nada: no se dice nada.
        let puesto = Puesto { perfil: Profile { gains: vec![3.0], boost: 4.0, preamp: -2.0, ..Default::default() }, normal: -6.0, modelo: "X".into(), ..Default::default() };
        let c = camino(&mpv("", (48000, 48000)), RED, &puesto, None);
        assert_eq!((c.lineas.len(), c.final_.as_str()), (2, "Tal como viene"));
        // Y si tiene otra cadena, se cuenta sin ponerle dueño.
        let otra = audio::effects_chain(&Profile { gains: vec![1.0], ..Default::default() }, -1.0, 0);
        assert_eq!(textos(&camino(&mpv(&otra, (48000, 48000)), RED, &puesto, None))[1..4], ["Volumen: −1 dB", "Ecualizador | 1 banda", "Limitador | Solo actúa en los picos que se pasarían"]);
        // Igualar y amplificar que se anulan no dejan filtro: suena tal cual.
        let anulado = Puesto { perfil: Profile { boost: 4.0, ..Default::default() }, normal: -4.0, ..Default::default() };
        assert_eq!(camino(&mpv(&audio::effects_chain(&anulado.perfil, -4.0, 0), (48000, 48000)), RED, &anulado, None).final_, "Tal como viene");
    }

    #[test]
    fn velocidad_tono_y_fundido() {
        let mut datos = mpv_con("", 2, (48000, 48000));
        datos[4] = json!(1.25);
        let c = camino(&datos, RED, &Puesto::default(), Some(Paso::Fundido { segundos: 4.84, segun: true, ahora: false }));
        assert_eq!(textos(&c)[1..4], ["Velocidad: 1,25×", "Tono: +2 semitonos", "Al acabar, fundido de 4,8 s | Según cómo acaba esta y empieza la siguiente"]);
        assert_eq!(c.final_, "Con 3 cambios tuyos");
        // Con ecualizador, sus bandas van corridas y se reconoce igual.
        let puesto = Puesto { perfil: Profile { gains: vec![0.0, 2.0], ..Default::default() }, normal: -1.0, tono: 3, ..Default::default() };
        let con_eq = camino(&mpv_con(&audio::effects_chain(&puesto.perfil, -1.0, 3), 3, (48000, 48000)), RED, &puesto, None);
        assert_eq!(textos(&con_eq)[1..3], ["Volumen igualado: −1 dB | Venía más fuerte que las demás", "Ecualizador | 1 banda"]);
        let solo = camino(&mpv_con("", -1, (48000, 48000)), RED, &Puesto::default(), Some(Paso::Fundido { segundos: 6.0, segun: false, ahora: true }));
        assert_eq!(textos(&solo)[1..3], ["Tono: −1 semitono | Sin cambiar la velocidad", "Fundido de 6 s, ahora mismo"]);
    }

    #[test]
    fn conversion_volumen_y_sin_salida() {
        let mut datos = mpv("", (44100, 48000));
        let c = camino(&datos, RED, &Puesto::default(), None);
        assert_eq!(c.lineas[1].detalle, "Se convierte de 44,1 a 48 kHz");
        assert_eq!(c.final_, "Sin cambios tuyos: solo la conversión de la salida");
        datos[9] = json!(80.0);
        datos[7] = json!("null");
        let c = camino(&datos, RED, &Puesto::default(), None);
        assert_eq!((c.lineas[1].titulo.as_str(), c.final_.as_str()), ("Sin salida de audio", "Sin cambios tuyos: solo la conversión de la salida, con el volumen al 80 %"));
        // Con mpv sin contestar aún no se inventa nada.
        let vacio = camino(&vec![Value::Null; PREGUNTAS.len()], Origen::Gancho, &Puesto::default(), None);
        assert_eq!(textos(&vacio), ["YouTube Music | por internet", "La salida del sistema"]);
    }
}
