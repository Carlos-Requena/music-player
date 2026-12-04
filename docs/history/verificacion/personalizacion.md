# Historial de verificación · Opciones, skins y aspecto

Cómo se verificó esta área, fecha a fecha. Es un registro: las cifras y lo que «no se verificó»
son de cuando se escribieron. El estado actual está en su [ficha](../../areas/personalizacion.md#estado-actual).

Lo nuevo va arriba: añade una sección `## AAAA-MM-DD · qué se verificó` encima de las anteriores.

## 2026-12-04 · Tokens `animColor`/`shiftS`/`rioContinuousFlow`, armonización por skin y fila `rioFlujo`

- **Cambio:** nuevos tokens en `Theme.qml` (`animColor`, `shiftS`, `rioContinuousFlow`,
  `isGrafito`, `isNeon`, `isMedianoche`, `harmonizeRiverColor`) y nueva fila `Flujo del Río
  Cromático` (`rioFlujo`: `Continuo` / `Solo al interactuar`) en `SettingsSheet.qml` › Apariencia.
- **Cómo:** `cargo build --release`, `TMPDIR=/tmp cargo test --release`, `python3 scripts/docs.py
  check` y capturas `--shot` en release (`opciones-apariencia-rioflujo.png` y `rio-plano-sin-flujo.png`
  con `rioFlujo: "no"` verificado en la línea `opciones:`).
- **Resultado:** la fila `Flujo del Río Cromático` se integra limpiamente en Opciones › Apariencia
  y `rioFlujo: "no"` detiene el reloj del río al vuelo sin errores de QML.
- **No verificado:** conmutación interactiva de `rioFlujo` en modo hoja compacta y Linux/Windows.

## 2026-12-04 · Tokens de movimiento, opción `movimiento`, catálogo SVG y `SettingsSheet`

- **Cambio:** tokens de movimiento en `Theme.qml` (`reducedMotion`, `animPress`, `animFast`,
  `animNormal`, `animExit`, `animMove`, `animSheet`, `easeOutCurve`, `easeInOutCurve`,
  `easeSheetCurve`, `pressScale`, `enterScale`) y 14 iconos SVG nuevos (cero emojis); fila
  `movimiento` (`Normal` / `Reducido`) en `SettingsSheet.qml` › Apariencia; entrada/salida de
  `SettingsSheet` con opacidad y `Translate` sin escalar el `Glass` con `backdrop`; fundido del
  pie compacto `hintBar`, elevación en hover de `SkinPreview`, `pressed` en tarjetas de skin y
  mascota, y `tnum` en dB del ecualizador y amplificador ([ADR-26](../../decisions/ADR-26-movimiento-interaccion-y-microinteracciones.md)).
- **Cómo:** `cargo build --release`, `TMPDIR=/tmp cargo test`, `python3 scripts/docs.py check` y
  capturas `--shot` en release (`HOME` temporal, `MUSICPLAYER_SILENT=1`): `--settings
  --settings-cat apariencia --settings-at 520`, `--settings --settings-cat apariencia --set
  compacto si`, y `--set movimiento reducido` (verificado en la línea `opciones: … | movimiento
  reducido` sin reiniciar).
- **Resultado:** la opción `Movimiento` aparece correctamente en Apariencia, los segmentos y
  miniaturas `SkinPreview` se ven limpios en Normal y Compacta, y `--set movimiento reducido` se
  aplica al vuelo sin avisos de QML.
- **No verificado:** hover real sobre `SkinPreview` y `hintBar` con ratón físico; inspección visual
  individual de los 14 iconos SVG nuevos en vistas futuras; Linux y Windows.

## 2026-11-21 · Las opciones se aplican sin reiniciar (rama `fix/opciones`)

- **Fallo:** `clic`, `barra`, `esquinas`, `compacto` y el resto de opciones leídas en `Theme.qml`
  solo cambiaban al reiniciar. El compilador de QML descartaba el `void revision` de cada enlace
  (en el C++ generado, `singleClick` no leía la revisión), así que no se volvía a evaluar.
- **Cambio:** `AppSettings.opcion(clave, revision)` y `vista(seccion, revision)` piden la revisión
  como argumento (Rust no la usa); los 31 enlaces con `void` pasan `AppSettings.revision`. Se quita
  `Theme.revision`. Argumentos de depuración `--set clave valor` y `--set-vista vista` en
  `Main.qml`, con una línea `opciones:` en la salida de `--shot`.
- **Cómo:** release, `HOME` de pruebas, `MUSICPLAYER_SILENT=1`. En `master` (con el `--set` añadido
  y una lectura a los 0,5 s): tras `--set clic uno` y `--set barra compacta`, los valores seguían en
  `doble` e `islas` hasta la ejecución siguiente; `panel` sí cambiaba. Con el arreglo, cada
  `--set` (clic, barra, esquinas, panel, compacto) y `--set-vista lomos` se aplica en la misma
  ejecución. Capturas: Muro con esquinas cuadradas y Opciones en «Compacta» al momento.
- **No verificado:** pulsar las opciones con el ratón de verdad (el `--set` llama a la misma
  `setOpcion`); Linux; las demás opciones una por una (el cambio es el mismo en todas).

## 2026-11-21 · Sin «hover» bajo Opciones (en `master`)

- **Cambio:** `HoverHandler { blocking: true }` en la capa de `SettingsSheet.qml`.
- **Cómo:** `--shot` (release, `HOME` de pruebas) con Opciones › Apariencia abierta y el ratón
  simulado (`MUSICPLAYER_DEBUG_CLICK` con `wheel` de 0 pasos) sobre una carátula del Muro que asoma
  a la izquierda y sobre el segmento «Suave».
- **Resultado:** la carátula de debajo no brilla; «Suave» se ilumina.
- **No verificado:** el ratón de verdad; Linux.

## 2026-11-21 · Medidas comunes, color `error`, opciones `esquinas` y `compacto` (en `master`)

- **Cambio:** `Theme` gana la tipografía en ocho niveles, `margin`, `radiusS/M/L`,
  `coverRadius`, `scrim`, `well`, `placeholder`, `rowHeight`, `cursorWidth`, `singleClick` y
  `compactSettings`; color `error` en las cuatro skins. Opciones: categorías y segmentos con
  `Tabs` (regla de dos), botón de sesión con `PillButton`, filas nuevas `esquinas` y `clic`, y
  segmento «Normal / Compacta» con el pie de descripciones
  ([ADR-23](../../decisions/ADR-23-sistema-de-diseno-medidas-y-piezas-comunes.md)).
  `docs.py check` rechaza tamaños de letra, radios y colores escritos a mano en `qml/`.
- **Cómo:** 29 capturas con `--shot` (release, `HOME` de pruebas, `MUSICPLAYER_SILENT=1`, macOS Retina 1440×900, sin sesión), revisadas a ojo, sin errores de QML en la salida; Opciones en Cuenta, Reproducción, Apariencia (normal y compacta, con el ratón
  sobre una fila: `MUSICPLAYER_DEBUG_CLICK` con `wheel` de 0 pasos) y Plugins; skins Vidrio, Neón y
  Grafito.
- **Resultado:** la hoja compacta quita las descripciones, pone seis skins por fila y muestra la
  descripción de la fila bajo el ratón en el pie. Neón (radio 26) redondea más las carátulas y
  Grafito (6) casi nada.
- **No verificado:** la hoja compacta con el teclado (el pie solo sigue al ratón); Medianoche;
  Linux.

## 2026-11-17 · Preferencias guardadas en un hilo y sondas que sueltan la carátula (rama `perf/letra`)

- **Cambio:** `settings.json` se escribe en un hilo, siempre la última versión y de una vez
  (archivo aparte y renombrado); `TintProbe` suelta la carátula anterior (`unloadImage`).
- **Verificado:** prueba nueva de `write_atomic`; Opciones abierta, dos pasadas: 253–256 MB →
  231–239 MB (con el vidrio a media resolución, de [interfaz-comun](interfaz-comun.md)).
- **No verificado:** cerrar la app justo después de cambiar una opción.

## 2026-11-16 · Modo ambiente «Fluido» (carátula fluida) y letra sin recuadro

- **Cambio:** valor `fluido` de `ambiente`: sombreador `shaders/fluido.frag` (desenfoque en anillo
  sobre la carátula a 32 px, deformación de dominio con ruido, límite de brillo y grano), fundido
  de un segundo entre carátulas y animación a 15 Hz con la opción `ambienteMovimiento`. En
  «Sonando», la letra y la cola sin recuadro sobre el fondo. ADR-17.
- **Verificado:** capturas de Inicio y de «Sonando» con letra (Queen, de LRCLIB) sobre el fondo; con
  una carátula clara el fondo no pasa de un gris medio y la letra se lee. CPU y memoria en release
  (ficha, «Medidas»), con la condición de que suene quitada a mano y repuesta después.
- **No verificado:** el movimiento a la vista (dos fotogramas de la misma carátula), el fundido,
  Linux y Windows, con música sonando de verdad (YouTube pedía sesión).

## 2026-11-16 · Movimiento del ambiente: deriva lenta

- **Cambio:** opción `ambienteMovimiento` (No, En Sonando, Siempre) y deriva de los focos en
  `Ambient.qml` a 10 Hz. Elegida por el propietario (B) entre respiración, deriva, oleada en los
  cambios y carátula fluida, tras una demostración animada y un prototipo medido.
- **Verificado:** CPU acumulada y memoria en release en cada modo (ficha, «Medidas»); a 60 fps el
  prototipo gastaba 6,2–7,6 s de CPU en 25 s, y 4,4 s sin desenfoque. Con la ventana minimizada o
  en el mini, la CPU vuelve a ~0. Capturas de «Sonando» a los 6 y 14 s con los focos en otro sitio;
  la fila nueva en Opciones › Apariencia.
- **No verificado:** con música sonando (YouTube pedía sesión: se midió quitando esa condición a
  mano); pausa y reanudación; Linux.

## 2026-11-16 · Opciones ya no deja pasar clics ni rueda a la sección de debajo

- **Cambio:** el `TapHandler` de fuera de la hoja con agarre exclusivo y todos los botones, y un
  `MouseArea` que se queda la rueda. Rama `fix/clics-y-barra`.
- **Verificado:** con la rueda simulada (`MUSICPLAYER_DEBUG_CLICK="300,600,wheel,5000,8"`) sobre
  Opciones › Apariencia: antes la sección de debajo bajaba; ahora no se mueve. Un clic en un hueco
  de la hoja no cambia el foco de debajo.
- **No verificado:** trackpad (desplazamiento por píxeles e inercia); Linux.

## 2026-11-16 · Modo ambiente «Plano»

- **Cambio:** valor `plano` de la opción `ambiente` (rama `feature/personalizacion-fondo-plano`),
  pedido por el propietario para pantallas antiguas donde los degradados salen con escalones: un
  solo color sólido (`Qt.tint` del fondo con el color de lo enfocado), sin focos ni suelo, y sin el
  halo de la carátula de «Sonando». Elegido entre tres propuestas (Plano, Dos bloques, Plano con
  grano).
- **Verificado:** capturas en Retina de Inicio y de «Sonando» con «Plano» (fondo liso, del color
  de lo enfocado) y de Opciones › Apariencia con los cinco valores.
- **No verificado:** en una pantalla antigua de verdad; Linux.

## 2026-11-16 · Apariencia rediseñada: miniaturas de skins y mascotas

- **Cambio:** tarjetas de skin con miniatura en sus colores, recuadros de mascota con su pose
  `reposo`, «Añadir…» y botones de carpeta y recargar (rama `feature/rediseno`). `skins_list`
  añade `colores`, `radio` e `imagen`; las carpetas del usuario se crean al pedirlas.
- **Verificado:** `cargo test` (pruebas nuevas de `preview_image` y `skins_list`); captura de
  `--settings-cat apariencia` con dos mascotas copiadas al `HOME` de pruebas: las cuatro skins con
  sus colores, el aro de la elegida entero y las dos mascotas con su imagen.
- **No verificado:** pulsar los botones de carpeta (abren el Finder); skins de carpeta con fondo;
  Linux.

## Hasta el 2026-11-15

Las verificaciones de antes de la estructura por áreas no se apuntaron por área: lo que quedó
escrito está en el [changelog técnico](../CHANGELOG-TECNICO.md) y en la historia de git.
