//! Fechas y horas sin crates de calendario: días civiles (algoritmo de Howard Hinnant), ISO 8601,
//! nombres en el idioma de la interfaz y el desfase de la hora local, que da SQLite (`localtime`, con el horario
//! de verano de cada fecha).
//!
//! Cada escucha guarda su instante en UTC y el desfase local **de cuando sonó**: las agrupaciones
//! por día y por hora usan ese desfase, así que un viaje o un cambio de hora no mueven el pasado.

use std::{
    cell::RefCell,
    time::{SystemTime, UNIX_EPOCH},
};

use crate::i18n::{current, Lang};

pub const MESES: [&str; 12] = [
    "enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre",
    "diciembre",
];
pub const DIAS: [&str; 7] = ["lunes", "martes", "miércoles", "jueves", "viernes", "sábado", "domingo"];

/// Segundos UTC de ahora.
pub fn ahora() -> i64 {
    SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |d| d.as_secs() as i64)
}

/// Días desde 1970-01-01 de una fecha del calendario gregoriano.
pub fn dias_desde_civil(anio: i64, mes: u32, dia: u32) -> i64 {
    let y = if mes <= 2 { anio - 1 } else { anio };
    let era = if y >= 0 { y } else { y - 399 } / 400;
    let yoe = y - era * 400;
    let m = mes as i64;
    let doy = (153 * (if m > 2 { m - 3 } else { m + 9 }) + 2) / 5 + dia as i64 - 1;
    let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
    era * 146_097 + doe - 719_468
}

/// Fecha del calendario a partir de los días desde 1970-01-01.
pub fn civil_desde_dias(z: i64) -> (i64, u32, u32) {
    let z = z + 719_468;
    let era = if z >= 0 { z } else { z - 146_096 } / 146_097;
    let doe = z - era * 146_097;
    let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365;
    let y = yoe + era * 400;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let d = (doy - (153 * mp + 2) / 5 + 1) as u32;
    let m = if mp < 10 { mp + 3 } else { mp - 9 } as u32;
    (if m <= 2 { y + 1 } else { y }, m, d)
}

pub fn dias_del_mes(anio: i32, mes: u32) -> u32 {
    match mes {
        1 | 3 | 5 | 7 | 8 | 10 | 12 => 31,
        4 | 6 | 9 | 11 => 30,
        _ if (anio % 4 == 0 && anio % 100 != 0) || anio % 400 == 0 => 29,
        _ => 28,
    }
}

/// Fecha local (sin hora).
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub struct Fecha {
    pub anio: i32,
    pub mes: u32,
    pub dia: u32,
}

impl Fecha {
    pub fn new(anio: i32, mes: u32, dia: u32) -> Self {
        let mes = mes.clamp(1, 12);
        Self { anio, mes, dia: dia.clamp(1, dias_del_mes(anio, mes)) }
    }

    pub fn de_dias(dias: i64) -> Self {
        let (y, m, d) = civil_desde_dias(dias);
        Self { anio: y as i32, mes: m, dia: d }
    }

    pub fn dias(&self) -> i64 {
        dias_desde_civil(self.anio as i64, self.mes, self.dia)
    }

    /// «AAAA-MM-DD», «AAAA-MM» (día 1) o «AAAA» (1 de enero).
    pub fn parse(texto: &str) -> Option<Self> {
        let mut partes = texto.trim().get(..10.min(texto.trim().len()))?.split('-');
        let anio: i32 = partes.next()?.parse().ok()?;
        let mes: u32 = partes.next().map_or(Some(1), |m| m.parse().ok())?;
        let dia: u32 = partes.next().map_or(Some(1), |d| d.parse().ok())?;
        if !(1..=12).contains(&mes) || dia == 0 || dia > dias_del_mes(anio, mes) {
            return None;
        }
        Some(Self { anio, mes, dia })
    }

    pub fn iso(&self) -> String {
        format!("{:04}-{:02}-{:02}", self.anio, self.mes, self.dia)
    }

    pub fn clave_mes(&self) -> String {
        format!("{:04}-{:02}", self.anio, self.mes)
    }

    /// 0 = lunes … 6 = domingo.
    pub fn dia_semana(&self) -> u32 {
        // 1970-01-01 fue jueves (3).
        ((self.dias() + 3).rem_euclid(7)) as u32
    }

    pub fn sumar_dias(&self, n: i64) -> Self {
        Self::de_dias(self.dias() + n)
    }

    pub fn inicio_mes(&self) -> Self {
        Self { dia: 1, ..*self }
    }

    pub fn fin_mes(&self) -> Self {
        Self { dia: dias_del_mes(self.anio, self.mes), ..*self }
    }

    /// Mismo día `n` meses después (o antes), recortado al último día del mes.
    pub fn sumar_meses(&self, n: i32) -> Self {
        let total = self.anio * 12 + self.mes as i32 - 1 + n;
        let (anio, mes) = (total.div_euclid(12), total.rem_euclid(12) as u32 + 1);
        Self::new(anio, mes, self.dia)
    }

    /// Lunes de su semana.
    pub fn inicio_semana(&self) -> Self {
        self.sumar_dias(-(self.dia_semana() as i64))
    }
}

/// Instante en hora local.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Local {
    pub fecha: Fecha,
    pub hora: u32,
    pub minuto: u32,
}

impl Local {
    pub fn hhmm(&self) -> String {
        format!("{:02}:{:02}", self.hora, self.minuto)
    }
}

/// `ts` (UTC) con el desfase `desfase_min` → fecha y hora locales.
pub fn local(ts: i64, desfase_min: i32) -> Local {
    let segundos = ts + desfase_min as i64 * 60;
    let dias = segundos.div_euclid(86_400);
    let resto = segundos.rem_euclid(86_400);
    Local { fecha: Fecha::de_dias(dias), hora: (resto / 3600) as u32, minuto: ((resto % 3600) / 60) as u32 }
}

/// Instante UTC de una hora local.
pub fn ts_de_local(fecha: Fecha, hora: u32, minuto: u32, desfase_min: i32) -> i64 {
    fecha.dias() * 86_400 + hora as i64 * 3600 + minuto as i64 * 60 - desfase_min as i64 * 60
}

/// ISO 8601 → segundos UTC: `2026-11-03T21:14:05.123Z`, con `+01:00`, o solo la fecha.
pub fn parse_iso(texto: &str) -> Option<i64> {
    let texto = texto.trim();
    let fecha = Fecha::parse(texto.get(..10)?)?;
    let mut ts = fecha.dias() * 86_400;
    let resto = texto.get(10..).unwrap_or_default();
    let resto = resto.trim_start_matches(['T', ' ']);
    if resto.is_empty() {
        return Some(ts);
    }
    let num = |a: usize, b: usize| resto.get(a..b).and_then(|t| t.parse::<i64>().ok());
    ts += num(0, 2)? * 3600 + num(3, 5)? * 60 + num(6, 8).unwrap_or(0);
    // Fracción de segundo y zona.
    let zona = resto.get(8..).unwrap_or_default().trim_start_matches(|c: char| c == '.' || c.is_ascii_digit());
    if let Some(signo) = zona.chars().next().filter(|c| *c == '+' || *c == '-') {
        let horas: i64 = zona.get(1..3).and_then(|t| t.parse().ok()).unwrap_or(0);
        let minutos: i64 = zona.get(zona.len().saturating_sub(2)..).and_then(|t| t.parse().ok()).unwrap_or(0);
        let desfase = horas * 3600 + if zona.len() > 3 { minutos * 60 } else { 0 };
        ts -= if signo == '+' { desfase } else { -desfase };
    }
    Some(ts)
}

/// `2026-11-03T20:14:05Z`.
pub fn iso_utc(ts: i64) -> String {
    let l = local(ts, 0);
    format!("{}T{}:{:02}Z", l.fecha.iso(), l.hhmm(), ts.rem_euclid(60))
}

const MESES_CORTOS: [&str; 12] = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"];
const MONTHS: [&str; 12] = [
    "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November",
    "December",
];
const WEEKDAYS: [&str; 7] = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"];
const YOBI: [&str; 7] = ["月", "火", "水", "木", "金", "土", "日"];

fn mes_de(mes: u32) -> usize {
    (mes.clamp(1, 12) - 1) as usize
}

/// «martes», «Tuesday», «火曜日».
pub fn dia_nombre(fecha: Fecha) -> String {
    let dia = fecha.dia_semana() as usize;
    match current() {
        Lang::Es => DIAS[dia].to_owned(),
        Lang::En => WEEKDAYS[dia].to_owned(),
        Lang::Ja => format!("{}曜日", YOBI[dia]),
    }
}

/// La inicial del día, para una columna estrecha: «X», «W», «水».
pub fn dia_inicial(fecha: Fecha) -> String {
    let dia = fecha.dia_semana() as usize;
    match current() {
        Lang::Es => ["L", "M", "X", "J", "V", "S", "D"][dia].to_owned(),
        Lang::En => WEEKDAYS[dia][..1].to_owned(),
        Lang::Ja => YOBI[dia].to_owned(),
    }
}

/// «noviembre», «November», «11月».
pub fn mes_nombre(mes: u32) -> String {
    match current() {
        Lang::Es => MESES[mes_de(mes)].to_owned(),
        Lang::En => MONTHS[mes_de(mes)].to_owned(),
        Lang::Ja => format!("{mes}月"),
    }
}

/// «nov», «Nov», «11月».
pub fn mes_corto(mes: u32) -> String {
    match current() {
        Lang::Es => MESES_CORTOS[mes_de(mes)].to_owned(),
        Lang::En => MONTHS[mes_de(mes)][..3].to_owned(),
        Lang::Ja => format!("{mes}月"),
    }
}

/// «Noviembre», para un titular.
pub fn mes_solo(mes: u32) -> String {
    let nombre = mes_nombre(mes);
    let mut letras = nombre.chars();
    letras.next().map(|c| c.to_uppercase().chain(letras).collect()).unwrap_or_default()
}

/// «nov 2026», «Nov 2026», «2026年11月».
pub fn mes_y_ano(fecha: Fecha) -> String {
    if current() == Lang::Ja { mes_titulo(fecha.anio, fecha.mes) } else { format!("{} {}", mes_corto(fecha.mes), fecha.anio) }
}

/// «3 nov», «Nov 3», «11月3日».
pub fn dia_y_mes(fecha: Fecha) -> String {
    match current() {
        Lang::Es => format!("{} {}", fecha.dia, mes_corto(fecha.mes)),
        Lang::En => format!("{} {}", mes_corto(fecha.mes), fecha.dia),
        Lang::Ja => format!("{}月{}日", fecha.mes, fecha.dia),
    }
}

/// «martes, 3 de noviembre de 2026», «Tuesday, November 3, 2026», «2026年11月3日（火）».
pub fn fecha_larga(fecha: Fecha) -> String {
    match current() {
        Lang::Ja => format!("{}（{}）", fecha_media(fecha), YOBI[fecha.dia_semana() as usize]),
        _ => format!("{}, {}", dia_nombre(fecha), fecha_media(fecha)),
    }
}

/// «3 de noviembre de 2026», «November 3, 2026», «2026年11月3日».
pub fn fecha_media(fecha: Fecha) -> String {
    match current() {
        Lang::Es => fecha_media_es(fecha),
        Lang::En => format!("{} {}, {}", mes_nombre(fecha.mes), fecha.dia, fecha.anio),
        Lang::Ja => format!("{}年{}月{}日", fecha.anio, fecha.mes, fecha.dia),
    }
}

/// La de siempre en español, para lo que se guarda en disco: se traduce al enseñarlo.
pub fn fecha_media_es(fecha: Fecha) -> String {
    format!("{} de {} de {}", fecha.dia, MESES[mes_de(fecha.mes)], fecha.anio)
}

/// Lo contrario de `fecha_media_es`.
pub fn parse_media_es(texto: &str) -> Option<Fecha> {
    let mut partes = texto.split(" de ");
    let (dia, mes, anio) = (partes.next()?.parse().ok()?, partes.next()?, partes.next()?.parse().ok()?);
    Some(Fecha::new(anio, MESES.iter().position(|m| *m == mes)? as u32 + 1, dia))
}

/// «Noviembre de 2026», «November 2026», «2026年11月».
pub fn mes_titulo(anio: i32, mes: u32) -> String {
    match current() {
        Lang::Es => {
            let mut letras = MESES[mes_de(mes)].chars();
            let inicial = letras.next().map(|c| c.to_uppercase().collect::<String>()).unwrap_or_default();
            format!("{inicial}{} de {anio}", letras.as_str())
        }
        Lang::En => format!("{} {anio}", mes_nombre(mes)),
        Lang::Ja => format!("{anio}年{mes}月"),
    }
}

/// «6 h 12 min», «45 min», «30 s».
pub fn duracion_texto(segundos: i64) -> String {
    let (h, m) = (segundos / 3600, (segundos % 3600) / 60);
    if current() == Lang::Ja {
        return match (h, m) {
            (0, 0) => format!("{}秒", segundos.max(0)),
            (0, m) => format!("{m}分"),
            (h, 0) => format!("{h}時間"),
            (h, m) => format!("{h}時間{m}分"),
        };
    }
    match (h, m) {
        (0, 0) => format!("{} s", segundos.max(0)),
        (0, m) => format!("{m} min"),
        (h, 0) => format!("{h} h"),
        (h, m) => format!("{h} h {m} min"),
    }
}

/// Número con separador de miles español («31 245»).
pub fn miles(n: i64) -> String {
    let texto = n.abs().to_string();
    let mut out = String::new();
    for (i, c) in texto.chars().enumerate() {
        if i > 0 && (texto.len() - i).is_multiple_of(3) && texto.len() > 4 {
            out.push('\u{a0}');
        }
        out.push(c);
    }
    if n < 0 { format!("-{out}") } else { out }
}

thread_local! {
    /// Conexión en memoria solo para preguntar a SQLite por la hora local (zona del sistema y
    /// horario de verano de cada fecha). Se abre una vez por hilo.
    static RELOJ: RefCell<Option<rusqlite::Connection>> = const { RefCell::new(None) };
}

/// Desfase local (minutos) del instante `ts`, según la zona del sistema (y `TZ`).
pub fn desfase_local(ts: i64) -> i32 {
    RELOJ.with(|reloj| {
        let mut reloj = reloj.borrow_mut();
        if reloj.is_none() {
            *reloj = rusqlite::Connection::open_in_memory().ok();
        }
        reloj
            .as_ref()
            .and_then(|conn| {
                conn.query_row(
                    "SELECT CAST(strftime('%s', ?1, 'unixepoch', 'localtime') AS INTEGER) - ?1",
                    [ts],
                    |fila| fila.get::<_, i64>(0),
                )
                .ok()
            })
            .map_or(0, |segundos| (segundos / 60) as i32)
    })
}

/// Nombre IANA de la zona del sistema («Europe/Madrid»), si se puede saber sin dependencias.
pub fn zona_horaria() -> Option<String> {
    if let Ok(tz) = std::env::var("TZ") {
        let tz = tz.trim_start_matches(':').to_owned();
        if tz.contains('/') {
            return Some(tz);
        }
    }
    let destino = std::fs::read_link("/etc/localtime").ok()?;
    let texto = destino.to_string_lossy().into_owned();
    texto.split_once("zoneinfo/").map(|(_, zona)| zona.to_owned())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn dias_civiles_ida_y_vuelta() {
        for dias in [-800_000, -1, 0, 1, 20_000, 20_426, 60_000] {
            let fecha = Fecha::de_dias(dias);
            assert_eq!(fecha.dias(), dias);
        }
        assert_eq!(Fecha::new(2026, 12, 4).dia_semana(), 4); // viernes
        assert_eq!(Fecha::new(2026, 11, 30).inicio_semana(), Fecha::new(2026, 11, 30));
        assert_eq!(Fecha::new(2024, 3, 31).sumar_meses(-1), Fecha::new(2024, 2, 29));
        assert_eq!(Fecha::new(2026, 1, 15).sumar_meses(-2), Fecha::new(2025, 11, 15));
    }

    #[test]
    fn iso_y_hora_local() {
        let ts = parse_iso("2026-11-03T21:14:05.123Z").unwrap();
        assert_eq!(iso_utc(ts), "2026-11-03T21:14:05Z");
        assert_eq!(parse_iso("2026-11-03T22:14:05+01:00"), Some(ts));
        assert_eq!(parse_iso("2026-11-03T20:14:05-01:00"), Some(ts));
        let l = local(ts, 60);
        assert_eq!((l.fecha.iso(), l.hhmm()), ("2026-11-03".to_owned(), "22:14".to_owned()));
        // Pasada la medianoche local, ya es otro día.
        assert_eq!(local(ts, 180).fecha.iso(), "2026-11-04");
        assert_eq!(ts_de_local(Fecha::new(2026, 11, 3), 22, 14, 60), ts - 5);
    }

    #[test]
    fn textos() {
        assert_eq!(fecha_larga(Fecha::new(2026, 11, 3)), "martes, 3 de noviembre de 2026");
        assert_eq!(mes_titulo(2026, 11), "Noviembre de 2026");
        assert_eq!(duracion_texto(6 * 3600 + 12 * 60), "6 h 12 min");
        assert_eq!(duracion_texto(45 * 60), "45 min");
        assert_eq!(miles(31_245), "31\u{a0}245");
        assert_eq!(miles(1_245), "1245");
    }
}
