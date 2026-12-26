---
area: interfaz-comun
titulo: Piezas comunes de la interfaz
resumen: Vidrio, carátula, icono, botones, deslizador, pestañas y campo de texto que usan todas las pantallas.
archivos: [qml/Glass.qml, qml/Cover.qml, qml/Icon.qml, qml/IconButton.qml, qml/PillButton.qml, qml/Slider.qml, qml/TextField.qml, qml/Tabs.qml, qml/TabButton.qml, qml/FocusRing.qml, qml/TrackRow.qml, qml/SongTile.qml, qml/WheelScroll.qml, qml/Recorrido.qml, qml/Rotulo.qml, qml/SectionLabel.qml, qml/FocusedCaption.qml, qml/EmptyState.qml, qml/ToastStack.qml, qml/CartaViva.qml, qml/Camara.qml, qml/Onda.qml, qml/Rebote.qml, qml/Resalte.qml, qml/TextoVivo.qml, qml/Cifras.qml, qml/CaratulaGiro.qml, qml/Vinilo.qml, qml/Hoja.qml, qml/CercoFoco.qml, qml/ChoiceRow.qml, qml/Interruptor.qml]
opciones: []
adr: [ADR-23, ADR-26, ADR-33, ADR-51]
---

# Piezas comunes de la interfaz

Lo que se reutiliza en todas partes. Una pieza que sirva en dos sitios se hace aquí (y se añade a
esta ficha), no se copia con otro nombre.

## Qué hace

| Pieza | Para qué |
|---|---|
| `Glass` | Panel de vidrio; con `backdrop` desenfoca en tiempo real lo de detrás, sin él solo tiñe (más barato) |
| `Cover` | Carátula desde su miniatura, con fondo neutro mientras carga (`placeholder: false` lo quita para que se vea lo de debajo); `load` permite no descargar lo que no se ve; `radius` la redondea (o la hace círculo); `ready`, cargada y ya a la vista; `corners` y `zoom`, para un mosaico (qué esquinas se redondean y cuánto se acerca la imagen). Mientras carga, el hueco es del color de la carátula si ya se conoce (`Tintes`) |
| `Icon` | Icono vectorial de un trazo SVG en caja 24×24 |
| `IconButton` | Botón de icono: 44 px, foco por teclado, nombre accesible, agarre exclusivo y respuesta táctil en `pressed` (`Theme.pressScale`) |
| `PillButton` | Botón de texto en píldora; `primary` lo rellena, con transición de color y compresión táctil en `pressed` |
| `Slider` | Deslizador de 0 a 1 en píxeles enteros (`drawn`); `stepSize` es lo que mueve cada flecha y el tirador crece al pasar el ratón o arrastrar |
| `TextField` | Campo de una línea con etiqueta accesible; `committed` al pulsar Intro o salir |
| `Tabs` | Pestañas o segmentos (`tabs: [{ id, label, icon? }]`, `current`, `picked(id)`) con indicador deslizante único y elástico (el borde que va por delante llega antes): navegación superior, Letra/Cola/Temporal del panel y de «Sonando», segmentos y categorías de Opciones. `navigate` (regla de dos), `fill` (anchos iguales), `well` (pozo oscuro), `vertical` |
| `TabButton` | Una pestaña o un segmento con respuesta táctil en `pressed`; la agrupa `Tabs` (`externalIndicator`) y `CategoryBar` la usa suelta (con renombrar y clic derecho) |
| `CartaViva` | Carátula viva del Muro: se inclina hacia el ratón con un reflejo, lleva el nombre dentro, se hunde con la onda del clic y al llegar a un borde de la lista (`hundida`); `cara` es lo que sale volando |
| `Camara` | Singleton: hacia dónde mira la vista doblada (el ratón, de -0,5 a 0,5, suavizado) |
| `Onda` y `Rebote` | La onda del clic: `Onda.lanzar(item)` la empieza y cada `Rebote` da a su padre un `valor` de -1 a 1 según su distancia |
| `Resalte` | Un solo fondo que va de una fila a otra siguiendo al ratón (`entra`, `sale`): menú, cola, detalle y paleta |
| `TextoVivo` | Una línea de texto que, al cambiar, se va por un lado y entra por el otro |
| `Cifras` | Tiempo cuyas cifras ruedan; solo se mueve el dígito que cambia |
| `CaratulaGiro` | Carátula que se da la vuelta al cambiar (`sentido`; `quieta` la cambia sin girar) |
| `Vinilo` | Disco que asoma tras una carátula; gira solo con el ratón encima (`gira`) |
| `FocusRing` | Aro de foco del teclado: 2 px del color del texto, separado 3 px del control |
| `TrackRow` | Fila de canción (número o miniatura, título, artista, duración con cifras tabulares `tnum`, «suena», elegida, arrastrándose): detalle, cola y temporal. Solo dibuja; los gestos los pone quien la usa |
| `SongTile` | Ficha de canción de la cuadrícula del detalle: carátula pequeña (o el número en grande sobre `tint`, `numberOnly`) con el título debajo, número en la esquina, «suena», elegida (aro con fundido de opacidad), compresión `pressed` y brillo con fundido suave al entrar y salir |
| `Hoja` | Hoja centrada sobre un velo, con título y cerrar; el contenido va dentro y, si no cabe, se desplaza. `tapada` mientras tenga un menú encima |
| `CercoFoco` | Mientras una hoja está abierta, el tabulador no se sale de ella |
| `ChoiceRow` | Fila que se marca: salidas de audio, auriculares, etiquetas y artistas. `medias`: solo la tienen algunas |
| `WheelScroll` | Rueda del ratón con muescas para una vista vertical (`view`): 120 px por muesca, hasta cinco veces más si se gira deprisa (`impulso`), animado con `Theme.easeOutCurve` y acumulando las seguidas; el trackpad y la rueda fina de macOS (`pixelDelta`) siguen con la vista. `behaviorAnimates` si la vista ya anima `contentY` |
| `Recorrido` | Barra de posición de una lista larga (más de tres pantallas): asoma al desplazarse o al acercar el ratón al borde, y se arrastra o se pulsa para saltar. Detalle, Muro y cola |
| `Rotulo` | Qué hace un botón de icono, al dejar el ratón 450 ms encima. Uno por ventana (`Main.rotulo`): `IconButton` le pasa su `label` (`conRotulo: false` lo quita) |
| `SectionLabel` | Etiqueta de sección en mayúsculas espaciadas |
| `FocusedCaption` | Nombre y subtítulo del elemento enfocado (Mesa de luz, Lomos, Cubeta) con micro-transición vertical al cambiar de título (omitida en `Theme.reducedMotion`) |
| `EmptyState` | Aviso de algo vacío: icono, frase y botón opcional (secciones sin sesión, búsqueda, temporal) |
| `ToastStack` | Pila compacta de hasta 3 avisos breves estilo Sonner en vidrio denso (`Theme.glassStrong`, sin `backdrop`), actualización en su sitio por `id`, pausa en hover, arrastre hacia abajo para cerrar y 0 temporizadores en vacío |
- **`Slider` con prisma**: `prism: true` rellena lo recorrido con `Theme.prismGradient` en vez
  de `fill` (lo usa la posición de `PlayerBar`).

## Reglas y decisiones

- **Vista doblada** ([ADR-33](../decisions/ADR-33-interfaz-vuelo.md)): todo lo que se inclina usa `Theme.plane` y `Theme.bend` (opción
  `inclinacion`, 0 con movimiento reducido). Un muelle usa `Theme.springStiff` y
  `Theme.springDamp`, lleva `epsilon` y se desactiva con `Theme.reducedMotion`.

- **Una pieza por papel** ([ADR-23](../decisions/ADR-23-sistema-de-diseno-medidas-y-piezas-comunes.md)):
  pestañas, filas de canción, etiquetas, título de lo enfocado y avisos vacíos salen de aquí. Las
  medidas (letra, radios, margen) son las de `Theme` ([personalizacion](personalizacion.md)).
- **Regla de dos** en `TabButton`: lo que dice dónde estás (`navigate`) se marca en blanco y es
  una píldora; un valor que eliges (`navigate: false`), en vidrio claro (`controlActive`) con el
  radio M. El ratón encima, siempre `control`.
- **Foco con `FocusRing`, fuera del control**: un borde interior blanco no se veía sobre lo
  elegido ni sobre el botón principal (blancos), por eso `PillButton` lo ponía en acento. Ahora es
  el mismo en todo. En las rejillas (Muro, Explorar), el elemento del teclado lleva un aro de
  `Theme.cursorWidth` (3 px) y el brillo de color es solo del ratón. La elegida crece
  (`Theme.chosenScale` en el Muro, `Theme.chosenTileScale` en `SongTile`), con el aro a
  `Theme.ringGap` y el prisma otro `ringGap` por fuera; lo que sobresale lo da
  `Theme.selectReach(lado, escala)` (y lo de una carátula bajo el ratón, `Theme.litReach`): con eso
  se calculan los huecos para que nunca pise vecinas, etiquetas ni títulos.
- **`TrackRow`**: «suena» = título en acento y ▸ (en lugar del número o sobre la miniatura);
  elegida = vidrio claro. Qué hace un clic lo decide la opción `clic` (`Theme.singleClick`), que
  aplica quien la usa. Quien pone un `MouseArea` encima (la cola) le pasa `hovered`.

- **Botones con agarre exclusivo** (`gesturePolicy: TapHandler.ReleaseWithinBounds`): si no, el clic
  atraviesa a lo de debajo ([TRAMPAS](../TRAMPAS.md#qt-quick-y-qml)).
- **`Icon` se recrea** con un `Loader` cada vez que sube `Theme.renderEpoch`: una `Shape` con
  CurveRenderer no se redibuja tras liberar los gráficos de la ventana.
- **`Glass` con `backdrop` cuesta un desenfoque por fotograma**: úsalo solo donde se vea. Sin
  `backdrop` no reserva ni la máscara del desenfoque. El desenfoque se rehace cada vez que cambia
  algo dentro de `backdrop`: dale la capa más pequeña que sirva (en «Sonando», solo su fondo). Si
  el `backdrop` se mueve (sube con una pantalla), su `x` e `y` están en las dependencias del recorte.
- **`Glass` copia el fondo a media resolución** (`textureSize`): se desenfoca tanto que no se nota y
  la copia pesa la cuarta parte (la de Opciones ocupa casi toda la ventana).
- **`Cover.picture`** da la imagen de la carátula para leer su textura en un sombreador (el reflejo
  de Lomos) sin cargarla dos veces.
- **`Slider` dibuja en píxeles enteros** (`drawn`): un `value` que cambia sin mover el tirador un
  píxel no redibuja la ventana.
- **`Cover` con `radius` es un sombreador** (`shaders/caratula.frag`): lee la textura de la imagen
  (oculta), la recorta para cubrir el recuadro (`crop`, como `PreserveAspectCrop`: las miniaturas
  de vídeo no se deforman) y calcula el borde redondeado, sin capa ni máscara. Lo usan todas las
  carátulas redondeadas (opción `esquinas`): Muro, Explorar, detalle, filas, barra, panel,
  «Sonando» y mini. Con una `Shape` por carátula (`ShapePath.fillItem`), un Muro lleno ocupaba unos
  24 MB más que con carátulas cuadradas; con el sombreador, unos 10 MB
  ([vistas](vistas.md#medidas)). Se vuelve a pintar sola tras ocultar la ventana, sin
  `renderEpoch`.
- Los iconos (trazos) están en `Theme.qml` (`iconPlay`, `iconQueue`…).

## Archivos

| Archivo | Contenido |
|---|---|
| `qml/Glass.qml` | Vidrio |
| `qml/Cover.qml` | Carátula |
| `qml/Icon.qml` | Icono |
| `qml/IconButton.qml` | Botón de icono |
| `qml/PillButton.qml` | Botón de texto |
| `qml/Slider.qml` | Deslizador |
| `qml/TextField.qml` | Campo de texto |
| `qml/Tabs.qml` | Pestañas y segmentos |
| `qml/TabButton.qml` | Una pestaña |
| `qml/FocusRing.qml` | Aro de foco |
| `qml/TrackRow.qml` | Fila de canción |
| `qml/SongTile.qml` | Ficha de canción |
| `qml/Hoja.qml` | Hoja centrada |
| `qml/CercoFoco.qml` | El foco no se sale de una hoja |
| `qml/ChoiceRow.qml` | Fila que se marca |
| `qml/WheelScroll.qml` | Rueda del ratón con muescas |
| `qml/Recorrido.qml` | Barra de posición de una lista larga |
| `qml/Rotulo.qml` | Nombre de los botones de icono al pasar el ratón |
| `qml/SectionLabel.qml` | Etiqueta de sección |
| `qml/FocusedCaption.qml` | Título de lo enfocado |
| `qml/EmptyState.qml` | Aviso de vacío |
| `qml/ToastStack.qml` | Pila de avisos breves |
| `shaders/caratula.frag` (+ `.qsb`) | Esquinas redondeadas de `Cover`; se compila con `scripts/shaders.sh` |
| `qml/CartaViva.qml` | Carátula viva del Muro |
| `qml/Camara.qml` | Ratón suavizado para la vista doblada |
| `qml/Onda.qml` | Onda del clic (singleton) |
| `qml/Rebote.qml` | Sigue la onda en un elemento |
| `qml/Resalte.qml` | Fondo que acompaña al ratón entre filas |
| `qml/TextoVivo.qml` | Texto que se desliza al cambiar |
| `qml/Cifras.qml` | Cifras que ruedan |
| `qml/CaratulaGiro.qml` | Volteo al cambiar de canción |
| `qml/Vinilo.qml` | Disco tras una carátula |
| `qml/Interruptor.qml` | Sí o no, a un clic; en acento si no es lo de fábrica |

## Dependencias

- **[descargas](descargas.md)** (`Descarga`): el efecto y la marca en `CartaViva`.
- **[personalizacion](personalizacion.md)** (`Theme`): colores, medidas y la opción `brillo` (`Theme.hoverGlow`, en `SongTile`).
- **La usan:** todas las que tienen interfaz.
## Estado actual

- **Última verificación:** 2026-12-26, `Rotulo` sobre la cápsula, `Recorrido` en una lista de 280 y la rueda que acelera, en capturas; antes, 2026-12-26, `Hoja`, `ChoiceRow` y el tabulador dentro de las hojas y de Opciones, en macOS; antes, 2026-12-23, piezas de «Vuelo» (`CartaViva`, `Onda`, `Resalte`, `TextoVivo`, `Cifras`, `CaratulaGiro`, `Vinilo`), esquinas por separado en `caratula.frag` y pestañas elásticas; capturas ([historial](../history/verificacion/interfaz-comun.md)).
- **Pruebas:** ninguna automática.
- **Sin verificar:** el sombreador de `Cover` en Linux (OpenGL y Vulkan) y en una pantalla sin
  Retina; el foco de teclado (`FocusRing`) en las pestañas con el teclado de verdad (las capturas no
  dejan la ventana activa); la opción `clic` con el ratón de verdad (sin clics simulados); `WheelScroll` con una rueda de
  verdad en Linux y Windows (la simulada manda muescas de 120 sin `pixelDelta`, como un ratón de
  PC) y con un ratón de rueda en macOS.
- **Historial:** [docs/history/verificacion/interfaz-comun.md](../history/verificacion/interfaz-comun.md).
