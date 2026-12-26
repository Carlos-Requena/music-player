//! La edición de aquí de una canción guardada en la de otro país (ADR-50).
//!
//! Un disco puede estar dos veces en YouTube Music: «原神 - 真珠の歌Vol.6» para Japón y «The Shimmering
//! Voyage Vol. 6» para el resto. Son las mismas grabaciones con otro `videoId`, y la que no es de tu país no
//! suena por ninguna vía: YouTube mira desde dónde te conectas, no lo que se le pida. Pero sí enseña su
//! ficha y la lista de su disco, con duraciones. Con eso basta: el disco de aquí es el del mismo artista con
//! las mismas duraciones en los mismos puestos, y la canción, la de su puesto. Ni se traduce ni se adivina.
//!
//! Cada disco emparejado sirve para todas sus canciones, y se recuerda en `<caché>/musicplayer/ediciones.json`.
//! Si no hay disco que comparar (un single, un recopilatorio), se busca la canción y se toma el primer
//! resultado que sea la misma (`same_song`). Todo se pide sin la cuenta, que es lo que se puede oír aquí.

use std::{
    collections::{BTreeMap, HashMap, HashSet},
    fs,
    path::{Path, PathBuf},
    sync::{Arc, LazyLock, Mutex},
    thread,
};

use serde::{Deserialize, Serialize};

use crate::ytm::{self, Disco, Ficha, Item, Track};

/// Discos de la discografía que se comparan como mucho, y cuántos a la vez.
const DISCOS: usize = 24;
const A_LA_VEZ: usize = 4;

#[derive(Default, Serialize, Deserialize)]
#[serde(default)]
struct Guardado {
    /// `videoId` que no suena aquí → el de la edición que sí.
    parejas: BTreeMap<String, String>,
}

#[derive(Default)]
struct Estado {
    guardado: Guardado,
    /// Buscadas en esta sesión sin encontrar nada: no se repite.
    sin: HashSet<String>,
}

static ESTADO: LazyLock<Mutex<Estado>> =
    LazyLock::new(|| Mutex::new(Estado { guardado: ruta().map(|ruta| lee(&ruta)).unwrap_or_default(), sin: HashSet::new() }));

/// Un cerrojo por disco: seis canciones del mismo que se piden a la vez lo emparejan una.
static EN_CURSO: LazyLock<Mutex<HashMap<String, Arc<Mutex<()>>>>> = LazyLock::new(Default::default);

fn ruta() -> Option<PathBuf> {
    dirs::cache_dir().map(|dir| dir.join("musicplayer").join("ediciones.json"))
}

/// Lo recordado; si no se puede leer no importa: es caché.
fn lee(ruta: &Path) -> Guardado {
    fs::read_to_string(ruta).ok().and_then(|texto| serde_json::from_str(&texto).ok()).unwrap_or_default()
}

fn escribe(ruta: &Path, guardado: &Guardado) -> std::io::Result<()> {
    if let Some(dir) = ruta.parent() {
        fs::create_dir_all(dir)?;
    }
    let parcial = ruta.with_extension("json.nuevo");
    fs::write(&parcial, serde_json::to_string(guardado)?)?;
    fs::rename(&parcial, ruta)
}

/// La edición de aquí de `video_id`, si ya se sabe.
pub fn de(video_id: &str) -> Option<String> {
    ESTADO.lock().ok()?.guardado.parejas.get(video_id).cloned()
}

/// Ya se buscó en esta sesión y no la hay.
pub fn sin_otra(video_id: &str) -> bool {
    ESTADO.lock().is_ok_and(|estado| estado.sin.contains(video_id))
}

/// Recuerda parejas nuevas.
pub fn apunta(nuevas: impl IntoIterator<Item = (String, String)>) {
    let Ok(mut estado) = ESTADO.lock() else { return };
    estado.guardado.parejas.extend(nuevas.into_iter().filter(|(esta, otra)| esta != otra));
    guarda(&estado);
}

/// La pareja recordada ya no vale (la han retirado, o estás en el país de la otra).
pub fn olvida(video_id: &str) {
    let Ok(mut estado) = ESTADO.lock() else { return };
    if estado.guardado.parejas.remove(video_id).is_some() {
        guarda(&estado);
    }
}

fn guarda(estado: &Estado) {
    if let Some(Err(error)) = ruta().map(|ruta| escribe(&ruta, &estado.guardado)) {
        eprintln!("guardar en ediciones.json: {error}");
    }
}

/// Ediciones de aquí de una canción que no suena, la más segura primero. `title`, `artist` y `duration` son
/// lo que se sabe de ella (puede no saberse nada: lo importado no trae duración); manda su ficha en YouTube.
/// Bloquea (de una a unas pocas peticiones): desde un hilo de trabajo.
pub fn busca(video_id: &str, title: &str, artist: &str, duration: f64) -> Vec<String> {
    let ficha = ytm::ficha(video_id).unwrap_or_else(|error| {
        eprintln!("ficha de {video_id}: {error}");
        let pista = Track { title: title.into(), artist: artist.into(), duration, video_id: video_id.into(), ..Track::default() };
        Ficha { pista, ..Ficha::default() }
    });
    let cerrojo = EN_CURSO.lock().map(|mut discos| discos.entry(ficha.disco.clone()).or_default().clone()).unwrap_or_default();
    let _turno = (!ficha.disco.is_empty()).then(|| cerrojo.lock());
    // La que se esperaba ha podido emparejar el disco entero.
    if let Some(otra) = de(video_id) {
        return vec![otra];
    }

    let halladas = ytm::busca_canciones(&format!("{} {}", ficha.pista.title, main_artist(&ficha.pista.artist)))
        .inspect_err(|error| eprintln!("otra edición de {video_id}: {error}"));
    let ha_buscado = halladas.is_ok();
    let halladas = halladas.unwrap_or_default();
    if let Some((disco, parejas)) = por_disco(&ficha, &halladas) {
        eprintln!("«{}» es aquí «{disco}»: {} canciones emparejadas", ficha.titulo_disco, parejas.len());
        let otra = parejas.iter().find(|(esta, _)| esta == video_id).map(|(_, otra)| otra.clone());
        apunta(parejas);
        if let Some(otra) = otra {
            return vec![otra];
        }
    }
    // Con el título traducido solo cuentan los primeros resultados: más abajo, la misma duración y el
    // mismo artista pueden ser otra canción del mismo disco.
    let pista = &ficha.pista;
    let iguales: Vec<String> = halladas
        .iter()
        .enumerate()
        .filter(|(puesto, (otra, _))| otra.video_id != video_id && same_song(&pista.title, &pista.artist, pista.duration, otra, *puesto < 5))
        .map(|(_, (otra, _))| otra.video_id.clone())
        .take(3)
        .collect();
    if iguales.is_empty() && ha_buscado {
        if let Ok(mut estado) = ESTADO.lock() {
            estado.sin.insert(video_id.to_owned());
        }
    }
    iguales
}

/// El disco de aquí que es el de `ficha`, y sus canciones emparejadas. Primero se miran los discos de lo
/// que ha dado el buscador (suele ser el primero); si no, los que el artista sacó ese año.
fn por_disco(ficha: &Ficha, halladas: &[(Track, String)]) -> Option<(String, Vec<(String, String)>)> {
    if ficha.disco.is_empty() {
        return None;
    }
    let nuestro = ytm::disco(&ficha.disco).inspect_err(|error| eprintln!("disco {}: {error}", ficha.disco)).ok()?;
    // De un single no hay lista que comparar.
    if nuestro.filas.len() < 2 {
        return None;
    }
    let mut vistos = HashSet::from([ficha.disco.clone()]);
    let mut del_buscador: Vec<String> = halladas.iter().take(8).map(|(_, disco)| disco.clone()).filter(|disco| !disco.is_empty() && vistos.insert(disco.clone())).collect();
    del_buscador.truncate(A_LA_VEZ);
    if let Some(hallado) = compara(&nuestro, &del_buscador) {
        return Some(hallado);
    }
    let suyos = ytm::discografia(&ficha.artista).inspect_err(|error| eprintln!("discografía: {error}")).ok()?;
    let mut del_ano: Vec<Item> = suyos.into_iter().filter(|disco| disco.subtitle.contains(&ficha.ano) && vistos.insert(disco.browse_id.clone())).collect();
    ordena_por_parecido(&ficha.titulo_disco, &mut del_ano);
    del_ano.truncate(DISCOS);
    let ids: Vec<String> = del_ano.into_iter().map(|disco| disco.browse_id).collect();
    ids.chunks(A_LA_VEZ).find_map(|tanda| compara(&nuestro, tanda))
}

/// Pide `discos` a la vez y devuelve el primero que tiene las mismas canciones que `nuestro`.
fn compara(nuestro: &Disco, discos: &[String]) -> Option<(String, Vec<(String, String)>)> {
    let pedidos: Vec<Option<Disco>> = thread::scope(|hilos| {
        let hilos: Vec<_> = discos.iter().map(|disco| hilos.spawn(|| ytm::disco(disco).ok())).collect();
        hilos.into_iter().map(|hilo| hilo.join().ok().flatten()).collect()
    });
    pedidos.into_iter().flatten().find_map(|otro| Some((otro.titulo.clone(), empareja(nuestro, &otro)?)))
}

/// Las canciones de `nuestro` con las de `otro`, si son el mismo disco: tantas canciones y las mismas
/// duraciones en los mismos puestos (en uno largo se perdona una de cada diez; en uno corto, ninguna, y al
/// segundo). Solo salen las que de verdad duran lo mismo y se pueden oír.
fn empareja(nuestro: &Disco, otro: &Disco) -> Option<Vec<(String, String)>> {
    let cuantas = nuestro.filas.len();
    if cuantas < 2 || cuantas != otro.filas.len() {
        return None;
    }
    let margen = if cuantas < 4 { 0.0 } else { 1.0 };
    let iguales: Vec<_> = nuestro
        .filas
        .iter()
        .zip(&otro.filas)
        .filter(|(esta, aquella)| esta.duracion > 0.0 && (esta.duracion - aquella.duracion).abs() <= margen)
        .collect();
    let bastan = if cuantas < 4 { iguales.len() == cuantas } else { iguales.len() * 10 >= cuantas * 9 };
    let parejas: Vec<_> = iguales
        .into_iter()
        .filter(|(esta, aquella)| !aquella.gris && !aquella.video_id.is_empty() && esta.video_id != aquella.video_id)
        .map(|(esta, aquella)| (esta.video_id.clone(), aquella.video_id.clone()))
        .collect();
    (bastan && !parejas.is_empty()).then_some(parejas)
}

/// Delante, los discos cuyo título comparte con `titulo` letras latinas y números («Vol.6» y «Vol. 6»), que
/// es lo que no se traduce; pesa más lo que tienen pocos.
fn ordena_por_parecido(titulo: &str, discos: &mut [Item]) {
    let nuestros = trozos(titulo);
    let suyos: Vec<HashSet<String>> = discos.iter().map(|disco| trozos(&disco.title)).collect();
    let peso = |trozo: &String| 1000 / suyos.iter().filter(|otros| otros.contains(trozo)).count().max(1);
    discos.sort_by_cached_key(|disco| std::cmp::Reverse(trozos(&disco.title).intersection(&nuestros).map(peso).sum::<usize>()));
}

/// Palabras latinas y números sueltos de un título, en minúsculas («真珠の歌Vol.6» → «vol», «6»).
fn trozos(titulo: &str) -> HashSet<String> {
    let mut trozos = HashSet::new();
    let mut trozo = String::new();
    for letra in titulo.chars().map(|letra| letra.to_ascii_lowercase()).chain([' ']) {
        let sigue = trozo.chars().last().is_none_or(|anterior| anterior.is_ascii_digit() == letra.is_ascii_digit());
        if !letra.is_ascii_alphanumeric() || !sigue {
            trozos.insert(std::mem::take(&mut trozo));
        }
        if letra.is_ascii_alphanumeric() {
            trozo.push(letra);
        }
    }
    trozos.remove("");
    trozos
}

/// Palabras de un título o artista, en minúsculas y sin signos (los kanji y kana cuentan).
fn words(text: &str) -> Vec<String> {
    text.to_lowercase().split(|c: char| !c.is_alphanumeric()).filter(|word| !word.is_empty()).map(str::to_owned).collect()
}

/// Primer artista de «A y B», «A & B», «A, B» o «A feat. B».
fn main_artist(artist: &str) -> &str {
    [" y ", " & ", ", ", " feat", " ft.", " x "]
        .iter()
        .filter_map(|separator| artist.find(separator))
        .min()
        .map_or(artist, |end| &artist[..end])
        .trim()
}

/// Si `candidate` es la misma canción, sin que una sea otra versión (instrumental, remix…):
/// - las palabras de un título dentro de las del otro («さざ波 La vaguelette» y «La vaguelette»)
///   y, o el mismo artista principal con la duración a ±3 s, o, si el artista viene traducido
///   («物語シリーズ» y «MONOGATARI Series»), la duración a ±1 s;
/// - o, con el título traducido («終焉のフィナーレ» y «Caelestinum Finale Termini»), el mismo
///   artista principal y la duración a ±1 s, solo entre los primeros resultados (`top`).
fn same_song(title: &str, artist: &str, duration: f64, candidate: &Track, top: bool) -> bool {
    let (ours, theirs) = (words(title), words(&candidate.title));
    let variants = ["instrumental", "inst", "remix", "live", "karaoke", "acoustic", "cover", "sped", "slowed"];
    if variants.iter().any(|variant| ours.iter().any(|w| w == variant) != theirs.iter().any(|w| w == variant)) {
        return false;
    }
    let difference = (duration > 0.0 && candidate.duration > 0.0).then(|| (duration - candidate.duration).abs());
    let exact = difference.is_some_and(|d| d <= 1.0);
    let same_artist = words(main_artist(artist)) == words(main_artist(&candidate.artist));
    let (short, long) = if ours.len() <= theirs.len() { (&ours, &theirs) } else { (&theirs, &ours) };
    let same_title = !short.is_empty() && short.iter().all(|word| long.contains(word));
    if same_title {
        exact || (same_artist && difference.is_none_or(|d| d <= 3.0))
    } else {
        top && same_artist && exact
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::ytm::Fila;

    fn track(title: &str, artist: &str, duration: f64) -> Track {
        Track { title: title.into(), artist: artist.into(), duration, ..Default::default() }
    }

    #[test]
    fn reconoce_otra_edicion_de_la_misma_cancion() {
        let original = ("さざ波 La vaguelette", "HOYO-MiX y Cécilia Cara", 150.0);
        let same = |candidate: &Track| same_song(original.0, original.1, original.2, candidate, true);
        assert!(same(&track("La vaguelette", "HOYO-MiX y Cécilia Cara", 150.0)));
        assert!(same(&track("La vaguelette", "HOYO-MiX", 151.0)));
        // Otra canción, otra duración, otro artista u otra versión: no.
        assert!(!same(&track("Comme il vous plaira", "HOYO-MiX", 115.0)));
        assert!(!same(&track("La vaguelette", "HOYO-MiX", 180.0)));
        assert!(!same(&track("La vaguelette", "Otro", 155.0)));
        assert!(!same(&track("La vaguelette (Instrumental)", "HOYO-MiX", 150.0)));
        // Artista traducido: vale con la misma duración, no con otra.
        assert!(same_song("リスキーな真似", "物語シリーズ", 160.0, &track("リスキーな真似 - Risukina Mane", "MONOGATARI Series", 160.0), false));
        assert!(!same_song("リスキーな真似", "物語シリーズ", 160.0, &track("リスキーな真似", "MONOGATARI Series", 175.0), true));
        assert!(!same_song("Intro", "Uno", 0.0, &track("Intro", "Otro", 90.0), true));
        // Título traducido: mismo artista y duración, y solo entre los primeros resultados.
        let finale = track("Caelestinum Finale Termini", "Yu-Peng Chen y HOYO-MiX", 208.0);
        assert!(same_song("終焉のフィナーレ", "Yu-Peng Chen", 208.0, &finale, true));
        assert!(!same_song("終焉のフィナーレ", "Yu-Peng Chen", 208.0, &finale, false));
        assert!(!same_song("終焉のフィナーレ", "Yu-Peng Chen", 215.0, &finale, true));
        assert!(!same_song("終焉のフィナーレ", "HOYO-MiX", 208.0, &finale, true));
    }

    #[test]
    fn artista_principal() {
        assert_eq!(main_artist("HOYO-MiX y Cécilia Cara"), "HOYO-MiX");
        assert_eq!(main_artist("Yu-Peng Chen & HOYO-MiX"), "Yu-Peng Chen");
        assert_eq!(main_artist("HOYO-MiX"), "HOYO-MiX");
    }

    fn disco(duraciones: &[f64], letra: char) -> Disco {
        let filas = duraciones.iter().enumerate().map(|(puesto, duracion)| Fila { video_id: format!("{letra}{puesto}"), duracion: *duracion, gris: false }).collect();
        Disco { titulo: letra.to_string(), filas }
    }

    #[test]
    fn el_mismo_disco_en_otra_edicion() {
        let japones = disco(&[117.0, 104.0, 120.0, 123.0, 306.0], 'j');
        let parejas = empareja(&japones, &disco(&[117.0, 104.0, 121.0, 123.0, 306.0], 'e')).expect("el mismo");
        assert_eq!(parejas.len(), 5);
        assert_eq!(parejas[4], ("j4".into(), "e4".into()));
        // Otra cantidad de canciones, u otras canciones: no es el mismo.
        assert!(empareja(&japones, &disco(&[117.0, 104.0, 120.0, 123.0], 'e')).is_none());
        assert!(empareja(&japones, &disco(&[117.0, 104.0, 90.0, 123.0, 200.0], 'e')).is_none());
        // Lo que aquí tampoco se puede oír no sirve de pareja.
        let mut en_gris = disco(&[117.0, 104.0, 120.0, 123.0, 306.0], 'e');
        en_gris.filas[4].gris = true;
        assert_eq!(empareja(&japones, &en_gris).expect("el mismo").len(), 4);
        en_gris.filas.iter_mut().for_each(|fila| fila.gris = true);
        assert!(empareja(&japones, &en_gris).is_none());
    }

    #[test]
    fn un_disco_corto_tiene_que_ser_exacto() {
        assert!(empareja(&disco(&[200.0, 200.0], 'j'), &disco(&[200.0, 200.0], 'e')).is_some());
        assert!(empareja(&disco(&[200.0, 200.0], 'j'), &disco(&[200.0, 201.0], 'e')).is_none());
        assert!(empareja(&disco(&[200.0], 'j'), &disco(&[200.0], 'e')).is_none());
        // Sin duraciones no se sabe nada.
        assert!(empareja(&disco(&[0.0, 0.0], 'j'), &disco(&[0.0, 0.0], 'e')).is_none());
    }

    #[test]
    fn delante_el_que_comparte_numero_y_letras() {
        assert_eq!(trozos("原神 - 真珠の歌Vol.6 (OST)"), HashSet::from(["vol".into(), "6".into(), "ost".into()]));
        let mut discos: Vec<Item> = ["Petit Planet (OST)", "The Shimmering Voyage Vol. 5 (OST)", "The Shimmering Voyage Vol. 6 (OST)"]
            .map(|title| Item { title: title.into(), ..Item::default() })
            .into();
        ordena_por_parecido("原神 - 真珠の歌Vol.6 (OST)", &mut discos);
        assert_eq!(discos[0].title, "The Shimmering Voyage Vol. 6 (OST)");
        assert_eq!(discos[1].title, "The Shimmering Voyage Vol. 5 (OST)");
    }

    #[test]
    fn las_parejas_se_recuerdan() {
        let ruta = std::env::temp_dir().join(format!("ediciones-{}.json", std::process::id()));
        assert!(lee(&ruta).parejas.is_empty());
        let guardado = Guardado { parejas: BTreeMap::from([("w2NrH-dResc".into(), "rSHW3AqbRd4".into())]) };
        escribe(&ruta, &guardado).expect("se escribe");
        assert_eq!(lee(&ruta).parejas, guardado.parejas);
        fs::write(&ruta, "{roto").expect("se escribe");
        assert!(lee(&ruta).parejas.is_empty());
        let _ = fs::remove_file(ruta);
    }
}
