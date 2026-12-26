//! El DJ invitado: mete canciones suyas entre las de la cola, cada cierto número de las tuyas (opciones `dj` y
//! `djCada`). Aquí se decide dónde va cada una (funciones puras) y de dónde sale (con red o con la historia de
//! este equipo; eso bloquea: desde un hilo). `Player` las pone y las quita (`repasa_dj`).

use std::{
    collections::{HashMap, HashSet, VecDeque},
    sync::{
        atomic::{AtomicU8, Ordering},
        LazyLock, Mutex,
    },
    time::{Duration, Instant},
};

use serde::{Deserialize, Serialize};

use crate::{
    historia::{self, fusion::artista_normal, Recuerdo},
    mezclas, rechazadas,
    ytm::{self, Track},
};

/// Hasta cuántas por delante de la que suena enseña ya sus invitadas.
const CERCA: usize = 10;
/// Las que se buscan de una vez, como mucho.
const TANDA: usize = 3;
/// Respuestas de la red que se guardan para no repetirlas.
const GUARDADAS: usize = 40;
/// Lo que vale lo leído de la historia: las olvidadas no cambian en un rato.
const VALE: Duration = Duration::from_secs(1800);

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Manera {
    /// Se parece a la que acaba de sonar.
    Gemela,
    /// Otra del mismo artista.
    Mismo,
    /// Una que oías mucho y hace meses que no.
    Historia,
}

static MANERA: AtomicU8 = AtomicU8::new(0);
static CADA: AtomicU8 = AtomicU8::new(3);

pub fn set_manera(valor: &str) {
    MANERA.store(match valor { "gemela" => 1, "mismo" => 2, "historia" => 3, _ => 0 }, Ordering::Relaxed);
}

pub fn set_cada(valor: &str) {
    CADA.store(match valor { "1" => 1, "2" => 2, "5" => 5, _ => 3 }, Ordering::Relaxed);
}

/// La manera elegida; `None` con el DJ apagado.
pub fn manera() -> Option<Manera> {
    match MANERA.load(Ordering::Relaxed) {
        1 => Some(Manera::Gemela),
        2 => Some(Manera::Mismo),
        3 => Some(Manera::Historia),
        _ => None,
    }
}

pub fn cada() -> usize {
    CADA.load(Ordering::Relaxed).into()
}

/// La marca de una canción que ha metido el DJ, con lo que hace falta para decir por qué. Todo lo que dice es
/// verdad: sale de la radio de esa canción o de la historia.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct Invitada {
    /// `gemela`, `artista`, `disco` (del mismo disco que la de antes), `suya` (del mismo artista y la oías),
    /// `relacionada` (la oías y pega) u `olvidada`.
    pub motivo: String,
    /// La canción tuya por la que está aquí.
    pub de: String,
    pub video_id: String,
    /// El artista (`artista`, `suya`) o el disco (`disco`).
    pub nombre: String,
    /// El mes en que más sonó (`2026-03`) y los que hace que no suena; vacío y 0 si no se sabe.
    pub mes: String,
    pub meses: u32,
}

fn mia(track: &Track) -> bool {
    track.invitada.is_none()
}

/// Dónde faltan invitadas: los sitios en los que entrarían, de menor a mayor. `actual` es la que suena, `fin`
/// dónde acaba lo elegido (detrás solo hay música que ya ha puesto la app), `oidas` lo que ha sonado y
/// `vetadas` las canciones tras las que no se quiere ninguna (se quitó la que había).
///
/// Cuenta las tuyas desde la última invitada, y nunca pone una al final ni cerca de otra: si alguien movió una,
/// se queda donde la dejó.
pub fn huecos(tracks: &[Track], actual: usize, fin: usize, cada: usize, oidas: &HashSet<String>, vetadas: &HashSet<String>) -> Vec<usize> {
    let fin = fin.min(tracks.len());
    if actual >= fin || cada == 0 {
        return Vec::new();
    }
    // Las tuyas que ya han sonado seguidas, contando esta.
    let mut van = if mia(&tracks[actual]) { 1 } else { 0 };
    if van == 1 {
        van += tracks[..actual].iter().rev().take_while(|t| mia(t) && oidas.contains(&t.video_id) && !vetadas.contains(&t.video_id)).count();
    }
    let mut out = Vec::new();
    for i in actual..fin.saturating_sub(1).min(actual + CERCA) {
        if i > actual {
            van = if mia(&tracks[i]) { van + 1 } else { 0 };
        }
        if van < cada {
            continue;
        }
        if vetadas.contains(&tracks[i].video_id) {
            van = 0;
            continue;
        }
        let mut tuyas = 0;
        let otra_cerca = tracks[i + 1..fin].iter().take_while(|t| { let sigue = tuyas < cada; tuyas += usize::from(mia(t)); sigue }).any(|t| !mia(t));
        if !otra_cerca {
            out.push(i + 1);
            van = 0;
        }
    }
    out
}

/// La cola sin las invitadas que aún no han sonado, y cuántas se han quitado delante de `corte`.
pub fn sin_pendientes(tracks: &[Track], actual: usize, corte: usize) -> (Vec<Track>, usize) {
    let fuera = |i: usize, t: &Track| i > actual && !mia(t);
    let antes = tracks.iter().enumerate().take(corte).filter(|(i, t)| fuera(*i, t)).count();
    (tracks.iter().enumerate().filter(|(i, t)| !fuera(*i, t)).map(|(_, t)| t.clone()).collect(), antes)
}

/// La canción tras la que se ha quitado la invitada de `sitio`: ahí no se pone otra.
pub fn veta(tracks: &[Track], sitio: usize) -> Option<String> {
    tracks.get(sitio).filter(|t| !mia(t))?;
    tracks[..sitio].iter().rev().find(|t| mia(t)).map(|t| t.video_id.clone())
}

/// La primera de `candidatas` que no está en la cola (tampoco en otra edición) ni ha sonado en ella. Si se
/// puede, de un artista distinto al de la que irá detrás.
pub fn elige(candidatas: &[Track], tracks: &[Track], oidas: &HashSet<String>, detras: Option<&Track>) -> Option<Track> {
    let sirven: Vec<Track> = candidatas.iter().filter(|t| !oidas.contains(&t.video_id)).cloned().collect();
    // De una en una: `intercala` corta cuando solo quedan del mismo artista.
    let nuevas: Vec<Track> = sirven.into_iter().flat_map(|t| mezclas::intercala(vec![vec![t]], tracks, 1)).collect();
    let siguiente = detras.map(|t| artista_normal(&t.artist)).unwrap_or_default();
    nuevas.iter().find(|t| artista_normal(&t.artist) != siguiente).or(nuevas.first()).cloned()
}

/// Lo que se puede meter tras cada canción, por su `videoId`. Ya llevan su marca.
pub type Candidatas = HashMap<String, Vec<Track>>;

#[derive(Default)]
struct Sabido {
    /// Radio de una canción y canciones de un artista, por su clave.
    red: HashMap<String, Vec<Track>>,
    orden: VecDeque<String>,
    olvidadas: Option<(Instant, Vec<Recuerdo>)>,
}

static SABIDO: LazyLock<Mutex<Sabido>> = LazyLock::new(Default::default);

/// Lo que da `pide`, que solo se llama la primera vez.
fn una_vez(clave: String, pide: impl FnOnce() -> ytm::Result<Vec<Track>>) -> Vec<Track> {
    if let Some(ya) = SABIDO.lock().ok().and_then(|sabido| sabido.red.get(&clave).cloned()) {
        return ya;
    }
    let pistas = match pide() {
        Ok(pistas) => pistas,
        Err(error) => {
            eprintln!("dj: {error}");
            return Vec::new();
        }
    };
    if let Ok(mut sabido) = SABIDO.lock() {
        sabido.red.insert(clave.clone(), pistas.clone());
        sabido.orden.push_back(clave);
        if sabido.orden.len() > GUARDADAS {
            if let Some(vieja) = sabido.orden.pop_front() {
                sabido.red.remove(&vieja);
            }
        }
    }
    pistas
}

fn radio(semilla: &Track) -> Vec<Track> {
    una_vez(format!("radio {}", semilla.video_id), || ytm::queue_page(&semilla.video_id, "").map(|pagina| pagina.tracks))
}

fn olvidadas() -> Vec<Recuerdo> {
    if let Some((cuando, ya)) = SABIDO.lock().ok().and_then(|sabido| sabido.olvidadas.clone()) {
        if cuando.elapsed() < VALE {
            return ya;
        }
    }
    let nuevas = historia::olvidadas();
    if let Ok(mut sabido) = SABIDO.lock() {
        sabido.olvidadas = Some((Instant::now(), nuevas.clone()));
    }
    nuevas
}

fn marcada(mut pista: Track, motivo: &str, semilla: &Track, nombre: &str, recuerdo: Option<&Recuerdo>) -> Track {
    pista.set_video_id.clear();
    pista.seccion.clear();
    pista.invitada = Some(Invitada {
        motivo: motivo.to_owned(),
        de: semilla.title.clone(),
        video_id: semilla.video_id.clone(),
        nombre: nombre.to_owned(),
        mes: recuerdo.map(|r| r.mes.clone()).unwrap_or_default(),
        meses: recuerdo.map(|r| r.meses).unwrap_or_default(),
    });
    pista
}

/// Las del mismo artista que ya se oían: primero las del disco de `semilla`.
fn del_mismo(semilla: &Track, suyas: &[Recuerdo]) -> Vec<Track> {
    let del_disco = |r: &&Recuerdo| !semilla.album.is_empty() && r.pista.album == semilla.album;
    let (disco, resto): (Vec<_>, Vec<_>) = suyas.iter().partition(del_disco);
    let marca = |motivo: &'static str, nombre: String| move |r: &Recuerdo| marcada(r.pista.clone(), motivo, semilla, &nombre, Some(r));
    disco.into_iter().map(marca("disco", semilla.album.clone())).chain(resto.into_iter().map(marca("suya", semilla.artist.clone()))).collect()
}

/// Las olvidadas que pegan con `semilla`: las de su artista, las de los artistas de su radio y, si no hay,
/// cualquiera. `parecidos` solo se pide si hace falta.
fn de_la_historia(semilla: &Track, olvidadas: &[Recuerdo], parecidos: impl FnOnce() -> HashSet<String>) -> Vec<Track> {
    let suyo = artista_normal(&semilla.artist);
    let con = |motivo: &'static str| move |r: &Recuerdo| marcada(r.pista.clone(), motivo, semilla, &semilla.artist, Some(r));
    let (propias, otras): (Vec<_>, Vec<_>) = olvidadas.iter().partition(|r| artista_normal(&r.pista.artist) == suyo);
    let mut out: Vec<Track> = propias.into_iter().map(con("suya")).collect();
    let parecidos = if out.is_empty() && !otras.is_empty() { parecidos() } else { HashSet::new() };
    let (pegan, sueltas): (Vec<_>, Vec<_>) = otras.into_iter().partition(|r| parecidos.contains(&artista_normal(&r.pista.artist)));
    out.extend(pegan.into_iter().map(con("relacionada")));
    out.extend(sueltas.into_iter().map(con("olvidada")));
    out
}

/// Qué se puede meter tras cada una de `semillas` (las `TANDA` primeras). Bloquea.
pub fn busca(manera: Manera, semillas: &[Track], cola: &[Track], oidas: &HashSet<String>) -> Candidatas {
    let mut out = Candidatas::new();
    for semilla in semillas.iter().take(TANDA) {
        let sirve = |pistas: &[Track]| elige(pistas, cola, oidas, None).is_some();
        let mut pistas = match manera {
            Manera::Gemela => radio(semilla).into_iter().map(|t| marcada(t, "gemela", semilla, "", None)).collect(),
            Manera::Mismo => {
                // Lo que ya se conoce no pide nada a la red.
                let suyas = del_mismo(semilla, &historia::del_artista(&semilla.artist));
                if sirve(&suyas) || semilla.artist.is_empty() {
                    suyas
                } else {
                    let nombre = crate::listenbrainz::main_artist(&semilla.artist).to_owned();
                    una_vez(format!("artista {nombre}"), || mezclas::canciones_de(&nombre))
                        .into_iter()
                        .map(|t| marcada(t, "artista", semilla, &nombre, None))
                        .collect()
                }
            }
            Manera::Historia => {
                let parecidos = || radio(semilla).iter().map(|t| artista_normal(&t.artist)).collect();
                de_la_historia(semilla, &olvidadas(), parecidos)
            }
        };
        rechazadas::filtra(&mut pistas, "");
        out.insert(semilla.video_id.clone(), pistas);
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    fn pista(id: &str) -> Track {
        Track { video_id: id.into(), title: format!("T {id}"), artist: format!("A {id}"), ..Default::default() }
    }

    /// Una cola escrita: las que empiezan por `*` son invitadas.
    fn cola(ids: &str) -> Vec<Track> {
        ids.split(' ')
            .map(|id| match id.strip_prefix('*') {
                Some(id) => marcada(pista(id), "gemela", &pista("x"), "", None),
                None => pista(id),
            })
            .collect()
    }

    fn ids(tracks: &[Track]) -> String {
        tracks.iter().map(|t| format!("{}{}", if mia(t) { "" } else { "*" }, t.video_id)).collect::<Vec<_>>().join(" ")
    }

    fn de(texto: &str) -> HashSet<String> {
        texto.split(' ').filter(|t| !t.is_empty()).map(str::to_owned).collect()
    }

    /// Los huecos con todo elegido, lo oído y lo vetado.
    fn en(texto: &str, actual: usize, cada: usize, oidas: &str, vetadas: &str) -> Vec<usize> {
        let tracks = cola(texto);
        huecos(&tracks, actual, tracks.len(), cada, &de(oidas), &de(vetadas))
    }

    #[test]
    fn una_cada_tantas_y_nunca_al_final() {
        assert_eq!(en("a b c d e f g", 0, 3, "a", ""), [3, 6]);
        assert_eq!(en("a b c d e f", 0, 3, "a", ""), [3]);
        assert_eq!(en("a b c", 0, 1, "a", ""), [1, 2]);
        assert_eq!(en("a", 0, 1, "a", ""), [0usize; 0]);
        // Solo las de cerca.
        let larga: Vec<Track> = (0..40).map(|i| pista(&format!("p{i}"))).collect();
        assert_eq!(huecos(&larga, 0, 40, 5, &de("p0"), &HashSet::new()), [5, 10]);
    }

    #[test]
    fn el_sitio_no_cambia_segun_avanza() {
        assert_eq!(en("a b c d e f g", 1, 3, "a b", ""), [3, 6]);
        assert_eq!(en("a b c d e f g", 2, 3, "a b c", ""), [3, 6]);
        // Ya puestas: no falta ninguna, ni sonando una de ellas.
        assert_eq!(en("a b c *x d e f *y g", 0, 3, "a", ""), [0usize; 0]);
        assert_eq!(en("a b c *x d e f *y g", 3, 3, "a b c x", ""), [0usize; 0]);
        assert_eq!(en("a b c *x d e f g", 4, 3, "a b c x d", ""), [7]);
        // Al saltar al medio se cuenta desde ahí: las de antes no han sonado.
        assert_eq!(en("a b c d e f g", 2, 3, "c", ""), [5]);
        // Encendido a media cola: la próxima ya es suya.
        assert_eq!(en("a b c d e f g h i", 4, 3, "a b c d e", ""), [5, 8]);
    }

    #[test]
    fn lo_que_mueve_o_quita_el_propietario_manda() {
        // Movida una más allá: ni se repone en su sitio ni se le pone otra al lado.
        assert_eq!(en("a b c d *x e f g h", 0, 3, "a", ""), [8]);
        assert_eq!(en("a *x b c d e", 0, 3, "a", ""), [5]);
        // Quitada: la siguiente va tres después.
        let tracks = cola("a b c *x d e f g");
        assert_eq!(veta(&tracks, 3).as_deref(), Some("c"));
        assert_eq!(veta(&tracks, 2), None);
        assert_eq!(en("a b c d e f g", 0, 3, "a", "c"), [6]);
        assert_eq!(en("a b c d e f g", 3, 3, "a b c d", "c"), [6]);
    }

    #[test]
    fn detras_de_lo_elegido_no_pone_nada() {
        // `fin` es donde empieza lo parecido: la última tuya no lleva invitada detrás.
        let tracks = cola("a b c d p q r s t");
        assert_eq!(huecos(&tracks, 0, 4, 1, &de("a"), &HashSet::new()), [1, 2, 3]);
        assert_eq!(huecos(&tracks, 5, 4, 1, &de("a"), &HashSet::new()), [0usize; 0]);
        // La radio de una canción no tiene ese tramo: todo cuenta.
        assert_eq!(huecos(&tracks, 0, 9, 3, &de("a"), &HashSet::new()), [3, 6]);
    }

    #[test]
    fn apagarlo_quita_solo_las_que_no_han_sonado() {
        let (tracks, antes) = sin_pendientes(&cola("a *x b *y c *z p q"), 2, 6);
        assert_eq!((ids(&tracks).as_str(), antes), ("a *x b c p q", 2));
        // La que suena se queda.
        assert_eq!(ids(&sin_pendientes(&cola("a *x b *y"), 1, 4).0), "a *x b");
    }

    #[test]
    fn no_repite_nada_de_la_cola_ni_en_otra_edicion() {
        let tracks = cola("a b c");
        let otra = Track { video_id: "a2".into(), title: "T a (Remastered)".into(), ..pista("a") };
        let candidatas = [pista("b"), otra, pista("oida"), pista("n"), pista("m")];
        let elegida = |detras: Option<&Track>| elige(&candidatas, &tracks, &de("oida"), detras).map(|t| t.video_id);
        assert_eq!(elegida(None).as_deref(), Some("n"));
        // Mejor de otro artista que la siguiente; si solo hay de ese, vale.
        assert_eq!(elegida(Some(&pista("n"))).as_deref(), Some("m"));
        assert_eq!(elige(&[pista("n")], &tracks, &HashSet::new(), Some(&pista("n"))).map(|t| t.video_id).as_deref(), Some("n"));
        assert_eq!(elige(&[pista("a")], &tracks, &HashSet::new(), None), None);
    }

    #[test]
    fn el_motivo_es_verdad() {
        let recuerdo = |id: &str, artista: &str, disco: &str| Recuerdo {
            pista: Track { artist: artista.into(), album: disco.into(), ..pista(id) },
            mes: "2026-03".into(),
            meses: 9,
        };
        let semilla = Track { artist: "Los Faros".into(), album: "Marea".into(), ..pista("s") };
        let motivos = |pistas: Vec<Track>| -> Vec<(String, String)> {
            pistas.into_iter().map(|t| (t.video_id, t.invitada.unwrap().motivo)).collect()
        };
        let par = |id: &str, motivo: &str| (id.to_owned(), motivo.to_owned());
        let suyas = [recuerdo("1", "Los Faros", "Otro"), recuerdo("2", "Los Faros", "Marea")];
        assert_eq!(motivos(del_mismo(&semilla, &suyas)), [par("2", "disco"), par("1", "suya")]);
        let olvidadas = [recuerdo("3", "Nadie", ""), recuerdo("4", "Aurora Gris", "")];
        let parecidos = || HashSet::from([artista_normal("Aurora Gris")]);
        assert_eq!(motivos(de_la_historia(&semilla, &olvidadas, parecidos)), [par("4", "relacionada"), par("3", "olvidada")]);
        // Con alguna del mismo artista no hace falta la red; sin red, cualquiera de las olvidadas.
        assert_eq!(motivos(de_la_historia(&semilla, &[suyas[0].clone(), olvidadas[0].clone()], || panic!("pide red"))), [par("1", "suya"), par("3", "olvidada")]);
        assert_eq!(motivos(de_la_historia(&semilla, &olvidadas, HashSet::new)), [par("3", "olvidada"), par("4", "olvidada")]);
        // Los datos de la marca, para contarlo.
        let marca = de_la_historia(&semilla, &suyas, HashSet::new)[0].invitada.clone().unwrap();
        assert_eq!((marca.de.as_str(), marca.mes.as_str(), marca.meses), ("T s", "2026-03", 9));
    }

    #[test]
    fn la_marca_se_guarda_y_una_cola_vieja_no_la_lleva() {
        let tracks = cola("a *x");
        let json = serde_json::to_string(&tracks).unwrap();
        assert_eq!(serde_json::from_str::<Vec<Track>>(&json).unwrap(), tracks);
        assert!(!serde_json::to_string(&tracks[0]).unwrap().contains("invitada"));
    }
}
