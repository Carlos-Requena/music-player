//! Historia musical: registro local de escuchas que fusiona varias fuentes, con su línea
//! temporal, recopilaciones, patrones e hitos
//! ([ADR-27](../docs/decisions/ADR-27-historia-local-con-diario-y-sqlite.md),
//! [ADR-28](../docs/decisions/ADR-28-fusion-de-fuentes-de-escucha.md)).
//!
//! - **Captura (F1):** el hilo de plugins (ADR-15) llama a `registrar_evento` con cada evento
//!   del reproductor; al acabar una pista, la escucha pasa al hilo de la historia. Nada de esto
//!   toca el arranque de la pista.
//! - **Un hilo dueño de SQLite:** todo lo que lee o escribe la historia es una `Tarea` en su
//!   canal; la red (YouTube Music, Last.fm, ListenBrainz) va en hilos aparte y vuelve como otra
//!   tarea. La conexión se abre la primera vez que hace falta.
//! - **Hacia QML:** el singleton `Historia` publica JSON en propiedades `QString` (ADR-04), con un
//!   contador por propiedad para descartar respuestas obsoletas.

pub mod almacen;
pub mod analitica;
pub mod demo;
pub mod fuentes;
pub mod fusion;
pub mod tiempo;

use std::{
    path::PathBuf,
    pin::Pin,
    sync::{
        atomic::{AtomicBool, Ordering},
        mpsc, LazyLock, Mutex,
    },
    thread,
    time::{Duration, Instant},
};

use cxx_qt::{CxxQtThread, Threading};
use cxx_qt_lib::QString;
use serde_json::{json, Value};

use self::{
    almacen::Almacen,
    fuentes::{lastfm_sync, listenbrainz_sync, takeout, ytm_sync},
    fusion::Escucha,
    tiempo::Fecha,
};
use crate::{i18n, plugins};

pub use self::analitica::Recuerdo;

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
    }

    #[auto_cxx_name]
    extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qml_singleton]
        /// Línea temporal (`load_linea`).
        #[qproperty(QString, linea_json)]
        /// Un día con sus sesiones (`load_dia`).
        #[qproperty(QString, dia_json)]
        /// Las doce portadas de mes de un año (`load_meses`).
        #[qproperty(QString, meses_json)]
        /// Recopilación de un mes (`load_resumen_mes`).
        #[qproperty(QString, resumen_mes_json)]
        /// Patrones de escucha (`load_patrones`).
        #[qproperty(QString, patrones_json)]
        /// Hitos y memoria (`load_hitos`).
        #[qproperty(QString, hitos_json)]
        /// «Tu año» (`load_tu_ano`).
        #[qproperty(QString, tu_ano_json)]
        /// Estado de la historia y de sus fuentes; se actualiza solo.
        #[qproperty(QString, estado_json)]
        /// «La conoces desde…» de un artista (`lookup_artist`).
        #[qproperty(QString, artist_info_json)]
        /// «N.ª escucha» de una pista (`lookup_track`).
        #[qproperty(QString, track_info_json)]
        /// Todas tus canciones, para encontrarlas y pulsarlas (`load_canciones`).
        #[qproperty(QString, canciones_json)]
        /// La portada «Hoy» (`load_hoy`).
        #[qproperty(QString, hoy_json)]
        /// Mezclas que salen de la historia (`load_mezclas`).
        #[qproperty(QString, mezclas_json)]
        /// Tu historia con una canción o un artista (`load_ficha`).
        #[qproperty(QString, ficha_json)]
        /// La carrera de artistas de un año (`load_carrera`).
        #[qproperty(QString, carrera_json)]
        /// Los sellos ganados y los siguientes (`load_sellos`).
        #[qproperty(QString, sellos_json)]
        /// Dos periodos, uno frente al otro (`load_compara`).
        #[qproperty(QString, compara_json)]
        /// Los artistas más escuchados, con canciones suyas (`load_artistas`).
        #[qproperty(QString, artistas_json)]
        /// Lo que sale ahora de unas reglas (`load_previa`): `{ total, pistas }`, con las primeras.
        #[qproperty(QString, previa_json)]
        /// Incógnito: no se guarda lo que suena (hasta cerrar la app).
        #[qproperty(bool, incognito, READ, NOTIFY)]
        /// Se guarda la historia (opción `historia`).
        #[qproperty(bool, enabled, READ, NOTIFY)]
        type Historia = super::HistoriaRust;

        /// Pistas de un periodo listas para `Player.playTracks` (JSON de `[ytm::Track]`).
        #[qsignal]
        fn tracks_ready(self: Pin<&mut Historia>, titulo: QString, tracks_json: QString);

        /// Mensaje corto para la interfaz (importación terminada, error de una fuente…).
        #[qsignal]
        fn aviso(self: Pin<&mut Historia>, mensaje: QString, es_error: bool);

        #[qinvokable]
        fn load_linea(self: Pin<&mut Historia>, escala: &QString, fecha_iso: &QString, filtro_json: &QString);

        #[qinvokable]
        fn load_dia(self: Pin<&mut Historia>, fecha_iso: &QString);

        #[qinvokable]
        fn load_meses(self: Pin<&mut Historia>, anio: i32);

        #[qinvokable]
        fn load_resumen_mes(self: Pin<&mut Historia>, anio_mes: &QString);

        #[qinvokable]
        fn load_patrones(self: Pin<&mut Historia>, rango: &QString);

        #[qinvokable]
        fn load_hitos(self: Pin<&mut Historia>);

        #[qinvokable]
        fn load_tu_ano(self: Pin<&mut Historia>, anio: i32);

        /// Emite `tracks_ready` con las pistas de un `dia`, `sesion`, `mes`, `ano` o `recuerdo`.
        #[qinvokable]
        fn request_period_tracks(self: Pin<&mut Historia>, tipo: &QString, clave: &QString);

        /// Consulta ya las fuentes conectadas (respetando sus esperas mínimas).
        #[qinvokable]
        fn sync_now(self: Pin<&mut Historia>);

        /// Comprueba la carpeta compartida (solo disco, sin red) y actualiza el índice si hay cambios.
        #[qinvokable]
        fn sync_folder_now(self: Pin<&mut Historia>);

        /// Configura (o quita, si está vacía) la carpeta compartida de diarios y sincroniza ya.
        #[qinvokable]
        fn set_sync_folder(self: Pin<&mut Historia>, ruta: &QString);

        /// Importa un Takeout, una exportación de Last.fm o ListenBrainz, o el propio formato.
        #[qinvokable]
        fn import_file(self: Pin<&mut Historia>, ruta: &QString);

        /// Exporta toda la historia a `ruta` en `json` o `csv`.
        #[qinvokable]
        fn export_history(self: Pin<&mut Historia>, ruta: &QString, formato: &QString);

        #[qinvokable]
        fn save_month_note(self: Pin<&mut Historia>, anio_mes: &QString, nota: &QString);

        #[qinvokable]
        fn set_incognito(self: Pin<&mut Historia>, activo: bool);

        /// Activa o pausa la historia en esta sesión (lo que se guarda es la opción `historia`).
        #[qinvokable]
        fn set_enabled(self: Pin<&mut Historia>, activo: bool);

        /// Las canciones que han sonado que contienen `busca`, en orden `recientes`, `escuchas` o `primeras`.
        #[qinvokable]
        fn load_canciones(self: Pin<&mut Historia>, busca: &QString, orden: &QString);

        #[qinvokable]
        fn load_hoy(self: Pin<&mut Historia>);

        #[qinvokable]
        fn load_mezclas(self: Pin<&mut Historia>);

        /// `que`: `song` (por `video_id` o por su nombre) o `artist`.
        #[qinvokable]
        fn load_ficha(self: Pin<&mut Historia>, que: &QString, video_id: &QString, artista: &QString, titulo: &QString);

        #[qinvokable]
        fn load_carrera(self: Pin<&mut Historia>, anio: i32);

        #[qinvokable]
        fn load_sellos(self: Pin<&mut Historia>);

        /// `a` y `b`: `AAAA-MM` o `AAAA`.
        #[qinvokable]
        fn load_compara(self: Pin<&mut Historia>, a: &QString, b: &QString);

        #[qinvokable]
        fn load_artistas(self: Pin<&mut Historia>);

        /// Prueba las reglas de una lista (JSON de `reglas::Lista`) mientras se escriben.
        #[qinvokable]
        fn load_previa(self: Pin<&mut Historia>, lista: &QString);

        /// Calcula una lista con reglas (JSON de `mias::Lista`). Termina con `lista_hecha`, que lleva `para`.
        #[qinvokable]
        fn load_lista(self: Pin<&mut Historia>, lista: &QString, para: &QString);

        /// Las pistas de una lista con reglas (JSON de `[ytm::Track]`), lo que cumplen en total y para qué se
        /// pidieron.
        #[qsignal]
        fn lista_hecha(self: Pin<&mut Historia>, lista: QString, pistas: QString, total: i32, para: QString);

        /// Lo que empiece a sonar mientras está puesta es una muestra (la música de «Tu año», que cambia de
        /// canción sola): no se guarda en la historia.
        #[qinvokable]
        fn set_muestra(self: Pin<&mut Historia>, activa: bool);

        #[qinvokable]
        fn lookup_artist(self: Pin<&mut Historia>, artista: &QString);

        #[qinvokable]
        fn lookup_track(self: Pin<&mut Historia>, video_id: &QString, artista: &QString, titulo: &QString);

        /// Quita una escucha (y, con `tambien_ytm`, también del historial de YouTube Music).
        #[qinvokable]
        fn remove_listen(self: Pin<&mut Historia>, id: i64, tambien_ytm: bool);
    }

    impl cxx_qt::Threading for Historia {}
    impl cxx_qt::Initialize for Historia {}
}

// ---------------------------------------------------------------------------------------------
// Estado global

static ACTIVA: AtomicBool = AtomicBool::new(true);
static INCOGNITO: AtomicBool = AtomicBool::new(false);
/// Lo que empiece a sonar es una muestra y no cuenta (`set_muestra`).
static MUESTRA: AtomicBool = AtomicBool::new(false);
static DEMO: AtomicBool = AtomicBool::new(false);
static REPRODUCIENDO: AtomicBool = AtomicBool::new(false);
static PROGRAMADA: AtomicBool = AtomicBool::new(false);

/// Lo que se ejecuta en el hilo de la historia.
type Tarea = Box<dyn FnOnce(&mut Motor) + Send>;

static TRABAJO: LazyLock<Mutex<Option<mpsc::Sender<Tarea>>>> = LazyLock::new(Default::default);
/// El singleton, para avisarle de lo que pasa sin que lo pida (escuchas nuevas, sincronización).
static QT: LazyLock<Mutex<Option<CxxQtThread<qobject::Historia>>>> = LazyLock::new(Default::default);
/// Carpeta compartida configurada (`historiaCarpeta`), p. ej. una carpeta dentro de Google Drive.
static CARPETA_COMPARTIDA: LazyLock<Mutex<Option<PathBuf>>> = LazyLock::new(Default::default);

/// Segundos mínimos escuchados para guardar una escucha de esta app.
pub const MINIMO_SEGUNDOS: u32 = 10;
/// Canciones que se mandan de una vez a la lista «Canciones»; para llegar a las demás, se busca.
const MAX_CANCIONES: usize = 400;
/// Primera consulta de las fuentes tras abrir la app, y cada cuánto se repite.
const PRIMERA_SINCRONIZACION: Duration = Duration::from_secs(60);
const CADA_SINCRONIZACION: Duration = Duration::from_secs(45 * 60);

/// Activa la demostración (antes de que se abra la historia): carpeta temporal con datos
/// sintéticos, sin captura ni sincronización.
pub fn activar_demo() {
    DEMO.store(true, Ordering::Relaxed);
}

/// Lo que suena no debe dejar rastro: incógnito, una muestra o la demostración.
pub fn privada() -> bool {
    INCOGNITO.load(Ordering::Relaxed) || demo_activa() || MUESTRA.load(Ordering::Relaxed) || CAPTURA.lock().is_ok_and(|captura| captura.incognito)
}

pub fn demo_activa() -> bool {
    DEMO.load(Ordering::Relaxed) || std::env::var("MUSICPLAYER_DEMO_HISTORIA").is_ok_and(|v| v == "1")
}

/// Aplica la opción `historia` (`""` activada, `"no"` desactivada).
pub fn set_activa(activa: bool) {
    ACTIVA.store(activa, Ordering::Relaxed);
    con_qt(move |mut historia| {
        historia.as_mut().poner_enabled(activa);
    });
}

pub fn activa() -> bool {
    ACTIVA.load(Ordering::Relaxed)
}

/// Pregunta algo a la historia y espera la respuesta: solo desde un hilo suyo. Vacío si no contesta.
fn pregunta<T: Default + Send + 'static>(que: impl FnOnce(&mut Motor) -> Result<T, String> + Send + 'static) -> T {
    let (manda, recibe) = mpsc::channel();
    enviar(move |motor| {
        let _ = manda.send(que(motor).inspect_err(|error| eprintln!("historia: {error}")).unwrap_or_default());
    });
    recibe.recv_timeout(Duration::from_secs(5)).unwrap_or_default()
}

/// Canciones que se oían mucho y hace meses que no (`dj`).
pub fn olvidadas() -> Vec<Recuerdo> {
    pregunta(|motor| analitica::olvidadas(&motor.almacen()?.conn, hoy()))
}

/// Las canciones de un artista que más han sonado (`dj`).
pub fn del_artista(artista: &str) -> Vec<Recuerdo> {
    let artista = artista.to_owned();
    pregunta(move |motor| analitica::del_artista(&motor.almacen()?.conn, &artista, hoy()))
}

/// Este equipo, tal como firma sus diarios. Toca el disco.
pub fn este_equipo() -> Option<almacen::Equipo> {
    let dir = directorio()?;
    std::fs::create_dir_all(&dir).ok()?;
    Some(almacen::Equipo::cargar(&dir))
}

pub fn carpeta_compartida_actual() -> Option<PathBuf> {
    CARPETA_COMPARTIDA.lock().ok().and_then(|g| g.clone())
}

/// Aplica la opción `historiaCarpeta` (vacío = solo local). Con `avisar_usuario = true` (cuando
/// la cambia el usuario en Opciones), sincroniza de inmediato en el hilo de la historia y emite un
/// aviso breve con el resultado.
pub fn set_carpeta_compartida(ruta: &str, avisar_usuario: bool) {
    let limpia = normalizar_ruta(ruta);
    let nueva = if limpia.is_empty() { None } else { Some(PathBuf::from(&limpia)) };
    if let Ok(mut guard) = CARPETA_COMPARTIDA.lock() {
        *guard = nueva.clone();
    }
    if demo_activa() {
        return;
    }
    let hilo_ya_abierto = TRABAJO.lock().ok().is_some_and(|t| t.is_some());
    if !avisar_usuario && !hilo_ya_abierto {
        return;
    }
    enviar(move |motor| {
        let Ok(almacen) = motor.almacen() else {
            if avisar_usuario {
                avisar(i18n::t("No se pudo abrir la historia."), true);
            }
            return;
        };
        almacen.set_carpeta_compartida(nueva.clone());
        if nueva.is_none() {
            motor.publicar_estado();
            if avisar_usuario {
                avisar(i18n::t("Sincronización por carpeta compartida desactivada."), false);
            }
            return;
        }
        match almacen.sincronizar_carpeta() {
            Ok(r) => {
                if r.disponible && (r.nuevas + r.fusionadas + r.borradas + r.notas + r.subidos > 0) {
                    let _ = almacen.poner_estado("sync:ultima", &tiempo::ahora().to_string());
                }
                motor.publicar_estado();
                if avisar_usuario {
                    let mensaje = if !r.disponible {
                        i18n::t("Carpeta guardada (sin conexión; se sincronizará al montarse).")
                    } else if let Some(texto) = resumen_sync_carpeta(&r) {
                        i18n::tf("Sincronizado con carpeta compartida: {0}.", &[&texto])
                    } else if r.subidos > 0 {
                        i18n::t("Diarios copiados a la carpeta compartida.")
                    } else {
                        i18n::t("Carpeta compartida al día.")
                    };
                    avisar(mensaje, false);
                }
            }
            Err(error) => {
                motor.publicar_estado();
                if avisar_usuario {
                    avisar(error, true);
                } else {
                    eprintln!("historia: sincronizar carpeta compartida: {error}");
                }
            }
        }
    });
}

fn resumen_sync_carpeta(r: &almacen::SyncCarpeta) -> Option<String> {
    let mut trozos = Vec::new();
    let total_escuchas = r.nuevas + r.fusionadas;
    if total_escuchas > 0 {
        trozos.push(if total_escuchas == 1 { i18n::t("1 escucha nueva") } else { i18n::tf("{0} escuchas nuevas", &[&total_escuchas.to_string()]) });
    }
    if r.borradas > 0 {
        trozos.push(if r.borradas == 1 { i18n::t("1 borrada") } else { i18n::tf("{0} borradas", &[&r.borradas.to_string()]) });
    }
    if r.notas > 0 {
        trozos.push(if r.notas == 1 { i18n::t("1 nota") } else { i18n::tf("{0} notas", &[&r.notas.to_string()]) });
    }
    if trozos.is_empty() { None } else { Some(trozos.join(", ")) }
}

/// Carpeta de la historia: `<datos>/musicplayer/historia/` (o `MUSICPLAYER_HISTORIA_DIR`; en la
/// demostración, una carpeta temporal).
pub fn directorio() -> Option<PathBuf> {
    if demo_activa() {
        return Some(demo::directorio());
    }
    if let Ok(dir) = std::env::var("MUSICPLAYER_HISTORIA_DIR") {
        if !dir.is_empty() {
            return Some(PathBuf::from(dir));
        }
    }
    dirs::data_local_dir().map(|dir| dir.join("musicplayer").join("historia"))
}

fn hoy() -> Fecha {
    if demo_activa() { demo::HOY } else { analitica::hoy() }
}

fn con_qt(f: impl FnOnce(Pin<&mut qobject::Historia>) + Send + 'static) {
    if let Some(qt) = QT.lock().ok().and_then(|qt| qt.clone()) {
        let _ = qt.queue(f);
    }
}

fn avisar(mensaje: String, es_error: bool) {
    if es_error {
        eprintln!("historia: {mensaje}");
    }
    con_qt(move |historia| historia.aviso(QString::from(&mensaje), es_error));
}

/// Manda una tarea al hilo de la historia (lo arranca la primera vez).
fn enviar(tarea: impl FnOnce(&mut Motor) + Send + 'static) {
    let Ok(mut trabajo) = TRABAJO.lock() else { return };
    let mut tarea: Tarea = Box::new(tarea);
    if let Some(canal) = trabajo.as_ref() {
        match canal.send(tarea) {
            Ok(()) => return,
            // El hilo terminó (no debería): se arranca otro con la tarea.
            Err(mpsc::SendError(devuelta)) => tarea = devuelta,
        }
    }
    let (canal, recibir) = mpsc::channel::<Tarea>();
    let _ = canal.send(tarea);
    *trabajo = Some(canal);
    let arranque = thread::Builder::new().name("historia".to_owned()).spawn(move || {
        let mut motor = Motor::default();
        for tarea in recibir {
            tarea(&mut motor);
        }
    });
    if let Err(error) = arranque {
        eprintln!("historia: no se pudo arrancar su hilo: {error}");
    }
}

// ---------------------------------------------------------------------------------------------
// Motor (hilo de la historia)

/// Lo que vive en el hilo de la historia.
#[derive(Default)]
pub struct Motor {
    almacen: Option<Almacen>,
    /// Tarea larga en curso (importar, sincronizar, exportar) y su progreso, para el estado.
    tarea: Option<(String, String)>,
}

impl Motor {
    /// El almacén, abierto la primera vez (y en la demostración, relleno).
    fn almacen(&mut self) -> Result<&mut Almacen, String> {
        if self.almacen.is_none() {
            let dir = directorio().ok_or("No se encuentra la carpeta de datos.")?;
            let demo = demo_activa();
            if demo {
                let _ = std::fs::remove_dir_all(&dir);
            }
            let mut almacen = Almacen::abrir(&dir)?;
            if demo {
                let inicio = Instant::now();
                let crudas = demo::generar(&mut almacen)?;
                eprintln!("historia: demostración con {crudas} escuchas en {} ms ({})", inicio.elapsed().as_millis(), dir.display());
            } else {
                let carpeta = carpeta_compartida_actual();
                almacen.set_carpeta_compartida(carpeta);
                if almacen.carpeta_compartida().is_some() {
                    if let Err(error) = almacen.sincronizar_carpeta() {
                        eprintln!("historia: sincronizar carpeta compartida al abrir: {error}");
                    }
                }
                // Si falla, la historia se abre con el índice que hay y se reintenta otro día.
                match almacen.poner_al_dia() {
                    Ok(true) => eprintln!("historia: índice rehecho con las reglas de fusión de ahora"),
                    Ok(false) => {}
                    Err(error) => eprintln!("historia: poner al día el índice: {error}"),
                }
            }
            self.almacen = Some(almacen);
        }
        self.almacen.as_mut().ok_or_else(|| i18n::t("La historia no está abierta."))
    }

    fn estado(&mut self) -> Value {
        let tarea = self.tarea.clone();
        let (escuchas, desde, equipo, por_fuente, dir, cursores, carpeta_info) = match self.almacen() {
            Ok(almacen) => {
                let carpeta_ruta = almacen.carpeta_compartida().map(|p| p.display().to_string()).unwrap_or_default();
                let disponible = almacen.carpeta_disponible();
                let equipos = if disponible { almacen.equipos_en_carpeta() } else { Vec::new() };
                (
                    almacen.total_escuchas(),
                    almacen.primera_fecha().map(|f| f.iso()),
                    json!({ "id": almacen.equipo.id, "tipo": almacen.equipo.tipo, "etiqueta": almacen::dispositivo_etiqueta(&almacen.equipo.tipo).0 }),
                    almacen.por_fuente(),
                    almacen.dir().display().to_string(),
                    [
                        almacen.estado_i64("ytm:ultima"),
                        almacen.estado_i64("ytm:pausa_hasta"),
                        almacen.estado_i64(lastfm_sync::CLAVE_CURSOR),
                        almacen.estado_i64(listenbrainz_sync::CLAVE_CURSOR),
                        almacen.estado_i64("takeout:ultima"),
                        almacen.estado_i64("sync:ultima"),
                    ],
                    json!({
                        "carpeta": carpeta_ruta,
                        "disponible": disponible,
                        "equipos": equipos,
                    }),
                )
            }
            Err(error) => return json!({ "error": error, "activa": activa(), "incognito": INCOGNITO.load(Ordering::Relaxed) }),
        };
        let lastfm = plugins::lastfm_lectura();
        let listenbrainz = plugins::listenbrainz_user();
        let sesion = crate::account::with_session(|_| ()).is_some();
        let n = |bit: u8| por_fuente.get(&bit).copied().unwrap_or(0);
        json!({
            "activa": activa(),
            "incognito": INCOGNITO.load(Ordering::Relaxed),
            "demo": demo_activa(),
            "escuchas": escuchas,
            "desde": desde,
            "directorio": dir,
            "equipo": equipo,
            "ultimaSincronizacion": cursores[5],
            "carpetaCompartida": carpeta_info,
            "fuentes": {
                "local": { "conectada": true, "escuchas": n(fusion::L) },
                "youtube": { "conectada": sesion, "escuchas": n(fusion::Y), "ultima": cursores[0], "pausaHasta": cursores[1] },
                "takeout": { "escuchas": n(fusion::T), "ultima": cursores[4] },
                "lastfm": { "conectada": lastfm.is_some(), "usuario": lastfm.map(|l| l.1).unwrap_or_default(), "escuchas": n(fusion::F), "cursor": cursores[2] },
                "listenbrainz": { "conectada": listenbrainz.is_some(), "usuario": listenbrainz.unwrap_or_default(), "escuchas": n(fusion::B), "cursor": cursores[3] },
            },
            "tarea": tarea.map(|(tipo, texto)| json!({ "tipo": tipo, "texto": texto })),
        })
    }

    /// Publica el estado en `Historia.estadoJson`.
    fn publicar_estado(&mut self) {
        let texto = self.estado().to_string();
        con_qt(move |historia| historia.set_estado_json(QString::from(&texto)));
    }
}

// ---------------------------------------------------------------------------------------------
// Captura (F1), desde el hilo de plugins

struct Captura {
    pista: Option<plugins::Track>,
    inicio: i64,
    incognito: bool,
}

static CAPTURA: LazyLock<Mutex<Captura>> = LazyLock::new(|| Mutex::new(Captura { pista: None, inicio: 0, incognito: false }));

/// Sigue los eventos del reproductor (lo llama el hilo de plugins, ADR-15). Al acabar una pista
/// con al menos `MINIMO_SEGUNDOS` escuchados, la manda guardar. No bloquea.
pub fn registrar_evento(evento: &plugins::Event) {
    let Ok(mut captura) = CAPTURA.lock() else { return };
    match evento {
        plugins::Event::Track(pista) => {
            // Si la anterior no se cerró (no debería), se guarda con lo que se sabe.
            if let Some(anterior) = captura.pista.take() {
                cerrar(anterior, captura.inicio, captura.incognito, true, 0);
            }
            captura.pista = Some(pista.clone());
            captura.inicio = tiempo::ahora();
            captura.incognito = INCOGNITO.load(Ordering::Relaxed) || MUESTRA.load(Ordering::Relaxed);
            REPRODUCIENDO.store(true, Ordering::Relaxed);
        }
        plugins::Event::Ended { saltada, segundos_escuchados } => {
            if let Some(pista) = captura.pista.take() {
                cerrar(pista, captura.inicio, captura.incognito, *saltada, *segundos_escuchados);
            }
        }
        plugins::Event::Playing(sonando, _) => REPRODUCIENDO.store(*sonando, Ordering::Relaxed),
        plugins::Event::Stopped => {
            REPRODUCIENDO.store(false, Ordering::Relaxed);
            if let Some(pista) = captura.pista.take() {
                cerrar(pista, captura.inicio, captura.incognito, false, 0);
            }
        }
        _ => {}
    }
}

/// Cierra la pista que estuviera sonando al salir de la aplicación y espera a que el hilo local
/// de Historia escriba el diario y SQLite antes de que termine el proceso.
pub fn cerrar_y_volcar(saltada: bool, segundos_escuchados: u32) {
    if let Ok(mut captura) = CAPTURA.lock() {
        REPRODUCIENDO.store(false, Ordering::Relaxed);
        if let Some(pista) = captura.pista.take() {
            cerrar(pista, captura.inicio, captura.incognito, saltada, segundos_escuchados);
        }
    }
    volcar();
}

/// Espera (hasta 2 s) a que terminen todas las tareas ya encoladas en el hilo local de Historia.
/// Si el hilo no llegó a arrancarse, vuelve al instante sin crear ninguno.
pub fn volcar() {
    let canal = TRABAJO.lock().ok().and_then(|guard| guard.clone());
    let Some(canal) = canal else { return };
    let (tx, rx) = mpsc::sync_channel::<()>(1);
    if canal.send(Box::new(move |_| {
        let _ = tx.send(());
    })).is_ok() {
        let _ = rx.recv_timeout(std::time::Duration::from_secs(2));
    }
}

/// Escucha de esta app a partir de una pista que acaba de sonar.
pub fn escucha_local(pista: &plugins::Track, inicio: i64, saltada: bool, segundos: u32, equipo: &str) -> Escucha {
    let mut escucha = Escucha::exacta(fusion::L, format!("L:{equipo}:{inicio}:{}", pista.video_id), inicio, tiempo::desfase_local(inicio));
    escucha.video_id = pista.video_id.clone();
    escucha.titulo = pista.title.clone();
    escucha.artista = pista.artist.clone();
    escucha.album = pista.album.clone();
    escucha.thumb = pista.thumb.clone();
    escucha.duracion = pista.duration.max(0.0);
    escucha.segundos = segundos;
    escucha.saltada = saltada;
    escucha.completada = !saltada || (escucha.duracion > 30.0 && segundos as f64 >= (escucha.duracion / 2.0).min(240.0));
    escucha.contexto = pista.contexto.clone();
    escucha.contexto_id = pista.contexto_id.clone();
    escucha.dispositivo = almacen::tipo_de_equipo().to_owned();
    escucha.marcar_origen();
    escucha
}

fn cerrar(pista: plugins::Track, inicio: i64, incognito: bool, saltada: bool, segundos: u32) {
    if !activa() || incognito || INCOGNITO.load(Ordering::Relaxed) || demo_activa() || pista.title.is_empty() {
        return;
    }
    // Sin medida (cierre forzado): lo que pasó desde que empezó, hasta la duración.
    let segundos = if segundos == 0 {
        ((tiempo::ahora() - inicio).max(0) as f64).min(pista.duration.max(0.0)) as u32
    } else {
        segundos
    };
    if segundos < MINIMO_SEGUNDOS {
        return;
    }
    enviar(move |motor| {
        let resultado = motor.almacen().and_then(|almacen| {
            let escucha = escucha_local(&pista, inicio, saltada, segundos, &almacen.equipo.id);
            almacen.registrar(escucha)
        });
        match resultado {
            Ok(_) => motor.publicar_estado(),
            Err(error) => eprintln!("historia: guardar la escucha: {error}"),
        }
    });
}

// ---------------------------------------------------------------------------------------------
// Sincronización (F2, F4, F5)

/// Arranca la sincronización automática: la primera, 60 s después de abrir la app; luego cada
/// 45 min si no suena nada en la app (la carpeta compartida también se comprueba en disco aunque
/// esté sonando: es una lectura local rápida sin red). Una sola vez por proceso.
pub fn programar_sincronizacion() {
    if PROGRAMADA.swap(true, Ordering::Relaxed) || demo_activa() {
        return;
    }
    let _ = thread::Builder::new().name("historia-reloj".to_owned()).stack_size(64 * 1024).spawn(|| {
        thread::sleep(PRIMERA_SINCRONIZACION);
        sincronizar(false);
        completar_fichas();
        loop {
            thread::sleep(CADA_SINCRONIZACION);
            if !REPRODUCIENDO.load(Ordering::Relaxed) {
                sincronizar(false);
            } else {
                sincronizar_solo_carpeta();
            }
        }
    });
}

static COMPLETANDO: AtomicBool = AtomicBool::new(false);

/// Pide a YouTube Music la carátula, el álbum y la duración de las canciones importadas que no los
/// traen (Takeout): lotes de 100, uno cada 2 s y sin la cuenta. No hace nada si no falta ninguna.
/// Lo que quede a medias (sin red, al cerrar) sigue la próxima vez.
fn completar_fichas() {
    if demo_activa() || !activa() || COMPLETANDO.swap(true, Ordering::Relaxed) {
        return;
    }
    let arranque = thread::Builder::new().name("historia-fichas".to_owned()).spawn(|| {
        loop {
            let (listo, esperar) = mpsc::channel();
            enviar(move |motor| {
                let _ = listo.send(motor.almacen().and_then(|almacen| {
                    if ytm_sync::en_pausa(almacen, tiempo::ahora()) {
                        return Ok((Vec::new(), 0));
                    }
                    almacen.sin_ficha(crate::ytm::DETAILS_PER_REQUEST)
                }));
            });
            let Ok(Ok((ids, faltan))) = esperar.recv() else { break };
            if ids.is_empty() {
                break;
            }
            fuentes::esperar_turno("youtube-fichas", Duration::from_secs(2));
            let fichas = match crate::ytm::track_details(&ids) {
                Ok(pistas) => pistas
                    .into_iter()
                    .map(|p| almacen::Ficha { video_id: p.video_id, album: p.album, thumb: p.thumb, duracion: p.duration })
                    .collect::<Vec<_>>(),
                Err(error) => {
                    eprintln!("historia: carátulas de lo importado: {error} (faltan {faltan})");
                    break;
                }
            };
            let (listo, esperar) = mpsc::channel();
            enviar(move |motor| {
                let resultado = motor.almacen().and_then(|almacen| almacen.completar(fichas));
                if let Err(error) = &resultado {
                    eprintln!("historia: guardar las carátulas: {error}");
                }
                motor.publicar_estado();
                let _ = listo.send(resultado.is_ok());
            });
            if !esperar.recv().unwrap_or(false) {
                break;
            }
        }
        COMPLETANDO.store(false, Ordering::Relaxed);
    });
    if arranque.is_err() {
        COMPLETANDO.store(false, Ordering::Relaxed);
    }
}

/// Comprobación rápida de la carpeta compartida en disco (sin red ni YouTube): solo publica
/// estado si hubo cambios.
fn sincronizar_solo_carpeta() {
    if demo_activa() || !activa() || carpeta_compartida_actual().is_none() {
        return;
    }
    enviar(|motor| {
        let Ok(almacen) = motor.almacen() else { return };
        match almacen.sincronizar_carpeta() {
            Ok(r) if r.nuevas + r.fusionadas + r.borradas + r.notas > 0 => {
                let _ = almacen.poner_estado("sync:ultima", &tiempo::ahora().to_string());
                motor.publicar_estado();
            }
            Ok(_) => {}
            Err(error) => eprintln!("historia: sincronizar carpeta compartida: {error}"),
        }
    });
}

/// Consulta las fuentes conectadas: primero sincroniza la carpeta compartida en disco (para que
/// las escuchas exactas de otros equipos anclen YouTube Music), lee los cursores en el hilo de la
/// historia, descarga en otro hilo y vuelve a indexar en el de la historia.
fn sincronizar(pedida: bool) {
    if demo_activa() {
        if pedida {
            avisar(i18n::t("La demostración no se sincroniza."), false);
        }
        return;
    }
    if !activa() {
        return;
    }
    let lastfm = plugins::lastfm_lectura();
    let listenbrainz = plugins::listenbrainz_user();
    let youtube = crate::account::with_session(|_| ()).is_some();
    let tiene_carpeta = carpeta_compartida_actual().is_some();
    let hay_red = lastfm.is_some() || listenbrainz.is_some() || youtube;
    if !hay_red && !tiene_carpeta {
        if pedida {
            avisar(i18n::t("No hay fuentes conectadas: inicia sesión, elige una carpeta compartida o conecta Last.fm o ListenBrainz."), false);
        }
        return;
    }
    enviar(move |motor| {
        if motor.tarea.as_ref().is_some_and(|(tipo, _)| tipo == "sync") {
            return;
        }
        let ahora = tiempo::ahora();
        let Ok(almacen) = motor.almacen() else { return };
        // Primero la carpeta compartida (disco local, sin gastar red): así las escuchas exactas de
        // otros equipos ya están indexadas antes de consultar YouTube Music.
        let mut parte_carpeta: Option<String> = None;
        let mut carpeta_subidos = 0usize;
        let mut carpeta_offline = false;
        if almacen.carpeta_compartida().is_some() {
            match almacen.sincronizar_carpeta() {
                Ok(r) => {
                    carpeta_offline = r.configurada && !r.disponible;
                    carpeta_subidos = r.subidos;
                    if let Some(resumen) = resumen_sync_carpeta(&r) {
                        parte_carpeta = Some(i18n::tf("Carpeta compartida: {0}", &[&resumen]));
                    }
                }
                Err(error) => eprintln!("historia: sincronizar carpeta compartida: {error}"),
            }
        }
        if !hay_red {
            if !carpeta_offline {
                let _ = almacen.poner_estado("sync:ultima", &ahora.to_string());
            }
            motor.publicar_estado();
            if pedida || parte_carpeta.is_some() {
                let mensaje = if carpeta_offline {
                    i18n::t("Carpeta compartida sin conexión ahora mismo.")
                } else if let Some(texto) = parte_carpeta {
                    texto
                } else if carpeta_subidos > 0 {
                    i18n::t("Diarios copiados a la carpeta compartida.")
                } else {
                    i18n::t("Historia al día.")
                };
                avisar(mensaje, false);
            }
            return;
        }
        let plan_ytm = if youtube { Some(ytm_sync::preparar(almacen, ahora)) } else { None };
        let cursor_lastfm = almacen.estado_i64(lastfm_sync::CLAVE_CURSOR);
        let cursor_lb = match almacen.estado_i64(listenbrainz_sync::CLAVE_CURSOR) {
            0 => ahora - listenbrainz_sync::DIAS_INICIALES * 86_400,
            cursor => cursor,
        };
        let anio = tiempo::local(ahora, 0).fecha.anio;
        let pedir_estadisticas = listenbrainz.is_some() && ahora - almacen.estado_i64(&format!("lb:yim:{anio}:ts")) > 7 * 86_400;
        motor.tarea = Some(("sync".to_owned(), i18n::t("Consultando tus fuentes…")));
        motor.publicar_estado();
        let _ = thread::Builder::new().name("historia-red".to_owned()).spawn(move || {
            let ytm = match plan_ytm {
                Some(Ok(plan)) => Some(ytm_sync::descargar(plan, ahora)),
                Some(Err(espera)) => {
                    if pedida {
                        eprintln!("historia: {espera}");
                    }
                    None
                }
                None => None,
            };
            let lastfm = lastfm.map(|(clave, usuario)| lastfm_sync::descargar(&clave, &usuario, cursor_lastfm));
            let lb = listenbrainz.as_ref().map(|usuario| listenbrainz_sync::descargar(usuario, cursor_lb, ahora));
            let estadisticas = if pedir_estadisticas {
                listenbrainz.as_ref().and_then(|usuario| listenbrainz_sync::estadisticas_del_ano(usuario, anio).ok().flatten())
            } else {
                None
            };
            enviar(move |motor| {
                motor.tarea = None;
                let resultado = aplicar_sincronizacion(motor, ahora, parte_carpeta, ytm, lastfm, lb, estadisticas, anio);
                match resultado {
                    Ok(texto) => {
                        if pedida || !texto.is_empty() {
                            avisar(if texto.is_empty() { i18n::t("Historia al día.") } else { texto }, false);
                        }
                    }
                    Err(error) => avisar(error, true),
                }
                motor.publicar_estado();
            });
        });
    });
}

type Bajada<T> = Option<Result<T, String>>;

fn aplicar_sincronizacion(
    motor: &mut Motor,
    ahora: i64,
    parte_carpeta: Option<String>,
    ytm: Bajada<ytm_sync::Descarga>,
    lastfm: Bajada<lastfm_sync::Descarga>,
    lb: Bajada<listenbrainz_sync::Descarga>,
    estadisticas: Option<Value>,
    anio: i32,
) -> Result<String, String> {
    let almacen = motor.almacen()?;
    let mut partes = Vec::new();
    if let Some(texto) = parte_carpeta {
        partes.push(texto);
    }
    let mut errores = Vec::new();
    // Primero las exactas (Last.fm, ListenBrainz): así anclan los intervalos de YouTube Music.
    match lastfm {
        Some(Ok(descarga)) => {
            let r = almacen.importar(descarga.escuchas)?;
            almacen.poner_estado(lastfm_sync::CLAVE_CURSOR, &descarga.cursor.to_string())?;
            if r.nuevas + r.fusionadas > 0 {
                partes.push(i18n::tf("Last.fm: {0} nuevas", &[&(r.nuevas + r.fusionadas).to_string()]));
            }
        }
        Some(Err(error)) => errores.push(error),
        None => {}
    }
    match lb {
        Some(Ok(descarga)) => {
            let r = almacen.importar(descarga.escuchas)?;
            almacen.poner_estado(listenbrainz_sync::CLAVE_CURSOR, &descarga.cursor.to_string())?;
            if r.nuevas + r.fusionadas > 0 {
                partes.push(i18n::tf("ListenBrainz: {0} nuevas", &[&(r.nuevas + r.fusionadas).to_string()]));
            }
            if descarga.incompleta {
                partes.push(i18n::t("ListenBrainz tiene más: importa su exportación para el resto"));
            }
        }
        Some(Err(error)) => errores.push(error),
        None => {}
    }
    match ytm {
        Some(Ok(descarga)) => {
            let crudas = ytm_sync::aplicar(almacen, &descarga)?;
            let r = almacen.importar(crudas)?;
            if r.nuevas > 0 {
                partes.push(i18n::tf("YouTube Music: {0} nuevas", &[&r.nuevas.to_string()]));
            }
        }
        Some(Err(error)) => {
            ytm_sync::anotar_fallo(almacen, &error, ahora)?;
            errores.push(error);
        }
        None => {}
    }
    if let Some(valor) = estadisticas {
        almacen.poner_estado(&format!("lb:yim:{anio}"), &valor.to_string())?;
        almacen.poner_estado(&format!("lb:yim:{anio}:ts"), &ahora.to_string())?;
    }
    almacen.poner_estado("sync:ultima", &ahora.to_string())?;
    if !errores.is_empty() {
        return Err(errores.join(" · "));
    }
    Ok(partes.join(" · "))
}

// ---------------------------------------------------------------------------------------------
// Importar

/// Normaliza una ruta o URL `file://` (de `FileDialog`/`FolderDialog` en macOS, Linux o Windows)
/// a una ruta nativa del sistema, sin barra final sobrante.
fn normalizar_ruta_para(texto: &str, es_windows: bool) -> String {
    let texto = texto.trim();
    if texto.is_empty() {
        return String::new();
    }
    let (es_url, sin_esquema) = if let Some(resto) = texto.strip_prefix("file://localhost") {
        (true, resto)
    } else if let Some(resto) = texto.strip_prefix("file://") {
        (true, resto)
    } else {
        (false, texto)
    };
    let decodificada = if es_url {
        let bytes = sin_esquema.as_bytes();
        let mut out = Vec::with_capacity(bytes.len());
        let mut i = 0;
        while i < bytes.len() {
            if bytes[i] == b'%' && i + 2 < bytes.len() {
                if let Ok(byte) = u8::from_str_radix(&sin_esquema[i + 1..i + 3], 16) {
                    out.push(byte);
                    i += 3;
                    continue;
                }
            }
            out.push(bytes[i]);
            i += 1;
        }
        String::from_utf8_lossy(&out).into_owned()
    } else {
        sin_esquema.to_owned()
    };
    let mut ruta = if es_windows && es_url {
        if decodificada.starts_with('/')
            && decodificada.as_bytes().get(1).is_some_and(u8::is_ascii_alphabetic)
            && decodificada.get(2..3) == Some(":")
        {
            decodificada[1..].replace('/', "\\")
        } else if !decodificada.starts_with('/') {
            // Ruta UNC (`file://servidor/carpeta` → `\\servidor\carpeta`).
            format!("\\\\{}", decodificada.replace('/', "\\"))
        } else {
            decodificada.replace('/', "\\")
        }
    } else {
        decodificada
    };
    // Quitar barra final sobrante (conservando `/` o `C:\`).
    while ruta.len() > 1 && (ruta.ends_with('/') || (es_windows && ruta.ends_with('\\'))) {
        if es_windows && ruta.len() == 3 && ruta.as_bytes()[1] == b':' {
            break;
        }
        ruta.pop();
    }
    ruta
}

pub fn normalizar_ruta(texto: &str) -> String {
    normalizar_ruta_para(texto, cfg!(windows))
}

/// Ruta local de lo que da QML (puede ser una URL `file://`, con `%20`…).
pub fn ruta_local(texto: &str) -> PathBuf {
    PathBuf::from(normalizar_ruta(texto))
}

fn importar(ruta: PathBuf) {
    if demo_activa() {
        avisar(i18n::t("La demostración no importa archivos."), false);
        return;
    }
    enviar(move |motor| {
        motor.tarea = Some(("importar".to_owned(), i18n::t("Leyendo el archivo…")));
        motor.publicar_estado();
    });
    // La lectura va en su hilo; cada lote se indexa en el de la historia y se espera a que
    // termine antes de leer el siguiente (así la memoria no crece con el tamaño del archivo).
    let _ = thread::Builder::new().name("historia-importar".to_owned()).spawn(move || {
        let mut totales = almacen::Importacion::default();
        let resultado = takeout::importar_archivo(&ruta, &mut |lote: Vec<Escucha>| {
            let (listo, esperar) = mpsc::channel();
            enviar(move |motor| {
                let resultado = motor.almacen().and_then(|almacen| almacen.importar(lote));
                if let Ok(r) = &resultado {
                    motor.tarea = Some(("importar".to_owned(), i18n::tf("Importando… {0} escuchas", &[&(r.nuevas + r.fusionadas + r.repetidas).to_string()])));
                    motor.publicar_estado();
                }
                let _ = listo.send(resultado);
            });
            let r = esperar.recv().map_err(|_| i18n::t("La historia se cerró a mitad de la importación."))??;
            totales.nuevas += r.nuevas;
            totales.fusionadas += r.fusionadas;
            totales.repetidas += r.repetidas;
            Ok(())
        });
        enviar(move |motor| {
            motor.tarea = None;
            match resultado {
                Ok(lectura) => {
                    if let Ok(almacen) = motor.almacen() {
                        let _ = almacen.poner_estado("takeout:ultima", &tiempo::ahora().to_string());
                    }
                    avisar(
                        i18n::tf(
                            "{0}: {1} escuchas nuevas, {2} unidas a otras y {3} que ya estaban.",
                            &[
                                &if lectura.formato.is_empty() { i18n::t("Importación") } else { lectura.formato.to_string() },
                                &totales.nuevas.to_string(),
                                &totales.fusionadas.to_string(),
                                &totales.repetidas.to_string(),
                            ],
                        ),
                        false,
                    );
                }
                Err(error) => avisar(error, true),
            }
            motor.publicar_estado();
            completar_fichas();
        });
    });
}

// ---------------------------------------------------------------------------------------------
// Puente

/// Qué propiedad rellena cada petición (y su contador de respuestas obsoletas).
#[derive(Clone, Copy)]
enum Pedido {
    Linea,
    Dia,
    Meses,
    ResumenMes,
    Patrones,
    Hitos,
    TuAno,
    Artista,
    Pista,
    Periodo,
    Canciones,
    Hoy,
    Mezclas,
    Ficha,
    Carrera,
    Sellos,
    Compara,
    Artistas,
    Previa,
    Lista,
}

pub struct HistoriaRust {
    linea_json: QString,
    dia_json: QString,
    meses_json: QString,
    resumen_mes_json: QString,
    patrones_json: QString,
    hitos_json: QString,
    tu_ano_json: QString,
    estado_json: QString,
    artist_info_json: QString,
    track_info_json: QString,
    canciones_json: QString,
    hoy_json: QString,
    mezclas_json: QString,
    ficha_json: QString,
    carrera_json: QString,
    sellos_json: QString,
    compara_json: QString,
    artistas_json: QString,
    previa_json: QString,
    incognito: bool,
    enabled: bool,
    peticiones: [u64; 20],
}

impl Default for HistoriaRust {
    fn default() -> Self {
        let vacio = QString::from("{}");
        Self {
            linea_json: vacio.clone(),
            dia_json: vacio.clone(),
            meses_json: vacio.clone(),
            resumen_mes_json: vacio.clone(),
            patrones_json: vacio.clone(),
            hitos_json: vacio.clone(),
            tu_ano_json: vacio.clone(),
            estado_json: vacio.clone(),
            artist_info_json: vacio.clone(),
            track_info_json: vacio.clone(),
            canciones_json: vacio.clone(),
            hoy_json: vacio.clone(),
            mezclas_json: vacio.clone(),
            ficha_json: vacio.clone(),
            carrera_json: vacio.clone(),
            sellos_json: vacio.clone(),
            compara_json: vacio.clone(),
            artistas_json: vacio.clone(),
            previa_json: vacio,
            incognito: INCOGNITO.load(Ordering::Relaxed),
            enabled: activa(),
            peticiones: [0; 20],
        }
    }
}

/// Las canciones de una lista con reglas, con lo que hay fuera de la historia: etiquetas y descargas.
fn lista_con_reglas(motor: &mut Motor, json: &str) -> Result<(usize, Vec<crate::ytm::Track>), String> {
    use analitica::reglas;
    let lista: reglas::Lista = serde_json::from_str(json).map_err(|error| format!("reglas: {error}"))?;
    let etiquetas = reglas::etiquetas_de(&lista).into_iter().map(|nombre| {
        let pistas = crate::mias::canciones_de(&nombre);
        (nombre, pistas)
    });
    let fuera = reglas::Fuera { etiquetas: etiquetas.collect(), descargadas: crate::descargas::pistas() };
    reglas::lista(&motor.almacen()?.conn, &lista, &fuera, hoy())
}

impl cxx_qt::Initialize for qobject::Historia {
    fn initialize(self: Pin<&mut Self>) {
        if let Ok(mut qt) = QT.lock() {
            *qt = Some(self.qt_thread());
        }
        // El estado inicial (abre la historia en su hilo, no en el de Qt).
        enviar(|motor| motor.publicar_estado());
    }
}

impl qobject::Historia {
    /// Calcula en el hilo de la historia y publica el JSON en la propiedad de `pedido`, si sigue
    /// siendo la última petición de esa propiedad.
    fn pedir(mut self: Pin<&mut Self>, pedido: Pedido, calcular: impl FnOnce(&mut Motor) -> Result<Value, String> + Send + 'static) {
        use cxx_qt::CxxQtType;
        let indice = pedido as usize;
        let id = {
            let mut rust = self.as_mut().rust_mut();
            rust.peticiones[indice] += 1;
            rust.peticiones[indice]
        };
        let qt = self.qt_thread();
        enviar(move |motor| {
            let inicio = Instant::now();
            let resultado = calcular(motor);
            let tardanza = inicio.elapsed().as_millis();
            if tardanza > 150 {
                eprintln!("historia: consulta lenta ({tardanza} ms)");
            }
            let _ = qt.queue(move |mut historia| {
                if historia.peticiones[indice] != id {
                    return;
                }
                let valor = match resultado {
                    Ok(valor) => valor,
                    Err(error) => {
                        eprintln!("historia: {error}");
                        historia.as_mut().aviso(QString::from(&i18n::t("No se pudo leer la historia.")), true);
                        return;
                    }
                };
                let texto = QString::from(&valor.to_string());
                match pedido {
                    Pedido::Linea => historia.as_mut().set_linea_json(texto),
                    Pedido::Dia => historia.as_mut().set_dia_json(texto),
                    Pedido::Meses => historia.as_mut().set_meses_json(texto),
                    Pedido::ResumenMes => historia.as_mut().set_resumen_mes_json(texto),
                    Pedido::Patrones => historia.as_mut().set_patrones_json(texto),
                    Pedido::Hitos => historia.as_mut().set_hitos_json(texto),
                    Pedido::TuAno => historia.as_mut().set_tu_ano_json(texto),
                    Pedido::Artista => historia.as_mut().set_artist_info_json(texto),
                    Pedido::Pista => historia.as_mut().set_track_info_json(texto),
                    Pedido::Canciones => historia.as_mut().set_canciones_json(texto),
                    Pedido::Hoy => historia.as_mut().set_hoy_json(texto),
                    Pedido::Mezclas => historia.as_mut().set_mezclas_json(texto),
                    Pedido::Ficha => historia.as_mut().set_ficha_json(texto),
                    Pedido::Carrera => historia.as_mut().set_carrera_json(texto),
                    Pedido::Sellos => historia.as_mut().set_sellos_json(texto),
                    Pedido::Compara => historia.as_mut().set_compara_json(texto),
                    Pedido::Artistas => historia.as_mut().set_artistas_json(texto),
                    Pedido::Previa => historia.as_mut().set_previa_json(texto),
                    Pedido::Lista => historia.as_mut().lista_hecha(
                        QString::from(&valor["lista"].to_string()),
                        QString::from(&valor["pistas"].to_string()),
                        valor["total"].as_i64().unwrap_or(0) as i32,
                        QString::from(valor["para"].as_str().unwrap_or_default()),
                    ),
                    Pedido::Periodo => {
                        let titulo = QString::from(valor["titulo"].as_str().unwrap_or_default());
                        let pistas = QString::from(&valor["pistas"].to_string());
                        if valor["pistas"].as_array().is_some_and(|p| p.is_empty()) {
                            historia.as_mut().aviso(QString::from(&i18n::t("No hay canciones que se puedan reproducir en ese periodo.")), false);
                        } else {
                            historia.as_mut().tracks_ready(titulo, pistas);
                        }
                    }
                }
            });
        });
    }

    fn load_linea(self: Pin<&mut Self>, escala: &QString, fecha_iso: &QString, filtro_json: &QString) {
        let (escala, fecha, filtro) = (escala.to_string(), fecha_iso.to_string(), filtro_json.to_string());
        self.pedir(Pedido::Linea, move |motor| {
            let hoy = hoy();
            let mut cambio = false;
            if !demo_activa() {
                if let Ok(almacen) = motor.almacen() {
                    if almacen.carpeta_compartida().is_some() {
                        if let Ok(r) = almacen.sincronizar_carpeta() {
                            cambio = r.nuevas + r.fusionadas + r.borradas + r.notas > 0;
                        }
                    }
                }
            }
            if cambio {
                motor.publicar_estado();
            }
            analitica::linea(&motor.almacen()?.conn, &escala, &fecha, &filtro, hoy)
        });
    }

    fn load_dia(self: Pin<&mut Self>, fecha_iso: &QString) {
        let fecha = fecha_iso.to_string();
        self.pedir(Pedido::Dia, move |motor| {
            let hoy = hoy();
            analitica::dia(&motor.almacen()?.conn, &fecha, hoy)
        });
    }

    fn load_meses(self: Pin<&mut Self>, anio: i32) {
        self.pedir(Pedido::Meses, move |motor| {
            let hoy = hoy();
            let anio = if anio <= 0 { hoy.anio } else { anio };
            analitica::meses(&motor.almacen()?.conn, anio, hoy)
        });
    }

    fn load_resumen_mes(self: Pin<&mut Self>, anio_mes: &QString) {
        let clave = anio_mes.to_string();
        self.pedir(Pedido::ResumenMes, move |motor| resumen_mes(motor, &clave));
    }

    fn load_patrones(self: Pin<&mut Self>, rango: &QString) {
        let rango = rango.to_string();
        self.pedir(Pedido::Patrones, move |motor| {
            let hoy = hoy();
            analitica::patrones(&motor.almacen()?.conn, &rango, hoy)
        });
    }

    fn load_hitos(self: Pin<&mut Self>) {
        self.pedir(Pedido::Hitos, move |motor| {
            let hoy = hoy();
            analitica::hitos(&motor.almacen()?.conn, hoy)
        });
    }

    fn load_tu_ano(self: Pin<&mut Self>, anio: i32) {
        self.pedir(Pedido::TuAno, move |motor| {
            let hoy = hoy();
            let anio = if anio <= 0 { hoy.anio } else { anio };
            let almacen = motor.almacen()?;
            let listenbrainz = almacen.estado(&format!("lb:yim:{anio}")).and_then(|t| serde_json::from_str(&t).ok());
            analitica::tu_ano(&almacen.conn, anio, hoy, listenbrainz)
        });
    }

    fn request_period_tracks(self: Pin<&mut Self>, tipo: &QString, clave: &QString) {
        let (tipo, clave) = (tipo.to_string(), clave.to_string());
        self.pedir(Pedido::Periodo, move |motor| {
            let hoy = hoy();
            let (titulo, pistas) = analitica::pistas_periodo(&motor.almacen()?.conn, &tipo, &clave, hoy)?;
            Ok(json!({ "titulo": titulo, "pistas": pistas }))
        });
    }

    fn sync_now(self: Pin<&mut Self>) {
        sincronizar(true);
    }

    fn sync_folder_now(self: Pin<&mut Self>) {
        sincronizar_solo_carpeta();
    }

    fn set_sync_folder(self: Pin<&mut Self>, ruta: &QString) {
        set_carpeta_compartida(&ruta.to_string(), true);
    }

    fn import_file(self: Pin<&mut Self>, ruta: &QString) {
        importar(ruta_local(&ruta.to_string()));
    }

    fn export_history(self: Pin<&mut Self>, ruta: &QString, formato: &QString) {
        let ruta = ruta_local(&ruta.to_string());
        let formato = if formato.to_string() == "csv" { "csv" } else { "json" };
        enviar(move |motor| {
            let resultado = motor.almacen().and_then(|almacen| analitica::exportar(&almacen.conn, &ruta, formato));
            match resultado {
                Ok(n) => avisar(i18n::tf("Historia exportada: {0} escuchas en {1}.", &[&tiempo::miles(n as i64), &ruta.display().to_string()]), false),
                Err(error) => avisar(error, true),
            }
        });
    }

    fn save_month_note(self: Pin<&mut Self>, anio_mes: &QString, nota: &QString) {
        let (clave, texto) = (anio_mes.to_string(), nota.to_string());
        if Fecha::parse(&clave).is_none() {
            return;
        }
        enviar(move |motor| match motor.almacen().and_then(|almacen| almacen.guardar_nota(&clave, &texto)) {
            Ok(()) => avisar(i18n::t("Nota guardada."), false),
            Err(error) => avisar(error, true),
        });
    }

    fn poner_incognito(mut self: Pin<&mut Self>, activo: bool) {
        use cxx_qt::CxxQtType;
        if self.incognito != activo {
            self.as_mut().rust_mut().incognito = activo;
            self.as_mut().incognito_changed();
        }
    }

    fn poner_enabled(mut self: Pin<&mut Self>, activo: bool) {
        use cxx_qt::CxxQtType;
        if self.enabled != activo {
            self.as_mut().rust_mut().enabled = activo;
            self.as_mut().enabled_changed();
        }
    }

    fn set_incognito(self: Pin<&mut Self>, activo: bool) {
        INCOGNITO.store(activo, Ordering::Relaxed);
        self.poner_incognito(activo);
        enviar(|motor| motor.publicar_estado());
    }

    fn set_enabled(self: Pin<&mut Self>, activo: bool) {
        ACTIVA.store(activo, Ordering::Relaxed);
        self.poner_enabled(activo);
        enviar(|motor| motor.publicar_estado());
    }

    fn load_canciones(self: Pin<&mut Self>, busca: &QString, orden: &QString) {
        let (busca, orden) = (busca.to_string(), orden.to_string());
        self.pedir(Pedido::Canciones, move |motor| analitica::canciones(&motor.almacen()?.conn, &busca, &orden, MAX_CANCIONES));
    }

    fn load_hoy(self: Pin<&mut Self>) {
        self.pedir(Pedido::Hoy, |motor| analitica::portada(&motor.almacen()?.conn, hoy()));
    }

    fn load_mezclas(self: Pin<&mut Self>) {
        self.pedir(Pedido::Mezclas, |motor| {
            let ahora = tiempo::ahora();
            let hora = tiempo::local(ahora, tiempo::desfase_local(ahora)).hora;
            analitica::mezclas(&motor.almacen()?.conn, hoy(), hora)
        });
    }

    fn load_artistas(self: Pin<&mut Self>) {
        self.pedir(Pedido::Artistas, |motor| analitica::artistas(&motor.almacen()?.conn));
    }

    fn load_previa(self: Pin<&mut Self>, lista: &QString) {
        let lista = lista.to_string();
        self.pedir(Pedido::Previa, move |motor| {
            let (total, pistas) = lista_con_reglas(motor, &lista)?;
            Ok(json!({ "de": lista, "total": total, "entran": pistas.len(), "pistas": &pistas[..pistas.len().min(8)] }))
        });
    }

    fn load_lista(self: Pin<&mut Self>, lista: &QString, para: &QString) {
        let (lista, para) = (lista.to_string(), para.to_string());
        self.pedir(Pedido::Lista, move |motor| {
            let (total, pistas) = lista_con_reglas(motor, &lista)?;
            let lista: Value = serde_json::from_str(&lista).unwrap_or_default();
            Ok(json!({ "lista": lista, "pistas": pistas, "total": total, "para": para }))
        });
    }

    fn load_ficha(self: Pin<&mut Self>, que: &QString, video_id: &QString, artista: &QString, titulo: &QString) {
        let (que, video_id, artista, titulo) = (que.to_string(), video_id.to_string(), artista.to_string(), titulo.to_string());
        self.pedir(Pedido::Ficha, move |motor| analitica::ficha(&motor.almacen()?.conn, &que, &video_id, &artista, &titulo, hoy()));
    }

    fn load_carrera(self: Pin<&mut Self>, anio: i32) {
        self.pedir(Pedido::Carrera, move |motor| {
            let hoy = hoy();
            analitica::carrera(&motor.almacen()?.conn, if anio > 0 { anio } else { hoy.anio }, hoy)
        });
    }

    fn load_sellos(self: Pin<&mut Self>) {
        self.pedir(Pedido::Sellos, |motor| analitica::sellos(&motor.almacen()?.conn, hoy()));
    }

    fn load_compara(self: Pin<&mut Self>, a: &QString, b: &QString) {
        let (a, b) = (a.to_string(), b.to_string());
        self.pedir(Pedido::Compara, move |motor| analitica::comparar(&motor.almacen()?.conn, &a, &b, hoy()));
    }

    fn set_muestra(self: Pin<&mut Self>, activa: bool) {
        MUESTRA.store(activa, Ordering::Relaxed);
    }

    fn lookup_artist(self: Pin<&mut Self>, artista: &QString) {
        let artista = artista.to_string();
        self.pedir(Pedido::Artista, move |motor| {
            let hoy = hoy();
            analitica::info_artista(&motor.almacen()?.conn, &artista, hoy)
        });
    }

    fn lookup_track(self: Pin<&mut Self>, video_id: &QString, artista: &QString, titulo: &QString) {
        let (video_id, artista, titulo) = (video_id.to_string(), artista.to_string(), titulo.to_string());
        self.pedir(Pedido::Pista, move |motor| analitica::info_pista(&motor.almacen()?.conn, &video_id, &artista, &titulo));
    }

    fn remove_listen(self: Pin<&mut Self>, id: i64, tambien_ytm: bool) {
        enviar(move |motor| {
            match motor.almacen().and_then(|almacen| almacen.borrar(id)) {
                Ok(token) => {
                    match token.filter(|_| tambien_ytm && !demo_activa()) {
                        Some(token) => {
                            let _ = thread::Builder::new().name("historia-red".to_owned()).spawn(move || {
                                match crate::ytm::remove_history(&token) {
                                    Ok(()) => avisar(i18n::t("Escucha quitada aquí y en YouTube Music."), false),
                                    Err(error) => avisar(i18n::tf("Quitada de la historia, pero no de YouTube Music: {0}", &[&error]), true),
                                }
                            });
                        }
                        None => avisar(i18n::t("Escucha quitada."), false),
                    }
                }
                Err(error) => avisar(error, true),
            }
            motor.publicar_estado();
        });
    }
}

/// Recopilación de un mes: la de un mes cerrado se guarda hecha y se abre al instante.
fn resumen_mes(motor: &mut Motor, clave: &str) -> Result<Value, String> {
    let hoy = hoy();
    let almacen = motor.almacen()?;
    let base = Fecha::parse(clave).unwrap_or(hoy);
    let clave_resumen = format!("mes:{}", base.clave_mes());
    let cerrado = base.fin_mes() < hoy;
    if cerrado {
        // Lleva textos: si se guardó en otro idioma, se hace otra vez.
        let guardado = almacen.resumen_guardado(&clave_resumen).and_then(|t| serde_json::from_str::<Value>(&t).ok());
        if let Some(valor) = guardado.filter(|valor| valor["idioma"].as_str().unwrap_or("es") == i18n::code()) {
            return Ok(valor);
        }
    }
    let mut valor = analitica::resumen_mes(&almacen.conn, &base.clave_mes(), hoy)?;
    if cerrado {
        valor["idioma"] = json!(i18n::code());
        almacen.guardar_resumen(&clave_resumen, &valor.to_string())?;
    }
    Ok(valor)
}

// ---------------------------------------------------------------------------------------------
// Sonda

fn medir<T>(nombre: &str, f: impl FnOnce() -> Result<T, String>) -> Option<T> {
    let inicio = Instant::now();
    let resultado = f();
    let ms = inicio.elapsed().as_secs_f64() * 1000.0;
    match resultado {
        Ok(valor) => {
            println!("{nombre}: {ms:.1} ms");
            Some(valor)
        }
        Err(error) => {
            println!("{nombre}: ERROR {error} ({ms:.1} ms)");
            None
        }
    }
}

/// `--probe historia [archivo|carga]`: prueba el motor en una carpeta temporal propia (nunca en
/// la historia del propietario). Sin argumento, con los datos de demostración; con `carga`,
/// además unas 100 000 escuchas en años anteriores; con un archivo, lo importa.
/// Imprime tiempos y tamaños y borra la carpeta al acabar.
pub fn sonda(archivo: &str) {
    let dir = std::env::temp_dir().join(format!("musicplayer-sonda-historia-{}", std::process::id()));
    let _ = std::fs::remove_dir_all(&dir);
    let Some(mut almacen) = medir("abrir", || Almacen::abrir(&dir)) else { return };
    let hoy = if archivo.is_empty() || archivo == "carga" {
        let Some(crudas) = medir("generar demostración", || demo::generar(&mut almacen)) else { return };
        println!("crudas {crudas} → escuchas {}", almacen.total_escuchas());
        if archivo == "carga" {
            // Unas 100 000 escuchas más, en años anteriores.
            let Some(mas) = medir("generar carga", || demo::generar_carga(&mut almacen, 16)) else { return };
            println!("crudas {mas} más → escuchas {}", almacen.total_escuchas());
        }
        demo::HOY
    } else {
        let ruta = ruta_local(archivo);
        let mut nuevas = 0;
        let lectura = medir("importar", || {
            takeout::importar_archivo(&ruta, &mut |lote| {
                nuevas += almacen.importar(lote)?.nuevas;
                Ok(())
            })
        });
        if let Some(lectura) = lectura {
            println!(
                "formato «{}»: {} leídas, {} aceptadas, {} descartadas, {nuevas} escuchas nuevas",
                lectura.formato, lectura.leidas, lectura.aceptadas, lectura.descartadas
            );
        }
        analitica::hoy()
    };
    let conn = &almacen.conn;
    let mes = hoy.inicio_mes().sumar_meses(-1).clave_mes();
    let tamano = |v: &Value| v.to_string().len();
    if let Some(v) = medir(&format!("resumen del mes {mes}"), || analitica::resumen_mes(conn, &mes, hoy)) {
        println!(
            "  {} KB · {} escuchas · obsesión {} · descubrimiento {}",
            tamano(&v) / 1024,
            v["totales"]["escuchas"],
            v["obsesion"]["title"],
            v["descubrimiento"]["artist"]
        );
    }
    for escala in ["ano", "mes", "semana", "dia"] {
        if let Some(v) = medir(&format!("línea ({escala})"), || analitica::linea(conn, escala, &hoy.iso(), "", hoy)) {
            println!("  {} KB · {} puntos · {} sesiones", tamano(&v) / 1024, v["puntos"].as_array().map_or(0, Vec::len), v["sesiones"].as_array().map_or(0, Vec::len));
        }
    }
    if let Some(v) = medir("meses del año", || analitica::meses(conn, hoy.anio, hoy)) {
        println!("  {} KB", tamano(&v) / 1024);
    }
    if let Some(v) = medir("patrones del año", || analitica::patrones(conn, &format!("ano:{}", hoy.anio), hoy)) {
        println!("  {} KB · perfil {} · racha máxima {}", tamano(&v) / 1024, v["diversidad"]["perfil"], v["rachas"]["maxima"]);
    }
    if let Some(v) = medir("hitos", || analitica::hitos(conn, hoy)) {
        println!("  {} hitos · tal día como hoy {}", v["hitos"].as_array().map_or(0, Vec::len), v["talDiaComoHoy"].as_array().map_or(0, Vec::len));
    }
    if let Some(v) = medir("tu año", || analitica::tu_ano(conn, hoy.anio, hoy, None)) {
        println!("  {} paradas · {} pistas", v["paradas"].as_array().map_or(0, Vec::len), v["pistas"].as_array().map_or(0, Vec::len));
    }
    let exportado = dir.join("exportacion.csv");
    medir("hoy", || analitica::portada(conn, hoy));
    medir("mezclas", || analitica::mezclas(conn, hoy, 21));
    medir("artistas", || analitica::artistas(conn));
    let reglas = json!({ "orden": "azar", "tope": 50, "reglas": [
        { "que": "veces", "modo": "mas", "n": 10 }, { "que": "ultima", "modo": "no", "n": 3, "unidad": "meses" },
        { "que": "idioma", "valor": "japones" }, { "que": "hora", "valor": "noche" }, { "que": "epoca", "valor": "ano-pasado" }] });
    let lista: analitica::reglas::Lista = serde_json::from_value(reglas).unwrap_or_default();
    if let Some((total, pistas)) = medir("lista con cinco reglas", || analitica::reglas::lista(conn, &lista, &Default::default(), hoy)) {
        println!("  {total} canciones, {} en la lista", pistas.len());
    }
    medir("ficha de un artista", || analitica::ficha(conn, "artist", "", "YOASOBI", "", hoy));
    medir("carrera del año", || analitica::carrera(conn, hoy.anio, hoy));
    medir("sellos", || analitica::sellos(conn, hoy));
    medir("comparar dos años", || analitica::comparar(conn, &(hoy.anio - 1).to_string(), &hoy.anio.to_string(), hoy));
    if let Some(n) = medir("exportar CSV", || analitica::exportar(conn, &exportado, "csv")) {
        println!("  {n} filas, {} KB", std::fs::metadata(&exportado).map_or(0, |m| m.len()) / 1024);
    }
    let antes = almacen.total_escuchas();
    if let Some(leidas) = medir("reconstruir desde los diarios", || almacen.reconstruir()) {
        println!("  {leidas} crudas → {} escuchas (antes {antes})", almacen.total_escuchas());
    }
    let _ = almacen.conn.execute_batch("PRAGMA wal_checkpoint(TRUNCATE);");
    let mut disco = 0;
    for entrada in std::fs::read_dir(&dir).into_iter().flatten().flatten() {
        let tamano = entrada.metadata().map_or(0, |m| m.len());
        disco += tamano;
        println!("  {}: {} KB", entrada.file_name().to_string_lossy(), tamano / 1024);
    }
    println!("en disco: {} KB ({})", disco / 1024, dir.display());
    drop(almacen);
    let _ = std::fs::remove_dir_all(&dir);
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn escucha_local_con_contexto() {
        let pista = plugins::Track {
            title: "Lemon".into(),
            artist: "Kenshi Yonezu".into(),
            video_id: "v".into(),
            duration: 255.0,
            contexto: "album".into(),
            contexto_id: "MPRE".into(),
            ..plugins::Track::default()
        };
        let e = escucha_local(&pista, 1_000, true, 140, "mac-1");
        assert_eq!(e.uid, "L:mac-1:1000:v");
        assert!(e.saltada && e.completada, "saltada tras la mitad cuenta como completa");
        let e = escucha_local(&pista, 1_000, true, 20, "mac-1");
        assert!(!e.completada);
        assert_eq!((e.contexto.as_str(), e.contexto_id.as_str()), ("album", "MPRE"));
    }

    #[test]
    fn rutas_de_qml() {
        assert_eq!(ruta_local("file:///tmp/mi%20takeout.zip"), PathBuf::from("/tmp/mi takeout.zip"));
        assert_eq!(ruta_local("/tmp/a.json"), PathBuf::from("/tmp/a.json"));
        // macOS (Google Drive en CloudStorage con espacios y barra final).
        assert_eq!(
            normalizar_ruta_para("file:///Users/carlos/Library/CloudStorage/GoogleDrive-c@gmail.com/Mi%20unidad/Historia/", false),
            "/Users/carlos/Library/CloudStorage/GoogleDrive-c@gmail.com/Mi unidad/Historia"
        );
        // Windows: unidad de Google Drive (`G:\Mi unidad\Historia`) y ruta UNC.
        assert_eq!(normalizar_ruta_para("file:///G:/Mi%20unidad/Historia/", true), "G:\\Mi unidad\\Historia");
        assert_eq!(normalizar_ruta_para("file:///G:/", true), "G:\\");
        assert_eq!(normalizar_ruta_para("file://nas/Musica/Historia/", true), "\\\\nas\\Musica\\Historia");
        // Ruta normal con `%` literal (no es URL `file://`): no se altera.
        assert_eq!(normalizar_ruta_para("/tmp/100% musica", false), "/tmp/100% musica");
        assert_eq!(normalizar_ruta_para("   ", false), "");
    }
}
