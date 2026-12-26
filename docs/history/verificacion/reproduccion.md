# Historial de verificación · Reproducción y cola

Cómo se verificó esta área, fecha a fecha. Es un registro: las cifras y lo que «no se verificó»
son de cuando se escribieron. El estado actual está en su [ficha](../../areas/reproduccion.md#estado-actual).

Lo nuevo va arriba: añade una sección `## AAAA-MM-DD · qué se verificó` encima de las anteriores.

## 2026-12-26 · la cápsula, «Compacta» (rama `feature/letra-viva`)

- El nombre centrado en su hueco flotaba, y más en «Sonando», donde la carátula se plegaba. El propietario eligió la F de `propuestas/isla-simetrica.html`: 776 px (antes 880), simétrica, y el disco en «Sonando».
- La luna enseña los minutos en su sitio: antes crecía hacia la izquierda.
- Capturas: Inicio, «Sonando» Grande y Clásica, cola, 1120×720, Papel; la rueda sobre el altavoz (80 → 92), el temporizador a 15 y un nombre de 64 caracteres recorriéndose.
- **No se verificó:** arrastrar la barra de volumen con un ratón de verdad; «Líquida»; Windows y Linux.

## 2026-12-26 · el DJ entra al pulsarlo (rama `feature/letra-viva`)

- «Muchas veces clicko el dj y no aparecen las canciones en la cola» (el propietario). Causas: en el tramo de lo parecido no ponía nada; con menos de 35 s por sonar, tampoco; pulsar la manera ya puesta no hacía nada; en la radio de una canción, su primera página es la propia cola; y un fallo de red se apuntaba como «aquí no hay nada». Todo, sin decirlo.
- Probado con `--set dj` y con clics en su menú: seis casos, con su línea `dj:` en la terminal y la marca en la cola.
- La letra se pide también al recuperar la sesión en pausa: antes, «Sonando» no la tenía hasta reproducir.
- **No se verificó:** con la cuenta y Premium; la manera «Tu historia» recién encendida.

## 2026-12-26 · velocidad, tono y panel del sonido (rama `feature/letra-viva`)

- **Cadena:** con velocidad 1 y tono 0, la orden `loadfile` es la de antes, letra por letra (prueba de Rust).
- **mpv a un archivo**, con un seno de 440 Hz y 6 s: +2 semitonos da 494 Hz y 6,09 s; a 1,5× y +2, 494 Hz y 4,08 s; a 0,75×,
  440 Hz y 8,0 s. El tono tarda 35 ms en arrancar.
- **En la app, con canciones de 75 s y fundido de 3 s:** a 1× empieza en el segundo 72,1 y la historia apunta 72 s; a 2×, en el
  69,0 (6 de canción, 3 de reloj) y apunta 69 s; las dos, completas. Con canciones de 14 s a 2× y −2 semitonos, empalmes seguidos sin
  aviso de mpv, que sí se quejaba con el filtro del tono delante: ahora va el último.
- **Panel del sonido:** pruebas de Rust con Premium, guardada, descargada, ecualizador de una salida, fundido según la canción,
  conversión de frecuencia, mpv sin contestar y una cadena que no es la esperada. En la app, una descarga (en tres idiomas) y un
  archivo de prueba con auriculares, amplificador, velocidad, tono y fundido, e ir a la opción del fundido.
- **Mover los dos deslizadores con música** y «Volver a lo normal»: sigue sonando, sin errores ni avisos de mpv.
- **No se verificó:** de oído; el panel con una canción de internet (la única prueba con YouTube dio con una que pide cuenta), con
  volumen igualado ni con salida de verdad (va con `--ao=null`); el relevo a Premium a otra velocidad; Discord y el Centro de control a la vista; Windows ni Linux.

## 2026-12-26 · DJ invitado (rama `feature/letra-viva`)

- **Pruebas puras** por caso: lo parecido, la radio que crece, barajar, repetir, vaciar y deshacer, reabrir con una vetada, y cerca del final.
- **En la app**, con un servidor de pruebas y canciones de 14 s: las tres maneras; «Tu historia» sin red (tres olvidadas); barajar quita las
  suyas y conserva las diez; repetir una cola de tres trae otras dos a la vuelta; quitar una y reabrir (el hueco sigue vetado); apagarlo desde
  el menú; entrar en una suya con empalme y con fundido de 3 s; épocas en la cola a la vez.
- **Arreglado de paso:** `mezclas::intercala` dejaba fuera las canciones sin artista, y al cambiar de edición la que suena
  (`replace_video_id`) no se apuntaba como oída.
- **Con YouTube de verdad, sin sesión** (lo probó el agente que revisa): cola de cinco con «gemela» cada una; metió 三原色,
  Crossing Field, ルル y 怪物, cada una tras la suya, y saltar a una de ellas arrancó en 125 ms.
- **No se verificó:** el relevo a Premium con una suya, Windows ni Linux.

## 2026-12-26 · tramos de la cola (rama `feature/letra-viva`)

- Una cola con tres tramos, dos meses y una semana: se enseñan, sobreviven a cerrar la app, una canción arrastrada toma el de su sitio
  nuevo y barajar los quita.

## 2026-12-26 · análisis, silueta y fundido según la canción (rama `feature/letra-viva`)

- **Análisis:** audio sintético (silencio de 2 s, 40 s con bajada desde el 34 y silencio de 3 s): suena de 2,0 a 42,0. Una
  canción real de 53 s, en 0,11 s; 499 bytes cada una.
- **Con YouTube:** la primera quedó guardada y analizada a los 14,5 s; la siguiente, a mitad de la actual, y sonó desde su
  archivo (`lsof`). Al saltar la primera a los 19 s, su audio se borró y el análisis quedó.
- **Fundidos en la app**, sin red: seca con 3 s de silencio → con 1,5 s de silencio delante, 0,5 s en el 40,1 y la otra
  desde el 1,0; la que se apaga → entrada suave, 4,8 s en el 37,2 de 45; seca → seca, empalme; con «6 s», 6,0 s en el 39,0.
- **Silueta:** capturas con el ratón encima, con análisis (entera, lo que falta más tenue) y sin él (solo lo oído).
- **Medidas:** apagar el nivel en directo ahorra poco: 0,02 s de CPU de la app en 14 s. Con las dos pruebas por
  `MUSICPLAYER_DEBUG_AUDIO` mpv gasta lo mismo; compararla con una descarga engaña (190 MB frente a 95 con el mismo
  archivo, sin averiguar por qué).
- **De paso:** mpv abría la carátula que está junto a cada canción guardada; ya no (`--cover-art-auto=no`).
- **Sin verificar:** de oído, Windows, Linux y ver crecer la silueta si el análisis llega con el ratón encima.

## 2026-12-26 · playlist larga, barajar por tramos y la cola (rama `feature/letra-viva`)

- **Playlist larga:** la continuación de una lista es `nextContinuationData` (comprobado con YouTube: 50 + 49 + 1, sin
  repetir). En la app, con un servidor falso de cuatro páginas: la cola pasó de 5 a 20 sin etiqueta, también con
  «Parar», y barajada tras la primera página quedó mezclada entera, sin cambiar la que suena.
- **Con lo parecido en la cola:** barajar mezcló las tres elegidas y dejó las seis añadidas en su sitio; quitar una y «No
  me gusta» la sacaron sin mover la etiqueta.
- **La cola:** vaciar dejó la que suena y no pidió nada hasta los 30 s de una canción de 75; «Deshacer» devolvió las nueve;
  poner otra cosa y volver recuperó la cola, la canción y su segundo. Sin sesión, guardar dice que hace falta.
- **Fallo encontrado:** el botón de un aviso no recibía el clic: el arrastre de `ToastStack` estaba por encima.
- **Sin verificar:** guardar la cola como playlist con una cuenta (no se ha usado la del propietario).

## 2026-12-26 · seguir al acabar, salida de audio y corrección de auriculares (rama `feature/letra-viva`)

- **Seguir al acabar** (audio local de 14 s y un servidor de YouTube Music de pega): un disco pasó de la última a la
  primera parecida con empalme, y con `fundido` a 3 s, con fundido; la repetida no entró; a las seis canciones pidió
  más. Con «Parar» y sin red, paró sin error. Con la respuesta 20 s tarde, sonó al llegar. Con repetir la cola no
  pidió nada; con el temporizador al acabar la canción, dejó puesta la parecida en pausa. Una vez con YouTube de
  verdad: +49 canciones y empalme. Arrastrar una canción a cada lado de la etiqueta corre el tramo.
- **Salidas:** con el mpv de verdad y `--ao=null`, elegir los altavoces del Mac desde la cápsula y una inventada
  (cae a la del sistema y sale «no disponible»). Con un mpv intermedio que quita y pone una salida a media canción:
  cambio y vuelta con su ecualizador, sin perder el punto; y con aviso de que no se puede abrir. mpv suelto, con el
  audio de verdad a volumen 0: con `--audio-fallback-to-null` la posición sigue y vuelve al poner la del sistema.
- **Auriculares:** índice real (8.850 entradas), «xm4» y «wh xm4», y la corrección de «Sony WH-1000XM4» de
  oratory1990; mover una banda, «Quitar» y un ecualizador solo de la salida del sistema.
- **Memoria:** mpv en reposo, 112,3 MB sin observar la lista de salidas y 112,7 observándola (mpv de Homebrew, sin
  las opciones de la app).
- **Sin verificar:** desenchufar un aparato de verdad, el sonido, Windows, Linux y el menú de la bandeja a la vista.

## 2026-12-26 · barajar cambia el orden de verdad (rama `feature/letra-viva`)

- **Petición:** «que la funcion de aleatorizacion de la cola funcione de forma que cambie el orden».
- **Causa:** solo mezclaba lo que iba detrás de la que suena: en una playlist empezada por la mitad, lo de antes no
  entraba; con dos por delante, la mitad de las veces quedaba igual; y con la cola cerrada no se veía nada.
- **Cambio:** `baraja_cola`, con `oidas` (lo que ha sonado desde que se puso la cola); en `Capsula.qml`, la
  siguiente asoma al barajar.
- **Cómo:** cuatro pruebas de Rust; en la app, siete pistas empezando por la cuarta: `1 2 3 [4] 5 6 7` pasó a
  `[4] 3 5 1 6 7 2`, otra pulsación dio `[4] 1 6 2 5 3 7`, y «siguiente» puso la 1.
- **Sin verificar:** con una radio de YouTube que sigue pidiendo canciones; las barras de `PlayerBar.qml`.

## 2026-12-26 · el nombre, centrado en la cápsula (rama `feature/letra-viva`)

- **Petición:** «el nombre a la izquierda queda raro dado que se siente fuera de centrado, pasa por ejemplo mucho
  con nombres pequeños».
- **Cambio:** `textos` de `qml/Capsula.qml` centra las dos líneas (`TextoVivo.align`) y, sin segunda línea, el
  nombre queda en el centro del alto.
- **Cómo:** capturas con «Numb», «Ela» y un nombre que no cabe, con carátula y con «Sonando» abierta, sin artista
  y con el ratón encima.
- **Sin verificar:** el verso que susurra bajo el nombre, con «Líquida», y las barras de las versiones anteriores
  (`PlayerBar.qml`), que no se han tocado.

## 2026-12-24 · el relevo a Premium, cinco veces más corto

- **Fallo:** con la Premium ya lista, el relevo tardaba 2,0 s más en ponerla: abría entonces el segundo mpv, iba
  0,9 s por delante y esperaba cinco medidas (una cada 0,1 s).
- **Ahora:** ~0,42 s en cinco canciones, con 0 a −7 ms de desfase. Canción pulsada en un álbum recién abierto:
  Premium desde el principio, a los 261 ms. Pausar antes o durante el relevo sigue bien y no quedan mpv vivos.
- **No verificado:** de oído.

## 2026-12-24 · relevo a Premium (ADR-39), fundido y rechazos

- **Relevo:** cinco canciones con la cuenta del propietario (con su permiso, copia borrada al acabar):
  suenan a los 223–254 ms del clic y pasan a Premium (226–266 kbps) con −1 a −5 ms de desfase. Antes, 3,4 s
  la primera. Con pausa antes de que llegue, sigue en Premium por donde iba.
- **App empaquetada** (sin Homebrew en el `PATH`): tres canciones Premium, 202–670 ms y relevo con −8 a −10 ms.
- **Rechazos:** estropeando la primera URL a propósito, otra suena a los 476–564 ms. Antes, ~2 s o más.
- **Fundido:** 3 s entre dos tonos, leyendo los volúmenes por el socket de cada mpv: se cruzan sin bache y el
  primer motor se cierra.
- **No verificado:** de oído; saltar dentro de la canción justo durante el relevo; Windows y Linux.

## 2026-12-24 · Cápsula sin movimiento (ADR-37)

- **Cómo:** capturas en reposo, con el ratón encima, con temporizador, cola, «Sonando», Líquida, skin
  Papel y ventana de 1120 × 720 (`--ventana`): la pausa, siempre en el centro. Un clic simulado desde
  fuera pausa; otro entre dos mandos no abre «Sonando».
- **No verificado:** con el ratón de verdad, que es como apareció el problema.

## 2026-12-24 · sesión recordada, empalme sin hueco, igualar el volumen, temporizador y silencio

- **Cómo:** macOS (M4 Pro, release), `HOME` de pruebas y `MUSICPLAYER_SILENT=1`. `cargo test` (128/128).
- **Empalme:** dos trozos de un mismo seno por la cola interna de mpv con `--ao=pcm`: 8,000 s exactos de
  3 + 5, sin ceros en la costura y con la ganancia cambiando ahí mismo (−6,00 dB). En la app,
  `MUSICPLAYER_DEBUG_AUDIO=a.flac,b.flac` y dos canciones reales desde 14 s antes del final: «empalme con
  la siguiente, sin cargarla» y, leyendo `af` por el socket de mpv, −3,8 dB y luego −5,4 dB.
- **Sesión:** cerrar y abrir deja canción, posición, cola de 50 y volumen; `reanudar: sonando` desde el
  segundo 61 arranca en 331 ms. Reabrir en silencio lo conserva.
- **Temporizador:** `--temporizador 0.15` pausa a los 9 s; `--temporizador cancion`, al acabar.
- **No verificado:** el sonido real, Premium, Linux y Windows.

## 2026-12-23 · Cápsula «Vuelo»: Horizonte y Líquida (ADR-33)

- **Cambio:** `Capsula`, `Horizonte`, `BotonPlay`, `VolumenElastico`, `BurbujaTiempo` y `MeGusta`; opción
  `reproductor`; señal `Player.barajada`. Medido en release frente a la versión anterior (338 MB y
  0,25 s de CPU en 20 s sonando en Inicio).
- **Cómo:** `cargo build --release` sin avisos, `cargo test` (109/109), `python3 scripts/docs.py check`
  y capturas `--shot` revisadas a ojo, con `HOME` aislado, `MUSICPLAYER_SILENT=1`, sin sesión y el
  ratón simulado (`MUSICPLAYER_DEBUG_CLICK`).
- **Sin verificar:** «Me gusta» con sesión; el volumen, la cola y el arrastre con un ratón de verdad; la silueta
  con sonido real (se probó con `--ao=null`); Linux y Windows.

## 2026-12-04 · Hito 1: recuperación de mpv, cierre limpio y álbum en controles multimedia

- **Cambio:** `audio::Event::Exited`, `Mpv::alive`, `mpv_generation` y reinicio automático una vez en `start_stream` / `Event::Exited` si `mpv` termina inesperadamente; `PlayerRust::drop` cierra la escucha local al salir; `publish_media` y `announce` propagan `album`.
- **Cómo:** `cargo build --release` sin avisos, `TMPDIR=/tmp cargo test` en verde y prueba `--autoplay --then-next` con `MUSICPLAYER_SILENT=1` en `HOME` aislado (`arranque de pista: 471 ms`, `sonando true`, sin `error`, captura revisada).
- **Sin verificar:** caída forzada de `mpv` en marcha en Windows y Linux.

## 2026-12-04 · App de macOS para distribuir: QtMultimedia dentro y compilación como en Actions

- **Cambio:** `crear-app-macos.sh` completa tras `macdeployqt` los frameworks de Qt que este no
  encuentra (`completar_qt`: QtMultimedia, QtMultimediaQuick, QtConcurrent), copia el backend
  `PlugIns/multimedia/libdarwinmediaplugin.dylib`, quita QtQuick.Timeline (no se usa) y se para si
  queda algún framework de Qt sin copiar. Las variables junto a «…» o «»» van con llaves.
- **Cómo:** `LC_ALL=C LANG=C scripts/crear-app-macos.sh --distribuible` en el M4 Pro (como en el
  ejecutor de GitHub); la misma prueba en cuarentena con `env -i` de la entrada anterior; y un
  programa mínimo dentro de `Contents/MacOS` que abre con `dlopen` los plugins
  `PlugIns/quick/libquickmultimediaplugin.dylib` y `PlugIns/multimedia/libdarwinmediaplugin.dylib`
  con `DYLD_PRINT_LIBRARIES=1`.
- **Resultado:** `.dmg` de 179 MB (app de 438 MB), firma estricta correcta; los dos plugins cargan
  y ninguna biblioteca viene de `/opt/homebrew`; residente 3,1 s, `sonando true` sin error,
  arranque de pista 297 ms. El `.dmg` anterior no llevaba QtMultimedia: la carátula animada no
  habría funcionado.
- **No verificado:** la carátula animada reproduciéndose de verdad desde el `.dmg`; el `.dmg` de
  GitHub Actions (macOS 15).

## 2026-12-04 · App de macOS para distribuir: mpv de la app y cuarentena

- **Cambio:** `audio::search_path` pone delante `Contents/Helpers/bin` y el mpv oficial de
  `Contents/Helpers/mpv.app` en la app de `crear-app-macos.sh --distribuible`, y
  `audio::release_quarantine` quita la cuarentena de los auxiliares la primera vez
  ([ADR-30](../../decisions/ADR-30-publicar-en-github-con-actions.md)).
- **Cómo:** `cargo build --release` sin avisos, `cargo test` (92 pruebas); `scripts/crear-app-macos.sh
  --distribuible` en el M4 Pro (macOS 27.2). Una copia de la app con `com.apple.quarantine` en
  todos los archivos de `Helpers` y del Python (4385), lanzada con `env -i` (sin Homebrew en el
  `PATH`), `HOME` temporal y `MUSICPLAYER_SILENT=1`: `--shot … --section albumes --index 5
  --autoplay --autoplay-delay 6000 --then-next 15000`.
- **Resultado:** «auxiliares: cuarentena quitada de 4644 archivos de la app»; el único hijo es el
  mpv de la app; `vmmap` no muestra ninguna biblioteca de `/opt/homebrew`; `estado: … | sonando
  true | error  |`, arranque de pista 198–433 ms; la captura muestra la interfaz completa. Sin la
  limpieza, el mismo `deno` en cuarentena muere con `SIGKILL` (salida 137).
- **No verificado:** descargar el `.dmg` de verdad y abrirlo con «Abrir igualmente» (la
  aprobación de Gatekeeper, en el Mac del propietario); la app compilada en GitHub Actions
  (macOS 15); Windows desde el workflow; Linux.

## 2026-12-04 · Orden de `clear_animada()` en `Player::load`

- **Cambio:** en `src/player.rs`, `clear_animada()` se ejecuta antes de emitir `set_index`,
  `set_title` y `set_artist`, `animada_pedida` incluye `video_id` y `buscar_animada()` incrementa
  `animada_token` en cada nueva búsqueda.
- **Cómo:** `cargo build --release` (0 avisos), `TMPDIR=/tmp cargo test` (88/88 en verde) y prueba
  `--section inicio --autoplay --autoplay-delay 3500 --then-next 6000 --now --set caratulaAnimada
  si` (`HOME` temporal, `MUSICPLAYER_SILENT=1`).
- **Resultado:** pista 1 (56 ms) y pista 2 (18 ms) arrancan limpias con `sonando true`, sin `error`
  y cola de 75 pistas.
- **No verificado:** cambio de pista con dos álbumes con vídeo animado de Apple Music en vivo,
  sonido real, Linux y Windows.

## 2026-12-04 · Tinte sutil de la pista actual y micro-transición de metadatos en `PlayerBar`

- **Cambio:** recepción de `tint` (`playingProbe.tint` con `ColorAnimation`) en `PlayerBar.qml` para
  teñir sutilmente la isla izquierda (y el extremo izquierdo en Clásica y Compacta), micro-transición
  vertical de título/artista al cambiar de pista (`metaAnim`) y `Behavior on height` en la línea de
  progreso del estilo Compacta; `backdrop` aislado a `stageBackdrop`.
- **Cómo:** `cargo build --release`, `TMPDIR=/tmp cargo test --release`, `python3 scripts/docs.py
  check` y captura `--shot` con `--play TqyfmFaZlqw --play-title "紅蓮華 - Gurenge"` +
  `MUSICPLAYER_DEBUG_AUDIO` (`arranque de pista: 20 ms`, `sonando true`, `error  `, `cola 50`).
- **Resultado:** barra Islas limpia con reproducción activa y cero errores de QML.
- **No verificado:** estilos Clásica y Compacta en captura nueva con pista sonando; transición de
  tinte entre dos pistas con carátula real de red; sonido real; Linux y Windows.

## 2026-12-04 · Decorados por zonas (rama `t3/decorados-por-zona`)

- **Cambio:** `Player.radioLoading` (cualidad nueva), fila de «Radio sin fin» buscando en `QueueList`, volumen en prisma (M6) y saludo prismático al cambiar de canción en `PlayerBar`.
- **Cómo y resultado:** capturas `--shot` en release con `HOME` temporal; detalle en el
  [historial de personalizacion](personalizacion.md) y [ADR-29](../../decisions/ADR-29-decorados-en-carpeta.md).
- **No verificado:** Linux, Windows, con sesión y los gestos temporales (ver personalizacion).

## 2026-12-04 · Decorados y detalles prismáticos (rama `t3/decorados-ralsei-prisma`)

- **Cambio:** detalles prismáticos en la barra de progreso y «Me gusta» (`PlayerBar.qml`); ver [ADR-29](../../decisions/ADR-29-decorados-en-carpeta.md) y
  [personalizacion](../../areas/personalizacion.md). Archivos: `qml/PlayerBar.qml`.
- **Cómo:** `cargo build --release` sin avisos, `cargo test --release` y `python3 scripts/docs.py
  check`; capturas `--shot` en release con `HOME` temporal, `MUSICPLAYER_SILENT=1` y un decorado de
  prueba (`mezcla: luz`, paleta `prisma`): `--autoplay` con el decorado de prueba: el progreso sale con el degradado; `sonando true`, sin `error`.
- **Resultado:** el decorado funde sin rectángulo negro ni comerse el sombrero petróleo, no tapa
  avisos ni controles y desaparece con «Ninguno»; sin errores de QML en la terminal.
- **No verificado:** Linux, Windows, ventanas pequeñas, con sesión, la app empaquetada.

## 2026-12-04 · Respuesta táctil, `ColorAnimation` y micro-latido de «Me gusta» en `PlayerBar`

- **Cambio:** respuesta táctil `pressed` y `ColorAnimation` en los botones de `PlayerBar` (vía
  `IconButton`, incluyendo `RepeatButton` y el corazón), micro-latido único (`1,0 → 1,22 → 1,0` en
  240 ms, omitido en `Theme.reducedMotion`) al activar «Me gusta», y respeto de `Theme.reducedMotion`
  en el pulso de carga de `PlayButton` ([ADR-26](../../decisions/ADR-26-movimiento-interaccion-y-microinteracciones.md)).
- **Cómo:** `cargo build --release`, `TMPDIR=/tmp cargo test`, `python3 scripts/docs.py check` y
  pruebas con `--play dQw4w9WgXcQ` y `MUSICPLAYER_SILENT=1` (`arranque de pista: 352 ms`, `sonando
  true`, `error  `, `calidad Opus · 124 kbps`), más clic en «Reproducir a continuación» (`arranque
  de pista: 125 ms`, `sonando true`).
- **Resultado:** barra Islas limpia, tiempos tabulares correctos y cero errores de QML.
- **No verificado:** pulso real del corazón al dar «Me gusta» con sesión iniciada; estilos Clásica y
  Compacta en capturas nuevas; sonido real; Linux y Windows.

## 2026-11-22 · mpv no se encontraba con `cargo build` en Windows

- **Fallo:** `target\debug\musicplayer.exe` decía «No se pudo iniciar el motor de audio (mpv)»: en Windows solo se buscaba mpv en el `PATH` y junto al ejecutable, y fuera del instalador no hay ninguno.
- **Cambio:** `search_path` añade en Windows `%LOCALAPPDATA%\Programs\Reproductor` y las carpetas de winget, Scoop y Chocolatey; el mensaje de error dice dónde poner `mpv.exe`.
- **Cómo:** Windows 11, Qt 6.12.0 MSVC; `cargo build --release` sin avisos, `cargo test --release` en verde; `MUSICPLAYER_SILENT=1 target\release\musicplayer.exe --probe play dQw4w9WgXcQ` (sin mpv al lado) y lo mismo con la app instalada.
- **Resultado:** «resuelta en 301 ms · sonando a los 425 ms» y la posición avanza; no queda ningún mpv vivo al terminar.
- **No verificado:** la reproducción con la ventana abierta (`--autoplay`), porque había instancias del propietario abiertas; el sonido real.

## 2026-11-22 · adaptación a Windows (tubería de mpv, «job», sin consolas, controles con HWND)

- **Cómo:** `cargo build --release` sin avisos y `cargo test` en verde en macOS (M4 Pro); `PATH=$HOME/.cargo/bin:$PATH cargo check --target x86_64-pc-windows-msvc` de `src/tuberia.rs`, `src/audio.rs` y `src/plugins/discord.rs` en un proyecto aparte con piezas de relleno (el reproductor entero no se puede, su `build.rs` necesita el Qt de Windows). En macOS, `--section albumes --index 5 --autoplay --autoplay-delay 6000 --then-next 15000` con `MUSICPLAYER_SILENT=1` y `HOME` aislado.
- **Resultado:** compila sin avisos para Windows; en macOS `estado: … sonando true | error  | … calidad Opus · 157 kbps`.
- **No verificado:** nada en Windows real: mpv por la tubería, el «job», que no se abran consolas, los controles multimedia con el HWND, `player.rs` y `signals.cpp` compilados para Windows.

## 2026-11-21 · Cola con `TrackRow`, opción `clic` y medidas comunes en la barra (en `master`)

- **Cambio:** la cola (panel y «Sonando») usa `TrackRow`; un clic elige o hace sonar según la
  opción `clic` (doble clic por defecto) y la fila elegida se marca en vidrio claro; la que suena,
  con el título en acento y ▸ sobre la miniatura. Barra: radios de la skin en Clásica y Compacta,
  carátula según `esquinas` (Islas sigue redonda), errores en `Theme.error`
  ([ADR-23](../../decisions/ADR-23-sistema-de-diseno-medidas-y-piezas-comunes.md)).
- **Cómo:** 29 capturas con `--shot` (release, `HOME` de pruebas, `MUSICPLAYER_SILENT=1`, macOS Retina 1440×900, sin sesión), revisadas a ojo, sin errores de QML en la salida: `--play dQw4w9WgXcQ --panel --tab cola`, `--now`, barra Clásica.
- **Resultado:** `estado: … | sonando true | error  |`; la que suena, marcada en la cola.
  Arrastre con `MUSICPLAYER_DEBUG_CLICK="1224,580,draghold,10000,1224,700"`: la fila levantada
  lleva borde y vidrio claro y las de en medio se apartan, como antes.
- **No verificado:** soltar el arrastre (la captura es a mitad del gesto); el clic con el ratón de
  verdad; el sonido real.

## 2026-11-21 · Radio sin fin (en `master`)

- **Cambio:** `Player.extend_radio` y `RADIO_MARGIN`: la radio de una canción guarda su
  continuación (`ytm::queue_page`) y, con 5 canciones o menos por delante, pide las siguientes
  (`ytm::queue_more`) y las añade sin repetir. Arnés: `--play-index N`.
- **Verificado:** `--probe radio 3qmkPx8R--Y 3`: cuatro páginas de 50 y 49 pistas, todas nuevas.
  En la app, `--play 3qmkPx8R--Y --play-index 46`: «radio: +29 canciones (cola de 79)» (las otras
  20 ya estaban) y siguió sonando.
- **No verificado:** escuchar hasta el final de verdad (varias tandas seguidas); con sesión; Linux.

## 2026-11-18 · Ecualizador y amplificador de volumen (rama `feature/artista-y-ecualizador`)

- **Cambio:** filtros de mpv (`audio::effects_chain`) con diez bandas, amplificador hasta +12 dB y
  limitador; opciones `ecualizador`, `ecualizadorBandas` y `amplificador`; `Player.applyEffects`;
  interfaz en Opciones › Plugins.
- **Verificado:** tres pruebas de la cadena de filtros; mpv 0.42 acepta la cadena (sin errores);
  con `--autoplay`, `get_property af` por el socket de mpv devuelve la cadena guardada y
  `sonando true`; captura de Opciones › Plugins con el preajuste Graves y +4 dB. Memoria de mpv
  igual con y sin efectos (232 / 231 MB) y ~1 % de un núcleo más.
- **No verificado:** cómo suena (mpv iba sin salida de audio); el corte al mover un deslizador
  mientras suena; Linux.

## 2026-11-17 · Colas con límite, mensajes de mpv sin árbol JSON (rama `perf/letra`)

- **Cambio:** `album_queue` guarda las últimas 24 colas y no descarga dos veces la misma a la vez;
  los mensajes de mpv se leen con `Message` (nombres prestados de la línea) y una línea que se
  reutiliza; las ediciones de la cola no la copian (`mem::take`); `new_request` reúne el comienzo
  de cada petición; fuera el alias `Mpv::load_stream`.
- **Verificado:** prueba nueva de `Message` (posición, aviso con escapes, fin de pista, respuesta
  sin evento); `--play` y un álbum de Lomos con audio local: `sonando true`.
- **No verificado:** con el audio real de YouTube; reordenar, quitar y barajar la cola a la vista.

## 2026-11-16 · Progreso en píxeles enteros y la letra una vez (rama `perf/letra`)

- **Cambio:** `Slider` (y con él la barra de posición), la línea de la barra Compacta y la del
  mini reproductor se dibujan en píxeles enteros. `Player` pide la letra de una canción pulsada al
  llegar su cola (`defer_lyrics`), no dos veces. Depuración: `MUSICPLAYER_DEBUG_AUDIO`.
- **Verificado:** con el panel en la pestaña Cola, 2,9 s → 0,3 s de CPU en 25 s; `--play` de una
  canción (letra de 46 líneas, sin la búsqueda fallida a LRCLIB de antes) y `--autoplay` de un
  álbum en Lomos con audio local: `sonando true`, sin `error`. Con YouTube real, el álbum pide
  sesión (como antes de los cambios).
- **No verificado:** el arranque con audio de YouTube; la barra Compacta y el mini a la vista.

## 2026-11-16 · La zona central de la barra Clásica ya no se mueve con el título

- **Cambio:** la columna de botones y posición se centra con un margen fijo a los dos lados
  (`side`, a partir de los 300 px máximos de lo que suena), no anclada al ancho del título. Rama
  `fix/clics-y-barra`.
- **Verificado:** capturas de la barra Clásica con «Nada sonando» y con «Cosas del amor»: el botón
  de reproducir y la posición en el mismo sitio.
- **No verificado:** con un título larguísimo y la ventana al ancho mínimo (1120 px); Linux.

## 2026-11-16 · Quitar «Me gusta» desde la barra

- **Cambio:** el corazón alterna: lo da en la cuenta y, pulsado otra vez, lo quita
  (`like/removelike`); no acepta otro clic mientras va la petición.
- **Verificado:** sin sesión, un clic de verdad en el corazón: stderr `me gusta … (true): Hace
  falta iniciar sesión…` y el corazón vuelve a vacío. `cargo test` en verde.
- **No verificado:** con sesión (no se usan las cookies del propietario en pruebas): dar, quitar y
  que la sección «Me gusta» se actualice.

## 2026-11-16 · `kill` a la app ya no deja mpv huérfano

Con SIGTERM la app moría sin destruir el `Player` y su mpv seguía vivo con padre 1 (~20 MB cada
uno; 15 tras 15 mediciones del runbook de rendimiento). `src/signals.cpp` (self-pipe y
`QSocketNotifier`) convierte SIGTERM, SIGINT y SIGHUP en `QCoreApplication::quit()`.
Verificado en macOS (M4 Pro), release, `HOME` temporal y `MUSICPLAYER_SILENT=1`: arrancar, esperar
10 s, `kill -TERM`/`-INT`/`-HUP` y a los 2 s `pgrep -f "musicplayer-mpv-$APP.sock"` vacío, la app
fuera y código de salida 0, en las tres. También con `--autoplay` en marcha (pista cargada):
mpv cerrado tras el `kill`. **No verificado:** con audio sonando de verdad ni con el yt-dlp
residente vivo (YouTube respondía «Sign in to confirm you're not a bot», también a `yt-dlp`
directo, así que `--autoplay` acabó en `sonando false`); Linux.

## 2026-11-16 · Estilos Clásica y Compacta de la barra

- **Cambio:** opción `barra` (Islas, Clásica, Compacta) en Opciones › Apariencia; `PlayerBar.qml`
  reorganizado en piezas comunes y un `Loader` por estilo.
- **Verificado:** captura de cada estilo con una canción cargada y su letra (`HOME` de pruebas,
  release) y de la fila nueva en Opciones; sin errores de QML en la terminal.
- **No verificado:** arrastrar la línea de posición de Compacta y sus flechas; el audio (YouTube
  pidió sesión).

## 2026-11-16 · Barra en tres islas, «Me gusta» y Aleatorio

- **Cambio:** `PlayerBar.qml` en tres islas con un solo desenfoque; corazón de «Me gusta» y botón
  Aleatorio (`Player.shuffleQueue`, baraja lo que queda detrás de la que suena).
- **Verificado:** capturas sin nada sonando y con «Creep» cargada (cola 49, letra 39). Memoria en
  Explorar, tres ejecuciones cada una (M4 Pro, release, `HOME` de pruebas): 212–219 MB antes,
  217–221 MB después; la diferencia (~3 MB) está dentro del ruido. Con un desenfoque por isla
  salían 215–228 MB y se descartó.
- **No verificado:** el audio (YouTube respondió `LOGIN_REQUIRED` sin sesión, no se insistió); el
  «Me gusta» de verdad y barajar con una cola sonando.

## 2026-11-15 · Señal `saltada` y clic en toda la barra

`Player.next` emite `saltada` (lo usa la mascota); el fin natural de una pista usa `advance`, que no
la emite. Pulsar cualquier zona libre de la barra abre «Sonando» (antes solo la carátula y el
título). Verificado con `MUSICPLAYER_DEBUG_CLICK` y `--shot`: clic en zona libre → «Sonando»;
clic en reproducir y en la barra de progreso → no se abre y la posición salta; «Siguiente» → pasa
de pista sin abrirla. No sonó nada (YouTube bloqueaba sin sesión): no verificado con audio real.

## Hasta el 2026-11-15

Las verificaciones de antes de la estructura por áreas no se apuntaron por área: lo que quedó
escrito está en el [changelog técnico](../CHANGELOG-TECNICO.md) y en la historia de git.
