//! Historial de la cuenta de YouTube Music (F2) por «diferencia con ancla».
//!
//! YouTube Music no da la hora de cada escucha, solo grupos («Hoy», «Ayer», «Noviembre de
//! 2026»), pero ve lo que suena en el móvil. Cada consulta pide **una página** y la compara con
//! la instantánea anterior: lo que queda por encima del **ancla** (tres elementos que ya estaban,
//! en el mismo orden) son escuchas nuevas, con la hora en el intervalo `[consulta anterior,
//! ahora]` ∩ su grupo. Las escuchas que ya conocemos con hora exacta (las de esta app, que también
//! registra en la cuenta) acotan a sus vecinas, y las duraciones acotan más.
//!
//! Para no castigar a YouTube: nunca al arrancar, como mucho una consulta cada 10 min, hasta 3
//! páginas si no aparece el ancla y una pausa de 6 h si responde con un 403 o pide demostrar que
//! no somos un bot. La primera vez (sin instantánea) recorre el historial hacia atrás despacio
//! (una página cada 2 s) con la precisión de cada grupo.

use std::{collections::HashSet, time::Duration};

use serde_json::json;

use super::esperar_turno;
use crate::{
    historia::{
        almacen::Almacen,
        fusion::{self, Escucha, Precision},
        tiempo::{self, Fecha},
    },
    ytm::{self, HistoryItem},
};

/// Separación mínima entre dos consultas.
pub const ENFRIAMIENTO: i64 = 10 * 60;
/// Pausa tras un 403 o un «Sign in to confirm you're not a bot».
pub const PAUSA_BOT: i64 = 6 * 3600;
/// Páginas por consulta si no aparece el ancla.
pub const PAGINAS: usize = 3;
/// Páginas del primer relleno.
pub const PAGINAS_RELLENO: usize = 50;
/// Elementos de la instantánea que se guardan.
const INSTANTANEA: usize = 200;

const CLAVE_INSTANTANEA: &str = "ytm:instantanea";
const CLAVE_ULTIMA: &str = "ytm:ultima";
const CLAVE_PAUSA: &str = "ytm:pausa_hasta";

/// Lo que hace falta del índice para consultar.
#[derive(Clone, Debug, Default)]
pub struct Plan {
    pub anterior: Vec<String>,
    pub ultima: i64,
    pub relleno: bool,
}

/// Resultado de la red.
#[derive(Clone, Debug, Default)]
pub struct Descarga {
    pub items: Vec<HistoryItem>,
    /// Cuántos de arriba son nuevos.
    pub nuevas: usize,
    pub consulta: i64,
    pub plan: Plan,
}

/// ¿Está YouTube en pausa tras un bloqueo?
pub fn en_pausa(almacen: &Almacen, ahora: i64) -> bool {
    ahora < almacen.estado_i64(CLAVE_PAUSA)
}

/// ¿Se puede consultar ya? Devuelve el plan o el motivo para esperar.
pub fn preparar(almacen: &Almacen, ahora: i64) -> Result<Plan, String> {
    let pausa = almacen.estado_i64(CLAVE_PAUSA);
    if ahora < pausa {
        return Err(format!("YouTube Music en pausa hasta dentro de {}", tiempo::duracion_texto(pausa - ahora)));
    }
    let ultima = almacen.estado_i64(CLAVE_ULTIMA);
    if ahora - ultima < ENFRIAMIENTO {
        return Err("YouTube Music se consultó hace menos de 10 minutos".to_owned());
    }
    let anterior: Vec<String> = almacen.estado(CLAVE_INSTANTANEA).and_then(|t| serde_json::from_str(&t).ok()).unwrap_or_default();
    Ok(Plan { relleno: anterior.is_empty(), anterior, ultima })
}

/// Posición del ancla en `actual` (de lo más nuevo a lo más viejo): el primer `i` desde el que
/// tres elementos seguidos ya estaban en `anterior` en el mismo orden relativo. Entre dos de ellos
/// solo puede faltar lo que «subió» arriba (reescuchas). `None` si no hay ancla.
pub fn ancla(anterior: &[String], actual: &[String]) -> Option<usize> {
    let posicion = |id: &String| anterior.iter().position(|a| a == id);
    (0..actual.len().saturating_sub(2)).find(|&i| {
        let arriba: HashSet<&String> = actual[..i].iter().collect();
        let tres: Vec<Option<usize>> = actual[i..i + 3].iter().map(posicion).collect();
        let [Some(a), Some(b), Some(c)] = tres[..] else { return false };
        let seguidos = |x: usize, y: usize| y > x && anterior[x + 1..y].iter().all(|hueco| arriba.contains(hueco));
        seguidos(a, b) && seguidos(b, c)
    })
}

/// Intervalo `(desde, hasta)` en que pudo sonar algo de un grupo, y su precisión. `None` si el
/// grupo no se reconoce.
pub fn intervalo_de_grupo(grupo: &str, hoy: Fecha, desfase: i32, ahora: i64) -> Option<(i64, i64, Precision)> {
    const MESES_EN: [&str; 12] = [
        "january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december",
    ];
    let medianoche = |fecha: Fecha| tiempo::ts_de_local(fecha, 0, 0, desfase);
    let mes_entero = |anio: i32, mes: u32| {
        let inicio = Fecha::new(anio, mes, 1);
        (medianoche(inicio), (medianoche(inicio.sumar_meses(1)) - 1).min(ahora), Precision::Mes)
    };
    let g = grupo.trim().to_lowercase();
    let resultado = match g.as_str() {
        "hoy" | "today" => (medianoche(hoy), ahora, Precision::Dia),
        "ayer" | "yesterday" => (medianoche(hoy.sumar_dias(-1)), medianoche(hoy) - 1, Precision::Dia),
        "esta semana" | "this week" => (medianoche(hoy.inicio_semana()), ahora, Precision::Semana),
        "la semana pasada" | "semana pasada" | "last week" => {
            let lunes = hoy.inicio_semana();
            (medianoche(lunes.sumar_dias(-7)), medianoche(lunes) - 1, Precision::Semana)
        }
        "este mes" | "this month" => mes_entero(hoy.anio, hoy.mes),
        "el mes pasado" | "mes pasado" | "last month" => {
            let previo = hoy.inicio_mes().sumar_meses(-1);
            mes_entero(previo.anio, previo.mes)
        }
        _ => {
            // «noviembre de 2026», «noviembre», «November 2026».
            let palabras: Vec<&str> = g.split(|c: char| c.is_whitespace() || c == ',').filter(|p| !p.is_empty() && *p != "de").collect();
            let mes = palabras.first().and_then(|p| {
                tiempo::MESES.iter().position(|m| m == p).or_else(|| MESES_EN.iter().position(|m| m == p))
            })? as u32 + 1;
            let anio = palabras.get(1).and_then(|a| a.parse().ok()).unwrap_or(if mes <= hoy.mes { hoy.anio } else { hoy.anio - 1 });
            mes_entero(anio, mes)
        }
    };
    Some(resultado)
}

/// Estrecha los intervalos de una lista de escuchas (de la más nueva a la más vieja): las que se
/// conocen con hora exacta se fijan, una escucha empieza después de que acabe la anterior (más
/// vieja) y acaba antes de que empiece la siguiente (más nueva). Si algo se contradice (p. ej.
/// reescuchas colapsadas), ese elemento conserva su intervalo.
pub fn estrechar(intervalos: &mut [(i64, i64)], exactas: &[Option<i64>], duraciones: &[f64]) {
    let originales = intervalos.to_vec();
    let n = intervalos.len();
    for (intervalo, exacta) in intervalos.iter_mut().zip(exactas) {
        if let Some(t) = *exacta {
            *intervalo = (t, t);
        }
    }
    let duracion = |i: usize| duraciones.get(i).copied().unwrap_or(0.0).max(0.0) as i64;
    // De lo más viejo a lo más nuevo: cada una empieza después del final de la de debajo.
    for i in (0..n.saturating_sub(1)).rev() {
        let minimo = intervalos[i + 1].0 + duracion(i + 1);
        intervalos[i].0 = intervalos[i].0.max(minimo);
    }
    // De lo más nuevo a lo más viejo: cada una acaba antes del principio de la de encima.
    for i in 0..n.saturating_sub(1) {
        let maximo = intervalos[i].1 - duracion(i + 1);
        intervalos[i + 1].1 = intervalos[i + 1].1.min(maximo);
    }
    for (i, intervalo) in intervalos.iter_mut().enumerate() {
        if let Some(t) = exactas.get(i).copied().flatten() {
            *intervalo = (t, t);
        } else if intervalo.0 > intervalo.1 {
            *intervalo = originales[i];
        }
    }
}

/// ¿Es un error de «no castigues a YouTube» (403 o comprobación de bot)?
pub fn es_bloqueo(error: &str) -> bool {
    let e = error.to_lowercase();
    e.contains("403") || e.contains("not a bot") || e.contains("sign in to confirm") || e.contains("429")
}

/// Red: la primera página y, si no aparece el ancla, hasta `PAGINAS` (o `PAGINAS_RELLENO` la
/// primera vez). Se llama fuera del hilo de la historia.
pub fn descargar(plan: Plan, ahora: i64) -> Result<Descarga, String> {
    let desfase = tiempo::desfase_local(ahora);
    let zona = tiempo::zona_horaria();
    let maximo = if plan.relleno { PAGINAS_RELLENO } else { PAGINAS };
    let mut items: Vec<HistoryItem> = Vec::new();
    let mut continuacion: Option<String> = None;
    let mut nuevas = None;
    for pagina in 0..maximo {
        if pagina > 0 {
            esperar_turno("youtube-historial", Duration::from_secs(2));
        }
        let (filas, siguiente) = ytm::history_page(continuacion.as_deref(), desfase, zona.as_deref())?;
        items.extend(filas);
        if !plan.relleno {
            let ids: Vec<String> = items.iter().map(|i| i.video_id.clone()).collect();
            if let Some(i) = ancla(&plan.anterior, &ids) {
                nuevas = Some(i);
                break;
            }
        }
        match siguiente {
            Some(token) => continuacion = Some(token),
            None => break,
        }
    }
    let nuevas = nuevas.unwrap_or(items.len());
    Ok(Descarga { items, nuevas, consulta: ahora, plan })
}

/// Índice: convierte las escuchas nuevas en crudas `Y` con su intervalo (estrechado) y guarda la
/// instantánea. Devuelve las crudas para indexarlas.
pub fn aplicar(almacen: &Almacen, descarga: &Descarga) -> Result<Vec<Escucha>, String> {
    let consulta = descarga.consulta;
    let desfase = tiempo::desfase_local(consulta);
    let hoy = tiempo::local(consulta, desfase).fecha;
    let nuevas = &descarga.items[..descarga.nuevas.min(descarga.items.len())];
    let mut intervalos = Vec::new();
    let mut precisiones = Vec::new();
    for item in nuevas {
        let grupo = intervalo_de_grupo(&item.group, hoy, desfase, consulta);
        let (mut desde, mut hasta, mut precision) = grupo.unwrap_or((consulta - 30 * 86_400, consulta, Precision::Mes));
        if !descarga.plan.relleno && descarga.plan.ultima > 0 {
            // Lo nuevo sonó entre la consulta anterior y esta.
            desde = desde.max(descarga.plan.ultima - 300);
            hasta = hasta.min(consulta);
            if desde > hasta {
                desde = descarga.plan.ultima - 300;
                hasta = consulta;
                precision = Precision::Intervalo;
            }
        }
        intervalos.push((desde, hasta));
        precisiones.push(precision);
    }
    // Anclas exactas: escuchas que ya están en el índice con hora exacta y el mismo vídeo.
    let mut usadas = HashSet::new();
    let exactas: Vec<Option<i64>> = nuevas
        .iter()
        .zip(&intervalos)
        .map(|(item, (desde, hasta))| {
            let (id, inicio) = almacen.exacta_de_video(&item.video_id, *desde - 180, *hasta + 180, &usadas)?;
            usadas.insert(id);
            Some(inicio)
        })
        .collect();
    let duraciones: Vec<f64> = nuevas.iter().map(|i| i.duration).collect();
    estrechar(&mut intervalos, &exactas, &duraciones);
    let mut crudas = Vec::new();
    for (i, (item, (desde, hasta))) in nuevas.iter().zip(&intervalos).enumerate() {
        let mut escucha = Escucha::exacta(fusion::Y, format!("Y:{consulta}:{i}:{}", item.video_id), desde + (hasta - desde) / 2, desfase);
        escucha.inicio_min = *desde;
        escucha.inicio_max = *hasta;
        // Un intervalo de día y medio o menos es «estimada»; si no, la precisión del grupo.
        escucha.precision = if desde == hasta {
            Precision::Exacta
        } else if hasta - desde <= 36 * 3600 {
            Precision::Intervalo
        } else {
            precisiones[i]
        };
        escucha.video_id = item.video_id.clone();
        escucha.titulo = item.title.clone();
        escucha.artista = item.artist.clone();
        escucha.album = item.album.clone();
        escucha.thumb = item.thumb.clone();
        escucha.duracion = item.duration;
        escucha.feedback_token = item.feedback_token.clone();
        escucha.dispositivo = "movil".to_owned();
        escucha.marcar_origen();
        crudas.push(escucha);
    }
    let instantanea: Vec<&String> = descarga.items.iter().map(|i| &i.video_id).take(INSTANTANEA).collect();
    almacen.poner_estado(CLAVE_INSTANTANEA, &json!(instantanea).to_string())?;
    almacen.poner_estado(CLAVE_ULTIMA, &consulta.to_string())?;
    Ok(crudas)
}

/// Apunta una consulta fallida: la próxima espera el enfriamiento o, si es un bloqueo, 6 h.
pub fn anotar_fallo(almacen: &Almacen, error: &str, ahora: i64) -> Result<(), String> {
    almacen.poner_estado(CLAVE_ULTIMA, &ahora.to_string())?;
    if es_bloqueo(error) {
        almacen.poner_estado(CLAVE_PAUSA, &(ahora + PAUSA_BOT).to_string())?;
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn ids(texto: &str) -> Vec<String> {
        texto.split(' ').map(str::to_owned).collect()
    }

    #[test]
    fn ancla_con_escuchas_nuevas_y_reescuchas() {
        let anterior = ids("a b c d e f");
        // Dos nuevas (x, y) encima del ancla «a b c».
        assert_eq!(ancla(&anterior, &ids("x y a b c d e")), Some(2));
        // «c» se volvió a escuchar: sube arriba, y el ancla «a b d» la salta.
        assert_eq!(ancla(&anterior, &ids("c x a b d e f")), Some(2));
        // Nada nuevo.
        assert_eq!(ancla(&anterior, &ids("a b c d")), Some(0));
        // Todo nuevo (más que una página): sin ancla.
        assert_eq!(ancla(&anterior, &ids("p q r s t")), None);
        // Tres viejos pero desordenados no son ancla.
        assert_eq!(ancla(&anterior, &ids("c b a")), None);
    }

    #[test]
    fn estrecha_con_anclas_exactas_y_duraciones() {
        // Tres escuchas en [0, 5000]; la del medio se conoce exacta a los 1000 s.
        let mut intervalos = vec![(0, 5000), (0, 5000), (0, 5000)];
        estrechar(&mut intervalos, &[None, Some(1000), None], &[200.0, 200.0, 200.0]);
        assert_eq!(intervalos, vec![(1200, 5000), (1000, 1000), (0, 800)]);
        // Contradicción (una exacta fuera de orden): el elemento conserva su intervalo.
        let mut raros = vec![(0, 100), (0, 100)];
        estrechar(&mut raros, &[None, Some(90)], &[0.0, 50.0]);
        assert_eq!(raros, vec![(0, 100), (90, 90)]);
    }

    #[test]
    fn grupos_en_espanol_e_ingles() {
        let hoy = Fecha::new(2026, 12, 4);
        let ahora = tiempo::ts_de_local(hoy, 18, 0, 60);
        let (desde, hasta, p) = intervalo_de_grupo("Hoy", hoy, 60, ahora).unwrap();
        assert_eq!((desde, hasta, p), (tiempo::ts_de_local(hoy, 0, 0, 60), ahora, Precision::Dia));
        let (desde, _, _) = intervalo_de_grupo("Yesterday", hoy, 60, ahora).unwrap();
        assert_eq!(desde, tiempo::ts_de_local(Fecha::new(2026, 12, 3), 0, 0, 60));
        let (desde, hasta, p) = intervalo_de_grupo("Noviembre de 2026", hoy, 60, ahora).unwrap();
        assert_eq!(p, Precision::Mes);
        assert_eq!(desde, tiempo::ts_de_local(Fecha::new(2026, 11, 1), 0, 0, 60));
        assert_eq!(hasta, tiempo::ts_de_local(Fecha::new(2026, 12, 1), 0, 0, 60) - 1);
        let (desde, _, _) = intervalo_de_grupo("marzo", hoy, 60, ahora).unwrap();
        assert_eq!(tiempo::local(desde, 60).fecha, Fecha::new(2026, 3, 1));
        let (_, _, p) = intervalo_de_grupo("La semana pasada", hoy, 60, ahora).unwrap();
        assert_eq!(p, Precision::Semana);
        assert!(intervalo_de_grupo("Algo raro", hoy, 60, ahora).is_none());
        assert!(es_bloqueo("http status: 403") && es_bloqueo("Sign in to confirm you're not a bot") && !es_bloqueo("timeout"));
    }

    #[test]
    fn aplica_intervalos_y_se_une_con_la_app() {
        use crate::historia::almacen::tests::{cruda, Temporal};
        let dir = Temporal::new("ytm-sync");
        let mut almacen = Almacen::abrir(&dir.0).unwrap();
        let consulta = tiempo::parse_iso("2026-12-04T17:00:00Z").unwrap();
        let ultima = consulta - 3 * 3600;
        // La app registró «b» a las 15:00 UTC. (Grupo «Esta semana»: su lunes queda lejos en
        // cualquier zona horaria, así que la prueba no depende de la del equipo.)
        almacen.registrar(cruda(fusion::L, "L:b", consulta - 2 * 3600, "B", "Artista", "b")).unwrap();
        let item = |id: &str| HistoryItem { video_id: id.into(), title: id.to_uppercase(), artist: "Artista".into(), group: "Esta semana".into(), duration: 200.0, ..HistoryItem::default() };
        let descarga = Descarga {
            items: vec![item("a"), item("b"), item("c"), item("v1"), item("v2"), item("v3")],
            nuevas: 3,
            consulta,
            plan: Plan { anterior: ids("v1 v2 v3"), ultima, relleno: false },
        };
        let crudas = aplicar(&almacen, &descarga).unwrap();
        assert_eq!(crudas.len(), 3);
        // «a» es posterior a «b» (exacta) + su duración; «c», anterior a «b».
        assert_eq!(crudas[0].inicio_min, consulta - 2 * 3600 + 200);
        assert_eq!(crudas[1].precision, Precision::Exacta);
        assert_eq!(crudas[2].inicio_max, consulta - 2 * 3600 - 200);
        assert_eq!(crudas[2].inicio_min, ultima - 300);
        assert_eq!(crudas[0].precision, Precision::Intervalo);
        let resumen = almacen.importar(crudas).unwrap();
        assert_eq!((resumen.nuevas, resumen.fusionadas), (2, 1));
        // La instantánea queda guardada y la siguiente consulta espera el enfriamiento.
        assert!(preparar(&almacen, consulta + 60).is_err());
        let plan = preparar(&almacen, consulta + ENFRIAMIENTO).unwrap();
        assert_eq!(plan.anterior.len(), 6);
        anotar_fallo(&almacen, "403 Forbidden", consulta + ENFRIAMIENTO).unwrap();
        assert!(preparar(&almacen, consulta + 2 * ENFRIAMIENTO).unwrap_err().contains("pausa"));
    }
}
