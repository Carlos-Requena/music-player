# Historial de verificación · Vistas de las secciones

Cómo se verificó esta área, fecha a fecha. Es un registro: las cifras y lo que «no se verificó»
son de cuando se escribieron. El estado actual está en su [ficha](../../areas/vistas.md#estado-actual).

Lo nuevo va arriba: añade una sección `## AAAA-MM-DD · qué se verificó` encima de las anteriores.

## 2026-12-26 · detalles del repaso (rama `feature/letra-viva`)

- Baldas decía «Abrir» con el icono de reproducir: ahora «Reproducir» y «Abrir», como la Mesa de luz.
- La Mesa de luz escribía `root is not defined` al abrir una lista: esa vista ya no existía al pedir el foco.
- El propietario prefiere las carátulas sin nombre hasta pasar el ratón: se queda así.

## 2026-12-26 · ordenar Inicio sin perder el sitio (rama `feature/letra-viva`)

- Con Inicio bajado con la rueda: bajar «Últimos lanzamientos», ocultarla y deshacerlo; la vista se queda y la fila movida
  sigue a la vista. Con ocho accesos y arriba del todo, ocultar la primera la deja arriba.
- **No se verificó:** subir una fila, ni cambiar de sección justo después de ordenar.

## 2026-12-26 · lo tuyo en Inicio (rama `feature/letra-viva`)

- **Accesos:** ocho, uno y ninguno; arrastrar, `Alt+→`, flechas, `Intro`, doble clic, fijar una mezcla, el noveno (avisa) y un valor ilegible
  (sigue igual en el archivo).
- **Filas**, con la respuesta real de Inicio guardada: subir desde el rótulo, ocultar, y la lista de Opciones en tres idiomas. En las tres respuestas
  (español, inglés, japonés) la clase de cada fila es la misma y `shelfId` no.
- **Medida** (Mac, release, 96 muescas de rueda en 8 s, dos veces): sin accesos, 1,27 y 1,31 s de CPU y 334 y 331 MB; con ocho, 1,46 y
  1,71 s y 337 y 339 MB. En reposo, 0,03 s en 8 s con y sin ellos. No se comparó con la versión sin esta función.
- **No se verificó:** Inicio con la cuenta del propietario (más filas, «Vuelve a escucharlo»), Windows ni Linux.

## 2026-12-24 · el disco de la Mesa viaja con su carátula

- **Fallo:** al pulsar otra carátula (o arrastrar), la elegida se iba y el disco se quedaba en el centro: era
  una pieza de la mesa, no de la carta, y se guardaba con su propio muelle.
- **Cómo:** `MUSICPLAYER_DEBUG_CLICK="1070,420,left,6000"` en Álbumes con `--delay` entre 6040 y 6300, antes y
  después: capturas a mitad del movimiento.
- **Sin verificar:** Playlists con sesión (misma vista); abrir y cerrar un álbum mirando el disco.

## 2026-12-23 · Muro, Explorar y Mesa de luz de «Vuelo» (ADR-33)

- **Cambio:** `MuroView` con `CartaViva`, `heroCount` y bordes que se hunden; `CategoriasView` en mosaico
  (`sitios`); `MesaView` con foto señalada, disco, Reproducir y Abrir, y lupa. Baldas, Lomos y Cubeta
  no cambian: terminan por encima de la cápsula.
- **Cómo:** `cargo build --release` sin avisos, `cargo test` (109/109), `python3 scripts/docs.py check`
  y capturas `--shot` revisadas a ojo, con `HOME` aislado, `MUSICPLAYER_SILENT=1`, sin sesión y el
  ratón simulado (`MUSICPLAYER_DEBUG_CLICK`).
- **Sin verificar:** Playlists con sesión; las flechas en la fila de la protagonista con el teclado de verdad;
  carátulas pequeñas y grandes con protagonista; Linux y Windows.

## 2026-12-04 · Hito 2: Mesa de luz como vista por defecto de Álbumes y Playlists

- **Cambio:** `FIXED_VIEWS` en `src/settings.rs` y el `fallback` de `vistaColecciones` en
  `qml/SettingsSheet.qml` pasan a `mesa` (Mesa de luz) como valor por defecto para Álbumes y
  Playlists, conservando Baldas y Lomos en Opciones › Vistas.
- **Cómo:** `cargo build --release` sin avisos, `TMPDIR=/tmp cargo test` (95/95) y captura
  `--section albumes --index 3` en `HOME` aislado (`vista mesa`, revisada a ojo).
- **Sin verificar:** Playlists con sesión real sin preferencia previa guardada.

## 2026-12-04 · Nueva vista «Pared de baldas» (`BaldasView.qml`) y selector en Opciones (`vistaColecciones`)

- **Cambio:** nueva vista `qml/BaldasView.qml` registrada en `build.rs`, `qml/SectionView.qml`,
  `qml/Catalog.qml`, `src/settings.rs` y `qml/SettingsSheet.qml` (`vistaColecciones`: `Lomos |
  Baldas | Mesa de luz`, con `Baldas` por defecto). Separa el atril protagonista a la izquierda
  (carátula de hasta 340 px con halo ambiental, título, subtítulo, «Abrir» e «Inspeccionar») de la
  pared de hasta tres baldas iluminadas de lomos 3D a la derecha, para que al elegir cualquier
  disco jamás se tape ni bloquee ningún otro lomo; los colores de los lomos y de la regleta
  comparten la caché persistente `<caché>/musicplayer/tintes.json` (`AppSettings.tintes`).
- **Cómo:** `cargo build --release` (0 avisos), `TMPDIR=/tmp cargo test` (92/92 en verde),
  `python3 scripts/docs.py index && python3 scripts/docs.py check` y capturas `--shot` aisladas
  (`HOME` temporal, `MUSICPLAYER_SILENT=1`) de Álbumes en `Baldas` (`--index 0` y `--index 27` con
  caché compartida) y Opciones › Vistas (`Lomos | Baldas | Mesa de luz`).
- **Resultado:** los 60 álbumes se ven de golpe en tres baldas con volumen 3D, reflejo en cada
  balda y luz difusa bajo el lomo elegido; al elegir un disco su lomo se eleva y separa 5 px a sus
  contiguos mientras la portada luce en grande a la izquierda sin tapar nada; la regleta inferior se
  colorea al instante desde `tintes.json`.
- **No verificado:** navegación con `↑`/`↓`/`←`/`→` y desplazamiento horizontal con colecciones de
  más de 90 álbumes, Playlists con sesión y pocas listas (1–2 baldas), ventanas estrechas
  (`1120×720`), skin Grafito, Linux, Windows y app empaquetada.

## 2026-12-04 · «Vista de Álbumes y Playlists» en Opciones (`Lomos` por defecto / `Mesa de luz`)

- **Cambio:** nueva opción `vistaColecciones` en `qml/SettingsSheet.qml` (Opciones › Vistas) y
  `src/settings.rs` (`FIXED_VIEWS` vuelve a poner `lomos` en Playlists y Álbumes por defecto;
  `vista()` lee `vistaColecciones` para alternar entre `lomos` y `mesa`). Inicio, Explorar, Me
  gusta, Historial y Búsqueda siguen fijas en Muro sin selector superior ni tecla `V`.
- **Cómo:** `cargo build --release` (0 avisos), `TMPDIR=/tmp cargo test` (92/92 en verde),
  `python3 scripts/docs.py index && python3 scripts/docs.py check` y capturas `--shot` aisladas
  (`HOME` temporal, `MUSICPLAYER_SILENT=1`) de Álbumes (arrancando en `Lomos`) y Opciones › Vistas.
- **Resultado:** Álbumes arranca en `Lomos` sin selector en la esquina superior derecha; Opciones ›
  Vistas muestra la fila «Vista de Álbumes y Playlists» (`Lomos` | `Mesa de luz`).
- **No verificado:** conmutación en caliente con clic real entre Lomos y Mesa de luz desde Opciones,
  Playlists con sesión, Linux y Windows.

## 2026-12-04 · «Mesa de luz» aireada, sin tapar a las vecinas, y regleta con caché de tintes

- **Cambio:** en `qml/MesaView.qml`, la elegida ya no tapa a sus vecinas ni las cartas se montan
  (captura del propietario): cartas al tresbolillo (`colW` = 1,36 cartas, `rowR`), un claro continuo
  alrededor de la elegida (`clearing`, `slotX`), giro leve (±7°), mesa a 40°, esquinas de
  `Theme.coverRadius` en carta, sombra, brillo, velo y canto (antes un recuadro cuadrado con filo
  blanco), velo y anticipación de inclinación por distancia (`nearness`) y halo con
  `Theme.animColor`. Tintes de la regleta en `src/tintes.rs` (memoria de sesión +
  `<caché>/musicplayer/tintes.json`, escritura atómica agrupada en un hilo, tope de 2000, clave sin
  tamaño), expuestos con `AppSettings.tintes` y `AppSettings.guardarTinte`.
- **Cómo:** `cargo build --release` (0 avisos), `TMPDIR=/tmp cargo test` (4 pruebas nuevas de
  tintes), `python3 scripts/docs.py check`; capturas `--shot` con `HOME` temporal y
  `MUSICPLAYER_SILENT=1`: Álbumes `--index 0` y `--index 3`, `--step 1` capturado a 40 ms y 110 ms
  del paso, y dos arranques con el mismo `HOME` comparados con uno sin caché a 1,2 s.
- **Resultado:** la anterior y la siguiente se ven enteras a los lados con aire; durante el paso las
  dos cartas que se cruzan no se tocan; `tintes.json` se escribe en
  `<HOME>/Library/Caches/musicplayer/` y, con él, la regleta sale completa a 1,2 s (sin él, solo 4
  colores). YouTube cambia las URL de algunas miniaturas entre arranques: esas se vuelven a medir.
- **No verificado:** el movimiento real con flechas mantenidas, rueda y arrastre (solo capturas
  fijas); Playlists con sesión; ventanas estrechas; Linux y Windows; memoria medida.

## 2026-12-04 · Vistas fijas por sección y «Mesa de luz» centrada en vertical

- **Cambio:** vistas fijadas en `FIXED_VIEWS` de `src/settings.rs` (Muro en Inicio/Explorar/
  Me gusta/Historial/Búsqueda; Mesa de luz en Playlists/Álbumes; `set_vista` queda solo en memoria
  para pruebas `--set-vista` sin pisar `settings.json`); retirados `ViewSwitcher`, el atajo `V` en
  `qml/Main.qml` y el bloque «Vista de cada sección» en `qml/SettingsSheet.qml`; en
  `qml/MesaView.qml`, el bloque completo (mesa + título + regleta) se centra en vertical (`topY`,
  `chosenSide` hasta 420 px proporcional al alto útil, `eyeY` relativo a `centerY` y filas
  ajustadas para no tocar el título).
- **Cómo:** `cargo build --release` (0 avisos), `TMPDIR=/tmp cargo test` (88/88 en verde),
  `python3 scripts/docs.py check` y capturas `--shot` aisladas (`HOME` temporal,
  `MUSICPLAYER_SILENT=1`) de `--section albumes --index 3` (`mesa-centrada.png`) y
  `--settings-cat vistas` (`opciones-vistas-fijas.png`).
- **Resultado:** en Mesa de luz el conjunto queda centrado con aire equilibrado arriba y abajo, la
  carátula elegida más protagonista, ninguna foto de la mesa toca el título y arriba a la derecha
  solo queda el botón de cuenta; Opciones › Vistas muestra directamente «Disposición» sin filas de
  cambio de vista.
- **No verificado:** Playlists con `CategoryBar` y sesión real, ventanas estrechas (1120×720),
  Linux, Windows y la app empaquetada.

## 2026-12-04 · Vista «Mesa de luz» con regleta de colores

- **Cambio:** nueva vista `qml/MesaView.qml` (proyección 3D por carta con `cardMatrix`, anillo fijo
  de cartas `ring`, halo cromático, filo prismático opcional, decorado S7 en `estanterias`, arrastre
  táctil/ratón y regleta de colores `regleta` alimentada por una sonda secuencial `prober` a 60 px);
  registrada en `build.rs`, `qml/SectionView.qml`, `qml/ViewSwitcher.qml` (`Theme.iconMesa`),
  `qml/Catalog.qml`, `qml/Main.qml` (`cycleView`) y `src/settings.rs` (`DEFAULT_VIEWS`: por defecto
  en Playlists y Álbumes); ancho del selector en `qml/SettingsSheet.qml` ajustado a las 4 vistas.
- **Cómo:** `cargo build --release` (0 avisos), `TMPDIR=/tmp cargo test` (88 pruebas en verde),
  `python3 scripts/docs.py check` y capturas `--shot` aisladas (`HOME` temporal,
  `MUSICPLAYER_SILENT=1`) de `--section albumes --index 3` y `--settings-cat vistas`.
- **Resultado:** la vista «Mesa de luz» arranca por defecto en Álbumes con las fotos esparcidas en
  dos filas en perspectiva, la elegida levantada al frente con halo, la regleta pintando los colores
  muestreados y el cuarto icono activo en `ViewSwitcher`; las cuatro vistas caben sin recortes en
  Opciones › Vistas.
- **No verificado:** interacción real arrastrando con ratón/trackpad o teclado sobre la mesa y la
  regleta, Playlists con sesión real y categorías, ventanas estrechas, Linux, Windows y la app
  empaquetada.

## 2026-12-04 · La elegida del Muro ya no pisa a sus vecinas

- **Cambio:** en `qml/MuroView.qml`, el hueco entre carátulas y entre filas (`gap`), el espacio
  bajo la etiqueta de zona, `topMargin`/`bottomMargin` y el borde lateral (`pad`) salen de lo que
  sobresale la elegida (`Theme.selectReach(roughTile, Theme.chosenScale)`) más lo que crece una
  vecina bajo el ratón (`Theme.litReach`). La escala (×1,12), el aro blanco, el prisma y la
  atenuación del resto no cambian. El aro y el prisma usan `Theme.ringGap`.
- **Cómo:** capturas `--shot` en release (`HOME` temporal, `MUSICPLAYER_SILENT=1`, `prisma:
  siempre`) de Inicio con la elegida en una carátula interior (clic simulado) en 6, 4 (`grandes`) y
  8 (`pequenas`) columnas, y con la primera columna elegida.
- **Resultado:** el aro exterior (prisma) queda con aire limpio respecto a las vecinas, la fila de
  arriba/abajo y la etiqueta de zona en los tres tamaños; la primera columna no se corta.
- **No verificado:** una categoría de Explorar abierta (medio margen), Linux, Windows, una ventana
  estrecha, el brillo de una vecina con el ratón de verdad junto a la elegida.

## 2026-12-04 · Deslizamiento direccional, fundido de foco/halo, 2.5D en Explorar y `reducedMotion` en Lomos

- **Cambio:** deslizamiento direccional (`±Theme.shiftS` en `Theme.animFast`) en `SectionView`;
  fundido suave del aro de foco (`opacity`) y del halo `RectangularShadow` en `MuroView`;
  micro-inclinación 2.5D GPU y fundido del aro en `CategoriasView`; respeto de
  `Theme.reducedMotion`, `Theme.animMove`/`Theme.easeOutCurve`, acumulación de rueda y `tnum` en
  `LomosView`.
- **Cómo:** `cargo build --release`, `python3 scripts/docs.py check` y capturas `--shot` en release
  (`HOME` temporal, `MUSICPLAYER_SILENT=1`) de Inicio (`inicio-reproduciendo-vidrio.png`) y Explorar
  (`explorar-categorias-vidrio.png`).
- **Resultado:** Muro y Categorías limpios, sin cortes ni avisos de QML.
- **No verificado:** micro-inclinación 2.5D interactiva con ratón real sobre tarjetas de Explorar;
  desplazamiento en vivo de `LomosView` con rueda física y `movimiento: reducido`; Linux y Windows.

## 2026-12-04 · Decorados por zonas (rama `t3/decorados-por-zona`)

- **Cambio:** Fin del Muro con la figura entera y «Volver arriba» (S23), halo prismático de la elegida (M3), telón de Lomos y halo del suelo (S7), cartel de Cubeta (S8) y filo de «Recomendados» (S17).
- **Cómo y resultado:** capturas `--shot` en release con `HOME` temporal; detalle en el
  [historial de personalizacion](personalizacion.md) y [ADR-29](../../decisions/ADR-29-decorados-en-carpeta.md).
- **No verificado:** Linux, Windows, con sesión y los gestos temporales (ver personalizacion).

## 2026-12-04 · Micro-fundido en `SectionView`, tacto en Muro/Categorías y `scale` GPU en Cubeta

- **Cambio:** micro-fundido de entrada de 140 ms en `SectionView` (omitido en `reducedMotion`);
  compresión `pressed` y fundido de `opacity` del brillo en `MuroView` y `CategoriasView`;
  sustitución de `Behavior on width` por `scale` con `transformOrigin: Item.Top` y cifras tabulares
  `tnum` en el contador de `CubetaView` ([ADR-26](../../decisions/ADR-26-movimiento-interaccion-y-microinteracciones.md)).
- **Cómo:** `cargo build --release`, `python3 scripts/docs.py check` y capturas `--shot` en release
  (`HOME` temporal, `MUSICPLAYER_SILENT=1`) de Inicio en Muro y en Cubeta con `--set movimiento
  reducido`.
- **Resultado:** Muro y Cubeta (discos apilados centrados y contador «1 de 40») se ven idénticos
  en reposo y sin errores de QML.
- **No verificado:** compresión táctil `pressed` con ratón real; transición al cambiar de sección o
  pasar discos en Cubeta en movimiento real; `CategoriasView` en captura aparte; Linux y Windows.

## 2026-11-21 · Fila de arriba sin recortar en una categoría de Explorar, y rueda (en `master`)

- **Fallo:** en una categoría de Explorar con álbumes (el Muro sin etiqueta encima), la carátula
  elegida de la primera fila crecía y su aro se cortaba con el borde de arriba.
- **Cambio:** `topMargin` de `MuroView` con el hueco de crecer si la primera fila no lleva
  etiqueta. `WheelScroll` en el Muro y en `CategoriasView` (120 px por muesca).
- **Cómo:** `--shot` (release, `HOME` de pruebas, `explorarFuente` = `youtube`) con `--section
  explorar --index 1 --autoplay --open`: «Álbumes y singles nuevos» con la primera elegida.
- **Resultado:** el aro se ve entero.
- **No verificado:** el ratón de verdad; Linux.

## 2026-11-21 · Opción `clic` en el Muro (en `master`)

- **Cambio:** con «Un clic», un clic en el Muro abre o hace sonar, y el nombre de abajo sigue a la
  carátula bajo el ratón (`hoverItem`); con «Doble clic», como estaba.
- **Cómo:** `--shot --section inicio` con `clic` = `uno` y el ratón sobre la tercera carátula
  (`MUSICPLAYER_DEBUG_CLICK="500,350,wheel,6000,0"`).
- **Resultado:** abajo sale «pa ti toa <3» (la del ratón) mientras el aro sigue en la primera.
- **No verificado:** el clic de verdad; Lomos y Cubeta no cambian con la opción.

## 2026-11-21 · Interfaz unificada: sin cabecera, esquinas y aro del teclado (en `master`)

- **Cambio:** Lomos y Cubeta sin rótulo de sección; nombre de lo enfocado con `FocusedCaption` en
  Muro, Lomos y Cubeta; etiquetas con `SectionLabel`; margen común; carátulas con la opción
  `esquinas` (artistas en círculo); en Explorar, aro blanco en la tarjeta del teclado y brillo
  solo del ratón; la etiqueta de zona del Muro deja sitio a la carátula elegida; el frontal de
  Cubeta toma el fondo de la skin ([ADR-23](../../decisions/ADR-23-sistema-de-diseno-medidas-y-piezas-comunes.md)).
- **Cómo:** 29 capturas con `--shot` (release, `HOME` de pruebas, `MUSICPLAYER_SILENT=1`, macOS Retina 1440×900, sin sesión), revisadas a ojo, sin errores de QML en la salida: Inicio (Muro, Lomos, Cubeta), Explorar, Álbumes, búsqueda «Aimer», esquinas
  cuadradas, Neón. Memoria: ver la ficha de [interfaz-comun](../../areas/interfaz-comun.md).
- **Resultado:** la etiqueta de zona ya no se pisa con el aro; la barra de Lomos muestra la
  posición a la izquierda; los resultados de artistas salen en círculo.
- **No verificado:** el aro de Explorar con el teclado de verdad; Me gusta e Historial con sesión;
  Linux.

## 2026-11-21 · Brillo al pasar el ratón en el Muro y opción `brillo` (en `master`)

- **Cambio:** el Muro (Inicio y las demás secciones en Muro) hace crecer y brillar la carátula bajo
  el ratón con el color de su carátula, como las tarjetas de Explorar; halo y sonda solo en esa
  carátula (`Loader`). Opción `brillo` en Opciones › Vistas para desactivarlo en las dos vistas.
  `Theme.hoverGlow` y `Theme.glow` (el color, compartido).
- **Verificado** (release, `HOME` de pruebas, Retina): Inicio con el ratón sobre la tercera carátula
  (`wheel` de 0 pasos): crece y brilla en tono cálido; con `brillo` = `no`, la misma prueba no
  cambia nada, y Explorar tampoco. Fila nueva en Opciones › Vistas. `cargo test` en verde.
- **No verificado:** el brillo del foco del teclado (en estas capturas la ventana de prueba no
  quedó activa: tampoco sale con el brillo activado, así que no es la opción); el ratón de verdad;
  Me gusta, Historial y Búsqueda (mismo componente); CPU al pasar el ratón deprisa por el Muro;
  Linux.

## 2026-11-21 · Explorar por categorías (en `master`)

- **Cambio:** `qml/CategoriasView.qml`: Explorar en Muro muestra una tarjeta por zona («Portada con
  rótulo», elegida entre tres), con 40 px entre tarjetas, brillo del color de la carátula al pasar
  el ratón o con el foco, y clic para abrirla como detalle. `SectionView` la monta para Explorar en
  Muro ([ADR-22](../../decisions/ADR-22-explorar-por-categorias-con-recomendados.md)).
- **Verificado** (release, `HOME` de pruebas con `explorarFuente` = `youtube`, ventana Retina
  1440×900): capturas de Explorar (Recomendados primera, enfocada y brillando), del brillo al
  mover el ratón a la tercera tarjeta (`MUSICPLAYER_DEBUG_CLICK` con `wheel` de 0 pasos: brilla
  esa y se apaga la enfocada) y de un clic en la primera y en la segunda. Una `TintProbe` asomaba
  por la esquina redondeada de cada tarjeta y el nombre largo se cortaba: corregidos (trampa nueva).
  Memoria a los 30 s (`phys_footprint`): Explorar 200 MB, Inicio en Muro 400 MB.
- **No verificado:** el ratón de verdad; 5 tarjetas (ListenBrainz con usuario); otras skins;
  Linux.

## 2026-11-17 · Lomos con anillo de cajas y reflejo por sombreador; Muro en una lista (rama `perf/letra`)

- **Cambio:** Lomos crea un anillo fijo de cajas (`ring`) en vez de una por elemento, pide la
  carátula a 544 px solo cerca del centro (226 px en las demás) y el reflejo es un sombreador
  (`shaders/reflejo.frag`) en vez de una capa con máscara. El Muro es una `ListView` que solo crea
  las filas cercanas. Muro y Lomos avisan del elemento bajo el puntero (`hinted`).
- **Verificado:** memoria en Álbumes (Lomos, `--index 5`), dos pasadas: 222–226 MB → 205–207 MB.
  Capturas de Lomos (reflejos y halo como antes) y del Muro desplazado con la rueda. El Muro salía
  pegado al borde: corregido con `leftMargin` (trampa nueva).
- **Medidas anteriores** (de la ficha): Álbumes en Lomos ~290 MB y los reflejos de las cajas
  visibles ~7 MB (2026-11-13, M4 Pro, release; otro método, con la caché de secciones).
- **No verificado:** recorrer Lomos deprisa a la vista (la caja que cambia de elemento en el
  extremo); las teclas del Muro con filas que aún no existen; Linux (el sombreador, con Vulkan).

## 2026-11-16 · Barra para recorrer Lomos

- **Cambio:** barra `1 —●— N` bajo el título de la elegida en Lomos (rama `feature/rediseno`).
- **Verificado:** captura de Inicio en Lomos con `--index 3` (`HOME` de pruebas, release): la barra
  sale centrada bajo el subtítulo con el punto en su sitio.
- **No verificado:** arrastrarla con el ratón de verdad; Álbumes y Playlists con sesión; Linux.

## Hasta el 2026-11-15

Las verificaciones de antes de la estructura por áreas no se apuntaron por área: lo que quedó
escrito está en el [changelog técnico](../CHANGELOG-TECNICO.md) y en la historia de git.
