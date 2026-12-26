//! Modelo de la historia y fusión de fuentes
//! ([ADR-28](../../docs/decisions/ADR-28-fusion-de-fuentes-de-escucha.md)).
//!
//! Cada fuente aporta escuchas «crudas» (una por línea del diario, con un `uid` estable). Al
//! indexarlas, una cruda se une a una escucha ya conocida si es la misma (reglas de `empareja`,
//! de más a menos fuerte) o crea una nueva. La unión es idempotente: el mismo `uid` nunca se
//! indexa dos veces, y lo que gana en cada campo depende de la fuente, no del orden de llegada.

use serde::{Deserialize, Serialize};

use crate::listenbrainz::{main_artist, normalize, same_name};

/// Fuentes (máscara de bits). `L` esta app, `Y` el historial de YouTube Music, `T` Google
/// Takeout, `F` Last.fm y `B` ListenBrainz.
pub const L: u8 = 1;
pub const Y: u8 = 2;
pub const T: u8 = 4;
pub const F: u8 = 8;
pub const B: u8 = 16;
const LETRAS: [(u8, char); 5] = [(L, 'L'), (Y, 'Y'), (T, 'T'), (F, 'F'), (B, 'B')];

/// «LY», «T»… en el orden de la leyenda.
pub fn fuentes_texto(mascara: u8) -> String {
    LETRAS.iter().filter(|(bit, _)| mascara & bit != 0).map(|(_, letra)| *letra).collect()
}

pub fn fuentes_de_texto(texto: &str) -> u8 {
    LETRAS.iter().filter(|(_, letra)| texto.contains(*letra)).fold(0, |mascara, (bit, _)| mascara | bit)
}

/// Precisión del momento de una escucha.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Precision {
    #[default]
    Exacta,
    /// Entre dos instantes conocidos (p. ej. entre dos consultas del historial de YouTube Music).
    Intervalo,
    Dia,
    Semana,
    Mes,
}

impl Precision {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Exacta => "exacta",
            Self::Intervalo => "intervalo",
            Self::Dia => "dia",
            Self::Semana => "semana",
            Self::Mes => "mes",
        }
    }

    /// Texto para la interfaz.
    pub fn etiqueta(self) -> String {
        match self {
            Self::Exacta => crate::i18n::t("Exacta"),
            Self::Intervalo => crate::i18n::t("Estimada"),
            Self::Dia => crate::i18n::t("En algún momento del día"),
            Self::Semana => crate::i18n::t("En algún momento de la semana"),
            Self::Mes => crate::i18n::t("En algún momento del mes"),
        }
    }

    pub fn de_numero(n: i64) -> Self {
        match n {
            0 => Self::Exacta,
            1 => Self::Intervalo,
            2 => Self::Dia,
            3 => Self::Semana,
            _ => Self::Mes,
        }
    }

    pub fn numero(self) -> i64 {
        self as i64
    }
}

fn es_exacta(precision: &Precision) -> bool {
    *precision == Precision::Exacta
}

fn no(valor: &bool) -> bool {
    !*valor
}

fn cero_f64(valor: &f64) -> bool {
    *valor == 0.0
}

fn cero_u32(valor: &u32) -> bool {
    *valor == 0
}

fn cero_i32(valor: &i32) -> bool {
    *valor == 0
}

/// Una escucha: cruda (una sola fuente, tal como llega) o ya fusionada (`fuentes` con varias).
/// Es también el formato de cada línea `"t":"escucha"` del diario.
#[derive(Clone, Debug, Default, Serialize, Deserialize, PartialEq)]
#[serde(default)]
pub struct Escucha {
    /// Identificador de la escucha cruda: estable, para no indexarla dos veces.
    pub uid: String,
    /// Máscara de fuentes (`L`, `Y`, `T`, `F`, `B`).
    pub fuentes: u8,
    /// Mejor estimación del inicio (UTC, segundos).
    pub inicio: i64,
    /// Intervalo en el que pudo empezar (igual a `inicio` si es exacta).
    pub inicio_min: i64,
    pub inicio_max: i64,
    /// Minutos respecto de UTC de la hora local de cuando sonó.
    #[serde(skip_serializing_if = "cero_i32")]
    pub desfase: i32,
    #[serde(skip_serializing_if = "es_exacta")]
    pub precision: Precision,
    #[serde(skip_serializing_if = "String::is_empty")]
    pub video_id: String,
    #[serde(skip_serializing_if = "String::is_empty")]
    pub titulo: String,
    #[serde(skip_serializing_if = "String::is_empty")]
    pub artista: String,
    #[serde(skip_serializing_if = "String::is_empty")]
    pub album: String,
    #[serde(skip_serializing_if = "String::is_empty")]
    pub thumb: String,
    /// Duración de la pista (segundos; 0 si no se sabe).
    #[serde(skip_serializing_if = "cero_f64")]
    pub duracion: f64,
    /// Segundos escuchados de verdad (solo esta app); 0 si no se sabe.
    #[serde(skip_serializing_if = "cero_u32")]
    pub segundos: u32,
    #[serde(skip_serializing_if = "no")]
    pub completada: bool,
    #[serde(skip_serializing_if = "no")]
    pub saltada: bool,
    /// `mac`, `linux`, `windows`, `movil` (o fuera de esta app) o vacío.
    #[serde(skip_serializing_if = "String::is_empty")]
    pub dispositivo: String,
    /// Desde dónde sonó (solo esta app): `album`, `playlist`, `radio`, `lista`, `temporal`…
    #[serde(skip_serializing_if = "String::is_empty")]
    pub contexto: String,
    #[serde(skip_serializing_if = "String::is_empty")]
    pub contexto_id: String,
    /// Token para quitarla del historial de YouTube Music (solo `Y`).
    #[serde(skip_serializing_if = "String::is_empty")]
    pub feedback_token: String,
    /// Enviada por esta app a ListenBrainz (`submission_client = "musicplayer"`).
    #[serde(skip_serializing_if = "no")]
    pub de_esta_app: bool,
    /// Fuente que dio la hora, el nombre y el `videoId` (para decidir al fusionar).
    #[serde(skip)]
    pub fuente_hora: u8,
    #[serde(skip)]
    pub fuente_nombre: u8,
    #[serde(skip)]
    pub fuente_video: u8,
    /// Fila del índice (0 si aún no está).
    #[serde(skip)]
    pub id: i64,
}

impl Escucha {
    /// Cruda con hora exacta.
    pub fn exacta(fuente: u8, uid: String, inicio: i64, desfase: i32) -> Self {
        let mut escucha = Self {
            uid,
            fuentes: fuente,
            inicio,
            inicio_min: inicio,
            inicio_max: inicio,
            desfase,
            precision: Precision::Exacta,
            ..Self::default()
        };
        escucha.marcar_origen();
        escucha
    }

    /// Apunta qué fuente da cada campo (en una cruda, la única que tiene).
    pub fn marcar_origen(&mut self) {
        let fuente = self.fuentes;
        self.fuente_hora = fuente;
        self.fuente_nombre = fuente;
        self.fuente_video = if self.video_id.is_empty() { 0 } else { fuente };
    }

    /// Segundos que cuentan para los totales: los reales de esta app o, si no, la duración (o
    /// 200 s si tampoco se sabe).
    pub fn segundos_efectivos(&self) -> u32 {
        if self.fuentes & L != 0 && self.segundos > 0 {
            self.segundos
        } else if self.duracion > 0.0 {
            self.duracion.round() as u32
        } else {
            200
        }
    }

    /// Clave de la obra: artista principal y título normalizados.
    pub fn clave_obra(&self) -> String {
        clave_obra(&self.artista, &self.titulo)
    }
}

/// Clave de la obra (la canción como idea): artista principal y título normalizados con
/// `listenbrainz::normalize`, que quita paréntesis y vale para cualquier alfabeto.
pub fn clave_obra(artista: &str, titulo: &str) -> String {
    let titulo_n = normalize(titulo);
    let titulo_n = if titulo_n.is_empty() { titulo.trim().to_lowercase() } else { titulo_n };
    format!("{}\u{1f}{}", normalize(main_artist(artista)), titulo_n)
}

/// Artista principal normalizado (para agrupar por artista).
pub fn artista_normal(artista: &str) -> String {
    let n = normalize(main_artist(artista));
    if n.is_empty() { artista.trim().to_lowercase() } else { n }
}

/// ¿Está escrito sobre todo en alfabeto latino?
fn latino(texto: &str) -> bool {
    let letras: Vec<char> = texto.chars().filter(|c| c.is_alphabetic()).collect();
    !letras.is_empty() && letras.iter().filter(|c| (**c as u32) < 0x250).count() * 2 > letras.len()
}

/// Separación entre los intervalos de dos escuchas (0 si se solapan).
pub fn distancia(a: &Escucha, b: &Escucha) -> i64 {
    (a.inicio_min - b.inicio_max).max(b.inicio_min - a.inicio_max).max(0)
}

fn mismo_artista(a: &Escucha, b: &Escucha) -> bool {
    let (x, y) = (artista_normal(&a.artista), artista_normal(&b.artista));
    !x.is_empty() && !y.is_empty() && (x == y || x.contains(&y) || y.contains(&x))
}

/// ¿Es la misma obra? El título coincide (con añadidos como «Remastered»), o el artista coincide y
/// los títulos están en alfabetos distintos (japonés y romaji) con una duración parecida.
pub fn misma_obra(a: &Escucha, b: &Escucha) -> bool {
    if same_name(&a.titulo, &b.titulo) {
        return true;
    }
    let duracion_parecida = a.duracion <= 0.0 || b.duracion <= 0.0 || (a.duracion - b.duracion).abs() <= 10.0;
    mismo_artista(a, b) && latino(&a.titulo) != latino(&b.titulo) && duracion_parecida
}

/// Regla por la que dos escuchas son la misma, de más a menos fuerte.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum Regla {
    /// La misma escucha vista por otro servicio: lo que esta app envió a ListenBrainz o Last.fm.
    Identidad,
    /// Mismo `videoId` con las ventanas de tiempo solapadas (±3 min).
    MismoVideo,
    /// Misma obra con las horas a menos de `max(duración, 4 min)`.
    MismaObra,
}

/// ¿Son `nueva` y `vieja` la misma escucha? Devuelve la regla y la distancia en segundos.
/// Nunca une dos escuchas que compartan una fuente: dos escuchas reales seguidas son dos.
pub fn empareja(nueva: &Escucha, vieja: &Escucha) -> Option<(Regla, i64)> {
    if nueva.fuentes & vieja.fuentes != 0 {
        return None;
    }
    let distancia = distancia(nueva, vieja);
    let parecidas = misma_obra(nueva, vieja) || mismo_artista(nueva, vieja);
    // 1. Identidad: el envío de esta app a ListenBrainz, o un scrobble de Last.fm con la hora de
    //    inicio de la escucha local (a ±2 s; el de ListenBrainz se da por bueno a ±10 s).
    let local = |x: &Escucha| x.fuentes & L != 0;
    let de_app = (local(nueva) && vieja.de_esta_app) || (local(vieja) && nueva.de_esta_app);
    let lastfm = (local(nueva) && vieja.fuentes & F != 0) || (local(vieja) && nueva.fuentes & F != 0);
    if parecidas && ((de_app && distancia <= 10) || (lastfm && distancia <= 2)) {
        return Some((Regla::Identidad, distancia));
    }
    // 2. Mismo vídeo con las ventanas solapadas.
    if !nueva.video_id.is_empty() && nueva.video_id == vieja.video_id && distancia <= 180 {
        return Some((Regla::MismoVideo, distancia));
    }
    // 3. Misma obra cerca en el tiempo.
    let ventana = nueva.duracion.max(vieja.duracion).max(240.0) as i64;
    if misma_obra(nueva, vieja) && distancia < ventana {
        return Some((Regla::MismaObra, distancia));
    }
    None
}

/// La mejor candidata para `nueva` (la regla más fuerte y, a igualdad, la más cercana).
pub fn elegir(nueva: &Escucha, candidatas: &[Escucha]) -> Option<usize> {
    candidatas
        .iter()
        .enumerate()
        .filter_map(|(i, vieja)| empareja(nueva, vieja).map(|(regla, distancia)| (regla, distancia, i)))
        .min()
        .map(|(_, _, i)| i)
}

/// Rango de la hora de cada fuente: esta app > ListenBrainz ≈ Last.fm > Takeout > YouTube Music.
fn rango_hora(fuente: u8) -> u8 {
    match fuente {
        L => 0,
        B | F => 1,
        T => 2,
        _ => 3,
    }
}

/// Rango del nombre: esta app y YouTube Music (el idioma de la cuenta) > Takeout > scrobblers.
fn rango_nombre(fuente: u8) -> u8 {
    match fuente {
        L | Y => 0,
        T => 1,
        F | B => 2,
        _ => 3,
    }
}

/// Rango del `videoId` (lo que se puede reproducir): esta app > YouTube Music > Takeout.
fn rango_video(fuente: u8) -> u8 {
    match fuente {
        L => 0,
        Y => 1,
        T => 2,
        _ => 3,
    }
}

/// Une la cruda `nueva` a la escucha `vieja` campo a campo (gana la mejor fuente de cada uno).
pub fn fusionar(vieja: &mut Escucha, nueva: &Escucha) {
    let nueva_fuente = nueva.fuentes;
    // Hora: la más precisa; a igual precisión, la mejor fuente o el intervalo más estrecho.
    let clave_hora = |e: &Escucha, fuente: u8| (e.precision, rango_hora(fuente), e.inicio_max - e.inicio_min);
    if clave_hora(nueva, nueva_fuente) < clave_hora(vieja, vieja.fuente_hora) {
        vieja.inicio = nueva.inicio;
        vieja.inicio_min = nueva.inicio_min;
        vieja.inicio_max = nueva.inicio_max;
        vieja.precision = nueva.precision;
        vieja.desfase = nueva.desfase;
        vieja.fuente_hora = nueva_fuente;
    } else if vieja.precision != Precision::Exacta && nueva.precision != Precision::Exacta {
        // Dos intervalos: la intersección, si existe, acota más.
        let (min, max) = (vieja.inicio_min.max(nueva.inicio_min), vieja.inicio_max.min(nueva.inicio_max));
        if min <= max {
            vieja.inicio_min = min;
            vieja.inicio_max = max;
            vieja.inicio = min + (max - min) / 2;
        }
    }
    // Título, artista, álbum y carátula.
    let mejor_nombre = rango_nombre(nueva_fuente) < rango_nombre(vieja.fuente_nombre) || vieja.titulo.is_empty();
    if mejor_nombre && !nueva.titulo.is_empty() {
        vieja.titulo = nueva.titulo.clone();
        vieja.artista = nueva.artista.clone();
        if !nueva.album.is_empty() {
            vieja.album = nueva.album.clone();
        }
        if !nueva.thumb.is_empty() {
            vieja.thumb = nueva.thumb.clone();
        }
        vieja.fuente_nombre = nueva_fuente;
    }
    if vieja.album.is_empty() {
        vieja.album = nueva.album.clone();
    }
    if vieja.thumb.is_empty() {
        vieja.thumb = nueva.thumb.clone();
    }
    if nueva.duracion > 0.0 && (vieja.duracion <= 0.0 || nueva_fuente & (L | Y) != 0) {
        vieja.duracion = nueva.duracion;
    }
    // Lo que se puede reproducir.
    if !nueva.video_id.is_empty() && (vieja.video_id.is_empty() || rango_video(nueva_fuente) < rango_video(vieja.fuente_video)) {
        vieja.video_id = nueva.video_id.clone();
        vieja.fuente_video = nueva_fuente;
    }
    // Solo esta app sabe cuánto se escuchó, si se saltó, desde dónde y en qué equipo.
    if nueva_fuente & L != 0 {
        vieja.segundos = nueva.segundos;
        vieja.saltada = nueva.saltada;
        vieja.completada = nueva.completada;
        vieja.contexto = nueva.contexto.clone();
        vieja.contexto_id = nueva.contexto_id.clone();
        vieja.dispositivo = nueva.dispositivo.clone();
    } else {
        if vieja.fuentes & L == 0 {
            vieja.completada |= nueva.completada;
        }
        if vieja.dispositivo.is_empty() {
            vieja.dispositivo = nueva.dispositivo.clone();
        }
    }
    if nueva_fuente & Y != 0 && !nueva.feedback_token.is_empty() {
        vieja.feedback_token = nueva.feedback_token.clone();
    }
    vieja.de_esta_app |= nueva.de_esta_app;
    vieja.fuentes |= nueva_fuente;
}

#[cfg(test)]
mod tests {
    use super::*;

    fn cruda(fuente: u8, inicio: i64, titulo: &str, artista: &str, video: &str) -> Escucha {
        let mut e = Escucha::exacta(fuente, format!("{fuente}:{inicio}:{titulo}"), inicio, 60);
        e.titulo = titulo.into();
        e.artista = artista.into();
        e.video_id = video.into();
        e.duracion = 200.0;
        e.marcar_origen();
        e
    }

    fn intervalo(fuente: u8, min: i64, max: i64, titulo: &str, artista: &str, video: &str) -> Escucha {
        let mut e = cruda(fuente, min + (max - min) / 2, titulo, artista, video);
        e.inicio_min = min;
        e.inicio_max = max;
        e.precision = Precision::Intervalo;
        e
    }

    #[test]
    fn local_y_youtube_music_por_video() {
        let mut local = cruda(L, 10_000, "夜に駆ける", "YOASOBI", "x8VYWazR5mE");
        local.segundos = 190;
        local.contexto = "album".into();
        local.dispositivo = "mac".into();
        let mut youtube = intervalo(Y, 9_000, 12_000, "夜に駆ける", "YOASOBI", "x8VYWazR5mE");
        youtube.feedback_token = "tok".into();
        assert_eq!(empareja(&youtube, &local).map(|r| r.0), Some(Regla::MismoVideo));
        fusionar(&mut local, &youtube);
        assert_eq!(local.fuentes, L | Y);
        assert_eq!(local.precision, Precision::Exacta);
        assert_eq!(local.inicio, 10_000);
        assert_eq!(local.segundos, 190);
        assert_eq!(local.feedback_token, "tok");
        // Al revés (llega antes YouTube Music) el resultado es el mismo: gana la hora exacta.
        let mut otra = youtube.clone();
        let mut l2 = cruda(L, 10_000, "夜に駆ける", "YOASOBI", "x8VYWazR5mE");
        l2.segundos = 190;
        fusionar(&mut otra, &l2);
        assert_eq!((otra.inicio, otra.precision, otra.segundos), (10_000, Precision::Exacta, 190));
    }

    #[test]
    fn local_y_lastfm_identidad() {
        let local = cruda(L, 50_000, "Copenhague", "Vetusta Morla", "abc");
        let lastfm = cruda(F, 50_001, "Copenhague", "Vetusta Morla", "");
        assert_eq!(empareja(&lastfm, &local).map(|r| r.0), Some(Regla::Identidad));
        let mut unida = local.clone();
        fusionar(&mut unida, &lastfm);
        assert_eq!((unida.fuentes, unida.video_id.as_str()), (L | F, "abc"));
    }

    #[test]
    fn local_y_listenbrainz_de_esta_app() {
        let local = cruda(L, 70_000, "Lemon", "Kenshi Yonezu", "v1");
        let mut lb = cruda(B, 70_006, "Lemon", "米津玄師, Kenshi Yonezu", "");
        lb.de_esta_app = true;
        assert_eq!(empareja(&lb, &local).map(|r| r.0), Some(Regla::Identidad));
    }

    #[test]
    fn lastfm_y_listenbrainz_misma_obra() {
        // Pano Scrobbler envía el mismo scrobble a los dos servicios.
        let lastfm = cruda(F, 80_000, "アイドル", "YOASOBI", "");
        let lb = cruda(B, 80_030, "アイドル", "YOASOBI", "");
        assert_eq!(empareja(&lb, &lastfm).map(|r| r.0), Some(Regla::MismaObra));
        // Japonés y romaji del mismo artista y duración: la misma obra.
        let romaji = cruda(B, 80_010, "Idol", "YOASOBI", "");
        assert!(misma_obra(&lastfm, &romaji));
        // Mismo artista, dos títulos en alfabeto latino: dos obras distintas.
        let a = cruda(F, 90_000, "Copenhague", "Vetusta Morla", "");
        let b = cruda(B, 90_000, "Maldita dulzura", "Vetusta Morla", "");
        assert!(empareja(&b, &a).is_none());
        // Demasiado lejos en el tiempo.
        let lejos = cruda(B, 80_000 + 600, "アイドル", "YOASOBI", "");
        assert!(empareja(&lejos, &lastfm).is_none());
    }

    #[test]
    fn dos_escuchas_de_la_misma_fuente_no_se_unen() {
        let primera = cruda(L, 1_000, "Lemon", "Kenshi Yonezu", "v1");
        let segunda = cruda(L, 1_250, "Lemon", "Kenshi Yonezu", "v1");
        assert!(empareja(&segunda, &primera).is_none());
        // Tampoco una cruda de Last.fm con una escucha que ya tiene Last.fm.
        let mut unida = primera.clone();
        fusionar(&mut unida, &cruda(F, 1_001, "Lemon", "Kenshi Yonezu", ""));
        assert!(empareja(&cruda(F, 1_002, "Lemon", "Kenshi Yonezu", ""), &unida).is_none());
    }

    #[test]
    fn elige_la_regla_mas_fuerte() {
        let nueva = cruda(T, 5_000, "Lemon", "Kenshi Yonezu", "v1");
        let candidatas = vec![
            cruda(F, 5_010, "Lemon", "Kenshi Yonezu", ""),
            cruda(L, 5_100, "Lemon", "Kenshi Yonezu", "v1"),
        ];
        assert_eq!(elegir(&nueva, &candidatas), Some(1));
    }

    #[test]
    fn intervalos_se_estrechan() {
        let mut a = intervalo(Y, 0, 1_000, "x", "y", "v");
        let b = {
            let mut b = intervalo(T, 400, 2_000, "x", "y", "v");
            b.precision = Precision::Dia;
            b
        };
        fusionar(&mut a, &b);
        assert_eq!((a.inicio_min, a.inicio_max), (400, 1_000));
    }

    #[test]
    fn claves_y_fuentes() {
        assert_eq!(fuentes_texto(L | Y | B), "LYB");
        assert_eq!(fuentes_de_texto("LYB"), L | Y | B);
        assert_eq!(clave_obra("YOASOBI feat. X", "夜に駆ける (Remastered)"), clave_obra("yoasobi", "夜に駆ける"));
    }
}
