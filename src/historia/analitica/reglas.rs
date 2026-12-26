//! Listas que se hacen solas: las canciones de la historia que cumplen unas reglas, a día de hoy. Se
//! recorre el índice una vez, con todo lo que hace falta de cada obra, y se filtra aquí. No guarda nada: las
//! reglas viven en `src/mias.rs`.

use serde::Deserialize;

use super::*;
use crate::{historia::fusion::clave_obra, ytm::Track};

/// Una lista tal como se guarda: su nombre y sus reglas.
#[derive(Clone, Debug, Default, Deserialize)]
#[serde(default)]
pub struct Lista {
    /// Las que esta versión no conoce no cuentan (la lista puede venir de una app más nueva).
    pub reglas: Vec<Value>,
    /// `oidas`, `olvidadas` o `azar`.
    pub orden: String,
    /// Canciones como mucho; 0, todas.
    pub tope: usize,
}

#[derive(Clone, Debug, PartialEq, Deserialize)]
#[serde(tag = "que", rename_all = "lowercase")]
enum Regla {
    /// `mas` o `menos` de `n` veces, o `una`.
    Veces { modo: String, #[serde(default)] n: i64 },
    /// `no`: no suena desde hace ese tiempo; `si`: ha sonado en ese tiempo.
    Ultima { modo: String, n: i64, unidad: String },
    /// `si`: descubierta en ese tiempo; `no`: hace más.
    Primera { modo: String, n: i64, unidad: String },
    /// `este-ano`, `ano-pasado`, `este-mes`, `ano:2024`, `mes:2024-06` o `verano:2024`.
    Epoca { valor: String },
    /// `madrugada`, `manana`, `tarde` o `noche`.
    Hora { valor: String },
    /// Una `escritura`.
    Idioma { valor: String },
    Artista { valor: String },
    Etiqueta { modo: String, valor: String },
    /// `si`: se salta a menudo; `no`: nunca.
    Salto { modo: String },
    /// `mac`, `windows`, `linux` o `movil`.
    Dispositivo { valor: String },
    /// `si` o `no` está en el equipo.
    Descargada { modo: String },
}

/// Lo que no está en la historia y hace falta para las reglas.
#[derive(Default)]
pub struct Fuera {
    /// Canciones de cada etiqueta que usa la lista.
    pub etiquetas: HashMap<String, Vec<Track>>,
    pub descargadas: Vec<Track>,
}

/// Una obra con lo que se le puede preguntar.
#[derive(Clone, Default)]
struct Obra {
    clave: String,
    pista: Track,
    veces: i64,
    primera: String,
    ultima: String,
    /// Escuchas de hora conocida, y cuántas en cada franja.
    con_hora: i64,
    franjas: [i64; 4],
    saltadas: i64,
    /// En el orden de `DISPOSITIVOS`.
    dispositivos: [i64; 4],
    /// Escuchas dentro de cada época pedida.
    epocas: Vec<i64>,
}

const FRANJAS: [&str; 4] = ["madrugada", "manana", "tarde", "noche"];
const DISPOSITIVOS: [&str; 4] = ["mac", "windows", "linux", "movil"];
/// Una canción «suele sonar» en una franja si allí suena esta parte de las veces.
const SUELE: f64 = 0.4;

/// Etiquetas que nombran las reglas de una lista.
pub fn etiquetas_de(lista: &Lista) -> Vec<String> {
    reglas_de(lista).into_iter().filter_map(|r| if let Regla::Etiqueta { valor, .. } = r { Some(valor) } else { None }).collect()
}

fn reglas_de(lista: &Lista) -> Vec<Regla> {
    lista.reglas.iter().filter_map(|r| Regla::deserialize(r).ok()).collect()
}

/// El día de hace `n` unidades.
fn hace(hoy: Fecha, n: i64, unidad: &str) -> Fecha {
    let n = n.clamp(0, 1200);
    match unidad {
        "dias" => hoy.sumar_dias(-n),
        "semanas" => hoy.sumar_dias(-7 * n),
        _ => {
            let meses = if unidad == "anos" { 12 * n } else { n } as i32;
            let mes = hoy.inicio_mes().sumar_meses(-meses);
            Fecha::new(mes.anio, mes.mes, hoy.dia.min(tiempo::dias_del_mes(mes.anio, mes.mes)))
        }
    }
}

fn epoca(valor: &str, hoy: Fecha) -> Option<Rango> {
    let anio = |texto: &str| texto.parse::<i32>().ok().filter(|a| (1900..=9999).contains(a));
    match valor.split_once(':') {
        None if valor == "este-ano" => Some(Rango::anio(hoy.anio)),
        None if valor == "ano-pasado" => Some(Rango::anio(hoy.anio - 1)),
        None if valor == "este-mes" => Some(Rango::mes(hoy.anio, hoy.mes)),
        Some(("ano", a)) => Some(Rango::anio(anio(a)?)),
        Some(("verano", a)) => Some(Rango { desde: Fecha::new(anio(a)?, 6, 21), hasta: Fecha::new(anio(a)?, 9, 22) }),
        Some(("mes", m)) => Fecha::parse(&format!("{m}-01")).map(|f| Rango::mes(f.anio, f.mes)),
        _ => None,
    }
}

fn obras(conn: &Connection, epocas: &[Rango]) -> Result<Vec<Obra>> {
    // Solo entran números de parámetro: los valores van aparte.
    let extra: String = (0..epocas.len()).map(|i| format!(", SUM(e.fecha BETWEEN ?{} AND ?{})", 2 * i + 1, 2 * i + 2)).collect();
    let valores: Vec<Sql> = epocas.iter().flat_map(Rango::valores).collect();
    let franja = |de: u32, a: u32| format!("SUM(e.precision <= 1 AND e.hora BETWEEN {de} AND {a})");
    let aparato = |cual: &str| format!("SUM(e.dispositivo = '{cual}')");
    let consulta = format!(
        "SELECT o.clave, MAX(e.titulo), MAX(e.artista), MAX(e.album), MAX(e.thumb), MAX(e.video_id), MAX(e.duracion), COUNT(*), \
         MIN(e.fecha), MAX(e.fecha), SUM(e.precision <= 1), {}, {}, {}, {}, SUM(e.saltada), {}, {}, {}, {}{extra} \
         FROM escuchas e JOIN obras o ON o.id = e.obra_id GROUP BY e.obra_id",
        franja(0, 5),
        franja(6, 12),
        franja(13, 19),
        franja(20, 23),
        aparato("mac"),
        aparato("windows"),
        aparato("linux"),
        aparato("movil"),
    );
    let mut consulta = conn.prepare_cached(&consulta).map_err(sql)?;
    let filas = consulta
        .query_map(params_from_iter(valores), |f| {
            let texto = |i: usize| f.get::<_, Option<String>>(i).map(Option::unwrap_or_default);
            let numero = |i: usize| f.get::<_, Option<i64>>(i).map(Option::unwrap_or_default);
            Ok(Obra {
                clave: texto(0)?,
                pista: Track {
                    title: texto(1)?,
                    artist: texto(2)?,
                    album: texto(3)?,
                    thumb: texto(4)?,
                    video_id: texto(5)?,
                    duration: f.get::<_, Option<f64>>(6)?.unwrap_or_default(),
                    ..Track::default()
                },
                veces: numero(7)?,
                primera: texto(8)?,
                ultima: texto(9)?,
                con_hora: numero(10)?,
                franjas: [numero(11)?, numero(12)?, numero(13)?, numero(14)?],
                saltadas: numero(15)?,
                dispositivos: [numero(16)?, numero(17)?, numero(18)?, numero(19)?],
                epocas: (0..epocas.len()).map(|i| numero(20 + i)).collect::<rusqlite::Result<_>>()?,
            })
        })
        .map_err(sql)?;
    filas.collect::<rusqlite::Result<_>>().map_err(sql)
}

/// Las canciones de la lista hoy: cuántas cumplen y las que entran, en su orden.
pub fn lista(conn: &Connection, lista: &Lista, fuera: &Fuera, hoy: Fecha) -> Result<(usize, Vec<Track>)> {
    let reglas = reglas_de(lista);
    let epocas: Vec<Rango> = reglas.iter().filter_map(|r| if let Regla::Epoca { valor } = r { epoca(valor, hoy) } else { None }).collect();
    let mut todas = obras(conn, &epocas)?;
    let claves = |pistas: &[Track]| pistas.iter().map(|t| clave_obra(&t.artist, &t.title)).collect::<HashSet<String>>();
    let etiquetas: HashMap<&str, HashSet<String>> = fuera.etiquetas.iter().map(|(nombre, pistas)| (nombre.as_str(), claves(pistas))).collect();
    let descargadas = claves(&fuera.descargadas);

    // Lo etiquetado y lo descargado que aún no ha sonado también cuenta, si se pregunta por ello.
    let de_fuera = reglas.iter().flat_map(|regla| match regla {
        Regla::Etiqueta { modo, valor } if modo != "no" => fuera.etiquetas.get(valor).map(Vec::as_slice).unwrap_or_default(),
        Regla::Descargada { modo } if modo != "no" => &fuera.descargadas,
        _ => &[],
    });
    let mut vistas: HashSet<String> = todas.iter().map(|o| o.clave.clone()).collect();
    for pista in de_fuera {
        let clave = clave_obra(&pista.artist, &pista.title);
        if vistas.insert(clave.clone()) {
            todas.push(Obra { clave, pista: pista.clone(), epocas: vec![0; epocas.len()], ..Obra::default() });
        }
    }

    // Un título solo con kanji de quien también los tiene con kana es japonés, como en `idiomas`.
    let artista = |o: &Obra| fusion::artista_normal(&o.pista.artist);
    let japoneses: HashSet<String> = if reglas.iter().any(|r| matches!(r, Regla::Idioma { .. })) {
        todas.iter().filter(|o| escritura(&o.pista.title) == "japones").map(artista).collect()
    } else {
        HashSet::new()
    };
    let idioma = |o: &Obra| match escritura(&o.pista.title) {
        "kanji" if japoneses.contains(&artista(o)) || escritura(&o.pista.artist) == "japones" => "japones",
        otra => otra,
    };
    let cumple = |o: &Obra| {
        let mut n_epoca = 0;
        reglas.iter().all(|regla| match regla {
            Regla::Veces { modo, n } => match modo.as_str() {
                "una" => o.veces == 1,
                "menos" => o.veces > 0 && o.veces < *n,
                _ => o.veces > *n,
            },
            Regla::Ultima { modo, n, unidad } => o.veces > 0 && (o.ultima >= hace(hoy, *n, unidad).iso()) == (modo == "si"),
            Regla::Primera { modo, n, unidad } => o.veces > 0 && (o.primera >= hace(hoy, *n, unidad).iso()) == (modo == "si"),
            Regla::Epoca { valor } => epoca(valor, hoy).is_some_and(|_| {
                n_epoca += 1;
                o.epocas[n_epoca - 1] > 0
            }),
            Regla::Hora { valor } => FRANJAS
                .iter()
                .position(|f| f == valor)
                .is_some_and(|i| o.franjas[i] > 0 && o.franjas[i] as f64 >= SUELE * o.con_hora as f64),
            Regla::Idioma { valor } => idioma(o) == valor,
            Regla::Artista { valor } => artista(o) == fusion::artista_normal(valor),
            Regla::Etiqueta { modo, valor } => etiquetas.get(valor.as_str()).is_some_and(|c| c.contains(&o.clave)) == (modo != "no"),
            Regla::Salto { modo } if modo == "no" => o.veces > 0 && o.saltadas == 0,
            Regla::Salto { .. } => o.saltadas >= 2 && 2 * o.saltadas >= o.veces,
            Regla::Dispositivo { valor } => DISPOSITIVOS.iter().position(|d| d == valor).is_some_and(|i| o.dispositivos[i] > 0),
            Regla::Descargada { modo } => descargadas.contains(&o.clave) == (modo != "no"),
        })
    };
    // Sin `videoId` no puede sonar.
    let mut hoy_son: Vec<Obra> = todas.iter().filter(|o| !o.pista.video_id.is_empty() && cumple(o)).cloned().collect();
    match lista.orden.as_str() {
        "olvidadas" => hoy_son.sort_by(|a, b| a.ultima.cmp(&b.ultima).then(b.veces.cmp(&a.veces)).then(a.clave.cmp(&b.clave))),
        // La misma todo el día, otra mañana.
        "azar" => hoy_son.sort_by_cached_key(|o| mezcla(&o.clave, hoy.dias())),
        _ => hoy_son.sort_by(|a, b| b.veces.cmp(&a.veces).then(b.ultima.cmp(&a.ultima)).then(a.clave.cmp(&b.clave))),
    }
    let total = hoy_son.len();
    if lista.tope > 0 {
        hoy_son.truncate(lista.tope);
    }
    Ok((total, hoy_son.into_iter().map(|o| o.pista).collect()))
}

/// Un número que parece al azar y es siempre el mismo para la misma clave y el mismo día (FNV-1a).
fn mezcla(clave: &str, dia: i64) -> u64 {
    let bytes = dia.to_le_bytes().into_iter().chain(clave.bytes());
    let n = bytes.fold(0xcbf2_9ce4_8422_2325u64, |h, b| (h ^ u64::from(b)).wrapping_mul(0x0100_0000_01b3));
    n ^ (n >> 29)
}

#[cfg(test)]
mod tests {
    use super::super::super::almacen::tests::{cruda, Temporal};
    use super::*;
    use crate::historia::{almacen::Almacen, fusion::L};

    const HOY: Fecha = Fecha { anio: 2026, mes: 12, dia: 26 };

    /// `(título, artista, días atrás de cada escucha, hora, saltada, dispositivo)`.
    type Caso<'a> = (&'a str, &'a str, &'a [i64], u32, bool, &'a str);

    fn historia(nombre: &str, casos: &[Caso]) -> (Temporal, Almacen) {
        let dir = Temporal::new(nombre);
        let mut almacen = Almacen::abrir(&dir.0).unwrap();
        for (k, (titulo, artista, dias, hora, saltada, dispositivo)) in casos.iter().enumerate() {
            for (i, dia) in dias.iter().enumerate() {
                let ts = tiempo::ts_de_local(HOY.sumar_dias(-dia), *hora, (k * 3 % 60) as u32, 60) + i as i64;
                let mut e = cruda(L, &format!("L{k}-{i}"), ts, titulo, artista, &format!("video{k}"));
                e.saltada = *saltada;
                e.dispositivo = (*dispositivo).to_owned();
                almacen.registrar(e).unwrap();
            }
        }
        (dir, almacen)
    }

    fn ids(almacen: &Almacen, json: Value, fuera: &Fuera) -> Vec<String> {
        let mut ids: Vec<String> =
            lista(&almacen.conn, &serde_json::from_value(json).unwrap(), fuera, HOY).unwrap().1.into_iter().map(|t| t.video_id).collect();
        ids.sort();
        ids
    }

    #[test]
    fn cada_regla_y_todas_juntas() {
        let casos: &[Caso] = &[
            ("Vieja querida", "Los Faros", &[400, 401, 402, 403, 404, 405, 200], 23, false, "mac"),
            ("Nueva", "Los Faros", &[3, 4, 5], 10, false, "movil"),
            ("夜に駆ける", "YOASOBI", &[1, 100, 200], 2, false, "windows"),
            ("群青", "YOASOBI", &[50], 15, false, "mac"),
            ("La salto", "Otro", &[10, 20, 30], 12, true, "mac"),
        ];
        let (_dir, almacen) = historia("reglas", casos);
        let nada = Fuera::default();
        let con = |reglas: Value| ids(&almacen, json!({ "reglas": reglas }), &nada);
        assert_eq!(con(json!([])).len(), 5);
        assert_eq!(con(json!([{ "que": "veces", "modo": "mas", "n": 3 }])), ["video0"]);
        assert_eq!(con(json!([{ "que": "veces", "modo": "una" }])), ["video3"]);
        assert_eq!(con(json!([{ "que": "veces", "modo": "menos", "n": 3 }])), ["video3"]);
        assert_eq!(con(json!([{ "que": "ultima", "modo": "no", "n": 3, "unidad": "meses" }])), ["video0"]);
        assert_eq!(con(json!([{ "que": "ultima", "modo": "si", "n": 1, "unidad": "semanas" }])), ["video1", "video2"]);
        assert_eq!(con(json!([{ "que": "primera", "modo": "si", "n": 2, "unidad": "meses" }])), ["video1", "video3", "video4"]);
        assert_eq!(con(json!([{ "que": "primera", "modo": "no", "n": 1, "unidad": "anos" }])), ["video0"]);
        assert_eq!(con(json!([{ "que": "epoca", "valor": "ano-pasado" }])), ["video0"]);
        assert_eq!(con(json!([{ "que": "epoca", "valor": "este-mes" }])), ["video1", "video2", "video4"]);
        // Dos épocas a la vez: sonó en las dos.
        assert_eq!(con(json!([{ "que": "epoca", "valor": "ano:2025" }, { "que": "epoca", "valor": "este-ano" }])), ["video0"]);
        assert_eq!(con(json!([{ "que": "hora", "valor": "madrugada" }])), ["video2"]);
        // Los kanji de quien también usa kana cuentan como japonés.
        assert_eq!(con(json!([{ "que": "idioma", "valor": "japones" }])), ["video2", "video3"]);
        assert_eq!(con(json!([{ "que": "artista", "valor": "yoasobi" }])), ["video2", "video3"]);
        assert_eq!(con(json!([{ "que": "salto", "modo": "si" }])), ["video4"]);
        assert_eq!(con(json!([{ "que": "salto", "modo": "no" }])).len(), 4);
        assert_eq!(con(json!([{ "que": "dispositivo", "valor": "movil" }])), ["video1"]);
        assert_eq!(
            con(json!([{ "que": "idioma", "valor": "japones" }, { "que": "veces", "modo": "mas", "n": 2 }, { "que": "ultima", "modo": "si", "n": 7, "unidad": "dias" }])),
            ["video2"]
        );
        // Una regla de una versión más nueva no estorba; nada que venga dentro llega al SQL.
        assert_eq!(con(json!([{ "que": "luna", "valor": 3 }])).len(), 5);
        assert!(con(json!([{ "que": "epoca", "valor": "mes:2026-12' OR 1=1 --" }])).is_empty());
        assert!(con(json!([{ "que": "dispositivo", "valor": "mac' OR 1" }])).is_empty());
    }

    #[test]
    fn etiquetadas_y_descargadas_aunque_no_hayan_sonado() {
        let (_dir, almacen) = historia("reglas-fuera", &[("Nueva", "Los Faros", &[3], 10, false, "mac"), ("Otra", "Los Faros", &[4], 10, false, "mac")]);
        let pista = |id: &str, titulo: &str| Track { video_id: id.into(), title: titulo.into(), artist: "Los Faros".into(), ..Default::default() };
        // La primera, en otra edición: cuenta la obra y suena la que se ha oído.
        let fuera = Fuera {
            etiquetas: HashMap::from([("gimnasio".to_owned(), vec![pista("otra-edicion", "Nueva"), pista("sin-oir", "Sin oír")])]),
            descargadas: vec![pista("video1", "Otra")],
        };
        let con = |reglas: Value| ids(&almacen, json!({ "reglas": reglas }), &fuera);
        assert_eq!(con(json!([{ "que": "etiqueta", "modo": "si", "valor": "gimnasio" }])), ["sin-oir", "video0"]);
        assert_eq!(con(json!([{ "que": "etiqueta", "modo": "no", "valor": "gimnasio" }])), ["video1"]);
        assert_eq!(con(json!([{ "que": "descargada", "modo": "si" }])), ["video1"]);
        assert_eq!(con(json!([{ "que": "descargada", "modo": "no" }])), ["video0"]);
        assert_eq!(con(json!([{ "que": "etiqueta", "modo": "si", "valor": "gimnasio" }, { "que": "veces", "modo": "menos", "n": 5 }])), ["video0"]);
        assert_eq!(etiquetas_de(&serde_json::from_value(json!({ "reglas": [{ "que": "etiqueta", "modo": "no", "valor": "x" }] })).unwrap()), ["x"]);
    }

    #[test]
    fn orden_y_tope() {
        let casos: &[Caso] = &[("A", "X", &[1, 2, 3], 10, false, "mac"), ("B", "Y", &[90, 91], 10, false, "mac"), ("C", "Z", &[30], 10, false, "mac")];
        let (_dir, almacen) = historia("reglas-orden", casos);
        let en = |orden: &str, tope: usize, hoy: Fecha| {
            let lista_ = Lista { orden: orden.into(), tope, ..Default::default() };
            let (total, pistas) = lista(&almacen.conn, &lista_, &Fuera::default(), hoy).unwrap();
            (total, pistas.into_iter().map(|t| t.title).collect::<Vec<_>>())
        };
        assert_eq!(en("oidas", 0, HOY), (3, vec!["A".into(), "B".into(), "C".into()]));
        assert_eq!(en("olvidadas", 2, HOY), (3, vec!["B".into(), "C".into()]));
        // Al azar, pero la misma todo el día; en un mes, alguna vez distinta.
        assert_eq!(en("azar", 0, HOY), en("azar", 0, HOY));
        assert!((1..30).any(|d| en("azar", 0, HOY.sumar_dias(d)) != en("azar", 0, HOY)));
    }

    #[test]
    fn hace_un_mes_cae_en_un_dia_que_existe() {
        assert_eq!(hace(Fecha::new(2026, 3, 31), 1, "meses").iso(), "2026-02-28");
        assert_eq!(hace(HOY, 2, "anos").iso(), "2024-12-26");
        assert_eq!(hace(HOY, 2, "semanas").iso(), "2026-12-12");
    }
}
