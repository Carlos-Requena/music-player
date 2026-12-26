---
area: personalizacion
titulo: Opciones, skins y aspecto
resumen: Preferencias guardadas (vista por sección, skin, opciones genéricas), la hoja de Opciones, los tokens visuales de Theme, el vidrio y el modo ambiente.
archivos: [src/settings.rs, src/tintes.rs, src/i18n.rs, qml/Theme.qml, qml/SettingsSheet.qml, qml/Decorado.qml, qml/Prisma.qml, qml/Ambient.qml, qml/TintProbe.qml, skins/vidrio.json, skins/medianoche.json, skins/grafito.json, skins/neon.json, skins/papel.json, qml/Tintes.qml, src/actualizar.rs, src/copia.rs, qml/AvisoVersion.qml, qml/Ajustes.qml, qml/LineaOpcion.qml, qml/AjustesAqui.qml, qml/AjustesSkin.qml, qml/AjustesImagenes.qml, qml/AjustesZonas.qml, qml/AjustesCopia.qml, qml/AjustesAcerca.qml, qml/AroElegida.qml]
opciones: [idioma, ambiente, ambienteMovimiento, desenfoque, esquinas, movimiento, decoradoSitios, decoradoPresencia, decoradoTamano, decoradoLado, decoradoNocturno, decoradoTranquila, decoradoZona:*, prisma, inclinacion, actualizar, actualizarOmitida, versionVista]
adr: [ADR-11, ADR-17, ADR-23, ADR-26, ADR-29, ADR-31, ADR-33, ADR-36, ADR-38, ADR-44, ADR-46, ADR-48, ADR-51]
---

# Opciones, skins y aspecto

Opciones (el botón de los deslizadores), con una portada y siete secciones: Sonido, Escuchar, Aspecto, Pantallas,
Letra, La app y Cuenta. Cómo crear una skin o una mascota, para quien usa la app: [README](../../README.md#crear-una-skin).

## Qué hace

- **Idiomas de interfaz (`idioma`)** ([ADR-31](../decisions/ADR-31-internacionalizacion-unificada.md)):
  español (`es`, por defecto), inglés (`en`) y japonés (`ja`), con cambio en caliente sin reiniciar.
  Los diccionarios `i18n/en.json` e `i18n/ja.json` van incrustados en `src/i18n.rs` (coste cero en
  español). `AppSettings.traducciones(idioma)` entrega el JSON a `Theme.qml` (`Theme.lang`,
  `Theme.t`, `Theme.tf`) y `i18n::t`/`i18n::tf` traducen los avisos de Rust.
- **Tus ajustes en otro equipo** (Opciones › La app, [ADR-44](../decisions/ADR-44-los-ajustes-viajan-con-un-clic.md)): «Guardar una
  copia» y «Traer», con la carpeta compartida de la Historia (ofrece las de los otros equipos, con su fecha) o con un
  archivo. Lleva las opciones, las etiquetas y listas con reglas ([mias](mias.md), que se suman), lo fijado en Inicio y el orden de sus filas (si la copia no los trae, se quedan los de aquí) y las skins, mascotas y decorados; nunca la cuenta, las claves ni lo propio del equipo
  (`VIAJAN` y `SE_QUEDAN`, en `src/copia.rs`: **una opción nueva se clasifica allí** o falla `cargo test`). Se aplica sin
  reiniciar y se puede deshacer.
- **Vista inclinada** (`inclinacion`, [ADR-33](../decisions/ADR-33-interfaz-vuelo.md)): cuánto se dobla hacia el ratón lo que responde a él:
  **Muy suave** (por defecto), **Suave**, **Marcada** o **No** (`Theme.bend`). Los focos del ambiente
  también se desplazan un poco, cada uno a su distancia («Capas»).
- **Skins (oscuras y claras)**: Vidrio, Medianoche, Grafito, Neón y **Papel** (clara editorial)
  incluidas, más las del usuario en `<config>/musicplayer/skins/` (archivo JSON o carpeta con imagen
  de fondo). `Theme.isLight` detecta automáticamente si `fondo` es claro y adapta el modo ambiente
  (`Ambient.qml`), el velo (`scrim`, clave opcional `velo`), el pozo (`well`, clave `pozo`), el
  relleno (`placeholder`, clave `relleno`) y las sombras (`shadow`, clave `sombra`). Cambiar de skin
  no necesita reiniciar.
- **Versión y diagnóstico** (en Opciones › La app): muestra `AppSettings.appVersion`, ofrece copia
  de diagnóstico sin credenciales ni rutas privadas (`AppSettings.diagnostico`) y buscar
  una versión nueva al momento.
- **La app se actualiza sola** ([ADR-38](../decisions/ADR-38-la-app-se-actualiza-sola.md)): una pastilla
  («Hay una versión nueva», `AvisoVersion`) ofrece actualizar, ver qué cambia u omitirla. Al actualizar baja,
  comprueba, se cambia y se abre donde estaba. Opciones: `actualizar` (no mirar), `actualizarOmitida` (la
  versión que no se quiere) y `versionVista` (para saludar una vez a la nueva).
- **Opciones de disposición** genéricas (`AppSettings.opcion`/`setOpcion`), guardadas en
  `<config>/musicplayer/settings.json`. Se aplican al momento, sin reiniciar: `setOpcion` y
  `setVista` suben `AppSettings.revision`, y `opcion(clave, revision)` y `vista(seccion, revision)`
  piden esa revisión como argumento para que cada enlace de QML dependa de ella (un `void`
  suelto lo descarta el compilador de QML, ver [TRAMPAS](../TRAMPAS.md#qt-quick-y-qml)). Las de cada área están en el `opciones:` de su ficha; la
  tabla completa, en [INDEX](../INDEX.md#opciones).
- **Modo ambiente** (`ambiente`): focos de color suaves, uno teñido por lo enfocado y otro por lo
  que suena. Vivo (por defecto), Suave y Tenue (un solo foco), **Plano** y No. **Plano**, por
  petición del propietario para pantallas antiguas que muestran los degradados con escalones:
  todo el fondo de un solo color sólido (el de fondo de la skin mezclado con el de lo enfocado,
  `Theme.ambientFlat`), sin focos, sin el suelo oscuro y sin el halo de la carátula de «Sonando».
  **Fluido**, por petición del propietario (estilo Better Lyrics Shaders): la carátula, muy
  desenfocada y deformada, es el fondo (la enfocada en la ventana, la que suena en «Sonando»),
  con un fundido de un segundo al cambiar; en «Sonando» la letra y la cola van sobre él sin
  recuadro. Con movimiento, sus colores fluyen; sin él, queda quieto
  ([ADR-17](../decisions/ADR-17-fondo-fluido-con-sombreador-propio.md)).
  **Movimiento del ambiente** (`ambienteMovimiento`), elegido por el propietario entre cuatro
  propuestas (respiración, deriva, oleada, carátula fluida): «deriva lenta», los focos pasean
  despacio, cada uno por su camino (una vuelta cada ~40 s), solo mientras suena música. No (por
  defecto), En Sonando o Siempre. Quien usa el fondo lo enciende con `Ambient.moving`.
  **Desenfoque** (`desenfoque`): desactivarlo ahorra memoria y batería.
- **Esquinas de las carátulas** (`esquinas`), a elegir por el propietario: «Redondeadas» (por
  defecto) o «Cuadradas» (`Theme.roundCovers`, `Theme.coverRadius`). Ver la regla de medidas abajo.
- **Hoja compacta** (`compacto`), un segmento «Normal / Compacta» junto a la × de Opciones, por
  petición del propietario cuando crecieron las opciones: sin descripciones en las filas (la de
  la fila bajo el ratón sale en un pie de la hoja con fundido suave, sin mover nada), filas y
  huecos más bajos y miniaturas de skin (seis por fila) y mascota más pequeñas.
- **Movimiento** (`movimiento`, Opciones › Aspecto): «Normal» (por defecto) o «Reducido»
  (`Theme.reducedMotion`). En «Reducido», las duraciones de movimiento de `Theme` pasan a `0` y se
  desactivan escalas táctiles, desplazamientos de entrada, cascadas de la letra y micro-latidos
  ([DISENO-Y-MOVIMIENTO](../DISENO-Y-MOVIMIENTO.md),
  [ADR-26](../decisions/ADR-26-movimiento-interaccion-y-microinteracciones.md)).

- **Decorados** ([ADR-29](../decisions/ADR-29-decorados-en-carpeta.md)), elegidos por el
  propietario: una ilustración quieta del usuario (`<config>/musicplayer/decorados/<id>/` con
  `decorado.json` e imagen; formato en el [README](../../README.md#decorados)), aparte de skin y
  mascota, con «Ninguno» por defecto, recortada por luz (`shaders/arte.frag`: el negro se vuelve
  transparente).
- **Zonas** (`Theme.decorZones`): cada sitio pertenece a una. Arranque y vacíos (telón al arrancar
  que se retira al llegar el catálogo, secciones vacías, sin red apagada y desaturada, «Sonando» sin
  música, letra vacía) · Búsqueda (sin texto y sin resultados; el aviso se aparta) · Sonando (margen
  libre de la disposición Grande a escala generosa, revelado 1:1 al arrastrar; en Zen no hay decorado) · Escucha
  tranquila (tras `decoradoTranquila` sin tocar nada) · Inspeccionar (librillo interior) · Lomos y
  Cubeta (telón lateral derecho, cartel en la pared) · Detalle y fin de álbum (colofón, columna libre
  de un EP, guardián de la Órbita en ventanas de 1500 px o más, marca de categoría) · Fin del Muro
  (figura entera fundida junto al recuento y «Volver arriba») · Panel de cola y letra (cola corta,
  «Radio sin fin» buscando) · Mini reproductor (en pausa) · Historia e
  Hitos (portada de «Tu año», tarjeta editorial del mes, Hito destacado con la figura
  entera, historia vacía) · Opciones y plugins (la hoja, el pie del ecualizador, la cuenta) ·
  Guardar en playlist (figura bajo las playlists y sello del aviso) · Detrás del contenido (tenue;
  cede ante el fin del Muro, Lomos/Cubeta, el detalle e Historia).
- **Dónde se ve** (`decoradoSitios`): Discreto, Equilibrado (por defecto), En toda la app o
  Personalizado (todas las zonas, salvo las puestas en «Ninguno»). Los valores de la primera versión
  siguen valiendo: `reposo` = Discreto, `opciones` = Equilibrado, `siempre` = En toda la app.
  Presencia (`decoradoPresencia`: Sutil ×0,65, Normal, Destacada ×1,3), Tamaño (`decoradoTamano`:
  Compacto ×0,8, Medio, Amplio ×1,2; nunca más que el hueco), Lado sin mascota (`decoradoLado`:
  Derecha, Centro solo en los vacíos, Izquierda; con mascota, siempre a la derecha), Modo nocturno
  (`decoradoNocturno`: de 22:00 a 07:00, un escalón más de presencia) y Escucha tranquila
  (`decoradoTranquila`: No, 30 s, 45 s, 2 min).
- **Imagen por zona** (`decoradoZona:<zona>`, línea «Personalizar cada zona», abierta
  sola con Personalizado): vacío = el principal (si el perfil enciende la zona), `ninguno` = sin
  imagen en esa zona, o el id de otro decorado de la carpeta (con su propia mezcla y umbral; también
  enciende la zona fuera del perfil). Un `decorado.json` puede traer además `imagenes:
  { "<zona>": "otra.png" }` y `recortes: { "llama": [x, y, ancho, alto], "cara": […] }` en
  fracciones de la imagen; los sitios de recorte usan la figura entera si no los hay. El diseño de
  la zona y los micro-acentos no dependen de esto.
- **Detalles prismáticos** (`prisma`: No, Con decorado —por defecto, si el elegido trae `prisma`—,
  Siempre): degradado quieto de la llama en el progreso y el volumen, «Me gusta», latido y saludo
  al cambiar de canción en «Sonando» y la barra, el foco (M1), el hilo bajo la píldora de la
  navegación (M2), el halo de la elegida del Muro (M3), el filo del menú (M4), el sello de «Me
  gusta» y de guardar (M5, S25), las tres barras de la que suena (M7), el destello de `PillButton`
  (M8), el filo de la búsqueda (M9), la línea de los avisos (M10), el aro del tirador al arrastrar
  (M11), las bandas del ecualizador, el canto del CD, el suelo de Lomos, el borde del mini sonando,
  «Recomendados» y la barra de «Tu año». Aros con `qml/Prisma.qml` (una `Shape` sin textura).

## Reglas y decisiones

- **Skins en JSON y opciones como mapa clave → valor**
  ([ADR-11](../decisions/ADR-11-skins-en-json-y-opciones-genericas.md)): una skin con el mismo id
  que una incluida la sustituye; las mal formadas se ignoran con un aviso en stderr.
- **Colores solo por `Theme`**; lo que falte en una skin toma el valor de Vidrio (`pick`). Un color
  nuevo: [runbooks/nuevo-color-de-skin.md](../runbooks/nuevo-color-de-skin.md). `error` (errores de
  reproducción y de la cuenta) va aparte del acento, que queda para «activado» y «suena».
- **Medidas solo por `Theme`** ([ADR-23](../decisions/ADR-23-sistema-de-diseno-medidas-y-piezas-comunes.md)):
  tipografía en ocho niveles (`fontDisplay` 40 … `fontMini` 11), `margin` 32 (borde del contenido y
  de los botones sueltos en todas las pantallas), `gap` 12 (paneles de vidrio pegados a la
  ventana) y radios `radiusS`/`radiusM`/`radiusL` = 0,4 / 0,7 / 1 × el `radio` de la skin. Las
  carátulas toman `coverRadius(lado)`: S hasta 120 px, M por encima, 0 con «Cuadradas». También
  `scrim` (velo de lo que tapa el escenario), `well` (pozo de pestañas y campos), `placeholder`,
  `rowHeight`. `docs.py check` rechaza tamaños de letra, radios y colores escritos a mano en
  `qml/`; una línea que lo necesite lleva `// fijo: <motivo>`.
- **Tokens de movimiento e iconos SVG en `Theme.qml`**
  ([ADR-26](../decisions/ADR-26-movimiento-interaccion-y-microinteracciones.md)): duraciones
  (`animPress`, `animFast`, `animNormal`, `animExit`, `animMove`, `animSheet`, `animColor`),
  desplazamiento `shiftS`, curvas `BezierSpline` (`easeOutCurve`, `easeInOutCurve`,
  `easeSheetCurve`), escalas (`pressScale`, `enterScale`), `reducedMotion`, `rioContinuousFlow` y
  armonización por skin (`harmonizeRiverColor`, `isGrafito`, `isNeon`, `isMedianoche`). Todos los
  iconos de la aplicación son trazos SVG en caja `24×24` declarados en `Theme.qml` (cero emojis).
  En `SettingsSheet`, la hoja entra con opacidad y un desplazamiento corto sin escalar el `Glass`
  con `backdrop` activo, `SkinPreview` se eleva levemente al pasar el ratón y Aspecto incluye
  la fila `Flujo del Río Cromático` (`rioFlujo`, área [historia](historia.md)).
- **Opción nueva**: [runbooks/nueva-opcion.md](../runbooks/nueva-opcion.md). Vacío = valor por
  defecto (`fallback` de su fila).
- **`TintProbe` (Canvas)** necesita su propio `loadImage` y su `Timer`, y estar dentro de la zona
  visible ([TRAMPAS](../TRAMPAS.md#qt-quick-y-qml)). Al cambiar de carátula suelta la anterior
  (`unloadImage`): si no, cada sonda guardaba todas las que había visto.
- **`settings.json` se escribe en un hilo y de una vez** (`write_settings`, `write_atomic`): un
  solo hilo escribe siempre la última versión, en un archivo aparte que luego se renombra. Si la
  app se cierra a mitad, queda el anterior entero.
- **Caché de tintes de carátula** (`src/tintes.rs`): el color medio de cada miniatura que mide la
  regleta de Mesa de luz ([vistas](vistas.md)). En memoria para toda la sesión (lo leen todas las
  secciones con `AppSettings.tintes`) y en `<caché>/musicplayer/tintes.json`, que se lee en un hilo
  al arrancar (`precargar`) y se escribe de una vez, agrupando los cambios 1,5 s en un hilo aparte
  (`guardar`; lo pendiente se escribe al cerrar, `guardar_ya`). Clave: la URL sin el sufijo de
  tamaño (`normalizar_clave`); como mucho 2000 tintes (`TOPE`), olvidando los más antiguos. Los
  que no se pudieron medir no se guardan: se reintentan en otra sesión.
- **«Fluido» es un sombreador propio** (`shaders/fluido.frag`), precompilado con
  `scripts/shaders.sh` y guardado con su `.qsb`
  ([ADR-17](../decisions/ADR-17-fondo-fluido-con-sombreador-propio.md)). Avanza a 15 Hz con el
  mismo `drifting` que la deriva, se dibuja a la mitad de la resolución lógica y limita el brillo
  de las carátulas claras, porque encima va texto blanco.
- **La deriva avanza a 10 Hz con un `Timer`, no con una animación a 60 fps**: medido el
  2026-11-16, a 60 fps costaba un 25–30 % de un núcleo (cada vidrio vuelve a desenfocar el fondo en
  cada fotograma) y a 10 Hz ~5 %, sin que el paseo, tan lento, se vea a saltos. En los dos casos la
  memoria sube unos 100 MB mientras se redibuja sin parar, por eso va desactivada por defecto. Se
  para en pausa, con la ventana oculta o minimizada (mini reproductor), en «Plano» y sin ambiente
  (`Ambient.drifting`); en «Siempre», el fondo de la ventana se para mientras «Sonando» está
  abierta (se mueve el suyo).
- **Con Opciones abierta, el ratón no llega a lo de debajo**: un `HoverHandler` con `blocking` en
  la capa de la hoja corta el «hover» (brillo del Muro, nombre de abajo, pestañas de la
  navegación); lo de la hoja va encima y sigue reaccionando. Lo pidió el propietario.
- **El decorado es escenario y no cuesta en reposo** ([ADR-29](../decisions/ADR-29-decorados-en-carpeta.md)):
  `Decorado.qml` lleva `enabled: false` y ningún gestor de ratón, no anima mientras se ve (solo
  funde al entrar y salir con `animSheet`/`animExit`, a 0 con movimiento reducido) y solo existe
  mientras `wanted`: su `Loader` se desactiva al acabar el fundido y la `Image` va sin caché, así
  que con «Ninguno» o fuera de su sitio no ocupa nada. Va siempre del lado contrario a la mascota
  (derecha) y debajo del contenido. Un `decorado.json` sin `nombre` o `imagen` se ignora con aviso.
- **Opciones que tocan Rust** (`calidad`, `historial`, `ytdlp`) se aplican al cargar y al cambiar,
  en `set_opcion`.

## Interfaz

`SettingsSheet.qml` ([ADR-51](../decisions/ADR-51-opciones-portada-y-una-linea-por-opcion.md)) se abre en la **portada**: el buscador (escribir
sin más ya busca) y ocho tarjetas, siete secciones y «Lo tuyo» (lo que no está como de fábrica). Cada una dice cómo está lo suyo
(`Ajustes.resumen`). Dentro, una **línea por opción** (`LineaOpcion`): nombre y valor, o un interruptor; al pulsarla se abre ahí
mismo. `Esc` cierra la búsqueda, vuelve a la portada y cierra, por ese orden.

- **Qué opciones hay** está en `Ajustes.lista` (`cat`, `key`, `label`, `hint`, `fallback`, `options`, `grupo`). Las que no son elegir un
  valor llevan `kind`: qué enseñan cerradas lo dice `Ajustes` y qué enseñan abiertas, `LineaOpcion.partes`, que se carga al abrirlas.
- **Lo que depende de otra** y ahora no hace nada no se ve (`Ajustes.sale`): cada cuántas entra el DJ, sin DJ; el estilo de la barra, con
  la cápsula; las fichas, con las canciones en lista…
- **En su pantalla** (`AjustesAqui`, `Ajustes.pantallas`): «Sonando» (junto a «Zen»), la letra (en su pie) y Álbumes y Playlists (arriba a la
  derecha, también con uno abierto). Sin velo: lo que se cambia se ve detrás al momento.
- **La mascota** se apoya abajo a la izquierda: las líneas van centradas y no a todo lo ancho, y no tapa ninguna.
- **Con el teclado:** `↑ ↓` de línea en línea, `Intro` la abre, la barra espaciadora cambia un interruptor, y las flechas recorren las tarjetas.
- `Main.abreOpciones(que)` lleva a una sección o a una opción, ya desplegada; `--settings-cat que`, lo mismo para capturarla.

Skins, mascotas y decorados se eligen por su dibujo, dentro de su línea, con «Abrir su carpeta» y «Recargar»:

- **Skin** (`AjustesSkin`): cinco por fila, con una miniatura pintada con los colores de cada una (`SkinPreview`; las de carpeta con fondo lo
  muestran detrás) y la descripción de la elegida.
- **Mascota** y **Decorado** (`AjustesImagenes`): recuadros con su pose de reposo o la imagen recortada como en la app, el de no poner
  ninguno, y «Añadir…» (borde discontinuo), que abre su carpeta. Debajo, el autor del decorado.

Los datos de las miniaturas salen de `skins_list` (Rust): `colores`, `radio` e `imagen` (fondo de la
skin o pose `reposo` de la mascota, con la ruta de su carpeta).

## Medidas

| Situación | Medida | Fecha y máquina |
|---|---|---|
| Inicio quieto, sin música (1440×900, Retina) | 0,07 s de CPU en 25 s; 195 MB | 2026-11-16, M4 Pro, release |
| Deriva «Siempre» en Inicio | 1,3 s de CPU en 25 s (~5 %); 320 MB | 2026-11-16, M4 Pro, release |
| Deriva «En Sonando», con «Sonando» abierta / en Inicio | 1,3 s (~5 %), 305 MB / 0,07 s, 196 MB | 2026-11-16, M4 Pro, release |
| Deriva «Siempre» con la ventana minimizada o en el mini | 0,06 s de CPU en 20 s | 2026-11-16, M4 Pro, release |
| «Fluido» quieto, en Inicio | 0,08 s de CPU en 25 s; 196 MB | 2026-11-16, M4 Pro, release |
| «Fluido» moviéndose (15 Hz): Inicio / «Sonando» | 2,2 s (~9 %), 317 MB / 2,2 s, 301 MB | 2026-11-16, M4 Pro, release |
| Búsqueda vacía con decorado (En toda la app) / con «Ninguno» (2880×1800), máximo residente | 302 MB / 296 MB a los 8 s; CPU 0,86 s / 0,79 s a los 8 s y 0,89 s / 0,82 s a los 28 s (0 % en reposo) | 2026-12-04, M4 Pro, release |
| Opciones abiertas en la portada / en Aspecto / cerradas (1440×900, sin ventana) | 93 / 97 / 93 MB; sin CPU en reposo | 2026-12-26, M4 Pro, release |
| «Sonando» con música y margen libre / con «Ninguno» | 382 MB / 372 MB máximo residente a los 15 s | 2026-12-04, M4 Pro, release |

Estas medidas se tomaron quitando a mano la condición de que suene música (YouTube pedía sesión).

## Archivos

| Archivo | Contenido |
|---|---|
| `src/settings.rs` | Singleton `AppSettings`: vistas, skin, mascota, opciones y traducciones; skins incluidas y del usuario |
| `src/i18n.rs` | Internacionalización (`es`, `en`, `ja`) compartida entre QML y Rust con `i18n/en.json` e `i18n/ja.json` |
| `qml/Theme.qml` | Tokens visuales, idioma (`lang`, `t`, `tf`), colores de la skin, medidas comunes (letra, margen, radios), opciones de aspecto, iconos, `renderEpoch` |
| `qml/SettingsSheet.qml` | Hoja de Opciones: portada, secciones y búsqueda |
| `qml/Ajustes.qml` | Qué opciones hay, en qué sección, cómo está cada una y qué se dice de ella |
| `qml/LineaOpcion.qml` | Una opción en una línea, que se abre en su sitio |
| `qml/AjustesAqui.qml` | Los ajustes de una pantalla, junto a su botón |
| `qml/AjustesSkin.qml`, `qml/AjustesImagenes.qml`, `qml/AjustesZonas.qml` | Elegir skin, mascota, decorado y el de cada zona |
| `qml/AjustesCopia.qml`, `qml/AjustesAcerca.qml` | Llevarse los ajustes; versión y diagnóstico |
| `qml/AroElegida.qml` | Aro de la skin, mascota o decorado elegido |
| `qml/Ambient.qml` | Modo ambiente |
| `qml/TintProbe.qml` | Color dominante de una carátula |
| `src/tintes.rs` | Caché de tintes de carátula (sesión y `<caché>/musicplayer/tintes.json`, tope de 2000), para la regleta de Mesa de luz |
| `qml/Decorado.qml` | Decorado: ilustración del usuario recortada por luz, por zonas, quieta y sin clics |
| `qml/Prisma.qml` | Aro o filo con el degradado prismático, sin textura |
| `shaders/fluido.frag` (+ `.qsb`) | Sombreador del fondo «Fluido»; se compila con `scripts/shaders.sh` |
| `shaders/arte.frag` (+ `.qsb`) | Recorte por luz y fundido de bordes del decorado |
| `skins/*.json` | Las cinco skins incluidas (cuatro oscuras y Papel clara) |
| `qml/Tintes.qml` | Colores de carátula para QML: los guardados y la cola de los que faltan por medir |

### Dónde está cada cosa

| Concepto | Símbolo |
|---|---|
| Leer y guardar una opción | [`opcion`](../../src/settings.rs), [`set_opcion`](../../src/settings.rs) |
| Diccionarios de idioma y traducción | [`catalog_json`](../../src/i18n.rs), [`set_lang`](../../src/i18n.rs), [`traducciones`](../../src/settings.rs), [`translations`](../../qml/Theme.qml) |
| Vistas fijas por sección | [`FIXED_VIEWS`](../../src/settings.rs) |
| Caché de tintes de carátula | [`guardar`](../../src/tintes.rs), [`normalizar_clave`](../../src/tintes.rs), [`TOPE`](../../src/tintes.rs) |
| Skins incluidas | [`BUILTIN_SKINS`](../../src/settings.rs) |
| Juntar skins incluidas y del usuario | [`all_skins`](../../src/settings.rs) |
| Color con valor por defecto | [`pick`](../../qml/Theme.qml) |
| Detección de skin clara y tokens adaptativos | [`isLight`](../../qml/Theme.qml), [`scrim`](../../qml/Theme.qml), [`well`](../../qml/Theme.qml), [`shadow`](../../qml/Theme.qml) |
| Acerca de, diagnóstico y comprobación de versión | [`diagnostico`](../../src/settings.rs), [`comprobar_actualizacion`](../../src/settings.rs), [`semver`](../../src/actualizar.rs) |
| Actualizarse: buscar, si toca, instalar y borrar la anterior | [`busca`](../../src/actualizar.rs), [`toca`](../../src/actualizar.rs), [`instala`](../../src/actualizar.rs), [`limpia`](../../src/actualizar.rs) |
| Radio de una carátula (opción `esquinas`) | [`coverRadius`](../../qml/Theme.qml) |
| Imagen de una skin de carpeta | [`skinImage`](../../qml/Theme.qml) |
| Copia de los ajustes | [`guarda`](../../src/copia.rs), [`trae`](../../src/copia.rs), [`deshace`](../../src/copia.rs), [`pon_ajustes`](../../src/settings.rs) |
| Las opciones, y cuáles se ven | [`lista`](../../qml/Ajustes.qml), [`sale`](../../qml/Ajustes.qml) |
| Qué dice cada tarjeta de la portada | [`resumen`](../../qml/Ajustes.qml) |
| Lo que enseña abierta la que no es elegir un valor | [`partes`](../../qml/LineaOpcion.qml) |
| Ir a una sección o a una opción | [`abre`](../../qml/SettingsSheet.qml), [`abreOpciones`](../../qml/Main.qml) |
| Fondo «Fluido» y su fundido | [`fluid`](../../qml/Ambient.qml), [`fluido.frag`](../../shaders/fluido.frag) |
| Datos de las miniaturas | [`skins_list`](../../src/settings.rs), [`preview_image`](../../src/settings.rs) |
| Miniatura de una skin | [`SkinPreview`](../../qml/AjustesSkin.qml) |
| Decorados de la carpeta y su lista | [`decorados_en`](../../src/settings.rs), [`decorados_list`](../../src/settings.rs), [`elegir_decorado`](../../src/settings.rs) |
| Decorado elegido, perfil y zonas | [`decor`](../../qml/Theme.qml), [`decorProfile`](../../qml/Theme.qml), [`decorZoneMap`](../../qml/Theme.qml), [`decoradoFor`](../../qml/Theme.qml), [`decoradoOpacidad`](../../qml/Theme.qml) |
| Selector «Personalizar cada zona» | [`elecciones`](../../qml/AjustesZonas.qml) |
| Aro prismático | [`lineWidth`](../../qml/Prisma.qml), [`conical`](../../qml/Prisma.qml) |
| Imágenes por zona de un decorado | [`zone_images`](../../src/settings.rs) |
| Pieza del decorado | [`Decorado`](../../qml/Decorado.qml), [`arte.frag`](../../shaders/arte.frag) |
| Colores y degradado del prisma | [`prismColors`](../../qml/Theme.qml), [`prismGradient`](../../qml/Theme.qml), [`prismOn`](../../qml/Theme.qml) |
| Vista inclinada y su matriz | [`bend`](../../qml/Theme.qml), [`plane`](../../qml/Theme.qml) |
| Color conocido de una carátula | [`de`](../../qml/Tintes.qml), [`pide`](../../qml/Tintes.qml) |

## Dependencias

- **[vistas](vistas.md)** (`FilasInicio`, `inicio::se_entiende`): las filas de Inicio en Opciones y lo fijado en la copia.
- **[mias](mias.md)** (`mias::todo`, `fusiona`, `quita`): etiquetas y listas en la copia de los ajustes.
- **[descargas](descargas.md)** (`oidas::set_tope`): el tope de lo que se guarda al oírlo.
- **[resolucion](resolucion.md)** (`resolver::set_premium`, `daemon::set_enabled`): aplicar
  `calidad` e `ytdlp`.
- **[historial](historial.md)** (`history::set_enabled`): aplicar `historial`.
- **[historia](historia.md)** (`historia::set_activa`, `CarpetaCompartida`): aplicar `historia` (guardar la historia
  local de escuchas).
- **[sesion](sesion.md)** (`Account`, `AjustesCuenta`): la cuenta, en su línea.
- **[reproduccion](reproduccion.md)** (`Player.playing`, `Ecualizador`, `Ritmo`): la deriva del ambiente solo avanza
  mientras suena; ecualizador, auriculares, velocidad y tono en Sonido.
- **[plugins](plugins.md)** (`Plugins`, `AjustesConexion`): las conexiones de Cuenta.
- **[catalogo](catalogo.md)** (`Catalog`): `Catalog.parse` para listas JSON de skins, mascotas y decorados en Opciones.
- **[interfaz-comun](interfaz-comun.md)** (`WheelScroll`, `Tabs`, botones): la rueda y los controles de la hoja de Opciones.
- **[ventana](ventana.md)** (`animada::file_url`): convierte rutas de carpetas de skins, mascotas y decorados en URLs `file:///` válidas también en Windows.
- **La usan:** todas (por `Theme` y `AppSettings`); [mascotas](mascotas.md) lee la elegida con
  `Theme.mascotImage`.

## Estado actual

- **Última verificación:** 2026-12-26, Opciones con el desenfoque de verdad, en la portada y en las secciones; antes, 2026-12-26, la portada, las siete secciones, la búsqueda y los ajustes en cada pantalla; antes, 2026-12-26, guardar una copia, traerla y deshacer entre dos carpetas de usuario de prueba; antes, 2026-12-24, filas nuevas de Reproducción y las dos de `kind` propio; captura con `--settings-cat reproduccion` ([historial](../history/verificacion/personalizacion.md)).
- **Pruebas:** `preview_image`, `skins_list`, `decorados_de_carpeta`,
  `preferencias_antiguas_sin_decorado` y `compara_versiones_semver_y_skin_clara_papel` en `cargo test`;
  capturas con `--settings-cat` y `--set-skin`; `--set clave valor` cambia una opción en marcha y la
  línea `opciones:` dice si se aplicó.
- **Sin verificar:** la hoja nueva con ventana de verdad (el desenfoque), y conectar Last.fm o ListenBrainz e importar la sesión desde ella; la copia entre un Mac y un Windows de verdad, y el selector de archivos; «Fluido» en skins claras y en Linux/Windows; la deriva con música sonando de
  verdad; «Plano» en una pantalla antigua; la miniatura de una skin de carpeta con fondo; abrir la
  carpeta en Linux (`xdg-open`); actualizarse desde una publicación real de GitHub, en
  `/Applications` y en Windows; el botón «Copiar diagnóstico» con clic real en Windows y Linux.
- **Historial:** [docs/history/verificacion/personalizacion.md](../history/verificacion/personalizacion.md).

## Pendiente

- Editor de disposición y skins con QML propio ([ROADMAP](../ROADMAP.md)).
- «Fluido» sin probar: reaccionar al ritmo (lo hace Better Lyrics Shaders) y las carátulas
  animadas.
