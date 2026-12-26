# Historial de verificación · Opciones, skins y aspecto

Cómo se verificó esta área, fecha a fecha. Es un registro: las cifras y lo que «no se verificó»
son de cuando se escribieron. El estado actual está en su [ficha](../../areas/personalizacion.md#estado-actual).

Lo nuevo va arriba: añade una sección `## AAAA-MM-DD · qué se verificó` encima de las anteriores.

## 2026-12-26 · Opciones, sin nada detrás del texto (rama `feature/letra-viva`)

- Con el desenfoque de verdad, las carátulas de detrás se leían a través de la hoja y el decorado quedaba debajo de los valores. La hoja es casi opaca y el decorado solo sale en la portada.
- El botón de la cuenta abre «Cuenta» y no la portada.
- En una skin clara, los colores del prisma van más llenos: en Papel, el progreso casi no se veía.

## 2026-12-26 · Opciones, en portada y a una línea por opción (rama `feature/letra-viva`)

- **Motivo:** «da hasta cosa entrar de lo cargado que esta» (el propietario). La hoja tenía 61 opciones, 162 botones y unas 1.300 palabras de
  explicación. De tres propuestas eligió **Portada**, con ajustes en cada pantalla.
- **Nada perdido:** comparado por programa con la hoja anterior, las sesenta claves con todos sus valores y su valor de fábrica, y ninguna
  llamada a `AppSettings`, `Account`, `Plugins`, `Player`, `Catalog` o `Historia` de menos. Sin textos sin traducir.
- **Capturas** a 1440×900 y 1120×720, con la mascota y el decorado del propietario copiados a otro `HOME`: la portada, las siete secciones, «Lo
  tuyo», la búsqueda, las líneas de skin, decorado, zonas, ecualizador y cuenta abiertas, y los ajustes de «Sonando», de la letra y de
  Álbumes (también con uno abierto). La portada en inglés y japonés.
- **Con teclado y ratón simulados:** entrar, recorrer, abrir, cambiar un interruptor (guardado en `settings.json`) y `Esc` hasta cerrar.
- **Memoria**, alternando la versión de antes y la de ahora, dos veces, sin ventana: cerradas, 93 y 93 MB antes y 94 y 93 ahora; abiertas, 93 y
  100 antes (Reproducción) y 93–97 ahora (portada y Aspecto). Sin CPU en reposo.
- **De paso:** el ecualizador, la corrección de auriculares y el amplificador dejan de estar en «Plugins», y la corrección se ve sin
  encender antes el ecualizador.
- **No se verificó:** con ventana de verdad (el desenfoque), conectar Last.fm o ListenBrainz ni importar la sesión del navegador desde la hoja
  nueva (el código es el mismo, movido), los selectores de archivo y carpeta, Windows ni Linux.

## 2026-12-26 · lo de Inicio en la copia (rama `feature/letra-viva`)

- Una copia sin lo fijado, o con un valor ilegible, no lo borra (prueba de Rust). Entre dos equipos de prueba: con uno fijado llegan los
  ocho del otro, y deshacer vuelve a dejar el suyo.

## 2026-12-26 · etiquetas y listas en la copia (rama `feature/letra-viva`)

- Copia entre dos equipos de prueba y su deshacer: el detalle, en [mias](mias.md).

## 2026-12-26 · traer ajustes no pierde nunca un original (rama `feature/letra-viva`)

- **Fallo:** traer una segunda copia borraba `antes-de-traer/`, donde podía estar el único original de una skin; y al deshacer
  se borraba aunque algo no se hubiera podido devolver.
- **Cómo:** pruebas de traer tres veces y deshacer hasta el original, de una devolución que falla (carpeta sin permiso) y se
  completa al segundo intento, y de lo traído y editado, que se conserva. Nombres reservados de Windows, rechazados.
- **Sin verificar:** con un archivo abierto en Windows de verdad.

## 2026-12-26 · los ajustes, a otro equipo (rama `feature/letra-viva`)

- **Cómo:** dos carpetas de usuario de prueba con la misma carpeta compartida, una como «Windows». La copia llevó la skin y las
  opciones, y no la salida de audio, la carpeta ni `plugins.json`. Traerla cambió la skin y las esquinas al momento, y
  deshacer lo devolvió todo y quitó la skin.
- **Pruebas:** ida y vuelta, doce copias con trampas (rutas fuera, extensiones, JSON roto, imágenes de internet) y ninguna
  opción del código sin clasificar.
- **Sin verificar:** entre dos equipos de verdad y el selector de archivos.

## 2026-12-26 · filas de elección en columna (`ChoiceRow`)

- **Cómo:** capturas de Reproducción con las salidas desplegadas y de Plugins con modelos de auriculares y sus
  mediciones, con clics simulados. El detalle, en el [historial de reproduccion](reproduccion.md).
- También la ficha del ecualizador con Papel y en modo Compacta (sin resultados de búsqueda a la vista).

## 2026-12-24 · la app se actualiza sola (ADR-38)

- **Cómo:** un GitHub falso local (`MUSICPLAYER_DEBUG_RELEASES`) y una app 1.1.0 instalada en una carpeta
  temporal, con un `.dmg` 1.2.0 hecho con `crear-app-macos.sh --distribuible`.
- **Resultado:** con una suma falsa la rechaza y sigue en la 1.1.0; con la buena pasa a la 1.2.0, se reabre
  sola, sonando, y borra la anterior.
- **No verificado:** en `/Applications` (macOS puede pedir permiso para que una app cambie otra), con una
  publicación real y el instalador de Windows.

## 2026-12-24 · filas de sonido, sesión, cierre y yt-dlp

- **Cómo:** captura con `--settings-cat reproduccion`; `cargo test` (traducciones en inglés y japonés).
- **No verificado:** pulsar «Actualizar» desde la ventana (se probó la misma función con `--probe`).

## 2026-12-23 · Opciones de «Vuelo» y tintes compartidos (ADR-33)

- **Cambio:** filas `reproductor`, `inclinacion`, `cancionesDetalle` e `inicioProtagonista`; `barra` y las
  fichas pasan a «Avanzado»; `Tintes.qml`; traducciones al inglés y al japonés.
- **Cómo:** `cargo build --release` sin avisos, `cargo test` (109/109), `python3 scripts/docs.py check`
  y capturas `--shot` revisadas a ojo, con `HOME` aislado, `MUSICPLAYER_SILENT=1`, sin sesión y el
  ratón simulado (`MUSICPLAYER_DEBUG_CLICK`).
- **Sin verificar:** Medianoche, Grafito y Neón con la cápsula; «Fluido» con «Capas»; el japonés, revisado por
  alguien que lo hable.

## 2026-12-04 · Hito 5 / v1.0.0: skins claras («Papel»), «Acerca de» y cierre 1.0

- **Cambio:** soporte de skins claras en `qml/Theme.qml` (`isLight`, `scrim`, `well`, `placeholder`,
  `shadow`, `glow` adaptado) y `qml/Ambient.qml` (suelo, focos y velo en Fluido), nueva skin clara
  integrada `skins/papel.json` (5 skins en una fila en `SettingsSheet.qml`), bloque «Acerca de» en
  Opciones › Cuenta (`AppSettings.appVersion`, `diagnostico`, `comprobarActualizacion`), `--set-skin`
  en `Main.qml`, y versión `1.0.0` en `Cargo.toml`, `login/Cargo.toml` y `scripts/arch/PKGBUILD`.
- **Cómo:** `RUSTFLAGS="-D warnings" cargo build --release`, `cargo test` (109/109 en verde),
  smoke test QML offscreen (`SMOKE QML OK`), y capturas en `HOME` aislado revisadas a ojo:
  `papel-inicio.png`, `papel-mesa.png`, `papel-opciones.png` y `cuenta-acerca-es.png`.
- **Resultado:** contraste nítido en Muro, Mesa de luz, barra de reproducción y Opciones con la skin
  clara «Papel»; las 5 skins alineadas en una fila; bloque «Acerca de» equilibrado en Cuenta.
- **Sin verificar:** «Fluido» y «Sonando» con música en skin clara; clic real en «Copiar diagnóstico»
  y «Buscar actualizaciones» en Windows y Linux.

## 2026-12-04 · Hito 4: internacionalización (`es`, `en`, `ja`) y selector de idioma

- **Cambio:** `src/i18n.rs`, `i18n/en.json`, `i18n/ja.json`, `AppSettings.traducciones`,
  `Theme.lang`/`t`/`tf`, opción `idioma` en Opciones › Apariencia, traducción de las vistas QML
  principales (incluidas descripciones de skins integradas y buscador de Opciones en los 3 idiomas)
  y de los avisos de `src/resolver.rs` y `src/library.rs` ([ADR-31](../../decisions/ADR-31-internacionalizacion-unificada.md)).
- **Cómo:** `RUSTFLAGS="-D warnings" cargo build --release`, `cargo test` (108/108 en verde,
  incluidas paridad de claves, marcadores `{0}`/`{1}` y cobertura de todas las llamadas `Theme.t`/
  `Theme.tf`/`i18n::t`/`i18n::tf`), y capturas en `HOME` aislado (`opciones-en.png`,
  `opciones-ja.png`, `idioma-en.png`, `idioma-ja.png`, `ventana-ja.png`) revisadas a ojo.
- **Resultado:** interfaz completa en inglés y japonés sin cortes ni elipsis en `TopNav`, barra
  lateral ni segmentos; cambio de idioma en caliente con `--set idioma`.
- **Sin verificar:** cambio interactivo con clic en Windows y Linux, y traducción de cadenas
  generadas dinámicamente dentro de Historia (`analitica.rs`, meses/hitos en Rust).

## 2026-12-04 · Hito 2: rediseño de Opciones (Propuesta A: Esencial + Avanzado + buscador)

- **Cambio:** `qml/SettingsSheet.qml` pasa a 6 categorías (`Letra` propia fuera de `Apariencia`),
  buscador instantáneo en la cabecera (`searchInput` + `searchResultsSection` + `EmptyState` +
  `handleEscape` desde `Main.qml`), acordeones plegables `DisclosureHeader` para opciones
  avanzadas y «Ajustes del decorado», y Sonando/Zen reunidos en `Vistas`.
- **Cómo:** `cargo build --release` sin avisos, `TMPDIR=/tmp cargo test` (95/95) y capturas
  `--settings-cat vistas`, `apariencia --settings-end` y `letra` revisadas a ojo (corregido el
  recorte de «Automático» subiendo el tope de ancho de segmentos a 430 px).
- **Sin verificar:** escritura interactiva en el buscador y apertura/cierre de acordeones con ratón
  y teclado reales.

## 2026-12-04 · Caché de tintes de carátula

- **Cambio:** `src/tintes.rs` nuevo (tintes en memoria de sesión y en `<caché>/musicplayer/tintes.json`,
  escritura atómica agrupada en un hilo, tope de 2000, clave sin tamaño) y dos invocables en
  `AppSettings` (`tintes`, `guardar_tinte`) para la regleta de Mesa de luz ([vistas](vistas.md)).
- **Cómo:** 4 pruebas de Rust (`tintes::tests`: clave, colores, escritura y relectura, tope), en
  `target/`; dos arranques con el mismo `HOME` de pruebas.
- **Resultado:** el archivo se escribe y el segundo arranque pinta la regleta entera al instante.
- **No verificado:** Linux y Windows (ruta de `dirs::cache_dir()`), cierre brusco con escritura
  pendiente.

## 2026-12-04 · Sin decorado en el modo Zen

- **Cambio:** la zona «sonando» (`Theme.decorZones`) ya no incluye el modo Zen: en Zen no salen el
  margen libre, la escucha tranquila ni el revelado al arrastrar (ver [ventana](ventana.md)).
- **Cómo:** captura `--zen` en release con `HOME` temporal (el decorado de prueba es «Ninguno»).
- **No verificado:** Zen con un decorado de carpeta puesto.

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

## 2026-12-04 · Decorados por zonas, imagen por zona y micro-acentos M1–M11 (rama `t3/decorados-por-zona`)

- **Cambio:** zonas del decorado y su resolución en `Theme.qml` (`decorZones`, `decorProfiles`,
  `decorZoneMap`, `decoradoFor`, `decoradoActivoEn`, `decoradoOpacidad`, `decorScale`,
  `decorSide`, `decorCalmMs`, modo nocturno con un temporizador de un disparo); `Decorado.qml` con
  `zona`, `recorte`, `maxHeight`, `fadeTop`, `saturation`; `shaders/arte.frag` con recorte,
  fundido de arriba y saturación; `qml/Prisma.qml`; `decorados_list` con `imagenes`, `recortes`,
  `alto` y `prisma` (`zone_images`); `Player.radioLoading`; filas nuevas y «Personalizar cada zona»
  en Opciones; sitios S1–S30 y M1–M11 en sus vistas.
- **Cómo:** `cargo build --release` sin avisos; `cargo test --release` (83); `docs.py check`;
  capturas `--shot` en release con `HOME` temporal, `MUSICPLAYER_SILENT=1`, `ralsei-llama` (la
  ilustración, con `recortes`) y `geometrico` (PNG generado), perfil Personalizado con
  `decoradoZona:estanterias = geometrico` y `decoradoZona:mini = ninguno`: Opciones › Apariencia
  (filas y lista de zonas con la miniatura de cada una), Plugins (ecualizador y figura al pie),
  Cuenta, «Sonando» (Grande con y sin letra), panel de cola corta, Hitos, fin del Muro, búsqueda
  vacía, Cubeta y Lomos (con el decorado geométrico), Inspeccionar, «Tu año», resumen mensual,
  detalle de álbum y mini sonando. Memoria y CPU con `/usr/bin/time -l`.
- **Resultado:** la imagen por zona cambia de verdad (Lomos y Cubeta pintan el geométrico, el mini
  no pinta nada en pausa por «Ninguno»). Con el perfil Personalizado la zona «fondo» se superponía
  a la figura del fin del Muro, de Cubeta, del detalle e Historia: ahora cede. Dos nombres de
  propiedad (`left`, `top`) chocaban con los de `Item` y tumbaban la carga de QML: renombrados.
  +6 MB de máximo residente en la búsqueda vacía, +10 MB en «Sonando», 0 % de CPU en reposo.
- **No verificado:** Linux, Windows, con sesión (guardar en playlist, «Me gusta»), los sitios
  temporales (escucha tranquila, revelado al arrastrar, Zen, latido y saludo), el modo nocturno a
  esas horas, la llama del mini en pausa, el guardián de la Órbita (ventana ≥ 1500 px con un
  artista), «Radio sin fin» buscando, otras skins, la app empaquetada.

## 2026-12-04 · Decorados y detalles prismáticos (rama `t3/decorados-ralsei-prisma`)

- **Cambio:** decorados en carpeta (`<config>/musicplayer/decorados/<id>/decorado.json`):
  `decorado`, `decorado_data`, `decorados`, `elegir_decorado`, `carpeta_decorados` y
  `decorados_en` en `src/settings.rs`; `Theme.decor*` y `Theme.prism*`; pieza `qml/Decorado.qml`
  con `shaders/arte.frag`; selector «Decorado» y filas `decoradoSitios` y `prisma` en Opciones ›
  Apariencia ([ADR-29](../../decisions/ADR-29-decorados-en-carpeta.md)).
- **Cómo:** `cargo build --release` sin avisos; `cargo test --release` (83, con
  `decorados_de_carpeta` y `preferencias_antiguas_sin_decorado`); `python3 scripts/docs.py check`;
  capturas `--shot` en release (`HOME` temporal, `MUSICPLAYER_SILENT=1`) con la ilustración de
  Ralsei como decorado de prueba (`mezcla: luz`, `umbral: 0.05`, paleta `prisma`): sección vacía
  (Vidrio y Neón), «Sonando» sin música, letra vacía en el panel, Opciones › Apariencia (selector y
  filas), «Ninguno» en la sección y en Opciones, y `--autoplay` para el prisma del progreso.
  Memoria y CPU con `/usr/bin/time -l` (ver «Medidas» de la ficha).
- **Resultado:** el recorte por luz funde sin rectángulo negro y conserva el sombrero y la túnica
  petróleo; con un fundido de borde de 0,06 la figura, cortada por el marco de la imagen, dejaba
  una línea vertical a la derecha: con 0,15 desaparece. En Opciones, a 0,34 de opacidad restaba
  legibilidad a las descripciones: queda a 0,2 y más pequeño. En «Grande», el recuadro de la cola
  está oculto sin música: el decorado va en el hueco de la carátula. Con el decorado a la vista,
  ~+9 MB de memoria máxima y la misma CPU en reposo; con «Ninguno», igual que antes.
- **No verificado:** Linux (Wayland), Windows, ventanas pequeñas, «Siempre» detrás de un Muro
  lleno (sin sesión, Me gusta quedó vacío), PNG con `mezcla: normal`, el destello de «Me gusta»
  (necesita sesión), la app empaquetada.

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
