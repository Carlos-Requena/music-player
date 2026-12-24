//! Discos nuevos de los artistas que sigues. YouTube Music no da esa lista, así que se mira la página de
//! cada artista una vez al día, con calma, y se compara con lo que ya tenía la última vez.
//!
//! `cuenta-novedades.json` (en la caché, con las demás copias de la cuenta: se borra al cerrar sesión)
//! guarda qué discos se conocían de cada uno y cuáles han salido.

use std::{
    collections::{BTreeMap, HashSet},
    thread,
    time::{Duration, SystemTime, UNIX_EPOCH},
};

use serde::{Deserialize, Serialize};

use crate::{
    library::cache,
    ytm::{self, Item},
};

const COPIA: &str = "novedades";
/// Cada cuánto se vuelve a mirar un artista.
const CADA: u64 = 20 * 3600;
/// Artistas que se miran de una vez: el resto, la próxima. Con el respiro, ~1 min para los 60.
const POR_VEZ: usize = 60;
const RESPIRO: Duration = Duration::from_millis(900);
/// Tiempo que un disco se queda en «De tus artistas».
const RECIENTE: u64 = 30 * 24 * 3600;

#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct Estado {
    /// `browseId` del artista → lo que se sabe de él.
    artistas: BTreeMap<String, Conocido>,
    /// Discos salidos, el más nuevo primero.
    salidos: Vec<Salido>,
    /// Hay alguno que no se ha visto (el punto de la pestaña).
    pub sin_ver: bool,
}

#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
struct Conocido {
    mirado: u64,
    discos: Vec<String>,
}

#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
struct Salido {
    cuando: u64,
    artista: String,
    disco: Item,
}

fn ahora() -> u64 {
    SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |d| d.as_secs())
}

/// Año de un disco según su subtítulo («Single • 2026»).
fn anio(disco: &Item) -> Option<i32> {
    disco.subtitle.split(" • ").filter_map(|parte| parte.trim().parse().ok()).find(|anio| (1900..2200).contains(anio))
}

fn este_anio(ahora: u64) -> i32 {
    // Año medio de 365,2425 días: solo falla unas horas en Nochevieja, y se acepta también el anterior.
    1970 + (ahora as f64 / 31_556_952.0) as i32
}

impl Estado {
    pub fn lee() -> Self {
        cache::read(COPIA, true).and_then(|json| serde_json::from_str(&json).ok()).unwrap_or_default()
    }

    pub fn guarda(&self) {
        cache::write(COPIA, true, &serde_json::to_string(self).unwrap_or_default());
    }

    /// Lo salido últimamente, como tarjetas con su artista delante.
    pub fn discos(&self) -> Vec<Item> {
        self.salidos
            .iter()
            .map(|salido| Item { subtitle: format!("{} • {}", salido.artista, salido.disco.subtitle), ..salido.disco.clone() })
            .collect()
    }

    /// Artistas de `seguidos` a los que les toca, el que más lleva sin mirarse primero. Olvida a los que
    /// ya no se siguen.
    fn pendientes(&mut self, seguidos: &[Item], ahora: u64) -> Vec<Item> {
        let ids: HashSet<&str> = seguidos.iter().map(|artista| artista.browse_id.as_str()).collect();
        self.artistas.retain(|id, _| ids.contains(id.as_str()));
        let mirado = |artista: &Item| self.artistas.get(&artista.browse_id).map_or(0, |conocido| conocido.mirado);
        let mut toca: Vec<Item> = seguidos.iter().filter(|artista| ahora.saturating_sub(mirado(artista)) >= CADA).cloned().collect();
        toca.sort_by_key(mirado);
        toca.truncate(POR_VEZ);
        toca
    }

    /// Apunta los discos que tiene ahora `artista` y se queda con los que no tenía. La primera vez no
    /// hay con qué comparar: cuenta solo el más nuevo, si es de este año. Devuelve si ha salido algo.
    fn apunta(&mut self, artista: &Item, discos: Vec<Item>, ahora: u64) -> bool {
        let conocido = self.artistas.entry(artista.browse_id.clone()).or_default();
        let primera = conocido.mirado == 0;
        conocido.mirado = ahora;
        if discos.is_empty() {
            // Una página a medias no borra lo que se sabía.
            return false;
        }
        let actual = este_anio(ahora);
        let recientes = |disco: &&Item| anio(disco).is_some_and(|anio| anio >= actual - i32::from(!primera));
        let nuevos: Vec<Item> = if primera {
            discos.iter().filter(recientes).take(1).cloned().collect()
        } else {
            // Un disco viejo que aparece ahora en la página no es una novedad.
            discos.iter().filter(|disco| !conocido.discos.contains(&disco.browse_id)).filter(recientes).cloned().collect()
        };
        for disco in &discos {
            if !conocido.discos.contains(&disco.browse_id) {
                conocido.discos.push(disco.browse_id.clone());
            }
        }
        let hay = !nuevos.is_empty();
        for disco in nuevos.into_iter().rev() {
            self.salidos.retain(|otro| otro.disco.browse_id != disco.browse_id);
            self.salidos.insert(0, Salido { cuando: ahora, artista: artista.title.clone(), disco });
        }
        self.salidos.retain(|salido| ahora.saturating_sub(salido.cuando) < RECIENTE);
        self.sin_ver |= hay && !primera;
        hay
    }
}

/// Mira a los artistas seguidos a los que les toca. `publica` recibe el estado cada vez que sale algo.
/// Tarda (una petición por artista, con respiro): desde un hilo. Se para en cuanto `sigue` dice que no.
pub fn mira(sigue: &dyn Fn() -> bool, publica: &dyn Fn(&Estado)) {
    let mut estado = Estado::lee();
    let seguidos = match ytm::followed_artists() {
        Ok(seguidos) => seguidos,
        Err(error) => {
            eprintln!("novedades: {error}");
            return;
        }
    };
    // Si hay algo sin ver lo dice siempre el disco: se puede haber visto mientras se mira.
    estado.sin_ver = false;
    let apunta_en_disco = |estado: &mut Estado| {
        estado.sin_ver |= Estado::lee().sin_ver;
        estado.guarda();
    };
    let mut fallos = 0;
    for artista in estado.pendientes(&seguidos, ahora()) {
        thread::sleep(RESPIRO);
        if !sigue() {
            return;
        }
        match ytm::releases(&artista.browse_id) {
            Ok(discos) => {
                if estado.apunta(&artista, discos, ahora()) {
                    apunta_en_disco(&mut estado);
                    publica(&estado);
                    estado.sin_ver = false;
                }
                fallos = 0;
            }
            Err(error) => {
                eprintln!("novedades de {}: {error}", artista.title);
                fallos += 1;
                // Sin red o con YouTube rechazando: ya se mirará.
                if fallos == 3 {
                    break;
                }
            }
        }
    }
    apunta_en_disco(&mut estado);
}

#[cfg(test)]
mod tests {
    use super::*;

    const DIA: u64 = 24 * 3600;
    // 24 de diciembre de 2026.
    const HOY: u64 = 1_798_070_400;

    fn disco(id: &str, subtitulo: &str) -> Item {
        Item { title: id.into(), subtitle: subtitulo.into(), kind: "album".into(), browse_id: id.into(), ..Item::default() }
    }
    fn artista(id: &str) -> Item {
        Item { title: format!("Artista {id}"), kind: "artist".into(), browse_id: id.into(), ..Item::default() }
    }
    fn ids(estado: &Estado) -> Vec<String> {
        estado.discos().into_iter().map(|disco| disco.browse_id).collect()
    }

    #[test]
    fn avisa_solo_de_lo_que_no_estaba() {
        assert_eq!(este_anio(HOY), 2026);
        let (a, mut estado) = (artista("A"), Estado::default());
        // La primera vez, solo el más nuevo de este año y sin punto en la pestaña.
        assert!(estado.apunta(&a, vec![disco("s2", "Single • 2026"), disco("s1", "Single • 2026"), disco("v", "2019")], HOY));
        assert_eq!(ids(&estado), ["s2"]);
        assert!(!estado.sin_ver);
        assert_eq!(estado.discos()[0].subtitle, "Artista A • Single • 2026");
        // Sin cambios, nada. Un disco viejo que asoma ahora tampoco cuenta.
        assert!(!estado.apunta(&a, vec![disco("s2", "Single • 2026"), disco("viejo", "2001")], HOY + DIA));
        assert!(!estado.sin_ver);
        // Uno nuevo, sí, y delante.
        assert!(estado.apunta(&a, vec![disco("n", "Álbum • 2026"), disco("s2", "Single • 2026")], HOY + 2 * DIA));
        assert_eq!(ids(&estado), ["n", "s2"]);
        assert!(estado.sin_ver);
        // Una página vacía no hace olvidar: luego no parecen todos nuevos.
        assert!(!estado.apunta(&a, Vec::new(), HOY + 3 * DIA));
        assert!(!estado.apunta(&a, vec![disco("n", "Álbum • 2026"), disco("s1", "Single • 2026")], HOY + 4 * DIA));
        // Y pasado un mes dejan de ser novedad.
        estado.apunta(&a, vec![disco("n", "Álbum • 2026")], HOY + 40 * DIA);
        assert!(ids(&estado).is_empty());
    }

    #[test]
    fn mira_a_quien_le_toca() {
        let mut estado = Estado::default();
        estado.apunta(&artista("A"), vec![disco("x", "2020")], HOY);
        estado.apunta(&artista("B"), vec![disco("y", "2020")], HOY - 2 * DIA);
        let toca = estado.pendientes(&[artista("A"), artista("B"), artista("C")], HOY + 3600);
        assert_eq!(toca.iter().map(|a| a.browse_id.as_str()).collect::<Vec<_>>(), ["C", "B"]);
        // Al dejar de seguir a alguien se olvida.
        estado.pendientes(&[artista("A")], HOY);
        assert_eq!(estado.artistas.len(), 1);
    }
}
