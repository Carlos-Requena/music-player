---
area: reproduccion
titulo: Reproducción y cola
resumen: Cola, lista temporal, siguiente y anterior, repetición, volumen y estado de lo que suena, con mpv como motor en un proceso aparte.
archivos: [src/player.rs, src/audio.rs, src/tuberia.rs, src/signals.cpp, qml/PlayerBar.qml, qml/QueueList.qml, qml/ColaLista.qml, qml/Capsula.qml, qml/Horizonte.qml, qml/BotonPlay.qml, qml/VolumenElastico.qml, qml/BurbujaTiempo.qml, qml/MeGusta.qml, src/reanudar.rs, src/salidas.rs, src/autoeq.rs, src/analisis.rs, src/dj.rs, qml/Dj.qml, src/sonido.rs, qml/Ritmo.qml, qml/HojaSonido.qml, qml/Ecualizador.qml, qml/AjustesEcualizador.qml, qml/AjustesAuriculares.qml]
opciones: [barra, ecualizador, ecualizadorBandas, amplificador, clic, reproductor, normalizar, reanudar, fundido, alAcabar, salida, salidaNombre, auriculares, ecualizadorSalida:*, dj, djCada]
adr: [ADR-02, ADR-23, ADR-24, ADR-26, ADR-29, ADR-30, ADR-33, ADR-34, ADR-35, ADR-37, ADR-39, ADR-42, ADR-43, ADR-45, ADR-47, ADR-49, ADR-50]
---

# Reproducción y cola

Del clic a que suene, y lo que pasa mientras suena. Obtener la URL es de
[resolucion](resolucion.md); la letra, de [letra](letra.md).

## Qué hace

- **Radio sin fin** (por petición del propietario): la radio de una canción elegida suelta (en
  Inicio, una búsqueda…) no se acaba. Al quedar `RADIO_MARGIN` (5) canciones detrás de la que
  suena, `extend_radio` pide las siguientes con la continuación de la radio
  (`ytm::queue_more`, como la app de YouTube Music) y las añade al final, sin repetir ninguna que
  ya esté en la cola. Una cola nueva (álbum, playlist, otra canción) olvida la continuación.
- **Al acabar la cola, sigue** (opción `alAcabar`: seguir, por defecto, o «Parar»): un disco, una lista, Descargas
  o la temporal continúan con la radio de su última canción. Se pide al entrar en la penúltima
  (`PARECIDAS_MARGIN`), para que la primera empalme o se funda como cualquiera, y después sigue sin fin. No entra
  nada que esté en la cola, que haya sonado o que no guste. En la cola, la etiqueta «Parecido a …» dice dónde
  empieza. Repitiendo no se añade nada, y lo añadido que no ha sonado se quita. Sin red, para sin error.
- **Salida de audio** (opción `salida`, [ADR-42](../decisions/ADR-42-salida-de-audio-y-ecualizador-por-salida.md)): la
  del sistema (por defecto) o una de las que ve mpv, en Opciones, el clic derecho de lo que suena (en «Sonido») y la bandeja. Si
  se desconecta, la música sigue por la del sistema y vuelve a ella cuando reaparece.
- **Elegir una canción** la reproduce con su radio (o dentro de «Me gusta» si viene de ahí);
  **un álbum o playlist** usa su cola en caché o la pide y carga la primera pista.
- **Una playlist larga se trae entera**: su cola llega por páginas de ~50 y el resto se pide a continuación
  (`trae_resto`). Es lo elegido: se repite y se baraja completa, y lo parecido empieza al acabarla.
- **Qué hacer con la cola** (sobre ella): **guardarla como playlist**, **vaciarla**
  (queda la que suena, con «Deshacer» en el aviso) y **volver a la anterior**, a su canción y su segundo, si se ha
  puesto otra cosa. Vaciada, no se llena sola hasta los últimos 45 s de la canción.
- **Cola:** reproducir a continuación o al final (`Player.enqueue`; un álbum llega por la red y
  se inserta al recibirlo), reordenar arrastrando (`moveInQueue`, la que suena conserva su índice)
  y quitar (`removeFromQueue`).
- **Canción de otro país** ([ADR-50](../decisions/ADR-50-la-edicion-de-aqui-por-el-disco.md)): las tres siguientes que aquí no suenan pasan
  en la cola a su edición de aquí (`cambia_edicion`), con el título que se guardó, así que empalman y se funden como las demás. Si la
  guardada está en «Me gusta», el corazón es el suyo (`Catalog.idMeGusta`).
- **Lista temporal:** canciones sueltas reunidas con el clic derecho, para oírlas en bucle.
- **Aleatorio:** baraja la lista en Rust (`shuffle_tracks`) y la reproduce entera.
- **Controles del sistema** (souvlaki: MPNowPlayingInfoCenter en macOS, MPRIS en Linux): sus
  órdenes llegan a `on_media_command`. Viven aquí y no en [plugins](plugins.md) porque en macOS van
  en el hilo principal.
- **Calidad real:** mpv informa del códec y la tasa (`Player.calidad`).
- **Ecualizador y amplificador de volumen** (Opciones › Sonido, por petición del propietario):
  diez bandas de 31 Hz a 16 kHz (±12 dB, con preajustes Plano, Graves, Voz, Agudos y
  Electrónica) y hasta +12 dB de ganancia. Son filtros de mpv (`af`, `lavfi`): `equalizer` por
  cada banda que no esté a 0, `volume` y, si algo sube el nivel, `alimiter` para que no sature.
  Cada salida puede tener el suyo («Solo para …», `ecualizadorSalida:<id>`); las demás usan el general.
  Opciones `ecualizador` ("si" lo activa), `ecualizadorBandas` (las diez ganancias separadas por
  comas) y `amplificador` (dB).
- **Corrección para auriculares** (`auriculares`): se busca el modelo en
  [AutoEq](https://github.com/jaakkopasanen/AutoEq) (licencia MIT) y se cargan sus diez bandas y su ganancia previa.
  Con varias mediciones va primero la de oratory1990, después la de crinacle; se puede elegir otra. «Quitar»
  devuelve las bandas que había. Al mover una banda pasa a decir «A partir de …, con tus cambios»; un preajuste la
  quita.
- **Detalles prismáticos** ([ADR-29](../decisions/ADR-29-decorados-en-carpeta.md), opción `prisma` en [personalizacion](personalizacion.md)):
  con ellos activos, lo escuchado de la barra de progreso (los tres estilos) se pinta con el
  degradado iridiscente de la llama y «Me gusta» toma su rosa, con un destello del degradado detrás
  del corazón al darlo (solo con el latido; a 0 en reposo y con movimiento reducido).
- **Recordar la sesión** ([ADR-35](../decisions/ADR-35-cerrar-sin-parar-y-recordar-la-sesion.md)): al
  reabrir están el volumen (y el silencio), la cola, la canción y su posición. Opción `reanudar`: en pausa
  (por defecto), sonando o vacía; el volumen se recupera siempre.
- **Igualar el volumen** (opción `normalizar`, activada): cada pista lleva su ganancia fija, sacada de la
  sonoridad que da YouTube (`loudnessDb`). Baja hasta 20 dB y sube 6 como mucho.
- **Sin huecos:** la siguiente se deja lista en mpv 20 s antes de acabar la que suena y empalma con ella.
- **Fundido según la canción** (`fundido` = `cancion`): escucha el final de una y el principio de la otra
  ([ADR-45](../decisions/ADR-45-cada-cancion-se-analiza-una-vez.md)). Un final seco se oye entero y la otra entra pegada
  (0,5 s como mucho); uno que se apaga se solapa mientras cae, y más si la otra entra suave, hasta 10 s. El silencio de
  los extremos no cuenta. Si falta el análisis de alguna, 6 s.
- **Fundido entre canciones** (opción `fundido`: no, por defecto, según la canción, 3, 6 o 10 s): la siguiente entra en un
  segundo mpv mientras la que suena se va, con la potencia constante. No se funden dos canciones
  seguidas del mismo disco (van empalmadas), ni al saltar a mano.
- **Premium suena ya** ([ADR-39](../decisions/ADR-39-suena-ya-y-premium-toma-el-relevo.md)): una canción
  pulsada en frío empieza en calidad normal y la Premium toma el relevo sin que se corte.
- **Temporizador de apagado:** 15, 30, 45, 60 o 90 minutos, o al acabar la canción, en la **luna** de la
  cápsula, la barra y el menú de la bandeja (lo eligió el propietario). En minutos baja el sonido los
  últimos 8 s y pausa; al acabar la canción deja puesta la siguiente, en pausa.
- **Silenciar** (`Player.alternarMudo`): el altavoz de la cápsula y la barra, `Mayús+M` y la bandeja.
  Conserva el volumen; moverlo devuelve el sonido. El icono de silencio y la luna no se
  atenúan mientras están puestos.

- **Tramos en la cola:** una pista puede llevar `seccion` (un mes o una semana, de «De entonces a hoy», [historia](historia.md)) y la
  primera de cada tramo la enseña encima. Al moverla toma la de su sitio; barajar las quita.

- **DJ invitado** (`dj.rs`, apagado por defecto; botón de los auriculares en la cola, u Opciones › Escuchar): mete canciones suyas
  entre las tuyas, una cada 1, 2, 3 o 5. **Gemela:** de la radio de la que acaba de sonar. **Del mismo:** otra del artista, primero de
  las que ya oías. **Tu historia:** una que oías mucho y hace cuatro meses o más que no; del mismo artista, de uno parecido o, si no hay,
  cualquiera (también sin red). Con la barra en vez de la cápsula y sin mascota, solo lo dice la marca de la cola. Se ven venir en las diez próximas, con su marca («gemela»).
  Al encenderlo o volver a pulsar una manera, la primera entra ya, detrás de la que suena (`primer_hueco`), y un aviso dice cuál es o por qué no hay.
  Si de la manera elegida no hay nada, prueba con otra (`busca`); la marca dice siempre de dónde ha salido.

- **Velocidad y tono** (`Ritmo`; clic derecho en la cápsula › «Sonido» › «Velocidad y tono…», y en Opciones › Sonido junto al ecualizador): de 0,5× a
  2× sin cambiar el tono, y de −6 a +6 semitonos sin cambiar la velocidad, con lo normal en el centro. Hasta cerrar la app. Mientras no sean
  los normales, se ven junto a la calidad, en acento.
- **Qué le pasa al sonido** (`HojaSonido`, `src/sonido.rs`; al pulsar la calidad o en «Sonido» del clic derecho): de dónde viene, cada cambio y por
  dónde sale, con una frase al final («Tal como viene», «Con 3 cambios tuyos»). Cada paso lleva a su opción.

## Reglas y decisiones

- **mpv en un proceso aparte, por su socket IPC JSON**
  ([ADR-02](../decisions/ADR-02-mpv-en-proceso-aparte.md)), sin vídeo, sin sus scripts de interfaz
  y con caché de 16 MB.
- **Plan B:** si YouTube rechaza una URL recién dada, se pide otra una vez (~0,3 s más). mpv no prueba
  yt-dlp por su cuenta con las direcciones de `googlevideo.com`: no las arregla y perdía dos segundos. Si
  tampoco, se olvida y mpv carga la página de
  YouTube con su propio gancho de yt-dlp (~12 s, más tolerante). Si también falla, un reintento y
  después el error.
- **mpv solo avisa de la pausa cuando cambia**: al empezar una pista se aplica la última conocida
  (`mpv_paused`) ([TRAMPAS](../TRAMPAS.md#youtube-yt-dlp-y-mpv)).
- **Apps gráficas en macOS no heredan el `PATH`**: `search_path` añade `/opt/homebrew/bin` y
  `/usr/local/bin`. En la app de macOS para distribuir pone delante sus `Contents/Helpers/bin` y
  `Contents/Helpers/mpv.app/Contents/MacOS` (`bundled_helpers`; el mpv oficial, con sus bibliotecas
  dentro) y, la primera vez tras descargarla, les quita la cuarentena a esos auxiliares y a su
  Python: macOS mata cualquier auxiliar sin firma de Apple que siga en cuarentena, aunque la app
  ya se haya abierto con «Abrir igualmente» ([ADR-30](../decisions/ADR-30-publicar-en-github-con-actions.md),
  [TRAMPAS](../TRAMPAS.md#macos-y-linux)).
  En Windows pone delante la carpeta del ejecutable (el instalador deja allí
  mpv, yt-dlp y deno), añade detrás la app instalada (`%LOCALAPPDATA%\Programs\Reproductor`, para
  que `target\debug\musicplayer.exe` encuentre su mpv) y las carpetas de winget, Scoop y
  Chocolatey, y `which` añade `.exe`.
- **Windows** ([ADR-24](../decisions/ADR-24-version-de-windows.md)): mpv escucha en la tubería
  `\\.\pipe\musicplayer-mpv-<pid>`, abierta en modo «overlapped» (`tuberia.rs`) para leer
  eventos y escribir órdenes a la vez ([TRAMPAS](../TRAMPAS.md#windows)). Todo proceso auxiliar se
  lanza con `audio::command`, que en Windows quita la ventana de consola. Los controles del sistema
  van atados a la ventana principal (`musicplayer_main_window`).
- **Al empezar una pista nada espera** al historial ni a los plugins: se avisan después.
- **La letra de una canción pulsada se pide al llegar su cola** (unas décimas después), que trae
  el artista limpio y la duración: una sola búsqueda por canción ([letra](letra.md)).
- **Colas de álbumes y playlists en memoria** (`album_queue`): las últimas 24; si una ya se está
  descargando (una precarga), quien la pide espera a esa descarga.
- **Los mensajes de mpv se leen sin árbol JSON** (`Message`, con los nombres prestados de la
  línea): llegan muchas veces por segundo.
- **Las barras de progreso se dibujan en píxeles enteros** (`Slider.drawn`, la línea de la barra
  Compacta y la del mini): la posición cambia diez veces por segundo y, si no avanza un píxel, no
  se redibuja la ventana.
- **Los efectos se calculan en `settings` y los aplica `Player`**: `AppSettings.setOpcion` llama
  a `audio::configure`, que guarda la cadena de filtros; `Player.applyEffects` la pone en mpv (y
  `ensure_engine` al arrancarlo). La interfaz guarda y aplica 250 ms después del último
  movimiento: cambiar `af` corta el audio un instante.
- **mpv muere con la app**, también ante SIGTERM, SIGINT o SIGHUP (`kill <pid>`, Ctrl+C):
  `signals.cpp` convierte la señal en `QCoreApplication::quit()`, la salida normal destruye el
  `Player` y el `Drop` de `Mpv` cierra el proceso. Una segunda señal mata la app sin esperar. El
  yt-dlp residente se cierra solo al ver su stdin cerrado. Con SIGKILL no hay remedio. En Windows
  no hay señales: el proceso se mete al arrancar en un «job» que el sistema cierra al terminar
  (`kill_children_on_exit`), y con él a mpv, yt-dlp y ffmpeg, aunque se cierre a la fuerza.
- **Normalizar con una ganancia por pista y no con un filtro dinámico** (`loudnorm`, `dynaudnorm`): no
  aplasta la música ni gasta CPU. Va en los filtros de cada archivo (`loadfile` con `af`), así que cambia
  justo en el empalme. Si la sonoridad no se sabe al empezar, se averigua para la próxima vez: cambiar
  `af` a mitad corta el audio un instante.
- **La siguiente se prepara tarde** (`EMPALME`): casi ningún cambio en la cola obliga a deshacerlo. Todo lo
  que cambie cuál es (la cola, repetir, el temporizador, los filtros) llama a `olvida_siguiente`.
- **Un motor, una generación:** con el fundido y el relevo hay dos mpv un momento. Cada aviso lleva la
  generación de su motor y `on_event` solo atiende al que suena; los del relevo van a `on_relevo`.
- **El relevo compara relojes tomados al llegar el aviso**, no cuando lo atiende el hilo de Qt, y pide
  dos medidas iguales (o la mediana de cinco): un fotograma lento no lo despista.
- **Lo añadido al acabar es un tramo aparte** (`Parecidas`: desde dónde y a qué se parece; se guarda con la
  sesión). Mover, quitar o insertar corren su principio; «Añadir a la cola» entra delante de él; barajar mezcla lo
  elegido sin tocarlo; y en la historia cuenta como radio, no como el disco. Todo lo que cambie la cola o el
  índice llama a `extend_radio`, y `toca_mas` decide.
- **El motor de reserva abre la siguiente en pausa** 8 s antes del fundido (`Reserva`), y entonces solo hay que quitársela.
  Sus avisos de ese rato (duración, calidad, listo) se guardan y se atienden al entrar. Todo lo que cambia la siguiente
  lo olvida (`olvida_siguiente`).
- **Dos bordes secos y sin silencio** van por el empalme de siempre, que es exacto.
- **La cola anterior es una y solo vive en memoria** (`Dejada`); la guarda `new_request`, por donde pasa todo lo que pone
  otra cola.
- **Al cerrar una escucha la cola ya puede ser otra:** la canción que acaba está en `oyendo`, no en `tracks`.
- **Nunca se le da a mpv una salida que no está**: la daría por error y perdería la canción. Con
  `--audio-fallback-to-null` sigue en silencio hasta que `aplica_salida` pone otra (en todos los motores).
- **De cada salida vale un solo motor de audio**, el primero de la lista de mpv (`salidas::filtra`): las repite por
  cada uno.
- **La ganancia previa va delante de las bandas** y solo con el ecualizador encendido.
- **Lo de AutoEq son datos de fuera**: tamaño limitado, rutas sin `..`, diez bandas o ninguna, ±12 dB. El índice
  (~850 KB) se baja al buscar por primera vez, vale 30 días en `<caché>/musicplayer/autoeq-indice.md` y no se queda
  en memoria.
- **`en_espera`:** la pista está puesta pero mpv no la tiene (la sesión recuperada, tras el temporizador
  o si mpv se cierra). `toggle` la carga en ese segundo; mientras, mpv en reposo dice «no pausado» y no
  cuenta.
- **No se escribe la sesión hasta haber leído la anterior** (`recuperado`). La posición se apunta cada 10 s
  de música, por si la app no se cierra bien.

- **El DJ no toca lo tuyo** ([ADR-47](../decisions/ADR-47-el-dj-marca-lo-suyo-y-no-toca-lo-tuyo.md)):
  - No pone nada con menos de 35 s por sonar (`ASENTADA`) ni con la siguiente ya preparada; lo encontrado espera a la próxima canción.
  - La que se quita no se repone ahí (`vetadas`, en `cola.json`); la que se mueve se queda; barajar mezcla lo tuyo y él vuelve a poner.
  - Nunca al final ni en el tramo de lo parecido, salvo que ya suene ese tramo (`fin_dj`). En la radio de una canción, sí.
  - Recién encendido no espera: si la siguiente ya está preparada, entra detrás de ella. Un fallo de red no cuenta como «no hay nada»: se reintenta en la próxima.
  - Al repetir la cola, las suyas ya oídas se van y busca otras. Apagarlo quita las que no han sonado.
  - Nada de lo que está en la cola (tampoco en otra edición), de lo ya oído en ella ni de lo rechazado.
  - Tres búsquedas de una vez como mucho, y cada respuesta se guarda.

- **El panel del sonido solo dice lo que contesta mpv** (`sonido::PREGUNTAS`): lo que la app cree haber puesto solo sirve para ponerle
  nombre a un filtro, si coincide con el de mpv letra por letra; si no, lo cuenta sin dueño. El fundido es el que `Player` tiene calculado.
  De una descarga no se guarda si era Premium, y no se dice. Pregunta al abrirse y cada segundo; cerrado, nada.
- **Segundos de reloj y de canción** ([ADR-49](../decisions/ADR-49-la-velocidad-separa-el-reloj-de-la-cancion.md)), con otra velocidad:

  | De reloj (`quedan`, `hasta`) | De canción |
  |---|---|
  | `EMPALME`, `RESERVA`, `ASENTADA` (DJ), `ULTIMO_INTENTO`, `RELEVO_MINIMO`, `ADELANTA`, `QUIETA` | Posición, duración, saltos y `APUNTA` |
  | `VENTAJA`, `VENTAJA_SALTO`, `A_LA_PAR` y la demora aprendida del relevo | El análisis, la silueta y todo `Cruce` (`analisis::cruce`) |
  | Los 3, 6 o 10 s de fundido elegidos (pasan a canción al hacer el `Cruce`) | El fundido «Según la canción» |
  | El temporizador y `DESVANECE` | Lo escuchado: historia, Last.fm, ListenBrainz y YouTube |

## Cómo funciona

1. La vista emite `activated(item)` y `Main.qml` llama a `Player.playItem(json)`.
2. `Player::load` pide la URL a [resolucion](resolucion.md): si ya está, `Mpv::load(url)`; si no,
   la resuelve en un hilo y luego la carga.
3. mpv avisa de `time-pos`, `duration`, `pause`, `playback-restart` y `end-file`; `audio.rs` lo
   traduce a `Event` y `Player::on_event` actualiza las propiedades. Al terminar una pista pasa a
   la siguiente y precarga las tres de después.
4. Al empezar: `plugins::emit(Track)` (con el contexto de la cola: `album`, `playlist`, `radio`,
   `lista` o `temporal`), `history::start` y la letra ([letra](letra.md)).
5. Al dejar de sonar una pista anunciada (otra carga, el final de la cola o reiniciar el motor):
   `plugins::emit(Ended { saltada, segundos_escuchados })` (`cerrar_escucha`), con `saltada` si no
   terminó sola y los segundos escuchados de verdad (`seguir_escucha`: solo el avance normal; un
   salto dentro de la pista no suma). Con «repetir la canción», cada vuelta cierra una escucha y
   anuncia otra `Track`, así que Last.fm y ListenBrainz cuentan cada vuelta. Lo guarda la
   [historia](historia.md).

Al arrancar la app, `Player.warmUp` lanza mpv para que la primera pista no pague su arranque.
Stderr escribe `arranque de pista: N ms` en cada una.

## Interfaz

- `Capsula.qml` (opción `reproductor`, `Theme.player`; [ADR-33](../decisions/ADR-33-interfaz-vuelo.md)): una píldora centrada abajo.
  - **Nada de lo que se ve cambia de sitio** ([ADR-37](../decisions/ADR-37-la-capsula-no-se-mueve.md),
    del propietario): ancho constante (776 px) y simétrica: la pausa en el centro exacto de la ventana y tres botones a
    cada lado («Me gusta», barajar y anterior; siguiente, repetir y la luna, que enseña los minutos en su sitio).
    A la izquierda, carátula, título y artista; a la derecha, cola, letra, mini y altavoz. Las herramientas están tenues (`Tenue`) y se avivan al acercar el ratón.
    Mientras suena, el artista deja su sitio al verso que se canta y, con el ratón cerca, al tiempo.
    Pulsarla fuera de los botones abre o cierra «Sonando»; entre dos mandos no hace nada.
  - **Horizonte** (por defecto): el progreso es una línea en el borde de la ventana. Con el ratón
    cerca se levanta la silueta de la canción entera, con lo que falta más tenue (`Player.forma`, de su análisis). Si
    aún no lo hay, la de lo ya oído (el nivel que mide mpv, `Player.nivel`; lo que falta
    sale plano) y una burbuja con el tiempo y el verso de ese punto. Pulsar o arrastrar salta ahí.
  - **El nombre, junto a su carátula**, en un hueco corto para que no flote. Si no cabe, se recorre al pasar el
    ratón (`TextoVivo.recorre`). Con «Sonando» abierta, la carátula deja su disco (`Vinilo`).
  - **El volumen** sale en una pastilla sobre el altavoz al acercarse o con el foco (`volumenVisto`); la rueda sobre
    el altavoz también lo cambia.
  - **Líquida**: el progreso llena la cápsula (`shaders/liquida.frag`), que ondea mientras suena; al
    acercar el ratón crece hacia arriba una franja para buscar. En «Sonando» no se agranda sola.
  - **La cola** crece desde ella (`cola`, Esc la cierra); dentro de «Sonando» el botón abre la pestaña
    Cola. **La siguiente** asoma por detrás en los últimos 12 s o al señalar el botón. Los **avisos
    breves** salen en una pastilla encima (`avisar`); los errores y los largos, en `ToastStack`.
  - Al barajar, las filas de la cola caen en su sitio nuevo (`Player.barajada`).
- `PlayerBar.qml`: con `reproductor` en «Barra», barra flotante en uno de **tres estilos** (opción `barra`, leída en
  `Theme.barStyle`; diseños del propietario):
  - **Islas** (por defecto): tres islas de vidrio sueltas: lo que suena (carátula redonda,
    concéntrica con su píldora, la única carátula que no sigue la opción `esquinas`; título,
    artista y «Me gusta»), los controles con la posición, y mini reproductor, panel y volumen.
  - **Clásica**: una barra de 84 px; en el centro, aleatorio, anterior, reproducir, siguiente y
    repetir, con la posición debajo. La zona central está siempre centrada y con el mismo ancho:
    su margen sale del ancho máximo de lo que suena (300 px), no del título, para que no se mueva
    al cambiar de canción (lo pidió el propietario).
  - **Compacta**: una barra de 64 px; la posición es una línea fina de color de acento en el borde
    de arriba (se pulsa o arrastra; con el foco, las flechas mueven 5 s) y el tiempo va en texto
    junto a los extras.

  Las piezas (`NowPlaying`, `Transport`, `Seek`, `Extras`…) son componentes del mismo archivo que
  comparten los tres; el alto que reserva la ventana es `Theme.barHeight`. Pulsar en una isla fuera de los controles abre «Sonando»
  ([ventana](ventana.md)), preferencia del propietario; los controles se quedan su clic porque
  usan `ReleaseWithinBounds`. El botón de reproducir late mientras la pista se resuelve.
  - **Un solo desenfoque** para las tres islas: se captura la franja de `stageBackdrop` (o
    `NowPlayingView.backdrop`) y se recorta con la forma de las islas (`shapes`); un desenfoque por
    isla costaba más memoria. La isla izquierda (y el extremo izquierdo en Clásica y Compacta)
    recibe el tinte suave de la pista actual (`tint` con `ColorAnimation`), el bloque de título y
    artista hace un micro-deslizamiento vertical al cambiar de canción y el trazo de progreso de
    Compacta suaviza su altura en hover/foco.
  - **«Me gusta»**: pulsarlo lo da en la cuenta de YouTube Music y pulsarlo otra vez lo quita
    (`Library.like(id, titulo, gusta)`), con transición suave de color y un micro-latido único
    (1,0 → 1,22 → 1,0 en 240 ms, omitido en `Theme.reducedMotion`) al activarlo. Está lleno si la
    canción está en la sección «Me gusta», salvo que se acabe de dar o quitar aquí o con la mascota
    (`likeOverride`, que manda hasta que llega la sección nueva). Mientras va la petición no acepta
    otro clic (`likePending`): dos peticiones a la vez podían llegar en desorden. Si falla, vuelve
    a como estaba; el aviso del resultado sale en `ToastStack`. Los botones de la barra heredan la
    compresión táctil `pressed` y la transición de color de `IconButton`
    ([ADR-26](../decisions/ADR-26-movimiento-interaccion-y-microinteracciones.md)).
  - **Aleatorio** mezcla todo lo que no ha sonado de la cola, también lo que iba antes de la que suena
    (`Player.shuffleQueue`, `baraja_cola`); lo ya oído queda delante y, si ya ha sonado casi todo, entra
    otra vez. La siguiente cambia siempre. Con la cola cerrada, la siguiente asoma un momento sobre la
    cápsula. Es una acción, no un modo que se active y desactive.
- `QueueList.qml`: la cola del panel y de «Sonando», con filas `TrackRow`
  ([interfaz-comun](interfaz-comun.md)): la que suena, con el título en acento y ▸ sobre la
  miniatura. Clic derecho abre su menú (lleva `queueIndex`) y arrastrar reordena; un `MouseArea`
  con `preventStealing: true` impide que la lista se quede el gesto.
- **Clic en una canción** (opción `clic`, Opciones › Escuchar), a elegir por el propietario
  ([ADR-23](../decisions/ADR-23-sistema-de-diseno-medidas-y-piezas-comunes.md)): «Doble clic»
  (por defecto: un clic la elige, en vidrio claro, y el doble la hace sonar) o «Un clic» (suena
  al momento). Vale en el detalle, la cola, la temporal y el Muro ([vistas](vistas.md))
  (`Theme.singleClick`).
- Los errores de reproducción salen en el color `error` de la skin, no en el acento.

## Medidas

| Situación | Medida | Fecha y máquina |
|---|---|---|
| CPU de mpv en 10 s: normal / a 1,5× / tono +2 / los dos | 0,55 / 0,71 / 1,30 / 1,52 s | 2026-12-26, M4 Pro, mpv solo, una vez cada una |
| Analizar 4 min: ffmpeg / mpv | 0,28 s y 16 MB / 0,34 s y 116 MB, en su proceso | 2026-12-26, M4 Pro, audio sintético en mono |
| Hasta tener la silueta: canción en el equipo / por la red | 3,1 / 14,5 s desde que suena | 2026-12-26, M4 Pro, release |
| Sonando en Inicio, sin silueta (mide el nivel) / con ella (no lo mide) | 0,25 / 0,23 s de CPU de la app en 14 s, y mpv igual (0,54 / 0,55); 306 / 305 MB | 2026-12-26, M4 Pro, release |
| Proceso mpv en reposo / reproduciendo | 20 MB / ~75 MB | 2026-11-13, M4 Pro |
| Inicio sonando, con letra en japonés, 1440×900 Retina: Horizonte / Líquida / Barra | 347 / 348 / 346 MB; 0,81 / 1,60 / 0,25 s de CPU en 20 s | 2026-12-23, M4 Pro, release |
| Lo mismo en pausa (Horizonte) | 238 MB; 0,06 s de CPU en 20 s | 2026-12-23, M4 Pro, release |
| mpv reproduciendo (`--ao=null`), sin efectos / con 8 bandas y +6 dB | 232 / 231 MB; CPU 0,67 / 0,84 s en ~17 s sonando | 2026-11-18, M4 Pro, release, canciones distintas |

## Archivos

| Archivo | Contenido |
|---|---|
| `src/player.rs` | Singleton `Player`: cola, lista temporal, estado, controles del sistema, avisos |
| `src/audio.rs` | Proceso mpv y su IPC; búsqueda de ejecutables en el `PATH` ampliado |
| `src/tuberia.rs` | Windows: tuberías con nombre «overlapped» (mpv, Discord) y el «job» que cierra a los hijos |
| `src/signals.cpp` | SIGTERM, SIGINT y SIGHUP cierran la app de forma ordenada (y con ella, mpv); en Windows, nada |
| `qml/PlayerBar.qml` | Barra de reproducción en tres estilos (Islas, Clásica, Compacta) |
| `qml/QueueList.qml` | La cola: cuántas son, guardarla, vaciarla, volver a la anterior, y sus filas |
| `qml/ColaLista.qml` | Las filas de la cola, con arrastrar para reordenar |
| `qml/Capsula.qml` | Cápsula: la canción, los mandos fijos, las herramientas, la cola, los avisos y la siguiente |
| `qml/Horizonte.qml` | Progreso en el borde de la ventana, con silueta |
| `qml/BotonPlay.qml` | Reproducir que se transforma en pausa |
| `qml/VolumenElastico.qml` | Volumen que se estira |
| `qml/BurbujaTiempo.qml` | Tiempo y verso al buscar un punto |
| `qml/Ecualizador.qml` | Ecualizador, corrección y amplificador: lo guardado, lo que se edita y ponerlo |
| `qml/AjustesEcualizador.qml`, `qml/AjustesAuriculares.qml` | Las bandas, y buscar la corrección de unos auriculares |
| `qml/MeGusta.qml` | Estado y petición de «Me gusta», compartidos por la barra y la cápsula |
| `shaders/liquida.frag` | Relleno de la Líquida (+ `.qsb`); se compila con `scripts/shaders.sh` |
| `src/reanudar.rs` | La sesión en disco: `reproduccion.json` y `cola.json` |
| `src/salidas.rs` | Las salidas de audio, la elegida y la que se usa |
| `src/analisis.rs` | Análisis de cada canción: medirla, guardarlo, su forma y cómo fundir dos (`cruce`) |
| `src/autoeq.rs` | Índice y correcciones de AutoEq: bajar, buscar y leer |

### Dónde está cada cosa

| Concepto | Símbolo |
|---|---|
| Estilo de la barra y su alto | [`barStyle`](../../qml/Theme.qml), [`barHeight`](../../qml/Theme.qml) |
| Radio sin fin | [`extend_radio`](../../src/player.rs), [`RADIO_MARGIN`](../../src/player.rs) |
| Dónde va cada invitada del DJ | [`huecos`](../../src/dj.rs), [`repasa_dj`](../../src/player.rs), [`pon_invitadas`](../../src/player.rs) |
| De dónde sale y por qué | [`busca`](../../src/dj.rs), [`Invitada`](../../src/dj.rs) |
| Lo que dice de ella | [`frase`](../../qml/Dj.qml), [`marca`](../../qml/Dj.qml) |
| Velocidad y tono, y llevarlos a todos los motores | [`pon_ritmo`](../../src/player.rs), [`motores`](../../src/player.rs), [`full_chain`](../../src/audio.rs) |
| El camino del sonido | [`camino`](../../src/sonido.rs), [`mira_sonido`](../../src/player.rs), [`contesta`](../../src/player.rs) |
| Seguir al acabar | [`toca_mas`](../../src/player.rs), [`Parecidas`](../../src/reanudar.rs), [`quita_parecidas`](../../src/player.rs) |
| Resto de una playlist | [`trae_resto`](../../src/player.rs), [`QueuePage`](../../src/ytm.rs) |
| Vaciar, deshacer y volver a la cola anterior | [`vaciar_cola`](../../src/player.rs), [`deshacer_vaciado`](../../src/player.rs), [`volver_a_la_anterior`](../../src/player.rs) |
| Salida de audio | [`efectiva`](../../src/salidas.rs), [`aplica_salida`](../../src/player.rs), [`eligeSalida`](../../qml/Catalog.qml) |
| Ecualizador de cada salida | [`output_profiles`](../../src/settings.rs), [`profile_for`](../../src/audio.rs) |
| Corrección de auriculares | [`busca`](../../src/autoeq.rs), [`lee`](../../src/autoeq.rs), [`corrige`](../../qml/Ecualizador.qml) |
| Elegir algo para reproducir | [`play_item`](../../src/player.rs) |
| Barajar | [`baraja_cola`](../../src/player.rs), [`shuffle_tracks`](../../src/player.rs) |
| Colas en caché | [`QUEUES`](../../src/player.rs) |
| Precarga de las siguientes | [`prefetch_next`](../../src/player.rs) |
| Órdenes del sistema | [`on_media_command`](../../src/player.rs) |
| Siguiente pedida por el usuario (`saltada`) o al acabar la pista | [`next`](../../src/player.rs), [`advance`](../../src/player.rs) |
| Lanzar mpv | [`spawn`](../../src/audio.rs) |
| Eventos de mpv | [`read_events`](../../src/audio.rs) |
| Fin de una escucha y tiempo escuchado | [`cerrar_escucha`](../../src/player.rs), [`seguir_escucha`](../../src/player.rs) |
| `PATH` ampliado | [`search_path`](../../src/audio.rs) |
| Lanzar un proceso auxiliar (sin consola en Windows) | [`command`](../../src/audio.rs) |
| Tubería de mpv en Windows | [`socket_path`](../../src/audio.rs), [`Tuberia`](../../src/tuberia.rs) |
| Cerrar a los hijos en Windows | [`kill_children_on_exit`](../../src/tuberia.rs) |
| Cadena de filtros del ecualizador | [`effects_chain`](../../src/audio.rs), [`configure`](../../src/audio.rs) |
| Aplicar los efectos a mpv | [`apply_effects`](../../src/player.rs), [`set_effects`](../../src/audio.rs) |
| Estado del ecualizador y su interfaz | [`guarda`](../../qml/Ecualizador.qml), [`band`](../../qml/AjustesEcualizador.qml) |
| Cerrar mpv al salir | [`Drop for Mpv`](../../src/audio.rs) |
| Señales de terminar → salir de Qt | [`musicplayer_handle_signals`](../../src/signals.cpp) |
| Arrastrar en la cola | [`startDrag`](../../qml/ColaLista.qml) |
| Forma del reproductor y si es cápsula | [`player`](../../qml/Theme.qml), [`capsule`](../../qml/Theme.qml) |
| Cápsula abierta, avisos y siguiente | [`abierta`](../../qml/Capsula.qml), [`avisar`](../../qml/Capsula.qml), [`siguiente`](../../qml/Capsula.qml) |
| Silueta de lo oído | [`niveles`](../../qml/Horizonte.qml) |
| Volver a poner la sesión | [`recupera`](../../src/player.rs), [`punto`](../../src/reanudar.rs) |
| Pista puesta sin cargar | [`coloca`](../../src/player.rs), [`en_espera`](../../src/player.rs) |
| Empalme sin hueco | [`prepara_siguiente`](../../src/player.rs), [`empalma`](../../src/player.rs), [`append`](../../src/audio.rs) |
| Ganancia de normalizar | [`normal_gain`](../../src/audio.rs), [`loudness`](../../src/stream.rs) |
| Analizar una canción y su forma | [`pide`](../../src/analisis.rs), [`mide`](../../src/analisis.rs), [`forma`](../../src/analisis.rs) |
| Bajar la que suena y la siguiente | [`vigila_adelanto`](../../src/player.rs), [`adelanta`](../../src/oidas.rs) |
| Fundido según la canción | [`cruce`](../../src/analisis.rs), [`abre_reserva`](../../src/player.rs), [`entra_reserva`](../../src/player.rs) |
| Fundido entre canciones | [`prepara_fundido`](../../src/player.rs), [`mezcla`](../../src/player.rs), [`crossfade_volumes`](../../src/audio.rs) |
| Sonar ya y relevo a Premium | [`suena_mientras`](../../src/player.rs), [`mejora`](../../src/player.rs), [`lanza_relevo`](../../src/player.rs), [`on_relevo`](../../src/player.rs), [`cruza`](../../src/player.rs) |
| Temporizador de apagado | [`poner_temporizador`](../../src/player.rs), [`vigila_temporizador`](../../src/player.rs) |

## Dependencias

- **[descargas](descargas.md)** (`descargas::letra`, `miniatura_publica`): la letra guardada y la miniatura para los plugins.
- **[resolucion](resolucion.md)** (`resolver::*`): URL de cada pista, precarga. Léela si tocas cómo
  se carga una pista.
- **[catalogo](catalogo.md)** (`ytm::queue`, `ytm::playlist_tracks`): colas y canciones.
- **[letra](letra.md)** (`lyrics::fetch`): pedir la letra al empezar.
- **[historial](historial.md)** (`history::start`, `history::watched`): avisos de escucha.
- **[plugins](plugins.md)** (`plugins::emit`, `plugins::media_enabled`): repartir lo que pasa.
- **[historia](historia.md)** (`historia::cerrar_y_volcar`): guardar la escucha en curso en disco al salir (`PlayerRust::drop`).
- **[sesion](sesion.md)** (`account::cookies_copy`): cookies para el gancho de yt-dlp de mpv.
- El menú de clic derecho de las filas de la cola lo abre `Main.openMenu` ([ventana](ventana.md)).
- **[interfaz-comun](interfaz-comun.md)** (`WheelScroll`, `TrackRow`): la rueda y las filas de la cola y la temporal.
- **[personalizacion](personalizacion.md)** (`Decorado`, `Prisma`, `Theme.prismOn`): el decorado de la
  zona «panel» en la cola (`Player.radioLoading`: fila de «Radio sin fin» buscando) y los detalles
  prismáticos de la barra (progreso, volumen, «Me gusta», saludo al cambiar de canción).
- **La usan:** [ventana](ventana.md), [vistas](vistas.md), [detalle](detalle.md),
  [letra](letra.md), [catalogo](catalogo.md).
## Estado actual

- **Última verificación:** 2026-12-26, la cápsula Compacta en «Sonando» y fuera, a 1440 y 1120 px, en Vidrio y Papel, con el volumen, la rueda, el temporizador en minutos y un nombre largo; antes, 2026-12-26, el DJ recién encendido con YouTube de verdad (sin sesión): a media cola, en lo parecido, a 25 s del final, con una sola canción, sin red y pulsando la misma manera; antes, 2026-12-26, velocidad, tono y panel del sonido; el DJ con YouTube de verdad, sin sesión; antes, 2026-12-26, el DJ con un servidor de pruebas: las tres maneras, sin red, barajar, repetir, vaciar y deshacer, quitar y reabrir, fundido y empalme; antes, 2026-12-26, tramos de la cola: arrastrar entre dos, barajar y reabrir la app; antes, 2026-12-26, análisis, silueta entera y fundido según la canción; playlist larga, guardar, vaciar y recuperar la cola; seguir al acabar, salida de audio y corrección de auriculares; también, barajar una cola empezada por la mitad y el nombre centrado en la cápsula, corto, largo, sin artista y con el ratón encima; antes, 2026-12-24, relevo a Premium con la cuenta del propietario (desfase de 0 a 9 ms), fundido de 3 s con audio local y reintento tras un rechazo ([historial](../history/verificacion/reproduccion.md)).
- **Pruebas:** `mod tests` de `src/audio.rs` (cadena de filtros y mensajes IPC) y de `src/player.rs`
  (`artist_from_subtitle`, `track_from` y `shuffle_tracks`); además `--autoplay` y
  `--probe play` ([verificar-reproduccion](../runbooks/verificar-reproduccion.md)); la radio sin
  fin, con `--play ID --play-index 46` y `--probe radio ID`.
- **Sin verificar:** la velocidad y el tono de oído, y con el relevo a Premium; el panel del sonido con una canción de internet y con salida de verdad; el fundido según la canción, de oído y con música de verdad; el análisis en Windows (el camino con mpv escribe a un archivo) y Linux; guardar la cola como playlist con una cuenta; desenchufar un aparato de verdad (se simuló la lista de mpv), las salidas en Windows y Linux y cómo suena una corrección; el relevo a Premium y el fundido, de oído y fuera del Mac; el empalme oído en unos altavoces (se midió en la salida de mpv y en la app con `--ao=null`), la sonoridad con Premium y el temporizador en Windows y Linux; en Windows, la reproducción con la ventana (`--autoplay`), el «job», los
  controles multimedia con el HWND y que no se abran consolas; el sonido real del ecualizador y el amplificador (las pruebas van con
  `--ao=null`) y el corte al cambiarlos mientras suena; MPRIS en GNOME y KDE con Wayland; dar y quitar «Me gusta» y «Aleatorio» de
  la barra con sesión y música sonando; la app de macOS para distribuir descargada de verdad y
  aprobada con «Abrir igualmente», y la que compila GitHub Actions (macOS 15).
- **Historial:** [docs/history/verificacion/reproduccion.md](../history/verificacion/reproduccion.md).

## Pendiente

- Con «La del sistema», el ecualizador no distingue a qué aparato la lleva el sistema: mpv no lo dice por una
  propiedad.
- Probar si libmpv embebido ahorra memoria frente al proceso ([ROADMAP](../ROADMAP.md)).
