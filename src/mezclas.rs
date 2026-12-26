//! Canciones que se eligen solas a partir de otras: las que encajarían en una playlist propia y la mezcla de
//! unos artistas con los que se les parecen. Las funciones de red bloquean: desde un hilo.

use std::{collections::HashSet, thread};

use serde::Deserialize;

use crate::{
    historia::fusion::{artista_normal, clave_obra},
    listenbrainz::main_artist,
    player::shuffle_tracks,
    rechazadas,
    ytm::{self, Track},
};

/// Radios que se piden para sugerir algo si YouTube Music no lo hace.
const SEMILLAS: usize = 3;
/// Canciones de una mezcla de artistas.
const MEZCLA: usize = 60;

/// Un artista elegido para una mezcla: de la Historia trae ya canciones suyas; de una búsqueda, solo el
/// nombre.
#[derive(Clone, Debug, Default, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct Elegido {
    pub nombre: String,
    pub pistas: Vec<Track>,
}

/// Sitios de una lista de `n` de los que salir, repartidos y distintos en cada `vuelta`.
fn reparte(n: usize, vuelta: usize) -> Vec<usize> {
    let cuantas = SEMILLAS.min(n);
    let paso = n / cuantas.max(1);
    let mut sitios: Vec<usize> = (0..cuantas).map(|i| (i * paso + paso / 2 + vuelta) % n).collect();
    sitios.dedup();
    sitios
}

/// Junta varias fuentes por turnos: sin repetir una canción (tampoco en otra edición), sin las que ya están en
/// `puestas` y sin dos seguidas del mismo artista mientras haya de otro.
pub fn intercala(fuentes: Vec<Vec<Track>>, puestas: &[Track], tope: usize) -> Vec<Track> {
    let clave = |t: &Track| clave_obra(&t.artist, &t.title);
    let mut ids: HashSet<String> = puestas.iter().map(|t| t.video_id.clone()).collect();
    let mut obras: HashSet<String> = puestas.iter().map(clave).collect();
    let mut colas: Vec<Vec<Track>> = fuentes
        .into_iter()
        .map(|mut fuente| {
            fuente.retain(|t| !t.video_id.is_empty() && !ids.contains(&t.video_id) && !obras.contains(&clave(t)));
            // De atrás adelante, para sacarlas por el final.
            fuente.reverse();
            fuente
        })
        .collect();
    let mut out: Vec<Track> = Vec::new();
    let (mut turno, mut ultimo) = (0, None);
    while out.len() < tope && !colas.is_empty() {
        for cola in &mut colas {
            cola.retain(|t| !ids.contains(&t.video_id) && !obras.contains(&clave(t)));
        }
        colas.retain(|cola| !cola.is_empty());
        if colas.is_empty() {
            break;
        }
        // La primera, desde la cola a la que le toca, que no sea del mismo artista que la anterior.
        let hallada = (0..colas.len()).find_map(|i| {
            let k = (turno + i) % colas.len();
            colas[k].iter().rposition(|t| ultimo != Some(artista_normal(&t.artist))).map(|j| (k, j))
        });
        // Solo quedan del mismo: se acaba aquí.
        let Some((k, j)) = hallada else { break };
        let pista = colas[k].remove(j);
        turno = k + 1;
        ultimo = Some(artista_normal(&pista.artist));
        ids.insert(pista.video_id.clone());
        obras.insert(clave(&pista));
        out.push(pista);
    }
    out
}

/// Lo que encajaría en una lista con las canciones `lista`: lo que sugiere YouTube Music con `continuacion`
/// o, si no da nada, la radio de unas cuantas de ellas. Devuelve también con qué pedir otras.
pub fn sugerencias(lista: &[Track], continuacion: Option<&str>, vuelta: usize) -> ytm::Result<(Vec<Track>, Option<String>)> {
    if let Some(continuacion) = continuacion {
        match ytm::suggestions(continuacion) {
            Ok((mut pistas, mas)) => {
                rechazadas::filtra(&mut pistas, "");
                let pistas = sin_repetir(pistas, lista);
                if !pistas.is_empty() {
                    return Ok((pistas, mas));
                }
            }
            Err(error) => eprintln!("sugerencias: {error}"),
        }
    }
    let semillas: Vec<&Track> = reparte(lista.len(), vuelta).into_iter().map(|i| &lista[i]).collect();
    let paginas: Vec<ytm::Result<ytm::QueuePage>> = thread::scope(|scope| {
        let hilos: Vec<_> = semillas.iter().map(|t| scope.spawn(|| ytm::queue_page(&t.video_id, ""))).collect();
        hilos.into_iter().map(|hilo| hilo.join().unwrap_or_else(|_| Err("la petición falló".to_owned()))).collect()
    });
    let mut fuentes = Vec::new();
    let mut fallo = None;
    for pagina in paginas {
        match pagina {
            Ok(mut pagina) => {
                rechazadas::filtra(&mut pagina.tracks, "");
                fuentes.push(pagina.tracks);
            }
            Err(error) => fallo = Some(error),
        }
    }
    let pistas = intercala(fuentes, lista, 40);
    match fallo {
        Some(error) if pistas.is_empty() => Err(error),
        _ => Ok((pistas, None)),
    }
}

/// Las que no están en `lista`, ni en otra edición.
fn sin_repetir(pistas: Vec<Track>, lista: &[Track]) -> Vec<Track> {
    let obras: HashSet<String> = lista.iter().map(|t| clave_obra(&t.artist, &t.title)).collect();
    let mut ids: HashSet<String> = lista.iter().map(|t| t.video_id.clone()).collect();
    pistas.into_iter().filter(|t| !obras.contains(&clave_obra(&t.artist, &t.title)) && ids.insert(t.video_id.clone())).collect()
}

/// Dos suyas por cada una de los que se le parecen.
fn propias_y_parecidas(propias: Vec<Track>, parecidas: Vec<Track>) -> Vec<Track> {
    let (mut propias, mut parecidas) = (propias.into_iter(), parecidas.into_iter());
    let mut out = Vec::new();
    loop {
        let antes = out.len();
        out.extend(propias.by_ref().take(2));
        out.extend(parecidas.next());
        if out.len() == antes {
            return out;
        }
    }
}

/// Una cola con los artistas elegidos y los que se les parecen, distinta cada vez. Dos peticiones por
/// artista como mucho: sus canciones, si no se saben ya, y la radio de una de ellas.
pub fn de_artistas(elegidos: &[Elegido]) -> ytm::Result<Vec<Track>> {
    let fuentes: Vec<ytm::Result<Vec<Track>>> = thread::scope(|scope| {
        let hilos: Vec<_> = elegidos.iter().map(|elegido| scope.spawn(|| de_uno(elegido))).collect();
        hilos.into_iter().map(|hilo| hilo.join().unwrap_or_else(|_| Err("la petición falló".to_owned()))).collect()
    });
    let mut listas = Vec::new();
    let mut fallo = String::new();
    for fuente in fuentes {
        match fuente {
            Ok(pistas) => listas.push(pistas),
            Err(error) => fallo = error,
        }
    }
    let mezcla = intercala(listas, &[], MEZCLA);
    if mezcla.is_empty() { Err(fallo) } else { Ok(mezcla) }
}

/// Canciones de `artista` que da la búsqueda. Una petición.
pub fn canciones_de(artista: &str) -> ytm::Result<Vec<Track>> {
    let suyo = artista_normal(artista);
    let halladas = ytm::search_one_kind(artista, false)?;
    let mut pistas: Vec<Track> = halladas
        .into_iter()
        .map(|item| {
            let subtitulo = item.subtitle.clone();
            let mut pista = ytm::item_track(item);
            if pista.artist.is_empty() {
                pista.artist = crate::player::artist_from_subtitle(&subtitulo);
            }
            pista
        })
        .collect();
    pistas.retain(|t| artista_normal(&t.artist) == suyo);
    solo_el_de_ese_nombre(&mut pistas, artista);
    Ok(pistas)
}

/// «LiSA» y «LISA» son dos: si hay canciones con el nombre escrito igual, solo esas.
fn solo_el_de_ese_nombre(pistas: &mut Vec<Track>, nombre: &str) {
    let igual = |t: &Track| main_artist(&t.artist) == nombre;
    if pistas.iter().any(igual) {
        pistas.retain(igual);
    }
}

fn de_uno(elegido: &Elegido) -> ytm::Result<Vec<Track>> {
    let suyo = artista_normal(&elegido.nombre);
    let mut propias: Vec<Track> = elegido.pistas.iter().filter(|t| !t.video_id.is_empty()).cloned().collect();
    if propias.len() < 5 {
        propias.extend(canciones_de(&elegido.nombre)?);
    }
    rechazadas::filtra(&mut propias, "");
    shuffle_tracks(&mut propias);
    let Some(semilla) = propias.first() else { return Ok(Vec::new()) };
    // Sin la radio, al menos suenan ellos.
    let mut parecidas = ytm::queue_page(&semilla.video_id, "").map(|pagina| pagina.tracks).unwrap_or_default();
    parecidas.retain(|t| artista_normal(&t.artist) != suyo);
    rechazadas::filtra(&mut parecidas, "");
    Ok(propias_y_parecidas(propias, parecidas))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn pista(id: &str, artista: &str) -> Track {
        Track { video_id: id.into(), title: format!("Canción {id}"), artist: artista.into(), ..Default::default() }
    }

    fn ids(pistas: &[Track]) -> Vec<&str> {
        pistas.iter().map(|t| t.video_id.as_str()).collect()
    }

    #[test]
    fn intercala_sin_dos_seguidas_ni_repetidas() {
        let a = vec![pista("a1", "A"), pista("a2", "A"), pista("x", "X"), pista("a3", "A")];
        let b = vec![pista("b1", "B"), pista("x", "X"), pista("b2", "B")];
        let mezcla = intercala(vec![a, b], &[pista("a2", "A")], 60);
        assert_eq!(ids(&mezcla), ["a1", "b1", "x", "b2", "a3"]);
        for par in mezcla.windows(2) {
            assert_ne!(par[0].artist, par[1].artist);
        }
        // La misma en otra edición no cuenta dos veces.
        let otra = Track { video_id: "otra".into(), ..pista("a1", "A") };
        assert_eq!(ids(&intercala(vec![vec![pista("a1", "A")], vec![otra]], &[], 60)), ["a1"]);
        // Si solo queda uno, no se pone dos veces seguidas; y el tope es el tope.
        assert_eq!(intercala(vec![vec![pista("1", "A"), pista("2", "A")]], &[], 60).len(), 1);
        assert_eq!(intercala(vec![vec![pista("1", "A"), pista("2", "B"), pista("3", "A")]], &[], 2).len(), 2);
    }

    #[test]
    fn semillas_repartidas_y_otras_en_cada_vuelta() {
        assert_eq!(reparte(30, 0), [5, 15, 25]);
        assert_eq!(reparte(30, 1), [6, 16, 26]);
        assert_eq!(reparte(2, 0).len(), 2);
        assert!(reparte(0, 3).is_empty());
        assert!(reparte(1, 9).iter().all(|i| *i < 1));
    }

    #[test]
    fn dos_artistas_que_solo_cambian_en_las_mayusculas() {
        let mut pistas = vec![pista("1", "LISA"), pista("2", "LiSA")];
        solo_el_de_ese_nombre(&mut pistas, "LiSA");
        assert_eq!(ids(&pistas), ["2"]);
        let mut pistas = vec![pista("1", "Yoasobi")];
        solo_el_de_ese_nombre(&mut pistas, "YOASOBI");
        assert_eq!(pistas.len(), 1);
    }

    #[test]
    fn dos_suyas_por_cada_parecida() {
        let suyas = (0..5).map(|i| pista(&format!("s{i}"), "S")).collect();
        let otras = (0..2).map(|i| pista(&format!("o{i}"), "O")).collect();
        assert_eq!(ids(&propias_y_parecidas(suyas, otras)), ["s0", "s1", "o0", "s2", "s3", "o1", "s4"]);
    }

    #[test]
    fn lo_sugerido_no_repite_la_lista() {
        let lista = [pista("a", "A")];
        let otra_edicion = Track { video_id: "z".into(), ..pista("a", "A") };
        assert_eq!(ids(&sin_repetir(vec![pista("a", "A"), otra_edicion, pista("b", "B"), pista("b", "B")], &lista)), ["b"]);
    }
}
