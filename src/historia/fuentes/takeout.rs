//! Importadores en streaming (F3 y F6): nunca cargan el archivo entero.
//!
//! - **Google Takeout** (`watch-history.json`, suelto o dentro del `.zip`): solo las entradas de
//!   YouTube Music (`header == "YouTube Music"` o enlace a `music.youtube.com`), sin los prefijos
//!   «Has visto »/«Watched » ni el « - Topic» de los canales de artista.
//! - **ListenBrainz**: su exportación (`.zip` con `listens/AAAA/M.jsonl`, o un JSON o JSONL).
//! - **Last.fm**: CSV (con cabecera `uts,…` o las cuatro columnas `artista,álbum,pista,fecha`) o
//!   el JSON de `user.getRecentTracks`.
//! - **El propio formato**: la exportación de la historia (JSON) y los diarios (`diario-*.jsonl`).
//!
//! Cada lector va pasando lotes de escuchas crudas a `lote`, que las indexa.

use std::{
    fmt,
    fs::File,
    io::{BufRead, BufReader, Read},
    path::Path,
};

use serde::de::{Deserializer as _, MapAccess, SeqAccess, Visitor};
use serde_json::Value;

use super::zip;
use crate::historia::{
    fusion::{self, Escucha, Precision},
    tiempo,
};

/// Escuchas por lote.
pub const LOTE: usize = 2000;

/// Qué se leyó.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Lectura {
    /// Formato reconocido («Google Takeout», «ListenBrainz», «Last.fm», «Historia»).
    pub formato: String,
    /// Entradas leídas del archivo.
    pub leidas: usize,
    /// Escuchas aceptadas (pasadas a `lote`).
    pub aceptadas: usize,
    /// Entradas descartadas (vídeos de YouTube, filas sin fecha…).
    pub descartadas: usize,
}

/// Va juntando escuchas y las entrega por lotes.
struct Recolector<'a> {
    lote: Vec<Escucha>,
    entregar: &'a mut dyn FnMut(Vec<Escucha>) -> Result<(), String>,
    lectura: Lectura,
    error: Option<String>,
}

impl Recolector<'_> {
    fn anotar(&mut self, formato: &str, escucha: Option<Escucha>) {
        self.lectura.leidas += 1;
        if self.lectura.formato.is_empty() && escucha.is_some() {
            self.lectura.formato = formato.to_owned();
        }
        match escucha {
            Some(escucha) => {
                self.lectura.aceptadas += 1;
                self.lote.push(escucha);
                if self.lote.len() >= LOTE {
                    self.vaciar();
                }
            }
            None => self.lectura.descartadas += 1,
        }
    }

    fn vaciar(&mut self) {
        if self.lote.is_empty() || self.error.is_some() {
            return;
        }
        if let Err(error) = (self.entregar)(std::mem::take(&mut self.lote)) {
            self.error = Some(error);
        }
    }

    /// Un elemento JSON de cualquiera de los formatos.
    fn valor(&mut self, valor: Value) {
        if let Some(pistas) = valor.pointer("/recenttracks/track").and_then(Value::as_array) {
            for pista in pistas {
                self.anotar("Last.fm", desde_lastfm(pista));
            }
            return;
        }
        if valor.get("titleUrl").is_some() || valor.get("header").is_some() {
            self.anotar("Google Takeout", desde_takeout(&valor));
        } else if valor.get("listened_at").is_some() {
            self.anotar("ListenBrainz", desde_listenbrainz(&valor));
        } else if valor.get("date").is_some() && valor.get("name").is_some() {
            self.anotar("Last.fm", desde_lastfm(&valor));
        } else if valor.get("fuentes").is_some() && valor.get("inicio").is_some() {
            self.anotar("Historia", desde_exportacion(&valor));
        } else if valor.get("t").and_then(Value::as_str) == Some("escucha") {
            let escucha = serde_json::from_value::<Escucha>(valor).ok().filter(|e| !e.uid.is_empty());
            self.anotar("Historia", escucha);
        } else {
            self.anotar("", None);
        }
    }
}

/// Visitante que recorre un array JSON elemento a elemento (o un objeto suelto) sin guardarlo.
struct Elementos<'r, 'a>(&'r mut Recolector<'a>);

impl<'de> Visitor<'de> for Elementos<'_, '_> {
    type Value = ();

    fn expecting(&self, f: &mut fmt::Formatter) -> fmt::Result {
        f.write_str("un array o un objeto JSON")
    }

    fn visit_seq<A: SeqAccess<'de>>(self, mut seq: A) -> Result<(), A::Error> {
        while let Some(valor) = seq.next_element::<Value>()? {
            self.0.valor(valor);
            if self.0.error.is_some() {
                break;
            }
        }
        Ok(())
    }

    fn visit_map<A: MapAccess<'de>>(self, map: A) -> Result<(), A::Error> {
        let valor: Value = serde::Deserialize::deserialize(serde::de::value::MapAccessDeserializer::new(map))?;
        self.0.valor(valor);
        Ok(())
    }
}

fn leer_json(lector: impl Read, recolector: &mut Recolector) -> Result<(), String> {
    let mut deserializador = serde_json::Deserializer::from_reader(BufReader::with_capacity(64 * 1024, lector));
    deserializador.deserialize_any(Elementos(recolector)).map_err(|error| format!("JSON ilegible: {error}"))
}

fn leer_jsonl(lector: impl Read, recolector: &mut Recolector) {
    for linea in BufReader::new(lector).lines() {
        let Ok(linea) = linea else { break };
        if linea.trim().is_empty() {
            continue;
        }
        match serde_json::from_str::<Value>(&linea) {
            Ok(valor) => recolector.valor(valor),
            Err(_) => recolector.anotar("", None),
        }
        if recolector.error.is_some() {
            break;
        }
    }
}

/// Importa un archivo (`.zip`, `.json`, `.jsonl` o `.csv`), entregando lotes a `entregar`.
pub fn importar_archivo(ruta: &Path, entregar: &mut dyn FnMut(Vec<Escucha>) -> Result<(), String>) -> Result<Lectura, String> {
    let nombre = ruta.file_name().map(|n| n.to_string_lossy().to_lowercase()).unwrap_or_default();
    let mut archivo = File::open(ruta).map_err(|error| format!("No se pudo abrir {}: {error}", ruta.display()))?;
    let mut recolector = Recolector { lote: Vec::new(), entregar, lectura: Lectura::default(), error: None };
    if nombre.ends_with(".zip") {
        let entradas = zip::entradas(&mut archivo)?;
        let utiles: Vec<_> = entradas
            .into_iter()
            .filter(|e| {
                let n = e.nombre.to_lowercase();
                e.tamano > 0
                    && (n.ends_with("watch-history.json")
                        || (n.contains("listens") && (n.ends_with(".jsonl") || n.ends_with(".json")))
                        || n.ends_with("scrobbles.csv"))
            })
            .collect();
        if utiles.is_empty() {
            return Err("El ZIP no trae ni watch-history.json (Takeout) ni escuchas de ListenBrainz. En Takeout, elige el formato JSON para el historial.".to_owned());
        }
        for entrada in utiles {
            let lector = zip::abrir(&mut archivo, &entrada)?;
            let n = entrada.nombre.to_lowercase();
            if n.ends_with(".jsonl") {
                leer_jsonl(lector, &mut recolector);
            } else if n.ends_with(".csv") {
                leer_csv(lector, &mut recolector);
            } else {
                leer_json(lector, &mut recolector)?;
            }
        }
    } else if nombre.ends_with(".jsonl") {
        leer_jsonl(archivo, &mut recolector);
    } else if nombre.ends_with(".csv") {
        leer_csv(archivo, &mut recolector);
    } else if nombre.ends_with(".html") {
        return Err("Ese es el historial en HTML: en Google Takeout, elige «JSON» como formato del historial de YouTube.".to_owned());
    } else {
        leer_json(archivo, &mut recolector)?;
    }
    recolector.vaciar();
    if let Some(error) = recolector.error {
        return Err(error);
    }
    if recolector.lectura.aceptadas == 0 && recolector.lectura.formato.is_empty() {
        return Err("No se reconoce el archivo: no trae escuchas de Takeout, Last.fm ni ListenBrainz.".to_owned());
    }
    Ok(recolector.lectura)
}

// ---------------------------------------------------------------------------------------------
// Conversión de cada formato

/// `videoId` de una URL de YouTube (`watch?v=…`).
pub fn video_de_url(url: &str) -> String {
    url.split(['?', '&'])
        .find_map(|parte| parte.strip_prefix("v="))
        .map(|id| id.chars().take_while(|c| c.is_ascii_alphanumeric() || *c == '-' || *c == '_').collect())
        .unwrap_or_default()
}

/// Título sin el texto de la actividad: delante en español e inglés («Has visto …», «Watched …»),
/// detrás en japonés («… を視聴しました»).
pub fn limpiar_titulo(titulo: &str) -> String {
    const PREFIJOS: [&str; 6] = ["Has visto ", "Has escuchado ", "Viste ", "Escuchaste ", "Watched ", "Listened to "];
    const SUFIJO: &str = " を視聴しました";
    let titulo = titulo.trim();
    // Con sufijo, lo de delante ya es el título: una canción puede empezar por «Watched ».
    let limpio = titulo
        .strip_suffix(SUFIJO)
        .or_else(|| PREFIJOS.iter().find_map(|prefijo| titulo.strip_prefix(prefijo)))
        .unwrap_or(titulo);
    limpio.trim().to_owned()
}

/// Artista sin el « - Topic» de los canales automáticos.
pub fn limpiar_artista(artista: &str) -> String {
    let artista = artista.trim();
    [" - Topic", " – Topic", " - Tema"].iter().find_map(|sufijo| artista.strip_suffix(sufijo)).unwrap_or(artista).trim().to_owned()
}

fn con_desfase(fuente: u8, uid: String, inicio: i64) -> Escucha {
    Escucha::exacta(fuente, uid, inicio, tiempo::desfase_local(inicio))
}

/// Una entrada de `watch-history.json`; `None` si no es de YouTube Music.
pub fn desde_takeout(valor: &Value) -> Option<Escucha> {
    let url = valor["titleUrl"].as_str().unwrap_or_default();
    let de_music = valor["header"].as_str() == Some("YouTube Music") || url.contains("music.youtube.com");
    if !de_music || valor.get("details").is_some_and(|d| d.to_string().contains("Google Ads")) {
        return None;
    }
    let video_id = video_de_url(url);
    let titulo = limpiar_titulo(valor["title"].as_str().unwrap_or_default());
    // Un vídeo borrado deja la URL como título.
    if video_id.is_empty() || titulo.is_empty() || titulo.starts_with("https://") {
        return None;
    }
    let inicio = tiempo::parse_iso(valor["time"].as_str()?)?;
    let mut escucha = con_desfase(fusion::T, format!("T:{inicio}:{video_id}"), inicio);
    escucha.titulo = titulo;
    escucha.artista = limpiar_artista(valor.pointer("/subtitles/0/name").and_then(Value::as_str).unwrap_or_default());
    escucha.video_id = video_id;
    escucha.dispositivo = "movil".to_owned();
    escucha.marcar_origen();
    Some(escucha)
}

/// Una escucha de ListenBrainz (API o exportación).
pub fn desde_listenbrainz(valor: &Value) -> Option<Escucha> {
    let inicio = valor["listened_at"].as_i64().or_else(|| valor["listened_at"].as_str().and_then(tiempo::parse_iso))?;
    let datos = &valor["track_metadata"];
    let titulo = datos["track_name"].as_str().unwrap_or_default().trim().to_owned();
    let artista = datos["artist_name"].as_str().unwrap_or_default().trim().to_owned();
    if titulo.is_empty() {
        return None;
    }
    let info = &datos["additional_info"];
    let mut escucha = con_desfase(fusion::B, format!("B:{inicio}:{}", fusion::clave_obra(&artista, &titulo)), inicio);
    escucha.album = datos["release_name"].as_str().unwrap_or_default().to_owned();
    escucha.titulo = titulo;
    escucha.artista = artista;
    escucha.duracion = info["duration_ms"].as_f64().map(|ms| ms / 1000.0).or_else(|| info["duration"].as_f64()).unwrap_or(0.0);
    escucha.de_esta_app = info["submission_client"].as_str() == Some("musicplayer");
    let origen = info["origin_url"].as_str().unwrap_or_default();
    if origen.contains("youtube.com") {
        escucha.video_id = video_de_url(origen);
    }
    escucha.completada = true;
    escucha.dispositivo = "movil".to_owned();
    escucha.marcar_origen();
    Some(escucha)
}

/// Un scrobble de Last.fm (`user.getRecentTracks`); `None` para «escuchando ahora».
pub fn desde_lastfm(valor: &Value) -> Option<Escucha> {
    if valor.pointer("/@attr/nowplaying").is_some() {
        return None;
    }
    let uts = valor.pointer("/date/uts")?;
    let inicio = uts.as_i64().or_else(|| uts.as_str().and_then(|t| t.parse().ok()))?;
    let texto = |clave: &str| -> String {
        let campo = &valor[clave];
        campo["#text"].as_str().or_else(|| campo["name"].as_str()).or_else(|| campo.as_str()).unwrap_or_default().trim().to_owned()
    };
    let (titulo, artista) = (texto("name"), texto("artist"));
    if titulo.is_empty() {
        return None;
    }
    let mut escucha = con_desfase(fusion::F, format!("F:{inicio}:{}", fusion::clave_obra(&artista, &titulo)), inicio);
    escucha.album = texto("album");
    escucha.thumb = valor["image"]
        .as_array()
        .and_then(|imagenes| imagenes.last())
        .and_then(|imagen| imagen["#text"].as_str())
        .unwrap_or_default()
        .to_owned();
    escucha.titulo = titulo;
    escucha.artista = artista;
    escucha.completada = true;
    escucha.dispositivo = "movil".to_owned();
    escucha.marcar_origen();
    Some(escucha)
}

/// Una escucha de la exportación JSON de la historia (`analitica::exportar`).
fn desde_exportacion(valor: &Value) -> Option<Escucha> {
    let texto = |clave: &str| valor[clave].as_str().unwrap_or_default().to_owned();
    let inicio = tiempo::parse_iso(&texto("inicio"))?;
    let fuentes = fusion::fuentes_de_texto(&texto("fuentes"));
    // La mejor de sus fuentes (la escucha se reimporta como una cruda de esa fuente).
    let fuente = [fusion::L, fusion::F, fusion::B, fusion::T, fusion::Y].into_iter().find(|f| fuentes & f != 0).unwrap_or(fusion::L);
    let uid = valor["uids"].as_array().and_then(|u| u.first()).and_then(Value::as_str).map(str::to_owned)
        .unwrap_or_else(|| format!("X:{inicio}:{}", texto("videoId")));
    let mut escucha = Escucha::exacta(fuente, uid, inicio, valor["desfase"].as_i64().unwrap_or(0) as i32);
    escucha.inicio_min = tiempo::parse_iso(&texto("inicioMin")).unwrap_or(inicio);
    escucha.inicio_max = tiempo::parse_iso(&texto("inicioMax")).unwrap_or(inicio);
    escucha.precision = serde_json::from_value::<Precision>(valor["precision"].clone()).unwrap_or_default();
    escucha.video_id = texto("videoId");
    escucha.titulo = texto("titulo");
    escucha.artista = texto("artista");
    escucha.album = texto("album");
    escucha.thumb = texto("thumb");
    escucha.duracion = valor["duracion"].as_f64().unwrap_or(0.0);
    escucha.segundos = valor["segundos"].as_u64().unwrap_or(0) as u32;
    escucha.completada = valor["completada"].as_bool().unwrap_or(false);
    escucha.saltada = valor["saltada"].as_bool().unwrap_or(false);
    escucha.dispositivo = texto("dispositivo");
    escucha.contexto = texto("contexto");
    escucha.contexto_id = texto("contextoId");
    escucha.marcar_origen();
    Some(escucha)
}

// ---------------------------------------------------------------------------------------------
// CSV de Last.fm

/// Campos de una línea CSV (con comillas dobles).
pub fn campos_csv(linea: &str) -> Vec<String> {
    let mut out = Vec::new();
    let mut campo = String::new();
    let mut comillas = false;
    let mut letras = linea.chars().peekable();
    while let Some(c) = letras.next() {
        match c {
            '"' if comillas && letras.peek() == Some(&'"') => {
                campo.push('"');
                letras.next();
            }
            '"' => comillas = !comillas,
            ',' if !comillas => out.push(std::mem::take(&mut campo)),
            _ => campo.push(c),
        }
    }
    out.push(campo);
    out
}

/// «31 Jan 2021 12:34» (UTC, el formato de las exportaciones de Last.fm más comunes).
fn fecha_lastfm(texto: &str) -> Option<i64> {
    const MESES: [&str; 12] = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"];
    let partes: Vec<&str> = texto.split([' ', ',']).filter(|p| !p.is_empty()).collect();
    let dia: u32 = partes.first()?.parse().ok()?;
    let mes = MESES.iter().position(|m| partes.get(1).is_some_and(|p| p.to_lowercase().starts_with(m)))? as u32 + 1;
    let anio: i32 = partes.get(2)?.parse().ok()?;
    let (hora, minuto) = partes.get(3).and_then(|h| h.split_once(':')).map_or((0, 0), |(h, m)| (h.parse().unwrap_or(0), m.parse().unwrap_or(0)));
    Some(tiempo::ts_de_local(tiempo::Fecha::new(anio, mes, dia), hora, minuto, 0))
}

fn leer_csv(lector: impl Read, recolector: &mut Recolector) {
    let mut lineas = BufReader::new(lector).lines().map_while(Result::ok).filter(|l| !l.trim().is_empty());
    let Some(primera) = lineas.next() else { return };
    let cabecera: Vec<String> = campos_csv(primera.trim_start_matches('\u{feff}')).iter().map(|c| c.trim().to_lowercase()).collect();
    let columna = |nombres: &[&str]| cabecera.iter().position(|c| nombres.contains(&c.as_str()));
    let con_cabecera = columna(&["uts", "artist", "track", "utc_time", "date"]).is_some();
    let (c_uts, c_fecha, c_artista, c_album, c_pista) = if con_cabecera {
        (columna(&["uts"]), columna(&["utc_time", "date", "time"]), columna(&["artist"]), columna(&["album"]), columna(&["track", "name", "title"]))
    } else {
        (None, Some(3), Some(0), Some(1), Some(2))
    };
    let mut fila = |campos: Vec<String>| {
        let campo = |c: Option<usize>| c.and_then(|i| campos.get(i)).map(|t| t.trim().to_owned()).unwrap_or_default();
        let inicio = c_uts.and_then(|i| campos.get(i)).and_then(|t| t.trim().parse::<i64>().ok()).or_else(|| fecha_lastfm(&campo(c_fecha)));
        let escucha = inicio.filter(|_| !campo(c_pista).is_empty()).map(|inicio| {
            let (titulo, artista) = (campo(c_pista), campo(c_artista));
            let mut escucha = con_desfase(fusion::F, format!("F:{inicio}:{}", fusion::clave_obra(&artista, &titulo)), inicio);
            escucha.titulo = titulo;
            escucha.artista = artista;
            escucha.album = campo(c_album);
            escucha.completada = true;
            escucha.dispositivo = "movil".to_owned();
            escucha.marcar_origen();
            escucha
        });
        recolector.anotar("Last.fm", escucha);
    };
    if !con_cabecera {
        fila(campos_csv(&primera));
    }
    for linea in lineas {
        fila(campos_csv(&linea));
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::historia::{almacen::tests::Temporal, fuentes::zip::tests::crear_zip};

    const TAKEOUT: &str = r#"[
      {"header": "YouTube Music", "title": "Has visto アイドル", "titleUrl": "https://music.youtube.com/watch?v=ZRtdQ81jPUQ",
       "subtitles": [{"name": "YOASOBI - Topic", "url": "x"}], "time": "2026-11-03T21:14:05.123Z", "products": ["YouTube"]},
      {"header": "YouTube", "title": "Watched Un vídeo cualquiera", "titleUrl": "https://www.youtube.com/watch?v=abc",
       "subtitles": [{"name": "Canal"}], "time": "2026-11-03T20:00:00Z"},
      {"header": "YouTube", "title": "Watched Lemon", "titleUrl": "https://music.youtube.com/watch?v=SX_ViT4Ra7k",
       "subtitles": [{"name": "Kenshi Yonezu - Topic"}], "time": "2026-11-02T08:00:00Z"},
      {"header": "YouTube Music", "title": "Has visto https://music.youtube.com/watch?v=borrado", "titleUrl": "https://music.youtube.com/watch?v=borrado",
       "time": "2026-11-01T08:00:00Z"}
    ]"#;

    fn importar(ruta: &Path) -> (Lectura, Vec<Escucha>) {
        let mut todas = Vec::new();
        let lectura = importar_archivo(ruta, &mut |lote| {
            todas.extend(lote);
            Ok(())
        })
        .unwrap();
        (lectura, todas)
    }

    #[test]
    fn takeout_en_espanol_e_ingles() {
        let dir = Temporal::new("takeout");
        let ruta = dir.0.join("watch-history.json");
        std::fs::write(&ruta, TAKEOUT).unwrap();
        let (lectura, escuchas) = importar(&ruta);
        assert_eq!(lectura.formato, "Google Takeout");
        assert_eq!((lectura.leidas, lectura.aceptadas, lectura.descartadas), (4, 2, 2));
        assert_eq!(escuchas[0].titulo, "アイドル");
        assert_eq!(escuchas[0].artista, "YOASOBI");
        assert_eq!(escuchas[0].video_id, "ZRtdQ81jPUQ");
        assert_eq!(escuchas[0].inicio, tiempo::parse_iso("2026-11-03T21:14:05Z").unwrap());
        assert_eq!(escuchas[0].fuentes, fusion::T);
        assert_eq!((escuchas[1].titulo.as_str(), escuchas[1].artista.as_str()), ("Lemon", "Kenshi Yonezu"));
        // El mismo Takeout dentro de un ZIP.
        let zip = dir.0.join("takeout-20261204.zip");
        let interno = "Takeout/YouTube y YouTube Music/historial/watch-history.json";
        std::fs::write(&zip, crear_zip(&[("Takeout/archive_browser.html", b"<html/>", false), (interno, TAKEOUT.as_bytes(), true)])).unwrap();
        let (lectura_zip, escuchas_zip) = importar(&zip);
        assert_eq!(lectura_zip.aceptadas, 2);
        assert_eq!(escuchas_zip, escuchas);
    }

    #[test]
    fn takeout_en_japones() {
        let entrada = |titulo: &str, id: &str| {
            serde_json::json!({
                "header": "YouTube Music", "title": titulo, "titleUrl": format!("https://music.youtube.com/watch?v={id}"),
                "subtitles": [{"name": "Houkago Teatime - Topic", "url": "x"}], "time": "2024-11-27T22:40:01.116Z",
                "products": ["YouTube"], "activityControls": ["YouTube の再生履歴"]
            })
        };
        let escucha = desde_takeout(&entrada("Genius…!? を視聴しました", "AmjG1ZOOBNc")).unwrap();
        assert_eq!((escucha.titulo.as_str(), escucha.artista.as_str()), ("Genius…!?", "Houkago Teatime"));
        // Un vídeo borrado también lleva el sufijo detrás de su URL.
        assert!(desde_takeout(&entrada("https://music.youtube.com/watch?v=borrado を視聴しました", "borrado")).is_none());
    }

    #[test]
    fn listenbrainz_y_lastfm() {
        let dir = Temporal::new("exportaciones");
        let lb = concat!(
            r#"{"listened_at": 1793000000, "track_metadata": {"artist_name": "Ado", "track_name": "唱", "release_name": "唱", "#,
            r#""additional_info": {"submission_client": "musicplayer", "origin_url": "https://music.youtube.com/watch?v=pgXpM4l_MwI", "duration_ms": 189000}}}"#,
            "\n",
            r#"{"listened_at": 1793000300, "track_metadata": {"artist_name": "Eve", "track_name": "廻廻奇譚"}}"#,
        );
        let zip = dir.0.join("listenbrainz_usuario.zip");
        std::fs::write(&zip, crear_zip(&[("user.json", b"{}", false), ("listens/2026/10.jsonl", lb.as_bytes(), true)])).unwrap();
        let (lectura, escuchas) = importar(&zip);
        assert_eq!((lectura.formato.as_str(), lectura.aceptadas), ("ListenBrainz", 2));
        assert!(escuchas[0].de_esta_app);
        assert_eq!((escuchas[0].video_id.as_str(), escuchas[0].duracion), ("pgXpM4l_MwI", 189.0));
        let csv = dir.0.join("scrobbles.csv");
        std::fs::write(&csv, "Vetusta Morla,Mapas,Copenhague,31 Jan 2021 12:34\n\"Los Planetas, otra\",Álbum,\"Un buen día\",01 Feb 2021 08:00\n").unwrap();
        let (lectura, escuchas) = importar(&csv);
        assert_eq!((lectura.formato.as_str(), lectura.aceptadas), ("Last.fm", 2));
        assert_eq!(escuchas[0].inicio, tiempo::parse_iso("2021-01-31T12:34:00Z").unwrap());
        assert_eq!(escuchas[1].artista, "Los Planetas, otra");
        let con_cabecera = dir.0.join("lastfm.csv");
        std::fs::write(&con_cabecera, "uts,utc_time,artist,artist_mbid,album,album_mbid,track,track_mbid\n1612096440,x,Vetusta Morla,,Mapas,,Copenhague,\n").unwrap();
        let (_, escuchas) = importar(&con_cabecera);
        assert_eq!((escuchas[0].inicio, escuchas[0].titulo.as_str()), (1_612_096_440, "Copenhague"));
        let json = dir.0.join("recent.json");
        std::fs::write(&json, r##"{"recenttracks": {"track": [
            {"name": "Ahora", "artist": {"#text": "X"}, "@attr": {"nowplaying": "true"}},
            {"name": "Lemon", "artist": {"#text": "Kenshi Yonezu"}, "album": {"#text": "Lemon"}, "date": {"uts": "1793000000"},
             "image": [{"#text": "p.jpg"}, {"#text": "g.jpg"}]}]}}"##).unwrap();
        let (lectura, escuchas) = importar(&json);
        assert_eq!((lectura.aceptadas, lectura.descartadas), (1, 1));
        assert_eq!(escuchas[0].thumb, "g.jpg");
    }

    #[test]
    fn limpieza() {
        assert_eq!(limpiar_titulo("Watched Lemon"), "Lemon");
        assert_eq!(limpiar_titulo("Has visto 夜に駆ける"), "夜に駆ける");
        assert_eq!(limpiar_titulo("おはよう、またあした を視聴しました"), "おはよう、またあした");
        assert_eq!(limpiar_titulo("Watched Lemon を視聴しました"), "Watched Lemon");
        assert_eq!(limpiar_artista("Ado - Topic"), "Ado");
        assert_eq!(video_de_url("https://music.youtube.com/watch?v=abc_-1&list=x"), "abc_-1");
        assert_eq!(campos_csv(r#"a,"b, c","d ""e""""#), ["a", "b, c", "d \"e\""]);
        let html = Temporal::new("html");
        let ruta = html.0.join("historial.html");
        std::fs::write(&ruta, "<html/>").unwrap();
        assert!(importar_archivo(&ruta, &mut |_| Ok(())).unwrap_err().contains("JSON"));
    }
}
