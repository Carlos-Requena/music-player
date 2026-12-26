# Historial de verificación · Mascotas

Cómo se verificó esta área, fecha a fecha. Es un registro: las cifras y lo que «no se verificó»
son de cuando se escribieron. El estado actual está en su [ficha](../../areas/mascotas.md#estado-actual).

Lo nuevo va arriba: añade una sección `## AAAA-MM-DD · qué se verificó` encima de las anteriores.

## 2026-12-26 · el globo del DJ (rama `feature/letra-viva`)

- Con una mascota de prueba: a la izquierda de la cápsula en 1440×900, encima en 1120×720, en «Sonando», con Asomada y sobre la barra de islas; en español, inglés y japonés.
- **No se verificó:** con el mini ni con la mascota del propietario, que no tiene la pose `dj` y usará `nueva`.

## 2026-12-23 · Junto a la cápsula y siguiendo al ratón (ADR-33)

- **Cambio:** `factor`, `mira` y `salta` en `Mascot`; sitio nuevo en `mascotLoader`.
- **Cómo:** `cargo build --release` sin avisos, `cargo test` (109/109), `python3 scripts/docs.py check`
  y capturas `--shot` revisadas a ojo, con `HOME` aislado, `MUSICPLAYER_SILENT=1`, sin sesión y el
  ratón simulado (`MUSICPLAYER_DEBUG_CLICK`).
- **Sin verificar:** otra mascota que no sea Ralsei; agacharse con la cápsula y un ratón de verdad.

## 2026-12-04 · La mascota se agacha para no tapar el contenido

- **Cambio:** pedido por el propietario («Ralsei puede ponerse en medio a la hora de ver datos»).
  La mascota, de pie sobre la barra (hasta 180 px de alto), tapaba la esquina inferior izquierda
  de todas las secciones (en Historia, la hora y las carátulas de las sesiones) y se quedaba sus
  clics. Opción `mascotaContenido` (Se aparta por defecto, Asomada, De pie): se agacha tras la
  barra al entrar el ratón en su sitio, con el clic solo en la cabeza que asoma; `mascotLayer`
  recorta por el borde de la barra.
- **Cómo:** `cargo build --release` sin avisos, `cargo test`, `docs.py check`; `HOME` temporal con
  una copia de la carpeta de Ralsei y `MUSICPLAYER_SILENT=1`. Capturas `--demo-historia --section
  historial`: de pie (tapa la hora 08:10 y las carátulas), con el ratón encima
  (`MUSICPLAYER_DEBUG_CLICK="70,690,wheel,3000,0"`: agachada, la sesión se lee entera), con
  `--set mascotaContenido asomada` (agachada sin ratón) y Opciones › Apariencia (entera en su
  esquina; fila nueva bien colocada).
- **No verificado:** pinchar la cabeza agachada con un ratón real, la animación en movimiento,
  «Sonando», Linux y Windows.

## 2026-12-04 · Compresión táctil desde la base y aterrizaje suavizado en `Mascot.qml`

- **Cambio:** compresión táctil desde la base (`origin.y: image.height`, `yScale: 0.94`) al
  mantener pulsada la mascota y aterrizaje suave del saltito con `Theme.easeOutCurve`, omitidos en
  `Theme.reducedMotion` ([ADR-26](../../decisions/ADR-26-movimiento-interaccion-y-microinteracciones.md)).
- **Cómo:** `cargo build --release` sin errores y `python3 scripts/docs.py check` en verde.
- **No verificado:** visualmente con una mascota instalada (el `HOME` aislado de pruebas no tiene
  carpeta de mascotas); pinchazo real con ratón; Linux y Windows.

## 2026-11-17 · Poses cargadas en segundo plano (rama `perf/letra`)

- **Cambio:** cada pose se carga con `asynchronous` y la anterior se ve hasta que llega
  (`retainWhileLoading`).
- **Verificado:** compila y carga sin errores de QML.
- **No verificado:** con una mascota de verdad (el `HOME` de pruebas no tiene ninguna).

## 2026-11-16 · La mascota y el «Me gusta» quitado desde la barra

- **Cambio:** si se quita el «Me gusta» desde la barra, pincharla otra vez con la misma canción lo
  vuelve a dar (`likedId` se borra con `gustado` falso).
- **Verificado:** solo que carga sin errores de QML.
- **No verificado:** con sesión y música sonando.

## 2026-11-16 · Imagen de la mascota en Opciones

- **Cambio:** cada mascota sale en Opciones con su pose `reposo` (área
  [personalizacion](../../areas/personalizacion.md)).
- **Verificado:** captura de Apariencia con Ralsei y Ralsei chibi.

## 2026-11-15 · Expresiones de Ralsei, reacciones y «Me gusta» al pincharla

Rama `feature/mascotas`. Ralsei gana ocho poses (recortadas de una hoja de expresiones con el
quitado de fondo de Vision, conservando los trazos sueltos como «?» o el resoplido) y las
reacciones `clic`, `megusta`, `fallo`, `enfado`, `saltada` y `playlist`; en Opciones se pasa a la
esquina inferior izquierda del panel. Antes la pose `clic` era un estado más (`poked`) por debajo de
`error` y `cargando`, y la mascota dejaba pasar los clics a lo de debajo.

Verificado con `HOME` de pruebas, `MUSICPLAYER_SILENT=1`, offscreen y `MUSICPLAYER_DEBUG_CLICK`:

- Pincharla sin música → vergüenza; cinco pinchazos en 1,2 s → enojo.
- `--autoplay` y clic en «Siguiente» → desilusión, sin abrir «Sonando».
- `--settings --settings-cat apariencia` → en la esquina inferior izquierda del panel, y fuera de
  la barra.
- `cargo build --release` sin avisos, `cargo test` en verde.

**No verificado:** YouTube pedía «Sign in to confirm you're not a bot» sin sesión (también con
`yt-dlp` directo), así que nada llegó a sonar: ni el «Me gusta» real ni la secuencia vergüenza →
alegría con música; tampoco la reacción a guardar en una playlist (necesita sesión), ni Linux.

## Hasta el 2026-11-15

Las verificaciones de antes de la estructura por áreas no se apuntaron por área: lo que quedó
escrito está en el [changelog técnico](../CHANGELOG-TECNICO.md) y en la historia de git.
