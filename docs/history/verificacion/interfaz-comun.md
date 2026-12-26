# Historial de verificación · Piezas comunes de la interfaz

Cómo se verificó esta área, fecha a fecha. Es un registro: las cifras y lo que «no se verificó»
son de cuando se escribieron. El estado actual está en su [ficha](../../areas/interfaz-comun.md#estado-actual).

Lo nuevo va arriba: añade una sección `## AAAA-MM-DD · qué se verificó` encima de las anteriores.

## 2026-12-26 · rótulos, barra de recorrido y rueda que acelera (rama `feature/letra-viva`)

- Los botones de icono no decían qué hacían: `Rotulo` enseña el `label` que ya tenían para la accesibilidad.
- `WheelScroll`: girando deprisa, cada muesca baja hasta cinco veces más; despacio, los 120 px de siempre.
- Los atajos no se pueden probar con la ventana invisible de las capturas (Qt pide que tenga el foco): se probaron con `QT_QPA_PLATFORM=offscreen`.
- **No se verificó:** el rótulo en el mini reproductor (no lo lleva) ni en Windows y Linux.

## 2026-12-26 · la rueda en el menú y en las hojas (rama `feature/letra-viva`)

- `ContextMenu` y `Hoja` llevan `WheelScroll`: el menú de la que suena no cabe en 960×600 y con tres muescas bajaba unos 70 px.
- **No se verificó:** con una rueda de verdad.

## 2026-12-26 · hojas y foco (rama `feature/letra-viva`)

- `Hoja`, `ChoiceRow` y `CercoFoco`: diez tabulaciones en la hoja de etiquetas no salen de ella; en Opciones, el foco entra.
- `TextField` enseña su texto de ayuda también con el foco, mientras está vacío.

## 2026-12-23 · Piezas comunes de «Vuelo» (ADR-33)

- **Cambio:** `CartaViva`, `Camara`, `Onda`/`Rebote`, `Resalte`, `TextoVivo`, `Cifras`, `CaratulaGiro` y `Vinilo`;
  `Cover` con `corners`, `zoom` y el hueco del color de la carátula; indicador elástico en `Tabs`.
- **Cómo:** `cargo build --release` sin avisos, `cargo test` (109/109), `python3 scripts/docs.py check`
  y capturas `--shot` revisadas a ojo, con `HOME` aislado, `MUSICPLAYER_SILENT=1`, sin sesión y el
  ratón simulado (`MUSICPLAYER_DEBUG_CLICK`).
- **Sin verificar:** la fluidez con un ratón de verdad (las capturas son fotogramas sueltos); Linux y Windows;
  una pantalla sin Retina.

## 2026-12-04 · Medidas de la elegida en las rejillas

- **Cambio:** `qml/Theme.qml` gana `ringGap`, `chosenScale`, `chosenTileScale`, `litScale`,
  `selectReach(side, scale)` y `litReach(side)`; `qml/SongTile.qml` y `qml/MuroView.qml` los usan
  para el aro, el prisma, la escala y los huecos.
- **Cómo:** las capturas del Muro (4, 6 y 8 columnas) y de una playlist anotadas en
  [vistas](vistas.md) y [detalle](detalle.md).
- **No verificado:** Linux y Windows.

## 2026-12-04 · Micro-transición en `FocusedCaption`, fundido de aro/halo en `SongTile` y `WheelScroll`

- **Cambio:** micro-transición vertical de `6 px` + opacidad (`Theme.animPress`) al cambiar el
  título en `FocusedCaption.qml` (omitida en `Theme.reducedMotion`); fundido suave de `opacity` en
  el aro de selección y en el halo `RectangularShadow` de `SongTile.qml`; curva
  `Theme.easeOutCurve` en `WheelScroll.qml`.
- **Cómo:** `cargo build --release`, `python3 scripts/docs.py check` y capturas `--shot` en release
  de Inicio (`FocusedCaption`) y del artista `YOASOBI` con `--detail-at 260` (cuadrícula `SongTile`).
- **Resultado:** rótulo inferior y cuadrícula de fichas limpios y sin errores de QML.
- **No verificado:** transición de `FocusedCaption` y `WheelScroll` interactivo en vivo; Linux y
  Windows.

## 2026-12-04 · Decorados por zonas (rama `t3/decorados-por-zona`)

- **Cambio:** `FocusRing` (M1), `Tabs` (M2), `SongTile` (M3, M7), `ToastStack` (M5, M10, sello de guardar), `PillButton` (M8), `Slider` (M11) y `TrackRow` (M7) con detalles prismáticos; `SearchField` (M9) en ventana.
- **Cómo y resultado:** capturas `--shot` en release con `HOME` temporal; detalle en el
  [historial de personalizacion](personalizacion.md) y [ADR-29](../../decisions/ADR-29-decorados-en-carpeta.md).
- **No verificado:** Linux, Windows, con sesión y los gestos temporales (ver personalizacion).

## 2026-12-04 · Decorados y detalles prismáticos (rama `t3/decorados-ralsei-prisma`)

- **Cambio:** propiedad `prism` de `Slider`; ver [ADR-29](../../decisions/ADR-29-decorados-en-carpeta.md) y
  [personalizacion](../../areas/personalizacion.md). Archivos: `qml/Slider.qml`.
- **Cómo:** `cargo build --release` sin avisos, `cargo test --release` y `python3 scripts/docs.py
  check`; capturas `--shot` en release con `HOME` temporal, `MUSICPLAYER_SILENT=1` y un decorado de
  prueba (`mezcla: luz`, paleta `prisma`): `--autoplay` con el progreso de la barra Islas en degradado (la Clásica, que usa `Slider`, no se capturó).
- **Resultado:** el decorado funde sin rectángulo negro ni comerse el sombrero petróleo, no tapa
  avisos ni controles y desaparece con «Ninguno»; sin errores de QML en la terminal.
- **No verificado:** Linux, Windows, ventanas pequeñas, con sesión, la app empaquetada.

## 2026-12-04 · Coreografía fluida, indicador deslizante en `Tabs` y `ToastStack`

- **Cambio:** respuesta táctil en `pressed` (`Theme.pressScale`, `Theme.animPress`,
  `Theme.easeOutCurve`) en `IconButton`, `PillButton`, `TabButton` y `SongTile`; transición de
  color en `PillButton`, `IconButton` y `TrackRow`; indicador deslizante único en `Tabs`
  (`externalIndicator` en `TabButton`, sin salto en el primer layout); escala 1,25 del tirador de
  `Slider` al pasar el ratón o arrastrar (protegiendo `onPositionChanged` con `if (pressed)`);
  cifras tabulares `tnum` en `TrackRow`; fundido de brillo unificado en `SongTile`; nueva pieza
  común `ToastStack.qml` (hasta 3 avisos en vidrio denso con base opaca, actualización por `id`,
  pausa en hover, arrastre hacia abajo y 0 temporizadores en vacío) ([ADR-26](../../decisions/ADR-26-movimiento-interaccion-y-microinteracciones.md)).
- **Cómo:** `cargo build --release` sin errores, `TMPDIR=/tmp cargo test` (47/47 en verde),
  `python3 scripts/docs.py check` en verde, y capturas `--shot` en release (`HOME` temporal,
  `MUSICPLAYER_SILENT=1`, macOS Retina 1440×900, sin sesión) de Inicio, Opciones › Apariencia
  (Normal y Compacta), Detalle, «Sonando» con panel de letra/cola, menú contextual, `ToastStack`
  activo y Cubeta en modo movimiento reducido, todas sin errores ni avisos de QML.
- **Resultado:** indicador deslizante de `Tabs` correcto en navegación superior, categorías y
  segmentos de Opciones y pestañas de «Sonando»; `ToastStack` visible y legible sobre la esquina
  inferior derecha sin solapar `FocusedCaption` ni transparentar texto de detrás.
- **No verificado:** tacto de `pressed` y arrastre para descartar en `ToastStack` con ratón real;
  apilado simultáneo de 3 avisos; pausa en hover del temporizador de `ToastStack`; Linux y Windows.

## 2026-11-21 · `SongTile` y `WheelScroll` (en `master`)

- **Cambio:** `SongTile`, la ficha de canción de la cuadrícula del detalle, y `WheelScroll`, que
  baja 120 px por muesca de rueda (Qt movía muy poco las listas con un ratón de PC). Va en el
  detalle, el Muro, Explorar, Opciones, la cola y la temporal; Lomos y Cubeta tienen la suya.
- **Cómo:** release; rueda simulada (`MUSICPLAYER_DEBUG_CLICK` con `wheel`, muescas de 120 sin
  `pixelDelta`): 3 muescas bajan el detalle de un artista 360 px y 40 llegan al final.
- **No verificado:** una rueda de verdad en Linux o Windows; el trackpad (no debería cambiar: con
  `pixelDelta` se deja a la vista).

## 2026-11-21 · Piezas comunes nuevas, regla de dos y esquinas con sombreador (en `master`)

- **Cambio:** `Tabs`, `TabButton`, `FocusRing`, `TrackRow`, `SectionLabel`, `FocusedCaption` y
  `EmptyState` ([ADR-23](../../decisions/ADR-23-sistema-de-diseno-medidas-y-piezas-comunes.md));
  `TabStrip` desaparece (lo sustituye `Tabs`). Foco de `IconButton`, `PillButton` y `Slider` con
  `FocusRing` (antes, borde interior blanco o de acento). `Cover` redondea con un sombreador
  (`shaders/caratula.frag`) en vez de una `Shape`.
- **Cómo:** 29 capturas con `--shot` (release, `HOME` de pruebas, `MUSICPLAYER_SILENT=1`, macOS Retina 1440×900, sin sesión), revisadas a ojo, sin errores de QML en la salida. Memoria: Inicio en Muro a los 30 s, `footprint … phys_footprint`, alternando
  `esquinas` redondeadas y cuadradas en el mismo `HOME`.
- **Resultado:** pestañas de navegación en blanco (navegación, panel, «Sonando», categorías de
  Opciones) y segmentos en vidrio claro (Opciones); filas de detalle, cola y temporal iguales; la
  que suena con título en acento y ▸. Carátulas redondeadas, artistas en círculo y miniaturas de
  vídeo recortadas sin deformar; repintadas tras ocultar y restaurar la ventana (`--minimize
  --hide --restore`). Memoria con `Shape`: 218–243 MB frente a 197–223 MB cuadradas (cuatro de
  cada); con el sombreador: 216–219 MB frente a 205–208 MB (tres de cada).
- **No verificado:** el foco del teclado en las capturas (la ventana de prueba no queda activa);
  Linux; pantalla sin Retina.

## 2026-11-17 · TabStrip, vidrio a media resolución y Cover.picture (rama `perf/letra`)

- **Cambio:** `TabStrip`, las pestañas del panel y de «Sonando» en un solo componente (con agarre
  exclusivo también en el panel, que no lo tenía); `Glass` y la barra copian el fondo a media
  resolución; `Cover.picture` para el reflejo de Lomos.
- **Verificado:** Opciones abierta: 253–256 MB → 231–239 MB; capturas de la barra, Opciones y
  las pestañas, sin diferencias a la vista en el desenfoque.
- **No verificado:** las pestañas con el teclado; el desenfoque con una skin clara.

## 2026-11-16 · `Slider.drawn` y el recorte del vidrio (rama `perf/letra`)

- **Cambio:** `Slider` dibuja el relleno y el tirador en píxeles enteros (`drawn`); `Glass`
  incluye `x` e `y` de su `backdrop` en las dependencias del recorte (el de «Sonando» sube con
  ella).
- **Verificado:** capturas de la barra de reproducción y del volumen; medida en
  [reproduccion](reproduccion.md).
- **No verificado:** arrastrar el deslizador a la vista.

## 2026-11-16 · `Cover` con `placeholder` y `ready`

- **Cambio:** `placeholder: false` quita el fondo neutro mientras carga, para que se vea la
  carátula pequeña de debajo; `ready` dice si ya está cargada y a la vista. Los usa «Sonando».
- **Verificado:** capturas de «Sonando» con la carátula redonda y nítida.
- **No verificado:** el momento de la carga (las capturas llegan con la grande ya puesta).

## 2026-11-16 · `Cover` redondeada sin el borde repetido

- **Cambio:** `fillTransform` escala la textura de `ShapePath.fillItem` para cubrir la carátula y
  la centra; antes ocupaba su tamaño en píxeles físicos (272 px de 311 en el panel) y el último
  píxel se repetía por la derecha y por abajo.
- **Verificado:** capturas con ventana (Retina) del panel lateral y de «Sonando»: la carátula
  coincide con la de Lomos, esquinas incluidas.
- **No verificado:** pantalla con densidad 1 (CachyOS); la captura sin ventana no pinta la forma.

## 2026-11-16 · `Cover` con radio, `Slider` con paso, `Glass` sin máscara de sobra

- **Cambio:** `Cover.radius` (forma rellena con la imagen), `Slider.stepSize`, y `Glass` solo
  reserva la máscara del desenfoque si desenfoca.
- **Verificado:** capturas de la barra (carátula en círculo) y del panel.
- **No verificado:** la carátula redonda tras ocultar la ventana (mini reproductor) y volver.

## Hasta el 2026-11-15

Las verificaciones de antes de la estructura por áreas no se apuntaron por área: lo que quedó
escrito está en el [changelog técnico](../CHANGELOG-TECNICO.md) y en la historia de git.
