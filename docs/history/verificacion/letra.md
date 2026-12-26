# Historial de verificación · Letra sincronizada

Cómo se verificó esta área, fecha a fecha. Es un registro: las cifras y lo que «no se verificó»
son de cuando se escribieron. El estado actual está en su [ficha](../../areas/letra.md#estado-actual).

Lo nuevo va arriba: añade una sección `## AAAA-MM-DD · qué se verificó` encima de las anteriores.

## 2026-12-26 · la letra, también en pausa (rama `feature/letra-viva`)

- Al abrir la app con la sesión en pausa no se pedía la letra. Ahora `coloca` la pide.
- El pie va «− letra en hora + · Fuente», con la fuente detrás del «+», y los ajustes dentro del margen del panel.

## 2026-12-26 · a otra velocidad (rama `feature/letra-viva`)

- Letra con tiempos por palabra y silencios, con trazas ya quitadas, unos 40 s a cada velocidad. Al encender cada verso, el
  reloj de la letra se aparta de la posición de mpv entre 4 y 10 ms a 1×, entre 4 y 8 a 0,75× y entre 0 y 16 a 1,5×.
- Entre versos pasa lo que toca: 3,5 s de canción son 4,67 a 0,75× y 2,33 a 1,5×. La cuenta atrás, a 3, 2 y 1 segundos de reloj
  en las tres.
- **No se verificó:** la onda del final a otra velocidad.

## 2026-12-26 · la onda del final sin letra (rama `feature/letra-viva`)

- **Petición:** «cuando termina una cancion si sigue sin letra que haya algo chulo o que tenga algo visual». Entre
  Eco, Onda, Constelación y Créditos: «me quedo con onda creo».
- **Cómo:** la canción de prueba con un audio con golpes (`MUSICPLAYER_DEBUG_AUDIO`), saltando a antes del último
  verso, leyendo con la rueda y saltando al final; traza del nivel, la fuerza y el fundido; capturas a 11 y a
  2,6 s del final.
- **Resultado:** sale 0,5 s después de la voz, sigue los golpes (fuerza de 0,17 a 1), se quita al leer y vuelve a
  los 3 s, y se aplana al acabar.
- **CPU** con el fondo Fluido en movimiento, en 10 s: 1,9 s, como cantando.
- **Sin verificar:** con música de verdad (cuánto se mueve depende de cómo esté masterizada), Linux y Windows.

## 2026-12-25 · la cuenta atrás de los silencios (rama `feature/letra-viva`)

- **Petición:** la retirada de la letra en los silencios (entrada siguiente) «funciona muy mal, muchas veces se
  pone, se quita», y en la intro «no sabes si está activa o no». Entre cuatro alternativas eligió la Cuenta
  atrás, con Brasa, Relevo, Latido y Color. La retirada y su opción `letraSilencios` se han quitado.
- **Cómo:** la misma canción de prueba, con traza del reloj, la línea a la vista, la cuenta y el latido; y
  capturas de la espera, la cuenta, la caída y la entrada.
- **Resultado:** los puntos se encienden a 3,0, 2,0 y 1,0 s de la voz (±0,03) y el verso entra quieto y en su
  sitio, en la intro y tras un solo. Saltando al silencio, pausando 2 s dentro y retrocediendo a mitad de la
  cuenta, sigue donde toca y sin latidos de más. La pausa de 3,5 s no hace nada. En «紅蓮華» la cuenta sale en el
  silencio de 86,5–93,4.
- **CPU** esperando, con el fondo Fluido en movimiento: 1,4 s en 10 s.
- **Fallo visto y arreglado:** `left` y `top` son propiedades `FINAL` de `Item`; la vista no cargaba.
- **Sin verificar:** con el audio real de YouTube; Linux y Windows.

## 2026-12-25 · leer con la rueda y silencios (rama `feature/letra-viva`)

- **Petición:** «Letra: Hoy, arreglada. Además: Leer con la rueda, Silencios. Importante el uso correcto del
  silencio para volver a tiempo de seguir reproduciendo».
- **Cómo:** una canción de prueba guardada como descarga en el `HOME` de pruebas (`<id>.letra.json` con los
  silencios medidos: intro hasta 9 s, pausas de 10 s, 3,5 s y una sin marcar, y final instrumental) y una
  traza temporal de la posición, la opacidad y la línea a la vista. Clics, rueda y saltos con
  `MUSICPLAYER_DEBUG_CLICK`.
- **Resultado:** con la voz en 9, 25 y 56 s, la letra estaba entera, quieta y con su verso en el sitio en 8,0,
  24,1 y 55,1. Lo mismo saltando a mitad del silencio, pausando 2,5 s dentro de él y saltando a 2 s de la voz.
  En «紅蓮華» (NetEase), con la voz en 93,4, entera en 92,6; y tras «進め» no se retira, porque la fuente marca
  la última sílaba sostenida 3,2 s y el silencio que queda es de 3,8 s.
  La pausa de 3,5 s no la retira. De una canción a otra, retirada si la siguiente tiene intro y a la vista en
  0,6 s si empieza cantando.
- **Fallos vistos y arreglados:** la vista se destruía al volver; con una intro detrás de otra canción, la letra
  asomaba 0,4 s.
- **Sin verificar:** con el audio real de YouTube (si la letra de la fuente va desfasada, la vuelta también:
  la corrige el retraso de la canción); el trackpad; Linux y Windows.

## 2026-12-25 · movimiento nuevo: reloj, muelle, cuadrilla y sombreador (rama `feature/letra-viva`)

- **Petición:** «a veces pega tirones, si cambio al menu y vuelvo hace movimientos raros».
- **Causas medidas** con una traza temporal (sitio de cada línea y reloj en cada fotograma, fuera del código):
  al volver, medio segundo sin nada y líneas que saltaban hasta 285 px en un fotograma; al empezar una
  canción, la letra rehecha con cada fuente que llegaba (39, 53 y 46 líneas en «紅蓮華»); al cambiar de línea,
  la animación relanzada desde parada y la línea oscurecida un instante; en cada canción nueva, «Sonando» a
  «Cola» y de vuelta a «Letra».
- **Cómo:** «Rap God» (166 líneas) con `--now --panel`, cerrando y abriendo «Sonando», pasando a Cola y a
  Letra, cambiando de canción, pinchando una línea y con `--minimize` y `--restore`; «紅蓮華» (por sílabas) en
  el panel lateral con Equilibrado, en Clásica a la izquierda con Calidad, con la skin Papel y en Bajo con
  movimiento reducido. `MUSICPLAYER_DEBUG_AUDIO`, 1440×900, M4 Pro a 120 Hz.
- **Resultado:** ningún salto visible en ninguna apertura (antes, uno o más en cada una); la letra, colocada en
  el primer fotograma en que se ve; el reloj no se para ni vuelve atrás. Romaji y traducción, vistos en una
  canción real sonando.
- **Memoria** en «Sonando» (sección Buscar vacía, dos pasadas a la vez con la versión anterior): 336–340 MB
  frente a 395–398.
- **CPU** en 20 s, en la misma sección: Calidad 2,1 s (antes 4,3; en otra pasada con Inicio detrás, 2,1 frente a
  2,6), Equilibrado 2,3 s (antes 2,7), Bajo 1,2 s.
- **Fallo visto y arreglado:** el brillo, con pocas muestras, dejaba copias tenues de las letras y se cortaba
  en el borde izquierdo.
- **Medidas anteriores de la ficha** (2026-11-16; 25 s, de los 12 a los 37 s, en «Sonando»): Calidad a 60 Hz
  6,5–6,7 s y 375–383 MB; Equilibrado 3,1–3,5 s y 373–384 MB; en el panel, 5,2–5,4 y 3,2–3,7 s.
- **Sin verificar:** con el audio real de YouTube (la prueba usa un tono local), así que el encaje con la voz no
  se ha oído; Linux y Windows; una pantalla de 60 Hz.

## 2026-12-24 · letra recta y bordes fundidos

- **Cambio:** fuera la perspectiva de «Sonando» y el adorno tras la última línea; cada línea se funde antes del borde.
- **Cómo:** «紅蓮華» con `--now --panel` y con `--panel`, a los 20 s y cerca del final. CPU en «Sonando»: 2,1 s en
  25 s, con letra de LRCLIB (sin tiempo por sílaba, así que no es comparable con la tabla de Medidas).
- **Sin verificar:** con letra por sílabas; el último renglón de la canción; romaji y traducción junto a un borde.

## 2026-12-04 · Hito 4: romaji y traducción de letra (NetEase y Kugou, solo en español)

- **Cambio:** campos `roma` y `tr` en `lyrics::Line`, `tv=1`/`rv=1` + `attach_lrc_extras` en
  NetEase, lectura de cabecera `[language:<base64>]` (`attach_krc_language`) en Kugou, sublíneas
  discretas en `qml/LyricsView.qml` estrictamente condicionadas a `Theme.lang === "es"` y opción
  `letraTraduccion` (`Todo | Romaji | Traducción | No`) en Opciones › Letra
  ([ADR-31](../../decisions/ADR-31-internacionalizacion-unificada.md)).
- **Cómo:** `cargo test` (2 pruebas nuevas de NetEase y Kugou en verde), sonda en vivo
  `--probe lyrics "紅蓮華" "LiSA" 236` (NetEase: 46 líneas, 40 romaji, 44 trad; Kugou: 53 líneas,
  49 trad) y captura de Opciones › Letra (`opciones-letra-es.png`) revisada a ojo.
- **Sin verificar:** renderizado en pantalla de una canción japonesa reproduciéndose en «Sonando»
  en español frente a inglés/japonés.

## 2026-12-04 · Decorados por zonas (rama `t3/decorados-por-zona`)

- **Cambio:** Letra vacía en la zona «arranque» y llama pequeña al final de la letra (zona «panel»).
- **Cómo y resultado:** capturas `--shot` en release con `HOME` temporal; detalle en el
  [historial de personalizacion](personalizacion.md) y [ADR-29](../../decisions/ADR-29-decorados-en-carpeta.md).
- **No verificado:** Linux, Windows, con sesión y los gestos temporales (ver personalizacion).

## 2026-12-04 · Decorados y detalles prismáticos (rama `t3/decorados-ralsei-prisma`)

- **Cambio:** decorado en la letra vacía (`LyricsView.qml`); ver [ADR-29](../../decisions/ADR-29-decorados-en-carpeta.md) y
  [personalizacion](../../areas/personalizacion.md). Archivos: `qml/LyricsView.qml`.
- **Cómo:** `cargo build --release` sin avisos, `cargo test --release` y `python3 scripts/docs.py
  check`; capturas `--shot` en release con `HOME` temporal, `MUSICPLAYER_SILENT=1` y un decorado de
  prueba (`mezcla: luz`, paleta `prisma`): panel con la letra vacía (`--panel --tab letra`, sin música).
- **Resultado:** el decorado funde sin rectángulo negro ni comerse el sombrero petróleo, no tapa
  avisos ni controles y desaparece con «Ninguno»; sin errores de QML en la terminal.
- **No verificado:** Linux, Windows, ventanas pequeñas, con sesión, la app empaquetada.

## 2026-12-04 · Respeto de `Theme.reducedMotion` en `LyricsView` y micro-press en `LyricsTiming`

- **Cambio:** `LyricsView` desactiva cascada, encogimiento de líneas inactivas, elevación de
  palabras y respiración de puntos de pausa cuando `Theme.reducedMotion` está activo, sin añadir
  ningún `HoverHandler` por línea; `LyricsTiming` añade compresión `pressed` a sus botones y
  controles discretos ([ADR-26](../../decisions/ADR-26-movimiento-interaccion-y-microinteracciones.md)).
- **Cómo:** `cargo build --release`, `TMPDIR=/tmp cargo test`, `python3 scripts/docs.py check` y
  captura `--shot` con `--now --panel --play dQw4w9WgXcQ` (`letra 47`, `sonando true`, sin errores
  de QML).
- **Resultado:** letra sincronizada, puntos de pausa e indicador `LyricsTiming` («− letra en hora ·
  NetEase ↻ +») pintados limpiamente.
- **No verificado:** cambio en vivo de líneas con `movimiento: reducido` frente a `normal` en
  movimiento continuo; medición nueva de CPU acumulada en 25 s; Linux y Windows.

## 2026-11-21 · Tamaños de letra de `Theme` en el aviso y el pie de retraso (en `master`)

- **Cambio:** «Sin letra sincronizada…» y el pie de retraso toman `Theme.fontBody` y
  `Theme.fontSmall` ([ADR-23](../../decisions/ADR-23-sistema-de-diseno-medidas-y-piezas-comunes.md));
  la letra sigue con su propia escala.
- **Cómo:** 29 capturas con `--shot` (release, `HOME` de pruebas, `MUSICPLAYER_SILENT=1`, macOS Retina 1440×900, sin sesión), revisadas a ojo, sin errores de QML en la salida: panel con la letra de «Never Gonna Give You Up».
- **Resultado:** sin cambios a la vista (mismos tamaños).
- **No verificado:** el aviso de canción sin letra.

## 2026-11-16 · Menos CPU en la letra (rama `perf/letra`)

- **Cambio:** «Calidad» a 60 Hz como tope (la pantalla ProMotion daba hasta 120); brillo y puntos
  de las pausas al ritmo del reloj de la letra en vez de animaciones propias a la frecuencia de la
  pantalla; el brillo desenfoca una instantánea de la línea; cada `LyricsView` solo existe
  mientras se ve; la letra se pide una vez por canción y no se reconstruye si la fuente no cambia.
  En otras áreas: con «Sonando» arriba, el escenario, el panel (con su letra) y el detalle no se
  pintan, y el vidrio de la barra desenfoca solo el fondo de «Sonando» ([ventana](ventana.md));
  las barras de progreso, en píxeles enteros ([reproduccion](reproduccion.md)).
- **Verificado:** CPU acumulada en 25 s (de los 12 a los 37 s de «紅蓮華», NetEase por sílaba),
  dos pasadas por caso, la misma canción con un audio local (`MUSICPLAYER_DEBUG_AUDIO`, `--play`),
  M4 Pro, release:

  | | Antes | Después |
  |---|---|---|
  | Panel, Calidad | 6,3–7,3 s · 418–427 MB | 5,2–5,4 s · 381–383 MB |
  | Panel, Equilibrado | 4,1–4,4 s · 419–422 MB | 3,2–3,7 s · 380–384 MB |
  | «Sonando» con el panel, Calidad | 7,6–8,4 s · 447–449 MB | 6,5–6,7 s · 375–376 MB |
  | «Sonando» con el panel, Equilibrado | 6,0 s · 420–448 MB | 3,1–3,5 s · 373–379 MB |
  | Panel en la pestaña Cola | 2,9 s · 396–397 MB | 0,3 s · 318–335 MB |

  Capturas del barrido a media sílaba con su brillo, antes y después (iguales), de «Sonando» y de
  Opciones encima de «Sonando». La petición fallida a LRCLIB sin artista (la primera de las dos
  búsquedas) ya no aparece en stderr. `cargo test` en verde.
- **No verificado:** con el audio real de YouTube (pedía sesión); la fluidez a la vista de la
  cascada y del brillo; «Bajo»; Linux.
- **Medidas anteriores** (2026-11-14, otra canción y otro método, sin audio local; no comparables
  con las de arriba):

  | | Panel lateral | «Sonando» | Memoria |
  |---|---|---|---|
  | Calidad (todo a 60 Hz) | 7,4–8,7 s | 9,2 s | ~286 MB |
  | Equilibrado (barrido a 30 Hz) | 4,8–5,0 s | 6,4 s | ~285 MB |
  | Bajo (10 Hz, sin cascada ni brillo) | 3,1–3,9 s | 4,2 s | ~276 MB |
  | Referencia: pestaña Cola | 3,5 s | — | 274 MB |

## 2026-11-16 · Letra de varias fuentes y palabra a palabra con tiempos reales

- **Cambio:** fuentes LRCLIB, NetEase (YRC) y Kugou (KRC), pedidas a la vez; opción
  `letraOrigen` y cambio por canción en el pie (diseño A, `origen:<videoId>`). Las líneas sin
  tiempo por palabra se iluminan enteras (`letraSinTiempos`, con «Estimado» como alternativa).
  Japonés y chino sin espacios inventados entre sílabas.
- **Verificado:** `cargo test` (pruebas nuevas de KRC, YRC, créditos, títulos, duración y
  orden); `--probe lyrics` con «紅蓮華», «Idol», «Unravel» y «Blinding Lights»: NetEase o Kugou
  dan tiempos por sílaba con la duración exacta en las cuatro; captura del panel con la letra de
  «紅蓮華 -TV ver.-» y el pie «letra en hora · NetEase ↻»; un clic simulado en el nombre guarda
  `origen:<videoId>` y cambia la letra.
- **No verificado:** el barrido con música sonando (YouTube pedía sesión también a `yt-dlp`); la
  CPU con letra por sílaba; «Estimado» en captura; Linux.

## 2026-11-16 · Letra centrada también en vertical y retraso como pie discreto

- **Cambio:** con la letra centrada, la línea que suena va al 50 % de la altura y la letra no deja
  hueco arriba al empezar. `LyricsTiming` pasa a ser un pie de texto tenue (diseño B), el mismo en
  «Sonando» (antes, cápsula arriba a la derecha) y en el panel (antes, pie con separador que pintaba
  el panel); la letra se recorta encima de él.
- **Verificado:** capturas de «Sonando» y del panel al empezar la canción (la letra llena la zona y
  el pie se lee) y a mitad de canción adelantando la letra 30 s con sesenta clics simulados en «−»
  (la línea activa, a media palabra, en el centro; el pie iluminado con «Letra −30,0 s»).
- **No verificado:** con música sonando de verdad (YouTube pedía sesión); el foco por teclado del
  pie; volver a cero pulsando el texto.

## 2026-11-16 · Letra centrada

- **Cambio:** opción `letraAlineacion` (Centrada por defecto, A la izquierda). El `Flow` de cada
  línea pasa a renglones calculados (`rows`, con el ancho de `FontMetrics`), cada uno un `Row`
  centrado; las líneas inactivas encogen desde el centro y los puntos de las pausas van centrados.
- **Verificado:** capturas de «Sonando» (con fondo «Fluido») y del panel lateral con letra de
  LRCLIB: cada renglón centrado y los partidos en dos («Love of my life, you've / hurt me») también.
- **No verificado:** el barrido y la cascada con música sonando (YouTube pedía sesión); CPU de la
  letra con el cambio (no debería variar: el mismo número de `Text`); «A la izquierda» en captura.

## 2026-11-16 · Las palabras largas caben en recuadros estrechos

- **Cambio:** una palabra más ancha que la línea se encoge hasta caber (`FontMetrics` común); en
  «Sonando» el tamaño base baja con el ancho del recuadro.
- **Verificado:** captura de «Supercalifragilisticexpialidocious» en «Sonando» Grande (recuadro de
  ~430 px): antes se cortaba, ahora cabe; sin avisos de bucle de enlaces en la terminal.
- **No verificado:** CPU de la letra sonando (YouTube pidió sesión y no sonó), el panel lateral con
  esa canción.

## 2026-11-14 · Letra al estilo Better Lyrics, tres calidades

- **Cómo:** CPU acumulada de la app en 25 s (`ps -o time=`), reproduciendo la misma canción, panel
  lateral y «Sonando», release, M4 Pro. Memoria con `footprint`.
- **Resultado:** las cifras de [la ficha](../../areas/letra.md#medidas). Descartados: gestor de
  «hover»/cursor/clic por línea (~25 % de CPU), `Text.CurveRendering` (~95 MB más), brillo con
  `layer.effect` (texto borroso), medios píxeles en la elevación (borroso).
- **No verificado:** Linux.

## Hasta el 2026-11-15

Las verificaciones de antes de la estructura por áreas no se apuntaron por área: lo que quedó
escrito está en el [changelog técnico](../CHANGELOG-TECNICO.md) y en la historia de git.
