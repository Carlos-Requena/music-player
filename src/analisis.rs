//! Lo que se sabe de cada canción por haberla escuchado entera una vez, a toda velocidad: su forma, dónde
//! empieza y acaba el sonido de verdad y cómo son su entrada y su final (ADR-45).
//!
//! Lo hace un proceso aparte con prioridad baja (ffmpeg o, si no está, el propio mpv), que saca el audio en
//! mono a 8 kHz; aquí solo se mide su nivel. Un hilo, de una en una y nunca mientras arranca una pista. El
//! resultado, unos cientos de bytes, se queda para siempre en `<caché>/musicplayer/analisis.sqlite`. Solo se
//! analiza lo que ya está en el equipo (`archivo_de`): bajarlo es cosa de `oidas`.

use std::{
    collections::VecDeque,
    io::Read,
    path::PathBuf,
    process::Stdio,
    sync::{
        atomic::{AtomicU64, Ordering},
        Arc, Mutex, OnceLock,
    },
    thread,
    time::{Duration, Instant},
};

use rusqlite::{params, Connection, OptionalExtension};

/// Cambia si cambia lo que se guarda o cómo se mide: lo anterior se vuelve a hacer.
const VERSION: u8 = 1;
/// Tramos de la forma de la canción (los de `Horizonte.qml`).
pub const TRAMOS: usize = 240;
/// Segundos de la entrada y del final que se guardan al detalle, y lo que dura cada medida.
const BORDE: f64 = 12.0;
const PASO: f64 = 0.1;
const HERCIOS: usize = 8000;
/// Muestras de cada medida.
const VENTANA: usize = (HERCIOS as f64 * PASO) as usize;
/// Una canción más larga no se analiza: es una mezcla o un audiolibro.
const DURACION_MAX: f64 = 3.0 * 3600.0;
/// Lo que se espera tras empezar una pista, para no quitarle nada.
const RESPIRO: Duration = Duration::from_secs(3);
/// Analizadas que se tienen a mano: la que suena, las de al lado y poco más.
const A_MANO: usize = 6;

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Analisis {
    /// Segundos de audio.
    pub duracion: f64,
    /// Dónde empieza y acaba lo que se oye.
    pub inicio: f64,
    pub fin: f64,
    /// Nivel (dB) de cada tramo de la canción entera.
    pub niveles: Vec<f64>,
    /// Nivel cada `PASO` desde `inicio`, y hasta `fin`: `BORDE` segundos como mucho.
    pub entrada: Vec<f64>,
    pub final_: Vec<f64>,
}

/// Un nivel en un byte: de −80 dB a +5, a tercios de dB.
fn a_byte(db: f64) -> u8 {
    ((db + 80.0) * 3.0).round().clamp(0.0, 255.0) as u8
}

fn de_byte(byte: u8) -> f64 {
    f64::from(byte) / 3.0 - 80.0
}

/// El valor por debajo del que queda la parte `parte` (0–1).
fn percentil(valores: &[f64], parte: f64) -> f64 {
    let mut orden = valores.to_vec();
    orden.sort_by(f64::total_cmp);
    orden.get(((orden.len().saturating_sub(1)) as f64 * parte).round() as usize).copied().unwrap_or(-80.0)
}

impl Analisis {
    /// A partir del nivel (dB) de cada `PASO` de la canción. `None` si no suena nada.
    fn de_medidas(medidas: &[f64]) -> Option<Self> {
        let fuerte = percentil(medidas, 0.9);
        // Lo que no se oye al lado de lo demás es silencio; nunca lo que está por encima de −40 dB.
        let umbral = (fuerte - 45.0).clamp(-60.0, -40.0);
        // Dos seguidas: un chasquido suelto no es la canción.
        let suena = |i: usize| medidas[i] > umbral && (i + 1 < medidas.len() && medidas[i + 1] > umbral || i > 0 && medidas[i - 1] > umbral);
        let primera = (0..medidas.len()).find(|&i| suena(i))?;
        let ultima = (0..medidas.len()).rev().find(|&i| suena(i))?;
        let borde = (BORDE / PASO) as usize;
        let cuerpo = &medidas[primera..=ultima];
        let tramo = |i: usize| {
            let (de, a) = (i * medidas.len() / TRAMOS, ((i + 1) * medidas.len() / TRAMOS).max(i * medidas.len() / TRAMOS + 1));
            let trozo = &medidas[de.min(medidas.len() - 1)..a.min(medidas.len())];
            let potencia = trozo.iter().map(|db| 10f64.powf(db / 10.0)).sum::<f64>() / trozo.len().max(1) as f64;
            (10.0 * potencia.log10()).max(-80.0)
        };
        Some(Self {
            duracion: medidas.len() as f64 * PASO,
            inicio: primera as f64 * PASO,
            fin: (ultima + 1) as f64 * PASO,
            niveles: (0..TRAMOS).map(tramo).collect(),
            entrada: cuerpo[..cuerpo.len().min(borde)].to_vec(),
            final_: cuerpo[cuerpo.len().saturating_sub(borde)..].to_vec(),
        })
    }

    fn a_bytes(&self) -> Vec<u8> {
        let mut out = vec![VERSION];
        for segundos in [self.duracion, self.inicio, self.fin] {
            out.extend(((segundos * 100.0).round() as u32).to_le_bytes());
        }
        for lista in [&self.niveles, &self.entrada, &self.final_] {
            out.extend((lista.len() as u16).to_le_bytes());
            out.extend(lista.iter().map(|db| a_byte(*db)));
        }
        out
    }

    fn de_bytes(datos: &[u8]) -> Option<Self> {
        let (&version, mut resto) = datos.split_first()?;
        if version != VERSION {
            return None;
        }
        let mut toma = |n: usize| {
            let (trozo, queda) = resto.split_at_checked(n)?;
            resto = queda;
            Some(trozo)
        };
        let mut segundos = || Some(f64::from(u32::from_le_bytes(toma(4)?.try_into().ok()?)) / 100.0);
        let (duracion, inicio, fin) = (segundos()?, segundos()?, segundos()?);
        let mut lista = || {
            let largo = u16::from_le_bytes(toma(2)?.try_into().ok()?);
            Some(toma(usize::from(largo))?.iter().map(|byte| de_byte(*byte)).collect::<Vec<f64>>())
        };
        let leido = Self { duracion, inicio, fin, niveles: lista()?, entrada: lista()?, final_: lista()? };
        (leido.niveles.len() == TRAMOS && inicio <= fin).then_some(leido)
    }

    /// La silueta: `TRAMOS` alturas de 0 a 100. Se estira a lo que varía cada canción, con un mínimo para
    /// que una muy comprimida no exagere sus migajas y un máximo para que una tranquila no sea una raya.
    pub fn forma(&self) -> Vec<u8> {
        let oidos: Vec<f64> = self.niveles.iter().copied().filter(|db| *db > -60.0).collect();
        let (alto, bajo) = (percentil(&oidos, 0.98), percentil(&oidos, 0.05));
        let margen = (alto - bajo).clamp(9.0, 30.0);
        self.niveles.iter().map(|db| ((1.0 - (alto - db) / margen).clamp(0.04, 1.0) * 100.0).round() as u8).collect()
    }

    /// Segundos que tarda en caer al final: los que pasan desde que deja de estar fuerte hasta `fin`.
    fn caida(&self) -> f64 {
        let suave = suaviza(&self.final_);
        suave.len().saturating_sub(ultima_fuerte(&suave) + 1) as f64 * PASO
    }

    /// Segundos que tarda en llegar a estar fuerte desde `inicio`.
    fn subida(&self) -> f64 {
        let mut suave = suaviza(&self.entrada);
        suave.reverse();
        suave.len().saturating_sub(ultima_fuerte(&suave) + 1) as f64 * PASO
    }
}

/// Lo más fuerte de cada medio segundo: un hueco entre dos golpes no es una caída.
fn suaviza(medidas: &[f64]) -> Vec<f64> {
    (0..medidas.len())
        .map(|i| {
            let trozo = &medidas[i.saturating_sub(2)..(i + 3).min(medidas.len())];
            trozo.iter().copied().fold(-80.0, f64::max)
        })
        .collect()
}

/// La última medida a menos de 6 dB de lo más fuerte: ahí ya suena a la mitad.
fn ultima_fuerte(medidas: &[f64]) -> usize {
    let tope = medidas.iter().copied().fold(-80.0, f64::max);
    medidas.iter().rposition(|db| *db > tope - 6.0).unwrap_or(0)
}

/// Cómo se pasa de una canción a otra.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Cruce {
    /// Segundo de la que sale en que empieza.
    pub empieza: f64,
    pub dura: f64,
    /// Segundo de la que entra por el que se empieza.
    pub desde: f64,
}

/// Lo que dura el fundido «según la canción» si no se sabe cómo son.
pub const SIN_SABER: f64 = 6.0;
/// Por debajo de esto, el final es seco.
const SECO: f64 = 0.7;
const CRUCE_MAX: f64 = 10.0;

/// Cuándo y cuánto fundir la que acaba (de `duracion` segundos) con la siguiente. Los silencios de los
/// extremos no cuentan. Un final seco se deja oír entero y la otra entra pegada; uno que se apaga se solapa
/// mientras cae, y algo más si la otra entra suave.
pub fn cruce(sale: Option<&Analisis>, entra: Option<&Analisis>, duracion: f64) -> Cruce {
    // Lo analizado puede ser de otra edición, unas décimas más larga.
    let fin = sale.map_or(duracion, |a| a.fin.min(duracion));
    let inicio = entra.map_or(0.0, |a| a.inicio);
    let tope = CRUCE_MAX.min(duracion / 3.0);
    let (Some(sale), Some(entra)) = (sale, entra) else {
        let dura = SIN_SABER.min(tope);
        return Cruce { empieza: fin - dura, dura, desde: inicio };
    };
    let caida = sale.caida();
    if caida < SECO {
        // La que entra sube en su propio silencio, si lo tiene, y llega entera a su primer sonido.
        let dura = inicio.clamp(0.1, 0.5);
        return Cruce { empieza: fin, dura, desde: (inicio - dura).max(0.0) };
    }
    let dura = (caida + entra.subida().min(6.0) * 0.5).clamp(1.0, tope.max(1.0));
    Cruce { empieza: (fin - dura).max(0.0), dura, desde: inicio }
}

// ---------------------------------------------------------------------------------------------
// Guardar y pedir

#[derive(Default)]
struct Estado {
    /// Por analizar, y si se puede dejar escrito.
    espera: VecDeque<(String, bool)>,
    trabajando: bool,
    /// Las últimas, con su `videoId`.
    a_mano: Vec<(String, Arc<Analisis>)>,
    /// Las que no se han podido analizar en esta sesión.
    fallidas: Vec<String>,
}

static ESTADO: Mutex<Estado> =
    Mutex::new(Estado { espera: VecDeque::new(), trabajando: false, a_mano: Vec::new(), fallidas: Vec::new() });
/// A quién se avisa cuando hay un análisis (`Player`).
static AVISA: OnceLock<Box<dyn Fn(String) + Send + Sync>> = OnceLock::new();
/// Cuándo empezó a cargarse la última pista (ms desde `reloj`).
static ARRANQUE: AtomicU64 = AtomicU64::new(0);

fn reloj() -> u64 {
    static INICIO: OnceLock<Instant> = OnceLock::new();
    // Nunca 0, que es «ninguna».
    INICIO.get_or_init(Instant::now).elapsed().as_millis() as u64 + 1
}

pub fn avisa_a(aviso: impl Fn(String) + Send + Sync + 'static) {
    let _ = AVISA.set(Box::new(aviso));
}

/// Empieza a cargarse una pista: lo que se esté analizando se deja para después.
pub fn arranca_pista() {
    ARRANQUE.store(reloj(), Ordering::Relaxed);
}

/// El análisis de `video_id`, si ya está a mano (`pide`). No toca el disco.
pub fn de(video_id: &str) -> Option<Arc<Analisis>> {
    ESTADO.lock().ok()?.a_mano.iter().find(|(id, _)| id == video_id).map(|(_, a)| a.clone())
}

/// Pide el análisis de `video_id`: el guardado o, si su audio está en el equipo, uno nuevo. Llega por
/// `avisa_a`; si no se puede, no pasa nada. En incógnito no se escribe: diría qué ha sonado.
pub fn pide(video_id: &str) {
    if !crate::descargas::valido(video_id) {
        return;
    }
    let escribe = !crate::historia::privada();
    let Ok(mut estado) = ESTADO.lock() else { return };
    if estado.a_mano.iter().any(|(id, _)| id == video_id) || estado.espera.iter().any(|(id, _)| id == video_id) {
        return;
    }
    estado.espera.push_back((video_id.to_owned(), escribe));
    if !std::mem::replace(&mut estado.trabajando, true) {
        thread::spawn(trabaja);
    }
}

fn trabaja() {
    let base = abre().map_err(|error| eprintln!("análisis: {error}")).ok();
    loop {
        let Ok(mut estado) = ESTADO.lock() else { return };
        let Some((id, escribe)) = estado.espera.pop_front() else {
            estado.trabajando = false;
            return;
        };
        let fallida = estado.fallidas.contains(&id);
        drop(estado);
        let guardado = base.as_ref().and_then(|base| lee(base, &id));
        let nuevo = guardado.is_none();
        let hecho = guardado.or_else(|| if fallida { None } else { analiza(&id) });
        let Some(analisis) = hecho else { continue };
        if let Some(base) = base.as_ref().filter(|_| nuevo && escribe) {
            let datos = analisis.a_bytes();
            if let Err(error) = base.execute("INSERT OR REPLACE INTO analisis (id, datos) VALUES (?1, ?2)", params![id, datos]) {
                eprintln!("análisis: guardar {id}: {error}");
            }
        }
        if let Ok(mut estado) = ESTADO.lock() {
            estado.a_mano.push((id.clone(), Arc::new(analisis)));
            if estado.a_mano.len() > A_MANO {
                estado.a_mano.remove(0);
            }
        }
        if let Some(avisa) = AVISA.get() {
            avisa(id);
        }
    }
}

fn abre() -> Result<Connection, String> {
    let dir = dirs::cache_dir().ok_or("no hay carpeta de caché")?.join("musicplayer");
    std::fs::create_dir_all(&dir).map_err(|e| e.to_string())?;
    let ruta = dir.join("analisis.sqlite");
    let prepara = || -> rusqlite::Result<Connection> {
        let base = Connection::open(&ruta)?;
        base.execute_batch("PRAGMA synchronous = NORMAL; PRAGMA cache_size = -200; CREATE TABLE IF NOT EXISTS analisis (id TEXT PRIMARY KEY, datos BLOB NOT NULL) WITHOUT ROWID;")?;
        Ok(base)
    };
    prepara().or_else(|error| {
        // Es caché: si está rota, se empieza otra.
        eprintln!("análisis: {error}; se rehace");
        let _ = std::fs::remove_file(&ruta);
        prepara().map_err(|e| e.to_string())
    })
}

fn lee(base: &Connection, id: &str) -> Option<Analisis> {
    let datos: Option<Vec<u8>> = base.query_row("SELECT datos FROM analisis WHERE id = ?1", [id], |fila| fila.get(0)).optional().ok()?;
    Analisis::de_bytes(&datos?)
}

/// El audio de `video_id`, si está entero en el equipo.
fn archivo_de(video_id: &str) -> Option<String> {
    crate::descargas::archivo(video_id).or_else(|| crate::oidas::archivo(video_id).map(|(ruta, _)| ruta))
}

fn analiza(id: &str) -> Option<Analisis> {
    let ruta = archivo_de(id)?;
    for _ in 0..4 {
        // Primero, la pista que esté arrancando.
        loop {
            let espera = RESPIRO.as_millis() as u64;
            let hace = reloj().saturating_sub(ARRANQUE.load(Ordering::Relaxed));
            if ARRANQUE.load(Ordering::Relaxed) == 0 || hace >= espera {
                break;
            }
            thread::sleep(Duration::from_millis(espera - hace));
        }
        match mide(&ruta) {
            Ok(Some(medidas)) => {
                let analisis = Analisis::de_medidas(&medidas);
                if analisis.is_none() {
                    falla(id, "no suena nada");
                }
                return analisis;
            }
            // Ha empezado otra pista a mitad.
            Ok(None) => {}
            Err(error) => {
                falla(id, &error);
                return None;
            }
        }
    }
    None
}

fn falla(id: &str, error: &str) {
    eprintln!("análisis: {id}: {error}");
    if let Ok(mut estado) = ESTADO.lock() {
        estado.fallidas.push(id.to_owned());
    }
}

/// Un proceso con prioridad baja.
fn sin_prisa(programa: PathBuf) -> std::process::Command {
    #[cfg(unix)]
    {
        let mut orden = crate::audio::command("nice");
        orden.args(["-n", "15"]).arg(programa);
        orden
    }
    #[cfg(windows)]
    {
        use std::os::windows::process::CommandExt;
        const CREATE_NO_WINDOW: u32 = 0x0800_0000;
        const BELOW_NORMAL_PRIORITY_CLASS: u32 = 0x4000;
        let mut orden = crate::audio::command(programa);
        orden.creation_flags(CREATE_NO_WINDOW | BELOW_NORMAL_PRIORITY_CLASS);
        orden
    }
}

/// Nivel (dB) de cada `PASO` de un archivo. `None` si una pista ha empezado mientras tanto.
fn mide(ruta: &str) -> Result<Option<Vec<f64>>, String> {
    let empezo = ARRANQUE.load(Ordering::Relaxed);
    let camino = crate::audio::search_path();
    // mpv no sabe escribir en su salida en Windows: a un archivo.
    let temporal = std::env::temp_dir().join(format!("musicplayer-analisis-{}.pcm", std::process::id()));
    let mut a_archivo = false;
    let mut orden = if let Some(ffmpeg) = crate::audio::which("ffmpeg", &camino) {
        let mut orden = sin_prisa(ffmpeg);
        orden.args(["-v", "error", "-nostdin", "-i", ruta, "-vn", "-ac", "1", "-ar", &HERCIOS.to_string(), "-f", "s16le", "-"]);
        orden
    } else {
        let mpv = crate::audio::which("mpv", &camino).ok_or("no hay con qué analizar")?;
        a_archivo = cfg!(windows);
        let destino = if a_archivo { temporal.display().to_string() } else { "/dev/stdout".to_owned() };
        let mut orden = sin_prisa(mpv);
        orden.args(["--no-config", "--no-video", "--no-terminal", "--load-scripts=no", "--ytdl=no", "--ao=pcm", "--ao-pcm-waveheader=no"]);
        orden.args(["--audio-channels=mono", "--audio-format=s16", &format!("--audio-samplerate={HERCIOS}")]);
        orden.arg(format!("--ao-pcm-file={destino}")).arg("--").arg(ruta);
        orden
    };
    let mut proceso = orden
        .env("PATH", &camino)
        .stdin(Stdio::null())
        .stdout(if a_archivo { Stdio::null() } else { Stdio::piped() })
        .stderr(Stdio::null())
        .spawn()
        .map_err(|e| e.to_string())?;
    let interrumpe = || ARRANQUE.load(Ordering::Relaxed) != empezo;
    let mut medidor = Medidor::default();
    let mut seguido = true;
    if let Some(mut salida) = proceso.stdout.take() {
        let mut trozo = [0u8; 32 * 1024];
        loop {
            match salida.read(&mut trozo) {
                Ok(0) | Err(_) => break,
                Ok(leidos) => medidor.mete(&trozo[..leidos]),
            }
            if interrumpe() || medidor.medidas.len() as f64 * PASO > DURACION_MAX {
                seguido = false;
                break;
            }
        }
    }
    if !seguido {
        let _ = proceso.kill();
        let _ = proceso.wait();
        return if interrumpe() { Ok(None) } else { Err("demasiado larga".to_owned()) };
    }
    let estado = proceso.wait().map_err(|e| e.to_string())?;
    if a_archivo {
        let datos = std::fs::File::open(&temporal).and_then(|archivo| {
            let mut lector = std::io::BufReader::new(archivo);
            let mut trozo = [0u8; 32 * 1024];
            loop {
                match lector.read(&mut trozo)? {
                    0 => return Ok(()),
                    leidos => medidor.mete(&trozo[..leidos]),
                }
            }
        });
        let _ = std::fs::remove_file(&temporal);
        datos.map_err(|e| e.to_string())?;
    }
    if !estado.success() || medidor.medidas.len() < 10 {
        return Err(format!("no se puede leer el audio ({estado})"));
    }
    Ok(Some(medidor.medidas))
}

/// Va midiendo el nivel de lo que llega (muestras de 16 bits), sin guardarlo.
#[derive(Default)]
struct Medidor {
    medidas: Vec<f64>,
    suma: f64,
    cuantas: usize,
    /// Un byte suelto entre dos lecturas.
    suelto: Option<u8>,
}

impl Medidor {
    fn mete(&mut self, mut datos: &[u8]) {
        if let (Some(primero), Some((segundo, resto))) = (self.suelto, datos.split_first()) {
            self.suelto = None;
            self.muestra(i16::from_le_bytes([primero, *segundo]));
            datos = resto;
        }
        let pares = datos.chunks_exact(2);
        self.suelto = pares.remainder().first().copied().or(self.suelto);
        for par in pares {
            self.muestra(i16::from_le_bytes([par[0], par[1]]));
        }
    }

    fn muestra(&mut self, valor: i16) {
        let valor = f64::from(valor) / 32768.0;
        self.suma += valor * valor;
        self.cuantas += 1;
        if self.cuantas == VENTANA {
            self.medidas.push((10.0 * (self.suma / VENTANA as f64).log10()).max(-80.0));
            (self.suma, self.cuantas) = (0.0, 0);
        }
    }
}

/// `--probe analisis <archivo> [otro]`: lo que sale de analizar un archivo y cuánto tarda; con dos, además, su
/// cruce.
pub fn sonda(rutas: &[String]) {
    let mut hechos = Vec::new();
    for ruta in rutas {
        let inicio = Instant::now();
        match mide(ruta).map(|medidas| medidas.and_then(|m| Analisis::de_medidas(&m))) {
            Ok(Some(a)) => {
                println!(
                    "{ruta}: {:.0} ms, {} bytes · dura {:.1} s, suena de {:.1} a {:.1} · sube en {:.1} s, cae en {:.1} s",
                    inicio.elapsed().as_secs_f64() * 1000.0, a.a_bytes().len(), a.duracion, a.inicio, a.fin, a.subida(), a.caida()
                );
                let forma: String = a.forma().chunks(4).map(|c| b" .:-=+*#%@"[usize::from(c.iter().copied().max().unwrap_or(0)) * 9 / 100] as char).collect();
                println!("  [{forma}]");
                hechos.push(a);
            }
            Ok(None) => println!("{ruta}: no suena nada"),
            Err(error) => println!("{ruta}: {error}"),
        }
    }
    if let [sale, entra] = hechos.as_slice() {
        let c = cruce(Some(sale), Some(entra), sale.duracion);
        println!("cruce: empieza en {:.1} s, dura {:.1} s, la otra desde {:.1} s", c.empieza, c.dura, c.desde);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Tramos `(segundos, dB al empezar, dB al acabar)` como medidas.
    fn medidas(tramos: &[(f64, f64, f64)]) -> Vec<f64> {
        tramos
            .iter()
            .flat_map(|&(segundos, de, a)| {
                let n = (segundos / PASO).round() as usize;
                (0..n).map(move |i| de + (a - de) * i as f64 / n as f64)
            })
            .collect()
    }

    fn analisis(tramos: &[(f64, f64, f64)]) -> Analisis {
        Analisis::de_medidas(&medidas(tramos)).unwrap()
    }

    fn cerca(a: f64, b: f64, margen: f64) -> bool {
        (a - b).abs() <= margen
    }

    #[test]
    fn encuentra_donde_suena_y_como_acaba() {
        // Silencio 2 s, 60 s de tono, 8 s de bajada y silencio 3 s.
        let a = analisis(&[(2.0, -80.0, -80.0), (60.0, -12.0, -12.0), (8.0, -12.0, -52.0), (3.0, -80.0, -80.0)]);
        assert!(cerca(a.duracion, 73.0, 0.01) && cerca(a.inicio, 2.0, 0.11) && cerca(a.fin, 70.0, 0.2), "{a:?}");
        // Deja de estar fuerte a los 1,2 s de empezar a bajar (6 dB de 40).
        assert!(cerca(a.caida(), 6.6, 0.4), "{}", a.caida());
        assert!(a.subida() < 0.2);
        // Un chasquido en el silencio no es la canción, y un silencio entero no es nada.
        let mut con_ruido = medidas(&[(5.0, -80.0, -80.0), (30.0, -12.0, -12.0)]);
        con_ruido[10] = -20.0;
        assert!(cerca(Analisis::de_medidas(&con_ruido).unwrap().inicio, 5.0, 0.11));
        assert!(Analisis::de_medidas(&[-80.0; 100]).is_none() && Analisis::de_medidas(&[]).is_none());
    }

    #[test]
    fn se_guarda_en_poco_y_vuelve_igual() {
        let a = analisis(&[(1.0, -80.0, -80.0), (200.0, -30.0, -10.0), (2.0, -10.0, -40.0)]);
        let datos = a.a_bytes();
        assert!(datos.len() < 600, "{}", datos.len());
        let b = Analisis::de_bytes(&datos).unwrap();
        assert!(cerca(a.fin, b.fin, 0.01) && a.niveles.iter().zip(&b.niveles).all(|(x, y)| cerca(*x, *y, 0.2)));
        // De otra versión, cortado o vacío: no vale.
        let mut otra = datos.clone();
        otra[0] = VERSION + 1;
        assert!(Analisis::de_bytes(&otra).is_none() && Analisis::de_bytes(&datos[..50]).is_none() && Analisis::de_bytes(&[]).is_none());
    }

    #[test]
    fn la_forma_ni_es_un_bloque_ni_una_raya() {
        let recorrido = |a: &Analisis| {
            let forma = a.forma();
            (*forma.iter().min().unwrap(), *forma.iter().max().unwrap())
        };
        // Muy comprimida: 4 dB de diferencia se ven, sin parecer 40.
        let (bajo, alto) = recorrido(&analisis(&[(60.0, -10.0, -10.0), (60.0, -14.0, -14.0), (60.0, -10.0, -10.0)]));
        assert!(alto == 100 && (45..70).contains(&bajo), "{bajo}–{alto}");
        // Muy suave: llega igual de alto.
        let (bajo, alto) = recorrido(&analisis(&[(60.0, -50.0, -50.0), (60.0, -34.0, -34.0)]));
        assert!(alto == 100 && bajo < 30, "{bajo}–{alto}");
    }

    #[test]
    fn el_cruce_escucha_cada_final() {
        let seca = analisis(&[(180.0, -10.0, -10.0)]);
        let seca_con_silencios = analisis(&[(1.0, -80.0, -80.0), (180.0, -10.0, -10.0), (4.0, -80.0, -80.0)]);
        let se_apaga = analisis(&[(170.0, -10.0, -10.0), (10.0, -10.0, -55.0), (3.0, -80.0, -80.0)]);
        let suave = analisis(&[(6.0, -45.0, -12.0), (170.0, -10.0, -10.0)]);

        // Final seco: se oye entero, el silencio de detrás no cuenta y la otra entra pegada.
        let c = cruce(Some(&seca_con_silencios), Some(&seca), seca_con_silencios.duracion);
        assert!(cerca(c.empieza, 181.0, 0.11) && c.dura <= 0.5 && c.desde == 0.0, "{c:?}");
        // Si la otra trae silencio, sube en él y su primer sonido llega entero.
        let c = cruce(Some(&seca), Some(&seca_con_silencios), seca.duracion);
        assert!(cerca(c.desde + c.dura, 1.0, 0.11) && c.dura <= 0.5, "{c:?}");
        // La que se apaga se solapa mientras cae, hasta donde deja de oírse.
        let c = cruce(Some(&se_apaga), Some(&seca), se_apaga.duracion);
        assert!((6.0..=9.5).contains(&c.dura) && cerca(c.empieza + c.dura, 180.0, 0.4), "{c:?}");
        // Y más si la otra entra suave, sin pasar de diez segundos.
        let mas = cruce(Some(&se_apaga), Some(&suave), se_apaga.duracion);
        assert!(mas.dura > c.dura && mas.dura <= CRUCE_MAX, "{mas:?}");
        // Una canción corta no se va entera en el fundido.
        let corta = analisis(&[(5.0, -10.0, -10.0), (10.0, -10.0, -50.0)]);
        assert!(cruce(Some(&corta), Some(&suave), corta.duracion).dura <= 5.0);
    }

    #[test]
    fn sin_analisis_seis_segundos() {
        assert_eq!(cruce(None, None, 200.0), Cruce { empieza: 194.0, dura: 6.0, desde: 0.0 });
        // De la que se sabe, al menos se saltan sus silencios.
        let una = analisis(&[(2.0, -80.0, -80.0), (100.0, -10.0, -10.0), (5.0, -80.0, -80.0)]);
        let c = cruce(Some(&una), None, una.duracion);
        assert!(c.dura == 6.0 && cerca(c.empieza, 96.0, 0.11) && c.desde == 0.0, "{c:?}");
        let c = cruce(None, Some(&una), 200.0);
        assert!(c.dura == 6.0 && cerca(c.desde, 2.0, 0.11), "{c:?}");
    }

    #[test]
    fn mide_lo_que_llega_a_trozos() {
        let mut medidor = Medidor::default();
        // Un segundo a mitad de escala (−6 dB), en trozos impares.
        let datos: Vec<u8> = std::iter::repeat_n(16384i16.to_le_bytes(), HERCIOS).flatten().collect();
        for trozo in datos.chunks(777) {
            medidor.mete(trozo);
        }
        assert_eq!(medidor.medidas.len(), 10);
        assert!(medidor.medidas.iter().all(|db| cerca(*db, -6.02, 0.01)));
    }
}
