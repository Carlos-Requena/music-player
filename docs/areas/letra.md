---
area: letra
titulo: Letra sincronizada
resumen: Letra de LRCLIB, NetEase y Kugou, a elegir, palabra a palabra con los tiempos reales de cada sílaba, al estilo Better Lyrics, con tres calidades y retraso ajustable por canción.
archivos: [src/lyrics.rs, qml/LyricsView.qml, qml/LyricsTiming.qml]
opciones: [letraOrigen, letraTraduccion, letraSinTiempos, letraCalidad, letraTamano, letraFuente, letraPeso, letraAlineacion, letraAnimada, retraso:*, origen:*]
adr: [ADR-13, ADR-18, ADR-26, ADR-29, ADR-31, ADR-33, ADR-41, ADR-49]
---

# Letra sincronizada

Pestaña «Letra» del panel lateral y de «Sonando». El aspecto se elige en Opciones › Letra; el
retraso, bajo la propia letra.

## Qué hace

- **Tres fuentes** a la vez, sin cuenta: LRCLIB, NetEase y Kugou (estas dos, con mucho anime y
  J-pop y el tiempo de cada sílaba). **Origen** (Opciones › Letra, `letraOrigen`): Automática (por defecto: la que
  encaja con la duración de la pista y trae tiempos por palabra), LRCLIB, NetEase o Kugou. En cada
  canción, el nombre de la fuente va en el pie («· NetEase ↻», **diseño A** elegido por el
  propietario entre tres): pulsarlo pasa a la siguiente que tenga letra y lo recuerda para esa
  canción (`origen:<videoId>`).
- La línea que suena, entera y brillante; la luz recorre cada renglón con un borde suave, sin
  cortes entre sílabas, siguiendo el tiempo real de cada una (y su duración); las pausas largas
  llevan su cuenta atrás (ver «Silencios»).
- **Traducción y romaji** (`letraTraduccion`, [ADR-31](../decisions/ADR-31-internacionalizacion-unificada.md)):
  NetEase (`tv=1`, `rv=1`, `romalrc`/`yromalrc` y `tlyric`/`ytlrc`) y Kugou (cabecera
  `[language:…]` en KRC) rellenan `roma` y `tr` en cada `Line`. Por decisión del propietario,
  `LyricsView.qml` los muestra debajo de cada línea **solo cuando el idioma de la app es español**
  (`Theme.lang === "es"`), a elegir entre Todo (por defecto), Romaji, Traducción o No.
- **Líneas sin tiempo por palabra** (`letraSinTiempos`): por defecto se iluminan **enteras de
  golpe** (lo eligió el propietario: el barrido inventado no encajaba con la voz); «Estimado»
  reparte el barrido por toda la línea, carácter a carácter en japonés y chino.
- Japonés y chino no llevan espacios inventados entre sílabas; el renglón se parte entre dos
  caracteres cualesquiera, pero nunca entre las sílabas de una palabra latina.
- **Calidad** (`letraCalidad`): «Calidad» (barrido y brillo a la frecuencia de la pantalla),
  «Equilibrado» (a 30 Hz, por defecto) y «Bajo» (10 Hz, sin cascada ni brillo, y los puntos de las
  pausas quietos). El desplazamiento de las líneas va siempre a la frecuencia de la pantalla.
- **Siempre en su sitio** (petición del propietario: «dejarla funcionando perfectamente»): al abrir
  «Sonando», cambiar de pestaña o volver a la ventana, la letra aparece ya colocada, con un fundido y
  sin recorrido; cambiar de canción o de fuente funde una letra en otra; y saltar a otro momento de la
  canción, igual.
- **Tamaño, fuente y grosor** (`letraTamano`, `letraFuente`, `letraPeso`) y animación
  (`letraAnimada`).
- **Alineación** (`letraAlineacion`): centrada (por defecto, la pidió el propietario), con cada
  renglón centrado en su zona, o a la izquierda. Las palabras se reparten en renglones según su
  ancho medido (`layout`) y cada renglón es un solo `Text`.
  Centrada, la línea que suena va también en el centro vertical (`anchorRatio` 0,5; a la
  izquierda, al 37 % como Better Lyrics), y la letra nunca deja hueco arriba: al empezar llena la
  zona desde arriba y la línea que suena baja hasta el centro.
- **Recta y sin cortes** (petición del propietario): la letra no se inclina nunca, y cada línea se funde entera
  antes de llegar a un borde (`asomo`), así que ninguna sale cortada; tras la última no hay adornos.
- **Leer con la rueda** (elegido por el propietario entre cuatro funciones): la rueda o el trackpad
  recorren la letra entera sin tocar la canción, con las líneas algo más claras; tres segundos después
  de la última vuelta, la letra vuelve sola a la voz. En pausa se queda donde está. Pinchar una línea
  salta a ella, como siempre.
- **Silencios: cuenta atrás** (elegida por el propietario entre cuatro, con sus cuatro detalles). La letra
  no se va nunca. Si nadie canta durante 5 s o más (una intro, un solo), el verso que viene espera ya en su
  sitio, más claro que los demás, y encima:
  - **Brasa:** mientras falta mucho, un solo punto que respira.
  - **La cuenta:** se abre en tres puntos, que se encienden a falta de 3, 2 y 1 segundos.
  - **Relevo:** al entrar la voz, los puntos caen en la primera letra y la encienden.
  - **Latido:** con cada punto, la carátula de «Sonando» da un latido muy leve, y otro algo mayor con la voz.
  - **Color:** los puntos llevan el color de la carátula, y el verso entra teñido y se aclara.

  Las pausas más cortas no hacen nada: el verso cantado se queda encendido. Tras el último verso no hay
  cuenta. En «Bajo» y con movimiento reducido los puntos no respiran ni caen, y con movimiento reducido no hay
  latido.
- **El final sin letra: Onda** (elegida por el propietario entre cuatro): si tras el último verso la canción
  sigue 6 s o más, la letra se funde y en su sitio un punto se abre en una onda del color de la carátula que
  se mueve con la música. En los últimos segundos se calma y vuelve a ser un punto, que se apaga con la
  canción. Con la rueda vuelve la letra. En «Bajo» y con movimiento reducido, la onda está quieta.
- **A otra velocidad** ([reproduccion](reproduccion.md)): el reloj de la letra va al `ritmo` de la canción y la cuenta atrás, en segundos de
  verdad: siempre 3, 2 y 1.
- **Retraso por canción** (`retraso:<videoId>`): «−» la adelanta y «+» la atrasa medio segundo;
  pulsar el texto la vuelve a poner en hora. Positivo: la letra va más tarde. Es un **pie
  discreto** centrado bajo la letra (`LyricsTiming`, diseño B elegido por el propietario entre
  cuatro): solo texto tenue «−  letra en hora  +», sin cápsula ni bordes; con retraso se ilumina y
  dice cuánto («Letra −0,5 s»). Lo pone la propia `LyricsView` (`showTiming`) en «Sonando» y en el
  panel lateral, y la letra se recorta encima de él.
- **Letra vacía con decorado** ([ADR-29](../decisions/ADR-29-decorados-en-carpeta.md)): sin nada sonando, o cuando la canción no tiene letra
  (tras 1,5 s, para no parpadear mientras llega la de la canción nueva), `LyricsView` muestra el
  decorado elegido, tenue y abajo, sin tapar el aviso ni el pie de retraso.

## Reglas y decisiones

- **Varias fuentes pedidas a la vez; elige la interfaz**
  ([ADR-18](../decisions/ADR-18-letra-de-varias-fuentes.md)): `Player.lyrics` lleva todas las
  letras encontradas, de mejor a peor (`rank`), y `Catalog.lyricsChosen` escoge. Cada fuente se
  publica en cuanto llega; las respuestas de una pista anterior se descartan (`lyrics_token`).
- **La versión importa:** de cada búsqueda gana el resultado con la duración más parecida (la
  versión de TV o un videoclip con intro no encajan). Sin título parecido solo vale con la
  duración casi exacta (el título de YouTube puede ir en romaji y la fuente, en japonés). El
  título se limpia antes (`clean_title`: 『』, 「」, paréntesis, «-TV ver.-», el artista delante).
- **Créditos fuera:** NetEase y Kugou ponen «作词: …» o «Composed by: …» como primeras líneas;
  `without_credits` las quita.
- **Movimiento reducido (`Theme.reducedMotion`)**
  ([ADR-26](../decisions/ADR-26-movimiento-interaccion-y-microinteracciones.md)): desactiva la
  cascada entre líneas, el encogimiento de inactivas, la elevación de palabras y la respiración de
  los puntos de pausa, manteniendo cero `HoverHandler` por línea. `LyricsTiming` aplica compresión
  táctil `pressed` en sus controles discretos.
- **Un solo gestor de clics para toda la vista** (`lineUnder`), y **sin «hover»**: un gestor por línea
  sobre contenido animado subía la CPU a ~25 % ([TRAMPAS](../TRAMPAS.md#qt-quick-y-qml)).
- **Un reloj que persigue a mpv** (`clock`, `advance`): mpv avisa diez veces por segundo; el reloj avanza
  con el tiempo real y corrige la diferencia poco a poco, sin saltar ni volver atrás. Mueve el barrido, el
  brillo (`glow`) y los puntos de las pausas. Con el reloj parado (una pausa, una línea ya iluminada),
  `programa` despierta justo al empezar la línea siguiente y no en el próximo aviso.
- **Las líneas se mueven con un muelle** (`mueve`), no con animaciones: al cambiar de destino conserva la
  velocidad que llevaba. Una `NumberAnimation` con curva vuelve a arrancar desde parada, y en una canción
  rápida eso es un frenazo por línea.
- **Una cuadrilla que se recicla** (`slots`, `lineItem`): solo existen las líneas que caben, y su sitio
  se calcula con cuentas (`coloca`), sin esperar a que Qt las mida. Con la letra entera en un `Column`, al
  volver tardaba medio segundo en verse y se recolocaba a saltos de hasta 285 px. No empieza a verse hasta que está completa (`complete`): el `Loader` asíncrono la crea repartida en varios fotogramas.
- **Con la ventana tapada no se acumula recorrido:** los fotogramas se paran, así que `coloca` pone las
  líneas en su sitio en vez de sumar lo que les falta.
- **El barrido, la elevación y el brillo son un sombreador** ([letra.frag](../../shaders/letra.frag))
  sobre una textura del renglón que no cambia: en cada paso solo cambia hasta dónde llega la luz
  (`lightEdge`). Solo lo llevan la línea que suena, la que se apaga y la siguiente; las demás son texto
  directo, nítido. Lo que queda elevado va en píxeles enteros de la pantalla: a medio píxel, emborrona.
- **La letra no se retira en los silencios.** Se probó (dejar sola la carátula en el centro) y al propietario
  le funcionó «muy mal»: media pantalla se movía en cada pausa y en la intro no se sabía si la letra estaba
  activa.
- **La cuenta sale de lo que falta para la voz** (`remaining`), con la posición de la canción y nunca con
  temporizadores: saltar, pausar o corregir el retraso no la descoloca. El latido solo suena si la canción
  pasa por ahí, no al saltar.
- **Los silencios los marca la app, no la fuente** (`withSilences` de `Catalog.qml`): cada fuente pone las
  pausas a su manera o no las pone. El final de la voz es exacto con tiempos por palabra o con una línea vacía
  detrás; sin ellos se calcula por lo alto (6 s como mínimo, `voiceEnd`): apagar un verso mientras se canta
  es peor que dejar pasar un silencio.
- **Lo que aún no se ha cantado de la línea que suena se ve igual que una línea apagada** (`dimmed`):
  si no, cada línea se oscurecía un instante justo antes de encenderse.
- **La letra solo existe mientras se ve:** las dos `LyricsView` (panel y «Sonando») van en un
  `Loader` asíncrono.
- **Una letra nueva espera un suspiro** (`settle`, 160 ms) por si detrás llega otra fuente mejor, y
  «Sonando» no la da por perdida hasta pasados 3 s (`hasLyrics` de `NowPlayingView.qml`): sin eso, cada
  canción pasaba a «Cola» y volvía a «Letra».
- **Se pide una sola vez por canción:** al pulsar una tarjeta, `Player` espera a la cola (que trae
  el artista limpio y la duración) para pedirla (`defer_lyrics`); si la cola falla, la pide con
  los datos de la tarjeta. `Catalog.lyricsChosen` solo cambia si cambia la fuente: cada fuente
  que llega o cada opción que se toca no reconstruyen la letra.
- **El fundido de los bordes es por línea**, no una máscara: una capa volvería a copiarse en cada paso del
  barrido y dejaría el texto menos nítido.
- **Texto sin `Text.CurveRendering`** en «Calidad»: costaba ~95 MB más.
- **Ninguna palabra se sale de su línea:** una más ancha que la línea (en un recuadro estrecho,
  como «supercalifragilisticexpialidocious») se encoge hasta caber; las demás conservan su tamaño.
  Su ancho a tamaño completo lo mide una sola `FontMetrics` común (`metrics`). En «Sonando», el tamaño base baja con el ancho del recuadro
  (`width / 12`, de 24 a 34).
- El retraso lo guardan `Catalog.lyricsDelay` y `Catalog.setLyricsDelay`; `Catalog.lyricsTime` da
  la posición corregida.

## Medidas

CPU acumulada de la app en 20 s, de los 14 a los 34 s de «紅蓮華» (letra de NetEase con tiempo por
sílaba), en «Sonando» con la sección Buscar vacía detrás (×5 = % de un núcleo); memoria con `footprint`.
2026-12-25, M4 Pro a 120 Hz, ventana 1440×900 en Retina, release, audio local
([método](../runbooks/medir-rendimiento.md#siempre-la-misma-canción-aunque-youtube-no-deje-reproducir)):

| | CPU | Con la letra anterior (1.3.2) |
|---|---|---|
| Calidad | 2,1 s | 2,6–4,3 s |
| Equilibrado | 2,3 s | 2,7 s |
| Bajo | 1,2 s | — |
| Memoria (Calidad, dos pasadas a la vez) | 336–340 MB | 395–398 MB |

- Con el fondo «Fluido» en movimiento siempre, Calidad gasta un 19 % de un núcleo (antes, un 23 %), y esperar
  en un silencio, un 14 %.
- Calidad y Equilibrado cuestan casi lo mismo: el barrido ya no crea ni destruye objetos, y lo que queda
  es redibujar la ventana.
- Con Inicio detrás, la memoria varía ±40 MB de una pasada a otra por las carátulas que llegan de la red:
  para comparar versiones, una sección vacía.

## Archivos

| Archivo | Contenido |
|---|---|
| `src/lyrics.rs` | Fuentes (LRCLIB, NetEase, Kugou), elección del resultado y lectura de LRC, YRC y KRC |
| `qml/LyricsView.qml` | La vista de la letra |
| `qml/LyricsTiming.qml` | Ajuste del retraso y fuente de la letra |

### Dónde está cada cosa

| Concepto | Símbolo |
|---|---|
| Pedir la letra a una fuente | [`fetch`](../../src/lyrics.rs) |
| Pedirla a todas a la vez | [`fetch_lyrics`](../../src/player.rs) |
| Ordenar las fuentes | [`rank`](../../src/lyrics.rs) |
| Elegir el resultado de una búsqueda | [`best`](../../src/lyrics.rs) |
| Limpiar el título de YouTube | [`clean_title`](../../src/lyrics.rs) |
| Leer el LRC | [`parse`](../../src/lyrics.rs) |
| Leer KRC y YRC | [`parse_timed`](../../src/lyrics.rs) |
| Descifrar el KRC de Kugou | [`decrypt_krc`](../../src/lyrics.rs) |
| Adjuntar romaji y traducción | [`attach_lrc_extras`](../../src/lyrics.rs), [`attach_krc_language`](../../src/lyrics.rs), [`translationMode`](../../qml/LyricsView.qml) |
| Fuente que se muestra | [`lyricsChosen`](../../qml/Catalog.qml) |
| Cambiar de fuente | [`nextLyricsSource`](../../qml/Catalog.qml) |
| Tiempos de cada palabra | [`timing`](../../qml/LyricsView.qml) |
| Pausa larga de la intro | [`INTRO_GAP`](../../src/lyrics.rs) |
| Línea bajo el clic | [`lineUnder`](../../qml/LyricsView.qml) |
| Fundido junto a los bordes | [`asomo`](../../qml/LyricsView.qml) |
| Reloj de la letra | [`advance`](../../qml/LyricsView.qml), [`ahora`](../../qml/LyricsView.qml), [`programa`](../../qml/LyricsView.qml) |
| Cambio de línea | [`mira`](../../qml/LyricsView.qml) |
| Sitio de cada línea y su muelle | [`coloca`](../../qml/LyricsView.qml), [`mueve`](../../qml/LyricsView.qml) |
| Reparto en renglones y luz de cada uno | [`layout`](../../qml/LyricsView.qml), [`lightEdge`](../../qml/LyricsView.qml) |
| Silencios de una canción | [`withSilences`](../../qml/Catalog.qml), [`voiceEnd`](../../qml/Catalog.qml) |
| Verso que espera en su sitio | [`viewLine`](../../qml/LyricsView.qml), [`poise`](../../qml/LyricsView.qml) |
| Cuenta atrás y sus puntos | [`remaining`](../../qml/LyricsView.qml), [`count`](../../qml/LyricsView.qml) |
| Final sin letra | [`outro`](../../qml/LyricsView.qml), [`wave`](../../qml/LyricsView.qml), [onda.frag](../../shaders/onda.frag) |
| Fuerza de la música en la onda | [`hear`](../../qml/LyricsView.qml), [`measuring`](../../qml/LyricsView.qml) |
| Latido de la carátula | [`counted`](../../qml/LyricsView.qml), [`countBeat`](../../qml/NowPlayingView.qml) |
| Leer con la rueda | [`lee`](../../qml/LyricsView.qml), [`waitToReturn`](../../qml/LyricsView.qml) |
| Entrada y cambio de letra | [`muestra`](../../qml/LyricsView.qml), [`retoma`](../../qml/LyricsView.qml) |
| Barrido, elevación y brillo | [letra.frag](../../shaders/letra.frag), [`glow`](../../qml/LyricsView.qml) |
| Elegir la fuente sin rehacer la letra | [`chooseLyrics`](../../qml/Catalog.qml) |
| Pedir la letra cuando llega la cola | [`defer_lyrics`](../../src/player.rs) |
| Retraso guardado | [`setLyricsDelay`](../../qml/Catalog.qml) |

## Dependencias

- **[reproduccion](reproduccion.md)** (`Player.position`, `Player.seek`): posición y saltar a una
  línea.
- **[catalogo](catalogo.md)** (`Catalog.lyrics`, `Catalog.lyricsTime`): la letra ya convertida y el
  retraso.
- **[personalizacion](personalizacion.md)** (`AppSettings`): las opciones de aspecto.
- **La usan:** [ventana](ventana.md) (el panel y «Sonando»).

## Estado actual

- **Última verificación:** 2026-12-26, la letra con la canción en pausa al abrir la app, y el pie en el panel y en «Sonando»; antes, 2026-12-26, a 0,75× y 1,5×; antes, 2026-12-26, la onda del final sin letra (entrada, rueda, saltos y cierre) con un audio con golpes; el 2026-12-25, el movimiento nuevo (abrir, volver, cambiar de pestaña, de canción, de tamaño y de alineación, minimizar, ocultar y saltar pinchando), la cuenta atrás de los silencios y la lectura con la rueda, medido fotograma a fotograma, y los tres modos, la skin Papel, el romaji y la traducción en capturas con una canción real sonando ([historial](../history/verificacion/letra.md)).
- **Pruebas:** `mod tests` de `src/lyrics.rs` (pausas e intro, LRC con palabras, KRC y YRC,
  romaji y traducción de NetEase y Kugou, créditos, limpieza del título, elección por duración,
  orden de las fuentes).
- **Sin verificar:** el encaje del barrido y de la cuenta atrás con la voz del audio real de
  YouTube; leer con el trackpad (se probó con una rueda simulada); una pantalla de 60 Hz; el
  coste y la fluidez en Linux (controlador de CachyOS) y en Windows.
- **Historial:** [docs/history/verificacion/letra.md](../history/verificacion/letra.md).

## Pendiente

- Decidir con el propietario si «Calidad» pasa a ser el valor por defecto, ahora que cuesta como
  «Equilibrado».
- Lo que queda de CPU es redibujar la ventana entera en cada paso: bajarlo pide no redibujar lo que no
  cambia (Qt Quick no lo hace por zonas).
