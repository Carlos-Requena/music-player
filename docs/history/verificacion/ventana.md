# Historial de verificación · Ventana y navegación

Cómo se verificó esta área, fecha a fecha. Es un registro: las cifras y lo que «no se verificó»
son de cuando se escribieron. El estado actual está en su [ficha](../../areas/ventana.md#estado-actual).

Lo nuevo va arriba: añade una sección `## AAAA-MM-DD · qué se verificó` encima de las anteriores.

## 2026-12-26 · abrir y cerrar la letra, sin tirones (rama `feature/letra-viva`)

- «Al abrir la letra y cerrarla tanto en sonando se laguea» (el propietario). No faltaban fotogramas (8 ms, gráfica 1–4 ms): era el movimiento. En «Sonando», con `easeInOutCurve`, la carátula avanzaba 14 px en 130 ms y luego 130 px en 60 ms. Fuera, el contenido saltaba en un fotograma mientras el panel tardaba 160 ms y la navegación 320.
- Ahora: `easeSheetCurve` en «Sonando» y un solo avance (`panelShown`) para panel, escenario y navegación. La letra y la cola asoman cuando la carátula ya ha dejado sitio (`sideOpacity`).
- El primer fotograma tardaba 15–20 ms: se creaba la letra y, en «Sonando», se recolocaba la sección tapada. La sección espera (`panelPuesto`) y la letra se queda creada mientras «Sonando» siga abierta, o 20 s en el panel (`reciente`).
- Trabajo por fotograma al recolocar (M4 Pro, release, 1440×900): 0–7 ms, con picos de 10 en Álbumes. Memoria en «Sonando»: 402–410 MB, igual que antes (399–410).
- Crear la letra de antemano se probó y se quitó: 5–14 MB aunque no se abriera.
- **No se verificó:** a ojo, en la pantalla del propietario; Windows y Linux.

## 2026-12-26 · «Guardar en…» a su medida (rama `feature/letra-viva`)

- Con 24 playlists el menú tapaba la ventana de arriba abajo. Ahora enseña unas ocho filas, con su carátula, y delante las últimas usadas (`listasUsadas`).
- A 1120×720, el botón de la letra se encendía sin abrir nada: ahora abre «Sonando».
- Sin letra, «Sonando» Grande no enseña la pestaña suelta «Cola». La búsqueda rápida solo llama «tu biblioteca» a lo tuyo, y «Ver todos» no queda cortado.
- **Sigue igual, sin arreglar:** en la Clásica, las pestañas tapan el botón de ajustes y pisan «Zen».

## 2026-12-26 · el clic derecho, con los botones arriba (rama `feature/letra-viva`)

- **Motivo:** «siento que el click derecho ha escalado demasiado» (el propietario). Con sesión daba 17 entradas en la que suena
  (793 px de alto: no cabía en la ventana mínima), 16 en una de la cola, 15 en una canción, 12 en una playlist suya y 10 en un
  álbum. De tres propuestas probó «Lo de siempre y Más» y se quedó con **«Botones arriba»**: cuatro o cinco iconos y tres o cuatro líneas.
- **Se quitaron** «Reproducir» en la que suena y «Vaciar la cola» (sigue sobre la cola).
- **Capturas** a 1120×720 con un servidor de pruebas y sesión inventada: canción de Inicio (también sin sesión), la que suena, una de la
  cola, álbum, playlist propia, canción de una playlist propia y lista con reglas; y las páginas «Guardar en…», «Ir a…», «Cambiar…» y
  «Sonido», abiertas con las flechas. Con el ratón: el nombre del icono en el título, un clic en un icono y otro en una línea de una
  página, encima de la cápsula, sin que la atraviesen. Inglés y japonés, sin cortes.
- **Comparado por programa** con el menú de antes y el de la versión publicada, en diecisiete sitios, con y sin sesión: solo faltaba «Copiar
  enlace» en un artista (se perdió al añadir «Mezclar con…»), ya devuelto, además de lo quitado a propósito.
- **De paso:** «Reproducir» relleno en las listas con reglas, y los puntos de `iconMore`, más gordos.
- **No se verificó:** con la cuenta del propietario, con ventana de verdad (capturas sin ella), Windows ni Linux.

## 2026-12-26 · las 19 funciones juntas (rama `feature/letra-viva`)

- **Compilación y pruebas:** `cargo build --release` sin avisos, `cargo test` en verde y `docs.py check` limpio con todo dentro.
- **YouTube real, sin sesión:** «Never Gonna Give You Up» a 1,25×, con volumen igualado y fundido de 6 s: arranca en 351 ms, la cola
  sigue con 49 parecidas, se guarda en `oidas/` y el panel del sonido lo cuenta bien (Opus 119 kbps, −1 dB, tres cambios).
- **Medida, alternando la versión de antes y la de ahora, dos veces** (1440×900 Retina, servidor de pruebas, M4 Pro): Inicio 217 y
  210 MB antes, 226 y 216 ahora, con 0,04 s de CPU en 12 s las dos; sonando, 316 y 319 MB antes, 324 y 331 ahora, con 0,20–0,22 s.
- **Fundido:** pausar antes, pausar en medio, saltar con el segundo motor abierto y saltar en medio; en los cuatro queda un solo
  motor, con su volumen.
- **No se verificó:** con sesión, de oído, Windows ni Linux.

## 2026-12-26 · botones de la barra de tareas de Windows (rama `feature/letra-viva`)

- `cargo check` y `cargo clippy` para `x86_64-pc-windows-msvc`, sin avisos, en un crate suelto que incluye
  `src/barra_tareas.rs`. Los trazos (iguales a los de `Theme.qml`), su dibujo a varios tamaños y el estado de cada botón, con
  pruebas de Rust.
- **No se verificó:** nada en Windows, ni que la app entera compile allí.

## 2026-12-26 · menú de artista y teclado (rama `feature/letra-viva`)

- Clic derecho en un artista de la búsqueda y en su página; `Mayús+F10` en el detalle y en Playlists, con flechas e `Intro`.
- **No se verificó:** la tecla Menú, Windows ni Linux.

## 2026-12-25 · la letra de «Sonando» entre canciones (rama `feature/letra-viva`)

- **Cambio:** `hasLyrics` de `NowPlayingView.qml` espera 3 s antes de dar una letra por perdida: al cambiar
  de canción ya no pasa a «Cola» y vuelve a «Letra». El resto, en el [historial de letra](letra.md).
- **Cambio:** `countBeat`: latido leve de la carátula con cada punto de la cuenta atrás de la letra.
- **Cómo:** `--now --panel` y clic en «siguiente» con `MUSICPLAYER_DEBUG_CLICK`; captura con «Letra» elegida.

## 2026-12-24 · cerrar sin parar, bandeja, instancia única y enlaces

- **Cómo:** `--play ID --cerrar 3000 --despierta 2000` (se oculta con `bandeja true`, vuelve y sigue
  `sonando true`); `--cerrar` sin música y con `cerrar: salir` (la app sale sola); `kill` con la ventana
  abierta y cerrada (sale, sin mpv vivo); dos veces la app sin argumentos (la segunda sale con 0).
- **Enlaces:** `--enlace` con una canción (`youtu.be`), un álbum (`/browse/MPREb_…`) y una playlist
  reales; copiar con el clic derecho y pegar con teclas simuladas, con `QT_QPA_PLATFORM=offscreen` para no
  tocar el portapapeles del equipo.
- **Medidas:** abierta 350–356 MB, igual que la 1.1.0 (351–354, tres pasadas alternas); cerrada, 197.
- **No verificado:** el icono y su menú a la vista, el Dock, ⌘Q con teclado, Linux y Windows.

## 2026-12-23 · Vuelos, paleta y «Sonando» en su sitio (ADR-33)

- **Cambio:** `Viaje`, `Paleta`, `Main.despega`/`avisa`, `NowPlayingView` con `enSitio` y `thumbVista`, y
  los clics simulados por `qt_handleMouseEvent` (`src/window.cpp`).
- **Cómo:** `cargo build --release` sin avisos, `cargo test` (109/109), `python3 scripts/docs.py check`
  y capturas `--shot` revisadas a ojo, con `HOME` aislado, `MUSICPLAYER_SILENT=1`, sin sesión y el
  ratón simulado (`MUSICPLAYER_DEBUG_CLICK`).
- **Sin verificar:** la fluidez de los vuelos con un ratón de verdad; arrastrar «Sonando» hacia abajo con la
  cápsula; Zen, el mini y la carátula animada con ella; ventana a 1120×720; Linux y Windows.

## 2026-12-04 · Hito 1: carátula animada en Windows y acciones del menú contextual

- **Cambio:** `animada::file_url` genera URLs `file:///` válidas en Windows y codifica `%`, espacios, `#` y `?` (usada también en `src/settings.rs` para carpetas de skins/mascotas/decorados); `src/animada.rs` borra el destino previo antes de `fs::rename`; `scripts/crear-instalador-windows.ps1` incluye `ffmpeg.exe`, `ffprobe.exe` y garantiza `plugins\multimedia` por defecto. `ContextMenu.qml` añade «Me gusta» / «Quitar «Me gusta»» y «Guardar álbum en biblioteca» / «Quitar de tu biblioteca».
- **Cómo:** `cargo build --release` sin avisos, `TMPDIR=/tmp cargo test` en verde (incluye `url_local_valida_en_unix_y_windows`) y captura `--shot` del menú contextual en entorno aislado.
- **Sin verificar:** ejecución real en Windows de la carátula animada y acciones de biblioteca con sesión real.

## 2026-12-04 · Arreglo de carátula animada al pasar de canción

- **Fallo:** al avanzar a la siguiente canción con «Sonando» abierta, la carátula animada no
  arrancaba hasta bajar y volver a abrir la vista grande. En `Player::load`, `clear_animada()`
  incrementaba `animada_token` después de emitir `set_title`/`set_artist`, descartando la búsqueda
  recién pedida desde QML.
- **Cambio:** `src/player.rs` llama a `clear_animada()` antes de `set_index`/`set_title`/
  `set_artist`, incluye `video_id` en `animada_pedida` e incrementa `animada_token` en cada nueva
  petición de `buscar_animada()`; `qml/NowPlayingView.qml` agrupa los cambios seguidos de `load()`
  con `Qt.callLater` (`requestAnimated`, escuchando también `onIndexChanged`); `qml/MotionCover.qml`
  sincroniza reproducción/pausa (`sync()`) en `Component.onCompleted`, `onRunChanged`,
  `onSourceChanged` y `onMediaStatusChanged` (`LoadedMedia`/`BufferedMedia`).
- **Cómo:** `cargo build --release` (0 avisos), `TMPDIR=/tmp cargo test` (88/88 en verde),
  `python3 scripts/docs.py check` y prueba con `--section inicio --autoplay --autoplay-delay 3500
  --then-next 6000 --now --set caratulaAnimada si --delay 14000` (`HOME` temporal,
  `MUSICPLAYER_SILENT=1`).
- **Resultado:** ambos arranques en 56 ms y 18 ms, la siguiente pista (`Last Christmas`) termina con
  `sonando true` y sin `error` ni avisos de QML.
- **No verificado:** transición real en vídeo entre dos pistas con carátula animada de Apple Music
  en caché (p. ej. *DELTARUNE Piano Collections*) en pantalla, pausa/reanudación sobre vídeo real,
  Linux, Windows y app empaquetada.

## 2026-12-04 · Respiración de Zen acorde a la música, leve y configurable

- **Cambio:** `src/audio.rs`: medidor de nivel fijo al final de `af` (`@nivel`, `with_meter`,
  `level_from_db`), `Mpv::watch_level` (observa `af-metadata/nivel` solo cuando se pide) y
  `Event::Level`. `src/player.rs`: propiedad `nivel` e invocable `medir_nivel`; el medidor se pone
  aunque no haya ecualizador. `qml/NowPlayingView.qml`: la respiración toma amplitud y ritmo del
  nivel suavizado (`energy`, `pulse`) y las opciones `zenRespiracion` (Suave por defecto, Marcada,
  No) y `zenRitmo` (Con la música por defecto, Pausado); `qml/SettingsSheet.qml`: sus filas;
  `qml/Main.qml`: `nivel` y `zen` en la línea `estado:`.
- **Cómo:** antes, mpv 0.42 a mano con un WAV sintético y la cadena ecualizador + medidor (23
  medidas en 2 s). En release con `HOME` temporal y `MUSICPLAYER_SILENT=1`: `--section inicio
  --autoplay --autoplay-delay 4000 --zen` (también con `--panel`, con el ecualizador encendido en
  `settings.json` y con `zenRitmo: pausado`); captura de Opciones › Apariencia con `--settings-at
  1350`; CPU acumulada de la app durante 30 s con «Sonando» abierta, con y sin Zen.
- **Resultado:** `sonando true`, sin `error`, `nivel 0.43` y `zen respira`; con ecualizador,
  `nivel 0.46`; en Pausado, `nivel 0.00` (no se mide) y `zen respira`. Con el panel lateral abierto,
  en Zen solo queda la carátula. CPU de la app: 0,8 % en «Sonando» y 1,5 % con Zen respirando
  (M4 Pro). Las dos filas nuevas se ven en Opciones.
- **No verificado:** el movimiento a ojo con música real (las capturas son fotogramas), la CPU del
  propio mpv con el medidor, Linux y Windows, y la app empaquetada.

## 2026-12-04 · Modo Zen: solo la carátula, que respira

- **Cambio:** `qml/NowPlayingView.qml`: en Zen se apagan la flecha, «Sonando», el título, la letra
  y la cola; la carátula pasa a `zenArt` y se centra en la ventana entera; sin decorado (`marginArt`,
  escucha tranquila, revelado al arrastrar y el de arranque); respiración (`breath`, `breathScale`,
  `Timer` a 20 Hz solo con Zen, ventana visible y música sonando) en la carátula y el halo; «Salir de
  Zen» asoma al mover el ratón y se esconde a los 2 s; un clic fuera de la carátula sale de Zen.
  `bigPixels` usa el mayor de los dos lados para no pedir otra carátula al entrar. `qml/Main.qml`:
  barra y mascota con `zenChrome`, Esc sale antes de Zen y `--zen`. `qml/Theme.qml`: la zona
  «sonando» ya no menciona Zen.
- **Cómo:** capturas `--shot` en release (`HOME` temporal, `MUSICPLAYER_SILENT=1`) con `--section
  inicio --autoplay --autoplay-delay 4000 --zen`, y la misma con un clic simulado en (60, 450) a los
  13 s.
- **Resultado:** `sonando true` sin `error`; en Zen solo queda la carátula centrada con su halo
  sobre el ambiente (sin barra, mascota, decorado ni botones); tras el clic fuera vuelve «Sonando»
  normal con barra, «Zen» y la flecha. Sin errores de QML.
- **No verificado:** la respiración en movimiento y su CPU medida, «Salir de Zen» al mover el
  ratón de verdad, Esc con el teclado de verdad, el fondo «Plano», la disposición Clásica, Linux y
  Windows.

## 2026-12-04 · Retirada de la etiqueta de número de escucha en «Sonando»

- **Cambio:** eliminados en `qml/NowPlayingView.qml` los dos bloques visuales de `trackHistory`
  («Primera escucha» / «N.ª escucha · …») bajo el título y bajo la carátula, así como la propiedad
  `trackHistory`, `refreshTrackHistory()` y las llamadas a `Historia.lookupTrack(...)`, por
  petición del propietario. El backend (`Historia.lookupTrack` / `trackInfoJson`) se mantiene
  intacto.
- **Cómo:** `cargo build --release` sin avisos, `TMPDIR=/tmp cargo test --release` (en verde),
  `python3 scripts/docs.py index` y `python3 scripts/docs.py check` limpios, y capturas `--shot` en
  release (`HOME` temporal, `MUSICPLAYER_SILENT=1`) de «Sonando» con `--now --play dQw4w9WgXcQ
  --play-title "Never Gonna Give You Up" --panel` en disposiciones Grande y Clásica (además de sin
  panel).
- **Resultado:** cero errores de QML, `sonando true` sin `error` (`letra 47`, `cola 50`), sin
  etiqueta de escucha ni hueco extraño bajo la carátula ni bajo el título/artista.
- **No verificado:** Linux, Windows, Wayland, sonido real, con sesión real, con historial previo en
  `Historia` y app empaquetada.

## 2026-12-04 · Aislamiento `stageBackdrop`, profundidad en detalle, navegación direccional y Letra↔Cola

- **Cambio:** separación de `stageBackdrop` (`Ambient` + imagen de skin) para aislar el desenfoque
  de `PlayerBar` del flujo continuo del Río Cromático; retroceso de profundidad (`stageContent`,
  `scale: 0,985` + atenuación) mientras `detailView.shown < 0,999`; dirección de cambio de sección
  (`sectionDir`, deslizamiento en `SectionView` y `historiaLoader`); paso de `playingProbe.tint` a
  `PlayerBar`; y transición suave Letra↔Cola (`tabProgress`) en `NowPlayingView`.
- **Cómo:** `cargo build --release`, `TMPDIR=/tmp cargo test --release`, `python3 scripts/docs.py
  check`, capturas `--shot` en release (Inicio reproduciendo, Explorar, Historia, Artista y
  Opciones) y medición de CPU en Historia con flujo continuo (confirmando ~5 % con `stageBackdrop`
  aislado y ~0,2 % en Inicio).
- **Resultado:** vidrio de `PlayerBar` intacto en todas las pantallas y cero errores de QML.
- **No verificado:** transición visual en vídeo al abrir/cerrar detalle, cambiar de pestaña en
  `TopNav` o alternar Letra↔Cola en `NowPlayingView`; Linux y Windows.

## 2026-12-04 · Decorados por zonas (rama `t3/decorados-por-zona`)

- **Cambio:** Telón de arranque y vacíos por zonas (S1, S19, S30), búsqueda vacía (S12/S26), «Sonando» (S2, S3, S4, S20, S21, S22, cola corta S13), menú de guardar en playlist (S25, M4), Inspeccionar (S5, S6), mini (S14) y filo de la búsqueda (M9).
- **Cómo y resultado:** capturas `--shot` en release con `HOME` temporal; detalle en el
  [historial de personalizacion](personalizacion.md) y [ADR-29](../../decisions/ADR-29-decorados-en-carpeta.md).
- **No verificado:** Linux, Windows, con sesión y los gestos temporales (ver personalizacion).

## 2026-12-04 · Decorados y detalles prismáticos (rama `t3/decorados-ralsei-prisma`)

- **Cambio:** decorado en el escenario vacío (`Main.qml`), en «Sonando» sin música (`NowPlayingView.qml`) y prisma del progreso del mini reproductor; ver [ADR-29](../../decisions/ADR-29-decorados-en-carpeta.md) y
  [personalizacion](../../areas/personalizacion.md). Archivos: `qml/Main.qml`, `qml/NowPlayingView.qml` y `qml/MiniPlayer.qml`.
- **Cómo:** `cargo build --release` sin avisos, `cargo test --release` y `python3 scripts/docs.py
  check`; capturas `--shot` en release con `HOME` temporal, `MUSICPLAYER_SILENT=1` y un decorado de
  prueba (`mezcla: luz`, paleta `prisma`): sección vacía (`--section megusta`), «Sonando» sin música (`--now`) y panel con la letra vacía (`--panel --tab letra`).
- **Resultado:** el decorado funde sin rectángulo negro ni comerse el sombrero petróleo, no tapa
  avisos ni controles y desaparece con «Ninguno»; sin errores de QML en la terminal.
- **No verificado:** Linux, Windows, ventanas pequeñas, con sesión, la app empaquetada.

## 2026-12-04 · `ToastStack`, origen de `ContextMenu` y gesto drag-to-dismiss en «Sonando»

- **Cambio:** conexión de `ToastStack` en `Main.qml` (sustituyendo el `toastBox` de `ContextMenu`,
  que ahora emite `notified`), transición suave del velo del detalle y de `SettingsSheet`;
  `ContextMenu` con entrada `enterScale → 1` y `transformOrigin` desde `anchorPoint` (salida en
  100 ms); `NowPlayingView` con `Theme.easeSheetCurve` (`Theme.animSheet` subida / 340 ms bajada),
  `OutCubic` en el apagado de `beatGlow` y gesto `DismissDrag` 1:1 hacia abajo en cabecera y zona
  de carátula sin interferir con `QueueList` ni `LyricsView` ([ADR-26](../../decisions/ADR-26-movimiento-interaccion-y-microinteracciones.md)).
- **Cómo:** `cargo build --release`, `TMPDIR=/tmp cargo test`, `python3 scripts/docs.py check` y
  capturas `--shot` en release (`HOME` temporal, `MUSICPLAYER_SILENT=1`): `--now --play
  dQw4w9WgXcQ` (con y sin `--panel`: `sonando true`, sin `error`, `letra 47`, `cola 50`),
  `--section inicio --autoplay --temporal` (menú contextual) y clic derecho + «Reproducir a
  continuación» con `MUSICPLAYER_DEBUG_CLICK` mostrando `ToastStack` en la esquina inferior derecha.
- **Resultado:** cero errores de QML, menú contextual bien anclado, «Sonando» con letra/cola y
  `ToastStack` legible sin solapar el pie de `MuroView`.
- **No verificado:** gesto interactivo `DismissDrag` arrastrando con ratón o trackpad real (ni su
  interrupción a mitad de animación); velocidad de entrada/salida en vídeo; Linux y Windows.

## 2026-11-22 · HWND de la ventana principal para los controles de Windows

- **Cómo:** `cargo build --release` sin avisos en macOS (M4 Pro); captura `--settings --settings-cat cuenta`.
- **Resultado:** la ventana se ve igual que antes en macOS.
- **No verificado:** `musicplayer_main_window` en Windows y la ventana en Windows (vidrio, DPI, rueda).

## 2026-11-21 · Interfaz unificada: margen común, cabecera de búsqueda, velo y aviso vacío (en `master`)

- **Cambio:** botones de arriba y contenido en `Theme.margin`; selector de vista oculto con un
  detalle abierto (y el botón de cuenta pasa a su sitio); cabecera «Resultados de «…»»; velo del
  detalle en `Main.qml` sobre toda la ventana; `EmptyState` con «Iniciar sesión» en las secciones
  que piden sesión; «Sonando», panel y menú con las medidas comunes y `Tabs`
  ([ADR-23](../../decisions/ADR-23-sistema-de-diseno-medidas-y-piezas-comunes.md)).
- **Cómo:** 29 capturas con `--shot` (release, `HOME` de pruebas, `MUSICPLAYER_SILENT=1`, macOS Retina 1440×900, sin sesión), revisadas a ojo, sin errores de QML en la salida: detalle de Recomendados, artista, Relacionado, «Sonando» (Grande y Clásica),
  panel con letra, cola y temporal vacía, menú contextual (`MUSICPLAYER_DEBUG_CLICK`), mini.
- **Resultado:** sin la franja clara bajo la navegación en el detalle; ⌄ de «Sonando» y ‹ del
  detalle en el mismo margen; Me gusta sin sesión con su botón. `estado:` de las pruebas con
  `--play`: `sonando true`, sin `error`.
- **No verificado:** el botón «Iniciar sesión» del aviso pulsado de verdad; Linux; Wayland.

## 2026-11-21 · «Relacionado» en el menú y «latido» de la carátula (en `master`)

- **Cambio:** entrada «Relacionado» (`Theme.iconRelated`) en `ContextMenu`; en «Sonando», pulsar
  la carátula llama a `beat` (rebote y `beatGlow`) en vez de cerrar. Arnés: `--related ID`.
- **Verificado:** capturas con clics de verdad: el menú de la primera tarjeta de Inicio con la
  entrada y su icono, y la página que abre; un clic en la carátula de «Sonando» captado a mitad
  del rebote (más grande) y «Sonando» sigue abierta 1,5 s después.
- **Clic derecho en la carátula de «Sonando»** (`Main.openPlayingMenu`): late y abre el menú de
  la canción que suena. Verificado con clics simulados: captura a mitad del latido con el menú
  («Reproducir», «Ir al álbum», «Ver artista», «Relacionado», «Añadir a la lista temporal») y,
  pulsando «Relacionado», «Sonando» baja y se abre la página. Los clics simulados fallan a veces
  (1 de 3 pasadas no llegó a abrir el menú, según lo que tarde en cargar).
- **No verificado:** el pulso de luz a ojo (la captura iba con una carátula gris); el coste de CPU
  del latido (450 ms, no continuo); Linux.

## 2026-11-20 · Bucle sin corte en la carátula animada (en `master`)

- **Cambio:** `animada::loop_filter` y `seamless`: al guardar, el último segundo del vídeo se funde
  con el primero (`xfade`) y se recodifica con libx264 (`-crf 18`); el archivo pasa a
  `<id>-bucle.mp4` y el de antes se borra.
- **Verificado:** costura medida con SSIM: el original daba 0,91 entre el último fotograma y el
  primero (0,99 entre dos seguidos); el bucle, sin pérdida, 0,992; con `-crf 18`, 0,95, igual que
  los saltos a fotograma clave de en medio (0,96). Descarga y fundido en 2,4 s; 2,8 MB. Captura de
  «Sonando» después de dar la vuelta. Test de `loop_filter`.
- **No verificado:** a ojo, en la app, el momento de la vuelta (las capturas son fotos sueltas): si
  Qt Multimedia deja un salto al reiniciar el bucle, este cambio no lo arregla; VideoToolbox como
  codificador de reserva; Linux.

## 2026-11-20 · Carátula animada de Apple Music en «Sonando» (rama `feature/caratula-animada`)

- **Cambio:** `src/animada.rs`, `Player.animada` y `Player.buscarAnimada`, `qml/MotionCover.qml`,
  `shaders/redondeo.frag`, opción `caratulaAnimada` y `--probe animada`. Dependencia nueva: Qt
  Multimedia (`qtmultimedia` / `qt6-multimedia`) y `ffmpeg`.
- **Verificado:** `--probe animada` encuentra y descarga el vídeo de *DELTARUNE Piano Collections,
  Vol. 1* (20 s, 960×960, 6,4 MB, 1,5–2,7 s la primera vez, al instante después), tanto con el
  artista de Apple como con el de YouTube Music («Toby Fox», por el álbum); dos capturas de
  «Sonando» separadas 1,5 s muestran fotogramas distintos con las esquinas redondeadas; la fila
  en Opciones › Apariencia. Medida en release (ficha, «Medidas»). Tests de `animada.rs`.
- **No verificado:** Linux; la app empaquetada (`crear-app-macos.sh`); qué pasa sin Qt
  Multimedia instalado (debería fallar solo el `Loader`); la disposición Clásica; un álbum sin
  carátula animada dentro de la app (solo con `--probe`).

## 2026-11-18 · «Ir al álbum» y «Ver artista» en el menú (rama `feature/artista-y-ecualizador`)

- **Cambio:** dos entradas nuevas en `ContextMenu` (iconos `Theme.iconAlbum` e `iconArtist`),
  `Main.openRelated`, y el menú se recoloca al cambiar su alto (`anchorPoint`).
- **Verificado:** capturas con clics de verdad (`MUSICPLAYER_DEBUG_CLICK`): el menú de una canción
  de la búsqueda cabe entero en la ventana y sus dos entradas abren el álbum y el artista.
- **No verificado:** el menú desde la cola de «Sonando»; Linux.

## 2026-11-17 · Precarga al detenerse el puntero y fondo de skin en escalones (rama `perf/letra`)

- **Cambio:** `hint` y `unhint`: el foco o el puntero precargan a los 250 ms, nada si el puntero
  sale antes. El fondo de imagen de una skin se decodifica en escalones de 256 px. Las pestañas de
  «Sonando» y del panel son `TabStrip`.
- **Verificado:** capturas del panel (pestaña Cola) y de «Sonando» sin errores de QML.
- **No verificado:** la precarga al pasar el ratón (sin audio real); una skin con fondo.

## 2026-11-16 · Lo que tapa «Sonando» no se pinta (rama `perf/letra`)

- **Cambio:** con «Sonando» arriba del todo (`NowPlayingView.covering`) se ocultan el escenario,
  el panel lateral y el detalle; al bajar, la sección recupera el foco. El vidrio de la barra
  desenfoca solo el ambiente de «Sonando» (`NowPlayingView.backdrop`, fuera de `sheet`). La letra
  de «Sonando» y la del panel van en un `Loader`. Arnés: `--play ID [--play-title texto]` y
  `MUSICPLAYER_DEBUG_AUDIO`.
- **Verificado:** «Sonando» con el panel, Equilibrado: 6,0 s → 3,1–3,5 s de CPU en 25 s
  ([letra](letra.md)); capturas de «Sonando» con la letra y de Opciones encima (el escenario
  oculto se sigue viendo desenfocado detrás, como antes).
- **No verificado:** que el teclado vuelva a la sección al cerrar «Sonando» (no hay forma de
  simular teclas en las capturas); la subida y la bajada a la vista; Linux.

## 2026-11-16 · El menú contextual no deja pasar clics ni rueda; rueda simulada

- **Cambio:** fuera del menú, un `TapHandler` con agarre exclusivo que lo cierra y un `MouseArea`
  que se queda la rueda; en el menú, lo mismo sin cerrar. `MUSICPLAYER_DEBUG_CLICK` acepta
  `x,y,wheel,ms,pasos` (`window.cpp`). Rama `fix/clics-y-barra` (el menú ya iba en «Cambios
  extras»).
- **Verificado:** con la versión de `8dd106b`, la rueda sobre el menú y fuera de él desplazaba la
  sección de debajo; ahora no. Clic izquierdo y derecho fuera del menú: lo cierran sin enfocar ni
  abrir otro menú en la tarjeta de debajo (esto ya pasaba antes en estas pruebas).
- **No verificado:** el clic que atraviesa «a veces» que vio el propietario no se reprodujo con
  clics simulados; trackpad; Linux.

## 2026-11-16 · Carátula de «Sonando» a máxima calidad y título opcional

- **Cambio:** opción `caratulaCalidad` (Máxima por defecto, Alta = 1200 px como antes), vista
  previa de 120 px mientras llega la grande, `hq720` para las canciones que son vídeos, y opción
  `sonandoTitulo` (Automático, Siempre, Nunca). Rama `feature/personalizacion-fondo-plano`.
- **Medido con `curl`:** cinco carátulas reales: originales de 1400 a 4000 px; a 1200 px ~0,2 s y
  190–370 KB; a 2400 px 0,6–1,5 s la primera vez y 300–860 KB; `hq720` de un vídeo, 1280×720 y
  ~0,2 s frente a `hqdefault` de 480×360 con bandas.
- **Verificado:** capturas de «Sonando» en Máxima y Alta (la grande se ve nítida), Grande con
  título y Clásica sin él, y Opciones › Vistas. Memoria en release (1440×900, Retina): Máxima
  248–249 MB, Alta 243–247 MB, con canciones distintas en cada pasada (YouTube cambiaba Álbumes).
- **No verificado:** que suene (YouTube pedía iniciar sesión, «LOGIN_REQUIRED», en todas las
  pruebas sin sesión; no se tocó la reproducción); `hq720` dentro de la app; la vista previa a
  mitad de carga; Linux.

## 2026-11-16 · «Sonando» en dos disposiciones (Grande y Clásica)

- **Cambio:** opción `sonando` (Opciones › Vistas). Grande, por defecto: carátula sola y más
  grande, letra y cola estrechas (380–460 px) a su altura, conjunto centrado con el mismo margen a
  los dos lados. Clásica: la de antes, con título y letra ancha. La carátula se redondea con
  `Cover.radius` en vez de una capa con máscara.
- **Verificado:** capturas en Retina (1440×900) de Grande con cola, con letra
  («Supercalifragilisticexpialidocious») y sin panel; de Clásica con letra; y de Opciones › Vistas.
  Memoria con «Sonando» abierta: 252–264 MB en la rama frente a 254–273 MB en `master` (ruido
  ±10 MB), con la app del propietario abierta a la vez.
- **No verificado:** Linux, ventanas estrechas (la letra tiene 380 px como mínimo), la transición
  al cambiar la opción con «Sonando» abierta.

## 2026-11-16 · El panel de letra y cola arranca oculto

- **Cambio:** `lyricsOn` empieza en `false` (lo pidió el propietario); el argumento de depuración
  `--no-panel` pasa a ser `--panel`, que lo abre al arrancar.
- **Verificado:** nada todavía (falta compilar y capturar con y sin `--panel`).
- **No verificado:** Linux.

## 2026-11-16 · Panel lateral y barra más baja

- **Cambio:** `barHeight` de 84 a 64; en el panel, carátula redondeada y pie fijo del retraso de la
  letra con separador.
- **Verificado:** captura con «Creep» cargada y su letra: pie «Letra en hora · − 0,0 s +» bajo la
  letra, carátula con esquinas redondas.
- **No verificado:** el panel a la izquierda; ventanas estrechas (la isla central ocupa el hueco).

## 2026-11-15 · Mascota en Opciones y aviso del «Me gusta»

`mascotLoader` sigue a `SettingsSheet.panel` con las opciones abiertas; `ContextMenu` avisa del
resultado de `Library.gustado`. Captura con `--settings --settings-cat apariencia`: la mascota en la
esquina inferior izquierda del panel y fuera de la barra. El aviso del «Me gusta» no se vio (no
llegó a sonar nada).

## Hasta el 2026-11-15

Las verificaciones de antes de la estructura por áreas no se apuntaron por área: lo que quedó
escrito está en el [changelog técnico](../CHANGELOG-TECNICO.md) y en la historia de git.
