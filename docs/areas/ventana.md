---
area: ventana
titulo: Ventana y navegación
resumen: Arranque, ventana principal con escenario, navegación superior, panel de letra y cola, pantalla «Sonando», mini reproductor, búsqueda y menú de clic derecho.
archivos: [src/main.rs, src/window.cpp, src/animada.rs, qml/Main.qml, qml/TopNav.qml, qml/SearchField.qml, qml/NowPlayingPanel.qml, qml/NowPlayingView.qml, qml/MotionCover.qml, qml/MiniPlayer.qml, qml/ContextMenu.qml, qml/Viaje.qml, qml/Paleta.qml, qml/Bandeja.qml, src/barra_tareas.rs]
opciones: [panel, sonando, sonandoTitulo, caratulaCalidad, caratulaAnimada, zenRespiracion, zenRitmo, cerrar, avisoCancion, listasUsadas]
adr: [ADR-10, ADR-21, ADR-23, ADR-26, ADR-29, ADR-33, ADR-35, ADR-37, ADR-38, ADR-41, ADR-51]
---

# Ventana y navegación

El armazón: lo que aloja las secciones, el panel lateral y las pantallas que se abren encima.
También el arranque del proceso y los argumentos de depuración (`--probe`, `--shot`…).

## Qué hace

- **Navegación superior** en píldoras (`TopNav`, con `Tabs`: la sección elegida en blanco) y
  **búsqueda** (`SearchField`). Los botones sueltos de arriba (Opciones y cuenta) y el contenido de
  cada sección empiezan en el mismo margen (`Theme.margin`).
- **La carátula viaja** (`Viaje`, [ADR-33](../decisions/ADR-33-interfaz-vuelo.md)): de donde se pulsa a la cápsula, de la cápsula a «Sonando», de
  una vista al detalle, y vuelve. Persigue a su destino en cada fotograma. Quien la suelta llama
  antes a `Main.despega`; sin eso, el cambio es un fundido. Con la cápsula, elegir una canción **no**
  abre «Sonando».
- **Búsqueda en paleta** (`Paleta`, con ⌘F o el campo de arriba): encuentra al instante lo que ya está
  cargado y, 0,55 s después de parar de escribir, pide lo de YouTube Music. La última fila lleva a
  la pantalla de resultados. Con `reproductor` en «Barra», el campo de siempre.
- **El contenido pasa por debajo de la cápsula**: el Muro, Explorar, el detalle e Historia llegan al
  borde de la ventana y dejan ese alto como margen (`bottomInset`).
- **Resultados de búsqueda con cabecera** («Resultados de «…»», `searchHeading`): es la única
  sección que la lleva, porque ninguna pestaña de la navegación está elegida
  ([ADR-23](../decisions/ADR-23-sistema-de-diseno-medidas-y-piezas-comunes.md)).
- **Aviso de sección vacía** (`EmptyState`): sin sesión, Me gusta, Historial y la biblioteca piden
  iniciar sesión con un botón «Iniciar sesión» que abre Opciones › Cuenta.
- **Velo del detalle** en `Main.qml`, sobre toda la ventana (también tras la navegación, que va
  encima): sin el corte recto que dejaba una franja más clara bajo ella.
- **Panel de letra y cola** a la derecha (por defecto) o a la izquierda (opción `panel`), o
  cerrado; con el panel a la izquierda todo el escenario se desplaza con `stageX`. **Arranca
  oculto**, por petición del propietario (`lyricsOn`), y se abre con su botón de la barra
  (`--panel` lo abre al arrancar, para capturas). El panel, el escenario y la navegación se mueven juntos (`panelShown`, `Theme.easeSheetCurve`); tapados por «Sonando», no se recolocan hasta
  cerrarla. En ventanas de menos de 1280 px, el botón de la letra abre «Sonando» con ella (`alternaLetra`) y el panel se oculta para que quepa
  la navegación.
- **«Sonando»** (`NowPlayingView`): sube desde la barra al pulsar en ella (fuera de los
  controles); carátula grande sobre el fondo ambiente de sus colores, letra y cola. Dos
  disposiciones a elegir en Opciones › Pantallas (opción `sonando`), por petición del propietario:
  - **Grande** (por defecto): la carátula sola, sin título (ya está en la barra), todo lo grande
    que deje el alto; a su derecha, letra y cola estrechas (380–460 px) y a la misma altura. El
    conjunto va centrado, con el mismo margen a los dos lados.
  - **Clásica**: la carátula con su título y artista debajo, con el borde derecho algo pasado el
    centro, y letra y cola anchas, del borde de arriba a la barra.

  **Título bajo la carátula** (opción `sonandoTitulo`, Opciones › Pantallas), por petición del
  propietario: Automático (por defecto: solo en la Clásica), Siempre o Nunca. En la Grande con
  título, la carátula se encoge lo que ocupa el título (`titleSpace`) para que todo quepa sobre la
  barra. Sin etiqueta de número de escucha («Primera escucha» / «N.ª escucha») bajo la carátula ni
  bajo el título, por petición del propietario.

  Con la cápsula ([ADR-33](../decisions/ADR-33-interfaz-vuelo.md)) o el fondo «Fluido» ([personalizacion](personalizacion.md)), la letra y la cola
  van sin recuadro. Con la cápsula, además, «Sonando» aparece en su sitio (no sube desde abajo) con la
  carátula volando hasta ella; la carátula se da la vuelta al cambiar de canción (`thumbVista`) y se
  inclina bajo el ratón, y la letra se aleja un poco hacia la derecha («Profundidad»). Arrastrar hacia
  abajo la sigue cerrando.

  **Pulsar la carátula la hace «latir»** (elegido por el propietario entre Latido, Vibración y
  Onda): se encoge, rebota y vuelve (`beatScale`, ~450 ms) y el fondo da un pulso de luz del color
  de la carátula (`beatGlow`, apagado con `OutCubic`; omitido en `Theme.reducedMotion`). Ya no
  cierra «Sonando»: se cierra con la flecha, con Esc o arrastrando hacia abajo desde la cabecera
  o la carátula (gesto 1:1 interrumpible `DismissDrag` que decide por distancia > 25 % o velocidad
  sin interferir con `QueueList` ni `LyricsView`; subida en `Theme.animSheet` y bajada en 340 ms
  con `Theme.easeSheetCurve`). El
  **clic derecho** también la hace latir y abre el menú de la canción que suena
  (`Main.openPlayingMenu`: la pista de la cola con su `queueIndex`), con «Ir al álbum», «Ver
  artista» y «Relacionado»; elegir una de ellas baja «Sonando» y abre el detalle.

  **Modo Zen** (botón «Zen» arriba a la derecha), por petición del propietario: **quita todo menos
  la carátula**. Se apagan con `zenShown` la barra de reproducción y la mascota (`Main.zenChrome`),
  la flecha de cerrar, «Sonando», el título, la letra y la cola; la carátula crece (`zenArt`) y va
  al centro de la ventana entera sobre el fondo ambiente. **Sin decorado** (ni el margen libre, ni
  la escucha tranquila, ni el revelado al arrastrar). **Respira acorde a la música**, leve y
  ambiental por defecto: un ciclo orgánico (dos senos, `breath`) mueve la escala de la carátula y el
  halo (`RectangularShadow`, que no existe con el fondo «Plano»). Su amplitud y su ritmo los marca
  el nivel del audio (`Player.nivel`, suavizado en `energy`, con un leve `pulse` en los golpes):
  mpv lo mide con un filtro fijo al final de `af` (`@nivel`, `audio::with_meter`), sin cambiar `af`
  en caliente, y solo lo manda por el socket mientras Zen respira (`Player.medirNivel`). Opciones
  (Opciones › Pantallas): **Respiración en Zen** (`zenRespiracion`: **Suave**, por defecto, ±1,2 %
  y de ~8 s a ~4 s por respiro; **Marcada**, ±3 % y de ~6 s a ~2 s; **No**, quieta) y **Ritmo de
  la respiración** (`zenRitmo`: **Con la música**, por defecto, o **Pausado**, ritmo fijo y lento
  sin medir el nivel). Un `Timer` a 20 Hz que solo corre con Zen a la vista, la ventana visible y
  la música sonando, y que se asienta y se para en pausa (0 % CPU); quieta con
  `Theme.reducedMotion`. **Salir**: Esc (el `Shortcut`
  de `Main.qml` sale primero de Zen y solo la segunda pulsación cierra «Sonando»), un clic fuera de
  la carátula (pulsarla sigue haciéndola «latir») o «Salir de Zen», que solo asoma al mover el
  ratón y se esconde tras `zenRevealMs` (2 s) quieto. `--zen` arranca en Zen, para capturas.

  Sin letra ni cola (botón del panel), la carátula va al centro. Se redondea con `Cover.radius`,
  sin capas, con el radio de la opción `esquinas` (`artRadius`). Se cierra con ⌄ en el mismo sitio
  que «Volver» del detalle (arriba a la izquierda, en el margen de página); sus pestañas Letra y
  Cola son `Tabs` de navegación (la elegida, en blanco).

  **Calidad de la carátula** (opción `caratulaCalidad`, Opciones › Pantallas): **Máxima** (por
  defecto, elegido por el propietario) la pide al tamaño que ocupa en pantalla en píxeles
  físicos, entre 1200 y 2400 px y en escalones de 400 (`bigPixels`); **Alta**, a 1200 px. El
  servidor de carátulas no agranda: si el original es menor (suelen ser de 1400 a 4000 px), llega
  el original. Mientras llega la grande se ve la de la barra (120 px, ya en memoria) ampliada, y
  se suelta en cuanto la grande está a la vista (`Cover.ready`). Las canciones que son vídeos
  (`i.ytimg.com`) piden su fotograma `hq720` (1280×720) en vez de la miniatura pequeña con bandas
  negras; si no lo tienen, queda la miniatura.

  **Carátula animada** (opción `caratulaAnimada`, Opciones › Pantallas; **No** por defecto), por
  petición del propietario: si el álbum de lo que suena tiene en Apple Music una carátula en vídeo
  («motion artwork», como *DELTARUNE Piano Collections*), se ve en bucle en lugar de la fija, con
  un fundido al aparecer, y se queda quieta mientras la música está en pausa
  ([ADR-21](../decisions/ADR-21-caratula-animada-de-apple-music.md)). Con la pantalla a la vista,
  `Player.buscarAnimada` la busca en un hilo (`animada.rs`):
  1. el álbum de la canción en YouTube Music (`ytm::song_links`);
  2. la canción en la API pública de iTunes (`itunes.apple.com/search`), aceptando un resultado
     con el mismo título y el mismo álbum o un artista en común (YouTube a veces da solo el
     compositor, «Toby Fox», de un álbum que Apple pone a nombre del intérprete);
  3. la página pública del álbum (`music.apple.com/us/album/<id>`), que trae la lista HLS del
     vídeo cuadrado (`motionDetailSquare`);
  4. la variante H.264 de hasta 960 px, descargada entera y recodificada una vez por `ffmpeg`
     como **bucle sin corte** en `<caché>/musicplayer/animadas/<id>-bucle.mp4` (unos 3 MB por
     álbum; se guardan 40 como mucho). Los vídeos de Apple no acaban como empiezan; el último
     segundo se funde con el primero (`loop_filter`) y la costura queda como dos fotogramas
     seguidos. Si no se puede recodificar, se guarda la copia tal cual.

  El resultado de cada canción (con álbum o «no tiene») queda en `animadas/indice.json`: a Apple se
  le pregunta una vez (un «no tiene» se vuelve a mirar a los 30 días). En `Player::load`,
  `clear_animada()` limpia el estado y sube `animada_token` **antes** de emitir `index`/`title`/
  `artist` (`NowPlayingView` agrupa las señales con `Qt.callLater` en una sola llamada a
  `buscar_animada`, que además incluye `video_id` y sube el token en cada búsqueda nueva), para que
  al cambiar de pista nunca se descarte la búsqueda recién pedida. El vídeo lo pinta
  `MotionCover.qml` (Qt Multimedia, sincronizado también en `onMediaStatusChanged`) dentro de un
  `Loader` que solo existe con «Sonando» a la vista:
  si falta Qt Multimedia, solo falla la animación. `--probe animada <título> <artista> [videoId]`
  prueba la búsqueda sin ventana.
- **Mini reproductor**: ventana pequeña siempre encima; la grande se oculta mientras tanto
  ([ADR-10](../decisions/ADR-10-mini-reproductor-oculta-la-ventana.md)).
- **Menú de clic derecho** (`Main.openMenu` → `ContextMenu`, con entrada `enterScale → 1` y origen
  de transformación desde `anchorPoint`) y **pila de avisos breves** (`ToastStack` en `Main.qml`,
  hasta 3 avisos): cola, «Ir al álbum»,
  «Ver artista» y «Relacionado» (de una canción; «Ver artista» también de un álbum; «Relacionado»
  abre la página de [catalogo](catalogo.md) en el detalle), lista temporal, guardar en
  playlist, categorías (páginas `page:<id>`) y portada. «Ir al álbum» y «Ver artista» bajan
  «Sonando» y abren el detalle (`Main.openRelated` → `Library.openRelated`,
  [catalogo](catalogo.md)). Los avisos de `ContextMenu` y `Library` llegan a `ToastStack` vía
  `notified`, incluyendo el resultado del «Me gusta» de la mascota (`Library.gustado`).
- **Panel lateral** (`NowPlayingPanel`): carátula (esquinas de la opción `esquinas`), pestañas
  Letra, Cola y Temporal (`Tabs` de navegación: la elegida, en blanco); la temporal usa
  `TrackRow` y, vacía, `EmptyState`; bajo la letra, el mismo pie discreto de retraso que en «Sonando» (`LyricsTiming`, que
  pone la propia `LyricsView`; ver [letra](letra.md)).
- **Barra de reproducción**: su alto (`barHeight`) sale de `Theme.barHeight`: 84 px en el estilo
  Clásica y 64 en los demás ([reproduccion](reproduccion.md)).
- **Mascota** (`mascotLoader`): sobre el borde izquierdo de la barra, dentro de `mascotLayer`, que
  la recorta por el borde superior de la barra cuando se agacha para no tapar el contenido; con las
  opciones abiertas, entera en la esquina inferior izquierda de su panel (`SettingsSheet.panel`)
  ([mascotas](mascotas.md)).
- **Decorado en los vacíos** ([ADR-29](../decisions/ADR-29-decorados-en-carpeta.md)): en el escenario, cuando la sección no tiene nada que
  enseñar (vacía, cargando al arrancar, sin sesión), el decorado elegido sale entero en la mitad
  derecha, debajo del contenido y lejos de la mascota; con `decoradoSitios: siempre`, además tenue
  detrás del Muro. En «Sonando» sin nada sonando llena el hueco de la carátula (y el recuadro de la
  cola vacía). El mini reproductor pinta su progreso con el prisma si está activado.
- **Cerrar con música no la para** ([ADR-35](../decisions/ADR-35-cerrar-sin-parar-y-recordar-la-sesion.md)):
  la ventana se oculta y aparece el icono de la bandeja (`Bandeja.qml`) con lo que suena, pausa,
  siguiente, anterior, silenciar, temporizador, «Abrir la ventana» y «Salir». Al volver (el menú, un clic
  en el icono fuera del Mac, el Dock o lanzar la app otra vez) el icono se va. Sin música, cerrar sale.
  Opción `cerrar`: seguir sonando (por defecto) o salir.
- **Aviso del sistema al cambiar de canción** (opción `avisoCancion`, desactivada por defecto): con la ventana
  cerrada, una notificación con título y artista, desde el icono de la bandeja.
- **Enlaces de YouTube Music**: `⌘V`/`Ctrl+V` fuera de un campo de texto, o pegarlo en la paleta, abre la
  canción, el álbum, la playlist o el artista (`Main.abreEnlace`); «Copiar enlace» está en el menú de clic
  derecho ([catalogo](catalogo.md)).
- **El clic derecho, con los botones arriba** (lo eligió el propietario): una fila de iconos con lo que más se usa (`boton`), cuyo nombre
  sale en el título al pasar por ellos, y debajo tres o cuatro líneas. Lo demás va tras una puerta (`puerta`): «Guardar en…» (lista
  temporal, etiquetas, Inicio y tus playlists), «Ir a…» (álbum, artista, «Relacionado» y tu historia), «Cambiar…» en una playlist
  tuya y «Sonido» en la que suena. **Una función nueva va detrás de una puerta**, no a la vista. Las páginas se apilan (`pages`):
  «Volver» y `Esc` cierran la última. Con el teclado, `← →` por los iconos y `↑ ↓` entre ellos y las líneas.
- **El menú de clic derecho sirve también de menú de botón** (`kind: "orden"` y `kind: "temporizador"`),
  con `haciaArriba` para los que salen de la cápsula.

- **Con el teclado:** el tabulador llega a todo también en macOS (`setTabFocusBehavior` en `src/window.cpp`), y `Mayús+F10` o la
  tecla Menú abren el menú de lo elegido, que se recorre con `↑ ↓`.
- **Clic derecho en un artista:** verlo, «Mezclar con…» y tu historia con él.

- **Botones en la barra de tareas de Windows** (`src/barra_tareas.rs`): al pasar por el icono, anterior, reproducir o pausar, siguiente y «Me
  gusta», con los trazos de `Theme`, pintados al tamaño de cada pantalla y en claro u oscuro según la barra. Con la ventana en la bandeja no
  hay icono, y al volver se ponen otra vez. Si algo falla, no hay botones y nada más. Cómo probarlos:
  [probar-windows](../runbooks/probar-windows.md).

## Reglas y decisiones

- **El nivel del audio lo pide solo `Main`** (`midiendo`): lo usan Zen y la silueta de Horizonte, y
  mpv lo manda mientras lo quiera alguno.

- **Ventana de vidrio con la navegación superior**, preferencia del propietario
  ([AGENTES §11](../AGENTES.md#11-cómo-trabajar-con-el-propietario)).
- **Ocultar libera la memoria gráfica; minimizar no** (en macOS Qt conserva los búferes):
  `window.cpp` libera el grafo de escena de las ventanas ocultas.
- **Al volver de oculta**, `Theme.renderEpoch` sube para recrear los iconos
  ([TRAMPAS](../TRAMPAS.md#qt-quick-y-qml)).
- **Proxy:** Qt ignora el proxy de macOS; `window.cpp` respeta `HTTPS_PROXY`/`HTTP_PROXY`.
- **Carátula grande en «Sonando»**: medido el 2026-11-16, pedirla a 2000–2400 px tarda 0,6–1,5 s
  la primera vez (el servidor la redimensiona) frente a ~0,2 s a 1200 px, y pesa de 2 a 4 veces
  más; por eso la vista previa de 120 px y la opción Alta.
- **El menú se recoloca cada vez que cambia su alto** (`anchorPoint`): las entradas se crean
  después de abrirlo y, colocado con el alto anterior, se salía por abajo de la ventana.
- **Una lista larga en el menú** (playlists donde guardar) va en una subpágina, no en el menú
  principal.
- **Precarga al detenerse** (`hint`, `unhint`, `prefetchTimer`): el foco del teclado o el puntero
  (`SectionView.hinted`) sobre un elemento lo precargan a los 250 ms; si el puntero sale antes, no
  se pide nada ([resolucion](resolucion.md)).
- **El fondo de imagen de una skin** se decodifica al tamaño de la ventana en escalones de 256 px:
  redimensionarla no lo vuelve a decodificar a cada píxel.
- **Bucle de la carátula animada fundido al guardarlo:** el vídeo de *DELTARUNE Piano
  Collections, Vol. 1* acaba con un fotograma muy distinto del primero (SSIM 0,91, frente a 0,99
  entre dos seguidos) y se veía un corte en seco. Recodificarlo una vez (~2 s, libx264, o
  VideoToolbox si no está) cuesta menos que fundirlo en QML con dos reproductores.
- **Carátula animada sin capa con máscara:** las esquinas las redondea un sombreador
  (`shaders/redondeo.frag`) sobre la textura del vídeo a 960 px como mucho; con `layer` y
  `MultiEffect` costaba ~20 MB y ~5 % de CPU más. Desactivada por defecto por su coste en CPU
  (ver «Medidas»).
- **Lo que tapa «Sonando» no se pinta:** con la pantalla arriba del todo
  (`NowPlayingView.covering`), el escenario, el panel lateral (con su letra) y el detalle se ocultan;
  al bajar, la sección recupera el foco del teclado. Los vidrios que desenfocan el escenario
  (Opciones, el menú) lo siguen capturando oculto.
- **El vidrio de la barra, en «Sonando», desenfoca solo su fondo** (`NowPlayingView.backdrop`,
  el ambiente), no la letra ni la carátula: si no, cada paso del barrido de la letra obligaba a
  rehacer el desenfoque de la barra. En el escenario principal ocurre igual: `stageBackdrop` aísla
  `Ambient` y la imagen de skin para que el flujo continuo del Río Cromático (ni ninguna vista
  animada) no obligue a recalcular el desenfoque de `PlayerBar`.
- **Retroceso de profundidad y navegación direccional**: al abrir `DetailView`, `stageContent`
  retrocede (`scale: 0,985`, atenuación suave) hasta que `detailView.shown >= 0,999`, momento en
  que la vista trasera se oculta; cambiar de sección desliza `SectionView` y `historiaLoader`
  (`±Theme.shiftS`) en la dirección de `TopNav`; en `NowPlayingView`, alternar entre Letra y Cola
  transiciona en opacidad y `Translate x` (`tabProgress`).
- **⌘Q y «Salir» cierran las ventanas antes de salir** y, si una se niega, Qt no sale: `window.cpp` pone
  `saliendo` en la ventana al llegar `QEvent::Quit`, y `onClosing` lo respeta.
- **Bandeja en un archivo aparte y cargada al cerrar**: trae `Qt.labs.platform`, que carga QtWidgets. Si
  falta el módulo o el escritorio no tiene bandeja, cerrar sale de la app.

## Cómo funciona

- `main.rs` arranca Qt, o atiende `--probe …` (sin ventana) y `--login …` (la ventana de inicio
  de sesión de macOS, sin Qt).
- `Main.qml` lee sus argumentos de depuración (`args`) para capturas y pruebas: la lista completa
  está en [verificar-interfaz](../runbooks/verificar-interfaz.md#argumentos-de-mainqml).
- `MUSICPLAYER_DEBUG_CLICK` envía clics de ratón de verdad a la ventana.
- `MUSICPLAYER_DEBUG_AUDIO=archivo` hace sonar un archivo local en lugar de cada pista (`Player`):
  con `--play ID`, la misma canción, su cola y su letra aunque YouTube no deje reproducir
  ([medir-rendimiento](../runbooks/medir-rendimiento.md#siempre-la-misma-canción-aunque-youtube-no-deje-reproducir)).

## Medidas

| Situación | Medida | Fecha y máquina |
|---|---|---|
| Inicio, Álbumes y Explorar quietos, con la cápsula | 222 / 220 / 210 MB y 0,06–0,07 s de CPU en 20 s (versión anterior, misma prueba: 222 / 220 / 200 MB) | 2026-12-23, M4 Pro, release |
| «Sonando» con letra, con la cápsula | 426 MB; 4,0 s de CPU en 20 s (versión anterior: 424 MB; 3,2 s) | 2026-12-23, M4 Pro, release |
| Inicio quieto, con las 19 funciones de esta tanda y sin ellas (dos pasadas alternas) | 221 / 214 MB de media; 0,04 s de CPU en 12 s las dos | 2026-12-26, M4 Pro, release |
| Lo mismo, sonando | 328 / 318 MB de media; 0,21 s de CPU en 12 s las dos | 2026-12-26, M4 Pro, release |
| Ventana lista | ~0,75 s | 2026-11-13, M4 Pro, release |
| Ocultar para el mini reproductor | 213 → 148 MB | 2026-11-13, M4 Pro, release |
| «Sonando» abierta, Grande con cola (1440×900, Retina) | 252–264 MB, igual que la Clásica con dos capas (254–273 MB; ruido ±10 MB) | 2026-11-16, M4 Pro, release |
| «Sonando» Grande sin cola (1440×900, Retina) con la carátula animada de *DELTARUNE Piano Collections, Vol. 1* (960 px, 30 fps) frente a la opción en No | 311–326 MB y ~17–20 % de CPU frente a 311 MB y ~1,5 % (25 s acumulados) | 2026-11-20, M4 Pro, release |
| «Sonando» sin cola (1440×900, Retina), carátula Máxima (1600 px) frente a Alta (1200 px) | 248–249 MB frente a 243–247 MB (~+4 MB; canciones distintas en cada pasada) | 2026-11-16, M4 Pro, release |
| Inicio sonando, app empaquetada: 1.1.0 / 1.2.0 (tres pasadas alternas) | 367 / 377 MB de media | 2026-12-24, M4 Pro, `--distribuible` |
| Cerrada, en la bandeja y sonando | 197 MB (353 con la ventana abierta en Álbumes) y ~1 % de CPU (0,2 s en 20 s) | 2026-12-24, M4 Pro, release |

## Archivos

| Archivo | Contenido |
|---|---|
| `src/main.rs` | Arranque de Qt, `--probe` y `--login` |
| `src/window.cpp` | C++: liberar gráficos de ventanas ocultas, red y proxy, HWND de la ventana principal |
| `qml/Main.qml` | Ventana: escenario, navegación, panel, barra, opciones, argumentos de depuración |
| `qml/TopNav.qml` | Pestañas de la navegación |
| `qml/SearchField.qml` | Campo de búsqueda |
| `qml/NowPlayingPanel.qml` | Panel lateral: carátula, letra, cola, lista temporal |
| `qml/NowPlayingView.qml` | Pantalla «Sonando» |
| `qml/MotionCover.qml` | Vídeo de la carátula animada, con esquinas redondeadas |
| `src/animada.rs` | Busca la carátula animada en Apple Music y la guarda en caché |
| `qml/MiniPlayer.qml` | Mini reproductor |
| `qml/ContextMenu.qml` | Menú de clic derecho |
| `qml/Viaje.qml` | La carátula que vuela de un sitio a otro |
| `qml/Paleta.qml` | Buscador en paleta |
| `qml/Bandeja.qml` | Icono y menú de la bandeja del sistema |

### Dónde está cada cosa

| Concepto | Símbolo |
|---|---|
| Sondas sin ventana | [`probe`](../../src/main.rs) |
| Liberar gráficos al ocultar | [`musicplayer_tune_windows`](../../src/window.cpp) |
| Proxy y red | [`musicplayer_configure_network`](../../src/window.cpp) |
| Manejador nativo de la ventana principal (controles multimedia de Windows) | [`musicplayer_main_window`](../../src/window.cpp) |
| Abrir el menú | [`openMenu`](../../qml/Main.qml) |
| Argumentos de depuración | [`arg`](../../qml/Main.qml) |
| Título bajo la carátula | [`showTitle`](../../qml/NowPlayingView.qml), [`titleSpace`](../../qml/NowPlayingView.qml) |
| Calidad de la carátula de «Sonando» | [`bigPixels`](../../qml/NowPlayingView.qml), [`bigThumb`](../../qml/NowPlayingView.qml) |
| Mini y vuelta | [`showMini`](../../qml/Main.qml), [`restoreFromMini`](../../qml/Main.qml) |
| Entradas del menú | [`entries`](../../qml/ContextMenu.qml), [`run`](../../qml/ContextMenu.qml) |
| Ir al álbum o al artista | [`openRelated`](../../qml/Main.qml) |
| Carátula animada: búsqueda y caché | [`find`](../../src/animada.rs), [`buscar_animada`](../../src/player.rs) |
| «Latido» de la carátula | [`beat`](../../qml/NowPlayingView.qml), [`beatScale`](../../qml/NowPlayingView.qml) |
| Menú de la canción que suena | [`openPlayingMenu`](../../qml/Main.qml) |
| Carátula animada: cuándo se pide y se muestra | [`wantsAnimated`](../../qml/NowPlayingView.qml), [`textureSide`](../../qml/MotionCover.qml) |
| Vuelo de la carátula | [`volar`](../../qml/Viaje.qml), [`despega`](../../qml/Main.qml), [`vuelaAlDetalle`](../../qml/Main.qml) |
| Aviso sobre la cápsula o en la pila | [`avisa`](../../qml/Main.qml) |
| Paleta: lo cargado y lo de la red | [`locales`](../../qml/Paleta.qml), [`remotos`](../../qml/Paleta.qml) |
| «Sonando» en su sitio y volteo | [`enSitio`](../../qml/NowPlayingView.qml), [`thumbVista`](../../qml/NowPlayingView.qml) |
| Cerrar sin parar y volver | [`onClosing`](../../qml/Main.qml), [`despierta`](../../qml/Main.qml) |
| Salir de verdad; una sola app abierta | [`musicplayer_watch_quit`](../../src/window.cpp), [`musicplayer_single_instance`](../../src/window.cpp) |
| Abrir y copiar enlaces | [`abreEnlace`](../../qml/Main.qml), [`copia`](../../qml/Main.qml) |

## Dependencias

- **[mias](mias.md)** (`HojaEtiquetas`, `HojaReglas`, `Reglas`): las hojas y las listas con reglas.
- **[descargas](descargas.md)** (`Descargas`, `DescargasBar`): la sección, el menú y el vuelo a su pestaña.
- **[vistas](vistas.md)** (`SectionView`): las secciones.
- **[detalle](detalle.md)** (`DetailView`, `InspectView`): lo que se abre encima.
- **[reproduccion](reproduccion.md)** (`Player`, `PlayerBar`, `QueueList`): la barra, la cola y lo
  que suena.
- **[letra](letra.md)** (`LyricsView`, `LyricsTiming`): la pestaña Letra.
- **[catalogo](catalogo.md)** (`Catalog`, `Library`, `CategoryBar`): secciones, búsqueda y
  categorías.
- **[personalizacion](personalizacion.md)** (`AppSettings`, `SettingsSheet`, `Ambient`,
  `TintProbe`): opciones, modo ambiente y color de lo que suena (`playingProbe`).
- **[mascotas](mascotas.md)** (`Mascot`): la mascota, su aviso al navegar (`browsed`) y su sitio
  en la barra o en Opciones.
- **[resolucion](resolucion.md)** (`resolver`, `stream`, `daemon` en `--probe`): las sondas sin
  ventana.
- **[historia](historia.md)** (`historia::sonda`, `historia::activar_demo`, `HistoriaView`, `TuAnoView`, `Historia`): `--probe historia`, `--demo-historia`, sección Historia, «Tu año» e indicador de incógnito en `TopNav`.
- **[sesion](sesion.md)** (`Account`, `login_window`): la cuenta y la ventana de macOS.
- **[plugins](plugins.md)** (`Plugins`): arranque de los plugins.
- **[interfaz-comun](interfaz-comun.md)** (`WheelScroll`, botones, `Tabs`): la rueda del panel de la temporal y los controles de la ventana.
- **La usan:** ninguna (es la raíz).
## Estado actual

- **Última verificación:** 2026-12-26, abrir y cerrar la letra dentro y fuera de «Sonando», fotograma a fotograma, en Inicio, Playlists, Álbumes y una playlist de 280 canciones; antes, 2026-12-26, «Guardar en…» con 24 playlists, la letra en una ventana de 1120×720 y «Sonando» sin letra; antes, 2026-12-26, el clic derecho con los botones arriba en siete sitios, con teclado y ratón; antes, 2026-12-26, menú de artista, menú con el teclado y tabulador en macOS; antes, 2026-12-25, «Sonando» se queda en «Letra» al cambiar de canción y late con la cuenta atrás de la letra ([letra](letra.md)); el 2026-12-24, cerrar sonando y volver, salir sin música, con la opción «Salir» y con SIGTERM con la ventana abierta y cerrada, instancia única, y pegar y copiar enlaces ([historial](../history/verificacion/ventana.md)).
- **Pruebas:** `mod tests` de `src/animada.rs` (incluye `url_local_valida_en_unix_y_windows`); capturas con `--shot` ([verificar-interfaz](../runbooks/verificar-interfaz.md)).
- **Sin verificar:** los botones de la barra de tareas en un Windows de verdad (solo compila `src/barra_tareas.rs`, suelto; ni la app entera ni verlos); el aviso del sistema al cambiar de canción; el aspecto del icono de la bandeja y su menú, volver con un clic en el Dock y ⌘Q con el teclado; la bandeja en Windows, KDE y GNOME; carátula animada ejecutada en una máquina real de Windows tras el arreglo (`file:///` + `ffmpeg.exe` empaquetado); Wayland en CachyOS (panel, desenfoque, mini siempre encima); la carátula
  `hq720` de una canción que es vídeo dentro de la app (solo con `curl`); la vista previa de 120 px
  mientras carga (en las capturas la grande ya estaba); que el teclado vuelva a la sección al
  cerrar «Sonando»; la carátula animada en Linux y en la app empaquetada, sin Qt Multimedia
  instalado, y con la disposición Clásica; la respiración de Zen en movimiento (una captura es un
  fotograma), «Salir de Zen» al mover el ratón de verdad y Esc en Zen con el teclado de verdad.
- **Historial:** [docs/history/verificacion/ventana.md](../history/verificacion/ventana.md).

## Pendiente

- Minimizar en macOS (liberar memoria gráfica al minimizar): pospuesto más allá de `v1.0.0` por
  decisión del propietario.
