//! Lo que hace de la Historia algo a lo que volver: la portada «Hoy», la ficha de una canción o de un
//! artista, la carrera del año, los sellos, las mezclas, la comparación de dos periodos y las paradas de
//! la Travesía («Tu año»). Son consultas de solo lectura sobre el mismo índice que `analitica`.

use super::*;

/// Escuchas que una canción necesita para contar en una mezcla y canciones que hacen falta para que la
/// haya; días sin sonar para darla por olvidada.
const MINIMO_MEZCLA: usize = 5;
const OLVIDO_DIAS: i64 = 120;
const MAX_MEZCLA: usize = 40;
/// Puestos que se ven a la vez en la carrera y artistas que pueden pasar por ellos.
const PUESTOS_CARRERA: usize = 6;
const MAX_CARRERA: usize = 14;

fn filas<T>(conn: &Connection, consulta: &str, valores: Vec<Sql>, lee: impl FnMut(&rusqlite::Row) -> rusqlite::Result<T>) -> Result<Vec<T>> {
    let mut consulta = conn.prepare_cached(consulta).map_err(sql)?;
    let filas = consulta.query_map(params_from_iter(valores), lee).map_err(sql)?;
    filas.collect::<rusqlite::Result<_>>().map_err(sql)
}

/// Canciones (una por obra) de `escuchas {cola}`, que lleva su `WHERE`, `GROUP BY obra_id` y orden.
fn puestos(conn: &Connection, cola: &str, valores: Vec<Sql>) -> Result<Vec<Puesto>> {
    filas(
        conn,
        &format!(
            "SELECT obra_id, MAX(titulo), MAX(artista), MAX(artista_n), MAX(album), MAX(thumb), \
             COALESCE(MAX(CASE WHEN video_id <> '' THEN video_id END), ''), MAX(duracion), COUNT(*), SUM(segundos_ef) FROM escuchas {cola}"
        ),
        valores,
        |f| {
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
        },
    )
}

/// Una canción para pulsarla: lo de `ytm::Track` y cuántas veces ha sonado.
fn cancion_json(p: &Puesto) -> Value {
    let mut valor = p.track();
    valor["album"] = json!(p.album);
    valor["escuchas"] = json!(p.escuchas);
    valor
}

pub(super) fn primera_fecha(conn: &Connection) -> Result<Option<Fecha>> {
    let primera: Option<String> = conn.query_row("SELECT MIN(fecha) FROM dias", [], |f| f.get(0)).map_err(sql)?;
    Ok(primera.and_then(|f| Fecha::parse(&f)))
}

/// Obra de una canción, por su vídeo o por su nombre.
pub(super) fn obra_de(conn: &Connection, video_id: &str, artista: &str, titulo: &str) -> Result<Option<i64>> {
    if !video_id.is_empty() {
        let obra = conn.query_row("SELECT obra_id FROM pistas WHERE video_id = ?1", [video_id], |f| f.get(0)).optional().map_err(sql)?;
        if obra.is_some() {
            return Ok(obra);
        }
    }
    conn.query_row("SELECT id FROM obras WHERE clave = ?1", [fusion::clave_obra(artista, titulo)], |f| f.get(0)).optional().map_err(sql)
}

// ---------------------------------------------------------------------------------------------
// Tu historia con una canción o con un artista

/// Ficha de una canción (`que`: `song`) o de un artista (`artist`): desde cuándo, cuánto, cuándo suena,
/// su récord y sus días del último año.
pub fn ficha(conn: &Connection, que: &str, video_id: &str, artista: &str, titulo: &str, hoy: Fecha) -> Result<Value> {
    let de_artista = que == "artist";
    let vacia = json!({ "que": que, "title": titulo, "artist": artista, "videoId": video_id, "escuchas": 0 });
    let (donde, clave) = if de_artista {
        ("artista_n = ?1", texto(fusion::artista_normal(artista)))
    } else {
        match obra_de(conn, video_id, artista, titulo)? {
            Some(obra) => ("obra_id = ?1", Sql::Integer(obra)),
            None => return Ok(vacia),
        }
    };
    let clave = || vec![clave.clone()];
    let Some(total) = puestos(conn, &format!("WHERE {donde} HAVING COUNT(*) > 0"), clave())?.into_iter().next() else { return Ok(vacia) };
    let (saltadas, medidas, canciones): (i64, i64, i64) = conn
        .query_row(
            &format!("SELECT COALESCE(SUM(saltada), 0), COALESCE(SUM(de_esta_app), 0), COUNT(DISTINCT obra_id) FROM escuchas WHERE {donde}"),
            params_from_iter(clave()),
            |f| Ok((f.get(0)?, f.get(1)?, f.get(2)?)),
        )
        .map_err(sql)?;

    let dias: Vec<(Fecha, i64)> = filas(
        conn,
        &format!("SELECT fecha, COUNT(*) FROM escuchas WHERE {donde} GROUP BY fecha ORDER BY fecha"),
        clave(),
        |f| Ok((f.get::<_, String>(0)?, f.get::<_, i64>(1)?)),
    )?
    .into_iter()
    .filter_map(|(f, n)| Fecha::parse(&f).map(|f| (f, n)))
    .collect();
    let (Some(&(primera, _)), Some(&(ultima, _))) = (dias.first(), dias.last()) else { return Ok(vacia) };
    let record = dias.iter().copied().max_by_key(|&(f, n)| (n, std::cmp::Reverse(f))).unwrap_or((primera, 0));
    let racha = rachas(&dias.iter().map(|d| d.0).collect::<Vec<_>>()).into_iter().map(|r| r.0).max().unwrap_or(0);

    let mut horas = [0i64; 24];
    for (hora, n) in filas(
        conn,
        &format!("SELECT hora, COUNT(*) FROM escuchas WHERE {donde} AND precision <= 1 GROUP BY hora"),
        clave(),
        |f| Ok((f.get::<_, i64>(0)?, f.get::<_, i64>(1)?)),
    )? {
        horas[hora.clamp(0, 23) as usize] += n;
    }
    let puesto: i64 = conn
        .query_row(
            &format!(
                "SELECT COUNT(*) + 1 FROM (SELECT COUNT(*) AS n FROM escuchas GROUP BY {}) WHERE n > ?1",
                if de_artista { "artista_n" } else { "obra_id" }
            ),
            [total.escuchas],
            |f| f.get(0),
        )
        .map_err(sql)?;

    // Meses desde que se conocen (los tres últimos años como mucho), también los que no sonó.
    let mut por_mes: BTreeMap<String, i64> = BTreeMap::new();
    for (fecha, n) in &dias {
        *por_mes.entry(fecha.clave_mes()).or_default() += n;
    }
    let mut mes = primera.inicio_mes().max(hoy.inicio_mes().sumar_meses(-35));
    let mut meses = Vec::new();
    while mes <= hoy {
        meses.push(json!({ "mes": mes.clave_mes(), "escuchas": por_mes.get(&mes.clave_mes()).copied().unwrap_or(0) }));
        mes = mes.sumar_meses(1);
    }

    let mut frases = Vec::new();
    if record.1 > 1 {
        frases.push(i18n::tf("Tu récord: {0} veces el {1}", &[&record.1.to_string(), &tiempo::fecha_media(record.0)]));
    }
    let suma: i64 = horas.iter().sum();
    let franjas = [(i18n::t("de madrugada"), 0..6), (i18n::t("por la mañana"), 6..12), (i18n::t("por la tarde"), 12..20), (i18n::t("de noche"), 20..24)];
    let dominante = franjas.into_iter().map(|(nombre, h)| (nombre, horas[h].iter().sum::<i64>())).max_by_key(|f| f.1);
    if let Some((nombre, n)) = dominante.filter(|f| suma >= 5 && f.1 * 2 >= suma) {
        frases.push(if n * 4 >= suma * 3 { i18n::tf("Casi siempre {0}", &[&nombre]) } else { i18n::tf("Sobre todo {0}", &[&nombre]) });
    }
    if racha >= 3 {
        frases.push(i18n::tf("{0} días seguidos sin faltar", &[&racha.to_string()]));
    }
    if !de_artista && medidas >= 5 {
        frases.push(match saltadas {
            0 => i18n::t("Nunca la has saltado"),
            1 => i18n::tf("La has saltado 1 vez de {0}", &[&medidas.to_string()]),
            n => i18n::tf("La has saltado {0} veces de {1}", &[&n.to_string(), &medidas.to_string()]),
        });
    }
    let ausencia = hoy.dias() - ultima.dias();
    if ausencia >= 30 {
        frases.push(i18n::tf("No suena desde hace {0} días", &[&ausencia.to_string()]));
    }

    let top = if de_artista {
        puestos(conn, &format!("WHERE {donde} GROUP BY obra_id ORDER BY COUNT(*) DESC, SUM(segundos_ef) DESC LIMIT 6"), clave())?
    } else {
        Vec::new()
    };
    let estreno = if de_artista {
        puestos(conn, &format!("WHERE {donde} GROUP BY obra_id ORDER BY MIN(inicio) LIMIT 1"), clave())?.first().map(cancion_json)
    } else {
        None
    };
    let del_artista: i64 = conn.query_row("SELECT COUNT(*) FROM escuchas WHERE artista_n = ?1", [&total.artista_n], |f| f.get(0)).map_err(sql)?;
    let desde = hoy.sumar_dias(-370);
    Ok(json!({
        "que": que,
        "title": if de_artista { String::new() } else { total.titulo.clone() },
        "artist": if de_artista { artista.to_owned() } else { total.artista.clone() },
        "album": if de_artista { String::new() } else { total.album.clone() },
        "thumb": top.first().map_or(&total.thumb, |p| &p.thumb),
        "videoId": if de_artista { String::new() } else { total.video_id.clone() },
        "duration": if de_artista { 0.0 } else { total.duracion },
        "escuchas": total.escuchas, "segundos": total.segundos, "horasTexto": tiempo::duracion_texto(total.segundos),
        "dias": dias.len(), "canciones": canciones, "puesto": puesto, "delArtista": del_artista,
        "primera": primera.iso(), "primeraTexto": tiempo::fecha_media(primera),
        "ultima": ultima.iso(), "ultimaTexto": tiempo::fecha_media(ultima),
        "record": { "fecha": record.0.iso(), "escuchas": record.1 }, "racha": racha,
        "horas": horas, "meses": meses, "hoy": hoy.iso(),
        "calendario": dias.iter().filter(|d| d.0 >= desde).map(|(f, n)| json!([f.iso(), n])).collect::<Vec<_>>(),
        "frases": frases, "topCanciones": top.iter().map(cancion_json).collect::<Vec<_>>(), "estreno": estreno,
    }))
}

// ---------------------------------------------------------------------------------------------
// La carrera del año

/// Escuchas acumuladas, semana a semana, de los artistas que en algún momento del año estuvieron entre
/// los primeros (no solo los que acabaron arriba: los adelantados son la gracia).
pub fn carrera(conn: &Connection, anio: i32, hoy: Fecha) -> Result<Value> {
    let rango = Rango::anio(anio);
    let ultimo = if rango.hasta > hoy { hoy.max(rango.desde) } else { rango.hasta };
    let semana = |f: Fecha| ((f.dias() - rango.desde.dias()) / 7).clamp(0, 52) as usize;
    let pasos = semana(ultimo) + 1;
    let mut artistas: BTreeMap<String, (String, String, Vec<i64>)> = BTreeMap::new();
    for (clave, nombre, thumb, fecha, n) in filas(
        conn,
        "SELECT artista_n, MAX(artista), MAX(thumb), fecha, COUNT(*) FROM escuchas WHERE fecha BETWEEN ?1 AND ?2 GROUP BY artista_n, fecha",
        rango.valores(),
        |f| Ok((f.get::<_, String>(0)?, f.get::<_, String>(1)?, f.get::<_, String>(2)?, f.get::<_, String>(3)?, f.get::<_, i64>(4)?)),
    )? {
        let Some(fecha) = Fecha::parse(&fecha) else { continue };
        let entrada = artistas.entry(clave).or_insert_with(|| (nombre.clone(), String::new(), vec![0; pasos]));
        if entrada.1.is_empty() {
            entrada.1 = thumb;
        }
        entrada.2[semana(fecha).min(pasos - 1)] += n;
    }
    let mut lista: Vec<(String, String, Vec<i64>)> = artistas.into_values().collect();
    for artista in &mut lista {
        for i in 1..pasos {
            artista.2[i] += artista.2[i - 1];
        }
    }
    // Los que asoman entre los primeros en alguna semana, con preferencia para los que acaban mejor.
    let mut asoma = vec![false; lista.len()];
    for paso in 0..pasos {
        let mut orden: Vec<usize> = (0..lista.len()).filter(|&i| lista[i].2[paso] > 0).collect();
        orden.sort_by_key(|&i| std::cmp::Reverse(lista[i].2[paso]));
        orden.iter().take(PUESTOS_CARRERA).for_each(|&i| asoma[i] = true);
    }
    let mut quedan: Vec<(String, String, Vec<i64>)> = lista.into_iter().zip(asoma).filter(|(_, asoma)| *asoma).map(|(artista, _)| artista).collect();
    quedan.sort_by_key(|a| std::cmp::Reverse(a.2[pasos - 1]));
    quedan.truncate(MAX_CARRERA);
    let fecha_paso = |i: usize| rango.desde.sumar_dias(i as i64 * 7 + 6).min(ultimo);
    Ok(json!({
        "anio": anio, "puestos": PUESTOS_CARRERA,
        "pasos": (0..pasos).map(|i| { let f = fecha_paso(i); json!({ "fecha": f.iso(), "etiqueta": tiempo::dia_y_mes(f) }) }).collect::<Vec<_>>(),
        "artistas": quedan.into_iter().map(|(artist, thumb, acumulado)| json!({ "artist": artist, "thumb": thumb, "acumulado": acumulado })).collect::<Vec<_>>(),
    }))
}

// ---------------------------------------------------------------------------------------------
// Sellos

/// Una familia de sellos: sus umbrales, cuándo se pasó cada uno (con un detalle) y por dónde va.
struct Familia {
    id: &'static str,
    texto: &'static str,
    icono: &'static str,
    unidad: &'static str,
    umbrales: &'static [i64],
    ganados: Vec<(i64, Fecha, String)>,
    lleva: i64,
}

impl Familia {
    /// Los umbrales que se pasan al ir sumando `serie` (fecha y cantidad, en orden).
    fn acumulada(mut self, serie: impl Iterator<Item = (Fecha, i64)>, escala: i64) -> Self {
        let mut suma = 0;
        for (fecha, n) in serie {
            suma += n;
            for &umbral in &self.umbrales[self.ganados.len()..] {
                if suma < umbral * escala {
                    break;
                }
                self.ganados.push((umbral, fecha, String::new()));
            }
        }
        self.lleva = suma / escala;
        self
    }

    fn cifra(&self, umbral: i64) -> String {
        // En japonés también «h»: «5000時間» no cabe en el sello.
        format!("{}{}", tiempo::miles(umbral), if self.unidad == "h" { " h" } else { "" })
    }
}

/// Los hitos como colección: los ganados (del más reciente al más antiguo) y, de cada familia, el
/// siguiente con lo que falta.
pub fn sellos(conn: &Connection, hoy: Fecha) -> Result<Value> {
    let nueva = |id, texto, icono, unidad, umbrales| Familia { id, texto, icono, unidad, umbrales, ganados: Vec::new(), lleva: 0 };
    let fechas = |lista: Vec<String>| lista.into_iter().filter_map(|f| Fecha::parse(&f)).collect::<Vec<_>>();
    let dias: Vec<(Fecha, i64, i64)> = filas(conn, "SELECT fecha, escuchas, segundos FROM dias ORDER BY fecha", vec![], |f| {
        Ok((f.get::<_, String>(0)?, f.get::<_, i64>(1)?, f.get::<_, i64>(2)?))
    })?
    .into_iter()
    .filter_map(|(f, n, s)| Fecha::parse(&f).map(|f| (f, n, s)))
    .collect();
    let Some(&(primera, ..)) = dias.first() else { return Ok(json!({ "ganados": [], "siguientes": [] })) };
    let artistas = fechas(filas(conn, "SELECT MIN(fecha) FROM escuchas GROUP BY artista_n ORDER BY 1", vec![], |f| f.get(0))?);
    let obras = fechas(filas(conn, "SELECT MIN(fecha) FROM escuchas GROUP BY obra_id ORDER BY 1", vec![], |f| f.get(0))?);
    let madrugada: Vec<(Fecha, i64)> = filas(
        conn,
        "SELECT fecha, COUNT(*) FROM escuchas WHERE hora < 6 AND precision <= 1 GROUP BY fecha ORDER BY fecha",
        vec![],
        |f| Ok((f.get::<_, String>(0)?, f.get::<_, i64>(1)?)),
    )?
    .into_iter()
    .filter_map(|(f, n)| Fecha::parse(&f).map(|f| (f, n)))
    .collect();
    let mut familias = vec![
        nueva("escuchas", "escuchas", "waveform", "", &[100, 1000, 5000, 10_000, 25_000, 50_000, 100_000]).acumulada(dias.iter().map(|d| (d.0, d.1)), 1),
        nueva("horas", "de música", "clock", "h", &[10, 100, 250, 500, 1000, 2000, 5000]).acumulada(dias.iter().map(|d| (d.0, d.2)), 3600),
        nueva("artistas", "artistas distintos", "artist", "", &[10, 50, 100, 250, 500, 1000]).acumulada(artistas.into_iter().map(|f| (f, 1)), 1),
        nueva("canciones", "canciones distintas", "album", "", &[50, 100, 500, 1000, 2500, 5000]).acumulada(obras.into_iter().map(|f| (f, 1)), 1),
        nueva("madrugada", "de madrugada", "moon", "", &[10, 100, 500, 1000]).acumulada(madrugada.into_iter(), 1),
    ];

    // Días seguidos: cuenta la racha que está viva, no la mejor.
    let mut racha = nueva("racha", "días seguidos", "flame", "", &[7, 14, 30, 60, 100, 200, 365]);
    let todas = rachas(&dias.iter().map(|d| d.0).collect::<Vec<_>>());
    for &umbral in racha.umbrales {
        if let Some(r) = todas.iter().find(|r| r.0 >= umbral) {
            racha.ganados.push((umbral, r.1.sumar_dias(umbral - 1), String::new()));
        }
    }
    racha.lleva = todas.last().filter(|r| r.2.dias() >= hoy.dias() - 1).map_or(0, |r| r.0);
    familias.push(racha);

    let mut maraton = nueva("maraton", "en un solo día", "calendar", "h", &[2, 4, 6, 8, 12]);
    for &umbral in maraton.umbrales {
        if let Some(d) = dias.iter().find(|d| d.2 >= umbral * 3600) {
            maraton.ganados.push((umbral, d.0, String::new()));
        }
    }
    maraton.lleva = dias.iter().map(|d| d.2).max().unwrap_or(0) / 3600;
    familias.push(maraton);

    // De una canción y de un artista: las fechas ya están en los hitos guardados.
    let hitos = hitos_guardados(conn)?;
    for (id, texto, icono, umbrales, por, cancion) in [
        ("cancion", "a una canción", "heart", &[50i64, 100, 500, 1000][..], "obra_id", true),
        ("artista", "a un artista", "star", &[100i64, 500, 1000, 5000][..], "artista_n", false),
    ] {
        let mut familia = Familia { id, texto, icono, unidad: "", umbrales, ganados: Vec::new(), lleva: 0 };
        for &umbral in umbrales {
            let marca = format!("{umbral} escuchas de ");
            let quien = |h: &Value| {
                let resto = h["titulo"].as_str()?.strip_prefix(&marca)?.to_owned();
                (h["tipo"] == "trophy" && resto.starts_with('«') == cancion).then_some(resto)
            };
            // La lista va de lo más reciente a lo más antiguo: la última es la primera vez.
            if let Some((h, quien)) = hitos.iter().rev().find_map(|h| quien(h).map(|q| (h, q))) {
                familia.ganados.push((umbral, h["fecha"].as_str().and_then(Fecha::parse).unwrap_or(primera), quien));
            }
        }
        familia.lleva = conn
            .query_row(&format!("SELECT COALESCE(MAX(n), 0) FROM (SELECT COUNT(*) AS n FROM escuchas GROUP BY {por})"), [], |f| f.get(0))
            .map_err(sql)?;
        familias.push(familia);
    }

    let mut anos = nueva("anos", "con tu historia", "trophy", "anos", &[1, 2, 3, 5, 10]);
    for &umbral in anos.umbrales {
        let cumple = Fecha::new(primera.anio + umbral as i32, primera.mes, primera.dia);
        if cumple <= hoy {
            anos.ganados.push((umbral, cumple, String::new()));
        }
    }
    let siguiente_ano = anos.umbrales.get(anos.ganados.len()).copied();
    let vividos = hoy.dias() - primera.dias();

    let mut ganados = Vec::new();
    let mut siguientes = Vec::new();
    for f in familias.iter().chain([&anos]) {
        let cifra = |umbral: i64| match (f.unidad, umbral) {
            ("anos", 1) => i18n::t("1 año"),
            ("anos", n) => i18n::tf("{0} años", &[&n.to_string()]),
            _ => f.cifra(umbral),
        };
        let base = |umbral: i64| json!({ "familia": f.id, "cifra": cifra(umbral), "texto": i18n::t(f.texto), "icono": f.icono });
        for (umbral, fecha, detalle) in &f.ganados {
            let mut sello = base(*umbral);
            sello["fecha"] = json!(fecha.iso());
            sello["fechaTexto"] = json!(tiempo::fecha_media(*fecha));
            sello["detalle"] = json!(detalle);
            ganados.push(sello);
        }
        let Some(&umbral) = f.umbrales.get(f.ganados.len()) else { continue };
        let mut sello = base(umbral);
        let (lleva, meta) = match siguiente_ano.filter(|_| f.id == "anos") {
            Some(n) => (vividos, Fecha::new(primera.anio + n as i32, primera.mes, primera.dia).dias() - primera.dias()),
            None => (f.lleva, umbral),
        };
        let falta = (meta - lleva).max(1);
        sello["progreso"] = json!((lleva as f64 / meta.max(1) as f64).clamp(0.0, 1.0));
        sello["falta"] = json!(match f.id {
            "anos" | "racha" if falta == 1 => i18n::t("Falta 1 día"),
            "anos" | "racha" => i18n::tf("Faltan {0} días", &[&tiempo::miles(falta)]),
            _ if f.unidad == "h" && falta == 1 => i18n::t("Falta 1 h"),
            _ if f.unidad == "h" => i18n::tf("Faltan {0} h", &[&tiempo::miles(falta)]),
            _ if falta == 1 => i18n::t("Falta 1"),
            _ => i18n::tf("Faltan {0}", &[&tiempo::miles(falta)]),
        });
        siguientes.push(sello);
    }
    ganados.sort_by(|a, b| b["fecha"].as_str().cmp(&a["fecha"].as_str()));
    siguientes.sort_by(|a, b| b["progreso"].as_f64().unwrap_or(0.0).total_cmp(&a["progreso"].as_f64().unwrap_or(0.0)));
    Ok(json!({ "ganados": ganados, "siguientes": siguientes }))
}

// ---------------------------------------------------------------------------------------------
// Mezclas

/// Los artistas más escuchados, cada uno con sus canciones que más han sonado y se pueden reproducir.
pub fn artistas(conn: &Connection) -> Result<Value> {
    const ARTISTAS: usize = 24;
    const CANCIONES: usize = 15;
    let orden: Vec<(String, String)> = filas(
        conn,
        "SELECT artista_n, MAX(artista) FROM escuchas WHERE artista_n <> '' GROUP BY artista_n ORDER BY COUNT(*) DESC LIMIT ?1",
        vec![Sql::Integer(ARTISTAS as i64)],
        |f| Ok((f.get(0)?, f.get(1)?)),
    )?;
    let mut suyas: HashMap<String, Vec<Value>> = HashMap::new();
    for p in puestos(conn, "WHERE artista_n <> '' GROUP BY obra_id ORDER BY COUNT(*) DESC LIMIT 3000", vec![])? {
        let lista = suyas.entry(p.artista_n.clone()).or_default();
        if lista.len() < CANCIONES && !p.video_id.is_empty() {
            lista.push(cancion_json(&p));
        }
    }
    let lista: Vec<Value> = orden
        .into_iter()
        .map(|(clave, nombre)| {
            let pistas = suyas.remove(&clave).unwrap_or_default();
            json!({ "nombre": crate::listenbrainz::main_artist(&nombre), "thumb": pistas.first().map_or(json!(""), |p| p["thumb"].clone()), "pistas": pistas })
        })
        .collect();
    Ok(json!({ "lista": lista }))
}

/// Una canción que se oía: el mes en que más sonó y los que hace que no suena.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Recuerdo {
    pub pista: crate::ytm::Track,
    /// `2026-03`.
    pub mes: String,
    pub meses: u32,
}

/// Las que más sonaron y hace meses que no, para el DJ.
pub fn olvidadas(conn: &Connection, hoy: Fecha) -> Result<Vec<Recuerdo>> {
    let cola = format!("GROUP BY obra_id HAVING COUNT(*) >= {MINIMO_MEZCLA} AND MAX(fecha) < ?1 ORDER BY COUNT(*) DESC LIMIT 200");
    recuerdos(conn, puestos(conn, &cola, vec![texto(hoy.sumar_dias(-OLVIDO_DIAS).iso())])?, hoy)
}

/// Las de un artista que más han sonado.
pub fn del_artista(conn: &Connection, artista: &str, hoy: Fecha) -> Result<Vec<Recuerdo>> {
    let suyas = puestos(conn, "WHERE artista_n = ?1 GROUP BY obra_id ORDER BY COUNT(*) DESC LIMIT 60", vec![texto(fusion::artista_normal(artista))])?;
    recuerdos(conn, suyas, hoy)
}

fn recuerdos(conn: &Connection, canciones: Vec<Puesto>, hoy: Fecha) -> Result<Vec<Recuerdo>> {
    let mut consulta = conn.prepare_cached("SELECT mes, COUNT(*), MAX(fecha) FROM escuchas WHERE obra_id = ?1 GROUP BY mes ORDER BY COUNT(*) DESC, mes DESC").map_err(sql)?;
    let mut out = Vec::new();
    for p in canciones.into_iter().filter(|p| !p.video_id.is_empty()) {
        let meses = consulta
            .query_map([p.obra], |f| Ok((f.get::<_, String>(0)?, f.get::<_, String>(2)?)))
            .and_then(Iterator::collect::<rusqlite::Result<Vec<_>>>)
            .map_err(sql)?;
        let Some(ultima) = meses.iter().filter_map(|(_, fecha)| Fecha::parse(fecha)).max() else { continue };
        out.push(Recuerdo {
            mes: meses[0].0.clone(),
            meses: ((hoy.dias() - ultima.dias()).max(0) / 30) as u32,
            pista: crate::ytm::Track {
                title: p.titulo,
                artist: p.artista,
                album: p.album,
                thumb: p.thumb,
                video_id: p.video_id,
                duration: p.duracion,
                ..Default::default()
            },
        });
    }
    Ok(out)
}

/// Canciones del viaje «De entonces a hoy» y épocas en las que se reparte, como mucho; con menos épocas o
/// menos canciones no hay viaje.
const VIAJE: usize = 60;
const EPOCAS: usize = 20;
const EPOCAS_MINIMO: usize = 3;
const VIAJE_MINIMO: usize = 12;

/// De lo primero que sonó a lo de esta semana, en orden: unas canciones de cada época, con más papeletas
/// cuanto más sonaron en ella. Por meses o, con poca historia, por semanas (`seccion`). `semilla` cambia lo
/// que sale.
fn viaje(conn: &Connection, semilla: u64) -> Result<Vec<Value>> {
    for clave in ["mes", "date(fecha, '-6 days', 'weekday 1')"] {
        let sonaron: Vec<(String, i64, i64)> = filas(
            conn,
            &format!("SELECT {clave} AS epoca, obra_id, COUNT(*) FROM escuchas GROUP BY epoca, obra_id HAVING MAX(video_id) <> '' ORDER BY epoca, obra_id"),
            vec![],
            |f| Ok((f.get(0)?, f.get(1)?, f.get(2)?)),
        )?;
        let elegidas = reparte_viaje(&sonaron, semilla);
        if elegidas.len() < VIAJE_MINIMO {
            continue;
        }
        let mut canciones: HashMap<i64, Puesto> = puestos(conn, "GROUP BY obra_id", vec![])?.into_iter().map(|p| (p.obra, p)).collect();
        return Ok(elegidas
            .into_iter()
            .filter_map(|(epoca, obra)| {
                let mut cancion = cancion_json(&canciones.remove(&obra)?);
                cancion["seccion"] = json!(epoca);
                Some(cancion)
            })
            .collect());
    }
    Ok(Vec::new())
}

/// Reparte las canciones del viaje entre las épocas de `sonaron` (`(época, obra, veces)`, en orden). Cada
/// obra sale una vez.
fn reparte_viaje(sonaron: &[(String, i64, i64)], semilla: u64) -> Vec<(String, i64)> {
    let mut epocas: Vec<(&str, Vec<(i64, i64)>)> = Vec::new();
    for (epoca, obra, veces) in sonaron {
        match epocas.last_mut() {
            Some((ultima, obras)) if ultima == epoca => obras.push((*obra, *veces)),
            _ => epocas.push((epoca, vec![(*obra, *veces)])),
        }
    }
    if epocas.len() < EPOCAS_MINIMO {
        return Vec::new();
    }
    // Con muchas, unas cuantas a la misma distancia, siempre con la primera y la última.
    if epocas.len() > EPOCAS {
        let n = epocas.len();
        epocas = (0..EPOCAS).map(|i| std::mem::take(&mut epocas[i * (n - 1) / (EPOCAS - 1)])).collect();
    }
    // La raíz: un mes con el triple de escuchas no se lleva el triple del viaje.
    let peso = |obras: &[(i64, i64)]| (obras.iter().map(|(_, veces)| *veces).sum::<i64>() as f64).sqrt();
    let total: f64 = epocas.iter().map(|(_, obras)| peso(obras)).sum();
    let mut azar = semilla | 1;
    let mut sortea = || {
        azar ^= azar >> 12;
        azar ^= azar << 25;
        azar ^= azar >> 27;
        (azar.wrapping_mul(0x2545_F491_4F6C_DD1D) >> 11) as f64 / (1u64 << 53) as f64
    };
    let mut usadas = HashSet::new();
    let mut out = Vec::new();
    // Los dos extremos eligen primero: el viaje empieza al principio y llega hasta hoy aunque se repitan las
    // mismas canciones.
    let ultima = epocas.len() - 1;
    for i in [0, ultima].into_iter().chain(1..ultima) {
        let (epoca, obras) = &epocas[i];
        let cuantas = ((VIAJE as f64 * peso(obras) / total).round() as usize).max(1);
        // Sorteo con peso y sin repetir: a cada una, su número elevado a 1/veces, y las más altas.
        let mut numeros: Vec<(f64, i64)> =
            obras.iter().map(|(obra, veces)| (sortea().powf(1.0 / *veces as f64), *obra)).filter(|(_, obra)| !usadas.contains(obra)).collect();
        numeros.sort_by(|a, b| b.0.total_cmp(&a.0));
        for (_, obra) in numeros.into_iter().take(cuantas) {
            usadas.insert(obra);
            out.push(((*epoca).to_owned(), obra));
        }
    }
    out.sort_by(|a, b| a.0.cmp(&b.0));
    out
}

/// Listas que salen solas de la historia. Solo las que juntan suficientes canciones.
pub fn mezclas(conn: &Connection, hoy: Fecha, hora: u32) -> Result<Value> {
    let limite = format!("LIMIT {MAX_MEZCLA}");
    let entre = |desde: Fecha, hasta: Fecha| vec![texto(desde.iso()), texto(hasta.iso())];
    let verano = if hoy >= Fecha::new(hoy.anio, 6, 21) { hoy.anio } else { hoy.anio - 1 };
    let hace = Fecha::new(hoy.anio - 1, hoy.mes, hoy.dia);
    let nuevas = hoy.sumar_dias(-60);
    let hay_antes = primera_fecha(conn)?.is_some_and(|f| f < nuevas);
    let por_escuchas = "GROUP BY obra_id ORDER BY COUNT(*) DESC, SUM(segundos_ef) DESC";
    let mut todas = vec![
        (
            "hora",
            i18n::tf("Las de las {0} h", &[&hora.to_string()]),
            i18n::t("Lo que pones a esta hora"),
            puestos(
                conn,
                &format!("WHERE precision <= 1 AND hora IN (?1, ?2, ?3) {por_escuchas} {limite}"),
                [hora + 23, hora, hora + 1].iter().map(|h| Sql::Integer((h % 24) as i64)).collect(),
            )?,
        ),
        (
            "olvidadas",
            i18n::t("Las olvidadas"),
            i18n::t("Sonaron mucho y hace meses que no"),
            puestos(
                conn,
                &format!("GROUP BY obra_id HAVING COUNT(*) >= {MINIMO_MEZCLA} AND MAX(fecha) < ?1 ORDER BY COUNT(*) DESC {limite}"),
                vec![texto(hoy.sumar_dias(-OLVIDO_DIAS).iso())],
            )?,
        ),
        (
            "verano",
            i18n::tf("Tu verano de {0}", &[&verano.to_string()]),
            i18n::t("Del 21 de junio al 22 de septiembre"),
            puestos(conn, &format!("WHERE fecha BETWEEN ?1 AND ?2 {por_escuchas} {limite}"), entre(Fecha::new(verano, 6, 21), Fecha::new(verano, 9, 22)))?,
        ),
        (
            "siempre",
            i18n::t("Las de siempre"),
            i18n::t("Suenan casi todos los meses"),
            puestos(
                conn,
                &format!("GROUP BY obra_id HAVING COUNT(DISTINCT mes) >= 4 ORDER BY COUNT(DISTINCT mes) DESC, COUNT(*) DESC {limite}"),
                vec![],
            )?,
        ),
        (
            "madrugada",
            i18n::t("De madrugada"),
            i18n::t("Lo que suena entre las 0 y las 6"),
            puestos(conn, &format!("WHERE precision <= 1 AND hora < 6 {por_escuchas} {limite}"), vec![])?,
        ),
        (
            "hace-un-ano",
            i18n::t("Hace un año"),
            i18n::t("Lo de estas mismas semanas"),
            puestos(conn, &format!("WHERE fecha BETWEEN ?1 AND ?2 {por_escuchas} {limite}"), entre(hace.sumar_dias(-15), hace.sumar_dias(15)))?,
        ),
    ];
    if hay_antes {
        todas.insert(
            2,
            (
                "nuevas",
                i18n::t("Recién llegadas"),
                i18n::t("Las descubriste en los últimos dos meses"),
                puestos(conn, &format!("GROUP BY obra_id HAVING MIN(fecha) >= ?1 ORDER BY COUNT(*) DESC {limite}"), vec![texto(nuevas.iso())])?,
            ),
        );
    }
    let semilla = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_or(1, |d| d.as_nanos() as u64);
    let viaje = viaje(conn, semilla)?;
    let del_viaje = (!viaje.is_empty())
        .then(|| json!({ "id": "viaje", "titulo": i18n::t("De entonces a hoy"), "detalle": i18n::t("De lo primero que oías a lo de esta semana, en orden"), "pistas": viaje }));
    let las_demas = todas
        .into_iter()
        .filter(|(.., canciones)| canciones.len() >= MINIMO_MEZCLA)
        .map(|(id, titulo, detalle, canciones)| {
            json!({ "id": id, "titulo": titulo, "detalle": detalle, "pistas": canciones.iter().map(cancion_json).collect::<Vec<_>>() })
        });
    let lista: Vec<Value> = del_viaje.into_iter().chain(las_demas).collect();
    Ok(json!({ "lista": lista }))
}

// ---------------------------------------------------------------------------------------------
// Hoy

/// La portada de la Historia: el día en 24 horas frente a un día normal, la semana, la racha, los
/// recuerdos y el sello más cercano. (Las mezclas repasan toda la historia y llegan aparte.)
pub fn portada(conn: &Connection, hoy: Fecha) -> Result<Value> {
    let rango = Rango { desde: hoy, hasta: hoy };
    let t = totales(conn, rango, &Filtro::default())?;
    let mut horas = [0i64; 24];
    for (h, s) in filas(conn, "SELECT hora, SUM(segundos_ef) FROM escuchas WHERE fecha = ?1 AND precision <= 1 GROUP BY hora", vec![texto(hoy.iso())], |f| {
        Ok((f.get::<_, i64>(0)?, f.get::<_, i64>(1)?))
    })? {
        horas[h.clamp(0, 23) as usize] = s;
    }
    // Un día normal: la media de los días con música de las últimas ocho semanas.
    let (con_musica, segundos): (i64, i64) = conn
        .query_row(
            "SELECT COUNT(*), COALESCE(SUM(segundos), 0) FROM dias WHERE fecha BETWEEN ?1 AND ?2",
            [hoy.sumar_dias(-56).iso(), hoy.sumar_dias(-1).iso()],
            |f| Ok((f.get(0)?, f.get(1)?)),
        )
        .map_err(sql)?;
    let de_la_semana: HashMap<String, (i64, String)> = filas(
        conn,
        "SELECT fecha, segundos, thumb_top FROM dias WHERE fecha BETWEEN ?1 AND ?2",
        vec![texto(hoy.sumar_dias(-6).iso()), texto(hoy.iso())],
        |f| Ok((f.get::<_, String>(0)?, (f.get::<_, i64>(1)?, f.get::<_, Option<String>>(2)?.unwrap_or_default()))),
    )?
    .into_iter()
    .collect();
    let semana: Vec<Value> = (0..7)
        .map(|i| {
            let f = hoy.sumar_dias(i - 6);
            let (segundos, thumb) = de_la_semana.get(&f.iso()).cloned().unwrap_or_default();
            json!({ "fecha": f.iso(), "dia": tiempo::dia_inicial(f), "segundos": segundos, "thumb": thumb })
        })
        .collect();
    let recientes = puestos(conn, "GROUP BY obra_id ORDER BY MAX(inicio) DESC LIMIT 8", vec![])?;
    let todas = rachas(&fechas_con_musica(conn, Rango { desde: primera_fecha(conn)?.unwrap_or(hoy), hasta: hoy })?);
    let memoria = hitos(conn, hoy)?;
    let sellos = sellos(conn, hoy)?;
    Ok(json!({
        "fecha": hoy.iso(), "titulo": tiempo::fecha_larga(hoy), "totales": t.json(1), "horas": horas,
        "normal": if con_musica > 0 { segundos / con_musica } else { 0 },
        "racha": {
            "actual": todas.last().filter(|r| r.2.dias() >= hoy.dias() - 1).map_or(0, |r| r.0),
            "maxima": todas.iter().map(|r| r.0).max().unwrap_or(0),
        },
        "semana": semana, "recientes": recientes.iter().map(cancion_json).collect::<Vec<_>>(),
        "cancionDelDia": memoria["cancionDelDia"], "recuerdos": memoria["talDiaComoHoy"], "haceUnMes": memoria["haceUnMes"],
        "sello": sellos["siguientes"].get(0), "ultimoSello": sellos["ganados"].get(0),
    }))
}

// ---------------------------------------------------------------------------------------------
// Comparar

fn lado(conn: &Connection, clave: &str, hoy: Fecha) -> Result<(Value, Rango)> {
    let base = Fecha::parse(clave).unwrap_or(hoy);
    let (rango, titulo) = if clave.len() == 4 {
        (Rango::anio(base.anio), base.anio.to_string())
    } else {
        (Rango::mes(base.anio, base.mes), tiempo::mes_titulo(base.anio, base.mes))
    };
    let t = totales(conn, rango, &Filtro::default())?;
    let (franjas, reloj) = horario(conn, rango)?;
    let nuevas: i64 = conn
        .query_row(
            "SELECT COUNT(*) FROM (SELECT MIN(fecha) AS primera FROM escuchas GROUP BY obra_id) WHERE primera BETWEEN ?1 AND ?2",
            [rango.desde.iso(), rango.hasta.iso()],
            |f| f.get(0),
        )
        .map_err(sql)?;
    let canciones = top_obras(conn, rango, &Filtro::default(), 5)?;
    let artistas = top_artistas(conn, rango, 5)?;
    let json = json!({
        "clave": clave, "titulo": titulo, "totales": t.json(rango.dias()), "reloj": reloj, "horario": franjas, "nuevas": nuevas,
        "topCanciones": canciones.iter().map(cancion_json).collect::<Vec<_>>(),
        "topArtistas": artistas.iter().map(|p| json!({ "artist": p.artista, "thumb": p.thumb, "escuchas": p.escuchas, "segundos": p.segundos })).collect::<Vec<_>>(),
    });
    Ok((json, rango))
}

/// Dos periodos (`AAAA-MM` o `AAAA`) uno frente al otro: sus cifras, cuánto se parecen y quién sube y
/// baja de `a` a `b`.
pub fn comparar(conn: &Connection, a: &str, b: &str, hoy: Fecha) -> Result<Value> {
    let ((lado_a, rango_a), (lado_b, rango_b)) = (lado(conn, a, hoy)?, lado(conn, b, hoy)?);
    let por_artista = |rango: Rango| -> Result<HashMap<String, (String, i64)>> {
        Ok(filas(
            conn,
            "SELECT artista_n, MAX(artista), SUM(segundos_ef) FROM escuchas WHERE fecha BETWEEN ?1 AND ?2 GROUP BY artista_n",
            rango.valores(),
            |f| Ok((f.get::<_, String>(0)?, (f.get::<_, String>(1)?, f.get::<_, i64>(2)?))),
        )?
        .into_iter()
        .collect())
    };
    let (de_a, de_b) = (por_artista(rango_a)?, por_artista(rango_b)?);
    let total = |m: &HashMap<String, (String, i64)>| m.values().map(|v| v.1).sum::<i64>().max(1) as f64;
    let (total_a, total_b) = (total(&de_a), total(&de_b));
    // Parecido: cuánto tiempo se reparte igual entre los mismos artistas (0 nada, 1 idéntico). Y los cambios,
    // en parte del tiempo de cada periodo: así un año a medias se puede comparar con uno entero.
    let mut parecido = 0.0;
    let mut cambios: Vec<(String, f64)> = Vec::new();
    for clave in de_a.keys().chain(de_b.keys().filter(|k| !de_a.contains_key(*k))) {
        let parte = |m: &HashMap<String, (String, i64)>, total: f64| m.get(clave).map_or(0.0, |v| v.1 as f64 / total);
        let (pa, pb) = (parte(&de_a, total_a), parte(&de_b, total_b));
        parecido += pa.min(pb);
        let nombre = de_b.get(clave).or(de_a.get(clave)).map(|v| v.0.clone()).unwrap_or_default();
        cambios.push((nombre, pb - pa));
    }
    cambios.sort_by(|x, y| y.1.total_cmp(&x.1));
    let quien = |lista: Vec<&(String, f64)>| lista.into_iter().map(|(artist, delta)| json!({ "artist": artist, "delta": delta })).collect::<Vec<_>>();
    let comunes = puestos(
        conn,
        "WHERE obra_id IN (SELECT obra_id FROM escuchas WHERE fecha BETWEEN ?1 AND ?2) \
         AND obra_id IN (SELECT obra_id FROM escuchas WHERE fecha BETWEEN ?3 AND ?4) \
         AND (fecha BETWEEN ?1 AND ?2 OR fecha BETWEEN ?3 AND ?4) GROUP BY obra_id ORDER BY COUNT(*) DESC",
        rango_a.valores().into_iter().chain(rango_b.valores()).collect(),
    )?;
    let meses: Vec<String> = filas(conn, "SELECT DISTINCT mes FROM escuchas ORDER BY mes DESC", vec![], |f| f.get(0))?;
    let mut anios: Vec<String> = meses.iter().map(|m| m[..4].to_owned()).collect();
    anios.dedup();
    Ok(json!({
        "a": lado_a, "b": lado_b, "parecido": parecido,
        "suben": quien(cambios.iter().filter(|c| c.1 > 0.005).take(3).collect()),
        "bajan": quien(cambios.iter().rev().filter(|c| c.1 < -0.005).take(3).collect()),
        "enComun": comunes.len(), "comunes": comunes.iter().take(5).map(cancion_json).collect::<Vec<_>>(),
        "meses": meses.iter().filter_map(|m| Fecha::parse(m)).map(|f| json!({ "id": f.clave_mes(), "label": tiempo::mes_y_ano(f) })).collect::<Vec<_>>(),
        "anios": anios,
    }))
}

// ---------------------------------------------------------------------------------------------
// La Travesía de «Tu año»

/// Los doce meses del año con lo que más sonó en cada uno: el cauce del río y sus carátulas.
pub(super) fn cauce(conn: &Connection, anio: i32) -> Result<Vec<Value>> {
    (1..=12)
        .map(|mes| {
            let rango = Rango::mes(anio, mes);
            let t = totales(conn, rango, &Filtro::default())?;
            let obras = if t.escuchas > 0 { top_obras(conn, rango, &Filtro::default(), 4)? } else { Vec::new() };
            Ok(json!({
                "clave": rango.desde.clave_mes(), "nombre": tiempo::mes_corto(mes), "titulo": tiempo::mes_titulo(anio, mes),
                "escuchas": t.escuchas, "segundos": t.segundos, "horasTexto": tiempo::duracion_texto(t.segundos),
                "obras": obras.iter().map(cancion_json).collect::<Vec<_>>(),
            }))
        })
        .collect()
}

/// Dónde cae una fecha en el río: 0 es el centro de enero y 11 el de diciembre.
fn en_el_rio(fecha: Fecha) -> f64 {
    let dias = tiempo::dias_del_mes(fecha.anio, fecha.mes) as f64;
    (fecha.mes as f64 - 1.0 + (fecha.dia as f64 - 0.5) / dias - 0.5).clamp(0.0, 11.0)
}

/// Las paradas de la Travesía, en el orden del año: la cámara siempre avanza. Cada una lleva `mes` (dónde
/// para) y, si la hay, la `cancion` que le pone música.
pub(super) fn paradas(conn: &Connection, anio: i32, hoy: Fecha, t: &Totales, top: &[Puesto]) -> Result<Vec<Value>> {
    let rango = Rango::anio(anio);
    let sin = Filtro::default();
    let meses_de = |donde: &str, clave: Sql| -> Result<Vec<(String, i64)>> {
        filas(
            conn,
            &format!("SELECT mes, COUNT(*) FROM escuchas WHERE fecha BETWEEN ?1 AND ?2 AND {donde} GROUP BY mes ORDER BY COUNT(*) DESC, mes"),
            rango.valores().into_iter().chain([clave]).collect(),
            |f| Ok((f.get(0)?, f.get(1)?)),
        )
    };
    let mitad = |mes: &str| Fecha::parse(mes).map_or(0.0, |f| (f.mes - 1) as f64);
    let extremo = |orden: &str| puestos(conn, &format!("WHERE fecha BETWEEN ?1 AND ?2 GROUP BY id ORDER BY inicio {orden} LIMIT 1"), rango.valores());
    let fechas = fechas_con_musica(conn, rango)?;
    let (Some(&primer_dia), Some(&ultimo_dia)) = (fechas.first(), fechas.last()) else { return Ok(Vec::new()) };
    let mut paradas: Vec<(f64, Value)> = Vec::new();
    // Cada parada con una canción distinta, si se puede: quien tuvo una obsesión la oiría en todas. La suya
    // y la del descubrimiento son las que son; las demás eligen entre lo más escuchado.
    let mut usadas: Vec<String> = Vec::new();
    let nombre = |c: &Value| format!("{}|{}", c["title"].as_str().unwrap_or_default(), c["artist"].as_str().unwrap_or_default());
    let otra = |usadas: &mut Vec<String>, lista: Vec<Puesto>| -> Option<Value> {
        let lista: Vec<Value> = lista.iter().map(cancion_json).collect();
        let elegida = lista.iter().find(|c| !usadas.contains(&nombre(c))).or(lista.first()).cloned()?;
        usadas.push(nombre(&elegida));
        Some(elegida)
    };

    let obsesion = obsesion(conn, rango)?;
    if let Some(fecha) = obsesion["record"]["fecha"].as_str().and_then(Fecha::parse) {
        let mut parada = obsesion.clone();
        parada["tipo"] = json!("obsesion");
        parada["cancion"] = obsesion.clone();
        usadas.push(nombre(&obsesion));
        parada["fechaTexto"] = json!(tiempo::fecha_media(fecha));
        paradas.push((en_el_rio(fecha), parada));
    }

    let descubrimiento = descubrimiento(conn, rango)?;
    if let Some(fecha) = descubrimiento["primera"].as_str().and_then(Fecha::parse) {
        let mut parada = descubrimiento.clone();
        parada["que"] = descubrimiento["tipo"].clone();
        parada["tipo"] = json!("descubrimiento");
        parada["fechaTexto"] = json!(tiempo::fecha_media(fecha));
        let suya = if descubrimiento["tipo"] == "artista" {
            let filtro = Filtro { artista: fusion::artista_normal(descubrimiento["artist"].as_str().unwrap_or_default()), ..Filtro::default() };
            top_obras(conn, rango, &filtro, 1)?.first().map(cancion_json)
        } else {
            Some(descubrimiento)
        };
        usadas.extend(suya.iter().map(&nombre));
        parada["cancion"] = json!(suya);
        paradas.push((en_el_rio(fecha), parada));
    }

    // El mes que se desbordó, con su canción y su día.
    let por_mes: Vec<(String, i64)> = filas(
        conn,
        "SELECT substr(fecha, 1, 7), SUM(segundos) FROM dias WHERE fecha BETWEEN ?1 AND ?2 GROUP BY 1 ORDER BY 2 DESC",
        rango.valores(),
        |f| Ok((f.get(0)?, f.get(1)?)),
    )?;
    if let Some((mes, segundos)) = por_mes.first().filter(|_| por_mes.len() > 1) {
        let f = Fecha::parse(mes).unwrap_or(rango.desde);
        let del_mes = Rango::mes(f.anio, f.mes);
        let dia: (String, i64) = conn
            .query_row("SELECT fecha, segundos FROM dias WHERE fecha BETWEEN ?1 AND ?2 ORDER BY segundos DESC LIMIT 1", [del_mes.desde.iso(), del_mes.hasta.iso()], |f| {
                Ok((f.get(0)?, f.get(1)?))
            })
            .map_err(sql)?;
        paradas.push((mitad(mes), json!({
            "tipo": "mes", "clave": mes, "nombre": tiempo::mes_solo(f.mes), "minutos": segundos / 60,
            "texto": i18n::tf("minutos en un mes. El día {0}, {1} de música.", &[&Fecha::parse(&dia.0).map_or(1, |f| f.dia).to_string(), &tiempo::duracion_texto(dia.1)]),
            "fecha": dia.0, "cancion": otra(&mut usadas, top_obras(conn, del_mes, &sin, 8)?),
        })));
    }

    let artistas = top_artistas(conn, rango, 5)?;
    if let Some(primero) = artistas.first() {
        let suyos = meses_de("artista_n = ?3", texto(primero.artista_n.clone()))?;
        let dias: i64 = conn
            .query_row("SELECT COUNT(DISTINCT fecha) FROM escuchas WHERE artista_n = ?1 AND fecha BETWEEN ?2 AND ?3", params![primero.artista_n, rango.desde.iso(), rango.hasta.iso()], |f| f.get(0))
            .map_err(sql)?;
        let filtro = Filtro { artista: primero.artista_n.clone(), ..Filtro::default() };
        paradas.push((suyos.first().map_or(6.0, |m| mitad(&m.0)), json!({
            "tipo": "artista", "artist": primero.artista, "thumb": primero.thumb, "escuchas": primero.escuchas, "dias": dias,
            "horasTexto": tiempo::duracion_texto(primero.segundos),
            "otros": artistas.iter().skip(1).map(|p| json!({ "artist": p.artista, "thumb": p.thumb, "escuchas": p.escuchas })).collect::<Vec<_>>(),
            "cancion": otra(&mut usadas, top_obras(conn, rango, &filtro, 8)?),
        })));
    }

    let (franjas, reloj) = horario(conn, rango)?;
    let hora = reloj.iter().enumerate().max_by_key(|h| h.1).filter(|h| *h.1 > 0).map(|h| h.0);
    if let Some(hora) = hora {
        let suyos = meses_de("precision <= 1 AND hora = ?3", Sql::Integer(hora as i64))?;
        let suya = puestos(
            conn,
            "WHERE fecha BETWEEN ?1 AND ?2 AND precision <= 1 AND hora = ?3 GROUP BY obra_id ORDER BY COUNT(*) DESC LIMIT 8",
            rango.valores().into_iter().chain([Sql::Integer(hora as i64)]).collect(),
        )?;
        paradas.push((suyos.first().map_or(8.0, |m| mitad(&m.0)), json!({
            "tipo": "horario", "hora": hora, "reloj": reloj, "etiqueta": franjas["etiqueta"], "cancion": otra(&mut usadas, suya),
        })));
    }

    if let Some(&(largo, desde, hasta)) = rachas(&fechas).iter().max_by_key(|r| r.0).filter(|r| r.0 >= 3) {
        paradas.push((en_el_rio(Fecha::de_dias((desde.dias() + hasta.dias()) / 2)), json!({
            "tipo": "racha", "dias": largo, "texto": i18n::tf("Del {0} al {1}", &[&tiempo::fecha_media(desde), &tiempo::fecha_media(hasta)]),
            "artista": rachas_json(conn, rango, hoy)?["artista"],
            "cancion": otra(&mut usadas, top_obras(conn, Rango { desde, hasta }, &sin, 8)?),
        })));
    }

    // En orden, y sin dos paradas en el mismo sitio: la cámara tiene que moverse.
    paradas.sort_by(|a, b| a.0.total_cmp(&b.0));
    let mut lista = Vec::new();
    let primera = extremo("ASC")?;
    lista.push((en_el_rio(primer_dia), json!({
        "tipo": "portada", "anio": anio, "canciones": t.canciones, "artistas": t.artistas,
        "texto": if rango.hasta > hoy { i18n::tf("Hasta el {0}", &[&tiempo::fecha_media(hoy)]) } else { i18n::t("El año completo") },
        "fechaTexto": tiempo::fecha_media(primer_dia), "cancion": primera.first().map(cancion_json),
    })));
    lista.append(&mut paradas);
    let fin = en_el_rio(ultimo_dia);
    lista.push((fin, json!({ "tipo": "mapa", "idiomas": idiomas(conn, rango)?, "dispositivos": dispositivos(conn, rango)? })));
    lista.push((fin, json!({ "tipo": "canciones", "lista": top.iter().take(5).map(cancion_json).collect::<Vec<_>>(), "cancion": top.first().map(cancion_json) })));
    // Solo se compara con un año que esté entero: si la historia empezó a mitad, el salto no dice nada.
    let previo = Rango::anio(anio - 1);
    let anterior = if primera_fecha(conn)?.is_some_and(|f| f.dias() <= previo.desde.dias() + 31) { totales(conn, previo, &sin)? } else { Totales::default() };
    lista.push((fin, json!({
        "tipo": "cierre", "minutos": t.segundos / 60, "escuchas": t.escuchas, "dias": t.dias, "canciones": t.canciones, "artistas": t.artistas,
        "comparacion": if anterior.segundos > 0 {
            let cambio = (t.segundos - anterior.segundos) as f64 / anterior.segundos as f64 * 100.0;
            {
                let args = [&format!("{:.0}", cambio.abs()) as &str, &(anio - 1).to_string()];
                if cambio >= 0.0 { i18n::tf("Un {0} % más que en {1}", &args) } else { i18n::tf("Un {0} % menos que en {1}", &args) }
            }
        } else { String::new() },
        "ultima": extremo("DESC")?.first().map(cancion_json),
    })));
    let n = lista.len();
    let mut antes = f64::MIN;
    Ok(lista
        .into_iter()
        .enumerate()
        .map(|(i, (mes, mut parada))| {
            // Hueco mínimo entre dos, dejando sitio a las que faltan hasta diciembre.
            let tope = 11.4 - 0.3 * (n - 1 - i) as f64;
            let sitio = mes.max(antes + 0.3).min(tope.max(antes));
            antes = sitio;
            parada["mes"] = json!(sitio);
            parada
        })
        .collect())
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::historia::{demo, almacen::Almacen};

    fn demostracion(nombre: &str) -> (std::path::PathBuf, Almacen) {
        let dir = std::env::temp_dir().join(format!("musicplayer-memoria-{nombre}-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        let mut almacen = Almacen::abrir(&dir).unwrap();
        demo::generar(&mut almacen).unwrap();
        (dir, almacen)
    }

    #[test]
    fn ficha_de_cancion_y_artista() {
        let (dir, almacen) = demostracion("ficha");
        let conn = &almacen.conn;
        let f = ficha(conn, "song", "", "Kenshi Yonezu", "Lemon", demo::HOY).unwrap();
        assert_eq!(f["title"], "Lemon");
        let dias: i64 = f["calendario"].as_array().unwrap().iter().map(|d| d[1].as_i64().unwrap()).sum();
        assert!(dias > 0 && dias <= f["escuchas"].as_i64().unwrap());
        let meses: i64 = f["meses"].as_array().unwrap().iter().map(|m| m["escuchas"].as_i64().unwrap()).sum();
        assert_eq!(meses, f["escuchas"].as_i64().unwrap());
        // Vetusta Morla llega en junio: su ficha empieza ahí.
        let a = ficha(conn, "artist", "", "Vetusta Morla", "", demo::HOY).unwrap();
        assert!(a["primera"].as_str().unwrap() >= "2026-06-05");
        assert_eq!(a["topCanciones"].as_array().unwrap().len(), 5);
        assert!(a["estreno"]["title"].is_string());
        assert_eq!(ficha(conn, "song", "", "Nadie", "Nada", demo::HOY).unwrap()["escuchas"], 0);
        let _ = std::fs::remove_dir_all(dir);
    }

    #[test]
    fn carrera_acumulada() {
        let (dir, almacen) = demostracion("carrera");
        let c = carrera(&almacen.conn, 2026, demo::HOY).unwrap();
        let pasos = c["pasos"].as_array().unwrap().len();
        assert_eq!(pasos, 49);
        let artistas = c["artistas"].as_array().unwrap();
        assert!(artistas.len() >= PUESTOS_CARRERA && artistas.len() <= MAX_CARRERA);
        for a in artistas {
            let v: Vec<i64> = a["acumulado"].as_array().unwrap().iter().map(|n| n.as_i64().unwrap()).collect();
            assert!(v.len() == pasos && v.windows(2).all(|p| p[0] <= p[1]));
        }
        // El último valor es el total del año.
        let total: i64 = almacen.conn.query_row("SELECT COUNT(*) FROM escuchas WHERE artista_n = ?1 AND fecha >= '2026-01-01'", [fusion::artista_normal(artistas[0]["artist"].as_str().unwrap())], |f| f.get(0)).unwrap();
        assert_eq!(artistas[0]["acumulado"][pasos - 1], total);
        let _ = std::fs::remove_dir_all(dir);
    }

    #[test]
    fn sellos_ganados_y_siguientes() {
        let (dir, almacen) = demostracion("sellos");
        let s = sellos(&almacen.conn, demo::HOY).unwrap();
        let ganados = s["ganados"].as_array().unwrap();
        let tiene = |familia: &str, cifra: &str| ganados.iter().any(|g| g["familia"] == familia && g["cifra"] == cifra);
        assert!(tiene("escuchas", "5000") && !tiene("escuchas", "10\u{a0}000"));
        assert!(tiene("horas", "250 h") && tiene("anos", "1 año") && tiene("cancion", "100"));
        // Del más reciente al más antiguo, y ninguno en el futuro.
        assert!(ganados.windows(2).all(|p| p[0]["fecha"].as_str() >= p[1]["fecha"].as_str()));
        assert!(ganados[0]["fecha"].as_str().unwrap() <= demo::HOY.iso().as_str());
        for siguiente in s["siguientes"].as_array().unwrap() {
            assert!((0.0..=1.0).contains(&siguiente["progreso"].as_f64().unwrap()));
            assert!(siguiente["falta"].as_str().unwrap().starts_with("Falta"));
        }
        let _ = std::fs::remove_dir_all(dir);
    }

    #[test]
    fn portada_mezclas_y_comparar() {
        let (dir, almacen) = demostracion("portada");
        let conn = &almacen.conn;
        let p = portada(conn, demo::HOY).unwrap();
        assert_eq!(p["semana"].as_array().unwrap().len(), 7);
        assert_eq!(p["semana"][6]["fecha"], demo::HOY.iso());
        let mezclas = mezclas(conn, demo::HOY, 21).unwrap();
        let mezclas = mezclas["lista"].as_array().unwrap();
        assert!(mezclas.iter().any(|m| m["id"] == "verano") && mezclas.iter().all(|m| m["pistas"].as_array().unwrap().len() >= MINIMO_MEZCLA));
        // Un periodo consigo mismo es idéntico; con otro, no.
        let igual = comparar(conn, "2026-03", "2026-03", demo::HOY).unwrap();
        assert!((igual["parecido"].as_f64().unwrap() - 1.0).abs() < 1e-9 && igual["suben"].as_array().unwrap().is_empty());
        let otro = comparar(conn, "2026-03", "2026-11", demo::HOY).unwrap();
        assert!(otro["parecido"].as_f64().unwrap() < 0.95);
        assert!(otro["suben"].as_array().unwrap().iter().any(|a| a["artist"] == "Eve"));
        assert!(comparar(conn, "2025", "2026", demo::HOY).unwrap()["b"]["totales"]["escuchas"].as_i64().unwrap() > 0);
        let _ = std::fs::remove_dir_all(dir);
    }

    #[test]
    fn de_entonces_a_hoy_va_en_orden_y_no_repite() {
        let (dir, almacen) = demostracion("viaje");
        // La demostración no trae vídeos, y sin ellos no hay viaje.
        assert!(viaje(&almacen.conn, 7).unwrap().is_empty());
        almacen.conn.execute("UPDATE escuchas SET video_id = 'v' || obra_id", []).unwrap();
        let pistas = viaje(&almacen.conn, 7).unwrap();
        assert!((30..=80).contains(&pistas.len()), "{}", pistas.len());
        let secciones: Vec<&str> = pistas.iter().map(|p| p["seccion"].as_str().unwrap()).collect();
        assert!(secciones.is_sorted() && secciones[0] < *secciones.last().unwrap());
        assert_eq!(*secciones.last().unwrap(), demo::HOY.clave_mes());
        let ids: HashSet<&str> = pistas.iter().map(|p| p["videoId"].as_str().unwrap()).collect();
        assert!(ids.len() == pistas.len() && !ids.contains(""));
        // Distinta cada vez, y con sus artistas.
        assert_ne!(viaje(&almacen.conn, 99).unwrap(), pistas);
        let artistas = artistas(&almacen.conn).unwrap();
        let artistas = artistas["lista"].as_array().unwrap();
        assert!(artistas.len() > 5 && artistas.iter().all(|a| a["pistas"].as_array().unwrap().len() <= 15));
        let _ = std::fs::remove_dir_all(dir);
    }

    #[test]
    fn con_poca_historia_el_viaje_va_por_semanas() {
        let (dir, almacen) = demostracion("viaje-semanas");
        let conn = &almacen.conn;
        conn.execute("UPDATE escuchas SET video_id = 'v' || obra_id", []).unwrap();
        // Un mes y medio: dos meses naturales no bastan, seis semanas sí.
        conn.execute("DELETE FROM escuchas WHERE fecha < '2026-11-02' OR fecha > '2026-12-04'", []).unwrap();
        let pistas = viaje(conn, 5).unwrap();
        let semanas: HashSet<&str> = pistas.iter().map(|p| p["seccion"].as_str().unwrap()).collect();
        assert!(pistas.len() >= VIAJE_MINIMO && semanas.len() >= EPOCAS_MINIMO, "{semanas:?}");
        assert!(semanas.iter().all(|s| Fecha::parse(s).unwrap().dia_semana() == 0), "{semanas:?}");
        // Con unas pocas canciones, no sale.
        conn.execute("DELETE FROM escuchas WHERE obra_id NOT IN (SELECT DISTINCT obra_id FROM escuchas LIMIT 5)", []).unwrap();
        assert!(viaje(conn, 5).unwrap().is_empty());
        let _ = std::fs::remove_dir_all(dir);
    }

    #[test]
    fn recuerdos_para_el_dj() {
        let (dir, almacen) = demostracion("recuerdos");
        let conn = &almacen.conn;
        conn.execute("UPDATE escuchas SET video_id = 'v' || obra_id", []).unwrap();
        let suyas = del_artista(conn, "yoasobi", demo::HOY).unwrap();
        assert!(suyas.len() > 2 && suyas.iter().all(|r| fusion::artista_normal(&r.pista.artist) == fusion::artista_normal("YOASOBI")));
        // El mes es el que más sonó, y sin escuchas recientes ya cuenta como olvidada.
        let mas: String = conn
            .query_row("SELECT mes FROM escuchas WHERE video_id = ?1 GROUP BY mes ORDER BY COUNT(*) DESC, mes DESC LIMIT 1", [&suyas[0].pista.video_id], |f| f.get(0))
            .unwrap();
        assert_eq!(suyas[0].mes, mas);
        let dentro_de_un_ano = demo::HOY.sumar_dias(365);
        let olvidadas = olvidadas(conn, dentro_de_un_ano).unwrap();
        assert!(!olvidadas.is_empty() && olvidadas.iter().all(|r| r.meses >= 4 && !r.pista.video_id.is_empty()));
        let _ = std::fs::remove_dir_all(dir);
    }

    #[test]
    fn el_viaje_reparte_por_epocas() {
        let caso = |epocas: usize, obras: i64| -> Vec<(String, i64, i64)> {
            (0..epocas).flat_map(|e| (0..obras).map(move |o| (format!("{e:03}"), e as i64 * 1000 + o, 1 + o % 7))).collect()
        };
        assert!(reparte_viaje(&caso(2, 50), 1).is_empty());
        let largo = reparte_viaje(&caso(100, 30), 1);
        let epocas: HashSet<&str> = largo.iter().map(|(e, _)| e.as_str()).collect();
        assert!(epocas.len() == EPOCAS && epocas.contains("000") && epocas.contains("099"));
        assert!((50..=70).contains(&largo.len()));
        // Lo que más sonó sale mucho más a menudo.
        let sonaron = [("a".to_owned(), 1, 40), ("a".to_owned(), 2, 1), ("b".to_owned(), 3, 1), ("c".to_owned(), 4, 1)];
        let mut desigual: Vec<_> = sonaron.to_vec();
        desigual.extend((10..200).map(|o| ("d".to_owned(), o, 1)));
        let veces = |obra| (1..200u64).filter(|s| reparte_viaje(&desigual, s * 7919).iter().any(|(_, o)| *o == obra)).count();
        assert!(veces(1) > 150, "{}", veces(1));
        // Una obra de dos épocas sale solo en una.
        let repetida: Vec<_> = ["a", "b", "c"].iter().map(|e| ((*e).to_owned(), 1, 5)).collect();
        assert_eq!(reparte_viaje(&repetida, 3).len(), 1);
    }

    #[test]
    fn la_travesia_siempre_avanza() {
        let (dir, almacen) = demostracion("travesia");
        let ano = tu_ano(&almacen.conn, 2026, demo::HOY, None).unwrap();
        let paradas = ano["paradas"].as_array().unwrap();
        let tipos: Vec<&str> = paradas.iter().map(|p| p["tipo"].as_str().unwrap()).collect();
        assert_eq!((tipos.first(), tipos.last()), (Some(&"portada"), Some(&"cierre")));
        for tipo in ["mes", "obsesion", "descubrimiento", "artista", "horario", "racha", "canciones"] {
            assert!(tipos.contains(&tipo), "falta {tipo}");
        }
        let sitios: Vec<f64> = paradas.iter().map(|p| p["mes"].as_f64().unwrap()).collect();
        assert!(sitios.windows(2).all(|p| p[1] > p[0]) && sitios.iter().all(|s| (0.0..=11.5).contains(s)));
        assert_eq!(ano["cauce"].as_array().unwrap().len(), 12);
        // La obsesión no se come la música de todas las paradas.
        let canciones: Vec<&str> = paradas.iter().filter(|p| !["portada", "canciones", "cierre", "mapa"].contains(&p["tipo"].as_str().unwrap())).map(|p| p["cancion"]["title"].as_str().unwrap()).collect();
        assert_eq!(canciones.iter().collect::<HashSet<_>>().len(), canciones.len(), "{canciones:?}");
        let _ = std::fs::remove_dir_all(dir);
    }
}
