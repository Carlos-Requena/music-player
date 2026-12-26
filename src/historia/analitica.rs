//! Consultas de la historia: línea temporal, recopilación mensual, patrones, hitos, «Tu año» y
//! exportación. Todo sale del índice SQLite (`almacen.rs`) y vuelve como JSON para QML (ADR-04);
//! el esquema exacto de cada objeto está en `docs/areas/historia.md`.
//!
//! Las funciones reciben `hoy` (fecha local) para que las pruebas no dependan del reloj.

use crate::i18n;
use std::{
    collections::{BTreeMap, HashMap, HashSet},
    fs::File,
    io::{BufWriter, Write},
    path::Path,
};

use rusqlite::{params, params_from_iter, types::Value as Sql, Connection, OptionalExtension};
use serde_json::{json, Value};

use super::{
    almacen::{self, color_de, escucha_de_fila, COLUMNAS},
    fusion::{self, Escucha, Precision},
    tiempo::{self, Fecha},
};

pub type Result<T> = std::result::Result<T, String>;

fn sql(error: rusqlite::Error) -> String {
    format!("historia (consulta): {error}")
}

/// Hueco máximo entre dos canciones de la misma sesión.
pub const HUECO_SESION: i64 = 30 * 60;

mod memoria;
pub use memoria::{artistas, carrera, comparar, del_artista, ficha, mezclas, olvidadas, portada, sellos, Recuerdo};
pub mod reglas;

/// Una escucha leída del índice, con su obra y su fecha y hora locales.
#[derive(Clone, Debug)]
pub struct Fila {
    pub e: Escucha,
    pub obra: i64,
    pub fecha: String,
    pub hora: u32,
}

/// Escuchas que cumplen `donde` (SQL con `?1`, `?2`…), en el orden de `inicio`.
pub fn cargar(conn: &Connection, donde: &str, valores: Vec<Sql>) -> Result<Vec<Fila>> {
    let mut consulta = conn
        .prepare_cached(&format!("SELECT {COLUMNAS}, obra_id, fecha, hora FROM escuchas WHERE {donde} ORDER BY inicio"))
        .map_err(sql)?;
    let filas = consulta
        .query_map(params_from_iter(valores), |f| {
            Ok(Fila { e: escucha_de_fila(f)?, obra: f.get(24)?, fecha: f.get(25)?, hora: f.get::<_, i64>(26)? as u32 })
        })
        .map_err(sql)?;
    filas.collect::<rusqlite::Result<_>>().map_err(sql)
}

fn texto(v: impl Into<String>) -> Sql {
    Sql::Text(v.into())
}

/// Fecha local de hoy (con el desfase de ahora).
pub fn hoy() -> Fecha {
    let ahora = tiempo::ahora();
    tiempo::local(ahora, tiempo::desfase_local(ahora)).fecha
}

// ---------------------------------------------------------------------------------------------
// Filtros y rangos

/// Filtro de la línea (JSON de QML): `{"artista": "…", "fuente": "LYTFB", "dispositivo": "mac",
/// "soloCompletas": true}`; todo opcional.
#[derive(Clone, Debug, Default)]
pub struct Filtro {
    pub artista: String,
    pub fuentes: u8,
    pub dispositivo: String,
    pub solo_completas: bool,
}

impl Filtro {
    pub fn de_json(texto: &str) -> Self {
        let valor: Value = serde_json::from_str(texto).unwrap_or(Value::Null);
        let cadena = |clave: &str| valor[clave].as_str().unwrap_or_default().trim().to_owned();
        let artista = cadena("artista");
        Self {
            artista: if artista.is_empty() { artista } else { fusion::artista_normal(&artista) },
            fuentes: fusion::fuentes_de_texto(&cadena("fuente")),
            dispositivo: cadena("dispositivo"),
            solo_completas: valor["soloCompletas"].as_bool().unwrap_or(false),
        }
    }

    /// Condición SQL (empieza por ` AND`) y sus valores, numerados desde `?{desde}`.
    fn sql(&self, desde: usize, valores: &mut Vec<Sql>) -> String {
        let mut out = String::new();
        let mut n = desde;
        if !self.artista.is_empty() {
            out.push_str(&format!(" AND artista_n = ?{n}"));
            valores.push(texto(self.artista.clone()));
            n += 1;
        }
        if self.fuentes != 0 {
            out.push_str(&format!(" AND (fuentes & ?{n}) <> 0"));
            valores.push(Sql::Integer(self.fuentes as i64));
            n += 1;
        }
        if !self.dispositivo.is_empty() {
            out.push_str(&format!(" AND dispositivo = ?{n}"));
            valores.push(texto(self.dispositivo.clone()));
        }
        if self.solo_completas {
            out.push_str(" AND saltada = 0");
        }
        out
    }
}

/// Rango de fechas locales, ambos extremos incluidos.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Rango {
    pub desde: Fecha,
    pub hasta: Fecha,
}

impl Rango {
    pub fn mes(anio: i32, mes: u32) -> Self {
        let inicio = Fecha::new(anio, mes, 1);
        Self { desde: inicio, hasta: inicio.fin_mes() }
    }

    pub fn anio(anio: i32) -> Self {
        Self { desde: Fecha::new(anio, 1, 1), hasta: Fecha::new(anio, 12, 31) }
    }

    fn valores(&self) -> Vec<Sql> {
        vec![texto(self.desde.iso()), texto(self.hasta.iso())]
    }

    fn dias(&self) -> i64 {
        self.hasta.dias() - self.desde.dias() + 1
    }

    /// `todo`, `ano:2026`, `mes:2026-11`, `90d` (los últimos 90 días) o vacío (el año de hoy).
    pub fn de_texto(conn: &Connection, texto: &str, hoy: Fecha) -> Self {
        let (tipo, valor) = texto.split_once(':').unwrap_or((texto, ""));
        match tipo {
            "todo" => {
                let primera: Option<String> = conn.query_row("SELECT MIN(fecha) FROM dias", [], |f| f.get(0)).ok().flatten();
                Self { desde: primera.and_then(|f| Fecha::parse(&f)).unwrap_or(hoy), hasta: hoy }
            }
            "mes" => Fecha::parse(valor).map_or(Self::mes(hoy.anio, hoy.mes), |f| Self::mes(f.anio, f.mes)),
            "ano" => valor.parse().map_or(Self::anio(hoy.anio), Self::anio),
            dias if dias.ends_with('d') => {
                let n: i64 = dias.trim_end_matches('d').parse().unwrap_or(90);
                Self { desde: hoy.sumar_dias(1 - n.max(1)), hasta: hoy }
            }
            _ => Self::anio(hoy.anio),
        }
    }
}

// ---------------------------------------------------------------------------------------------
// Piezas comunes

/// Hasta cuatro carátulas distintas de lo más escuchado: varias canciones de un mismo disco no la repiten, salvo que
/// no haya más.
fn mosaico(top: &[Puesto]) -> Vec<String> {
    let sin_medida = |thumb: &str| thumb.split("=w").next().unwrap_or_default().to_owned();
    let mut vistas = HashSet::new();
    let (mut distintas, repes): (Vec<&Puesto>, Vec<&Puesto>) = top.iter().partition(|p| !p.thumb.is_empty() && vistas.insert(sin_medida(&p.thumb)));
    distintas.extend(repes);
    distintas.into_iter().take(4).map(|p| p.thumb.clone()).collect()
}

fn contexto_etiqueta(contexto: &str) -> String {
    match contexto {
        "album" => i18n::t("Álbum"),
        "playlist" => i18n::t("Playlist"),
        "radio" => i18n::t("Radio"),
        "dj" => i18n::t("DJ invitado"),
        "lista" => i18n::t("Lista"),
        "temporal" => i18n::t("Lista temporal"),
        "busqueda" => i18n::t("Búsqueda"),
        "" => i18n::t("Desconocido"),
        _ => i18n::t("Otro"),
    }
}

/// Una escucha para QML. Sus `title`, `artist`, `thumb`, `videoId` y `duration` son los de
/// `ytm::Track`: la interfaz la puede pasar tal cual a `Player`.
pub fn pista_json(fila: &Fila) -> Value {
    let e = &fila.e;
    let local = tiempo::local(e.inicio, e.desfase);
    let (dispositivo, icono) = almacen::dispositivo_etiqueta(&e.dispositivo);
    let dispositivo = i18n::t(dispositivo);
    let segundos = e.segundos_efectivos();
    let medido = e.fuentes & fusion::L != 0 && e.duracion > 0.0;
    json!({
        "id": e.id,
        "obraId": fila.obra,
        "videoId": e.video_id,
        "title": e.titulo,
        "artist": e.artista,
        "album": e.album,
        "thumb": e.thumb,
        "duration": e.duracion,
        "inicio": e.inicio,
        "hora": local.hhmm(),
        "fecha": fila.fecha,
        "segundos": segundos,
        "porcentaje": if medido { json!((segundos as f64 / e.duracion).min(1.0)) } else { Value::Null },
        "saltada": e.saltada,
        "completada": e.completada,
        "precision": e.precision.as_str(),
        "precisionEtiqueta": e.precision.etiqueta(),
        "fuentes": fusion::fuentes_texto(e.fuentes),
        "dispositivo": e.dispositivo,
        "dispositivoEtiqueta": dispositivo,
        "icono": icono,
        "contexto": e.contexto,
        "contextoEtiqueta": contexto_etiqueta(&e.contexto),
        "contextoId": e.contexto_id,
    })
}

/// Pista reproducible (`ytm::Track`).
fn track_json(video_id: &str, titulo: &str, artista: &str, thumb: &str, duracion: f64) -> Value {
    json!({ "title": titulo, "artist": artista, "thumb": thumb, "videoId": video_id, "duration": duracion })
}

#[derive(Clone, Debug, Default)]
struct Totales {
    escuchas: i64,
    segundos: i64,
    canciones: i64,
    artistas: i64,
    albumes: i64,
    dias: i64,
}

impl Totales {
    fn json(&self, dias_del_rango: i64) -> Value {
        json!({
            "escuchas": self.escuchas,
            "segundos": self.segundos,
            "minutos": self.segundos / 60,
            "horasTexto": tiempo::duracion_texto(self.segundos),
            "canciones": self.canciones,
            "artistas": self.artistas,
            "albumes": self.albumes,
            "dias": self.dias,
            "diasDelRango": dias_del_rango,
        })
    }
}

fn totales(conn: &Connection, rango: Rango, filtro: &Filtro) -> Result<Totales> {
    let mut valores = rango.valores();
    let condicion = filtro.sql(3, &mut valores);
    conn.query_row(
        &format!(
            "SELECT COUNT(*), COALESCE(SUM(segundos_ef), 0), COUNT(DISTINCT obra_id), COUNT(DISTINCT artista_n), \
             COUNT(DISTINCT CASE WHEN album <> '' THEN album END), COUNT(DISTINCT fecha) \
             FROM escuchas WHERE fecha BETWEEN ?1 AND ?2{condicion}"
        ),
        params_from_iter(valores),
        |f| {
            Ok(Totales {
                escuchas: f.get(0)?,
                segundos: f.get(1)?,
                canciones: f.get(2)?,
                artistas: f.get(3)?,
                albumes: f.get(4)?,
                dias: f.get(5)?,
            })
        },
    )
    .map_err(sql)
}

/// Una entrada de un top.
#[derive(Clone, Debug)]
struct Puesto {
    obra: i64,
    titulo: String,
    artista: String,
    artista_n: String,
    album: String,
    thumb: String,
    video_id: String,
    duracion: f64,
    escuchas: i64,
    segundos: i64,
}

impl Puesto {
    fn track(&self) -> Value {
        track_json(&self.video_id, &self.titulo, &self.artista, &self.thumb, self.duracion)
    }
}

/// Top de canciones (por obra) en un rango. La pista que representa a cada obra es la más
/// escuchada con `videoId` (reproducible).
fn top_obras(conn: &Connection, rango: Rango, filtro: &Filtro, n: usize) -> Result<Vec<Puesto>> {
    let mut valores = rango.valores();
    let condicion = filtro.sql(3, &mut valores);
    let mut consulta = conn
        .prepare_cached(&format!(
            "SELECT obra_id, MAX(titulo), MAX(artista), MAX(artista_n), MAX(album), MAX(thumb), \
             COALESCE(MAX(CASE WHEN video_id <> '' THEN video_id END), ''), MAX(duracion), COUNT(*), SUM(segundos_ef) \
             FROM escuchas WHERE fecha BETWEEN ?1 AND ?2{condicion} GROUP BY obra_id \
             ORDER BY COUNT(*) DESC, SUM(segundos_ef) DESC LIMIT {n}"
        ))
        .map_err(sql)?;
    let filas = consulta
        .query_map(params_from_iter(valores), |f| {
            Ok(Puesto {
                obra: f.get(0)?,
                titulo: f.get(1)?,
                artista: f.get(2)?,
                artista_n: f.get(3)?,
                album: f.get(4)?,
                thumb: f.get(5)?,
                video_id: f.get(6)?,
                duracion: f.get(7)?,
                escuchas: f.get(8)?,
                segundos: f.get(9)?,
            })
        })
        .map_err(sql)?;
    filas.collect::<rusqlite::Result<_>>().map_err(sql)
}

/// Top de artistas (artista principal normalizado) en un rango.
fn top_artistas(conn: &Connection, rango: Rango, n: usize) -> Result<Vec<Puesto>> {
    let mut consulta = conn
        .prepare_cached(&format!(
            "SELECT 0, '', MAX(artista), artista_n, '', MAX(thumb), '', 0, COUNT(*), SUM(segundos_ef) \
             FROM escuchas WHERE fecha BETWEEN ?1 AND ?2 GROUP BY artista_n \
             ORDER BY COUNT(*) DESC, SUM(segundos_ef) DESC LIMIT {n}"
        ))
        .map_err(sql)?;
    let filas = consulta
        .query_map(params_from_iter(rango.valores()), |f| {
            Ok(Puesto {
                obra: 0,
                titulo: String::new(),
                artista: f.get(2)?,
                artista_n: f.get(3)?,
                album: String::new(),
                thumb: f.get(5)?,
                video_id: String::new(),
                duracion: 0.0,
                escuchas: f.get(8)?,
                segundos: f.get(9)?,
            })
        })
        .map_err(sql)?;
    filas.collect::<rusqlite::Result<_>>().map_err(sql)
}

fn top_albumes(conn: &Connection, rango: Rango, n: usize) -> Result<Vec<Value>> {
    let mut consulta = conn
        .prepare_cached(&format!(
            "SELECT album, MAX(artista), MAX(thumb), COUNT(*), SUM(segundos_ef) FROM escuchas \
             WHERE fecha BETWEEN ?1 AND ?2 AND album <> '' GROUP BY album, artista_n \
             ORDER BY COUNT(*) DESC LIMIT {n}"
        ))
        .map_err(sql)?;
    let filas = consulta
        .query_map(params_from_iter(rango.valores()), |f| {
            Ok(json!({
                "album": f.get::<_, String>(0)?,
                "artist": f.get::<_, String>(1)?,
                "thumb": f.get::<_, String>(2)?,
                "escuchas": f.get::<_, i64>(3)?,
                "segundos": f.get::<_, i64>(4)?,
            }))
        })
        .map_err(sql)?;
    let mut out: Vec<Value> = filas.collect::<rusqlite::Result<_>>().map_err(sql)?;
    for (i, album) in out.iter_mut().enumerate() {
        album["pos"] = json!(i + 1);
    }
    Ok(out)
}

/// Cambio de puesto respecto de otro top: `+2`, `-1`, `=` o `nueva`.
fn delta(clave: &str, puesto: usize, anterior: &HashMap<String, usize>) -> String {
    match anterior.get(clave) {
        None => "nueva".to_owned(),
        Some(&antes) if antes == puesto => "=".to_owned(),
        Some(&antes) if antes > puesto => format!("+{}", antes - puesto),
        Some(&antes) => format!("-{}", puesto - antes),
    }
}

/// Canción del día (la más escuchada de esa fecha), con su número de escuchas ese día.
fn cancion_del_dia(conn: &Connection, fecha: &str) -> Result<Option<(Fila, i64)>> {
    let top: Option<(i64, i64)> = conn
        .prepare_cached(
            "SELECT obra_id, COUNT(*) FROM escuchas WHERE fecha = ?1 GROUP BY obra_id \
             ORDER BY COUNT(*) DESC, SUM(segundos_ef) DESC LIMIT 1",
        )
        .and_then(|mut c| c.query_row([fecha], |f| Ok((f.get(0)?, f.get(1)?))).optional())
        .map_err(sql)?;
    let Some((obra, veces)) = top else { return Ok(None) };
    let mut filas = cargar(conn, "fecha = ?1 AND obra_id = ?2", vec![texto(fecha), Sql::Integer(obra)])?;
    filas.sort_by_key(|f| (f.e.video_id.is_empty(), -f.e.inicio));
    Ok(filas.into_iter().next().map(|fila| (fila, veces)))
}

fn cancion_del_dia_json(conn: &Connection, fecha: &str) -> Result<Value> {
    Ok(match cancion_del_dia(conn, fecha)? {
        Some((fila, veces)) => {
            let mut pista = pista_json(&fila);
            pista["escuchasEseDia"] = json!(veces);
            pista
        }
        None => Value::Null,
    })
}

// ---------------------------------------------------------------------------------------------
// Sesiones

/// Agrupa escuchas (en orden de `inicio`) en sesiones: menos de 30 min de hueco entre el final
/// de una canción y el principio de la siguiente. Las que no tienen hora (día, semana o mes) van
/// aparte, en una «sesión» por día sin hora.
pub fn sesiones(filas: Vec<Fila>) -> Vec<Vec<Fila>> {
    let (con_hora, sin_hora): (Vec<Fila>, Vec<Fila>) = filas.into_iter().partition(|f| f.e.precision <= Precision::Intervalo);
    let mut out: Vec<Vec<Fila>> = Vec::new();
    for fila in con_hora {
        let sigue = out.last().and_then(|s| s.last()).is_some_and(|ultima| {
            fila.e.inicio - (ultima.e.inicio + ultima.e.segundos_efectivos() as i64) < HUECO_SESION
        });
        if sigue {
            if let Some(sesion) = out.last_mut() {
                sesion.push(fila);
            }
        } else {
            out.push(vec![fila]);
        }
    }
    let mut por_dia: BTreeMap<String, Vec<Fila>> = BTreeMap::new();
    for fila in sin_hora {
        por_dia.entry(fila.fecha.clone()).or_default().push(fila);
    }
    out.extend(por_dia.into_values());
    out.sort_by_key(|s| s.first().map_or(0, |f| f.e.inicio));
    out
}

fn mas_frecuente<'a>(valores: impl Iterator<Item = &'a str>) -> String {
    let mut cuenta: HashMap<&str, usize> = HashMap::new();
    for valor in valores {
        *cuenta.entry(valor).or_default() += 1;
    }
    cuenta.into_iter().max_by_key(|(valor, n)| (*n, std::cmp::Reverse(*valor))).map(|(v, _)| v.to_owned()).unwrap_or_default()
}

fn sesion_json(sesion: &[Fila], con_pistas: bool) -> Value {
    let (Some(primera), Some(ultima)) = (sesion.first(), sesion.last()) else { return Value::Null };
    let fin = ultima.e.inicio + ultima.e.segundos_efectivos() as i64;
    let dispositivo = mas_frecuente(sesion.iter().map(|f| f.e.dispositivo.as_str()));
    let (etiqueta, icono) = almacen::dispositivo_etiqueta(&dispositivo);
    let etiqueta = i18n::t(etiqueta);
    let peor = sesion.iter().map(|f| f.e.precision).max().unwrap_or_default();
    let precision = match peor {
        Precision::Exacta => "exacta",
        Precision::Intervalo => "estimada",
        otra => otra.as_str(),
    };
    let mut thumbs = Vec::new();
    for fila in sesion {
        if !fila.e.thumb.is_empty() && !thumbs.contains(&fila.e.thumb) {
            thumbs.push(fila.e.thumb.clone());
        }
        if thumbs.len() == 4 {
            break;
        }
    }
    let contexto = mas_frecuente(sesion.iter().map(|f| f.e.contexto.as_str()));
    let mut artistas: Vec<String> = Vec::new();
    for fila in sesion {
        if !artistas.contains(&fila.e.artista) && artistas.len() < 3 {
            artistas.push(fila.e.artista.clone());
        }
    }
    let mut out = json!({
        "id": format!("s-{}", primera.e.id),
        "fecha": primera.fecha,
        "inicio": primera.e.inicio,
        "fin": fin,
        "horaInicio": tiempo::local(primera.e.inicio, primera.e.desfase).hhmm(),
        "horaFin": tiempo::local(fin, ultima.e.desfase).hhmm(),
        "segundos": sesion.iter().map(|f| f.e.segundos_efectivos() as i64).sum::<i64>(),
        "escuchas": sesion.len(),
        "saltadas": sesion.iter().filter(|f| f.e.saltada).count(),
        "dispositivo": dispositivo,
        "dispositivoEtiqueta": etiqueta,
        "icono": icono,
        "precision": precision,
        "sinHora": peor > Precision::Intervalo,
        "contexto": contexto,
        "contextoEtiqueta": contexto_etiqueta(&contexto),
        "thumbs": thumbs,
        "artistas": artistas,
    });
    if con_pistas {
        out["pistas"] = Value::Array(sesion.iter().map(pista_json).collect());
    }
    out
}

// ---------------------------------------------------------------------------------------------
// Línea temporal

/// Huecos de 3 días o más sin escuchas dentro del rango (hasta hoy).
fn huecos(conn: &Connection, rango: Rango, hoy: Fecha, primera: Option<Fecha>) -> Result<Vec<Value>> {
    let hasta = rango.hasta.min(hoy);
    if hasta < rango.desde {
        return Ok(Vec::new());
    }
    let con_musica: HashSet<String> = {
        let mut consulta = conn.prepare_cached("SELECT fecha FROM dias WHERE fecha BETWEEN ?1 AND ?2").map_err(sql)?;
        let filas = consulta.query_map(params![rango.desde.iso(), hasta.iso()], |f| f.get(0)).map_err(sql)?;
        filas.collect::<rusqlite::Result<_>>().map_err(sql)?
    };
    let mut out = Vec::new();
    let mut inicio: Option<Fecha> = None;
    let mut dia = rango.desde;
    loop {
        let vacio = dia <= hasta && !con_musica.contains(&dia.iso());
        match (vacio, inicio) {
            (true, None) => inicio = Some(dia),
            (false, Some(desde)) => {
                let fin = dia.sumar_dias(-1);
                let dias = fin.dias() - desde.dias() + 1;
                if dias >= 3 {
                    let antes_de_todo = primera.is_none_or(|p| fin < p);
                    let motivo = if antes_de_todo {
                        i18n::t("Sin datos: la historia empieza después. Importa un Takeout o tus escuchas de Last.fm o ListenBrainz para recuperar el pasado.")
                    } else {
                        i18n::t("Sin escuchas registradas (app cerrada, historia en pausa o modo incógnito).")
                    };
                    out.push(json!({ "desde": desde.iso(), "hasta": fin.iso(), "dias": dias, "antesDeTodo": antes_de_todo, "motivo": motivo }));
                }
                inicio = None;
            }
            _ => {}
        }
        if dia > hasta {
            break;
        }
        dia = dia.sumar_dias(1);
    }
    Ok(out)
}

/// Línea temporal de una escala (`ano`, `mes`, `semana`, `dia`) alrededor de `fecha_iso`.
pub fn linea(conn: &Connection, escala: &str, fecha_iso: &str, filtro_json: &str, hoy: Fecha) -> Result<Value> {
    let base = Fecha::parse(fecha_iso).unwrap_or(hoy);
    let filtro = Filtro::de_json(filtro_json);
    let (escala, rango, titulo, anterior, siguiente) = match escala {
        "ano" => {
            let rango = Rango::anio(base.anio);
            ("ano", rango, format!("{}", base.anio), Fecha::new(base.anio - 1, 1, 1), Fecha::new(base.anio + 1, 1, 1))
        }
        "semana" => {
            let lunes = base.inicio_semana();
            let domingo = lunes.sumar_dias(6);
            let titulo = i18n::tf("Semana del {0} al {1}", &[&tiempo::fecha_media(lunes), &tiempo::fecha_media(domingo)]);
            ("semana", Rango { desde: lunes, hasta: domingo }, titulo, lunes.sumar_dias(-7), lunes.sumar_dias(7))
        }
        "dia" => {
            let rango = Rango { desde: base, hasta: base };
            ("dia", rango, tiempo::fecha_larga(base), base.sumar_dias(-1), base.sumar_dias(1))
        }
        _ => {
            let rango = Rango::mes(base.anio, base.mes);
            let anterior = rango.desde.sumar_meses(-1);
            ("mes", rango, tiempo::mes_titulo(base.anio, base.mes), anterior, rango.desde.sumar_meses(1))
        }
    };
    let mut valores = rango.valores();
    let condicion = filtro.sql(3, &mut valores);

    // Puntos: horas (día), días (semana y mes) o meses (año).
    let mut puntos = Vec::new();
    let agrupar = match escala {
        "dia" => "hora",
        "ano" => "mes",
        _ => "fecha",
    };
    let mut consulta = conn
        .prepare_cached(&format!(
            "SELECT {agrupar}, COUNT(*), SUM(segundos_ef), MAX(dispositivo = 'movil') FROM escuchas \
             WHERE fecha BETWEEN ?1 AND ?2{condicion} GROUP BY {agrupar} ORDER BY {agrupar}"
        ))
        .map_err(sql)?;
    let filas: Vec<(String, i64, i64, bool)> = consulta
        .query_map(params_from_iter(valores.clone()), |f| {
            let clave = match f.get_ref(0)? {
                rusqlite::types::ValueRef::Integer(n) => format!("{n:02}"),
                otra => otra.as_str().unwrap_or_default().to_owned(),
            };
            Ok((clave, f.get(1)?, f.get(2)?, f.get(3)?))
        })
        .map_err(sql)?
        .collect::<rusqlite::Result<_>>()
        .map_err(sql)?;
    let maximo = filas.iter().map(|f| f.2).max().unwrap_or(0).max(1);
    let con_musica: Vec<i64> = filas.iter().map(|f| f.2).filter(|s| *s > 0).collect();
    let media = if con_musica.is_empty() { 0 } else { con_musica.iter().sum::<i64>() / con_musica.len() as i64 };
    let mut picos = Vec::new();
    for (clave, escuchas, segundos, movil) in &filas {
        // Lo más escuchado de cada punto: la primera obra le da carátula y color; las demás salen
        // en el abanico del Río.
        let (columna, valor): (&str, Sql) = match escala {
            "dia" => ("hora", Sql::Integer(clave.parse().unwrap_or(0))),
            "ano" => ("mes", texto(clave.clone())),
            _ => ("fecha", texto(clave.clone())),
        };
        let mut valores_top = vec![valor];
        let condicion_top = filtro.sql(2, &mut valores_top);
        let extra = if escala == "dia" { format!(" AND fecha = '{}'", rango.desde.iso()) } else { String::new() };
        let top: Vec<(String, String, String, i64, String)> = conn
            .prepare_cached(&format!(
                "SELECT MAX(titulo), MAX(artista), MAX(thumb), obra_id, MAX(video_id) FROM escuchas \
                 WHERE {columna} = ?1{extra}{condicion_top} \
                 GROUP BY obra_id ORDER BY COUNT(*) DESC, SUM(segundos_ef) DESC LIMIT 5"
            ))
            .and_then(|mut c| {
                c.query_map(params_from_iter(valores_top), |f| {
                    Ok((f.get(0)?, f.get(1)?, f.get(2)?, f.get(3)?, f.get::<_, Option<String>>(4)?.unwrap_or_default()))
                })?
                .collect()
            })
            .map_err(sql)?;
        let obras: Vec<Value> = top
            .iter()
            .map(|(titulo, artista, thumb, id, video)| {
                json!({ "titulo": titulo, "artista": artista, "thumb": thumb, "videoId": video,
                        "color": color_de(&format!("{id}:{titulo}")) })
            })
            .collect();
        let (obra, artista, thumb, obra_id, _) = top.into_iter().next().unwrap_or_default();
        let etiqueta = match escala {
            "dia" => format!("{clave} h"),
            "ano" => clave.get(5..7).and_then(|m| m.parse::<usize>().ok()).map_or(String::new(), |m| tiempo::mes_corto(m as u32)),
            _ => Fecha::parse(clave).map_or(String::new(), |f| f.dia.to_string()),
        };
        let pico = escala != "dia" && *segundos == maximo && con_musica.len() > 2 && *segundos >= media * 2 && *segundos >= 3600;
        if pico {
            let texto = match Fecha::parse(clave) {
                Some(f) if escala != "ano" => i18n::tf("El {0} más intenso: {1}", &[&tiempo::dia_nombre(f), &tiempo::duracion_texto(*segundos)]),
                _ => i18n::tf("El mes más intenso: {0}", &[&tiempo::duracion_texto(*segundos)]),
            };
            picos.push(json!({ "clave": clave, "segundos": segundos, "texto": texto }));
        }
        puntos.push(json!({
            "clave": clave,
            "etiqueta": etiqueta,
            "escuchas": escuchas,
            "segundos": segundos,
            "intensidad": *segundos as f64 / maximo as f64,
            "obra": obra,
            "artista": artista,
            "thumb": thumb,
            "color": color_de(&format!("{obra_id}:{obra}")),
            "movil": movil,
            "pico": pico,
            "obras": obras,
        }));
    }

    let primera = conn
        .query_row("SELECT MIN(fecha) FROM dias", [], |f| f.get::<_, Option<String>>(0))
        .ok()
        .flatten()
        .and_then(|f| Fecha::parse(&f));
    let mut out = json!({
        "escala": escala,
        "desde": rango.desde.iso(),
        "hasta": rango.hasta.iso(),
        "titulo": titulo,
        "anterior": anterior.iso(),
        "siguiente": if siguiente > hoy { String::new() } else { siguiente.iso() },
        "hoy": hoy.iso(),
        "totales": totales(conn, rango, &filtro)?.json(rango.dias()),
        "puntos": puntos,
        "picos": picos,
        "hitos": hitos_en(conn, rango)?,
        "huecos": huecos(conn, rango, hoy, primera)?,
        "sesiones": [],
    });
    match escala {
        "ano" => {
            // Calendario de calor del año (T-C): un valor por día con música.
            let mut consulta = conn
                .prepare_cached("SELECT fecha, segundos, color_top, thumb_top FROM dias WHERE fecha BETWEEN ?1 AND ?2 ORDER BY fecha")
                .map_err(sql)?;
            let dias: Vec<(String, i64, String, String)> = consulta
                .query_map(params_from_iter(rango.valores()), |f| {
                    Ok((f.get(0)?, f.get(1)?, f.get(2)?, f.get::<_, Option<String>>(3)?.unwrap_or_default()))
                })
                .map_err(sql)?
                .collect::<rusqlite::Result<_>>()
                .map_err(sql)?;
            let maximo = dias.iter().map(|d| d.1).max().unwrap_or(1).max(1);
            out["dias"] = Value::Array(
                dias.into_iter()
                    .map(|(fecha, segundos, color, thumb)| {
                        json!({ "fecha": fecha, "segundos": segundos, "intensidad": segundos as f64 / maximo as f64,
                                "color": color, "thumb": thumb })
                    })
                    .collect(),
            );
        }
        _ => {
            let filas = cargar(conn, &format!("fecha BETWEEN ?1 AND ?2{condicion}"), valores)?;
            let con_pistas = escala != "mes";
            out["sesiones"] = Value::Array(sesiones(filas).iter().map(|s| sesion_json(s, con_pistas)).collect());
        }
    }
    Ok(out)
}

/// Un día completo: sesiones con sus canciones, canción del día y horas.
pub fn dia(conn: &Connection, fecha_iso: &str, hoy: Fecha) -> Result<Value> {
    let fecha = Fecha::parse(fecha_iso).unwrap_or(hoy);
    let rango = Rango { desde: fecha, hasta: fecha };
    let filas = cargar(conn, "fecha = ?1", vec![texto(fecha.iso())])?;
    let mut horas = [0i64; 24];
    for fila in &filas {
        if fila.e.precision <= Precision::Intervalo {
            horas[fila.hora.min(23) as usize] += fila.e.segundos_efectivos() as i64;
        }
    }
    let nota: String = conn
        .query_row("SELECT texto FROM notas WHERE clave = ?1", [fecha.iso()], |f| f.get(0))
        .optional()
        .map_err(sql)?
        .unwrap_or_default();
    let siguiente = fecha.sumar_dias(1);
    Ok(json!({
        "fecha": fecha.iso(),
        "titulo": tiempo::fecha_larga(fecha),
        "anterior": fecha.sumar_dias(-1).iso(),
        "siguiente": if siguiente > hoy { String::new() } else { siguiente.iso() },
        "totales": totales(conn, rango, &Filtro::default())?.json(1),
        "cancionDelDia": cancion_del_dia_json(conn, &fecha.iso())?,
        "sesiones": sesiones(filas).iter().map(|s| sesion_json(s, true)).collect::<Vec<_>>(),
        "horas": horas,
        "nota": nota,
        "hitos": hitos_en(conn, rango)?,
    }))
}

// ---------------------------------------------------------------------------------------------
// Meses

/// Onda diaria de un mes normalizada a 0…1 (Río Cromático), con el color de cada día.
fn onda(conn: &Connection, anio: i32, mes: u32) -> Result<Vec<Value>> {
    let rango = Rango::mes(anio, mes);
    let mut consulta = conn
        .prepare_cached("SELECT fecha, segundos, color_top FROM dias WHERE fecha BETWEEN ?1 AND ?2")
        .map_err(sql)?;
    let dias: HashMap<String, (i64, String)> = consulta
        .query_map(params_from_iter(rango.valores()), |f| Ok((f.get::<_, String>(0)?, (f.get(1)?, f.get(2)?))))
        .map_err(sql)?
        .collect::<rusqlite::Result<_>>()
        .map_err(sql)?;
    let maximo = dias.values().map(|d| d.0).max().unwrap_or(1).max(1);
    Ok((1..=tiempo::dias_del_mes(anio, mes))
        .map(|dia| {
            let fecha = Fecha::new(anio, mes, dia).iso();
            let (segundos, color) = dias.get(&fecha).cloned().unwrap_or_default();
            json!({ "fecha": fecha, "valor": segundos as f64 / maximo as f64, "segundos": segundos, "color": color })
        })
        .collect())
}

/// Las doce portadas de mes de un año (R24) y los años con datos.
pub fn meses(conn: &Connection, anio: i32, hoy: Fecha) -> Result<Value> {
    let mut meses = Vec::new();
    let mut total = Totales::default();
    for mes in 1..=12u32 {
        let rango = Rango::mes(anio, mes);
        let t = totales(conn, rango, &Filtro::default())?;
        let top = top_obras(conn, rango, &Filtro::default(), 20)?;
        total.escuchas += t.escuchas;
        total.segundos += t.segundos;
        let futuro = rango.desde > hoy;
        meses.push(json!({
            "clave": rango.desde.clave_mes(),
            "mes": mes,
            "nombre": tiempo::mes_nombre(mes),
            "titulo": tiempo::mes_titulo(anio, mes),
            "escuchas": t.escuchas,
            "segundos": t.segundos,
            "horasTexto": tiempo::duracion_texto(t.segundos),
            "vacio": t.escuchas == 0,
            "futuro": futuro,
            "enCurso": rango.desde <= hoy && hoy <= rango.hasta,
            "mosaico": mosaico(&top),
            "colores": top.iter().map(|p| color_de(&format!("{}:{}", p.obra, p.titulo))).collect::<Vec<_>>(),
            "color": top.first().map(|p| color_de(&format!("{}:{}", p.obra, p.titulo))).unwrap_or_default(),
            "top": top.first().map(|p| json!({ "title": p.titulo, "artist": p.artista, "thumb": p.thumb, "videoId": p.video_id })),
            "onda": if t.escuchas == 0 { Vec::new() } else { onda(conn, anio, mes)?.into_iter().map(|d| d["valor"].clone()).collect() },
        }));
    }
    let mut consulta = conn.prepare_cached("SELECT DISTINCT substr(fecha, 1, 4) FROM dias ORDER BY 1").map_err(sql)?;
    let anios: Vec<i32> = consulta
        .query_map([], |f| f.get::<_, String>(0))
        .map_err(sql)?
        .flatten()
        .filter_map(|a| a.parse().ok())
        .collect();
    Ok(json!({
        "anio": anio,
        "anios": anios,
        "meses": meses,
        "totales": { "escuchas": total.escuchas, "segundos": total.segundos, "horasTexto": tiempo::duracion_texto(total.segundos) },
    }))
}

// ---------------------------------------------------------------------------------------------
// Recopilación mensual

/// Obsesión (R4): la canción con más escuchas concentradas en menos días.
fn obsesion(conn: &Connection, rango: Rango) -> Result<Value> {
    let mut consulta = conn
        .prepare_cached(
            "SELECT obra_id, MAX(titulo), MAX(artista), MAX(thumb), COALESCE(MAX(CASE WHEN video_id <> '' THEN video_id END), ''), \
             COUNT(*), COUNT(DISTINCT fecha) FROM escuchas WHERE fecha BETWEEN ?1 AND ?2 GROUP BY obra_id HAVING COUNT(*) >= 5",
        )
        .map_err(sql)?;
    let candidatas: Vec<(i64, String, String, String, String, i64, i64)> = consulta
        .query_map(params_from_iter(rango.valores()), |f| {
            Ok((f.get(0)?, f.get(1)?, f.get(2)?, f.get(3)?, f.get(4)?, f.get(5)?, f.get(6)?))
        })
        .map_err(sql)?
        .collect::<rusqlite::Result<_>>()
        .map_err(sql)?;
    // Puntuación: escuchas por día de escucha, ponderada por el total (24 en 3 días gana a 6 en 1).
    let mejor = candidatas.into_iter().max_by(|a, b| {
        let puntos = |c: &(i64, String, String, String, String, i64, i64)| (c.5 as f64).powi(2) / c.6.max(1) as f64;
        puntos(a).total_cmp(&puntos(b)).then(a.5.cmp(&b.5))
    });
    let Some((obra, titulo, artista, thumb, video_id, escuchas, dias)) = mejor else { return Ok(Value::Null) };
    let record: Option<(String, i64)> = conn
        .prepare_cached(
            "SELECT fecha, COUNT(*) FROM escuchas WHERE obra_id = ?1 AND fecha BETWEEN ?2 AND ?3 \
             GROUP BY fecha ORDER BY COUNT(*) DESC, fecha LIMIT 1",
        )
        .and_then(|mut c| c.query_row(params![obra, rango.desde.iso(), rango.hasta.iso()], |f| Ok((f.get(0)?, f.get(1)?))).optional())
        .map_err(sql)?;
    let (fecha_record, veces) = record.unwrap_or_default();
    Ok(json!({
        "title": titulo, "artist": artista, "thumb": thumb, "videoId": video_id,
        "escuchas": escuchas, "dias": dias,
        "record": { "fecha": fecha_record, "escuchas": veces },
        "texto": if dias == 1 { i18n::tf("{0} escuchas en 1 día", &[&escuchas.to_string()]) } else { i18n::tf("{0} escuchas en {1} días", &[&escuchas.to_string(), &dias.to_string()]) },
    }))
}

/// Descubrimiento (R5): el artista (o la canción) que suena por primera vez en el rango con más
/// escuchas. Solo cuenta si la historia ya existía antes del rango.
fn descubrimiento(conn: &Connection, rango: Rango) -> Result<Value> {
    let historia_previa: bool = conn
        .query_row("SELECT EXISTS(SELECT 1 FROM dias WHERE fecha < ?1)", [rango.desde.iso()], |f| f.get(0))
        .map_err(sql)?;
    if !historia_previa {
        return Ok(Value::Null);
    }
    let artista: Option<(String, String, i64, String)> = conn
        .prepare_cached(
            "SELECT MAX(e.artista), MAX(e.thumb), COUNT(*), p.primera FROM escuchas e \
             JOIN (SELECT artista_n, MIN(fecha) AS primera FROM escuchas GROUP BY artista_n) p ON p.artista_n = e.artista_n \
             WHERE e.fecha BETWEEN ?1 AND ?2 AND p.primera >= ?1 GROUP BY e.artista_n HAVING COUNT(*) >= 3 \
             ORDER BY COUNT(*) DESC LIMIT 1",
        )
        .and_then(|mut c| c.query_row(params_from_iter(rango.valores()), |f| Ok((f.get(0)?, f.get(1)?, f.get(2)?, f.get(3)?))).optional())
        .map_err(sql)?;
    if let Some((nombre, thumb, escuchas, primera)) = artista {
        let desde = Fecha::parse(&primera).map(tiempo::fecha_media).unwrap_or_default();
        return Ok(json!({
            "tipo": "artista", "nombre": nombre, "artist": nombre, "thumb": thumb, "escuchas": escuchas,
            "primera": primera, "texto": i18n::tf("Nuevo: {0} escuchas desde el {1}", &[&escuchas.to_string(), &desde]),
        }));
    }
    let cancion: Option<(String, String, String, String, i64, String)> = conn
        .prepare_cached(
            "SELECT MAX(e.titulo), MAX(e.artista), MAX(e.thumb), COALESCE(MAX(CASE WHEN e.video_id <> '' THEN e.video_id END), ''), \
             COUNT(*), p.primera FROM escuchas e \
             JOIN (SELECT obra_id, MIN(fecha) AS primera FROM escuchas GROUP BY obra_id) p ON p.obra_id = e.obra_id \
             WHERE e.fecha BETWEEN ?1 AND ?2 AND p.primera >= ?1 GROUP BY e.obra_id HAVING COUNT(*) >= 3 \
             ORDER BY COUNT(*) DESC LIMIT 1",
        )
        .and_then(|mut c| {
            c.query_row(params_from_iter(rango.valores()), |f| Ok((f.get(0)?, f.get(1)?, f.get(2)?, f.get(3)?, f.get(4)?, f.get(5)?)))
                .optional()
        })
        .map_err(sql)?;
    Ok(match cancion {
        Some((titulo, artista, thumb, video_id, escuchas, primera)) => json!({
            "tipo": "cancion", "nombre": titulo, "title": titulo, "artist": artista, "thumb": thumb, "videoId": video_id,
            "escuchas": escuchas, "primera": primera, "texto": i18n::tf("Nueva: {0} escuchas", &[&escuchas.to_string()]),
        }),
        None => Value::Null,
    })
}

/// El que volvió (R6): un artista que llevaba 90 días o más sin sonar y regresa con 5 escuchas
/// o más.
fn regreso(conn: &Connection, rango: Rango) -> Result<Value> {
    let inicio = tiempo::ts_de_local(rango.desde, 0, 0, 0);
    let artistas = top_artistas(conn, rango, 30)?;
    let mut mejor: Option<(Puesto, i64)> = None;
    for puesto in artistas.into_iter().filter(|p| p.escuchas >= 5) {
        let anterior: Option<i64> = conn
            .prepare_cached("SELECT MAX(inicio) FROM escuchas WHERE artista_n = ?1 AND fecha < ?2")
            .and_then(|mut c| c.query_row(params![puesto.artista_n, rango.desde.iso()], |f| f.get(0)))
            .map_err(sql)?;
        let Some(anterior) = anterior else { continue };
        let ausencia = (inicio - anterior) / 86_400;
        if ausencia >= 90 && mejor.as_ref().is_none_or(|(m, _)| puesto.escuchas > m.escuchas) {
            mejor = Some((puesto, ausencia));
        }
    }
    Ok(match mejor {
        Some((p, dias)) => json!({
            "artist": p.artista, "thumb": p.thumb, "escuchas": p.escuchas, "diasSinSonar": dias,
            "texto": i18n::tf("Vuelve tras {0} días sin sonar", &[&dias.to_string()]),
        }),
        None => Value::Null,
    })
}

/// Franjas del día (R11): madrugada 0–6, mañana 6–12, tarde 12–20, noche 20–24.
fn horario(conn: &Connection, rango: Rango) -> Result<(Value, [i64; 24])> {
    let mut reloj = [0i64; 24];
    let mut consulta = conn
        .prepare_cached("SELECT hora, SUM(segundos_ef) FROM escuchas WHERE fecha BETWEEN ?1 AND ?2 AND precision <= 1 GROUP BY hora")
        .map_err(sql)?;
    for fila in consulta.query_map(params_from_iter(rango.valores()), |f| Ok((f.get::<_, i64>(0)?, f.get::<_, i64>(1)?))).map_err(sql)? {
        let (hora, segundos) = fila.map_err(sql)?;
        reloj[hora.clamp(0, 23) as usize] += segundos;
    }
    let suma = |desde: usize, hasta: usize| reloj[desde..hasta].iter().sum::<i64>();
    let franjas = [
        ("madrugada", i18n::t("Madrugada"), suma(0, 6)),
        ("manana", i18n::t("Mañana"), suma(6, 12)),
        ("tarde", i18n::t("Tarde"), suma(12, 20)),
        ("noche", i18n::t("Noche"), suma(20, 24)),
    ];
    let dominante = franjas.iter().max_by_key(|f| f.2).filter(|f| f.2 > 0);
    Ok((
        json!({
            "madrugada": franjas[0].2, "manana": franjas[1].2, "tarde": franjas[2].2, "noche": franjas[3].2,
            "dominante": dominante.map_or("", |f| f.0), "etiqueta": dominante.map_or("", |f| f.1.as_str()),
        }),
        reloj,
    ))
}

/// Escuchas por dispositivo (R17, A13).
fn dispositivos(conn: &Connection, rango: Rango) -> Result<Vec<Value>> {
    let mut consulta = conn
        .prepare_cached(
            "SELECT dispositivo, COUNT(*), SUM(segundos_ef) FROM escuchas WHERE fecha BETWEEN ?1 AND ?2 \
             GROUP BY dispositivo ORDER BY COUNT(*) DESC",
        )
        .map_err(sql)?;
    let filas: Vec<(String, i64, i64)> = consulta
        .query_map(params_from_iter(rango.valores()), |f| Ok((f.get(0)?, f.get(1)?, f.get(2)?)))
        .map_err(sql)?
        .collect::<rusqlite::Result<_>>()
        .map_err(sql)?;
    let total = filas.iter().map(|f| f.1).sum::<i64>().max(1);
    Ok(filas
        .into_iter()
        .map(|(dispositivo, escuchas, segundos)| {
            let (etiqueta, icono) = almacen::dispositivo_etiqueta(&dispositivo);
    let etiqueta = i18n::t(etiqueta);
            json!({
                "dispositivo": dispositivo, "etiqueta": etiqueta, "icono": icono,
                "escuchas": escuchas, "segundos": segundos, "porcentaje": escuchas as f64 / total as f64,
            })
        })
        .collect())
}

fn puesto_cancion(i: usize, p: &Puesto, anterior: &HashMap<String, usize>) -> Value {
    json!({
        "pos": i + 1, "title": p.titulo, "artist": p.artista, "album": p.album, "thumb": p.thumb, "videoId": p.video_id,
        "duration": p.duracion, "escuchas": p.escuchas, "segundos": p.segundos, "delta": delta(&p.obra.to_string(), i + 1, anterior),
    })
}

/// Recopilación de un mes (`AAAA-MM`): R1–R9, R11, R17, R18 y la onda del Río Cromático.
pub fn resumen_mes(conn: &Connection, anio_mes: &str, hoy: Fecha) -> Result<Value> {
    let base = Fecha::parse(anio_mes).unwrap_or(hoy);
    let rango = Rango::mes(base.anio, base.mes);
    let previo = rango.desde.sumar_meses(-1);
    let rango_previo = Rango::mes(previo.anio, previo.mes);
    let filtro = Filtro::default();
    let t = totales(conn, rango, &filtro)?;
    let t_previo = totales(conn, rango_previo, &filtro)?;

    let top = top_obras(conn, rango, &filtro, 25)?;
    let top_previo = top_obras(conn, rango_previo, &filtro, 10)?;
    let puestos_previos: HashMap<String, usize> = top_previo.iter().enumerate().map(|(i, p)| (p.obra.to_string(), i + 1)).collect();
    let artistas = top_artistas(conn, rango, 10)?;
    let artistas_previos = top_artistas(conn, rango_previo, 30)?;
    let puestos_artistas: HashMap<String, usize> =
        artistas_previos.iter().enumerate().map(|(i, p)| (p.artista_n.clone(), i + 1)).collect();
    let segundos_previos: HashMap<String, i64> = artistas_previos.iter().map(|p| (p.artista_n.clone(), p.segundos)).collect();

    // Quién sube y quién cae (por tiempo escuchado frente al mes anterior).
    let mut cambios: Vec<(i64, &Puesto)> =
        artistas.iter().map(|p| (p.segundos - segundos_previos.get(&p.artista_n).copied().unwrap_or(0), p)).collect();
    cambios.sort_by_key(|c| -c.0);
    let suben: Vec<Value> = cambios.iter().filter(|c| c.0 > 0).take(3).map(|(d, p)| json!({ "artist": p.artista, "deltaSegundos": d })).collect();
    let actuales: HashSet<&str> = artistas.iter().map(|p| p.artista_n.as_str()).collect();
    let mut caen: Vec<Value> = artistas_previos
        .iter()
        .take(10)
        .filter(|p| !actuales.contains(p.artista_n.as_str()))
        .take(3)
        .map(|p| json!({ "artist": p.artista, "deltaSegundos": -p.segundos }))
        .collect();
    if caen.is_empty() {
        caen = cambios.iter().rev().filter(|c| c.0 < 0).take(3).map(|(d, p)| json!({ "artist": p.artista, "deltaSegundos": d })).collect();
    }

    // Hace un año (R8).
    let hace_un_ano = {
        let rango_ano = Rango::mes(base.anio - 1, base.mes);
        let t_ano = totales(conn, rango_ano, &filtro)?;
        if t_ano.escuchas == 0 {
            Value::Null
        } else {
            let top_ano = top_obras(conn, rango_ano, &filtro, 1)?;
            json!({
                "clave": rango_ano.desde.clave_mes(), "segundos": t_ano.segundos, "escuchas": t_ano.escuchas,
                "top": top_ano.first().map(|p| json!({ "title": p.titulo, "artist": p.artista, "thumb": p.thumb, "videoId": p.video_id })),
            })
        }
    };
    let (horario, _) = horario(conn, rango)?;
    let por_dispositivo = dispositivos(conn, rango)?;
    let app: i64 = conn
        .query_row(
            "SELECT COUNT(*) FROM escuchas WHERE fecha BETWEEN ?1 AND ?2 AND (fuentes & 1) <> 0",
            params_from_iter(rango.valores()),
            |f| f.get(0),
        )
        .map_err(sql)?;
    let movil: i64 = por_dispositivo.iter().filter(|d| d["dispositivo"] == "movil").map(|d| d["escuchas"].as_i64().unwrap_or(0)).sum();
    let nota: String = conn
        .query_row("SELECT texto FROM notas WHERE clave = ?1", [rango.desde.clave_mes()], |f| f.get(0))
        .optional()
        .map_err(sql)?
        .unwrap_or_default();
    let delta_segundos = t.segundos - t_previo.segundos;
    Ok(json!({
        "clave": rango.desde.clave_mes(),
        "titulo": tiempo::mes_titulo(base.anio, base.mes),
        "nombreMes": tiempo::mes_nombre(base.mes),
        "anio": base.anio,
        "cerrado": rango.hasta < hoy,
        "vacio": t.escuchas == 0,
        "portada": {
            "mosaico": mosaico(&top),
            "colores": top.iter().take(4).map(|p| color_de(&format!("{}:{}", p.obra, p.titulo))).collect::<Vec<_>>(),
        },
        "totales": t.json(rango.dias()),
        "topCanciones": top.iter().take(10).enumerate().map(|(i, p)| puesto_cancion(i, p, &puestos_previos)).collect::<Vec<_>>(),
        "topArtistas": artistas.iter().enumerate().map(|(i, p)| json!({
            "pos": i + 1, "artist": p.artista, "thumb": p.thumb, "escuchas": p.escuchas, "segundos": p.segundos,
            "delta": delta(&p.artista_n, i + 1, &puestos_artistas),
        })).collect::<Vec<_>>(),
        "topAlbumes": top_albumes(conn, rango, 10)?,
        "obsesion": obsesion(conn, rango)?,
        "descubrimiento": descubrimiento(conn, rango)?,
        "regreso": regreso(conn, rango)?,
        "comparativa": {
            "anterior": rango_previo.desde.clave_mes(),
            "segundos": t_previo.segundos,
            "deltaSegundos": delta_segundos,
            "deltaPorcentaje": if t_previo.segundos > 0 { json!(delta_segundos as f64 / t_previo.segundos as f64) } else { Value::Null },
            "escuchas": t_previo.escuchas,
            "deltaEscuchas": t.escuchas - t_previo.escuchas,
            "nuevasEnTop": top.iter().take(10).filter(|p| !puestos_previos.contains_key(&p.obra.to_string()))
                .map(|p| json!({ "title": p.titulo, "artist": p.artista })).collect::<Vec<_>>(),
            "suben": suben,
            "caen": caen,
        },
        "haceUnAno": hace_un_ano,
        "horario": horario,
        "origen": { "app": app, "movil": movil, "porDispositivo": por_dispositivo },
        "nota": nota,
        "onda": onda(conn, base.anio, base.mes)?,
        "reproducibles": top.iter().filter(|p| !p.video_id.is_empty()).count(),
    }))
}

// ---------------------------------------------------------------------------------------------
// Patrones

/// Escritura de un título: `japones` (con kana), `coreano`, `kanji` (solo ideogramas),
/// `latino` u `otro`.
pub fn escritura(texto: &str) -> &'static str {
    let (mut kana, mut hangul, mut han, mut latino, mut otras) = (0, 0, 0, 0, 0);
    for c in texto.chars().filter(|c| c.is_alphabetic()) {
        match c as u32 {
            0x3040..=0x30FF | 0x31F0..=0x31FF | 0xFF66..=0xFF9F => kana += 1,
            0xAC00..=0xD7AF | 0x1100..=0x11FF | 0x3130..=0x318F => hangul += 1,
            0x4E00..=0x9FFF | 0x3400..=0x4DBF => han += 1,
            0..=0x24F => latino += 1,
            _ => otras += 1,
        }
    }
    if kana > 0 {
        "japones"
    } else if hangul > 0 {
        "coreano"
    } else if han > 0 {
        "kanji"
    } else if latino > 0 {
        "latino"
    } else if otras > 0 {
        "otro"
    } else {
        "latino"
    }
}

fn escritura_etiqueta(clave: &str) -> String {
    match clave {
        "japones" => i18n::t("Japonés"),
        "coreano" => i18n::t("Coreano"),
        "kanji" => i18n::t("Kanji (japonés o chino)"),
        "latino" => i18n::t("Alfabeto latino"),
        _ => i18n::t("Otros alfabetos"),
    }
}

/// Idiomas y escrituras (A14). Los títulos solo con kanji de un artista que también tiene
/// títulos con kana cuentan como japonés.
fn idiomas(conn: &Connection, rango: Rango) -> Result<Vec<Value>> {
    let mut consulta = conn
        .prepare_cached("SELECT titulo, artista_n, COUNT(*) FROM escuchas WHERE fecha BETWEEN ?1 AND ?2 GROUP BY titulo, artista_n")
        .map_err(sql)?;
    let filas: Vec<(String, String, i64)> = consulta
        .query_map(params_from_iter(rango.valores()), |f| Ok((f.get(0)?, f.get(1)?, f.get(2)?)))
        .map_err(sql)?
        .collect::<rusqlite::Result<_>>()
        .map_err(sql)?;
    let japoneses: HashSet<&str> = filas.iter().filter(|f| escritura(&f.0) == "japones").map(|f| f.1.as_str()).collect();
    let mut cuenta: BTreeMap<&'static str, i64> = BTreeMap::new();
    for (titulo, artista, n) in &filas {
        let mut clave = escritura(titulo);
        if clave == "kanji" && (japoneses.contains(artista.as_str()) || escritura(artista) == "japones") {
            clave = "japones";
        }
        *cuenta.entry(clave).or_default() += n;
    }
    let total = cuenta.values().sum::<i64>().max(1);
    let mut out: Vec<(&str, i64)> = cuenta.into_iter().collect();
    out.sort_by_key(|c| -c.1);
    Ok(out
        .into_iter()
        .map(|(clave, n)| json!({ "escritura": clave, "etiqueta": escritura_etiqueta(clave), "escuchas": n, "porcentaje": n as f64 / total as f64 }))
        .collect())
}

/// Rachas de días seguidos en una lista de fechas ordenadas: `(longitud, desde, hasta)`.
fn rachas(fechas: &[Fecha]) -> Vec<(i64, Fecha, Fecha)> {
    let mut out = Vec::new();
    let mut inicio: Option<(Fecha, Fecha)> = None;
    for &fecha in fechas {
        inicio = match inicio {
            Some((desde, hasta)) if fecha.dias() == hasta.dias() + 1 => Some((desde, fecha)),
            Some((desde, hasta)) if fecha == hasta => Some((desde, hasta)),
            Some((desde, hasta)) => {
                out.push((hasta.dias() - desde.dias() + 1, desde, hasta));
                Some((fecha, fecha))
            }
            None => Some((fecha, fecha)),
        };
    }
    if let Some((desde, hasta)) = inicio {
        out.push((hasta.dias() - desde.dias() + 1, desde, hasta));
    }
    out
}

fn fechas_con_musica(conn: &Connection, rango: Rango) -> Result<Vec<Fecha>> {
    let mut consulta = conn.prepare_cached("SELECT fecha FROM dias WHERE fecha BETWEEN ?1 AND ?2 ORDER BY fecha").map_err(sql)?;
    let filas = consulta.query_map(params_from_iter(rango.valores()), |f| f.get::<_, String>(0)).map_err(sql)?;
    Ok(filas.flatten().filter_map(|f| Fecha::parse(&f)).collect())
}

/// Rachas (A4): días seguidos con música y la racha más larga de un artista.
fn rachas_json(conn: &Connection, rango: Rango, hoy: Fecha) -> Result<Value> {
    // Las dos, con todo el historial y no solo el rango: una racha que empezó el año pasado sigue siendo la
    // misma, y son las que dice «Hoy».
    let desde = memoria::primera_fecha(conn)?.unwrap_or(hoy);
    let todas = rachas(&fechas_con_musica(conn, Rango { desde, hasta: hoy })?);
    let maxima = todas.iter().max_by_key(|r| (r.0, r.2)).copied();
    let actual = todas.last().filter(|r| r.2.dias() >= hoy.dias() - 1).map_or(0, |r| r.0);
    let mut consulta = conn
        .prepare_cached("SELECT artista_n, MAX(artista), fecha FROM escuchas WHERE fecha BETWEEN ?1 AND ?2 GROUP BY artista_n, fecha ORDER BY artista_n, fecha")
        .map_err(sql)?;
    let filas: Vec<(String, String, String)> = consulta
        .query_map(params_from_iter(rango.valores()), |f| Ok((f.get(0)?, f.get(1)?, f.get(2)?)))
        .map_err(sql)?
        .collect::<rusqlite::Result<_>>()
        .map_err(sql)?;
    let mut por_artista: BTreeMap<&str, (String, Vec<Fecha>)> = BTreeMap::new();
    for (clave, nombre, fecha) in &filas {
        let entrada = por_artista.entry(clave.as_str()).or_insert_with(|| (nombre.clone(), Vec::new()));
        if let Some(fecha) = Fecha::parse(fecha) {
            entrada.1.push(fecha);
        }
    }
    let artista = por_artista
        .values()
        .filter_map(|(nombre, fechas)| rachas(fechas).into_iter().max_by_key(|r| r.0).map(|r| (nombre, r)))
        .max_by_key(|(_, r)| (r.0, r.2));
    Ok(json!({
        "actual": actual,
        "maxima": maxima.map_or(0, |r| r.0),
        "maximaDesde": maxima.map(|r| r.1.iso()),
        "maximaHasta": maxima.map(|r| r.2.iso()),
        "artista": artista.map(|(nombre, r)| json!({ "artist": nombre, "dias": r.0, "desde": r.1.iso(), "hasta": r.2.iso() })),
    }))
}

/// Patrones de un rango (`todo`, `ano:2026`, `mes:2026-11`, `90d`): A1, A2, A4–A7, A13, A14 y los
/// estratos de artistas por mes (T-D).
pub fn patrones(conn: &Connection, rango_texto: &str, hoy: Fecha) -> Result<Value> {
    let rango = Rango::de_texto(conn, rango_texto, hoy);
    let (_, reloj) = horario(conn, rango)?;
    let maximo_reloj = reloj.iter().copied().max().unwrap_or(1).max(1);
    // A2: mapa de calor día de la semana × hora.
    let mut calor = [[0i64; 24]; 7];
    let mut consulta = conn
        .prepare_cached("SELECT dow, hora, SUM(segundos_ef) FROM escuchas WHERE fecha BETWEEN ?1 AND ?2 AND precision <= 1 GROUP BY dow, hora")
        .map_err(sql)?;
    for fila in consulta
        .query_map(params_from_iter(rango.valores()), |f| Ok((f.get::<_, i64>(0)?, f.get::<_, i64>(1)?, f.get::<_, i64>(2)?)))
        .map_err(sql)?
    {
        let (dow, hora, segundos) = fila.map_err(sql)?;
        calor[dow.clamp(0, 6) as usize][hora.clamp(0, 23) as usize] += segundos;
    }
    let calor_max = calor.iter().flatten().copied().max().unwrap_or(0);

    // A5: fidelidad.
    let mut consulta = conn
        .prepare_cached("SELECT artista_n, MAX(artista), mes FROM escuchas WHERE fecha BETWEEN ?1 AND ?2 GROUP BY artista_n, mes")
        .map_err(sql)?;
    let filas: Vec<(String, String, String)> = consulta
        .query_map(params_from_iter(rango.valores()), |f| Ok((f.get(0)?, f.get(1)?, f.get(2)?)))
        .map_err(sql)?
        .collect::<rusqlite::Result<_>>()
        .map_err(sql)?;
    let mut meses_artista: BTreeMap<&str, (String, Vec<Fecha>)> = BTreeMap::new();
    for (clave, nombre, mes) in &filas {
        let entrada = meses_artista.entry(clave.as_str()).or_insert_with(|| (nombre.clone(), Vec::new()));
        if let Some(fecha) = Fecha::parse(mes) {
            entrada.1.push(fecha);
        }
    }
    let mut fieles: Vec<(i64, String)> = meses_artista
        .values()
        .map(|(nombre, meses)| {
            // Meses seguidos: se pasan a «días» consecutivos para reutilizar `rachas`.
            let indices: Vec<Fecha> = meses.iter().map(|m| Fecha::de_dias((m.anio * 12 + m.mes as i32) as i64)).collect();
            (rachas(&indices).into_iter().map(|r| r.0).max().unwrap_or(0), nombre.clone())
        })
        .collect();
    fieles.sort_by(|a, b| b.0.cmp(&a.0).then(a.1.cmp(&b.1)));
    let t = totales(conn, rango, &Filtro::default())?;
    let top10: i64 = top_obras(conn, rango, &Filtro::default(), 10)?.iter().map(|p| p.escuchas).sum();

    // A6: saltos por contexto (solo esta app sabe si se saltó).
    let mut consulta = conn
        .prepare_cached(
            "SELECT contexto, COUNT(*), SUM(saltada) FROM escuchas WHERE fecha BETWEEN ?1 AND ?2 AND (fuentes & 1) <> 0 \
             GROUP BY contexto ORDER BY COUNT(*) DESC",
        )
        .map_err(sql)?;
    let saltos: Vec<(String, i64, i64)> = consulta
        .query_map(params_from_iter(rango.valores()), |f| Ok((f.get(0)?, f.get(1)?, f.get(2)?)))
        .map_err(sql)?
        .collect::<rusqlite::Result<_>>()
        .map_err(sql)?;
    let (locales, saltadas) = saltos.iter().fold((0, 0), |(a, b), s| (a + s.1, b + s.2));
    let mas_saltada: Option<(String, String, i64)> = conn
        .prepare_cached(
            "SELECT MAX(titulo), MAX(artista), SUM(saltada) FROM escuchas WHERE fecha BETWEEN ?1 AND ?2 AND (fuentes & 1) <> 0 \
             GROUP BY obra_id HAVING SUM(saltada) > 0 ORDER BY SUM(saltada) DESC LIMIT 1",
        )
        .and_then(|mut c| c.query_row(params_from_iter(rango.valores()), |f| Ok((f.get(0)?, f.get(1)?, f.get(2)?))).optional())
        .map_err(sql)?;

    // A7: diversidad (entropía de artistas) y novedad.
    let artistas = top_artistas(conn, rango, 100_000)?;
    let total_artistas: i64 = artistas.iter().map(|p| p.escuchas).sum::<i64>().max(1);
    let entropia: f64 = artistas
        .iter()
        .map(|p| {
            let q = p.escuchas as f64 / total_artistas as f64;
            -q * q.ln()
        })
        .sum();
    let entropia_norm = if artistas.len() > 1 { entropia / (artistas.len() as f64).ln() } else { 0.0 };
    let nuevas: i64 = conn
        .query_row(
            "SELECT COUNT(*) FROM escuchas e JOIN (SELECT obra_id, MIN(fecha) AS primera FROM escuchas GROUP BY obra_id) p \
             ON p.obra_id = e.obra_id WHERE e.fecha BETWEEN ?1 AND ?2 AND p.primera >= ?1",
            params_from_iter(rango.valores()),
            |f| f.get(0),
        )
        .map_err(sql)?;
    let nuevas = nuevas as f64 / t.escuchas.max(1) as f64;
    let perfil = if nuevas >= 0.35 {
        i18n::t("Explorador")
    } else if nuevas < 0.15 {
        i18n::t("Zona de confort")
    } else {
        i18n::t("Equilibrado")
    };

    // T-D: estratos de los seis artistas con más tiempo, mes a mes.
    let seis: Vec<Puesto> = {
        let mut por_tiempo = artistas.clone();
        por_tiempo.sort_by_key(|p| -p.segundos);
        por_tiempo.truncate(6);
        por_tiempo
    };
    let mut meses_rango = Vec::new();
    let mut mes = rango.desde.inicio_mes();
    while mes <= rango.hasta && meses_rango.len() < 36 {
        meses_rango.push(mes.clave_mes());
        mes = mes.sumar_meses(1);
    }
    let mut estratos = Vec::new();
    for puesto in &seis {
        let mut consulta = conn
            .prepare_cached("SELECT mes, SUM(segundos_ef) FROM escuchas WHERE artista_n = ?1 AND fecha BETWEEN ?2 AND ?3 GROUP BY mes")
            .map_err(sql)?;
        let por_mes: HashMap<String, i64> = consulta
            .query_map(params![puesto.artista_n, rango.desde.iso(), rango.hasta.iso()], |f| Ok((f.get(0)?, f.get(1)?)))
            .map_err(sql)?
            .collect::<rusqlite::Result<_>>()
            .map_err(sql)?;
        estratos.push(json!({
            "artist": puesto.artista,
            "color": color_de(&puesto.artista_n),
            "valores": meses_rango.iter().map(|m| por_mes.get(m).copied().unwrap_or(0)).collect::<Vec<_>>(),
        }));
    }

    Ok(json!({
        "rango": rango_texto,
        "desde": rango.desde.iso(),
        "hasta": rango.hasta.iso(),
        "totales": t.json(rango.dias()),
        "reloj": reloj,
        "relojNorm": reloj.iter().map(|s| *s as f64 / maximo_reloj as f64).collect::<Vec<_>>(),
        "calor": calor,
        "calorMax": calor_max,
        "rachas": rachas_json(conn, rango, hoy)?,
        "fidelidad": {
            "artistas": fieles.iter().take(5).map(|(meses, nombre)| json!({ "artist": nombre, "meses": meses })).collect::<Vec<_>>(),
            "top10Porcentaje": top10 as f64 / t.escuchas.max(1) as f64,
        },
        "saltos": {
            "total": saltadas as f64 / locales.max(1) as f64,
            "escuchasMedidas": locales,
            "porContexto": saltos.iter().map(|(contexto, n, s)| json!({
                "contexto": contexto, "etiqueta": contexto_etiqueta(contexto), "escuchas": n, "saltadas": s,
                "porcentaje": *s as f64 / (*n).max(1) as f64,
            })).collect::<Vec<_>>(),
            "masSaltada": mas_saltada.map(|(titulo, artista, n)| json!({ "title": titulo, "artist": artista, "saltos": n })),
        },
        "diversidad": {
            "entropia": entropia,
            "entropiaNorm": entropia_norm,
            "artistas": artistas.len(),
            "nuevas": nuevas,
            "conocidas": 1.0 - nuevas,
            "perfil": perfil,
        },
        "dispositivos": dispositivos(conn, rango)?,
        "idiomas": idiomas(conn, rango)?,
        "estratos": { "meses": meses_rango, "artistas": estratos },
    }))
}

// ---------------------------------------------------------------------------------------------
// Hitos y memoria

#[derive(Clone, Debug)]
struct Hito {
    fecha: String,
    tipo: &'static str,
    titulo: String,
    detalle: String,
    thumb: String,
    video_id: String,
}

impl Hito {
    fn json(&self) -> Value {
        json!({
            "fecha": self.fecha, "tipo": self.tipo, "titulo": self.titulo, "detalle": self.detalle,
            "thumb": self.thumb, "videoId": self.video_id,
        })
    }
}

/// Todos los hitos (M4, L6): escuchas 50/100/500/1000 de una canción, 100/500/1000/5000 de un
/// artista, artistas descubiertos, horas acumuladas y rachas de 7 días o más.
fn hitos_todos(conn: &Connection) -> Result<Vec<Hito>> {
    let mut out = Vec::new();
    let fecha_de = |inicio: i64, desfase: i32| tiempo::local(inicio, desfase).fecha.iso();
    let mut consulta = conn
        .prepare_cached(
            "SELECT n, inicio, desfase, titulo, artista, thumb, video_id FROM (SELECT inicio, desfase, titulo, artista, thumb, \
             video_id, ROW_NUMBER() OVER (PARTITION BY obra_id ORDER BY inicio) AS n FROM escuchas) WHERE n IN (50, 100, 500, 1000)",
        )
        .map_err(sql)?;
    for fila in consulta
        .query_map([], |f| {
            Ok((f.get::<_, i64>(0)?, f.get::<_, i64>(1)?, f.get::<_, i32>(2)?, f.get::<_, String>(3)?, f.get::<_, String>(4)?, f.get::<_, String>(5)?, f.get::<_, String>(6)?))
        })
        .map_err(sql)?
    {
        let (n, inicio, desfase, titulo, artista, thumb, video_id) = fila.map_err(sql)?;
        out.push(Hito { fecha: fecha_de(inicio, desfase), tipo: "trophy", titulo: format!("{n} escuchas de «{titulo}»"), detalle: artista, thumb, video_id });
    }
    let mut consulta = conn
        .prepare_cached(
            "SELECT n, inicio, desfase, artista, thumb FROM (SELECT inicio, desfase, artista, thumb, \
             ROW_NUMBER() OVER (PARTITION BY artista_n ORDER BY inicio) AS n FROM escuchas) WHERE n IN (100, 500, 1000, 5000)",
        )
        .map_err(sql)?;
    for fila in consulta
        .query_map([], |f| Ok((f.get::<_, i64>(0)?, f.get::<_, i64>(1)?, f.get::<_, i32>(2)?, f.get::<_, String>(3)?, f.get::<_, String>(4)?)))
        .map_err(sql)?
    {
        let (n, inicio, desfase, artista, thumb) = fila.map_err(sql)?;
        out.push(Hito { fecha: fecha_de(inicio, desfase), tipo: "trophy", titulo: format!("{n} escuchas de {artista}"), detalle: String::new(), thumb, video_id: String::new() });
    }
    // Artistas descubiertos (con 10 escuchas o más en total), salvo los de la primera semana de
    // la historia, que lo serían todos.
    let primera: Option<String> = conn.query_row("SELECT MIN(fecha) FROM dias", [], |f| f.get(0)).optional().map_err(sql)?.flatten();
    if let Some(primera) = primera.and_then(|f| Fecha::parse(&f)) {
        let mut consulta = conn
            .prepare_cached(
                "SELECT MIN(fecha), MAX(artista), MAX(thumb), COUNT(*) FROM escuchas GROUP BY artista_n HAVING COUNT(*) >= 10 AND MIN(fecha) > ?1",
            )
            .map_err(sql)?;
        for fila in consulta
            .query_map([primera.sumar_dias(7).iso()], |f| Ok((f.get::<_, String>(0)?, f.get::<_, String>(1)?, f.get::<_, String>(2)?, f.get::<_, i64>(3)?)))
            .map_err(sql)?
        {
            let (fecha, artista, thumb, total) = fila.map_err(sql)?;
            out.push(Hito { fecha, tipo: "star", titulo: format!("Descubres a {artista}"), detalle: format!("{total} escuchas desde entonces"), thumb, video_id: String::new() });
        }
    }
    // Horas acumuladas.
    let mut consulta = conn.prepare_cached("SELECT fecha, segundos FROM dias ORDER BY fecha").map_err(sql)?;
    let dias: Vec<(String, i64)> = consulta.query_map([], |f| Ok((f.get(0)?, f.get(1)?))).map_err(sql)?.collect::<rusqlite::Result<_>>().map_err(sql)?;
    let mut acumulado = 0;
    let mut umbrales = [100i64, 250, 500, 1000, 2000, 5000].into_iter().peekable();
    for (fecha, segundos) in &dias {
        acumulado += segundos;
        while let Some(&umbral) = umbrales.peek() {
            if acumulado < umbral * 3600 {
                break;
            }
            out.push(Hito { fecha: fecha.clone(), tipo: "clock", titulo: format!("{umbral} horas de música"), detalle: String::new(), thumb: String::new(), video_id: String::new() });
            umbrales.next();
        }
    }
    // Rachas de una semana o más.
    let fechas: Vec<Fecha> = dias.iter().filter_map(|(f, _)| Fecha::parse(f)).collect();
    for (largo, desde, hasta) in rachas(&fechas).into_iter().filter(|r| r.0 >= 7) {
        out.push(Hito {
            fecha: hasta.iso(),
            tipo: "flame",
            titulo: format!("Racha de {largo} días seguidos con música"),
            detalle: format!("Desde el {}", tiempo::fecha_media_es(desde)),
            thumb: String::new(),
            video_id: String::new(),
        });
    }
    out.sort_by(|a, b| b.fecha.cmp(&a.fecha).then(a.titulo.cmp(&b.titulo)));
    Ok(out)
}

/// Todos los hitos en JSON, guardados hechos en `resumenes` (clave `hitos`; se borra al indexar
/// escuchas nuevas): recorrer toda la historia con funciones de ventana cuesta ~200 ms con
/// 100 000 escuchas y la línea los pide en cada carga.
fn hitos_guardados(conn: &Connection) -> Result<Vec<Value>> {
    let guardado: Option<String> =
        conn.query_row("SELECT json FROM resumenes WHERE clave = 'hitos'", [], |f| f.get(0)).optional().map_err(sql)?;
    if let Some(lista) = guardado.and_then(|t| serde_json::from_str(&t).ok()) {
        return Ok(lista);
    }
    let lista: Vec<Value> = hitos_todos(conn)?.iter().map(Hito::json).collect();
    conn.execute(
        "INSERT OR REPLACE INTO resumenes (clave, json, calculado) VALUES ('hitos', ?1, ?2)",
        params![Value::Array(lista.clone()).to_string(), tiempo::ahora()],
    )
    .map_err(sql)?;
    Ok(lista)
}

/// Un hito guardado (siempre en español: `sellos` lee su título) en el idioma de la interfaz.
fn traduce_hito(mut hito: Value) -> Value {
    if i18n::current() == i18n::Lang::Es {
        return hito;
    }
    let titulo = hito["titulo"].as_str().unwrap_or_default();
    let traducido = if let Some((n, que)) = titulo.split_once(" escuchas de ") {
        i18n::tf("{0} escuchas de {1}", &[n, que])
    } else if let Some(artista) = titulo.strip_prefix("Descubres a ") {
        i18n::tf("Descubres a {0}", &[artista])
    } else if let Some(horas) = titulo.strip_suffix(" horas de música") {
        i18n::tf("{0} horas de música", &[horas])
    } else if let Some(dias) = titulo.strip_prefix("Racha de ").and_then(|t| t.strip_suffix(" días seguidos con música")) {
        i18n::tf("Racha de {0} días seguidos con música", &[dias])
    } else {
        titulo.to_owned()
    };
    let detalle = hito["detalle"].as_str().unwrap_or_default();
    let detallado = if let Some(n) = detalle.strip_suffix(" escuchas desde entonces") {
        i18n::tf("{0} escuchas desde entonces", &[n])
    } else if let Some(fecha) = detalle.strip_prefix("Desde el ").and_then(tiempo::parse_media_es) {
        i18n::tf("Desde el {0}", &[&tiempo::fecha_media(fecha)])
    } else {
        detalle.to_owned()
    };
    hito["titulo"] = json!(traducido);
    hito["detalle"] = json!(detallado);
    hito
}

fn hitos_en(conn: &Connection, rango: Rango) -> Result<Vec<Value>> {
    let (desde, hasta) = (rango.desde.iso(), rango.hasta.iso());
    Ok(hitos_guardados(conn)?
        .into_iter()
        .filter(|h| h["fecha"].as_str().is_some_and(|f| f >= desde.as_str() && f <= hasta.as_str()))
        .map(traduce_hito)
        .collect())
}

/// Hitos y memoria: «Tal día como hoy» (M1), hitos (M4), canción del día (M8) y cápsula del
/// tiempo (M9).
pub fn hitos(conn: &Connection, hoy: Fecha) -> Result<Value> {
    let mut tal_dia = Vec::new();
    for anos in 1..=10 {
        let fecha = Fecha::new(hoy.anio - anos, hoy.mes, hoy.dia);
        let dia: Option<(i64, i64)> = conn
            .query_row("SELECT escuchas, segundos FROM dias WHERE fecha = ?1", [fecha.iso()], |f| Ok((f.get(0)?, f.get(1)?)))
            .optional()
            .map_err(sql)?;
        if let Some((escuchas, segundos)) = dia {
            tal_dia.push(json!({
                "haceAnos": anos,
                "etiqueta": if anos == 1 { i18n::t("Hace 1 año") } else { i18n::tf("Hace {0} años", &[&anos.to_string()]) },
                "fecha": fecha.iso(), "titulo": tiempo::fecha_larga(fecha),
                "escuchas": escuchas, "segundos": segundos,
                "cancion": cancion_del_dia_json(conn, &fecha.iso())?,
            }));
        }
    }
    let hace_un_mes = hoy.sumar_meses(-1);
    let mes: Option<(i64, i64)> = conn
        .query_row("SELECT escuchas, segundos FROM dias WHERE fecha = ?1", [hace_un_mes.iso()], |f| Ok((f.get(0)?, f.get(1)?)))
        .optional()
        .map_err(sql)?;
    // Cápsula del tiempo: muy escuchada hace un año (±1 mes) y olvidada desde hace 4 meses.
    let ahora = tiempo::ts_de_local(hoy, 12, 0, 0);
    let mut consulta = conn
        .prepare_cached(
            "SELECT MAX(titulo), MAX(artista), MAX(thumb), COALESCE(MAX(CASE WHEN video_id <> '' THEN video_id END), ''), \
             SUM(CASE WHEN inicio BETWEEN ?1 AND ?2 THEN 1 ELSE 0 END) AS entonces, MAX(inicio) AS ultima FROM escuchas \
             GROUP BY obra_id HAVING entonces >= 5 AND ultima < ?3 ORDER BY entonces DESC LIMIT 6",
        )
        .map_err(sql)?;
    let capsula: Vec<Value> = consulta
        .query_map(params![ahora - 395 * 86_400, ahora - 335 * 86_400, ahora - 120 * 86_400], |f| {
            let ultima: i64 = f.get(5)?;
            let fecha = tiempo::local(ultima, 0).fecha;
            Ok(json!({
                "title": f.get::<_, String>(0)?, "artist": f.get::<_, String>(1)?, "thumb": f.get::<_, String>(2)?,
                "videoId": f.get::<_, String>(3)?, "escuchasEntonces": f.get::<_, i64>(4)?, "ultimaVez": fecha.iso(),
                "texto": i18n::tf("¿La recuerdas? No suena desde el {0}", &[&tiempo::fecha_media(fecha)]),
            }))
        })
        .map_err(sql)?
        .collect::<rusqlite::Result<_>>()
        .map_err(sql)?;
    Ok(json!({
        "hoy": hoy.iso(),
        "talDiaComoHoy": tal_dia,
        "haceUnMes": mes.map(|(escuchas, segundos)| json!({
            "fecha": hace_un_mes.iso(), "titulo": tiempo::fecha_larga(hace_un_mes), "escuchas": escuchas, "segundos": segundos,
        })),
        "cancionDelDia": cancion_del_dia_json(conn, &hoy.iso())?,
        "hitos": hitos_guardados(conn)?.into_iter().take(60).map(traduce_hito).collect::<Vec<_>>(),
        "capsula": capsula,
    }))
}

// ---------------------------------------------------------------------------------------------
// Tu año

/// «Tu año» (R22), una Travesía por el río: el `cauce` de los doce meses, las `paradas` en orden y las
/// pistas para oírlo.
pub fn tu_ano(conn: &Connection, anio: i32, hoy: Fecha, listenbrainz: Option<Value>) -> Result<Value> {
    let rango = Rango::anio(anio);
    let t = totales(conn, rango, &Filtro::default())?;
    if t.escuchas == 0 {
        return Ok(json!({ "anio": anio, "vacio": true, "cauce": [], "paradas": [], "pistas": [] }));
    }
    let top = top_obras(conn, rango, &Filtro::default(), 25)?;
    Ok(json!({
        "anio": anio,
        "vacio": false,
        "totales": t.json(rango.dias()),
        "cauce": memoria::cauce(conn, anio)?,
        "paradas": memoria::paradas(conn, anio, hoy, &t, &top)?,
        "pistas": top.iter().filter(|p| !p.video_id.is_empty()).map(Puesto::track).collect::<Vec<_>>(),
        "listenbrainz": listenbrainz.unwrap_or(Value::Null),
    }))
}

// ---------------------------------------------------------------------------------------------
// Pistas de un periodo, artistas y pistas

/// Pistas reproducibles (`[ytm::Track]`) de un periodo y su título: `dia` (`AAAA-MM-DD`),
/// `sesion` (`s-<id>`), `mes` (`AAAA-MM`), `ano` (`AAAA`) o `recuerdo` (una fecha pasada).
pub fn pistas_periodo(conn: &Connection, tipo: &str, clave: &str, hoy: Fecha) -> Result<(String, Vec<Value>)> {
    let sin_repetir = |filas: Vec<Fila>| -> Vec<Value> {
        let mut vistos = HashSet::new();
        filas
            .into_iter()
            .filter(|f| !f.e.video_id.is_empty() && vistos.insert(f.e.video_id.clone()))
            .map(|f| track_json(&f.e.video_id, &f.e.titulo, &f.e.artista, &f.e.thumb, f.e.duracion))
            .collect()
    };
    match tipo {
        "dia" | "recuerdo" => {
            let fecha = Fecha::parse(clave).unwrap_or(hoy);
            let titulo = if tipo == "recuerdo" {
                i18n::tf("Recuerdo del {0}", &[&tiempo::fecha_media(fecha)])
            } else {
                tiempo::fecha_larga(fecha)
            };
            Ok((titulo, sin_repetir(cargar(conn, "fecha = ?1", vec![texto(fecha.iso())])?)))
        }
        "sesion" => {
            let id: i64 = clave.trim_start_matches("s-").parse().unwrap_or(0);
            let fecha: Option<String> =
                conn.query_row("SELECT fecha FROM escuchas WHERE id = ?1", [id], |f| f.get(0)).optional().map_err(sql)?;
            let Some(fecha) = fecha else { return Ok((String::new(), Vec::new())) };
            let base = Fecha::parse(&fecha).unwrap_or(hoy);
            // La sesión puede cruzar la medianoche: se miran también los días de al lado.
            let filas = cargar(conn, "fecha BETWEEN ?1 AND ?2", vec![texto(base.sumar_dias(-1).iso()), texto(base.sumar_dias(1).iso())])?;
            let sesion = sesiones(filas).into_iter().find(|s| s.iter().any(|f| f.e.id == id)).unwrap_or_default();
            let titulo = sesion
                .first()
                .map(|f| i18n::tf("Sesión del {0} a las {1}", &[&tiempo::fecha_media(base), &tiempo::local(f.e.inicio, f.e.desfase).hhmm()]))
                .unwrap_or_default();
            Ok((titulo, sin_repetir(sesion)))
        }
        "mes" | "ano" => {
            let base = Fecha::parse(clave).unwrap_or(hoy);
            let (rango, titulo) = if tipo == "mes" {
                (Rango::mes(base.anio, base.mes), tiempo::mes_titulo(base.anio, base.mes))
            } else {
                (Rango::anio(base.anio), i18n::tf("Tu año {0}", &[&base.anio.to_string()]))
            };
            let top = top_obras(conn, rango, &Filtro::default(), 40)?;
            Ok((titulo, top.iter().filter(|p| !p.video_id.is_empty()).take(25).map(Puesto::track).collect()))
        }
        _ => Ok((String::new(), Vec::new())),
    }
}

/// Texto comparable para buscar: minúsculas y sin las tildes de las lenguas latinas.
fn plano(texto: &str) -> String {
    texto
        .chars()
        .flat_map(char::to_lowercase)
        .map(|c| match c {
            'á' | 'à' | 'â' | 'ä' | 'ã' | 'å' => 'a',
            'é' | 'è' | 'ê' | 'ë' => 'e',
            'í' | 'ì' | 'î' | 'ï' => 'i',
            'ó' | 'ò' | 'ô' | 'ö' | 'õ' => 'o',
            'ú' | 'ù' | 'û' | 'ü' => 'u',
            'ñ' => 'n',
            'ç' => 'c',
            _ => c,
        })
        .collect()
}

/// Todas las canciones que han sonado alguna vez, una por obra, para encontrarlas y pulsarlas:
/// las que contienen cada palabra de `busca` (título, artista o álbum), en el `orden` pedido
/// (`recientes`, `escuchas` o `primeras`) y, como mucho, `limite` (`total` dice cuántas hay).
pub fn canciones(conn: &Connection, busca: &str, orden: &str, limite: usize) -> Result<Value> {
    let orden_sql = match orden {
        "escuchas" => "COUNT(*) DESC, MAX(inicio) DESC",
        "primeras" => "MIN(inicio)",
        _ => "MAX(inicio) DESC",
    };
    let mut consulta = conn
        .prepare_cached(&format!(
            "SELECT MAX(titulo), MAX(artista), MAX(album), MAX(thumb), COALESCE(MAX(CASE WHEN video_id <> '' THEN video_id END), ''), \
             MAX(duracion), COUNT(*), SUM(segundos_ef), MIN(fecha), MAX(fecha) FROM escuchas GROUP BY obra_id ORDER BY {orden_sql}"
        ))
        .map_err(sql)?;
    let palabras: Vec<String> = plano(busca).split_whitespace().map(str::to_owned).collect();
    let mut filas = consulta.query([]).map_err(sql)?;
    let (mut total, mut lista) = (0usize, Vec::new());
    while let Some(f) = filas.next().map_err(sql)? {
        let texto = |i: usize| f.get::<_, String>(i).map_err(sql);
        let (titulo, artista, album) = (texto(0)?, texto(1)?, texto(2)?);
        if !palabras.is_empty() {
            let donde = plano(&format!("{titulo} {artista} {album}"));
            if !palabras.iter().all(|palabra| donde.contains(palabra.as_str())) {
                continue;
            }
        }
        total += 1;
        if lista.len() < limite {
            lista.push(json!({
                "title": titulo, "artist": artista, "album": album, "thumb": texto(3)?, "videoId": texto(4)?,
                "duration": f.get::<_, f64>(5).map_err(sql)?, "escuchas": f.get::<_, i64>(6).map_err(sql)?,
                "segundos": f.get::<_, i64>(7).map_err(sql)?, "primera": texto(8)?, "ultima": texto(9)?,
            }));
        }
    }
    Ok(json!({ "busca": busca, "orden": orden, "total": total, "canciones": lista }))
}

/// «La conoces desde…» (M2): primera escucha, totales y canciones más escuchadas de un artista.
pub fn info_artista(conn: &Connection, artista: &str, hoy: Fecha) -> Result<Value> {
    let clave = fusion::artista_normal(artista);
    let datos: Option<(i64, i64, i64, Option<String>)> = conn
        .query_row(
            "SELECT COUNT(*), COALESCE(SUM(segundos_ef), 0), COUNT(DISTINCT obra_id), MIN(fecha) FROM escuchas WHERE artista_n = ?1",
            [&clave],
            |f| Ok((f.get(0)?, f.get(1)?, f.get(2)?, f.get(3)?)),
        )
        .optional()
        .map_err(sql)?;
    let (escuchas, segundos, canciones, primera) = datos.unwrap_or_default();
    if escuchas == 0 {
        return Ok(json!({ "artist": artista, "escuchas": 0, "texto": "", "topCanciones": [], "ultimos12Meses": [] }));
    }
    let primera = primera.and_then(|f| Fecha::parse(&f)).unwrap_or(hoy);
    let filtro = Filtro { artista: clave.clone(), ..Filtro::default() };
    let todo = Rango { desde: primera, hasta: hoy.max(primera) };
    let top = top_obras(conn, todo, &filtro, 5)?;
    let mut meses = Vec::new();
    for atras in (0..12).rev() {
        let mes = hoy.inicio_mes().sumar_meses(-atras);
        let n: i64 = conn
            .query_row("SELECT COUNT(*) FROM escuchas WHERE artista_n = ?1 AND mes = ?2", params![clave, mes.clave_mes()], |f| f.get(0))
            .map_err(sql)?;
        meses.push(json!({ "mes": mes.clave_mes(), "escuchas": n }));
    }
    Ok(json!({
        "artist": artista,
        "escuchas": escuchas,
        "segundos": segundos,
        "canciones": canciones,
        "primera": primera.iso(),
        "texto": i18n::tf("La conoces desde el {0} · {1} escuchas", &[&tiempo::fecha_media(primera), &tiempo::miles(escuchas)]),
        "topCanciones": top.iter().enumerate().map(|(i, p)| puesto_cancion(i, p, &HashMap::new())).collect::<Vec<_>>(),
        "ultimos12Meses": meses,
    }))
}

/// Ficha de una pista (M3): «N.ª escucha · la primera, el …». La que suena aún no está en la
/// historia (se guarda al terminar), así que es la siguiente al recuento.
pub fn info_pista(conn: &Connection, video_id: &str, artista: &str, titulo: &str) -> Result<Value> {
    let obra = memoria::obra_de(conn, video_id, artista, titulo)?;
    let datos: (i64, Option<i64>, Option<i32>, Option<i64>, i64) = match obra {
        Some(obra) => conn
            .query_row(
                "SELECT COUNT(*), MIN(inicio), (SELECT desfase FROM escuchas WHERE obra_id = ?1 ORDER BY inicio LIMIT 1), MAX(inicio), \
                 COALESCE(SUM(saltada), 0) FROM escuchas WHERE obra_id = ?1",
                [obra],
                |f| Ok((f.get(0)?, f.get(1)?, f.get(2)?, f.get(3)?, f.get(4)?)),
            )
            .map_err(sql)?,
        None => (0, None, None, None, 0),
    };
    let (escuchas, primera, desfase, ultima, saltos) = datos;
    let ordinal = i18n::tf("{0}.ª escucha", &[&(escuchas + 1).to_string()]);
    let primera_fecha = primera.map(|ts| tiempo::local(ts, desfase.unwrap_or(0)).fecha);
    Ok(json!({
        "videoId": video_id,
        "title": titulo,
        "artist": artista,
        "escuchas": escuchas,
        "ordinal": ordinal,
        "primera": primera_fecha.map(|f| f.iso()),
        "ultima": ultima.map(|ts| tiempo::local(ts, desfase.unwrap_or(0)).fecha.iso()),
        "saltos": saltos,
        "texto": match primera_fecha {
            Some(fecha) => i18n::tf("{0} · la primera, el {1}", &[&ordinal, &tiempo::fecha_media(fecha)]),
            None => i18n::t("Primera escucha"),
        },
    }))
}

// ---------------------------------------------------------------------------------------------
// Exportación (P6)

fn csv(campo: &str) -> String {
    if campo.contains([',', '"', '\n', '\r']) {
        format!("\"{}\"", campo.replace('"', "\"\""))
    } else {
        campo.to_owned()
    }
}

/// Exporta todas las escuchas a `ruta` en `json` o `csv`, fila a fila (sin cargar la historia
/// en memoria). Devuelve cuántas se escribieron.
pub fn exportar(conn: &Connection, ruta: &Path, formato: &str) -> Result<usize> {
    let archivo = File::create(ruta).map_err(|error| format!("No se pudo crear {}: {error}", ruta.display()))?;
    let mut salida = BufWriter::new(archivo);
    let escribir = |salida: &mut BufWriter<File>, texto: &str| {
        salida.write_all(texto.as_bytes()).map_err(|error| format!("No se pudo escribir {}: {error}", ruta.display()))
    };
    let mut consulta = conn
        .prepare(&format!(
            "SELECT {COLUMNAS}, obra_id, fecha, hora, (SELECT group_concat(uid, ' ') FROM crudas c WHERE c.escucha_id = escuchas.id) \
             FROM escuchas ORDER BY inicio"
        ))
        .map_err(sql)?;
    let mut filas = consulta.query([]).map_err(sql)?;
    let json = formato != "csv";
    if json {
        escribir(&mut salida, "[\n")?;
    } else {
        escribir(
            &mut salida,
            "id,inicio_utc,fecha_local,hora_local,precision,fuentes,video_id,titulo,artista,album,duracion,segundos,completada,saltada,dispositivo,contexto,contexto_id\n",
        )?;
    }
    let mut n = 0;
    while let Some(fila) = filas.next().map_err(sql)? {
        let e = escucha_de_fila(fila).map_err(sql)?;
        let fecha: String = fila.get(25).map_err(sql)?;
        let uids: Option<String> = fila.get(27).map_err(sql)?;
        let hora = tiempo::local(e.inicio, e.desfase).hhmm();
        if json {
            let objeto = json!({
                "id": e.id, "inicio": tiempo::iso_utc(e.inicio), "inicioMin": tiempo::iso_utc(e.inicio_min),
                "inicioMax": tiempo::iso_utc(e.inicio_max), "desfase": e.desfase, "fechaLocal": fecha, "horaLocal": hora,
                "precision": e.precision.as_str(), "fuentes": fusion::fuentes_texto(e.fuentes), "videoId": e.video_id,
                "titulo": e.titulo, "artista": e.artista, "album": e.album, "thumb": e.thumb, "duracion": e.duracion,
                "segundos": e.segundos, "completada": e.completada, "saltada": e.saltada, "dispositivo": e.dispositivo,
                "contexto": e.contexto, "contextoId": e.contexto_id,
                "uids": uids.unwrap_or_default().split(' ').filter(|u| !u.is_empty()).collect::<Vec<_>>(),
            });
            let separador = if n == 0 { "" } else { ",\n" };
            escribir(&mut salida, &format!("{separador}{objeto}"))?;
        } else {
            let campos = [
                e.id.to_string(),
                tiempo::iso_utc(e.inicio),
                fecha,
                hora,
                e.precision.as_str().to_owned(),
                fusion::fuentes_texto(e.fuentes),
                e.video_id,
                e.titulo,
                e.artista,
                e.album,
                format!("{:.0}", e.duracion),
                e.segundos.to_string(),
                (e.completada as u8).to_string(),
                (e.saltada as u8).to_string(),
                e.dispositivo,
                e.contexto,
                e.contexto_id,
            ];
            let linea: Vec<String> = campos.iter().map(|c| csv(c)).collect();
            escribir(&mut salida, &(linea.join(",") + "\n"))?;
        }
        n += 1;
    }
    if json {
        escribir(&mut salida, "\n]\n")?;
    }
    salida.flush().map_err(|error| format!("No se pudo escribir {}: {error}", ruta.display()))?;
    Ok(n)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::historia::{
        almacen::{
            tests::{cruda, Temporal},
            Almacen,
        },
        fusion::{F, L, T},
    };

    fn ts(texto: &str) -> i64 {
        tiempo::parse_iso(texto).unwrap()
    }

    /// Historia pequeña y conocida (desfase +60 min).
    fn historia(nombre: &str) -> (Temporal, Almacen) {
        let dir = Temporal::new(nombre);
        let mut almacen = Almacen::abrir(&dir.0).unwrap();
        let mut lote = Vec::new();
        let mut n = 0;
        let mut poner = |lote: &mut Vec<Escucha>, fuente: u8, inicio: i64, titulo: &str, artista: &str, video: &str, saltada: bool, contexto: &str| {
            n += 1;
            let mut e = cruda(fuente, &format!("{fuente}:{n}"), inicio, titulo, artista, video);
            e.saltada = saltada;
            e.contexto = contexto.into();
            if saltada {
                e.segundos = 20;
            }
            lote.push(e);
        };
        // Octubre de 2025: YOASOBI.
        for i in 0..6 {
            poner(&mut lote, L, ts("2025-10-10T19:00:00Z") + i * 86_400, "夜に駆ける", "YOASOBI", "v1", false, "album");
        }
        // Noviembre de 2026: obsesión con «Lemon» (12 escuchas en 2 días), descubrimiento de
        // Vetusta Morla y el regreso de YOASOBI (más de 90 días sin sonar).
        for i in 0..12 {
            poner(&mut lote, L, ts("2026-11-03T20:00:00Z") + (i % 6) * 210 + (i / 6) * 86_400, "Lemon", "Kenshi Yonezu", "v2", false, "radio");
        }
        for i in 0..5 {
            poner(&mut lote, T, ts("2026-11-10T07:30:00Z") + i * 230, "Copenhague", "Vetusta Morla", "v3", false, "");
        }
        for i in 0..6 {
            poner(&mut lote, L, ts("2026-11-12T22:00:00Z") + i * 215, "アイドル", "YOASOBI", "v4", i % 3 == 0, "radio");
        }
        poner(&mut lote, F, ts("2026-11-20T13:10:01Z"), "Fanfare", "Kenshi Yonezu", "", false, "");
        poner(&mut lote, L, ts("2026-11-20T13:10:00Z"), "Fanfare", "Kenshi Yonezu", "v5", false, "album");
        poner(&mut lote, L, ts("2026-11-28T23:30:00Z"), "Hangul 노래", "IU", "v6", false, "playlist");
        // Octubre de 2026 para la comparativa.
        for i in 0..4 {
            poner(&mut lote, L, ts("2026-10-15T18:00:00Z") + i * 220, "Lemon", "Kenshi Yonezu", "v2", false, "album");
        }
        almacen.importar(lote).unwrap();
        (dir, almacen)
    }

    #[test]
    fn sesiones_por_hueco() {
        let (_dir, almacen) = historia("sesiones");
        let filas = cargar(&almacen.conn, "fecha = ?1", vec![texto("2026-11-03")]).unwrap();
        assert_eq!(filas.len(), 6);
        assert_eq!(sesiones(filas).len(), 1);
        let dia = dia(&almacen.conn, "2026-11-03", Fecha::new(2026, 12, 4)).unwrap();
        assert_eq!(dia["sesiones"][0]["escuchas"], 6);
        assert_eq!(dia["sesiones"][0]["horaInicio"], "21:00");
        assert_eq!(dia["cancionDelDia"]["title"], "Lemon");
        assert_eq!(dia["horas"][21], 6 * 180);
        // La línea del mes junta la escucha de Last.fm con la local (no hay dos «Fanfare»).
        let linea = linea(&almacen.conn, "mes", "2026-11-15", "", Fecha::new(2026, 12, 4)).unwrap();
        assert_eq!(linea["totales"]["escuchas"], 12 + 5 + 6 + 1 + 1);
        assert_eq!(linea["sesiones"].as_array().unwrap().len(), 6);
        assert!(linea["siguiente"].as_str().unwrap().is_empty() || linea["siguiente"] == "2026-12-01");
        let filtrada = super::linea(&almacen.conn, "mes", "2026-11-15", r#"{"artista": "YOASOBI"}"#, Fecha::new(2026, 12, 4)).unwrap();
        assert_eq!(filtrada["totales"]["escuchas"], 6);
    }

    #[test]
    fn recopilacion_mensual() {
        let (_dir, almacen) = historia("resumen");
        let r = resumen_mes(&almacen.conn, "2026-11", Fecha::new(2026, 12, 4)).unwrap();
        assert_eq!(r["titulo"], "Noviembre de 2026");
        assert_eq!(r["topCanciones"][0]["title"], "Lemon");
        assert_eq!(r["topCanciones"][0]["delta"], "=");
        assert_eq!(r["obsesion"]["title"], "Lemon");
        assert_eq!(r["obsesion"]["dias"], 2);
        assert_eq!(r["obsesion"]["record"]["escuchas"], 6);
        assert_eq!(r["descubrimiento"]["artist"], "Vetusta Morla");
        assert_eq!(r["regreso"]["artist"], "YOASOBI");
        assert_eq!(r["comparativa"]["deltaEscuchas"], 25 - 4);
        assert_eq!(r["onda"].as_array().unwrap().len(), 30);
        let maximo = r["onda"].as_array().unwrap().iter().map(|d| d["valor"].as_f64().unwrap()).fold(0.0, f64::max);
        assert_eq!(maximo, 1.0);
        assert_eq!(r["origen"]["movil"], 5);
        assert!(r["haceUnAno"].is_null());
        let octubre = resumen_mes(&almacen.conn, "2026-10", Fecha::new(2026, 12, 4)).unwrap();
        assert!(octubre["haceUnAno"]["top"]["title"] == "夜に駆ける");
    }

    #[test]
    fn patrones_en_hora_local() {
        let (_dir, almacen) = historia("patrones");
        let p = patrones(&almacen.conn, "mes:2026-11", Fecha::new(2026, 12, 4)).unwrap();
        // 20:00 UTC con desfase +60 es a las 21 h locales.
        assert_eq!(p["reloj"][21], 12 * 180);
        assert_eq!(p["calor"][1][21], 180 * 6); // martes 3
        // Saltos: 2 de 6 en la radio de YOASOBI (los de «Lemon» en radio no se saltaron).
        let radio = p["saltos"]["porContexto"].as_array().unwrap().iter().find(|c| c["contexto"] == "radio").unwrap().clone();
        assert_eq!((radio["escuchas"].as_i64(), radio["saltadas"].as_i64()), (Some(18), Some(2)));
        let idiomas = p["idiomas"].as_array().unwrap();
        let japones = idiomas.iter().find(|i| i["escritura"] == "japones").unwrap();
        assert_eq!(japones["escuchas"], 6);
        assert!(idiomas.iter().any(|i| i["escritura"] == "coreano"));
        // La mejor racha es la de siempre, no la del mes: si no, la actual podía ser más larga que el récord.
        assert_eq!(p["rachas"]["maxima"], 6);
        assert_eq!(p["estratos"]["artistas"].as_array().unwrap().len(), 4);
    }

    #[test]
    fn hitos_y_tal_dia_como_hoy() {
        let (_dir, mut almacen) = historia("hitos");
        // 50 escuchas de «Lemon» en total → un hito.
        let mut lote = Vec::new();
        for i in 0..40 {
            lote.push(cruda(L, &format!("extra:{i}"), ts("2026-09-01T10:00:00Z") + i * 3600, "Lemon", "Kenshi Yonezu", "v2"));
        }
        almacen.importar(lote).unwrap();
        let h = hitos(&almacen.conn, Fecha::new(2026, 11, 3)).unwrap();
        let lista = h["hitos"].as_array().unwrap();
        assert!(lista.iter().any(|x| x["titulo"] == "50 escuchas de «Lemon»" && x["tipo"] == "trophy"));
        assert!(h["talDiaComoHoy"].as_array().unwrap().is_empty());
        let un_ano_despues = hitos(&almacen.conn, Fecha::new(2026, 10, 12)).unwrap();
        assert_eq!(un_ano_despues["talDiaComoHoy"][0]["haceAnos"], 1);
        assert_eq!(un_ano_despues["talDiaComoHoy"][0]["cancion"]["title"], "夜に駆ける");
        assert_eq!(h["cancionDelDia"]["title"], "Lemon");
        let ficha = info_pista(&almacen.conn, "v2", "Kenshi Yonezu", "Lemon").unwrap();
        assert_eq!(ficha["ordinal"], "57.ª escucha");
        let artista = info_artista(&almacen.conn, "YOASOBI", Fecha::new(2026, 12, 4)).unwrap();
        assert!(artista["texto"].as_str().unwrap().starts_with("La conoces desde el 10 de octubre de 2025"));
    }

    #[test]
    fn canciones_para_encontrar() {
        let (_dir, almacen) = historia("canciones");
        let todas = canciones(&almacen.conn, "", "escuchas", 100).unwrap();
        assert_eq!(todas["canciones"][0]["title"], "Lemon");
        assert_eq!(todas["canciones"][0]["videoId"], "v2");
        assert_eq!(todas["total"].as_u64().unwrap() as usize, todas["canciones"].as_array().unwrap().len());
        // Sin mayúsculas ni tildes, por título y artista a la vez, y con límite.
        let una = canciones(&almacen.conn, "yonezú LEM", "recientes", 100).unwrap();
        assert_eq!((una["total"].as_u64(), una["canciones"][0]["artist"].as_str()), (Some(1), Some("Kenshi Yonezu")));
        let corta = canciones(&almacen.conn, "", "recientes", 1).unwrap();
        assert_eq!(corta["canciones"].as_array().unwrap().len(), 1);
        assert!(corta["total"].as_u64().unwrap() > 1);
        let primeras = canciones(&almacen.conn, "", "primeras", 100).unwrap();
        let fechas: Vec<&str> = primeras["canciones"].as_array().unwrap().iter().map(|c| c["primera"].as_str().unwrap()).collect();
        assert!(fechas.windows(2).all(|par| par[0] <= par[1]));
        assert_eq!(canciones(&almacen.conn, "nada así", "recientes", 9).unwrap()["total"], 0);
    }

    #[test]
    fn tu_ano_y_pistas() {
        let (_dir, almacen) = historia("tuano");
        let ano = tu_ano(&almacen.conn, 2026, Fecha::new(2026, 12, 4), None).unwrap();
        assert_eq!(ano["vacio"], false);
        let tipos: Vec<&str> = ano["paradas"].as_array().unwrap().iter().map(|d| d["tipo"].as_str().unwrap()).collect();
        assert_eq!(tipos.first(), Some(&"portada"));
        assert!(tipos.contains(&"artista") && tipos.contains(&"cierre"));
        assert_eq!(ano["pistas"][0]["videoId"], "v2");
        let (titulo, pistas) = pistas_periodo(&almacen.conn, "dia", "2026-11-03", Fecha::new(2026, 12, 4)).unwrap();
        assert_eq!((titulo.as_str(), pistas.len()), ("martes, 3 de noviembre de 2026", 1));
        let (_, mes) = pistas_periodo(&almacen.conn, "mes", "2026-11", Fecha::new(2026, 12, 4)).unwrap();
        assert_eq!(mes[0]["title"], "Lemon");
        assert!(tu_ano(&almacen.conn, 2019, Fecha::new(2026, 12, 4), None).unwrap()["vacio"] == true);
    }

    #[test]
    fn exporta_json_y_csv() {
        let (dir, almacen) = historia("exportar");
        let json_ruta = dir.0.join("historia.json");
        let csv_ruta = dir.0.join("historia.csv");
        let n = exportar(&almacen.conn, &json_ruta, "json").unwrap();
        assert_eq!(n as i64, almacen.total_escuchas());
        let leido: Vec<Value> = serde_json::from_str(&std::fs::read_to_string(&json_ruta).unwrap()).unwrap();
        assert_eq!(leido.len(), n);
        assert!(leido.iter().any(|e| e["fuentes"] == "LF"));
        exportar(&almacen.conn, &csv_ruta, "csv").unwrap();
        let texto = std::fs::read_to_string(&csv_ruta).unwrap();
        assert_eq!(texto.lines().count(), n + 1);
        assert!(texto.contains("Hangul 노래"));
        assert_eq!(csv("a,b"), "\"a,b\"");
    }
}
