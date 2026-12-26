# Historial de verificación · Detalle e inspeccionar

Cómo se verificó esta área, fecha a fecha. Es un registro: las cifras y lo que «no se verificó»
son de cuando se escribieron. El estado actual está en su [ficha](../../areas/detalle.md#estado-actual).

Lo nuevo va arriba: añade una sección `## AAAA-MM-DD · qué se verificó` encima de las anteriores.

## 2026-12-26 · una lista larga se recorre, y la fila señalada no se mueve (rama `feature/letra-viva`)

- «El scroll en las playlists se siente lento» (el propietario). Medido con una playlist de 280 canciones: 8 ms entre fotogramas, sin tirones. Lo lento era el recorrido: 120 px por muesca, unas 73 muescas de punta a punta. Ahora la rueda acelera (`WheelScroll`) y hay barra (`Recorrido`).
- Antes, la fila señalada crecía entera (la duración se iba 8 px) y apartaba a las de su columna, que quedaba descuadrada con la otra.
- Capturas: álbum, playlist, artista arriba y bajando, Escenario focal, categoría de álbumes, «Relacionado» y 1120×720.
- **No se verificó:** con un trackpad ni con una rueda de verdad; arrastrar la barra a mano.

## 2026-12-26 · sugerencias al pie y listas con reglas (rama `feature/letra-viva`)

- Lista corta (botón «Ver canciones») y de 60 (al bajar); añadir dos, un fallo de YouTube Music (la fila vuelve) y «Otras».
- La rueda con muescas movía muy poco la lista del detalle: no llevaba `WheelScroll`. Ahora sí.
- **No se verificó:** con una playlist real.

## 2026-12-24 · las canciones ya no pasan por detrás de la franja

- **Fallo:** la lista empezaba 24 px por encima del borde de abajo de la franja de filtrar (reservaba el hueco
  del halo) y, al bajar, las canciones se veían a través de ella.
- **Cómo:** playlist real de 182 canciones con `--enlace` y la rueda simulada, arriba del todo y bajada.
- **Sin verificar:** ordenar arrastrando con el nuevo hueco (`sitioEn` usa el mismo `huecoArriba`); fichas y
  píldoras con franja.

## 2026-12-24 · marcar varias, ordenar arrastrando y «Seguir»

- **Cómo:** la API falsa y clics simulados; capturas a mitad del arrastre (`draghold`) y al soltar. Detalle en
  [catalogo](catalogo.md).
- **No verificado:** arrastrar en una lista larga hasta el borde con un ratón de verdad.

## 2026-12-24 · franja de filtro y orden, y edición de playlists propias

- **Cómo:** `--section playlists --autoplay --open --filtro a` y una playlist real con `--enlace`, con
  capturas; detalle completo en [catalogo](catalogo.md).
- **No verificado:** la franja con las disposiciones «Número» y «Píldoras».

## 2026-12-23 · Canciones en lista (ADR-33)

- **Cambio:** `PistaFila`, `listTracks`, `portadaThumb` y opción `cancionesDetalle`; `fichasAlbum` y
  `fichasPlaylist` cuentan solo con «Fichas».
- **Cómo:** `cargo build --release` sin avisos, `cargo test` (109/109), `python3 scripts/docs.py check`
  y capturas `--shot` revisadas a ojo, con `HOME` aislado, `MUSICPLAYER_SILENT=1`, sin sesión y el
  ratón simulado (`MUSICPLAYER_DEBUG_CLICK`).
- **Sin verificar:** una playlist propia con sesión (se probó con «Relacionado», que usa la misma lista); el
  teclado de verdad; ventana estrecha; Linux y Windows.

## 2026-12-04 · Hito 2: estilo visual «Píldoras» en detalle de álbumes y playlists

- **Cambio:** `qml/DetailView.qml` separa `pillTracks` de `focalAlbum` y permite elegir `pildoras`
  en `fichasAlbum` y `fichasPlaylist` (`FocalTrackPill` en rejilla compacta de 1–3 columnas junto a
  la carátula clásica, sin el carrusel móvil de `AlbumFocalHero`, y con artista en segunda línea
  para playlists).
- **Cómo:** `cargo build --release` sin avisos y captura `--section albumes --index 3 --autoplay --open --set fichasAlbum pildoras` revisada a ojo.
- **Sin verificar:** playlists con sesión real en modo `pildoras` y navegación por teclado en la
  rejilla de píldoras.

## 2026-12-04 · Fichas tipográficas inteligentes en playlists (`fichasPlaylist = auto`)

- **Cambio:** nuevo modo «Automático» (por defecto) en `fichasPlaylist` (`qml/SettingsSheet.qml` y
  `qml/DetailView.qml`): cuando varias canciones seguidas comparten la misma carátula (`coverKey`),
  solo la primera enseña su portada real y las siguientes pasan a ficha numérica teñida del color
  de ese volumen, muestreado por una única sonda secuencial `runTintProber` (8×8 px, miniaturas de
  60 px descargadas al instante, con armonización en Grafito); en `qml/SongTile.qml`, transición
  suave de `tint`, borde fino `Theme.glassBorder` y cifras tabulares `tnum` en el número grande.
- **Cómo:** `cargo build --release` (0 avisos), `TMPDIR=/tmp cargo test` (88/88 en verde),
  `python3 scripts/docs.py check` y capturas `--shot` aisladas (`HOME` temporal,
  `MUSICPLAYER_SILENT=1`) de Opciones › Vistas (`opciones-vistas-auto.png`), una playlist variada
  (`playlist-auto-inicio.png`) y una playlist pública con volúmenes repetidos
  (`playlist-deltarune-auto.png`).
- **Resultado:** Opciones muestra `Automático | Carátula | Número`; en la playlist variada todas
  conservan su carátula; en la playlist con volúmenes repetidos solo la primera pista de cada
  bloque muestra portada y las siguientes llevan su número grande teñido con el color de ese
  volumen.
- **No verificado:** cambio en caliente entre `Automático`, `Carátula` y `Número` con ratón real,
  armonización en skin Grafito, playlists privadas con sesión, Linux y Windows.

## 2026-12-04 · «Clásica / Escenario focal» solo desde Opciones › Vistas

- **Cambio:** retirado el selector rápido «Clásica / Focal» de la esquina superior derecha de
  `qml/DetailView.qml`; la disposición del álbum (`detalleAlbum`) se elige únicamente en Opciones ›
  Vistas.
- **Cómo:** `cargo build --release` (0 avisos), `TMPDIR=/tmp cargo test` (88/88 en verde),
  `python3 scripts/docs.py check` y capturas `--shot` aisladas (`HOME` temporal,
  `MUSICPLAYER_SILENT=1`) de `--section albumes --index 3 --autoplay --open`
  (`album-clasica-limpia.png`) y `--settings-cat vistas` (`opciones-vistas-fijas.png`).
- **Resultado:** el detalle de álbum en Clásica queda limpio arriba a la derecha (sin selector) y
  la fila «Detalle de un álbum» (`Clásica` / `Escenario focal`) sigue accesible en Opciones › Vistas.
- **No verificado:** alternancia interactiva desde Opciones con un álbum abierto detrás, Linux y
  Windows.

## 2026-12-04 · Opción «Escenario focal» en el detalle de álbumes

- **Cambio:** nueva cabecera `qml/AlbumFocalHero.qml` (anillo polar GPU `shaders/orbita.frag.qsb`,
  carátula protagonista con botón de reproducir/pausar y «latido», tarjetas satélite 2.5D de pista
  anterior y siguiente y paralaje en `scrollY`); opción `detalleAlbum` (`clasica` por defecto /
  `focal`) en `qml/SettingsSheet.qml` y selector rápido «Clásica / Focal» arriba a la derecha en
  `qml/DetailView.qml` (solo en álbumes), junto con la rejilla compacta de píldoras
  `FocalTrackPill` en 3–4 columnas bajo el anillo.
- **Cómo:** `cargo build --release` (0 avisos), `TMPDIR=/tmp cargo test` (88 pruebas en verde),
  `python3 scripts/docs.py check` y capturas `--shot` aisladas (`HOME` temporal,
  `MUSICPLAYER_SILENT=1`) de un single (`--index 0`), un álbum de 12 canciones (`--index 2`) en
  `Escenario focal`, un álbum de 23 canciones en `Clásica` con el selector rápido y Opciones ›
  Vistas desplazada a la fila «Detalle de un álbum».
- **Resultado:** en el álbum de 12 canciones se ven sin solapes el anillo polar, la carátula con
  botón de reproducción, las dos tarjetas satélite 2.5D (Anterior #12 / Siguiente #2), las acciones
  (Reproducir, Aleatorio, Inspeccionar) y las 12 pistas en 4 columnas con la elegida marcada; en
  `Clásica` la vista original y el selector superior conviven sin cortes; la fila nueva se lee bien
  en Opciones › Vistas.
- **No verificado:** cambio en caliente con el ratón entre Clásica y Focal, reproducción y latido
  en vivo, abanico del anillo bajo el puntero, navegación con flechas en la rejilla compacta,
  ventanas estrechas, Linux, Windows y la app empaquetada.

## 2026-12-04 · El aro de la ficha elegida ya no tapa el título

- **Cambio:** `qml/SongTile.qml` pone el título en `side + reach + 4` (`reach` =
  `Theme.selectReach(side, Theme.chosenTileScale)`: escala, aro blanco y prisma); `qml/DetailView.qml`
  calcula `tileGap` (entre fichas y, ahora también, entre filas) con ese alcance y el de una vecina
  bajo el ratón, y baja la primera fila de un artista `tileReach`.
- **Cómo:** capturas `--shot` en release (`HOME` temporal, `MUSICPLAYER_SILENT=1`, `prisma:
  siempre`) de una playlist de Inicio con `--autoplay --open`: la primera ficha elegida y la
  ficha 11 elegida con un clic simulado.
- **Resultado:** el título («Hallelujah», «All I Want for Chri…») queda entero bajo el prisma, sin
  solapes con las fichas vecinas ni con la fila de arriba o de abajo, y sin cortes arriba ni a los
  lados.
- **No verificado:** un álbum con el número en grande, la cuadrícula de un artista bajo «Órbita»,
  una ventana estrecha, Linux y Windows.

## 2026-12-04 · Cabecera «Órbita» («Escenario Vivo» con `shaders/orbita.frag.qsb`) y `DetailView`

- **Cambio:** sustitución de la `Shape`/`CurveRenderer` de `ArtistHero.qml` por el sombreador polar
  GPU `shaders/orbita.frag` (compilado con `scripts/shaders.sh` y registrado en `build.rs`) con
  168 rayas nítidas, abanico polar y color dual hacia la canción satélite enfocada (`satProbe`),
  respiración suave a ~15 Hz solo mientras suena música, halo y «latido» interactivo en la foto,
  jerarquía orbital con micro-inclinación 2.5D y paralaje en 3 planos (`scrollY`); `ColorAnimation`
  suave en `DetailView.tint`, escala `0,985 → 1` y elevación en hover de `ZoneCard`.
- **Cómo:** `cargo build --release` sin avisos, `TMPDIR=/tmp cargo test --release` (81/81 en verde),
  `python3 scripts/docs.py check` y 3 capturas `--shot` en release (`HOME` temporal,
  `MUSICPLAYER_SILENT=1`) sobre el artista real `YOASOBI`: reposo (`artista-orbita-vidrio.png`),
  hover simulado sobre el satélite #1 `アイドル` (`artista-orbita-hover.png`) y scroll `--detail-at
  260` (`artista-orbita-scroll.png`).
- **Resultado:** las 168 rayas renderizan nítidas sin artefactos, el abanico polar y la mezcla de
  color hacia `アイドル` + jerarquía orbital (atenuación de las otras dos tarjetas y halo) y el
  paralaje en 3 planos funcionan sin errores ni avisos de QML.
- **No verificado:** respiración en vivo mientras suena música sobre la página del artista, latido
  interactivo al pulsar la foto con ratón real, artista en skins Grafito/Neón/Medianoche, Linux y
  Windows.

## 2026-12-04 · Decorados por zonas (rama `t3/decorados-por-zona`)

- **Cambio:** Colofón «Fin del álbum» (S9), columna libre de un EP (S10), marca de categoría (S17) y guardián de la Órbita en ventanas anchas (S11).
- **Cómo y resultado:** capturas `--shot` en release con `HOME` temporal; detalle en el
  [historial de personalizacion](personalizacion.md) y [ADR-29](../../decisions/ADR-29-decorados-en-carpeta.md).
- **No verificado:** Linux, Windows, con sesión y los gestos temporales (ver personalizacion).

## 2026-12-04 · Entrada/salida de `DetailView`, tacto en fichas y tarjetas de `ArtistHero`

- **Cambio:** entrada y salida suave de `DetailView` (`opacity` + `Translate y: 10 → 0`, salida más
  rápida en `Theme.animExit` conservando `lastDetail`); respuesta `pressed` en `SongTile` y
  `ZoneCard`; hover/press limpio en las tres tarjetas de `ArtistHero` manteniendo el anillo
  estático ([ADR-26](../../decisions/ADR-26-movimiento-interaccion-y-microinteracciones.md)).
- **Cómo:** `cargo build --release`, `python3 scripts/docs.py check` y captura `--shot` de
  `--related dQw4w9WgXcQ` en release (`HOME` temporal, `MUSICPLAYER_SILENT=1`).
- **Resultado:** cuadrícula `SongTile`, `PillButton` y carrusel de listas sin cortes ni errores de
  QML.
- **No verificado:** captura directa de `ArtistHero` con un artista (se validó la compilación y el
  QML); animación de apertura/cierre y `pressed` interactivo en vivo; Linux y Windows.

## 2026-11-21 · Halo sin recortar; `fichasAlbum` y `fichasPlaylist` (en `master`)

- **Fallo:** el halo de una ficha bajo el ratón se cortaba en la fila de arriba y en los extremos
  (la lista recorta y solo dejaba ~13 px).
- **Cambio:** `glowRoom` (36 px) alrededor de la cuadrícula; junto a la carátula la lista empieza
  36 px antes y llega al borde. La opción `fichas` se separa en `fichasAlbum` (número por defecto) y
  `fichasPlaylist` (carátula por defecto), por petición del propietario.
- **Cómo:** `--shot` (release, `HOME` de pruebas) con el ratón simulado (`wheel` de 0 muescas)
  sobre la ficha 7 (arriba a la derecha) y la 22 (abajo a la izquierda) de la playlist «UN VERANO
  SIN TI»; el álbum «Un Verano Sin Ti» abierto desde la discografía de Bad Bunny; Explorar con
  álbumes y con canciones.
- **Resultado:** halos enteros; el álbum, con números; la playlist, con carátulas; el Muro de
  Explorar donde estaba.
- **No verificado:** el ratón de verdad; Linux.

## 2026-11-21 · Canciones en cuadrícula y opción `fichas` (en `master`)

- **Cambio:** la lista de canciones del detalle pasa a ser una cuadrícula de fichas pequeñas
  (`SongTile`, ~110 px, título debajo) en filas de una `ListView`. El artista la tiene bajo
  «Órbita», a todo el ancho; álbumes y playlists, a la derecha de su carátula. Opción `fichas`:
  número en grande sobre el color de la carátula (por defecto) o carátula con el número en la
  esquina. Flechas izquierda y derecha. La rueda con `WheelScroll`.
- **Cómo:** `--shot` (release, `HOME` de pruebas, `MUSICPLAYER_SILENT=1`): Bad Bunny por
  `--search … --autoplay --open` (arriba, y con 3 muescas de rueda simulada: baja 360 px); su
  playlist «UN VERANO SIN TI» abierta con un clic simulado en los dos modos de `fichas`; un
  single de Inicio (Lomos, `--index 8`); categorías de Explorar con canciones y con álbumes.
- **Resultado:** 12 columnas en el artista y 7 junto a la carátula (1440 px); números del 1 al 23
  sobre el color de la carátula, o carátulas con el número; sin avisos de QML.
- **No verificado:** teclado y ratón de verdad; ventana estrecha; Linux; un álbum de verdad con
  muchas pistas.

## 2026-11-21 · Categoría de Explorar con el Muro de Inicio (en `master`)

- **Cambio:** una categoría de Explorar con álbumes o listas se recorre con `MuroView` (un clic
  elige con aro y brillo, el nombre sale abajo, el doble la abre; o lo que diga la opción `clic`).
- **Cómo:** `--shot` (release, `HOME` de pruebas, `explorarFuente` = `youtube`) con `--section
  explorar --index 1 --autoplay --open`, en «Doble clic» y en «Un clic» con el ratón sobre la
  segunda carátula (`MUSICPLAYER_DEBUG_CLICK` con `wheel` de 0 pasos).
- **Resultado:** la primera elegida con su aro entero; con «Un clic», el nombre de abajo es el de
  la carátula bajo el ratón.
- **No verificado:** abrir un álbum con el clic de verdad; las flechas del teclado en la cuadrícula.

## 2026-11-21 · Interfaz unificada: `TrackRow`, opción `clic` y «Volver» de Inspeccionar (en `master`)

- **Cambio:** filas con `TrackRow` (56 px, la que suena con título en acento y ▸, la elegida en
  vidrio claro); un clic elige o hace sonar según `clic`; título del álbum `fontTitle`, nombre del
  artista `fontDisplay`; discografía con artistas en círculo; Inspeccionar con el botón «Volver»
  arriba a la izquierda en lugar de la píldora «Salir Esc»
  ([ADR-23](../../decisions/ADR-23-sistema-de-diseno-medidas-y-piezas-comunes.md)).
- **Cómo:** 29 capturas con `--shot` (release, `HOME` de pruebas, `MUSICPLAYER_SILENT=1`, macOS Retina 1440×900, sin sesión), revisadas a ojo, sin errores de QML en la salida: detalle de Recomendados (Vidrio y Grafito), artista «Aimer», Relacionado e
  Inspeccionar (`--inspect open`).
- **Resultado:** la primera fila sale elegida en vidrio claro; Grafito redondea apenas la carátula.
- **No verificado:** el clic y el doble clic con el ratón de verdad en las dos opciones de `clic`.

## 2026-11-21 · Categorías de Explorar como detalle (en `master`)

- **Cambio:** `DetailView.zona` (`kind` "zona"): canciones en la lista con Reproducir y Aleatorio,
  o los elementos en una cuadrícula que llena el ancho; sin inspeccionar. Las tarjetas de las
  tiras y de la cuadrícula son un componente (`ZoneCard`).
- **Verificado:** capturas de «Recomendados» (lista de 20) y de «Álbumes y singles nuevos»
  (24 álbumes en 5 columnas), y de «Relacionado» bajado hasta sus tiras (sin cambios a la vista).
- **No verificado:** la cuadrícula con la rueda de verdad, en una ventana estrecha y en Linux.

## 2026-11-21 · Página «Relacionado» (en `master`)

- **Cambio:** `DetailView.related`: título «También te puede interesar» sobre las canciones y sin
  el botón de inspeccionar.
- **Verificado:** capturas desde el clic derecho en la primera tarjeta de Inicio (cabecera,
  canciones, Reproducir y Aleatorio) y con `--related 3qmkPx8R--Y --detail-at 3000` (los tres
  carruseles).
- **No verificado:** abrir una lista o un artista desde sus carruseles; Linux.

## 2026-11-18 · Vista de artista «Órbita» (rama `feature/artista-y-ecualizador`)

- **Cambio:** `ArtistHero.qml` (foto, anillo de rayas del color de la foto y tres canciones
  flotando); con un artista, la lista ocupa todo el ancho, lleva la cabecera y sus filas van
  centradas (`inset`); fuera la máscara circular de la carátula (ya no hace falta); argumento
  `--detail-at` de depuración.
- **Verificado:** capturas de Luis Fonsi y Daddy Yankee (el anillo cambia de color con la foto),
  bajando 700 px (canciones) y hasta el final (discografía); un álbum sigue igual; pulsar la
  primera tarjeta deja `sonando true` con las 50 canciones en la cola. Memoria igual con y sin la
  cabecera (290 / 287–290 MB).
- **No verificado:** ventana estrecha; Linux; rueda o trackpad reales.

## Hasta el 2026-11-15

Las verificaciones de antes de la estructura por áreas no se apuntaron por área: lo que quedó
escrito está en el [changelog técnico](../CHANGELOG-TECNICO.md) y en la historia de git.
