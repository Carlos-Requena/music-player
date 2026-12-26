//! Reproductor expuesto a QML como singleton `Player`.
//!
//! Mantiene la cola, ordena a mpv qué cargar y publica el estado (posición, pista
//! actual, letra) como propiedades. La red y mpv trabajan en hilos propios y
//! devuelven sus resultados al hilo de Qt con `qt_thread().queue`.

use std::{
    collections::{HashMap, HashSet, VecDeque},
    pin::Pin,
    sync::{Condvar, LazyLock, Mutex},
    thread,
    time::{Duration, Instant},
};

use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::QString;
use serde::Deserialize;

use crate::{
    analisis::{self, Cruce},
    audio::{self, Crossfade, Event, Mpv},
    dj, history, lyrics, plugins,
    reanudar::{self, Cola, Modo, Momento, Parecidas},
    rechazadas,
    resolver, salidas, sonido,
    ytm::{self, Item, Track},
};

/// Canciones que deben quedar detrás de la que suena antes de pedir más a la radio.
const RADIO_MARGIN: usize = 5;
/// Lo mismo para seguir con algo parecido al acabar un disco o una lista: se pide al entrar en la
/// penúltima, para que la primera llegue a tiempo de empalmar.
const PARECIDAS_MARGIN: usize = 1;
/// Peticiones seguidas que pueden traer solo canciones ya puestas antes de dejarlo.
const RADIO_VACIAS: u8 = 3;
/// Segundos antes del final de la última en que se vuelve a pedir música si la primera vez falló.
///
/// Todos estos plazos son segundos de reloj: con otra velocidad se comparan con `quedan`, no con la diferencia
/// de posiciones, que son segundos de canción.
const ULTIMO_INTENTO: f64 = 45.0;
/// Segundos antes del final en que la siguiente se deja lista en mpv para empalmar sin hueco. Antes
/// no: así casi ningún cambio de la cola obliga a rehacerlo.
const EMPALME: f64 = 20.0;
/// Segundos que tarda en apagarse el sonido al acabar el temporizador.
const DESVANECE: f64 = 8.0;
/// Lo que el motor de relevo se abre por delante de la que suena, para que le dé tiempo a llenar:
/// esperar es exacto y adelantarse no.
const VENTAJA: f64 = 0.2;
/// Lo mismo cuando ya está abierto y solo tiene que saltar.
const VENTAJA_SALTO: f64 = 0.15;
/// Desfase (s) con el que ya no se oye el relevo.
const A_LA_PAR: f64 = 0.02;
/// Con menos que esto por sonar no se releva: se cruzaría con preparar la siguiente.
const RELEVO_MINIMO: f64 = 45.0;
/// Segundos antes de un fundido en que se arranca el segundo motor.
const RESERVA: f64 = 8.0;
/// Segundos que lleva sonando una canción cuando se baja entera para analizarla: antes puede ser que se pase.
const ADELANTA: f64 = 10.0;
/// Lo que la siguiente tiene que llevar siendo la misma para bajarla antes de que le toque.
const QUIETA: Duration = Duration::from_secs(6);
/// Con menos que esto por sonar, el DJ ya no toca la cola: el empalme (`EMPALME`) y el fundido la dan por hecha.
const ASENTADA: f64 = 35.0;
/// Cada cuántos segundos de música se apunta la posición, por si la app no se cierra bien.
const APUNTA: f64 = 10.0;

/// Al acabar la cola sigue con algo parecido (opción `alAcabar`).
static SEGUIR: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(true);

pub fn set_seguir(valor: &str) {
    SEGUIR.store(valor != "parar", std::sync::atomic::Ordering::Relaxed);
}

fn seguir() -> bool {
    SEGUIR.load(std::sync::atomic::Ordering::Relaxed)
}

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
        #[qproperty(bool, playing)]
        #[qproperty(bool, loading)]
        #[qproperty(f64, position)]
        #[qproperty(f64, duration)]
        #[qproperty(QString, title)]
        #[qproperty(QString, artist)]
        #[qproperty(QString, thumb)]
        #[qproperty(i32, index)]
        #[qproperty(QString, queue)]
        /// Letras encontradas para la pista que suena, de mejor a peor (JSON de
        /// `[lyrics::Found]`): la interfaz elige cuál mostrar.
        #[qproperty(QString, lyrics)]
        #[qproperty(QString, error)]
        #[qproperty(f64, volume)]
        /// Formato real de lo que suena, p. ej. «Opus · 152 kbps».
        #[qproperty(QString, calidad)]
        /// Al acabar la cola vuelve a empezar.
        #[qproperty(bool, repetir)]
        /// Repite la canción que suena (mpv `loop-file`).
        #[qproperty(bool, repetir_una)]
        /// Lista temporal (JSON de `[ytm::Track]`): canciones sueltas reunidas a mano.
        #[qproperty(QString, temporal)]
        /// Carátula animada de Apple Music de lo que suena (URL `file://` de un MP4 en caché) o
        /// vacío si no tiene o no se ha pedido (`buscar_animada`).
        #[qproperty(QString, animada)]
        /// La radio está pidiendo más canciones (la cola lo enseña con una fila discreta).
        #[qproperty(bool, radio_loading)]
        /// Nivel del audio que suena (0–1), solo mientras lo pide `medir_nivel`; si no, 0.
        #[qproperty(f64, nivel)]
        /// Sin sonido, conservando el volumen.
        #[qproperty(bool, mudo)]
        /// Temporizador de apagado: los minutos elegidos, «cancion» (al acabar la que suena) o vacío.
        #[qproperty(QString, temporizador)]
        /// Minutos que le quedan (0 si no cuenta minutos).
        #[qproperty(i32, temporizador_resta)]
        /// Sitio de la cola donde empieza lo añadido al acabar lo elegido (-1, nada) y la canción a la
        /// que se parece.
        #[qproperty(i32, parecidas_desde)]
        #[qproperty(QString, parecidas_a)]
        /// Velocidad (0,5–2) y tono (−6…+6 semitonos) de lo que suena (`pon_ritmo`). De la sesión.
        #[qproperty(f64, velocidad)]
        #[qproperty(i32, tono)]
        /// El camino del sonido (JSON de `sonido::Camino`), según se pide con `mira_sonido`.
        #[qproperty(QString, sonido)]
        /// El DJ está buscando qué meter.
        #[qproperty(bool, dj_loading)]
        /// Se acaba de encender o cambiar y aún no ha puesto la primera.
        #[qproperty(bool, dj_pedido)]
        /// Salidas de audio (JSON de `[salidas::Fila]`); la primera, la del sistema.
        #[qproperty(QString, salidas)]
        /// Hay una cola anterior a la que volver.
        #[qproperty(bool, hay_anterior)]
        /// Forma de la canción que suena (JSON de `analisis::TRAMOS` alturas de 0 a 100), o vacío si no se sabe.
        #[qproperty(QString, forma)]
        type Player = super::PlayerRust;

        /// Reproduce un elemento del catálogo (JSON de `ytm::Item`): una canción con
        /// su radio, o un álbum o playlist completos.
        #[qinvokable]
        fn play_item(self: Pin<&mut Player>, item: &QString);

        /// Reproduce una lista de pistas (JSON de `[ytm::Track]`) desde `index`; con
        /// `shuffle` la baraja antes y empieza por la primera.
        #[qinvokable]
        fn play_tracks(self: Pin<&mut Player>, tracks: &QString, index: i32, shuffle: bool);

        /// Salta a la pista `index` de la cola.
        #[qinvokable]
        fn play_index(self: Pin<&mut Player>, index: i32);

        /// Busca la carátula animada de lo que suena (ver `animada.rs`) y la publica en
        /// `animada` cuando llega. Solo la pide «Sonando», con la opción activada.
        #[qinvokable]
        fn buscar_animada(self: Pin<&mut Player>);

        /// Alterna reproducción y pausa.
        #[qinvokable]
        fn toggle(self: Pin<&mut Player>);

        /// Salta a la pista siguiente de la cola (lo pide el usuario: termina con `saltada`).
        #[qinvokable]
        fn next(self: Pin<&mut Player>);

        /// El usuario ha pasado a la siguiente (no cuando una pista termina sola).
        #[qsignal]
        fn saltada(self: Pin<&mut Player>);

        /// Aviso breve para el usuario; `mal`, si algo no ha podido ser.
        #[qsignal]
        fn aviso(self: Pin<&mut Player>, mensaje: QString, mal: bool);

        /// Se ha barajado lo que queda de la cola (la lista lo enseña: «aleatorio que se ve»).
        #[qsignal]
        fn barajada(self: Pin<&mut Player>);

        /// Empieza a sonar una canción que ha metido el DJ (JSON de `ytm::Track`, con `invitada`).
        #[qsignal]
        fn pincha(self: Pin<&mut Player>, pista: QString);

        /// Cambia la velocidad y el tono de todo lo que suene hasta cerrar la app.
        #[qinvokable]
        fn pon_ritmo(self: Pin<&mut Player>, velocidad: f64, tono: i32);

        /// Pone al día los botones de la barra de tareas de Windows: si lo que suena gusta y si se puede cambiar.
        #[qinvokable]
        fn barra_de_tareas(self: Pin<&mut Player>, gusta: bool, puede_gustar: bool);

        /// Han pulsado «Me gusta» en la barra de tareas.
        #[qsignal]
        fn gustar_pedido(self: Pin<&mut Player>);

        /// Pregunta a mpv qué le está haciendo a la canción; llega en `sonido`. No deja nada en marcha.
        #[qinvokable]
        fn mira_sonido(self: Pin<&mut Player>);

        /// Aplica las opciones `dj` y `djCada`: quita las suyas que no han sonado y, si sigue encendido, pone otras.
        #[qinvokable]
        fn aplica_dj(self: Pin<&mut Player>);

        /// Vuelve al inicio de la pista o a la anterior si acaba de empezar.
        #[qinvokable]
        fn previous(self: Pin<&mut Player>);

        /// Mueve la posición a `seconds`.
        #[qinvokable]
        fn seek(self: Pin<&mut Player>, seconds: f64);

        /// Prepara un elemento para que suene al instante si se elige: resuelve su
        /// audio (y, si es un álbum o playlist, su cola) en segundo plano.
        #[qinvokable]
        fn prefetch_item(self: &Player, item: &QString);

        /// Arranca el motor de audio antes del primer clic.
        #[qinvokable]
        fn warm_up(self: Pin<&mut Player>);

        /// Activa o desactiva los controles multimedia del sistema según los plugins.
        #[qinvokable]
        fn apply_media_controls(self: Pin<&mut Player>);

        /// Reinicia el motor de audio (p. ej. tras iniciar o cerrar sesión, para que el
        /// gancho de yt-dlp de mpv use las cookies nuevas). Corta lo que esté sonando.
        #[qinvokable]
        fn restart_engine(self: Pin<&mut Player>);

        /// Vuelve a aplicar el ecualizador y el amplificador (tras cambiarlos en Opciones).
        #[qinvokable]
        fn apply_effects(self: Pin<&mut Player>);

        /// Deja en la cola solo la que suena, que sigue sonando.
        #[qinvokable]
        fn vaciar_cola(self: Pin<&mut Player>);

        /// Devuelve lo que quitó `vaciar_cola`, alrededor de lo que suene ahora.
        #[qinvokable]
        fn deshacer_vaciado(self: Pin<&mut Player>);

        /// Vuelve a la cola que había antes de elegir otra cosa, a su canción y su segundo; la de ahora
        /// pasa a ser la anterior.
        #[qinvokable]
        fn volver_a_la_anterior(self: Pin<&mut Player>);

        /// Pasa a la salida de audio elegida en Opciones (`salida`), con su ecualizador.
        #[qinvokable]
        fn aplica_salida(self: Pin<&mut Player>);

        /// Aplica la opción `alAcabar`: pide ya lo parecido, o quita lo que aún no ha sonado.
        #[qinvokable]
        fn aplica_al_acabar(self: Pin<&mut Player>);

        /// Empieza o deja de medir el nivel del audio (`nivel`): la respiración del modo Zen lo
        /// pide solo mientras respira, para no mandar nada por el socket de mpv el resto del tiempo.
        #[qinvokable]
        fn medir_nivel(self: Pin<&mut Player>, on: bool);

        /// Cambia el volumen (0–100).
        #[qinvokable]
        fn change_volume(self: Pin<&mut Player>, volume: f64);

        /// Silencia o devuelve el sonido.
        #[qinvokable]
        fn alternar_mudo(self: Pin<&mut Player>);

        /// Pone el temporizador de apagado: minutos, «cancion» (al acabar la que suena) o vacío para
        /// quitarlo.
        #[qinvokable]
        fn poner_temporizador(self: Pin<&mut Player>, valor: &QString);

        /// Resuelve de antemano las primeras `count` pistas de una lista (JSON de
        /// `[ytm::Track]` o de `[ytm::Item]`), para que suenen al instante al elegirlas.
        #[qinvokable]
        fn prefetch_tracks(self: &Player, tracks: &QString, count: i32);

        /// Añade a la lista temporal una canción, o todas las de un álbum o playlist
        /// (JSON de `ytm::Item` o de `ytm::Track`).
        #[qinvokable]
        fn add_to_temporal(self: Pin<&mut Player>, item: &QString);

        /// Quita de la lista temporal la pista `index`.
        #[qinvokable]
        fn remove_from_temporal(self: Pin<&mut Player>, index: i32);

        /// Vacía la lista temporal.
        #[qinvokable]
        fn clear_temporal(self: Pin<&mut Player>);

        /// Pasa al siguiente modo de repetición, como en cualquier reproductor:
        /// desactivada → repetir la cola → repetir la canción → desactivada.
        #[qinvokable]
        fn cycle_repeat(self: Pin<&mut Player>);

        /// Reproduce la lista temporal desde `index`, en bucle.
        #[qinvokable]
        fn play_temporal(self: Pin<&mut Player>, index: i32);

        /// Pone una canción, o todas las de un álbum o playlist, justo detrás de la que suena
        /// (con `next`) o al final de la cola. Sin nada sonando, empiezan a sonar.
        #[qinvokable]
        fn enqueue(self: Pin<&mut Player>, item: &QString, next: bool);

        /// Como `enqueue`, con varias pistas (JSON de `[ytm::Track]`), en su orden.
        #[qinvokable]
        fn enqueue_tracks(self: Pin<&mut Player>, tracks: &QString, next: bool);

        /// Añade varias pistas (JSON de `[ytm::Track]`) a la lista temporal.
        #[qinvokable]
        fn add_tracks_to_temporal(self: Pin<&mut Player>, tracks: &QString);

        /// Mueve la pista `from` de la cola a la posición `to`; la que suena sigue sonando.
        #[qinvokable]
        fn move_in_queue(self: Pin<&mut Player>, from: i32, to: i32);

        /// Quita de la cola la pista `index` (no la que suena).
        #[qinvokable]
        fn remove_from_queue(self: Pin<&mut Player>, index: i32);

        /// Quita de lo que queda de la cola la canción `video_id` y, si es la que suena, pasa a la
        /// siguiente («No me gusta»).
        #[qinvokable]
        fn descarta(self: Pin<&mut Player>, video_id: &QString);

        /// Baraja lo que aún no ha sonado de la cola, esté antes o después de la que suena, que sigue
        /// sonando (`baraja_cola`).
        #[qinvokable]
        fn shuffle_queue(self: Pin<&mut Player>);
    }

    impl cxx_qt::Threading for Player {}
}

pub struct PlayerRust {
    playing: bool,
    loading: bool,
    position: f64,
    duration: f64,
    title: QString,
    artist: QString,
    thumb: QString,
    index: i32,
    queue: QString,
    lyrics: QString,
    error: QString,
    volume: f64,

    /// Letras que han llegado para la pista que suena (cada fuente responde por su cuenta).
    lyrics_found: Vec<lyrics::Found>,
    /// Cambia con cada petición de letra; descarta las respuestas de la anterior.
    lyrics_token: u64,
    /// La próxima carga no pide la letra: la pedirá la cola al llegar, con el artista limpio y la
    /// duración (ver `play_item`).
    defer_lyrics: bool,

    mpv: Option<Mpv>,
    tracks: Vec<Track>,
    /// Cambia con cada petición de reproducción; descarta respuestas de red obsoletas.
    request: u64,
    /// Pista que ya se reintentó tras un fallo, para no reintentar en bucle.
    retried: Option<usize>,
    /// Pista para la que ya se pidió otra URL porque YouTube rechazó la primera.
    otra_url: Option<String>,
    /// Cambia con cada carga; descarta resoluciones que llegan para una pista anterior.
    load_token: u64,
    /// Momento del último clic o salto, para medir cuánto tarda en sonar.
    load_started: Option<Instant>,
    /// La carga en curso usa una URL ya resuelta (no el gancho de yt-dlp de mpv).
    via_stream: bool,
    /// Controles multimedia del sistema (Centro de control / MPRIS).
    media: Option<souvlaki::MediaControls>,
    /// Ya se avisó a los plugins de la pista que se está cargando.
    announced: bool,
    /// Última pausa que informó mpv.
    mpv_paused: bool,
    calidad: QString,
    codec: String,
    kbps: f64,
    repetir: bool,
    repetir_una: bool,
    temporal: QString,
    animada: QString,
    /// Continuación de la radio que suena: al quedar `RADIO_MARGIN` canciones, trae más.
    radio_more: Option<String>,
    /// Ya se están pidiendo más canciones de la radio.
    radio_loading: bool,
    /// Páginas de radio seguidas sin ninguna canción nueva.
    radio_vacias: u8,
    /// Cambia con cada petición de música; descarta la que ya no hace falta.
    radio_token: u64,
    /// Continuación de la lista elegida, si no ha llegado entera: es suya, no algo parecido.
    resto: Option<String>,
    resto_cargando: bool,
    /// Se barajó antes de tener la lista entera: lo que falta entra mezclado.
    resto_mezclado: bool,
    /// La cola de la canción que suena aún no ha llegado: no hay que buscarle otra.
    cola_pendiente: bool,
    /// Lo añadido al acabar lo elegido (`parecidas_desde` y `parecidas_a` son su copia para QML).
    parecidas: Option<Parecidas>,
    parecidas_desde: i32,
    parecidas_a: QString,
    velocidad: f64,
    tono: i32,
    /// Se sabe que mpv puede cambiar el tono.
    tono_visto: bool,
    sonido: QString,
    /// Lo que va contestando mpv a `mira_sonido`, y cuánto falta.
    respuestas: (Vec<serde_json::Value>, usize),
    dj_loading: bool,
    dj_pedido: bool,
    /// Cambia con cada búsqueda del DJ y cuando lo que venga ya no vale.
    dj_token: u64,
    /// Canciones tras las que el DJ no pone nada: se quitó la que había.
    vetadas: HashSet<String>,
    /// Tras estas no ha encontrado qué poner; se vuelve a intentar en la próxima canción.
    dj_nada: HashSet<String>,
    /// La cola se acabó con más música en camino: suena al llegar.
    espera_mas: bool,
    /// `load_token` de la última pista en la que se hizo el último intento (`ULTIMO_INTENTO`).
    ultimo_intento: u64,
    salidas: QString,
    hay_anterior: bool,
    /// La que suena, para guardarla al acabar: entonces la cola ya puede ser otra.
    oyendo: Option<Track>,
    /// La cola que había antes de elegir otra cosa.
    anterior: Option<Dejada>,
    /// Lo que quitó `vaciar_cola`.
    vaciada: Option<Dejada>,
    /// La cola se vació a propósito: no se llena sola hasta que la canción está por acabar.
    quieta: bool,
    /// La salida que tienen los motores (`salidas::efectiva`).
    salida_puesta: String,
    /// mpv suena en silencio porque no pudo abrir ninguna salida.
    sin_salida: bool,
    nivel: f64,
    /// La interfaz pidió el nivel (`medir_nivel`): se vuelve a pedir si mpv arranca después.
    nivel_on: bool,
    /// Cambia con cada pista o búsqueda de carátula animada; descarta las respuestas viejas.
    animada_token: u64,
    /// Pista (título, artista y `video_id`) cuya carátula animada ya se pidió.
    animada_pedida: Option<(String, String, String)>,
    /// Pistas de la lista temporal (`temporal` es su JSON).
    temporal_tracks: Vec<Track>,
    /// Escucha que se está registrando en la cuenta (opción `historial`).
    listen: Option<Listen>,
    /// Desde dónde suena la cola (`album`, `playlist`, `radio`, `lista`, `temporal`) y su id,
    /// para la historia local.
    contexto: (String, String),
    /// `videoId` de lo que ha sonado desde que se puso esta cola: al barajar no se repite.
    oidas: HashSet<String>,
    /// Segundos escuchados de verdad de la pista que suena (sin contar los saltos dentro de ella).
    escuchado: f64,
    /// Última posición conocida, para medir `escuchado`.
    ultima_posicion: Option<f64>,
    /// La pista que suena acaba de terminar sola (no la ha pasado el usuario).
    fin_natural: bool,
    /// Generación del proceso `mpv` actual: descarta `Event::Exited` de uno cerrado a propósito.
    mpv_generation: u64,
    /// Último error técnico de resolución de la pista actual, para dar un aviso útil si falla mpv.
    last_resolve_error: String,
    mudo: bool,
    temporizador: QString,
    temporizador_resta: i32,
    /// Cuándo apaga el temporizador, si cuenta minutos.
    apaga: Option<Instant>,
    /// La pista está puesta pero mpv no la tiene cargada: al reproducir empieza en ese segundo. Así
    /// quedan la cola recuperada al abrir y la que sigue al temporizador.
    en_espera: Option<f64>,
    /// URL de la carga en curso, tal como se le dio a mpv.
    cargada: String,
    /// Segundo en que debe empezar la carga en curso.
    desde: f64,
    /// Pista que mpv ya tiene lista para empalmar (`prepara_siguiente`).
    siguiente: Option<usize>,
    reserva: Option<Reserva>,
    /// La canción que se apaga en un fundido.
    saliente: Option<(Mpv, Cruce)>,
    forma: QString,
    /// Se pide una vez bajar entera la que suena (`vigila_adelanto`).
    adelantada: bool,
    /// La siguiente, desde cuándo lo es y si ya se ha pedido bajarla.
    siguiente_vista: (String, Option<Instant>, bool),
    /// Suena en calidad normal mientras llega la Premium.
    provisional: bool,
    /// URL Premium de la que suena, si llegó cuando no se podía relevar (en pausa): se usa al seguir.
    mejor: Option<String>,
    relevo: Option<Relevo>,
    /// Motor abierto por adelantado para el relevo, con su generación.
    suplente: Option<(u64, Mpv)>,
    /// Lo que tarda de más en sonar un motor al quitarle la pausa, aprendido del último relevo.
    demora: f64,
    /// Pista cuya vía rápida falló al abrirla: se espera a la Premium.
    sin_mientras: Option<String>,
    /// Cuándo se pidió la que suena, para medir cuánto tarda en estar en Premium.
    pedida: Option<Instant>,
    /// Ya se ha intentado relevar esta pista.
    relevo_pedido: bool,
    /// Última posición de la que suena y cuándo la dijo mpv.
    reloj: Option<(f64, Instant)>,
    /// Última generación repartida (`mpv_generation` es la del motor que suena).
    generaciones: u64,
    /// Ya se leyó lo guardado la última vez: hasta entonces no se escribe encima.
    recuperado: bool,
    /// Última posición apuntada en disco.
    apuntada: f64,
}

impl PlayerRust {
    fn momento(&self) -> Momento {
        let index = self.index.max(0) as usize;
        Momento {
            volumen: self.volume,
            mudo: self.mudo,
            repetir: self.repetir,
            repetir_una: self.repetir_una,
            indice: index,
            video_id: self.tracks.get(index).map(|track| track.video_id.clone()).unwrap_or_default(),
            posicion: self.en_espera.unwrap_or(self.position),
        }
    }

    /// Apunta en disco el momento (volumen, canción y posición).
    fn apunta(&self) {
        if self.recuperado {
            reanudar::guarda_momento(self.momento());
        }
    }

    /// Apunta en disco la cola, si se va a recuperar al abrir.
    fn apunta_cola(&self) {
        if self.recuperado && !self.tracks.is_empty() && reanudar::modo() != Modo::No {
            reanudar::guarda_cola(self.cola());
        }
    }

    fn cola(&self) -> Cola {
        Cola {
            pistas: self.tracks.clone(),
            contexto: self.contexto.clone(),
            radio: self.radio_more.clone(),
            resto: self.resto.clone(),
            parecidas: self.parecidas.clone(),
            quieta: self.quieta,
            // En orden, para no reescribir el archivo por nada.
            vetadas: self.vetadas.iter().cloned().collect::<std::collections::BTreeSet<_>>().into_iter().collect(),
        }
    }

    /// La cola de ahora, con la canción y el segundo en los que está.
    fn deja(&self) -> Option<Dejada> {
        (!self.tracks.is_empty()).then(|| Dejada {
            cola: self.cola(),
            oidas: self.oidas.clone(),
            index: self.index.max(0) as usize,
            posicion: self.en_espera.unwrap_or(self.position),
            repetir: self.repetir,
        })
    }

    /// La pista `index` la añadió la app al acabar lo elegido.
    fn es_parecida(&self, index: usize) -> bool {
        self.parecidas.as_ref().is_some_and(|parecidas| index >= parecidas.desde)
    }

    /// Segundos de reloj que faltan para que la que suena llegue a `segundo`.
    fn hasta(&self, segundo: f64, posicion: f64) -> f64 {
        (segundo - posicion) / self.velocidad
    }

    /// Lo mismo, hasta el final.
    fn quedan(&self, posicion: f64) -> f64 {
        self.hasta(self.duration, posicion)
    }

    /// Filtros de audio de una pista: los elegidos en Opciones más su ganancia para normalizar.
    fn cadena(video_id: &str) -> String {
        audio::effects(audio::normal_gain(resolver::loudness(video_id)))
    }
}

/// Depuración: `MUSICPLAYER_DEBUG_AUDIO=archivo` suena ese archivo local en lugar de cada pista
/// (medir la letra o la interfaz sin depender de que YouTube deje reproducir). Varios, separados por
/// comas, se reparten por la cola.
fn debug_audio(index: usize) -> Option<String> {
    let archivos = std::env::var("MUSICPLAYER_DEBUG_AUDIO").ok().filter(|files| !files.is_empty())?;
    let archivos: Vec<&str> = archivos.split(',').collect();
    Some(archivos[index % archivos.len()].to_owned())
}

/// Motor de más para el siguiente fundido.
struct Reserva {
    generation: u64,
    /// `None` mientras arranca.
    mpv: Option<Mpv>,
    /// Lo que ya tiene abierto, en pausa: su sitio en la cola, su URL y desde qué segundo.
    lista: Option<(usize, String, f64)>,
    /// Avisos que ha dado mientras no sonaba (listo, duración, calidad): se atienden al entrar.
    avisos: Vec<(Event, Instant)>,
}

/// La canción que suena, en mejor calidad: un segundo motor que se pone a la par en silencio y toma el
/// relevo.
struct Relevo {
    generation: u64,
    mpv: Mpv,
    /// Segundo en el que está puesto, en pausa.
    objetivo: f64,
    /// Adelanto medido frente a la que suena, en cada aviso de posición desde el último ajuste.
    medidas: Vec<f64>,
    ajustes: u8,
    /// En pausa: abriéndose, saltando o esperando a la que suena.
    parado: bool,
    codec: String,
    kbps: f64,
    url: String,
}

/// Una cola tal como estaba, para volver a ella.
struct Dejada {
    cola: Cola,
    oidas: HashSet<String>,
    index: usize,
    posicion: f64,
    repetir: bool,
}

/// Escucha en curso que se registra en la cuenta. Los tramos escuchados se envían cada 30 s,
/// al pausar, al saltar a otro punto y al cambiar de pista.
struct Listen {
    /// `load_token` de la carga a la que pertenece.
    token: u64,
    /// Llega del hilo de red poco después de empezar a sonar.
    report: Option<history::Report>,
    /// Inicio del tramo aún sin enviar.
    from: f64,
    /// Última posición conocida.
    last: f64,
}

/// Pista a partir del JSON de una tarjeta del catálogo (`Item`) o de una pista (`Track`).
/// `None` si no es una canción (álbum, playlist…).
pub fn track_from(value: &serde_json::Value) -> Option<Track> {
    if value.get("artist").is_some() {
        return Track::deserialize(value).ok().filter(|track| !track.video_id.is_empty());
    }
    let item = Item::deserialize(value).ok()?;
    (!item.video_id.is_empty()).then(|| {
        let mut parsed = ytm::item_track(item.clone());
        if parsed.artist.is_empty() {
            parsed.artist = artist_from_subtitle(&item.subtitle);
        }
        parsed
    })
}

/// Artista a partir del subtítulo de una tarjeta: «Quevedo • 75 M reproducciones» o
/// «Canción • Vetusta Morla • Álbum • 3:27» → el nombre del artista.
pub fn artist_from_subtitle(subtitle: &str) -> String {
    const KINDS: &[&str] = &["Canción", "Vídeo", "Video", "Song", "Episodio", "Single", "Álbum", "Album", "EP"];
    subtitle
        .split(" • ")
        .map(str::trim)
        .find(|part| !part.is_empty() && !KINDS.contains(part))
        .unwrap_or_default()
        .to_owned()
}

/// Baraja con Fisher–Yates; la semilla sale del reloj, basta para música.
pub fn shuffle_tracks(tracks: &mut [Track]) {
    let mut seed = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map_or(0x9E37_79B9_7F4A_7C15, |d| d.as_nanos() as u64)
        | 1;
    for i in (1..tracks.len()).rev() {
        // xorshift64*
        seed ^= seed >> 12;
        seed ^= seed << 25;
        seed ^= seed >> 27;
        let j = (seed.wrapping_mul(0x2545_F491_4F6C_DD1D) % (i as u64 + 1)) as usize;
        tracks.swap(i, j);
    }
}

/// Baraja la cola alrededor de la pista `actual`: detrás de ella queda, mezclado, todo lo que no ha
/// sonado (`oidas`: lo que sí, desde que se puso la cola), aunque estuviera antes; lo que ya sonó
/// queda delante. Si ya ha sonado casi todo, entra todo otra vez. La siguiente cambia siempre: con dos
/// pistas por delante, la mitad de las veces la mezcla salía igual y parecía no hacer nada.
///
/// Devuelve la cola y la posición de la actual en ella; `None` si no hay nada que mezclar.
fn baraja_cola(tracks: &[Track], actual: usize, oidas: &HashSet<String>) -> Option<(Vec<Track>, usize)> {
    let suena = tracks.get(actual)?;
    let otras = || tracks.iter().enumerate().filter(|(i, _)| *i != actual).map(|(_, track)| track.clone());
    let (mut antes, mut mezcla): (Vec<Track>, Vec<Track>) = otras().partition(|track| oidas.contains(&track.video_id));
    if mezcla.len() < 2 {
        (antes, mezcla) = (Vec::new(), otras().collect());
    }
    if mezcla.len() < 2 {
        return None;
    }
    shuffle_tracks(&mut mezcla);
    if tracks.get(actual + 1).is_some_and(|siguiente| siguiente.video_id == mezcla[0].video_id) {
        let ultima = mezcla.len() - 1;
        mezcla.swap(0, ultima);
    }
    let sitio = antes.len();
    antes.push(suena.clone());
    antes.extend(mezcla);
    Some((antes, sitio))
}

/// Lo que se quitó al vaciar la cola (`antes`, con la que sonaba en `index`) alrededor de lo que hay ahora:
/// si sigue la misma canción, tal como estaba; si no, lo de ahora entra tras ella.
fn repon(antes: &[Track], index: usize, ahora: &[Track], actual: usize) -> Option<(Vec<Track>, usize)> {
    let sonaba = antes.get(index)?;
    let mut pistas = antes.to_vec();
    // Al vaciar quedó la primera; lo demás se ha añadido después.
    let (primera, nuevas) = ahora.split_first()?;
    let nuevas = if primera.video_id == sonaba.video_id { nuevas } else { ahora };
    let salto = ahora.len() - nuevas.len();
    let sitio = if actual < salto { index } else { index + 1 + actual - salto };
    pistas.splice(index + 1..index + 1, nuevas.iter().cloned());
    Some((pistas, sitio))
}

/// Baraja sin mezclar lo elegido con lo que añadió la app detrás (`corte`: dónde empieza): solo el tramo
/// que suena. Si en lo elegido no queda nada que mezclar, se mezcla lo añadido.
fn baraja_por_tramos(tracks: &[Track], actual: usize, corte: Option<usize>, oidas: &HashSet<String>) -> Option<(Vec<Track>, usize)> {
    let corte = corte.unwrap_or(tracks.len()).min(tracks.len());
    let tramo = if actual < corte { 0..corte } else { corte..tracks.len() };
    let mut cola = tracks.to_vec();
    match baraja_cola(tracks.get(tramo.clone())?, actual - tramo.start, oidas) {
        Some((barajadas, sitio)) => {
            let sitio = sitio + tramo.start;
            cola.splice(tramo, barajadas);
            Some((cola, sitio))
        }
        None if actual < corte && tracks.len() - corte > 1 => {
            shuffle_tracks(&mut cola[corte..]);
            Some((cola, actual))
        }
        None => None,
    }
}

/// Añade a la cola la página siguiente de su lista. Con la cola barajada (`desde`), mezclada con lo que
/// queda a partir de ese sitio: la siguiente ya está dicha y no cambia.
fn con_resto(mut tracks: Vec<Track>, llegan: Vec<Track>, desde: Option<usize>) -> Vec<Track> {
    tracks.extend(llegan);
    if let Some(desde) = desde.filter(|desde| *desde < tracks.len()) {
        shuffle_tracks(&mut tracks[desde..]);
    }
    tracks
}

/// Lo que añade la radio a la cola: sin lo que ya está puesto, lo que ya ha sonado (`oidas`) ni nada dos
/// veces.
fn solo_nuevas(tracks: &[Track], oidas: &HashSet<String>, llegan: Vec<Track>) -> Vec<Track> {
    let mut vistas: HashSet<String> = tracks.iter().map(|track| track.video_id.clone()).collect();
    llegan
        .into_iter()
        .filter(|track| !track.video_id.is_empty() && !oidas.contains(&track.video_id) && vistas.insert(track.video_id.clone()))
        .collect()
}

/// Dónde se pide más música al acercarse al final de la cola.
#[derive(Debug, PartialEq)]
enum Mas {
    /// Con la continuación de la radio que ya suena.
    Sigue(String),
    /// Con la radio de esta canción, la última de la cola.
    De(String),
}

/// Qué hay que pedir, si toca. `quedan`: pistas detrás de la que suena. La radio de una canción elegida
/// no se acaba nunca; un disco o una lista siguen solo si lo dice la opción (`seguir`) y no se repite.
fn toca_mas(quedan: usize, radio: bool, continuacion: Option<&str>, seguir: bool, repite: bool, ultima: &str) -> Option<Mas> {
    let sigue = |c: &str| Mas::Sigue(c.to_owned());
    if radio {
        if let Some(continuacion) = continuacion {
            return (quedan <= RADIO_MARGIN).then(|| sigue(continuacion));
        }
    }
    if !seguir || repite || ultima.is_empty() {
        return None;
    }
    // Ya dentro de lo parecido, como la radio.
    match continuacion {
        Some(continuacion) => (quedan <= RADIO_MARGIN).then(|| sigue(continuacion)),
        None => (quedan <= PARECIDAS_MARGIN).then(|| Mas::De(ultima.to_owned())),
    }
}

/// Ver `cola_asentada`; `lista`: mpv ya tiene la siguiente.
fn asentada(posicion: f64, duracion: f64, velocidad: f64, lista: bool) -> bool {
    lista || (duracion > 0.0 && posicion > 3.0 && (duracion - posicion) / velocidad < ASENTADA)
}

/// Colas de álbumes y playlists ya descargadas (las últimas `QUEUE_LIMIT`) y las que se están
/// descargando ahora.
#[derive(Default)]
struct Queues {
    lists: HashMap<String, Vec<Track>>,
    /// Orden de uso, de la más antigua a la más reciente.
    order: VecDeque<String>,
    loading: HashSet<String>,
}

/// Colas guardadas como mucho: recorrer la estantería precarga una por álbum.
const QUEUE_LIMIT: usize = 24;

static QUEUES: LazyLock<(Mutex<Queues>, Condvar)> = LazyLock::new(Default::default);

fn cached_queue(playlist_id: &str) -> Option<Vec<Track>> {
    QUEUES.0.lock().ok()?.lists.get(playlist_id).cloned()
}

/// Olvida la cola guardada de una playlist (p. ej. tras añadirle canciones).
pub fn forget_queue(playlist_id: &str) {
    if let Ok(mut queues) = QUEUES.0.lock() {
        queues.lists.remove(playlist_id);
        queues.order.retain(|id| id != playlist_id);
    }
}

/// Cola de un álbum o playlist, desde la caché o la red. Si ya se está descargando (una
/// precarga), espera a esa descarga en vez de empezar otra.
pub fn album_queue(playlist_id: &str) -> ytm::Result<Vec<Track>> {
    let (lock, signal) = &*QUEUES;
    {
        let mut queues = lock.lock().map_err(|_| "colas envenenadas".to_owned())?;
        loop {
            if let Some(tracks) = queues.lists.get(playlist_id) {
                return Ok(tracks.clone());
            }
            if !queues.loading.contains(playlist_id) {
                break;
            }
            queues = signal.wait(queues).map_err(|_| "colas envenenadas".to_owned())?;
        }
        queues.loading.insert(playlist_id.to_owned());
    }
    // La lista real del álbum o playlist; si YouTube no la da, la cola de reproducción.
    let result = match ytm::playlist_tracks(playlist_id) {
        Ok(tracks) if !tracks.is_empty() => Ok(tracks),
        _ => ytm::queue("", playlist_id),
    };
    if let Ok(mut queues) = lock.lock() {
        queues.loading.remove(playlist_id);
        if let Ok(tracks) = &result {
            queues.lists.insert(playlist_id.to_owned(), tracks.clone());
            queues.order.retain(|id| id != playlist_id);
            queues.order.push_back(playlist_id.to_owned());
            while queues.order.len() > QUEUE_LIMIT {
                if let Some(oldest) = queues.order.pop_front() {
                    queues.lists.remove(&oldest);
                }
            }
        }
    }
    signal.notify_all();
    result
}

/// Álbum o playlist cuya primera pista se precarga (solo cuenta el último pedido) y si hay un
/// hilo atendiéndolos. Como `resolver::hint`: pasar el ratón por veinte álbumes no lanza veinte
/// descargas de su lista, se descarga la del último.
static WANTED_LIST: LazyLock<Mutex<(Option<String>, bool)>> = LazyLock::new(Default::default);

fn hint_list(playlist_id: &str) {
    if let Some(first) = cached_queue(playlist_id).and_then(|tracks| tracks.into_iter().next()) {
        resolver::hint(&first.video_id);
        return;
    }
    let Ok(mut wanted) = WANTED_LIST.lock() else { return };
    wanted.0 = Some(playlist_id.to_owned());
    if wanted.1 {
        return;
    }
    wanted.1 = true;
    thread::spawn(|| loop {
        let next = match WANTED_LIST.lock() {
            Ok(mut wanted) => match wanted.0.take() {
                Some(id) => id,
                None => {
                    wanted.1 = false;
                    return;
                }
            },
            Err(_) => return,
        };
        if let Some(first) = album_queue(&next).ok().and_then(|tracks| tracks.into_iter().next()) {
            resolver::hint(&first.video_id);
        }
    });
}

impl Default for PlayerRust {
    fn default() -> Self {
        Self {
            playing: false,
            loading: false,
            position: 0.0,
            duration: 0.0,
            title: QString::default(),
            artist: QString::default(),
            thumb: QString::default(),
            index: 0,
            queue: QString::default(),
            lyrics: QString::default(),
            error: QString::default(),
            volume: 100.0,
            lyrics_found: Vec::new(),
            lyrics_token: 0,
            defer_lyrics: false,
            mpv: None,
            tracks: Vec::new(),
            request: 0,
            retried: None,
            otra_url: None,
            load_token: 0,
            load_started: None,
            via_stream: false,
            media: None,
            announced: false,
            mpv_paused: false,
            calidad: QString::default(),
            codec: String::new(),
            kbps: 0.0,
            repetir: false,
            repetir_una: false,
            temporal: QString::from("[]"),
            animada: QString::default(),
            radio_more: None,
            radio_loading: false,
            radio_vacias: 0,
            radio_token: 0,
            resto: None,
            resto_cargando: false,
            resto_mezclado: false,
            cola_pendiente: false,
            parecidas: None,
            parecidas_desde: -1,
            parecidas_a: QString::default(),
            velocidad: 1.0,
            tono: 0,
            tono_visto: false,
            sonido: QString::default(),
            respuestas: (Vec::new(), 0),
            dj_loading: false,
            dj_pedido: false,
            dj_token: 0,
            vetadas: HashSet::new(),
            dj_nada: HashSet::new(),
            espera_mas: false,
            ultimo_intento: 0,
            salidas: QString::from(&salidas::json()),
            hay_anterior: false,
            oyendo: None,
            anterior: None,
            vaciada: None,
            quieta: false,
            salida_puesta: salidas::efectiva(),
            sin_salida: false,
            nivel: 0.0,
            nivel_on: false,
            animada_token: 0,
            animada_pedida: None,
            temporal_tracks: Vec::new(),
            listen: None,
            contexto: (String::new(), String::new()),
            oidas: HashSet::new(),
            escuchado: 0.0,
            ultima_posicion: None,
            fin_natural: false,
            mpv_generation: 0,
            last_resolve_error: String::new(),
            mudo: false,
            temporizador: QString::default(),
            temporizador_resta: 0,
            apaga: None,
            en_espera: None,
            cargada: String::new(),
            desde: 0.0,
            siguiente: None,
            reserva: None,
            saliente: None,
            forma: QString::default(),
            adelantada: false,
            siguiente_vista: (String::new(), None, false),
            provisional: false,
            mejor: None,
            relevo: None,
            suplente: None,
            demora: 0.0,
            relevo_pedido: false,
            pedida: None,
            sin_mientras: None,
            reloj: None,
            generaciones: 0,
            recuperado: false,
            apuntada: 0.0,
        }
    }
}

impl qobject::Player {
    fn play_item(mut self: Pin<&mut Self>, item: &QString) {
        let Ok(item) = serde_json::from_str::<Item>(&item.to_string()) else { return };
        if item.video_id.is_empty() && item.playlist_id.is_empty() {
            return;
        }

        let request = self.as_mut().new_request();
        self.as_mut().rust_mut().contexto = match item.kind.as_str() {
            "album" => ("album".to_owned(), item.browse_id.clone()),
            "playlist" => ("playlist".to_owned(), item.playlist_id.clone()),
            _ if item.playlist_id.is_empty() => ("radio".to_owned(), item.video_id.clone()),
            _ => ("lista".to_owned(), item.playlist_id.clone()),
        };

        // Una canción empieza a sonar ya; su cola (la radio) llega después.
        let started = !item.video_id.is_empty();
        if !started {
            if let Some(tracks) = cached_queue(&item.playlist_id) {
                self.as_mut().set_tracks(tracks);
                self.load(0);
                return;
            }
        }
        if started {
            let mut track = ytm::item_track(item.clone());
            if track.artist.is_empty() {
                track.artist = artist_from_subtitle(&item.subtitle);
            }
            self.as_mut().set_tracks(vec![track]);
            // La letra se pide una sola vez, cuando llega la cola (unas décimas después): la
            // tarjeta no trae la duración ni el artista limpio, y pedirla dos veces repetía las
            // búsquedas y rehacía la letra en pantalla.
            self.as_mut().rust_mut().defer_lyrics = true;
            self.as_mut().rust_mut().cola_pendiente = true;
            self.as_mut().load(0);
        } else {
            self.as_mut().set_loading(true);
        }

        let qt = self.qt_thread();
        thread::spawn(move || {
            // La radio de una canción (sin playlist) sigue sin fin: guarda su continuación.
            let (result, more, resto) = if started {
                match ytm::queue_page(&item.video_id, &item.playlist_id) {
                    Ok(mut page) if item.playlist_id.is_empty() => {
                        rechazadas::filtra(&mut page.tracks, &item.video_id);
                        (Ok(page.tracks), page.radio, None)
                    }
                    // La cola de una lista llega por páginas: el resto se pide a continuación.
                    Ok(page) => (Ok(page.tracks), None, page.rest),
                    Err(error) => (Err(error), None, None),
                }
            } else {
                (album_queue(&item.playlist_id), None, None)
            };
            let _ = qt.queue(move |mut player| {
                if player.request != request {
                    return;
                }
                player.as_mut().rust_mut().radio_more = more;
                player.as_mut().rust_mut().resto = resto;
                player.as_mut().rust_mut().cola_pendiente = false;
                match result {
                    Ok(tracks) if !tracks.is_empty() => player.as_mut().adopt_queue(tracks, started),
                    Ok(_) if !started => player.as_mut().fail("No se encontraron canciones."),
                    Err(error) if !started => player.as_mut().fail(&error),
                    // La canción ya suena: quedarse sin radio no es un error visible. La letra se
                    // pide con lo que se sabe de la tarjeta.
                    _ => {
                        if let Some(track) = player.tracks.first().cloned() {
                            player.as_mut().fetch_lyrics(track);
                        }
                    }
                }
            });
        });
    }

    fn play_tracks(mut self: Pin<&mut Self>, tracks: &QString, index: i32, shuffle: bool) {
        let Ok(mut tracks) = serde_json::from_str::<Vec<Track>>(&tracks.to_string()) else { return };
        if tracks.is_empty() {
            return;
        }
        let mut start = (index.max(0) as usize).min(tracks.len() - 1);
        if shuffle {
            shuffle_tracks(&mut tracks);
            tracks.iter_mut().for_each(|track| track.seccion.clear());
            start = 0;
        }
        // Elegidas a mano, son tuyas aunque salieran de la cola con su marca.
        tracks.iter_mut().for_each(|track| track.invitada = None);
        self.as_mut().new_request();
        self.as_mut().rust_mut().contexto = ("lista".to_owned(), String::new());
        self.as_mut().set_tracks(tracks);
        self.load(start);
    }

    fn play_index(self: Pin<&mut Self>, index: i32) {
        if index >= 0 && (index as usize) < self.tracks.len() {
            self.load(index as usize);
        }
    }

    fn toggle(mut self: Pin<&mut Self>) {
        if let Some(desde) = self.en_espera {
            let index = *self.index() as usize;
            self.load_at(index, desde);
            return;
        }
        let paused = *self.playing();
        if paused {
            self.as_mut().deja_relevo();
        } else if self.as_mut().sigue_en_mejor(None) {
            return;
        }
        if let Some((saliente, _)) = self.as_mut().rust_mut().saliente.as_mut() {
            let _ = saliente.set_pause(paused);
        }
        if let Some(mpv) = self.as_mut().rust_mut().mpv.as_mut() {
            let _ = mpv.set_pause(paused);
        }
    }

    fn next(mut self: Pin<&mut Self>) {
        if self.as_mut().advance() {
            self.saltada();
        }
    }

    /// Sitio en la cola de la pista siguiente (la primera si se repite la cola).
    fn tras_esta(&self) -> Option<usize> {
        let next = *self.index() as usize + 1;
        if next < self.tracks.len() {
            Some(next)
        } else {
            (*self.repetir() && !self.tracks.is_empty()).then_some(0)
        }
    }

    /// Carga la pista siguiente; `false` si no hay. Si la hay en camino, sonará al llegar.
    fn advance(mut self: Pin<&mut Self>) -> bool {
        let next = self.tras_esta();
        if let Some(next) = next {
            self.load(next);
        } else if self.radio_loading || self.resto_cargando {
            self.as_mut().rust_mut().espera_mas = true;
        }
        next.is_some()
    }

    fn previous(mut self: Pin<&mut Self>) {
        if *self.position() > 3.0 || *self.index() == 0 {
            self.as_mut().seek(0.0);
        } else {
            let previous = *self.index() as usize - 1;
            self.load(previous);
        }
    }

    fn seek(mut self: Pin<&mut Self>, seconds: f64) {
        let target = seconds.clamp(0.0, self.duration().max(0.0));
        self.as_mut().corta_fundido();
        self.as_mut().deja_relevo();
        if *self.playing() && self.as_mut().sigue_en_mejor(Some(target)) {
            return;
        }
        if self.en_espera.is_some() {
            self.as_mut().rust_mut().en_espera = Some(target);
            self.as_mut().set_position(target);
            self.apunta();
            return;
        }
        if let Some(mpv) = self.as_mut().rust_mut().mpv.as_mut() {
            let _ = mpv.seek(target);
        }
        self.as_mut().set_position(target);
    }

    fn prefetch_item(&self, item: &QString) {
        let Ok(item) = serde_json::from_str::<Item>(&item.to_string()) else { return };
        if !item.video_id.is_empty() {
            resolver::hint(&item.video_id);
        } else if !item.playlist_id.is_empty() {
            hint_list(&item.playlist_id);
        }
    }

    fn warm_up(mut self: Pin<&mut Self>) {
        self.as_mut().apply_media_controls();
        self.as_mut().ensure_engine();
        thread::spawn(crate::stream::warm_up);
        if self.recuperado {
            return;
        }
        let avisa = self.qt_thread();
        analisis::avisa_a(move |video_id| {
            let _ = avisa.queue(move |player| player.analizada(&video_id));
        });
        let qt = self.qt_thread();
        thread::spawn(move || {
            let (momento, cola) = reanudar::leer();
            let _ = qt.queue(move |player| player.recupera(momento, cola));
        });
    }

    /// Vuelve a poner lo que había al cerrar: el volumen siempre; la cola, la canción y la posición,
    /// según la opción `reanudar` y si no se ha elegido nada mientras tanto.
    fn recupera(mut self: Pin<&mut Self>, momento: Momento, cola: Cola) {
        self.as_mut().rust_mut().recuperado = true;
        self.as_mut().change_volume(momento.volumen);
        if momento.mudo {
            self.as_mut().alternar_mudo();
        }
        let punto = momento.punto(&cola).filter(|_| reanudar::modo() != Modo::No && self.request == 0 && self.tracks.is_empty());
        let Some((index, posicion)) = punto else {
            // Ya suena otra cosa: es lo que se recuperará la próxima vez.
            self.apunta_cola();
            return;
        };
        {
            let mut rust = self.as_mut().rust_mut();
            rust.contexto = cola.contexto;
            rust.radio_more = cola.radio;
            rust.resto = cola.resto;
            rust.quieta = cola.quieta;
            rust.vetadas = cola.vetadas.into_iter().collect();
            rust.parecidas = cola.parecidas.filter(|parecidas| parecidas.desde < cola.pistas.len());
            rust.oidas = cola.pistas.iter().take(index).map(|track| track.video_id.clone()).collect();
        }
        self.as_mut().set_repetir(momento.repetir);
        self.as_mut().set_repetir_una(momento.repetir_una);
        self.as_mut().aplica_bucle();
        // Una carátula guardada al oír la canción pudo borrarse sola.
        let mut pistas = cola.pistas;
        for pista in &mut pistas {
            if pista.thumb.starts_with("file:") && crate::descargas::archivo(&pista.video_id).is_none() {
                pista.thumb = crate::descargas::miniatura_publica(&pista.video_id, &pista.thumb);
            }
        }
        self.as_mut().set_tracks(pistas);
        self.as_mut().coloca(index, posicion);
        if reanudar::modo() == Modo::Sonando {
            self.toggle();
        }
    }

    /// Deja puesta la pista `index` en `posicion`, en pausa y sin cargarla en mpv: suena al pulsar
    /// reproducir (`en_espera`). Su URL se resuelve ya, para que entonces no haya espera.
    fn coloca(mut self: Pin<&mut Self>, index: usize, posicion: f64) {
        let Some(track) = self.as_mut().entra(index, posicion) else { return };
        self.as_mut().rust_mut().en_espera = Some(posicion);
        self.as_mut().set_loading(false);
        self.as_mut().set_playing(false);
        resolver::prefetch(&track.video_id);
        self.as_mut().fetch_lyrics(track);
        self.as_mut().publish_media();
        self.apunta();
    }

    fn apply_media_controls(mut self: Pin<&mut Self>) {
        if !plugins::media_enabled() {
            // Al soltarlos, souvlaki los desengancha del sistema.
            self.as_mut().rust_mut().media = None;
            return;
        }
        if self.media.is_some() {
            return;
        }
        // Windows: los controles van atados a la ventana principal (su HWND).
        #[cfg(windows)]
        let hwnd = {
            extern "C" {
                /// `src/window.cpp`: manejador nativo de la ventana principal.
                fn musicplayer_main_window() -> *mut std::ffi::c_void;
            }
            // SAFETY: función C++ sin argumentos; se llama en el hilo de Qt.
            let window = unsafe { musicplayer_main_window() };
            if window.is_null() {
                eprintln!("controles multimedia: aún no hay ventana principal");
                return;
            }
            Some(window)
        };
        #[cfg(not(windows))]
        let hwnd = None;
        let config = souvlaki::PlatformConfig {
            display_name: "Reproductor de música",
            dbus_name: "musicplayer",
            hwnd,
        };
        let Ok(mut controls) = souvlaki::MediaControls::new(config) else {
            eprintln!("no se pudieron crear los controles multimedia del sistema");
            return;
        };
        let qt = self.qt_thread();
        let attached = controls.attach(move |event| {
            let _ = qt.queue(move |player| player.on_media_command(event));
        });
        if attached.is_ok() {
            self.as_mut().rust_mut().media = Some(controls);
            self.publish_media();
        }
    }

    /// Órdenes del sistema: teclas multimedia, Centro de control, MPRIS.
    fn on_media_command(self: Pin<&mut Self>, event: souvlaki::MediaControlEvent) {
        use souvlaki::{MediaControlEvent as Command, SeekDirection};
        let position = *self.position();
        match event {
            Command::Play if !*self.playing() => self.toggle(),
            Command::Pause if *self.playing() => self.toggle(),
            Command::Toggle => self.toggle(),
            Command::Next => self.next(),
            Command::Previous => self.previous(),
            Command::SetPosition(souvlaki::MediaPosition(at)) => self.seek(at.as_secs_f64()),
            Command::SeekBy(direction, by) => {
                let delta = by.as_secs_f64();
                self.seek(if direction == SeekDirection::Forward { position + delta } else { position - delta });
            }
            Command::Seek(direction) => {
                self.seek(if direction == SeekDirection::Forward { position + 10.0 } else { position - 10.0 });
            }
            Command::Stop if *self.playing() => self.toggle(),
            _ => {}
        }
    }

    fn update_quality(self: Pin<&mut Self>) {
        let codec = match self.codec.as_str() {
            "opus" => "Opus".to_owned(),
            "aac" => "AAC".to_owned(),
            "" => String::new(),
            other => other.to_uppercase(),
        };
        let text = match (codec.is_empty(), self.kbps > 0.0) {
            (false, true) => format!("{codec} · {} kbps", self.kbps),
            (false, false) => codec,
            _ => String::new(),
        };
        self.set_calidad(QString::from(&text));
    }

    /// Publica en el sistema la pista y el estado actuales.
    fn publish_media(mut self: Pin<&mut Self>) {
        let title = self.title().to_string();
        let artist = self.artist().to_string();
        let album = self
            .tracks
            .get(*self.index() as usize)
            .map(|track| track.album.clone())
            .unwrap_or_default();
        let thumb = self.thumb().to_string();
        let duration = *self.duration();
        let mut rust = self.as_mut().rust_mut();
        let Some(media) = rust.media.as_mut() else { return };
        if title.is_empty() {
            let _ = media.set_playback(souvlaki::MediaPlayback::Stopped);
            return;
        }
        let _ = media.set_metadata(souvlaki::MediaMetadata {
            title: Some(&title),
            artist: Some(&artist),
            album: (!album.is_empty()).then_some(album.as_str()),
            cover_url: (!thumb.is_empty()).then_some(thumb.as_str()),
            duration: (duration > 0.0).then(|| std::time::Duration::from_secs_f64(duration)),
        });
        self.publica_posicion();
    }

    /// Dice al sistema por dónde va la canción.
    fn publica_posicion(mut self: Pin<&mut Self>) {
        let position = std::time::Duration::from_secs_f64(self.position().max(0.0));
        let playing = *self.playing();
        let mut rust = self.as_mut().rust_mut();
        let Some(media) = rust.media.as_mut() else { return };
        let progress = Some(souvlaki::MediaPosition(position));
        let _ = media.set_playback(if playing {
            souvlaki::MediaPlayback::Playing { progress }
        } else {
            souvlaki::MediaPlayback::Paused { progress }
        });
    }

    /// Avisa a los plugins y al sistema de que empieza una pista o se reanuda tras un salto.
    fn announce(mut self: Pin<&mut Self>) {
        if !self.announced {
            self.as_mut().rust_mut().announced = true;
            let index = *self.index() as usize;
            let (video_id, album) = self
                .tracks
                .get(index)
                .map(|track| (track.video_id.clone(), track.album.clone()))
                .unwrap_or_default();
            // Lo añadido no es del disco ni de la lista: es la radio de su última canción.
            // Lo del DJ, suyo, por la canción que lo trajo.
            let invitada = self.tracks.get(index).filter(|track| track.invitada.is_some()).cloned();
            let (contexto, contexto_id) = match (&self.parecidas, invitada.as_ref().and_then(|track| track.invitada.as_ref())) {
                (_, Some(marca)) => ("dj".to_owned(), marca.video_id.clone()),
                (Some(parecidas), _) if self.es_parecida(index) => ("radio".to_owned(), parecidas.video_id.clone()),
                _ => self.contexto.clone(),
            };
            // Al reabrir la app a media canción no se cuenta otra vez.
            if let Some(track) = invitada.filter(|_| self.desde < 5.0) {
                let json = serde_json::to_string(&track).unwrap_or_default();
                self.as_mut().pincha(QString::from(&json));
            }
            plugins::emit(plugins::Event::Track(plugins::Track {
                title: self.title().to_string(),
                artist: self.artist().to_string(),
                thumb: crate::descargas::miniatura_publica(&video_id, &self.thumb().to_string()),
                video_id,
                duration: *self.duration(),
                album,
                contexto,
                contexto_id,
            }));
        } else {
            plugins::emit(plugins::Event::Playing(*self.playing(), *self.position()));
        }
        self.publish_media();
    }

    fn restart_engine(mut self: Pin<&mut Self>) {
        self.as_mut().cerrar_escucha(true);
        self.as_mut().end_listen();
        // Ninguno tiene la generación 0: los avisos del que se cierra se descartan.
        self.as_mut().rust_mut().mpv_generation = 0;
        self.as_mut().corta_fundido();
        self.as_mut().rust_mut().mpv = None;
        self.as_mut().queda_en_espera();
        self.as_mut().set_playing(false);
        self.as_mut().set_loading(false);
        resolver::clear();
        self.ensure_engine();
    }

    /// mpv ya no tiene la pista (se reinicia o se cerró): reproducir la retoma donde iba.
    fn queda_en_espera(mut self: Pin<&mut Self>) {
        if self.tracks.is_empty() || self.en_espera.is_some() {
            return;
        }
        let posicion = if self.load_started.is_some() { self.desde } else { *self.position() };
        self.as_mut().rust_mut().siguiente = None;
        self.as_mut().rust_mut().en_espera = Some(posicion);
    }

    /// Resuelve de antemano las tres pistas siguientes de la cola (con repetición, dando la
    /// vuelta). Las que necesitan la sesión tardan ~2 s en resolverse: así ya están listas.
    fn prefetch_next(&self) {
        if *self.repetir_una() {
            return;
        }
        let len = self.tracks.len();
        let at = *self.index() as usize;
        for step in 1..=3 {
            let next = at + step;
            let next = if next < len { next } else if *self.repetir() && len > 0 { next % len } else { break };
            if next != at {
                // Si aquí solo suena otra edición, la cola la apunta ya: empalma y se funde como cualquiera.
                let (esta, qt) = (self.tracks[next].video_id.clone(), self.qt_thread());
                let para = esta.clone();
                resolver::prefetch_or(&esta, move |otra| {
                    let _ = qt.queue(move |player| player.cambia_edicion(&para, &otra));
                });
            }
        }
    }

    fn prefetch_tracks(&self, tracks: &QString, count: i32) {
        let Ok(serde_json::Value::Array(list)) = serde_json::from_str(&tracks.to_string()) else { return };
        for track in list.iter().filter_map(track_from).take(count.max(0) as usize) {
            resolver::prefetch(&track.video_id);
        }
    }

    fn set_temporal_tracks(mut self: Pin<&mut Self>, tracks: Vec<Track>) {
        let json = serde_json::to_string(&tracks).unwrap_or_else(|_| "[]".to_owned());
        self.as_mut().rust_mut().temporal_tracks = tracks;
        self.set_temporal(QString::from(&json));
    }

    fn add_to_temporal(mut self: Pin<&mut Self>, item: &QString) {
        let Ok(value) = serde_json::from_str::<serde_json::Value>(&item.to_string()) else { return };
        if let Some(track) = track_from(&value) {
            resolver::prefetch(&track.video_id);
            let mut tracks = std::mem::take(&mut self.as_mut().rust_mut().temporal_tracks);
            tracks.push(track);
            self.as_mut().set_temporal_tracks(tracks);
            return;
        }
        // Un álbum o playlist: se añaden todas sus canciones cuando llegan.
        let Ok(item) = serde_json::from_value::<Item>(value) else { return };
        if item.playlist_id.is_empty() {
            return;
        }
        let qt = self.qt_thread();
        thread::spawn(move || {
            let result = album_queue(&item.playlist_id);
            let _ = qt.queue(move |mut player| match result {
                Ok(added) => {
                    let mut tracks = std::mem::take(&mut player.as_mut().rust_mut().temporal_tracks);
                    tracks.extend(added);
                    player.as_mut().set_temporal_tracks(tracks);
                }
                Err(error) => player.fail(&error),
            });
        });
    }

    fn remove_from_temporal(mut self: Pin<&mut Self>, index: i32) {
        if index < 0 || index as usize >= self.temporal_tracks.len() {
            return;
        }
        let mut tracks = std::mem::take(&mut self.as_mut().rust_mut().temporal_tracks);
        tracks.remove(index as usize);
        self.as_mut().set_temporal_tracks(tracks);
    }

    fn clear_temporal(self: Pin<&mut Self>) {
        self.set_temporal_tracks(Vec::new());
    }

    fn cycle_repeat(mut self: Pin<&mut Self>) {
        let (cola, una) = match (*self.repetir(), *self.repetir_una()) {
            (false, false) => (true, false),
            (true, false) => (false, true),
            _ => (false, false),
        };
        self.as_mut().set_repetir(cola);
        self.as_mut().set_repetir_una(una);
        self.as_mut().aplica_bucle();
        self.as_mut().olvida_siguiente();
        // Lo que se repite es lo elegido, no lo que se iba a añadir detrás.
        self.as_mut().quita_parecidas();
        self.apunta();
        self.as_mut().extend_radio();
        self.prefetch_next();
    }

    /// Repetir la canción, en mpv. Con el temporizador «al acabar la canción», acaba de verdad.
    fn aplica_bucle(mut self: Pin<&mut Self>) {
        let on = *self.repetir_una() && !self.apaga_al_acabar();
        if let Some(mpv) = self.as_mut().rust_mut().mpv.as_mut() {
            let _ = mpv.set_loop_file(on);
        }
    }

    fn apaga_al_acabar(&self) -> bool {
        self.temporizador().to_string() == "cancion"
    }

    fn poner_temporizador(mut self: Pin<&mut Self>, valor: &QString) {
        let valor = valor.to_string();
        let minutos = valor.parse::<f64>().ok().filter(|m| m.is_finite() && *m > 0.0 && *m <= 1440.0);
        // A media bajada del sonido, vuelve a su volumen.
        let volumen = *self.volume();
        let bajando = self.apaga.is_some_and(|fin| fin.saturating_duration_since(Instant::now()).as_secs_f64() < DESVANECE);
        if bajando {
            if let Some(mpv) = self.as_mut().rust_mut().mpv.as_mut() {
                let _ = mpv.set_volume(volumen);
            }
        }
        self.as_mut().rust_mut().apaga = minutos.map(|m| Instant::now() + Duration::from_secs_f64(m * 60.0));
        self.as_mut().set_temporizador_resta(minutos.map_or(0, |m| m.ceil() as i32));
        let vale = minutos.is_some() || valor == "cancion";
        self.as_mut().set_temporizador(QString::from(if vale { valor.as_str() } else { "" }));
        self.as_mut().aplica_bucle();
        self.olvida_siguiente();
    }

    /// Con el temporizador en minutos, cuenta lo que queda, baja el sonido al final y pausa.
    /// Se mira con cada aviso de posición: en pausa no hay nada que apagar.
    fn vigila_temporizador(mut self: Pin<&mut Self>) {
        let Some(fin) = self.apaga else { return };
        let ahora = Instant::now();
        let resta = fin.saturating_duration_since(ahora).as_secs_f64();
        if resta > 0.0 {
            let minutos = (resta / 60.0).ceil() as i32;
            if minutos != *self.temporizador_resta() {
                self.as_mut().set_temporizador_resta(minutos);
            }
            if resta < DESVANECE {
                let volumen = *self.volume() * resta / DESVANECE;
                if let Some(mpv) = self.as_mut().rust_mut().mpv.as_mut() {
                    let _ = mpv.set_volume(volumen);
                }
            }
            return;
        }
        // Venció con la música en pausa: ya hizo su trabajo, no se corta al volver a reproducir.
        let vencido = ahora.duration_since(fin).as_secs_f64() > 30.0;
        let volumen = *self.volume();
        if let Some(mpv) = self.as_mut().rust_mut().mpv.as_mut() {
            if !vencido {
                let _ = mpv.set_pause(true);
            }
            let _ = mpv.set_volume(volumen);
        }
        if !vencido {
            eprintln!("temporizador: pausa");
        }
        self.poner_temporizador(&QString::default());
    }

    /// Deja en mpv la siguiente cuando la que suena está por acabar y su URL ya está resuelta: empalman
    /// sin hueco. Si no llega a tiempo, la carga `advance` como siempre.
    fn prepara_siguiente(mut self: Pin<&mut Self>, position: f64) {
        let duration = *self.duration();
        if self.siguiente.is_some() || duration <= 0.0 || self.quedan(position) > EMPALME || *self.loading() {
            return;
        }
        // Con fundido, la siguiente la trae otro motor (`prepara_fundido`).
        if self.fundido_hacia().is_some() {
            return;
        }
        if *self.repetir_una() || self.apaga_al_acabar() || self.en_espera.is_some() {
            return;
        }
        let Some(next) = self.tras_esta() else { return };
        let video_id = self.tracks[next].video_id.clone();
        let Some(url) = debug_audio(next).or_else(|| resolver::cached(&video_id)) else { return };
        let chain = PlayerRust::cadena(&video_id);
        let lista = self.as_mut().rust_mut().mpv.as_mut().is_some_and(|mpv| mpv.append(&url, &chain).is_ok());
        if lista {
            self.as_mut().rust_mut().siguiente = Some(next);
        }
    }

    /// La pista a la que se va a pasar con un fundido y cómo, si toca. Entre dos canciones seguidas del
    /// mismo disco no: suenan como en el disco, sin hueco.
    fn fundido_hacia(&self) -> Option<(usize, Cruce)> {
        let modo = audio::crossfade();
        if modo == Crossfade::No || *self.repetir_una() || self.apaga_al_acabar() || self.en_espera.is_some() || self.saliente.is_some() {
            return None;
        }
        let next = self.tras_esta()?;
        let (esta, otra) = (self.tracks.get(*self.index() as usize)?, &self.tracks[next]);
        let del_disco = self.contexto.0 == "album" && !self.es_parecida(next);
        let mismo_disco = next == *self.index() as usize + 1 && (del_disco || (!esta.album.is_empty() && esta.album == otra.album));
        let duration = *self.duration();
        if mismo_disco || duration <= 0.0 {
            return None;
        }
        let cruce = match modo {
            // Los que se han elegido son de reloj; un `Cruce` va en segundos de canción, como el análisis.
            Crossfade::Seconds(dura) => Cruce { empieza: duration - dura * self.velocidad, dura: dura * self.velocidad, desde: 0.0 },
            _ => {
                let cruce = analisis::cruce(analisis::de(&esta.video_id).as_deref(), analisis::de(&otra.video_id).as_deref(), duration);
                // Dos bordes secos y sin silencios: el empalme de siempre es exacto.
                if cruce.dura <= 0.5 && duration - cruce.empieza < 0.35 && cruce.desde < 0.35 {
                    return None;
                }
                cruce
            }
        };
        // Una canción corta se iría entera en fundidos.
        (duration > 3.0 * cruce.dura).then_some((next, cruce))
    }

    /// Un poco antes del fundido arranca el segundo motor y le abre la siguiente, en pausa; llegado el
    /// momento, cambia a él.
    fn prepara_fundido(mut self: Pin<&mut Self>, position: f64) {
        if self.quedan(position) > 60.0 || *self.loading() || !*self.playing() {
            return;
        }
        let Some((next, cruce)) = self.fundido_hacia() else { return };
        if self.hasta(cruce.empieza, position) > RESERVA {
            return;
        }
        if self.reserva.is_none() {
            let generation = self.generaciones + 1;
            self.as_mut().rust_mut().generaciones = generation;
            self.as_mut().rust_mut().reserva = Some(Reserva { generation, mpv: None, lista: None, avisos: Vec::new() });
            let (eventos, qt) = (self.qt_thread(), self.qt_thread());
            thread::spawn(move || {
                let motor = Mpv::spawn(move |event| {
                    let at = Instant::now();
                    let _ = eventos.queue(move |player| player.on_event(generation, event, at));
                });
                let _ = qt.queue(move |mut player| {
                    // Si ya no se espera, el motor se cierra al soltarlo.
                    if let Some(reserva) = player.as_mut().rust_mut().reserva.as_mut().filter(|reserva| reserva.generation == generation) {
                        reserva.mpv = motor.inspect_err(|error| eprintln!("fundido: {error}")).ok();
                    }
                });
            });
            return;
        }
        self.as_mut().abre_reserva(next, cruce.desde);
        // Los avisos de posición llegan cada 0,1 s de canción: el más cercano.
        if cruce.empieza - position <= 0.05 {
            self.entra_reserva(cruce);
        }
    }

    /// Abre en el motor de reserva la pista `next` en `desde`, en pausa, si no la tiene ya.
    fn abre_reserva(mut self: Pin<&mut Self>, next: usize, desde: f64) {
        let video_id = self.tracks[next].video_id.clone();
        let Some(url) = debug_audio(next).or_else(|| resolver::cached(&video_id)) else { return };
        let nivel = self.nivel_on;
        let mut rust = self.as_mut().rust_mut();
        let Some(reserva) = rust.reserva.as_mut() else { return };
        let ya = reserva.lista.as_ref().is_some_and(|(sitio, puesta, segundo)| *sitio == next && *puesta == url && (segundo - desde).abs() < 0.05);
        let Some(motor) = reserva.mpv.as_mut().filter(|_| !ya) else { return };
        let _ = motor.set_volume(0.0);
        if nivel {
            let _ = motor.watch_level(true);
        }
        reserva.avisos.clear();
        if motor.load_paused(&url, desde, &PlayerRust::cadena(&video_id)).is_ok() {
            reserva.lista = Some((next, url, desde));
        }
    }

    /// Empieza el fundido: la que estaba lista en el motor de reserva pasa a ser la que suena. `false` si no
    /// había ninguna.
    fn entra_reserva(mut self: Pin<&mut Self>, cruce: Cruce) -> bool {
        let lista = |reserva: &mut Reserva| reserva.mpv.is_some() && reserva.lista.is_some();
        let Some(Reserva { generation, mpv: Some(mut motor), lista: Some((next, url, desde)), avisos }) =
            self.as_mut().rust_mut().reserva.take_if(lista)
        else {
            return false;
        };
        let _ = motor.set_mute(*self.mudo());
        let _ = motor.set_pause(false);
        eprintln!("fundido de {:.1} s en el {:.1} de {:.1}, con la siguiente desde el {desde:.1}", cruce.dura / self.velocidad, self.position(), self.duration());
        self.as_mut().rust_mut().fin_natural = true;
        let Some(track) = self.as_mut().entra(next, desde) else { return false };
        {
            let mut rust = self.as_mut().rust_mut();
            rust.mpv_generation = generation;
            rust.mpv_paused = false;
            rust.via_stream = true;
            rust.cargada = url;
            let sale = rust.mpv.replace(motor);
            rust.saliente = sale.map(|mpv| (mpv, Cruce { desde, ..cruce }));
        }
        for (aviso, cuando) in avisos {
            self.as_mut().on_event(generation, aviso, cuando);
        }
        self.as_mut().fetch_lyrics(track);
        self.extend_radio();
        true
    }

    /// Sube la que entra y baja la que sale, según lo que lleva sonando la que entra.
    fn mezcla(mut self: Pin<&mut Self>, position: f64) {
        let volumen = *self.volume();
        let mut rust = self.as_mut().rust_mut();
        let Some((saliente, cruce)) = rust.saliente.as_mut() else { return };
        let hecho = (position - cruce.desde) / cruce.dura;
        let (entra, sale) = audio::crossfade_volumes(volumen, hecho);
        let _ = saliente.set_volume(sale);
        if hecho >= 1.0 {
            rust.saliente = None;
        }
        if let Some(mpv) = rust.mpv.as_mut() {
            let _ = mpv.set_volume(entra);
        }
    }

    /// Baja entera la que suena, pasados unos segundos, y la siguiente, cuando va por la mitad: se analizan
    /// y la siguiente suena ya desde el archivo, así que solo se baja una vez. Ninguna más, y solo si la cola
    /// lleva un rato quieta. Con «Guardar lo que vas oyendo» en «No» no se baja nada.
    fn vigila_adelanto(mut self: Pin<&mut Self>, position: f64) {
        let index = *self.index() as usize;
        let next = self.tras_esta().filter(|next| *next != index && !*self.repetir_una());
        let id = next.and_then(|next| self.tracks.get(next)).map_or("", |track| track.video_id.as_str());
        if id != self.siguiente_vista.0 || self.siguiente_vista.1.is_none() {
            let id = id.to_owned();
            let suena = self.tracks.get(index).map(|track| track.video_id.clone()).unwrap_or_default();
            self.as_mut().rust_mut().siguiente_vista = (id.clone(), Some(Instant::now()), false);
            crate::oidas::cerca(vec![suena, id]);
            return;
        }
        // Mientras llega la Premium, la URL que hay no es la buena.
        if !self.adelantada && position / self.velocidad > ADELANTA && (!self.provisional || position / self.velocidad > 3.0 * ADELANTA) {
            if let Some(track) = self.tracks.get(index).cloned() {
                let hecho = !crate::oidas::activa() || crate::historia::privada() || crate::oidas::adelanta(&track);
                self.as_mut().rust_mut().adelantada = hecho;
            }
        }
        let quieta = self.siguiente_vista.1.is_some_and(|desde| desde.elapsed() > QUIETA);
        if !self.siguiente_vista.2 && quieta && position > *self.duration() / 2.0 && *self.duration() > 0.0 {
            let Some(track) = next.and_then(|next| self.tracks.get(next)).cloned() else { return };
            analisis::pide(&track.video_id);
            let hecho = !crate::oidas::activa() || crate::historia::privada() || crate::oidas::adelanta(&track);
            self.as_mut().rust_mut().siguiente_vista.2 = hecho;
        }
    }

    /// Hay un análisis: si es de la que suena, enseña su forma.
    fn analizada(self: Pin<&mut Self>, video_id: &str) {
        let suena = self.tracks.get(*self.index() as usize).is_some_and(|track| track.video_id == video_id);
        if suena {
            self.pon_forma(video_id);
        }
    }

    fn pon_forma(self: Pin<&mut Self>, video_id: &str) {
        let forma = analisis::de(video_id).map(|a| serde_json::to_string(&a.forma()).unwrap_or_default()).unwrap_or_default();
        self.set_forma(QString::from(&forma));
    }

    /// Corta el fundido en curso (otra carga, un salto): la que salía se calla y la que suena recupera
    /// su volumen.
    fn corta_fundido(mut self: Pin<&mut Self>) {
        let volumen = *self.volume();
        let mut rust = self.as_mut().rust_mut();
        rust.reserva = None;
        if rust.saliente.take().is_some() {
            if let Some(mpv) = rust.mpv.as_mut() {
                let _ = mpv.set_volume(volumen);
            }
        }
    }

    /// La siguiente ya no es la que se dejó en mpv (cambió la cola, la repetición o los filtros).
    fn olvida_siguiente(mut self: Pin<&mut Self>) {
        let mut rust = self.as_mut().rust_mut();
        if let Some(reserva) = rust.reserva.as_mut() {
            reserva.lista = None;
        }
        if rust.siguiente.take().is_some() {
            if let Some(mpv) = rust.mpv.as_mut() {
                let _ = mpv.forget_next();
            }
        }
    }

    fn play_temporal(mut self: Pin<&mut Self>, index: i32) {
        let tracks = self.temporal_tracks.clone();
        if tracks.is_empty() {
            return;
        }
        let start = (index.max(0) as usize).min(tracks.len() - 1);
        self.as_mut().new_request();
        self.as_mut().rust_mut().contexto = ("temporal".to_owned(), String::new());
        self.as_mut().set_repetir(true);
        self.as_mut().set_repetir_una(false);
        self.as_mut().aplica_bucle();
        self.as_mut().set_tracks(tracks);
        self.load(start);
    }

    fn apply_effects(mut self: Pin<&mut Self>) {
        let video_id = self.tracks.get(*self.index() as usize).map(|track| track.video_id.clone()).unwrap_or_default();
        let chain = PlayerRust::cadena(&video_id);
        if let Some(mpv) = self.as_mut().rust_mut().mpv.as_mut() {
            let _ = mpv.set_effects(&chain);
        }
        if let Some(relevo) = self.as_mut().rust_mut().relevo.as_mut() {
            let _ = relevo.mpv.set_effects(&chain);
        }
        self.olvida_siguiente();
    }

    /// Todos los motores que hay en marcha.
    fn motores(rust: &mut PlayerRust) -> impl Iterator<Item = &mut Mpv> {
        rust.mpv
            .iter_mut()
            .chain(rust.saliente.as_mut().map(|(mpv, _)| mpv))
            .chain(rust.reserva.as_mut().and_then(|reserva| reserva.mpv.as_mut()))
            .chain(rust.relevo.as_mut().map(|relevo| &mut relevo.mpv))
            .chain(rust.suplente.as_mut().map(|(_, mpv)| mpv))
    }

    fn pon_ritmo(mut self: Pin<&mut Self>, velocidad: f64, tono: i32) {
        // El tono necesita un filtro que no todos los mpv llevan: la primera vez se mira.
        if tono != 0 && self.tono == 0 && !self.tono_visto {
            let qt = self.qt_thread();
            thread::spawn(move || {
                let sabe = audio::tone_supported();
                let _ = qt.queue(move |mut player| {
                    player.as_mut().rust_mut().tono_visto = sabe;
                    if !sabe {
                        player.as_mut().aviso(QString::from(&crate::i18n::t("Este mpv no sabe cambiar el tono")), true);
                    }
                    player.pon_ritmo(velocidad, if sabe { tono } else { 0 });
                });
            });
            return;
        }
        let antes = (self.velocidad, self.tono);
        let (velocidad, tono) = audio::set_pace(velocidad, tono);
        if (velocidad, tono) == antes {
            return;
        }
        // Lo que ha corrido hasta ahora ha sido a la velocidad de antes.
        let ahora = Instant::now();
        let reloj = if *self.playing() { self.posicion_exacta(ahora).map(|posicion| (posicion, ahora)) } else { self.reloj };
        self.as_mut().rust_mut().reloj = reloj;
        self.as_mut().set_velocidad(velocidad);
        self.as_mut().set_tono(tono);
        let sin_cortes = tono != antes.1 && tono != 0 && antes.1 != 0 && audio::profile().0.gains.iter().all(|gain| gain.abs() < 0.05);
        {
            let mut rust = self.as_mut().rust_mut();
            // Las medidas del relevo eran a la otra velocidad.
            if let Some(relevo) = rust.relevo.as_mut() {
                relevo.medidas.clear();
            }
            for mpv in Self::motores(&mut rust) {
                if velocidad != antes.0 {
                    let _ = mpv.set_speed(velocidad);
                }
                // Con el filtro ya puesto se mueve sin cortes. Con ecualizador hay que rehacer la cadena: sus
                // bandas van con el tono.
                if sin_cortes {
                    let _ = mpv.set_tone(tono);
                }
            }
        }
        if tono != antes.1 {
            if sin_cortes {
                // La que está preparada se abrió con el tono de antes.
                self.as_mut().olvida_siguiente();
            } else {
                self.as_mut().apply_effects();
            }
        }
        if velocidad != antes.0 {
            plugins::emit(plugins::Event::Speed(velocidad, *self.position()));
            self.publica_posicion();
        }
    }

    fn barra_de_tareas(self: Pin<&mut Self>, gusta: bool, puede_gustar: bool) {
        use crate::{
            barra_tareas::{self, Estado, Orden},
            i18n::t,
        };
        if !cfg!(windows) {
            return;
        }
        extern "C" {
            /// `src/window.cpp`: el manejador nativo de la ventana principal.
            fn musicplayer_main_window() -> *mut std::ffi::c_void;
        }
        // SAFETY: solo consulta las ventanas de Qt, desde su hilo.
        let ventana = unsafe { musicplayer_main_window() };
        if ventana.is_null() {
            return;
        }
        let sonando = *self.playing();
        let nombres = [
            t("Anterior"),
            if sonando { t("Pausa") } else { t("Reproducir") },
            t("Siguiente"),
            if gusta { t("Quitar «Me gusta»") } else { t("Me gusta") },
        ];
        let estado = Estado { hay: !self.title().is_empty(), sonando, gusta, puede_gustar, nombres };
        let qt = self.qt_thread();
        barra_tareas::actualiza(ventana, estado, move |orden| {
            let _ = qt.queue(move |player| match orden {
                Orden::Anterior => player.previous(),
                Orden::Alternar => player.toggle(),
                Orden::Siguiente => player.next(),
                Orden::MeGusta => player.gustar_pedido(),
            });
        });
    }

    fn mira_sonido(mut self: Pin<&mut Self>) {
        if self.en_espera.is_some() || self.title().is_empty() {
            self.set_sonido(QString::default());
            return;
        }
        let mut rust = self.as_mut().rust_mut();
        rust.respuestas = (vec![serde_json::Value::Null; sonido::PREGUNTAS.len()], sonido::PREGUNTAS.len());
        if let Some(mpv) = rust.mpv.as_mut() {
            let _ = mpv.ask(&sonido::PREGUNTAS);
        }
    }

    /// Una respuesta de mpv a `mira_sonido`; con la última, compone el camino.
    fn contesta(mut self: Pin<&mut Self>, cual: usize, valor: serde_json::Value) {
        {
            let mut rust = self.as_mut().rust_mut();
            let (respuestas, faltan) = &mut rust.respuestas;
            let Some(sitio) = respuestas.get_mut(cual).filter(|_| *faltan > 0) else { return };
            *sitio = valor;
            *faltan -= 1;
            if *faltan > 0 {
                return;
            }
        }
        let video_id = self.tracks.get(*self.index() as usize).map(|track| track.video_id.clone()).unwrap_or_default();
        let abierto = self.respuestas.0[0].as_str().unwrap_or_default().to_owned();
        // Lo que se le dio a mpv puede llevar `lavf://` delante.
        let origen = if resolver::is_premium(&abierto) {
            sonido::Origen::Red { premium: true }
        } else if abierto.starts_with("https://www.youtube.com/") {
            sonido::Origen::Gancho
        } else if abierto.starts_with("http") || abierto.starts_with("lavf://") {
            sonido::Origen::Red { premium: false }
        } else if crate::descargas::archivo(&video_id).as_deref() == Some(&abierto) {
            sonido::Origen::Descargada
        } else if crate::oidas::es_suya(&abierto) {
            sonido::Origen::Oida { premium: crate::oidas::archivo(&video_id).is_some_and(|(ruta, premium)| ruta == abierto && premium) }
        } else {
            sonido::Origen::Otro
        };
        let (perfil, propio) = audio::profile();
        let puesto = sonido::Puesto {
            modelo: perfil.model.clone(),
            perfil,
            tono: self.tono,
            normal: audio::normal_gain(resolver::loudness(&video_id)),
            salida: salidas::nombre(),
            propio,
        };
        let segun = audio::crossfade() == Crossfade::Auto;
        let paso = match &self.saliente {
            Some((_, cruce)) => Some(sonido::Paso::Fundido { segundos: cruce.dura / self.velocidad, segun, ahora: true }),
            None => self.fundido_hacia().map(|(_, cruce)| sonido::Paso::Fundido { segundos: cruce.dura / self.velocidad, segun, ahora: false }),
        };
        let camino = sonido::camino(&self.respuestas.0, origen, &puesto, paso);
        self.set_sonido(QString::from(&serde_json::to_string(&camino).unwrap_or_default()));
    }

    /// Lleva todos los motores a la salida que toca (la elegida o, si no está, la del sistema). La
    /// canción sigue: mpv solo abre otra salida. Los filtros solo se tocan si cambian.
    fn aplica_salida(mut self: Pin<&mut Self>) {
        self.as_mut().set_salidas(QString::from(&salidas::json()));
        let salida = salidas::efectiva();
        if self.salida_puesta == salida {
            return;
        }
        let antes = std::mem::replace(&mut self.as_mut().rust_mut().salida_puesta, salida.clone());
        eprintln!("salida de audio: {salida}");
        {
            let mut rust = self.as_mut().rust_mut();
            for mpv in Self::motores(&mut rust) {
                let _ = mpv.set_output(&salida);
            }
        }
        if audio::effects_differ(&antes, &salida) {
            self.apply_effects();
        }
    }

    fn aplica_al_acabar(mut self: Pin<&mut Self>) {
        if !seguir() {
            self.as_mut().quita_parecidas();
        }
        self.extend_radio();
    }

    /// Quita lo añadido al final si aún no se ha llegado a ello y ya no toca (se repite la cola o la
    /// opción dice que pare).
    fn quita_parecidas(mut self: Pin<&mut Self>) {
        if seguir() && !*self.repetir() && !*self.repetir_una() {
            return;
        }
        // Lo que venga en camino tampoco.
        if self.contexto.0 != "radio" && self.radio_loading {
            self.as_mut().rust_mut().radio_token += 1;
            self.as_mut().set_radio_loading(false);
        }
        let index = *self.index() as usize;
        let Some(desde) = self.parecidas.as_ref().map(|parecidas| parecidas.desde).filter(|desde| *desde > index) else { return };
        let mut tracks = self.tracks.clone();
        tracks.truncate(desde);
        self.as_mut().rust_mut().parecidas = None;
        self.as_mut().rust_mut().radio_more = None;
        self.set_tracks(tracks);
    }

    fn medir_nivel(mut self: Pin<&mut Self>, on: bool) {
        if self.nivel_on == on {
            return;
        }
        self.as_mut().rust_mut().nivel_on = on;
        if let Some(mpv) = self.as_mut().rust_mut().mpv.as_mut() {
            let _ = mpv.watch_level(on);
        }
        if !on {
            self.set_nivel(0.0);
        }
    }

    fn change_volume(mut self: Pin<&mut Self>, volume: f64) {
        let volume = volume.clamp(0.0, 100.0);
        if let Some(mpv) = self.as_mut().rust_mut().mpv.as_mut() {
            let _ = mpv.set_volume(volume);
        }
        self.as_mut().set_volume(volume);
        // Mover el volumen en silencio es querer oír.
        if self.mudo && volume > 0.0 {
            self.as_mut().alternar_mudo();
        }
        self.apunta();
    }

    fn alternar_mudo(mut self: Pin<&mut Self>) {
        let mudo = !*self.mudo();
        if let Some((saliente, _)) = self.as_mut().rust_mut().saliente.as_mut() {
            let _ = saliente.set_mute(mudo);
        }
        if let Some(mpv) = self.as_mut().rust_mut().mpv.as_mut() {
            let _ = mpv.set_mute(mudo);
        }
        self.as_mut().set_mudo(mudo);
        self.apunta();
    }

    fn enqueue(self: Pin<&mut Self>, item: &QString, next: bool) {
        let Ok(value) = serde_json::from_str::<serde_json::Value>(&item.to_string()) else { return };
        if let Some(track) = track_from(&value) {
            self.insert_tracks(vec![track], next);
            return;
        }
        let Ok(item) = serde_json::from_value::<Item>(value) else { return };
        if item.playlist_id.is_empty() {
            return;
        }
        let qt = self.qt_thread();
        thread::spawn(move || {
            let result = album_queue(&item.playlist_id);
            let _ = qt.queue(move |player| match result {
                Ok(tracks) if !tracks.is_empty() => player.insert_tracks(tracks, next),
                Ok(_) => player.fail("No se encontraron canciones."),
                Err(error) => player.fail(&error),
            });
        });
    }

    fn enqueue_tracks(self: Pin<&mut Self>, tracks: &QString, next: bool) {
        match serde_json::from_str::<Vec<Track>>(&tracks.to_string()) {
            Ok(tracks) if !tracks.is_empty() => self.insert_tracks(tracks, next),
            _ => {}
        }
    }

    fn add_tracks_to_temporal(mut self: Pin<&mut Self>, tracks: &QString) {
        let Ok(added) = serde_json::from_str::<Vec<Track>>(&tracks.to_string()) else { return };
        let mut tracks = std::mem::take(&mut self.as_mut().rust_mut().temporal_tracks);
        tracks.extend(added);
        self.set_temporal_tracks(tracks);
    }

    /// Mete `added` detrás de la pista que suena (`next`) o al final de la cola.
    fn insert_tracks(mut self: Pin<&mut Self>, mut added: Vec<Track>, next: bool) {
        added.iter_mut().for_each(|track| track.invitada = None);
        for track in added.iter().take(3) {
            resolver::prefetch(&track.video_id);
        }
        if self.tracks.is_empty() {
            self.as_mut().new_request();
            self.as_mut().rust_mut().contexto = ("lista".to_owned(), String::new());
            self.as_mut().set_tracks(added);
            self.load(0);
            return;
        }
        let mut tracks = std::mem::take(&mut self.as_mut().rust_mut().tracks);
        let index = *self.index() as usize;
        // «Al final» es al final de lo elegido, delante de lo que añadió la app; si ya suena eso, detrás.
        let fin = self.parecidas.as_ref().map(|parecidas| parecidas.desde).filter(|desde| *desde > index);
        let at = if next { (index + 1).min(tracks.len()) } else { fin.unwrap_or(tracks.len()) };
        if let Some(parecidas) = self.as_mut().rust_mut().parecidas.as_mut() {
            parecidas.entran(at, added.len());
        }
        tracks.splice(at..at, added);
        self.as_mut().set_tracks(tracks);
        self.as_mut().repasa_dj();
        self.prefetch_next();
    }

    fn move_in_queue(mut self: Pin<&mut Self>, from: i32, to: i32) {
        let len = self.tracks.len() as i32;
        if from == to || from < 0 || to < 0 || from >= len || to >= len {
            return;
        }
        let (from, to) = (from as usize, to as usize);
        let current = *self.index() as usize;
        let mut tracks = std::mem::take(&mut self.as_mut().rust_mut().tracks);
        let mut moved = tracks.remove(from);
        // En la cola por épocas, entra en la de su sitio nuevo.
        if !moved.seccion.is_empty() {
            moved.seccion = tracks.get(to.saturating_sub(1)).or(tracks.first()).map(|t| t.seccion.clone()).unwrap_or_default();
        }
        tracks.insert(to, moved);
        if let Some(parecidas) = self.as_mut().rust_mut().parecidas.as_mut() {
            parecidas.mueve(from, to);
        }
        // La pista que suena conserva su sitio en la cola aunque cambie de posición.
        let current = if from == current {
            to
        } else if from < current && to >= current {
            current - 1
        } else if from > current && to <= current {
            current + 1
        } else {
            current
        };
        self.as_mut().set_tracks(tracks);
        self.as_mut().set_index(current as i32);
        self.as_mut().extend_radio();
        self.prefetch_next();
    }

    fn remove_from_queue(mut self: Pin<&mut Self>, index: i32) {
        let current = *self.index();
        if index < 0 || index as usize >= self.tracks.len() || index == current {
            return;
        }
        let vetada = dj::veta(&self.tracks, index as usize);
        self.as_mut().rust_mut().vetadas.extend(vetada);
        let mut tracks = std::mem::take(&mut self.as_mut().rust_mut().tracks);
        tracks.remove(index as usize);
        if let Some(parecidas) = self.as_mut().rust_mut().parecidas.as_mut() {
            parecidas.sale(index as usize);
        }
        self.as_mut().set_tracks(tracks);
        if index < current {
            self.as_mut().set_index(current - 1);
        }
        self.as_mut().extend_radio();
        self.prefetch_next();
    }

    fn descarta(mut self: Pin<&mut Self>, video_id: &QString) {
        let video_id = video_id.to_string();
        let index = *self.index() as usize;
        let suena = self.tracks.get(index).is_some_and(|track| track.video_id == video_id);
        let mut posicion = 0;
        let quedan: Vec<Track> = self
            .tracks
            .iter()
            .filter(|track| {
                let fuera = posicion > index && track.video_id == video_id;
                posicion += 1;
                !fuera
            })
            .cloned()
            .collect();
        if quedan.len() != self.tracks.len() {
            let vetadas: Vec<String> = (index + 1..self.tracks.len())
                .filter(|&i| self.tracks[i].video_id == video_id)
                .filter_map(|i| dj::veta(&self.tracks, i))
                .collect();
            self.as_mut().rust_mut().vetadas.extend(vetadas);
            let desde = self.parecidas.as_ref().map_or(0, |parecidas| parecidas.desde);
            let fuera = self.tracks.iter().take(desde).skip(index + 1).filter(|track| track.video_id == video_id).count();
            if let Some(parecidas) = self.as_mut().rust_mut().parecidas.as_mut() {
                parecidas.desde -= fuera;
            }
            self.as_mut().set_tracks(quedan);
            self.as_mut().extend_radio();
        }
        if suena {
            self.next();
        }
    }

    fn shuffle_queue(mut self: Pin<&mut Self>) {
        let actual = (*self.index()).max(0) as usize;
        // Se mezcla lo tuyo; las del DJ se ponen luego, según quede.
        let corte = self.parecidas.as_ref().map(|parecidas| parecidas.desde);
        let (tuyas, antes) = dj::sin_pendientes(&self.tracks, actual, corte.unwrap_or(0));
        let corte = corte.map(|corte| corte - antes);
        let Some((tracks, sitio)) = baraja_por_tramos(&tuyas, actual, corte, &self.oidas) else { return };
        // Si ha entrado todo otra vez, también las suyas ya oídas.
        let (tracks, otras) = dj::sin_pendientes(&tracks, sitio, corte.unwrap_or(0));
        if let Some(parecidas) = self.as_mut().rust_mut().parecidas.as_mut() {
            parecidas.desde -= antes + otras;
        }
        // Barajada, las épocas ya no van en orden.
        let mut tracks = tracks;
        tracks.iter_mut().for_each(|track| track.seccion.clear());
        self.as_mut().set_tracks(tracks);
        self.as_mut().set_index(sitio as i32);
        self.as_mut().rust_mut().resto_mezclado = true;
        self.as_mut().barajada();
        self.as_mut().extend_radio();
        self.prefetch_next();
    }

    fn vaciar_cola(mut self: Pin<&mut Self>) {
        let index = (*self.index()).max(0) as usize;
        let Some(suena) = self.tracks.get(index).cloned().filter(|_| self.tracks.len() > 1) else { return };
        let dejada = self.deja();
        {
            let mut rust = self.as_mut().rust_mut();
            rust.vaciada = dejada;
            rust.dj_token += 1;
            // Lo que estuviera en camino ya no se quiere.
            rust.radio_token += 1;
            rust.request += 1;
            rust.resto = None;
            rust.resto_cargando = false;
            rust.quieta = true;
            // Después vendrá algo parecido a ella, no la continuación de lo que se ha quitado.
            rust.parecidas = None;
            if rust.contexto.0 != "radio" {
                rust.radio_more = None;
            }
        }
        self.as_mut().set_radio_loading(false);
        self.as_mut().set_tracks(vec![suena]);
        self.set_index(0);
    }

    fn deshacer_vaciado(mut self: Pin<&mut Self>) {
        let Some(Dejada { mut cola, oidas, mut index, .. }) = self.as_mut().rust_mut().vaciada.take() else { return };
        // Mientras tanto ha podido entrar por otro lado una de las del DJ: no vuelve dos veces.
        let ahora: HashSet<&str> = self.tracks.iter().map(|track| track.video_id.as_str()).collect();
        for i in (0..cola.pistas.len()).rev().filter(|&i| i != index).collect::<Vec<_>>() {
            if cola.pistas[i].invitada.is_some() && ahora.contains(cola.pistas[i].video_id.as_str()) {
                cola.pistas.remove(i);
                index -= usize::from(i < index);
                if let Some(parecidas) = cola.parecidas.as_mut() {
                    parecidas.sale(i);
                }
            }
        }
        let actual = (*self.index()).max(0) as usize;
        let Some((pistas, sitio)) = repon(&cola.pistas, index, &self.tracks, actual) else { return };
        if let Some(parecidas) = cola.parecidas.as_mut() {
            parecidas.desde += pistas.len() - cola.pistas.len();
        }
        {
            let mut rust = self.as_mut().rust_mut();
            rust.radio_more = cola.radio;
            rust.resto = cola.resto;
            rust.parecidas = cola.parecidas;
            rust.quieta = cola.quieta;
            rust.vetadas.extend(cola.vetadas);
            rust.oidas.extend(oidas);
        }
        self.as_mut().set_tracks(pistas);
        self.as_mut().set_index(sitio as i32);
        self.as_mut().extend_radio();
        self.prefetch_next();
    }

    fn volver_a_la_anterior(mut self: Pin<&mut Self>) {
        let Some(Dejada { cola, oidas, index, posicion, repetir }) = self.as_mut().rust_mut().anterior.take() else { return };
        // Guarda la de ahora como anterior.
        self.as_mut().new_request();
        let hay = self.anterior.is_some();
        self.as_mut().set_hay_anterior(hay);
        self.as_mut().set_repetir(repetir);
        {
            let mut rust = self.as_mut().rust_mut();
            rust.contexto = cola.contexto;
            rust.radio_more = cola.radio;
            rust.resto = cola.resto;
            rust.parecidas = cola.parecidas;
            rust.quieta = cola.quieta;
            rust.vetadas = cola.vetadas.into_iter().collect();
            rust.oidas = oidas;
        }
        self.as_mut().set_tracks(cola.pistas);
        self.load_at(index, posicion);
    }

    /// Empieza a registrar la pista que acaba de arrancar. La petición a YouTube va en un
    /// hilo: el arranque de la pista no la espera.
    fn begin_listen(mut self: Pin<&mut Self>) {
        let token = self.load_token;
        let position = *self.position();
        let video_id = self.tracks.get(*self.index() as usize).map(|track| track.video_id.clone());
        let Some(video_id) = video_id.filter(|_| history::active()) else {
            self.as_mut().rust_mut().listen = None;
            return;
        };
        self.as_mut().rust_mut().listen = Some(Listen { token, report: None, from: position, last: position });
        let qt = self.qt_thread();
        thread::spawn(move || match history::start(&video_id) {
            Ok(report) => {
                let _ = qt.queue(move |mut player| {
                    if let Some(listen) = player.as_mut().rust_mut().listen.as_mut().filter(|l| l.token == token) {
                        listen.report = Some(report);
                    }
                });
            }
            Err(error) => eprintln!("historial de {video_id}: {error}"),
        });
    }

    /// Sigue la posición para saber qué tramos se escucharon de verdad.
    fn track_listen(mut self: Pin<&mut Self>, position: f64) {
        let duration = *self.duration();
        let one = *self.repetir_una();
        let Some(listen) = self.listen.as_ref() else { return };
        let (from, last) = (listen.from, listen.last);
        // Con «repetir la canción», cada vuelta es una escucha nueva.
        if one && position < 2.0 && duration > 0.0 && last > duration - 5.0 {
            self.as_mut().end_listen();
            self.as_mut().begin_listen();
            return;
        }
        let jumped = position < last - 1.0 || position > last + 5.0;
        if jumped || last - from >= 30.0 {
            self.as_mut().flush_listen();
        }
        if let Some(listen) = self.as_mut().rust_mut().listen.as_mut() {
            if jumped {
                listen.from = position;
            }
            listen.last = position;
        }
    }

    /// Envía el tramo escuchado desde el último aviso.
    fn flush_listen(mut self: Pin<&mut Self>) {
        let mut rust = self.as_mut().rust_mut();
        let Some(listen) = rust.listen.as_mut() else { return };
        let Some(report) = listen.report.clone() else { return };
        let (from, to) = (listen.from, listen.last);
        if to - from < 1.0 {
            return;
        }
        listen.from = to;
        thread::spawn(move || {
            if let Err(error) = history::watched(&report, from, to) {
                eprintln!("historial: {error}");
            }
        });
    }

    /// Avisa a los plugins (y a la historia local) de que la pista anunciada deja de sonar: con
    /// `saltada` si no terminó sola, y con los segundos escuchados de verdad.
    fn cerrar_escucha(mut self: Pin<&mut Self>, saltada: bool) {
        let escuchado = std::mem::take(&mut self.as_mut().rust_mut().escuchado);
        self.as_mut().rust_mut().ultima_posicion = None;
        self.guarda_oida(escuchado);
        if self.announced {
            plugins::emit(plugins::Event::Ended { saltada, segundos_escuchados: escuchado.round() as u32 });
        }
    }

    /// Si se ha escuchado de verdad, la canción se queda en el equipo (`oidas`).
    fn guarda_oida(&self, escuchado: f64) {
        if !self.announced || !plugins::should_scrobble(*self.duration(), escuchado) || crate::historia::privada() {
            return;
        }
        let Some(mut track) = self.oyendo.clone() else { return };
        if track.duration <= 0.0 {
            track.duration = *self.duration();
        }
        track.thumb = crate::descargas::miniatura_publica(&track.video_id, &track.thumb);
        crate::oidas::escuchada(&track, &self.lyrics().to_string());
    }

    /// Mide el tiempo escuchado (solo el avance normal: un salto dentro de la pista no suma) y,
    /// con «repetir la canción», cierra cada vuelta como una escucha y anuncia la siguiente.
    fn seguir_escucha(mut self: Pin<&mut Self>, position: f64) {
        let duration = *self.duration();
        let anterior = self.as_mut().rust_mut().ultima_posicion.replace(position);
        let Some(anterior) = anterior else { return };
        if *self.repetir_una() && self.announced && position < 2.0 && duration > 0.0 && anterior > duration - 5.0 {
            self.as_mut().cerrar_escucha(false);
            self.as_mut().rust_mut().ultima_posicion = Some(position);
            self.as_mut().rust_mut().announced = false;
            self.as_mut().announce();
            return;
        }
        let delta = position - anterior;
        if *self.playing() && delta > 0.0 && delta < 2.0 {
            self.as_mut().rust_mut().escuchado += delta;
        }
    }

    fn end_listen(mut self: Pin<&mut Self>) {
        self.as_mut().flush_listen();
        self.as_mut().rust_mut().listen = None;
    }

    /// Empieza una petición de reproducción nueva: las respuestas de las anteriores se descartan
    /// (`request`) y se quita el error que hubiera.
    fn new_request(mut self: Pin<&mut Self>) -> u64 {
        if let Some(dejada) = self.deja() {
            self.as_mut().rust_mut().anterior = Some(dejada);
            self.as_mut().set_hay_anterior(true);
        }
        let request = self.request + 1;
        self.as_mut().rust_mut().request = request;
        self.as_mut().rust_mut().oidas.clear();
        // Una cola nueva deja de ser la radio anterior.
        {
            let mut rust = self.as_mut().rust_mut();
            rust.radio_more = None;
            rust.radio_vacias = 0;
            rust.resto = None;
            rust.resto_cargando = false;
            rust.resto_mezclado = false;
            rust.cola_pendiente = false;
            rust.parecidas = None;
            rust.espera_mas = false;
            rust.vaciada = None;
            rust.quieta = false;
            rust.dj_token += 1;
            rust.vetadas.clear();
        }
        self.as_mut().set_dj_loading(false);
        self.as_mut().set_dj_pedido(false);
        self.as_mut().set_radio_loading(false);
        self.set_error(QString::default());
        request
    }

    fn fail(mut self: Pin<&mut Self>, message: &str) {
        self.as_mut().set_loading(false);
        self.as_mut().set_error(QString::from(message));
    }

    /// Las que quedan por sonar de `esta` pasan a la edición de aquí (`ediciones.rs`), con su título de siempre.
    fn cambia_edicion(mut self: Pin<&mut Self>, esta: &str, otra: &str) {
        let suena = *self.index() as usize;
        let toca = |(sitio, track): (usize, &Track)| sitio != suena && track.video_id == esta;
        if !self.tracks.iter().enumerate().any(toca) {
            return;
        }
        let mut tracks = self.tracks.clone();
        for (_, track) in tracks.iter_mut().enumerate().filter(|(sitio, track)| toca((*sitio, track))) {
            track.pasa_a(otra);
        }
        self.as_mut().set_tracks(tracks);
    }

    /// La pista `index` suena con otra edición (`resolver::alternative`): la cola la apunta para
    /// que «Me gusta», el historial y los plugins vayan a la que suena.
    fn replace_video_id(mut self: Pin<&mut Self>, index: usize, video_id: &str) {
        let mut tracks = self.tracks.clone();
        let Some(track) = tracks.get_mut(index) else { return };
        track.pasa_a(video_id);
        let track = track.clone();
        self.as_mut().rust_mut().oidas.insert(track.video_id.clone());
        self.as_mut().rust_mut().oyendo = Some(track);
        self.as_mut().set_tracks(tracks);
    }

    fn set_tracks(mut self: Pin<&mut Self>, tracks: Vec<Track>) {
        let json = serde_json::to_string(&tracks).unwrap_or_default();
        self.as_mut().olvida_siguiente();
        self.as_mut().rust_mut().tracks = tracks;
        let len = self.tracks.len();
        if self.parecidas.as_ref().is_some_and(|parecidas| parecidas.desde >= len) {
            self.as_mut().rust_mut().parecidas = None;
        }
        self.apunta_cola();
        let (desde, titulo) = self.parecidas.as_ref().map_or((-1, String::new()), |p| (p.desde as i32, p.titulo.clone()));
        self.as_mut().set_parecidas_a(QString::from(&titulo));
        self.as_mut().set_parecidas_desde(desde);
        self.as_mut().set_queue(QString::from(&json));
    }

    /// Instala la cola recibida de la red. Si la primera canción ya estaba sonando
    /// (`started`), solo completa sus datos; si no, empieza por la primera pista.
    fn adopt_queue(mut self: Pin<&mut Self>, mut tracks: Vec<Track>, started: bool) {
        if !started {
            self.as_mut().set_tracks(tracks);
            self.load(0);
            return;
        }

        let (current, prev_album) = self
            .tracks
            .first()
            .map(|track| (track.video_id.clone(), track.album.clone()))
            .unwrap_or_default();
        let at = tracks.iter().position(|track| track.video_id == current).unwrap_or(0);
        if tracks[at].album.is_empty() && !prev_album.is_empty() {
            tracks[at].album = prev_album;
        }
        let track = tracks[at].clone();
        self.as_mut().set_tracks(tracks);
        self.as_mut().set_index(at as i32);
        // La cola trae el artista limpio y la duración; con eso la letra se encuentra mejor.
        self.as_mut().set_artist(QString::from(&track.artist));
        self.as_mut().fetch_lyrics(track);
        self.as_mut().prefetch_next();
        self.extend_radio();
    }

    /// Al acercarse al final de la cola pide más música y la añade detrás, sin repetir ninguna: las
    /// siguientes de la radio que suena o, si se acaba un disco o una lista, algo parecido a su última
    /// canción (opción `alAcabar`).
    fn extend_radio(mut self: Pin<&mut Self>) {
        self.as_mut().repasa_dj();
        if self.radio_loading || self.cola_pendiente || self.resto_cargando {
            return;
        }
        if self.quieta && self.quedan(*self.position()) > ULTIMO_INTENTO {
            return;
        }
        self.as_mut().rust_mut().quieta = false;
        // Primero, lo elegido entero: también si se repite o si después toca parar.
        if self.resto.is_some() {
            self.trae_resto();
            return;
        }
        // Lo parecido se parece a lo tuyo, no a lo que ha metido el DJ.
        let Some(ultima) = self.tracks.iter().rev().find(|track| track.invitada.is_none()).or(self.tracks.last()).cloned() else { return };
        let quedan = self.tracks.len().saturating_sub(*self.index() as usize + 1);
        let repite = *self.repetir() || *self.repetir_una();
        let radio = self.contexto.0 == "radio";
        let Some(mas) = toca_mas(quedan, radio, self.radio_more.as_deref(), seguir(), repite, &ultima.video_id) else { return };
        self.as_mut().set_radio_loading(true);
        let token = self.radio_token + 1;
        self.as_mut().rust_mut().radio_token = token;
        let request = self.request;
        let qt = self.qt_thread();
        thread::spawn(move || {
            let result = match &mas {
                Mas::Sigue(continuation) => ytm::queue_more(continuation),
                Mas::De(video_id) => ytm::queue_page(video_id, ""),
            };
            let _ = qt.queue(move |mut player| {
                if player.request != request || player.radio_token != token {
                    return;
                }
                player.as_mut().set_radio_loading(false);
                let espera = std::mem::take(&mut player.as_mut().rust_mut().espera_mas);
                let (mut added, more) = match result {
                    Ok(page) => (page.tracks, page.radio),
                    Err(error) => {
                        // Sin más radio la cola acaba como siempre; se reintenta en la próxima pista.
                        eprintln!("radio: {error}");
                        return;
                    }
                };
                player.as_mut().rust_mut().radio_more = more;
                rechazadas::filtra(&mut added, "");
                let added = solo_nuevas(&player.tracks, &player.oidas, added);
                if added.is_empty() {
                    // Todo repetido: la página siguiente, pero no sin fin.
                    player.as_mut().rust_mut().radio_vacias += 1;
                    if player.radio_vacias < RADIO_VACIAS && player.radio_more.is_some() {
                        player.as_mut().rust_mut().espera_mas = espera;
                        player.extend_radio();
                    }
                    return;
                }
                player.as_mut().rust_mut().radio_vacias = 0;
                let mut tracks = player.tracks.clone();
                let before = tracks.len();
                // La radio de una canción suelta no tiene tramo aparte: toda ella es parecida.
                if !radio && player.parecidas.is_none() {
                    player.as_mut().rust_mut().parecidas =
                        Some(Parecidas { desde: before, titulo: ultima.title, video_id: ultima.video_id });
                }
                tracks.extend(added);
                eprintln!("radio: +{} canciones (cola de {})", tracks.len() - before, tracks.len());
                player.as_mut().set_tracks(tracks);
                if espera {
                    player.load(before);
                } else {
                    player.as_mut().repasa_dj();
                    player.as_mut().prefetch_next();
                }
            });
        });
    }

    /// Quita las del DJ que no han sonado.
    fn quita_invitadas(mut self: Pin<&mut Self>) {
        let actual = (*self.index()).max(0) as usize;
        let corte = self.parecidas.as_ref().map_or(0, |parecidas| parecidas.desde);
        let (tracks, antes) = dj::sin_pendientes(&self.tracks, actual, corte);
        if tracks.len() == self.tracks.len() {
            return;
        }
        if let Some(parecidas) = self.as_mut().rust_mut().parecidas.as_mut() {
            parecidas.desde -= antes;
        }
        self.set_tracks(tracks);
    }

    fn aplica_dj(mut self: Pin<&mut Self>) {
        // Al arrancar aún no hay cola, y lo vetado de la que se recupera vale.
        if self.tracks.is_empty() {
            return;
        }
        {
            let mut rust = self.as_mut().rust_mut();
            rust.dj_token += 1;
            rust.vetadas.clear();
            rust.dj_nada.clear();
        }
        self.as_mut().set_dj_loading(false);
        self.as_mut().set_dj_pedido(dj::manera().is_some());
        self.as_mut().quita_invitadas();
        self.as_mut().repasa_dj();
        self.prefetch_next();
    }

    /// La que suena está por acabar o la siguiente ya está preparada: tocar la cola ahora rompería el empalme, el
    /// fundido o la precarga. En una canción recién empezada, por corta que sea, aún hay tiempo.
    fn cola_asentada(&self) -> bool {
        asentada(*self.position(), *self.duration(), self.velocidad, self.siguiente.is_some() || self.reserva.is_some())
    }

    /// Pone las invitadas que faltan entre las próximas canciones y, si no se sabe cuáles, las busca. Con el DJ
    /// apagado, quita las que queden (una cola recuperada).
    fn repasa_dj(mut self: Pin<&mut Self>) {
        let Some(manera) = dj::manera() else {
            self.quita_invitadas();
            return;
        };
        if self.dj_loading || self.cola_pendiente {
            return;
        }
        let semillas: Vec<Track> = if self.dj_pedido {
            let Some(sitio) = self.primer_hueco_dj() else {
                self.as_mut().set_dj_pedido(false);
                self.aviso(QString::from(&crate::i18n::t("Esta canción está acabando: el DJ entra en la próxima")), false);
                return;
            };
            vec![self.tracks[sitio - 1].clone()]
        } else if *self.repetir_una() || self.cola_asentada() {
            return;
        } else {
            self.huecos_dj().into_iter().map(|sitio| self.tracks[sitio - 1].clone()).filter(|track| !self.dj_nada.contains(&track.video_id)).collect()
        };
        if semillas.is_empty() {
            return;
        }
        let token = self.dj_token + 1;
        self.as_mut().rust_mut().dj_token = token;
        self.as_mut().set_dj_loading(true);
        let (cola, oidas, qt) = (self.tracks.clone(), self.oidas.clone(), self.qt_thread());
        thread::spawn(move || {
            let (candidatas, fallo) = dj::busca(manera, &semillas, &cola, &oidas);
            let _ = qt.queue(move |mut player| {
                if player.dj_token != token {
                    return;
                }
                player.as_mut().set_dj_loading(false);
                if player.dj_pedido {
                    player.pon_primera(candidatas, fallo);
                } else {
                    player.pon_invitadas(candidatas, fallo.is_some());
                }
            });
        });
    }

    /// Dónde acaba lo que se puede mezclar: lo elegido o, si ya suena lo parecido que puso la app, toda la cola.
    fn fin_dj(&self) -> usize {
        let actual = (*self.index()).max(0) as usize;
        self.parecidas.as_ref().map(|parecidas| parecidas.desde).filter(|desde| actual < *desde).unwrap_or(self.tracks.len())
    }

    fn huecos_dj(&self) -> Vec<usize> {
        dj::huecos(&self.tracks, (*self.index()).max(0) as usize, self.fin_dj(), dj::cada(), &self.oidas, &self.vetadas)
    }

    fn primer_hueco_dj(&self) -> Option<usize> {
        dj::primer_hueco(&self.tracks, (*self.index()).max(0) as usize, self.fin_dj(), self.cola_asentada())
    }

    /// La primera al encenderlo: entra ya, y se dice cuál es o por qué no hay ninguna.
    fn pon_primera(mut self: Pin<&mut Self>, candidatas: dj::Candidatas, fallo: Option<String>) {
        self.as_mut().set_dj_pedido(false);
        let elegida = self.primer_hueco_dj().and_then(|sitio| {
            let suyas = candidatas.get(&self.tracks[sitio - 1].video_id)?;
            dj::elige(suyas, &self.tracks, &self.oidas, self.tracks.get(sitio)).map(|elegida| (sitio, elegida))
        });
        let Some((sitio, mut elegida)) = elegida else {
            let mensaje = match &fallo {
                Some(_) => crate::i18n::t("El DJ no ha podido buscar: YouTube Music no responde"),
                None => crate::i18n::t("El DJ no encuentra nada que pegue con esta: probará con las siguientes"),
            };
            self.as_mut().aviso(QString::from(&mensaje), true);
            if fallo.is_none() {
                self.repasa_dj();
            }
            return;
        };
        let mut tracks = self.tracks.clone();
        elegida.seccion = tracks[sitio - 1].seccion.clone();
        let mensaje = crate::i18n::tf("El DJ ha metido «{0}» en la cola", &[&elegida.title]);
        tracks.insert(sitio, elegida);
        if let Some(parecidas) = self.as_mut().rust_mut().parecidas.as_mut() {
            parecidas.entran(sitio, 1);
        }
        eprintln!("dj: la primera, en el sitio {sitio} (cola de {})", tracks.len());
        self.as_mut().set_tracks(tracks);
        self.as_mut().aviso(QString::from(&mensaje), false);
        self.as_mut().repasa_dj();
        self.prefetch_next();
    }

    /// Mete las que se han encontrado en los huecos que haya ahora: la cola ha podido cambiar mientras tanto.
    fn pon_invitadas(mut self: Pin<&mut Self>, candidatas: dj::Candidatas, con_fallo: bool) {
        // Si ya no es momento, en la próxima canción: lo encontrado está guardado.
        if self.cola_asentada() {
            return;
        }
        let mut tracks = self.tracks.clone();
        let (mut puestas, mut nada) = (0, Vec::new());
        for sitio in self.huecos_dj() {
            let sitio = sitio + puestas;
            let semilla = &tracks[sitio - 1].video_id;
            let Some(suyas) = candidatas.get(semilla) else { continue };
            let Some(mut elegida) = dj::elige(suyas, &tracks, &self.oidas, tracks.get(sitio)) else {
                nada.push(semilla.clone());
                continue;
            };
            // Dentro de un tramo es de ese tramo: no corta su etiqueta.
            elegida.seccion = tracks[sitio - 1].seccion.clone();
            tracks.insert(sitio, elegida);
            if let Some(parecidas) = self.as_mut().rust_mut().parecidas.as_mut() {
                parecidas.entran(sitio, 1);
            }
            puestas += 1;
        }
        self.as_mut().rust_mut().dj_nada.extend(nada);
        if puestas > 0 {
            eprintln!("dj: +{puestas} canciones (cola de {})", tracks.len());
            self.as_mut().set_tracks(tracks);
            self.prefetch_next();
        }
        // Las que no cabían en la tanda. Sin red, en la próxima canción.
        if !con_fallo {
            self.repasa_dj();
        }
    }

    /// Trae la página siguiente de la lista elegida y, tras ella, las demás, una detrás de otra: así se
    /// repite y se baraja la lista entera. Si falla, se vuelve a intentar en la próxima pista.
    fn trae_resto(mut self: Pin<&mut Self>) {
        let Some(continuation) = self.resto.clone() else { return };
        self.as_mut().rust_mut().resto_cargando = true;
        let request = self.request;
        let qt = self.qt_thread();
        thread::spawn(move || {
            let result = ytm::queue_more(&continuation);
            let _ = qt.queue(move |mut player| {
                if player.request != request {
                    return;
                }
                player.as_mut().rust_mut().resto_cargando = false;
                let espera = std::mem::take(&mut player.as_mut().rust_mut().espera_mas);
                let page = match result {
                    Ok(page) => page,
                    Err(error) => {
                        eprintln!("lista: {error}");
                        return;
                    }
                };
                // Una página vacía no trae nada más, diga lo que diga.
                player.as_mut().rust_mut().resto = page.rest.filter(|_| !page.tracks.is_empty());
                if !page.tracks.is_empty() {
                    // Lo que llega se mezcla con lo que queda: las del DJ se ponen después.
                    if player.resto_mezclado {
                        player.as_mut().quita_invitadas();
                    }
                    let (tracks, before) = (player.tracks.clone(), player.tracks.len());
                    let desde = player.resto_mezclado.then_some(*player.index() as usize + 2);
                    let tracks = con_resto(tracks, page.tracks, desde);
                    eprintln!("lista: +{} canciones (cola de {})", tracks.len() - before, tracks.len());
                    player.as_mut().set_tracks(tracks);
                    if espera {
                        player.as_mut().load(before);
                    } else {
                        player.as_mut().prefetch_next();
                    }
                }
                player.extend_radio();
            });
        });
    }

    /// Si pedir música falló y la última está por acabar, se intenta una vez más.
    fn ultimo_intento(mut self: Pin<&mut Self>, position: f64) {
        let duration = *self.duration();
        if duration <= 0.0 || self.quedan(position) > ULTIMO_INTENTO || self.ultimo_intento == self.load_token || self.tras_esta().is_some() {
            return;
        }
        let token = self.load_token;
        self.as_mut().rust_mut().ultimo_intento = token;
        self.extend_radio();
    }

    /// Arranca mpv la primera vez que hace falta (o lo sustituye si murió inesperadamente).
    fn ensure_engine(mut self: Pin<&mut Self>) -> bool {
        if let Some(mpv) = self.as_mut().rust_mut().mpv.as_mut() {
            if mpv.alive() {
                return true;
            }
            eprintln!("mpv: el proceso anterior había terminado; se arranca uno nuevo");
            self.as_mut().rust_mut().mpv = None;
        }
        let generation = self.generaciones + 1;
        self.as_mut().rust_mut().generaciones = generation;
        self.as_mut().rust_mut().mpv_generation = generation;
        let qt = self.qt_thread();
        let engine = Mpv::spawn(move |event| {
            // La hora se toma al llegar el aviso y no cuando el hilo de Qt lo atiende.
            let at = Instant::now();
            let _ = qt.queue(move |player| player.on_event(generation, event, at));
        });
        match engine {
            Ok(mut mpv) => {
                let _ = mpv.set_volume(*self.volume());
                if *self.mudo() {
                    let _ = mpv.set_mute(true);
                }
                // Siempre: aunque no haya efectos, el medidor de nivel va detrás.
                let _ = mpv.set_effects(&audio::effects(0.0));
                if self.nivel_on {
                    let _ = mpv.watch_level(true);
                }
                if *self.repetir_una() && !self.apaga_al_acabar() {
                    let _ = mpv.set_loop_file(true);
                }
                self.as_mut().rust_mut().mpv = Some(mpv);
                true
            }
            Err(error) => {
                self.fail(&format!("No se pudo iniciar el motor de audio (mpv): {error}"));
                false
            }
        }
    }

    fn load(self: Pin<&mut Self>, index: usize) {
        self.load_at(index, 0.0);
    }

    /// Pasa a la pista `index` en `posicion`: cierra la escucha anterior y publica sus datos. No toca
    /// mpv.
    fn entra(mut self: Pin<&mut Self>, index: usize, posicion: f64) -> Option<Track> {
        let track = self.tracks.get(index).cloned()?;
        // La cola vuelve a empezar: las del DJ ya oídas no, y buscará otras.
        let da_la_vuelta = index == 0 && *self.repetir() && self.tracks.len() > 1 && *self.index() as usize + 1 == self.tracks.len();
        if self.retried != Some(index) {
            self.as_mut().rust_mut().retried = None;
        }

        let saltada = !std::mem::take(&mut self.as_mut().rust_mut().fin_natural);
        self.as_mut().cerrar_escucha(saltada);
        self.as_mut().end_listen();
        // Limpia la animada ANTES de emitir `index`/`title`/`artist`: sus señales disparan
        // `buscar_animada` desde QML y, si se limpiara después, el cambio de `animada_token`
        // descartaría el resultado recién pedido.
        self.as_mut().clear_animada();
        self.as_mut().set_index(index as i32);
        self.as_mut().set_title(QString::from(&track.title));
        self.as_mut().set_artist(QString::from(&track.artist));
        self.as_mut().set_thumb(QString::from(&track.thumb));
        self.as_mut().set_duration(track.duration);
        self.as_mut().set_position(posicion);
        self.as_mut().set_error(QString::default());
        {
            let mut rust = self.as_mut().rust_mut();
            rust.oidas.insert(track.video_id.clone());
            rust.oyendo = Some(track.clone());
            rust.last_resolve_error.clear();
            rust.announced = false;
            rust.load_token += 1;
            rust.load_started = Some(Instant::now());
            rust.en_espera = None;
            rust.espera_mas = false;
            rust.siguiente = None;
            rust.provisional = false;
            rust.mejor = None;
            rust.relevo = None;
            rust.suplente = None;
            rust.relevo_pedido = false;
            rust.reloj = None;
            rust.adelantada = false;
            rust.dj_nada.clear();
            // La siguiente es otra: `vigila_adelanto` la vuelve a mirar.
            rust.siguiente_vista.1 = None;
            rust.desde = posicion;
            rust.apuntada = posicion;
            rust.cargada.clear();
        }
        if da_la_vuelta {
            self.as_mut().quita_invitadas();
        }
        self.apunta();
        self.as_mut().pon_forma(&track.video_id);
        analisis::pide(&track.video_id);
        Some(track)
    }

    /// Si de la pista `index` ya se sabe que aquí solo suena otra edición, la pone antes de cargarla.
    fn pon_edicion(mut self: Pin<&mut Self>, index: usize) {
        let Some(otra) = self.tracks.get(index).and_then(|track| resolver::known_alternative(&track.video_id)) else { return };
        let mut tracks = self.tracks.clone();
        tracks[index].pasa_a(&otra);
        self.as_mut().set_tracks(tracks);
    }

    /// Carga la pista `index` y la hace sonar desde `desde` segundos.
    fn load_at(mut self: Pin<&mut Self>, index: usize, desde: f64) {
        let defer_lyrics = std::mem::take(&mut self.as_mut().rust_mut().defer_lyrics);
        if index >= self.tracks.len() || !self.as_mut().ensure_engine() {
            return;
        }
        self.as_mut().corta_fundido();
        analisis::arranca_pista();
        self.as_mut().pon_edicion(index);
        let Some(track) = self.as_mut().entra(index, desde) else { return };
        self.as_mut().set_loading(true);
        self.as_mut().rust_mut().pedida = Some(Instant::now());
        let token = self.load_token;

        match debug_audio(index).or_else(|| resolver::cached(&track.video_id)) {
            // Ya resuelta: suena en unas décimas.
            Some(url) => self.as_mut().start_stream(Some(&url), &track.video_id),
            None => {
                if resolver::fast_meanwhile(&track.video_id) && self.sin_mientras.as_deref() != Some(&track.video_id) {
                    self.as_mut().suena_mientras(index, &track, token);
                }
                let qt = self.qt_thread();
                let video_id = track.video_id.clone();
                let pista = track.clone();
                thread::spawn(move || {
                    let mut result = resolver::resolve(&video_id);
                    let mut replacement = None;
                    if result.as_ref().is_err_and(|error| resolver::not_here(&video_id, error)) {
                        let otra = if pista.edicion_de.is_empty() {
                            // Guardada en la edición de otro país: la de aquí.
                            resolver::alternative(&video_id, &pista.title, &pista.artist, pista.duration)
                        } else {
                            // La que se puso en su lugar ha dejado de valer (la han retirado, o estás en el
                            // país de la que se eligió): vuelve a la elegida.
                            crate::ediciones::olvida(&pista.edicion_de);
                            resolver::resolve(&pista.edicion_de).map(|url| (pista.edicion_de.clone(), url))
                        };
                        match otra {
                            Ok((other, url)) => {
                                result = Ok(url);
                                replacement = Some(other);
                            }
                            // Sin sesión puede ser de las que solo da a cuentas: ese aviso es más útil.
                            Err(error) if !resolver::unavailable(&error) => result = Err(error),
                            Err(_) => {}
                        }
                    }
                    let _ = qt.queue(move |mut player| {
                        if player.load_token != token {
                            return;
                        }
                        // Ya suena en calidad normal: la Premium la releva; otra cosa no mejora nada.
                        if player.provisional {
                            player.as_mut().avisa_premium();
                            // La misma grabación: esta edición, o la que ya suena en su lugar.
                            let puesta = player.tracks.get(index).map(|track| track.video_id.clone());
                            let la_misma = replacement.is_none() || replacement == puesta;
                            if let Ok(url) = result {
                                if resolver::is_premium(&url) && la_misma {
                                    player.mejora(url);
                                    return;
                                }
                            }
                            player.as_mut().rust_mut().suplente = None;
                            return;
                        }
                        match &result {
                            Err(error) if error == resolver::NEEDS_SESSION => {
                                player.fail(&resolver::user_error(error, false));
                                return;
                            }
                            // Ni aquí ni en otra edición: mpv pediría lo mismo y tardaría en decirlo.
                            Err(error) if resolver::unavailable(error) => {
                                player.fail(&resolver::user_error(error, true));
                                return;
                            }
                            Err(error) => {
                                eprintln!("{error}; se usa el gancho de yt-dlp de mpv");
                                player.as_mut().rust_mut().last_resolve_error = error.clone();
                            }
                            Ok(_) => {}
                        }
                        let playing = match replacement {
                            Some(other) => {
                                player.as_mut().replace_video_id(index, &other);
                                other
                            }
                            None => video_id,
                        };
                        player.start_stream(result.ok().as_deref(), &playing);
                    });
                });
            }
        }
        if defer_lyrics {
            // La de la pista anterior no debe quedarse en pantalla mientras llega la cola.
            self.as_mut().clear_lyrics();
        } else {
            self.as_mut().fetch_lyrics(track);
        }
        self.extend_radio();
    }

    /// Pide la pista por la vía rápida para que suene mientras llega la Premium. Si llega antes la
    /// Premium, no hace nada.
    fn suena_mientras(mut self: Pin<&mut Self>, index: usize, track: &Track, token: u64) {
        self.as_mut().prepara_suplente(token);
        let track = track.clone();
        let qt = self.qt_thread();
        thread::spawn(move || {
            // Si esta vía no la da, se espera a la otra: el aviso, si toca, lo dará ella.
            // Lo que ya se guardó al oírla es más rápido todavía, y suena sin red.
            let guardada = crate::oidas::archivo(&track.video_id).map(|(ruta, _)| Ok(ruta));
            let suena = match guardada.unwrap_or_else(|| crate::stream::resolve(&track.video_id)) {
                Ok(url) => Some((track.video_id.clone(), url)),
                // De otro país: la edición de aquí se busca ya, sin esperar a que yt-dlp diga lo mismo.
                Err(error) if resolver::unavailable(&error) => {
                    resolver::alternative_now(&track.video_id, &track.title, &track.artist, track.duration).ok()
                }
                Err(_) => None,
            };
            let Some((video_id, url)) = suena else { return };
            let _ = qt.queue(move |mut player| {
                if player.load_token == token && player.cargada.is_empty() {
                    if video_id != track.video_id {
                        player.as_mut().replace_video_id(index, &video_id);
                    }
                    player.as_mut().start_stream(Some(&url), &video_id);
                    player.as_mut().rust_mut().provisional = true;
                }
            });
        });
    }

    /// Ha llegado la URL Premium de la que ya suena: arranca el motor que la va a relevar.
    fn mejora(mut self: Pin<&mut Self>, url: String) {
        if self.mejor.is_none() {
            eprintln!("Premium lista a los {} ms", self.pedida.map_or(0, |pedida| pedida.elapsed().as_millis()));
        }
        self.as_mut().rust_mut().mejor = Some(url.clone());
        // Aún no suena (se intenta con su primera posición) o está en pausa (se usa al seguir).
        if !*self.playing() || *self.loading() || self.reloj.is_none() {
            return;
        }
        self.as_mut().rust_mut().relevo_pedido = true;
        if self.quedan(*self.position()) < RELEVO_MINIMO {
            return;
        }
        let Some((generation, mut mpv)) = self.as_mut().rust_mut().suplente.take() else {
            // Todavía se está abriendo: al llegar lo intenta otra vez.
            self.as_mut().rust_mut().relevo_pedido = false;
            return;
        };
        let video_id = self.tracks.get(*self.index() as usize).map(|track| track.video_id.clone()).unwrap_or_default();
        let Some(posicion) = self.posicion_exacta(Instant::now()) else { return };
        let objetivo = posicion + VENTAJA * self.velocidad;
        if mpv.load_paused(&url, objetivo, &PlayerRust::cadena(&video_id)).is_ok() {
            self.as_mut().rust_mut().relevo =
                Some(Relevo { generation, mpv, objetivo, medidas: Vec::new(), ajustes: 0, parado: true, codec: String::new(), kbps: 0.0, url });
        }
    }

    /// Abre en silencio el motor que hará el relevo, para no pagar su arranque cuando llegue la Premium.
    fn prepara_suplente(mut self: Pin<&mut Self>, token: u64) {
        let generation = self.generaciones + 1;
        self.as_mut().rust_mut().generaciones = generation;
        let (eventos, qt) = (self.qt_thread(), self.qt_thread());
        thread::spawn(move || {
            let motor = Mpv::spawn(move |event| {
                let at = Instant::now();
                let _ = eventos.queue(move |player| player.on_event(generation, event, at));
            });
            match motor {
                Ok(mut mpv) => {
                    let _ = mpv.set_volume(0.0);
                    let _ = qt.queue(move |mut player| {
                        if player.load_token == token {
                            player.as_mut().rust_mut().suplente = Some((generation, mpv));
                        }
                    });
                }
                Err(error) => eprintln!("relevo: {error}"),
            }
        });
    }

    /// El motor de relevo está listo en `objetivo`: le quita la pausa cuando la que suena llegue ahí o, si
    /// ya ha pasado, salta un poco más adelante.
    fn lanza_relevo(mut self: Pin<&mut Self>) {
        let Some(suena) = self.posicion_exacta(Instant::now()) else { return };
        let (demora, velocidad) = (self.demora, self.velocidad);
        let qt = self.qt_thread();
        let mut rust = self.as_mut().rust_mut();
        let Some(relevo) = rust.relevo.as_mut() else { return };
        let falta = (relevo.objetivo - suena) / velocidad - demora;
        if falta < 0.0 {
            relevo.objetivo = suena + (VENTAJA_SALTO + demora.max(0.0)) * velocidad;
            let _ = relevo.mpv.seek(relevo.objetivo);
            return;
        }
        let generation = relevo.generation;
        thread::spawn(move || {
            thread::sleep(Duration::from_secs_f64(falta.min(5.0)));
            let _ = qt.queue(move |mut player| {
                let mut rust = player.as_mut().rust_mut();
                if let Some(relevo) = rust.relevo.as_mut().filter(|relevo| relevo.generation == generation) {
                    let _ = relevo.mpv.set_pause(false);
                    relevo.parado = false;
                }
            });
        });
    }

    /// Por dónde va la que suena en el instante `at`.
    fn posicion_exacta(&self, at: Instant) -> Option<f64> {
        let (posicion, cuando) = self.reloj?;
        let pasa = |tiempo: Duration| tiempo.as_secs_f64() * self.velocidad;
        Some(if at >= cuando { posicion + pasa(at - cuando) } else { posicion - pasa(cuando - at) })
    }

    /// Avisos del motor de relevo: listo, lo lanza; sonando en silencio, mide cuánto se aparta de la que
    /// suena, lo corrige si hace falta y, a la par, hace el cambio.
    fn on_relevo(mut self: Pin<&mut Self>, event: Event, at: Instant) {
        let suena = self.posicion_exacta(at);
        let ultimo = self.reloj.map(|(_, cuando)| at.saturating_duration_since(cuando).as_secs_f64());
        let (volumen, velocidad) = (*self.volume(), self.velocidad);
        let mut rust = self.as_mut().rust_mut();
        let Some(relevo) = rust.relevo.as_mut() else { return };
        match event {
            Event::Codec(codec) => relevo.codec = codec,
            Event::Bitrate(kbps) => relevo.kbps = kbps,
            Event::Started if relevo.parado => self.lanza_relevo(),
            Event::Position(posicion) if !relevo.parado => {
                // Sin noticias frescas de la que suena no hay con qué comparar.
                let Some(suena) = suena.filter(|_| ultimo.is_some_and(|hace| hace < 0.5)) else { return };
                // Lo que se aparta, en segundos de reloj: es lo que se oye.
                let aparta = (posicion - suena) / velocidad;
                relevo.medidas.push(aparta);
                // mpv dice por dónde va cada 0,1 s: dos medidas iguales bastan; si bailan, cinco.
                if relevo.medidas.len() < 2 || (relevo.medidas.len() < 5 && (relevo.medidas[relevo.medidas.len() - 2] - aparta).abs() > 0.005) {
                    return;
                }
                let mut medidas = std::mem::take(&mut relevo.medidas);
                medidas.sort_by(f64::total_cmp);
                let adelanto = medidas[medidas.len() / 2];
                if relevo.ajustes == 0 {
                    // El próximo relevo sale ya corregido.
                    rust.demora = (rust.demora - adelanto).clamp(-0.2, 0.4);
                }
                let (demora, pedida) = (rust.demora, rust.pedida);
                let Some(relevo) = rust.relevo.as_mut() else { return };
                if adelanto.abs() <= A_LA_PAR || (relevo.ajustes >= 4 && adelanto.abs() < 0.06) {
                    let tras = pedida.map_or(0, |pedida| pedida.elapsed().as_millis());
                    eprintln!("relevo a Premium a los {tras} ms, con {:.0} ms de desfase", adelanto * 1000.0);
                    self.cruza(volumen);
                } else if relevo.ajustes >= 6 {
                    eprintln!("relevo: no se pone a la par ({:.0} ms); se queda como está", adelanto * 1000.0);
                    rust.relevo = None;
                } else {
                    // Otra vez: en pausa, un poco más adelante, y se lanza con la demora aprendida.
                    relevo.ajustes += 1;
                    relevo.parado = true;
                    let _ = relevo.mpv.set_pause(true);
                    relevo.objetivo = suena + (VENTAJA_SALTO + demora.max(0.0)) * velocidad;
                    let _ = relevo.mpv.seek(relevo.objetivo);
                }
            }
            Event::Failed | Event::Exited => {
                rust.relevo = None;
                rust.mejor = None;
                let video_id = self.tracks.get(*self.index() as usize).map(|track| track.video_id.clone()).unwrap_or_default();
                resolver::rejected(&video_id);
            }
            _ => {}
        }
    }

    /// Pasa el sonido de un motor a otro en un cuarto de segundo.
    fn cruza(mut self: Pin<&mut Self>, volumen: f64) {
        const PASOS: u32 = 12;
        let Some(relevo) = self.as_mut().rust_mut().relevo.take() else { return };
        {
            let mut rust = self.as_mut().rust_mut();
            rust.mpv_generation = relevo.generation;
            rust.cargada = relevo.url;
            rust.via_stream = true;
            rust.provisional = false;
            rust.mejor = None;
            rust.reloj = None;
            rust.codec = relevo.codec;
            rust.kbps = relevo.kbps;
        }
        let mut entra = relevo.mpv;
        if *self.mudo() {
            let _ = entra.set_mute(true);
        }
        if self.nivel_on {
            let _ = entra.watch_level(true);
        }
        let sale = self.as_mut().rust_mut().mpv.replace(entra);
        self.as_mut().olvida_siguiente();
        self.as_mut().update_quality();
        let Some(mut sale) = sale else { return };
        let generation = self.mpv_generation;
        let qt = self.qt_thread();
        thread::spawn(move || {
            for paso in 1..=PASOS {
                thread::sleep(Duration::from_millis(20));
                let (sube, baja) = audio::relay_volumes(volumen, f64::from(paso) / f64::from(PASOS));
                let _ = sale.set_volume(baja);
                let _ = qt.queue(move |mut player| {
                    if player.mpv_generation == generation {
                        let sube = if paso == PASOS { *player.volume() } else { sube };
                        if let Some(mpv) = player.as_mut().rust_mut().mpv.as_mut() {
                            let _ = mpv.set_volume(sube);
                        }
                    }
                });
            }
        });
    }

    /// Un salto o una pausa: el motor que se estaba poniendo a la par ya no sirve.
    fn deja_relevo(mut self: Pin<&mut Self>) {
        self.as_mut().rust_mut().relevo = None;
    }

    /// Si la Premium de la que suena ya llegó, sigue con ella desde `segundo` (o desde donde iba): un
    /// salto o volver de la pausa ya son un corte, así que no hace falta relevo.
    fn sigue_en_mejor(mut self: Pin<&mut Self>, segundo: Option<f64>) -> bool {
        if !self.provisional {
            return false;
        }
        let Some(url) = self.as_mut().rust_mut().mejor.take() else { return false };
        let video_id = self.tracks.get(*self.index() as usize).map(|track| track.video_id.clone()).unwrap_or_default();
        let desde = segundo.unwrap_or(*self.position());
        self.as_mut().rust_mut().desde = desde;
        self.as_mut().rust_mut().provisional = false;
        self.as_mut().set_position(desde);
        self.start_stream(Some(&url), &video_id);
        true
    }

    /// mpv ha empalmado con la pista que tenía lista (`prepara_siguiente`): solo falta contarlo.
    fn empalma(mut self: Pin<&mut Self>, index: usize) {
        let Some(track) = self.as_mut().entra(index, 0.0) else { return };
        eprintln!("empalme con la siguiente, sin cargarla");
        self.as_mut().rust_mut().cargada = debug_audio(index).or_else(|| resolver::cached(&track.video_id)).unwrap_or_default();
        self.as_mut().rust_mut().via_stream = true;
        self.as_mut().fetch_lyrics(track);
        self.extend_radio();
    }

    /// Ordena a mpv que reproduzca: la URL resuelta si la hay, si no la página de YouTube.
    /// Si la tubería de mpv se había roto, reinicia el motor una vez antes de avisar de error.
    fn start_stream(mut self: Pin<&mut Self>, stream_url: Option<&str>, video_id: &str) {
        let page = format!("https://www.youtube.com/watch?v={video_id}");
        let target = stream_url.unwrap_or(&page);
        self.as_mut().rust_mut().via_stream = stream_url.is_some();
        self.as_mut().rust_mut().cargada = target.to_owned();
        self.as_mut().avisa_premium();
        resolver::measure_loudness(video_id);
        let (desde, chain) = (self.desde, PlayerRust::cadena(video_id));
        let loaded = self.as_mut().rust_mut().mpv.as_mut().map(|mpv| mpv.load(target, desde, &chain));
        if matches!(loaded, Some(Ok(()))) {
            return;
        }
        eprintln!("mpv: se perdió la conexión al cargar pista; se reinicia el motor");
        self.as_mut().rust_mut().mpv = None;
        if self.as_mut().ensure_engine() {
            let retried = self.as_mut().rust_mut().mpv.as_mut().map(|mpv| mpv.load(target, desde, &chain));
            if matches!(retried, Some(Ok(()))) {
                return;
            }
        }
        self.fail("Se perdió la conexión con el motor de audio.");
    }

    /// Dice, una vez, que Premium ha dejado de estar disponible.
    fn avisa_premium(self: Pin<&mut Self>) {
        if resolver::take_premium_notice() {
            let mensaje = crate::i18n::t("Premium no está disponible ahora: suena en calidad normal y se vuelve a probar en 10 minutos");
            self.aviso(QString::from(&mensaje), true);
        }
    }

    /// Quita la carátula animada de la pista anterior y descarta su búsqueda pendiente.
    fn clear_animada(mut self: Pin<&mut Self>) {
        let token = self.animada_token + 1;
        self.as_mut().rust_mut().animada_token = token;
        self.as_mut().rust_mut().animada_pedida = None;
        if !self.animada().is_empty() {
            self.set_animada(QString::default());
        }
    }

    fn buscar_animada(mut self: Pin<&mut Self>) {
        let title = self.title().to_string();
        let artist = self.artist().to_string();
        if title.is_empty() {
            return;
        }
        let video_id = usize::try_from(*self.index())
            .ok()
            .and_then(|index| self.tracks.get(index))
            .map(|track| track.video_id.clone())
            .unwrap_or_default();
        let pista = Some((title.clone(), artist.clone(), video_id.clone()));
        if self.animada_pedida == pista {
            return;
        }
        let token = self.animada_token + 1;
        self.as_mut().rust_mut().animada_token = token;
        self.as_mut().rust_mut().animada_pedida = pista;
        let qt = self.qt_thread();
        thread::spawn(move || {
            let found = crate::animada::find(&title, &artist, &video_id);
            let _ = qt.queue(move |mut player| {
                if player.animada_token != token {
                    return;
                }
                let url = found.map(|path| crate::animada::file_url(&path)).unwrap_or_default();
                player.as_mut().set_animada(QString::from(&url));
            });
        });
    }

    /// Quita la letra publicada y descarta las respuestas pendientes; devuelve el contador nuevo.
    fn clear_lyrics(mut self: Pin<&mut Self>) -> u64 {
        let token = self.lyrics_token + 1;
        self.as_mut().rust_mut().lyrics_token = token;
        self.as_mut().rust_mut().lyrics_found.clear();
        self.set_lyrics(QString::default());
        token
    }

    /// Pide la letra a todas las fuentes a la vez y publica cada una según llega, ordenadas de
    /// mejor a peor (la primera aparece en cuanto responde la fuente más rápida).
    fn fetch_lyrics(mut self: Pin<&mut Self>, track: Track) {
        let token = self.as_mut().clear_lyrics();
        // De una canción guardada en el equipo, la que se guardó con ella: también sin conexión.
        if let Some(json) = crate::descargas::letra(&track.video_id).or_else(|| crate::oidas::letra(&track.video_id)) {
            self.set_lyrics(QString::from(&json));
            return;
        }
        let query = std::sync::Arc::new(lyrics::Query::new(&track.title, &track.artist, track.duration));
        for source in lyrics::SOURCES {
            let qt = self.qt_thread();
            let query = query.clone();
            thread::spawn(move || {
                let Some(found) = lyrics::fetch(source, &query) else { return };
                let _ = qt.queue(move |mut player| {
                    if player.lyrics_token != token {
                        return;
                    }
                    let mut rust = player.as_mut().rust_mut();
                    rust.lyrics_found.push(found);
                    lyrics::rank(&mut rust.lyrics_found);
                    let json = serde_json::to_string(&rust.lyrics_found).unwrap_or_default();
                    player.as_mut().set_lyrics(QString::from(&json));
                });
            });
        }
    }

    /// `at`: cuándo llegó el aviso.
    fn on_event(mut self: Pin<&mut Self>, generation: u64, event: Event, at: Instant) {
        if generation != self.mpv_generation {
            if self.relevo.as_ref().is_some_and(|relevo| relevo.generation == generation) {
                self.on_relevo(event, at);
            } else if let Some(reserva) = self.as_mut().rust_mut().reserva.as_mut().filter(|reserva| reserva.generation == generation) {
                match event {
                    Event::Failed | Event::Exited => reserva.lista = None,
                    Event::Started | Event::Duration(_) | Event::Codec(_) | Event::Bitrate(_) => reserva.avisos.push((event, at)),
                    _ => {}
                }
            }
            return;
        }
        match event {
            Event::Answer(cual, valor) => self.contesta(cual, valor),
            Event::Position(position) => {
                plugins::emit(plugins::Event::Position(position));
                self.as_mut().rust_mut().reloj = Some((position, at));
                if self.provisional && !self.relevo_pedido {
                    if let Some(url) = self.mejor.clone() {
                        self.as_mut().mejora(url);
                    }
                }
                self.as_mut().seguir_escucha(position);
                self.as_mut().track_listen(position);
                self.as_mut().set_position(position);
                if (position - self.apuntada).abs() >= APUNTA {
                    // El sistema cuenta a velocidad normal: se le dice por dónde va.
                    if self.velocidad != 1.0 {
                        self.as_mut().publica_posicion();
                    }
                    self.as_mut().rust_mut().apuntada = position;
                    self.apunta();
                }
                self.as_mut().mezcla(position);
                self.as_mut().prepara_siguiente(position);
                self.as_mut().prepara_fundido(position);
                self.as_mut().ultimo_intento(position);
                self.as_mut().vigila_adelanto(position);
                self.vigila_temporizador();
            }
            Event::Duration(duration) if duration > 0.0 => self.set_duration(duration),
            Event::Duration(_) => {}
            Event::Level(nivel) => {
                if self.nivel_on {
                    self.set_nivel(nivel);
                }
            }
            Event::Outputs(todas) => {
                if !salidas::llegan(&todas) && self.sin_salida {
                    // Ha vuelto alguna: mpv no lo intenta por su cuenta.
                    if let Some(mpv) = self.as_mut().rust_mut().mpv.as_mut() {
                        let _ = mpv.reload_output();
                    }
                }
                self.aplica_salida();
            }
            Event::Audible(suena) => {
                let antes = std::mem::replace(&mut self.as_mut().rust_mut().sin_salida, !suena);
                if suena {
                    return;
                }
                if salidas::cae() {
                    eprintln!("no se puede usar la salida elegida; suena la del sistema");
                    self.aplica_salida();
                } else if !antes {
                    // Puede que el sistema aún esté cambiando de una a otra: se prueba una vez más.
                    let qt = self.qt_thread();
                    thread::spawn(move || {
                        thread::sleep(Duration::from_secs(1));
                        let _ = qt.queue(|mut player| {
                            if player.sin_salida {
                                if let Some(mpv) = player.as_mut().rust_mut().mpv.as_mut() {
                                    let _ = mpv.reload_output();
                                }
                            }
                        });
                    });
                }
            }
            Event::Codec(codec) => {
                let rust = self.as_mut().rust_mut();
                rust.get_mut().codec = codec;
                self.update_quality();
            }
            Event::Bitrate(kbps) => {
                self.as_mut().rust_mut().get_mut().kbps = kbps;
                self.update_quality();
            }
            // mpv en reposo informa «no pausado»: solo cuenta si tiene la pista cargada.
            Event::Paused(paused) => {
                self.as_mut().rust_mut().mpv_paused = paused;
                let loaded = !self.tracks.is_empty() && self.en_espera.is_none();
                let playing = !paused && loaded;
                if playing != *self.playing() && self.announced {
                    plugins::emit(plugins::Event::Playing(playing, *self.position()));
                }
                self.as_mut().set_playing(playing);
                if paused {
                    self.as_mut().flush_listen();
                    self.apunta();
                }
                self.publish_media();
            }
            Event::Started => {
                self.as_mut().rust_mut().otra_url = None;
                if let Some(started) = self.as_mut().rust_mut().load_started.take() {
                    eprintln!("arranque de pista: {} ms", started.elapsed().as_millis());
                }
                self.as_mut().rust_mut().desde = 0.0;
                self.as_mut().set_loading(false);
                // mpv solo avisa de la pausa cuando cambia: al empezar una pista hay que
                // aplicar la que ya tenía.
                let playing = !self.mpv_paused;
                self.as_mut().set_playing(playing);
                self.as_mut().announce();
                // mpv también avisa tras cada salto: solo cuenta la primera vez de cada carga.
                if self.listen.as_ref().map(|listen| listen.token) != Some(self.load_token) {
                    self.as_mut().begin_listen();
                }
                self.prefetch_next();
            }
            // El temporizador «al acabar la canción»: queda puesta la siguiente, en pausa.
            Event::Ended if self.apaga_al_acabar() => {
                eprintln!("temporizador: acabó la canción");
                self.as_mut().poner_temporizador(&QString::default());
                let index = *self.index() as usize;
                let next = if *self.repetir_una() { index } else { self.tras_esta().unwrap_or(index) };
                self.as_mut().rust_mut().fin_natural = true;
                plugins::emit(plugins::Event::Stopped);
                self.coloca(next, 0.0);
            }
            // Con `loop-file` mpv no llega a terminar la pista; esto cubre el caso raro de que
            // la opción no se aplicara (motor reiniciado a medias).
            Event::Ended if *self.repetir_una() => {
                let index = *self.index() as usize;
                self.as_mut().rust_mut().fin_natural = true;
                self.load(index);
            }
            Event::Ended => {
                // El fundido iba a empezar justo al final.
                let lista = self.reserva.as_ref().and_then(|reserva| reserva.lista.as_ref()).map(|(next, _, desde)| (*next, *desde));
                if let Some((_, desde)) = lista.filter(|(next, _)| self.siguiente.is_none() && self.tras_esta() == Some(*next)) {
                    let empieza = *self.duration();
                    self.entra_reserva(Cruce { empieza, dura: 0.1, desde });
                } else if let Some(next) = self.as_mut().rust_mut().siguiente.take() {
                    self.as_mut().rust_mut().fin_natural = true;
                    self.empalma(next);
                } else if self.tras_esta().is_some() {
                    self.as_mut().rust_mut().fin_natural = true;
                    self.advance();
                } else {
                    // Con más música en camino, sigue en cuanto llegue.
                    let espera = self.radio_loading || self.resto_cargando;
                    self.as_mut().rust_mut().espera_mas = espera;
                    self.as_mut().cerrar_escucha(false);
                    self.as_mut().end_listen();
                    plugins::emit(plugins::Event::Stopped);
                    self.as_mut().set_playing(false);
                    self.publish_media();
                }
            }
            Event::Failed => {
                // YouTube rechaza peticiones de vez en cuando: un segundo intento suele bastar.
                let index = *self.index() as usize;
                let Some(video_id) = self.tracks.get(index).map(|track| track.video_id.clone()) else { return };
                // Se cortó a media pista: el siguiente intento sigue por donde iba.
                if self.load_started.is_none() {
                    let position = *self.position();
                    self.as_mut().rust_mut().desde = position;
                }
                // El archivo guardado al oírla no vale: fuera, y por la red.
                if crate::oidas::es_suya(&self.cargada) {
                    eprintln!("el archivo guardado de «{video_id}» no se puede abrir; se va a la red");
                    crate::oidas::descarta(&video_id);
                    let desde = self.desde;
                    self.load_at(index, desde);
                    return;
                }
                // `load_started` sigue puesto si no llegó a sonar: un corte a media pista no dice nada de
                // la vía Premium.
                let never_started = self.load_started.is_some();
                // Un 403 suelto en una URL recién dada: otra suele ir bien, y pedirla son dos décimas.
                if self.via_stream && never_started && self.cargada.starts_with("http") && self.otra_url.as_ref() != Some(&video_id) {
                    eprintln!("YouTube rechazó la URL; se pide otra");
                    if !self.provisional {
                        resolver::forget(&video_id);
                    }
                    self.as_mut().rust_mut().otra_url = Some(video_id);
                    let (desde, empezo) = (self.desde, self.load_started);
                    self.as_mut().load_at(index, desde);
                    self.as_mut().rust_mut().load_started = empezo;
                    return;
                }
                if self.provisional {
                    // Falló la vía rápida: la Premium, si ya está, o esperarla.
                    let desde = self.desde;
                    if !self.as_mut().sigue_en_mejor(Some(desde)) {
                        self.as_mut().rust_mut().sin_mientras = Some(video_id);
                        self.load_at(index, desde);
                    }
                    return;
                }
                if self.via_stream && never_started {
                    // La misma URL, con el cliente HTTP de mpv en vez del de ffmpeg: si el que falla
                    // es el programa y no YouTube, suena igual y en Premium.
                    let sin_ffmpeg = self.cargada.strip_prefix("lavf://").map(str::to_owned);
                    if let Some(url) = sin_ffmpeg {
                        eprintln!("ffmpeg no pudo abrir la URL; se prueba con el cliente de mpv");
                        self.start_stream(Some(&url), &video_id);
                        return;
                    }
                    if resolver::rejected(&video_id) {
                        eprintln!("YouTube rechazó la URL Premium; se carga por la vía rápida");
                        let desde = self.desde;
                        self.load_at(index, desde);
                        return;
                    }
                }
                // La URL guardada pudo caducar o ser rechazada: se olvida y se prueba con el
                // gancho de yt-dlp de mpv, que negocia la descarga por su cuenta.
                resolver::forget(&video_id);
                if self.via_stream {
                    eprintln!("la URL directa falló; se usa el gancho de yt-dlp de mpv");
                    self.start_stream(None, &video_id);
                } else if self.retried != Some(index) {
                    self.as_mut().rust_mut().retried = Some(index);
                    let desde = self.desde;
                    self.load_at(index, desde);
                } else {
                    let signed = crate::account::cookies_file().is_some();
                    let message = resolver::user_error(&self.last_resolve_error, signed);
                    self.as_mut().fail(&message);
                    self.set_playing(false);
                }
            }
            Event::Exited => {
                eprintln!("mpv: el proceso terminó inesperadamente; se limpiará el estado y se reiniciará al reproducir");
                let was_active = *self.playing() || *self.loading();
                self.as_mut().rust_mut().mpv = None;
                self.as_mut().cerrar_escucha(true);
                self.as_mut().end_listen();
                plugins::emit(plugins::Event::Stopped);
                self.as_mut().queda_en_espera();
                self.as_mut().set_playing(false);
                self.as_mut().set_loading(false);
                self.as_mut().publish_media();
                if was_active {
                    self.as_mut().fail("El motor de audio se cerró de forma inesperada. Pulsa reproducir para reanudar.");
                    self.ensure_engine();
                }
            }
        }
    }
}

impl Drop for PlayerRust {
    fn drop(&mut self) {
        self.apunta();
        if self.announced {
            self.announced = false;
            let escuchado = std::mem::take(&mut self.escuchado).round() as u32;
            // Cierra la captura local de Historia y espera a que el hilo escriba en disco antes de
            // que termine el proceso (sin esperar a peticiones de red).
            crate::historia::cerrar_y_volcar(true, escuchado);
            plugins::emit(plugins::Event::Ended { saltada: true, segundos_escuchados: escuchado });
            plugins::emit(plugins::Event::Stopped);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::{asentada, artist_from_subtitle, baraja_cola, baraja_por_tramos, con_resto, repon, shuffle_tracks, solo_nuevas, toca_mas, dj, ASENTADA, EMPALME, RESERVA, track_from, HashSet, Mas, Parecidas, Track};

    #[test]
    fn el_artista_sale_limpio_del_subtitulo() {
        assert_eq!(artist_from_subtitle("Quevedo y Elvis Crespo • 75 M reproducciones"), "Quevedo y Elvis Crespo");
        assert_eq!(artist_from_subtitle("Canción • Vetusta Morla • Mi colección de duelos • 3:27"), "Vetusta Morla");
        assert_eq!(artist_from_subtitle("Vetusta Morla"), "Vetusta Morla");
    }

    #[test]
    fn convierte_tarjetas_y_pistas_en_pistas() {
        let song = serde_json::json!({ "kind": "song", "title": "Canción", "subtitle": "Canción • Artista • Mi Álbum • 3:27", "videoId": "abc", "thumb": "t" });
        let track = track_from(&song).expect("una canción es una pista");
        assert_eq!((track.title.as_str(), track.artist.as_str(), track.album.as_str(), track.video_id.as_str()), ("Canción", "Artista", "Mi Álbum", "abc"));

        let queued = serde_json::json!({ "title": "T", "artist": "A", "album": "Disco", "videoId": "xyz", "thumb": "", "duration": 200.0 });
        let parsed = track_from(&queued).unwrap();
        assert_eq!((parsed.duration, parsed.album.as_str()), (200.0, "Disco"));

        let album = serde_json::json!({ "kind": "album", "title": "Álbum", "playlistId": "OLAK" });
        assert!(track_from(&album).is_none());
    }

    #[test]
    fn sigue_al_acabar_solo_si_toca() {
        // Un disco: al entrar en la penúltima, la radio de la última; después, su continuación.
        assert_eq!(toca_mas(2, false, None, true, false, "z"), None);
        assert_eq!(toca_mas(1, false, None, true, false, "z"), Some(Mas::De("z".into())));
        assert_eq!(toca_mas(5, false, Some("c"), true, false, "z"), Some(Mas::Sigue("c".into())));
        // Con «Parar» o repitiendo, nada.
        assert_eq!(toca_mas(0, false, None, false, false, "z"), None);
        assert_eq!(toca_mas(0, false, Some("c"), false, false, "z"), None);
        assert_eq!(toca_mas(0, false, None, true, true, "z"), None);
        // La radio de una canción no se acaba aunque la opción diga parar; agotada, empieza otra.
        assert_eq!(toca_mas(5, true, Some("c"), false, true, "z"), Some(Mas::Sigue("c".into())));
        assert_eq!(toca_mas(6, true, Some("c"), true, false, "z"), None);
        assert_eq!(toca_mas(1, true, None, true, false, "z"), Some(Mas::De("z".into())));
        assert_eq!(toca_mas(1, true, None, false, false, "z"), None);
    }

    #[test]
    fn barajar_no_mezcla_lo_elegido_con_lo_parecido() {
        let todas = cola(9);
        let conjunto = |tracks: &[Track]| ids(tracks).into_iter().map(str::to_owned).collect::<HashSet<_>>();
        // Suena la segunda de cinco elegidas: lo añadido (de la 5 en adelante) ni se mueve.
        let (barajada, sitio) = baraja_por_tramos(&todas, 1, Some(5), &HashSet::from(["id1".to_owned()])).unwrap();
        assert_eq!(ids(&barajada[5..]), ids(&todas[5..]));
        assert_eq!(conjunto(&barajada[..5]), conjunto(&todas[..5]));
        assert_eq!(barajada[sitio].video_id, "id1");
        // Ya en lo añadido, se mezcla eso y lo elegido queda como estaba.
        let (barajada, sitio) = baraja_por_tramos(&todas, 5, Some(5), &HashSet::from(["id5".to_owned()])).unwrap();
        assert_eq!(ids(&barajada[..5]), ids(&todas[..5]));
        assert_eq!((sitio, barajada[sitio].video_id.as_str()), (5, "id5"));
        // Una sola elegida: no hay más que mezclar lo de detrás.
        let (barajada, sitio) = baraja_por_tramos(&todas, 0, Some(1), &HashSet::new()).unwrap();
        assert_eq!((sitio, barajada[0].video_id.as_str()), (0, "id0"));
        assert_eq!(conjunto(&barajada[1..]), conjunto(&todas[1..]));
        assert!(baraja_por_tramos(&cola(2), 0, None, &HashSet::new()).is_none());
    }

    #[test]
    fn deshacer_el_vaciado_no_pierde_nada() {
        let antes = cola(5);
        // Sigue la misma (la 2): todo como estaba.
        let (pistas, sitio) = repon(&antes, 2, &antes[2..3], 0).unwrap();
        assert_eq!((ids(&pistas), sitio), (ids(&antes), 2));
        // Ya se había añadido y sonaba otra: entra tras la que sonaba.
        let ahora = [antes[2].clone(), Track { video_id: "x".into(), ..Default::default() }];
        let (pistas, sitio) = repon(&antes, 2, &ahora, 1).unwrap();
        assert_eq!((ids(&pistas), sitio), (vec!["id0", "id1", "id2", "x", "id3", "id4"], 3));
        assert!(repon(&antes, 9, &ahora, 0).is_none());
    }

    #[test]
    fn el_resto_de_una_lista_entra_detras_o_mezclado() {
        let resto = cola(8).split_off(4);
        assert_eq!(ids(&con_resto(cola(4), resto.clone(), None)), ids(&cola(8)));
        // Barajada, con la primera sonando: ni ella ni la siguiente cambian, y no falta ninguna.
        let mezclada = con_resto(cola(4), resto, Some(2));
        assert_eq!(ids(&mezclada[..2]), ["id0", "id1"]);
        let mut todas = ids(&mezclada);
        todas.sort_unstable();
        assert_eq!(todas, ids(&cola(8)));
    }

    #[test]
    fn lo_que_se_anade_no_repite() {
        let oidas = HashSet::from(["id9".to_owned()]);
        let mut llegan = cola(5);
        llegan.push(Track { video_id: "id9".into(), ..Default::default() });
        llegan.push(llegan[4].clone());
        llegan.push(Track::default());
        assert_eq!(ids(&solo_nuevas(&cola(3), &oidas, llegan)), ["id3", "id4"]);
    }

    /// Mete en `tracks` una invitada en cada hueco, como `pon_invitadas`.
    fn con_invitadas(mut tracks: Vec<Track>, actual: usize, parecidas: &mut Option<Parecidas>, oidas: &HashSet<String>, vetadas: &HashSet<String>) -> Vec<Track> {
        let fin = parecidas.as_ref().map_or(tracks.len(), |p| p.desde);
        for (n, sitio) in dj::huecos(&tracks, actual, fin, 3, oidas, vetadas).into_iter().enumerate() {
            let id = format!("dj{sitio}");
            let candidata = Track { video_id: id.clone(), title: id, invitada: Some(Default::default()), ..Default::default() };
            let elegida = dj::elige(&[candidata], &tracks, oidas, None).unwrap();
            tracks.insert(sitio + n, elegida);
            if let Some(parecidas) = parecidas.as_mut() {
                parecidas.entran(sitio + n, 1);
            }
        }
        tracks
    }
    fn invitadas(tracks: &[Track]) -> Vec<usize> {
        (0..tracks.len()).filter(|&i| tracks[i].invitada.is_some()).collect()
    }
    fn oidas_de(tracks: &[Track], cuantas: usize) -> HashSet<String> {
        tracks[..cuantas].iter().map(|t| t.video_id.clone()).collect()
    }
    fn sin_vetos() -> HashSet<String> {
        HashSet::new()
    }

    #[test]
    fn el_dj_convive_con_lo_parecido_y_la_radio() {
        // Seis elegidas y cuatro parecidas detrás: las invitadas, entre las elegidas, y el tramo no se mueve de sitio.
        let mut parecidas = Some(Parecidas { desde: 6, ..Default::default() });
        let puesta = con_invitadas(cola(10), 0, &mut parecidas, &oidas_de(&cola(1), 1), &sin_vetos());
        assert_eq!(invitadas(&puesta), [3]);
        let desde = parecidas.clone().unwrap().desde;
        assert_eq!((desde, puesta[desde].video_id.as_str()), (7, cola(10)[6].video_id.as_str()));
        // La radio crece: lo que llega lleva las suyas, y las puestas se quedan.
        let radio = con_invitadas(cola(7), 0, &mut None, &oidas_de(&cola(1), 1), &sin_vetos());
        assert_eq!(invitadas(&radio), [3, 7]);
        let mut crecida = radio.clone();
        crecida.extend(cola(14).split_off(7));
        let crecida = con_invitadas(crecida, 4, &mut None, &oidas_de(&radio, 5), &sin_vetos());
        assert_eq!(invitadas(&crecida), [3, 7, 11, 15]);
    }

    #[test]
    fn el_dj_convive_con_barajar() {
        let mut parecidas = Some(Parecidas { desde: 9, ..Default::default() });
        let puesta = con_invitadas(cola(12), 0, &mut parecidas, &oidas_de(&cola(1), 1), &sin_vetos());
        assert_eq!(invitadas(&puesta), [3, 7]);
        let oidas = oidas_de(&puesta, 1);
        let (tuyas, antes) = dj::sin_pendientes(&puesta, 0, 11);
        let (mezcladas, sitio) = baraja_por_tramos(&tuyas, 0, Some(11 - antes), &oidas).unwrap();
        // Ninguna tuya se pierde, lo parecido sigue detrás y las invitadas vuelven a ir cada tres.
        assert_eq!((mezcladas.len(), sitio, antes), (12, 0, 2));
        assert_eq!(ids(&mezcladas[9..]), ids(&cola(12)[9..]));
        assert_eq!(invitadas(&con_invitadas(mezcladas, sitio, &mut Some(Parecidas { desde: 9, ..Default::default() }), &oidas, &sin_vetos())), [3, 7]);
    }

    #[test]
    fn el_dj_convive_con_repetir_la_cola() {
        let puesta = con_invitadas(cola(7), 0, &mut None, &oidas_de(&cola(1), 1), &sin_vetos());
        // Ha sonado entera y vuelve a empezar: las suyas se van, y no trae ninguna de las que ya sonaron.
        let oidas = oidas_de(&puesta, puesta.len());
        let (otra_vuelta, _) = dj::sin_pendientes(&puesta, 0, 0);
        assert_eq!(ids(&otra_vuelta), ids(&cola(7)));
        assert_eq!(dj::huecos(&otra_vuelta, 0, 7, 3, &oidas, &sin_vetos()), [3, 6]);
        assert_eq!(dj::elige(&puesta[3..4], &otra_vuelta, &oidas, None), None);
    }

    #[test]
    fn el_dj_convive_con_vaciar_deshacer_y_reabrir() {
        let puesta = con_invitadas(cola(7), 1, &mut None, &oidas_de(&cola(2), 2), &sin_vetos());
        assert_eq!(invitadas(&puesta), [3, 7]);
        // Vaciada queda una: no hay dónde poner nada. Al deshacer vuelven con su marca y no falta ninguna.
        assert!(dj::huecos(&puesta[1..2], 0, 1, 3, &oidas_de(&puesta, 2), &sin_vetos()).is_empty());
        let (pistas, sitio) = repon(&puesta, 1, &puesta[1..2], 0).unwrap();
        assert_eq!((invitadas(&pistas), sitio), (vec![3, 7], 1));
        assert!(dj::huecos(&pistas, sitio, pistas.len(), 3, &oidas_de(&puesta, 2), &sin_vetos()).is_empty());
        // Reabierta en la quinta, con una quitada tras la sexta: se conserva todo lo decidido.
        let cola_guardada = crate::reanudar::Cola { vetadas: vec![puesta[6].video_id.clone()], pistas: puesta[..7].to_vec(), ..Default::default() };
        let leida: crate::reanudar::Cola = serde_json::from_str(&serde_json::to_string(&cola_guardada).unwrap()).unwrap();
        let mut pistas = leida.pistas;
        pistas.extend(cola(9).split_off(6));
        assert_eq!(invitadas(&pistas), [3]);
        let vetadas: HashSet<String> = leida.vetadas.into_iter().collect();
        // Lo oído al reabrir es lo de antes; la que suena se apunta al cargarla.
        assert!(dj::huecos(&pistas, 4, pistas.len(), 3, &oidas_de(&pistas, 4), &vetadas).is_empty());
        assert_eq!(dj::huecos(&pistas, 4, pistas.len(), 3, &oidas_de(&pistas, 4), &sin_vetos()), [7]);
    }

    #[test]
    fn el_dj_no_toca_la_cola_cerca_del_final() {
        // Empalme, fundido y precarga cuentan con la siguiente. El relevo a Premium no cambia la cola ni el reloj.
        assert!(!asentada(0.0, 200.0, 1.0, false) && !asentada(160.0, 200.0, 1.0, false));
        assert!(asentada(166.0, 200.0, 1.0, false) && asentada(10.0, 200.0, 1.0, true));
        assert!(EMPALME < ASENTADA && 10.0 + RESERVA < ASENTADA);
        // Una corta recién empezada aún tiene tiempo; sin duración, también.
        assert!(!asentada(1.0, 14.0, 1.0, false) && asentada(4.0, 14.0, 1.0, false) && !asentada(50.0, 0.0, 1.0, false));
        // Son segundos de reloj: al doble de velocidad llegan antes.
        assert!(asentada(135.0, 200.0, 2.0, false) && !asentada(170.0, 200.0, 0.5, false));
    }

    #[test]
    fn el_tramo_de_lo_parecido_sigue_a_su_sitio() {
        let tramo = |f: &dyn Fn(&mut Parecidas)| {
            let mut parecidas = Parecidas { desde: 3, ..Default::default() };
            f(&mut parecidas);
            parecidas.desde
        };
        assert_eq!(tramo(&|p: &mut Parecidas| p.mueve(0, 2)), 3);
        assert_eq!(tramo(&|p: &mut Parecidas| p.mueve(0, 3)), 2);
        assert_eq!(tramo(&|p: &mut Parecidas| p.mueve(4, 2)), 4);
        assert_eq!(tramo(&|p: &mut Parecidas| p.mueve(5, 3)), 3);
        assert_eq!(tramo(&|p: &mut Parecidas| p.entran(3, 2)), 5);
        assert_eq!(tramo(&|p: &mut Parecidas| p.entran(4, 2)), 3);
        assert_eq!(tramo(&|p: &mut Parecidas| p.sale(1)), 2);
        assert_eq!(tramo(&|p: &mut Parecidas| p.sale(3)), 3);
    }

    #[test]
    fn baraja_sin_perder_ninguna_pista() {
        let mut tracks: Vec<Track> = (0..12)
            .map(|i| Track { video_id: format!("id{i}"), title: format!("T{i}"), ..Default::default() })
            .collect();
        shuffle_tracks(&mut tracks);
        let mut ids: Vec<String> = tracks.into_iter().map(|t| t.video_id).collect();
        ids.sort();
        let mut expected: Vec<String> = (0..12).map(|i| format!("id{i}")).collect();
        expected.sort();
        assert_eq!(ids, expected);
    }

    fn cola(n: usize) -> Vec<Track> {
        (0..n).map(|i| Track { video_id: format!("id{i}"), ..Default::default() }).collect()
    }
    fn ids(tracks: &[Track]) -> Vec<&str> {
        tracks.iter().map(|track| track.video_id.as_str()).collect()
    }

    #[test]
    fn barajar_mezcla_tambien_lo_que_iba_antes_y_no_ha_sonado() {
        // Una playlist de 10 empezada por la sexta: las cinco de antes entran en la mezcla.
        let oidas = HashSet::from(["id5".to_owned()]);
        let (tracks, sitio) = baraja_cola(&cola(10), 5, &oidas).unwrap();
        assert_eq!((sitio, tracks[0].video_id.as_str(), tracks.len()), (0, "id5", 10));
        let mut todas = ids(&tracks);
        todas.sort_unstable();
        assert_eq!(todas, ids(&cola(10)));
    }

    #[test]
    fn barajar_deja_delante_lo_que_ya_ha_sonado() {
        let oidas = ["id0", "id1", "id2"].map(str::to_owned).into();
        let (tracks, sitio) = baraja_cola(&cola(8), 2, &oidas).unwrap();
        assert_eq!((sitio, &ids(&tracks)[..3]), (2, &["id0", "id1", "id2"][..]));
    }

    #[test]
    fn barajar_cambia_siempre_la_siguiente() {
        let oidas = HashSet::from(["id0".to_owned()]);
        for n in [3, 4, 6] {
            for _ in 0..200 {
                let (tracks, sitio) = baraja_cola(&cola(n), 0, &oidas).unwrap();
                assert_ne!(tracks[sitio + 1].video_id, "id1");
            }
        }
    }

    #[test]
    fn barajar_al_final_vuelve_a_mezclarlo_todo_y_con_dos_no_hace_nada() {
        let oidas = ids(&cola(5)).into_iter().map(str::to_owned).collect();
        let (tracks, sitio) = baraja_cola(&cola(5), 4, &oidas).unwrap();
        assert_eq!((sitio, tracks[0].video_id.as_str(), tracks.len()), (0, "id4", 5));
        assert!(baraja_cola(&cola(2), 0, &HashSet::new()).is_none());
        assert!(baraja_cola(&[], 0, &HashSet::new()).is_none());
    }
}
