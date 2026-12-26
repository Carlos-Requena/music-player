# Historial de verificación · Historia musical

Cómo se verificó esta área, fecha a fecha. Es un registro: las cifras y lo que «no se verificó»
son de cuando se escribieron. El estado actual está en su [ficha](../../areas/historia.md#estado-actual).

Lo nuevo va arriba: añade una sección `## AAAA-MM-DD · qué se verificó` encima de las anteriores.

## 2026-12-26 · una sola racha, y la Historia en los tres idiomas (rama `feature/letra-viva`)

- Las rachas se contradecían: «Hoy» decía 503 días y Patrones, 401 (miraba 400 días atrás) con récord de 360 (solo el año). Las dos salen ya de toda la historia.
- Fechas, mezclas, sellos, hitos, avisos y Patrones llegaban en español en cualquier idioma: ahora pasan por `i18n`. Los hitos se guardan en español y se traducen al enseñarlos (`traduce_hito`); el resumen de un mes guarda su idioma. La prueba de claves mira también las subcarpetas de `src/`.
- El mosaico de cada mes repetía la carátula de un mismo disco (`mosaico`), y el del mes abierto no la cargaba nunca.
- **No se verificó:** los textos en japonés, con alguien que lo hable.

## 2026-12-26 · «De entonces a hoy» (rama `feature/letra-viva`)

- Con la demostración y `videoId` inventados: 38 canciones de noviembre de 2025 a diciembre de 2026, en orden y sin repetir, con la época
  en la cola. Por semanas, solo con la prueba de Rust.
- **Medida:** mezclas, 301 ms con 87 844 escuchas (241 sin el viaje).
- **No se verificó:** con la historia real.

## 2026-12-25 · Carátulas de lo importado de Takeout

- **Cambio:** `completar_fichas`, `ytm::track_details` (`music/get_queue`), `Registro::Pista`, `Almacen::completar`.
- **Cómo:** pruebas `las_fichas_completan_lo_importado_y_viajan_en_el_diario` y `fichas_por_posicion_y_con_miniatura_de_reserva`;
  la app en release con una copia de la historia real completa las 6 618 canciones que no tenían carátula; captura.
- **Sin verificar:** un corte de red o un bloqueo de YouTube a mitad; el equipo Windows real; que la 1.3.0 se salte los
  registros `pista` del diario se dedujo del código, no se probó.

## 2026-12-25 · Escuchas de YouTube Music repetidas entre equipos

- **Cambio:** `Almacen::buscar_y_duplicada` compara toda cruda `Y` con lo visto en otras consultas (antes, solo las que
  llegaban de otro equipo); la semana de YouTube Music se cuenta desde el domingo; `poner_al_dia` rehace el índice una vez.
- **Cómo:** pruebas `consultas_propias_no_repiten_lo_visto_en_otra` y `pone_al_dia_el_indice_solo_con_todos_los_diarios`;
  con copias de los diarios reales, el índice del Mac pasa de 1 354 a 895 escuchas y el de Windows, reconstruido, da el
  mismo total. Contra Takeout, los pares a menos de 2 min bajan de 198 a 19 y las escuchas con fila propia, de 554 a 549
  de 734. Importar después el Takeout entero deja 17 726 escuchas en 2026.
- **Se pierden al rehacer:** cinco escuchas saltadas a los 11–13 s que estaban en el índice y no en ningún diario.
- **Sin verificar:** la reparación en el equipo Windows real y con Google Drive sin conexión real.

## 2026-12-25 · Takeout real en japonés

- **Cambio:** `limpiar_titulo` quita el sufijo « を視聴しました»; pruebas `takeout_en_japones` y `limpieza`.
- **Cómo:** la exportación del propietario (123 989 entradas, 51 MB, `履歴/watch-history.json`, `header` «YouTube Music»)
  importada con `takeout::importar_archivo` y `Almacen::importar` en una copia de su historia: 27 509 aceptadas,
  26 755 nuevas y 754 unidas, 7 s en depuración; ningún título con el sufijo ni escucha sin artista; repetirla
  no añade nada.
- **Hallazgos:** este Takeout trae como mucho una escucha por canción y día UTC, la última (27 540 de 27 540), así que
  no sirve para decidir qué escuchas `Y` sobran. El 2026-12-04 a las 22:14 el Mac volvió a apuntar el historial
  entero (189 entradas), y las consultas propias no se comparan con las `Y` ya llegadas de otro equipo.
- **Sin verificar:** el diálogo de importar de la app con este archivo; el ZIP real (se probó la carpeta ya extraída).

## 2026-12-24 · Hoy, fichas, carrera, sellos, mezclas, comparar y la Travesía (ADR-40)

- **Cambio:** `analitica/memoria.rs` y once componentes de QML; «Tu año» deja las diapositivas. «Tal día como hoy» y la
  canción de hoy pasan de Hitos a Hoy.
- **Cómo:** cinco pruebas en `memoria.rs`; capturas de cada pantalla en 1440 × 900 y 1120 × 720, con Vidrio, Papel y Neón y con
  movimiento reducido (`--demo-historia`). Con una historia de prueba de 1 670 escuchas con vídeo real, cargada por la carpeta
  compartida: cada parada cambia a su canción, 50 s de muestras no añaden ninguna escucha y una canción elegida a mano, sí.
  Espacio, flechas y Esc, entrando por su botón.
- **Fallos que salieron al probar:** la música no arrancaba, «Tu año» no tomaba el foco, el contenido desaparecía
  al empezar a cerrarse y la obsesión del año sonaba en casi todas las paradas.
- **Sin verificar:** la historia real del propietario; con sesión («Guardar como playlist»); la rueda y el trackpad de verdad;
  abrir una mezcla; decorado en la portada; Linux y Windows (el sombreador se compila para ellos, pero no se ha visto).

## 2026-12-24 · Canciones, y todo lo que tiene nombre se pulsa

- **Cambio:** `CancionesView`, `Tocable`, `analitica::canciones` y `Library.abrirNombre`.
- **Cómo:** prueba `canciones_para_encontrar`; con `--demo-historia`, clics simulados en una canción de la lista
  y de un día, búsqueda «lem yone» y captura de un mes; ventana de 1120 × 720. Una canción sin `videoId` se
  busca (servidor local) y suena.
- **Sin verificar:** con la historia real; el menú del clic derecho; los tops de artistas y álbumes, los hitos y
  «Tu año» pulsados; con miles de canciones.

## 2026-12-23 · Color de carátula, fundido y sin cortes en el Río

- **Cambio:** el color salía de `almacen::color_de` (un tono al azar por nombre); ahora es el de la
  carátula (`Tintes`), mezclado con los días cercanos. Curva monótona de 256 muestras, hilo en los días
  vacíos, puntas desvanecidas, sin rayado de móvil. `thumb` en `dias[]`.
- **Cómo:** `cargo build --release` sin avisos, `cargo test` (109/109), `docs.py check` y capturas de mes
  y año con Vidrio y Papel (`--demo-historia`, que toma prestadas las carátulas de Álbumes). Medido: 1,29 s
  de CPU en 20 s y 346 MB, como antes.
- **Sin verificar:** con la historia real; Grafito, Neón y Medianoche.

## 2026-12-23 · Río con carátulas y respuesta al ratón (ADR-33)

- **Cambio:** `RioCaratulas`, `rio.frag` (eje que sigue al puntero, estela y vetas; fuera el destello y la
  ondulación automática) y `obras` por punto en `analitica::linea`.
- **Cómo:** `cargo build --release` sin avisos, `cargo test` (109/109), `python3 scripts/docs.py check`
  y capturas `--shot` revisadas a ojo, con `HOME` aislado, `MUSICPLAYER_SILENT=1`, sin sesión y el
  ratón simulado (`MUSICPLAYER_DEBUG_CLICK`).
- **Sin verificar:** con carátulas de verdad (la demostración no las trae: salen las siglas); pulsar una
  carátula del abanico; año y día con el ratón; Linux y Windows.

## 2026-12-04 · Hito 1: cierre limpio al salir y álbum en pistas

- **Cambio:** `historia::cerrar_y_volcar` y `historia::volcar`, llamados desde `PlayerRust::drop` y al salir de `main.rs` tras `drop(engine)`, para no perder la pista en curso al cerrar la app; propagación de `album` desde `ytm::Track` hasta `plugins::Track.album`.
- **Cómo:** `cargo build --release` sin avisos, `TMPDIR=/tmp cargo test` en verde y prueba `--autoplay` con cierre limpio (`EXIT=0`).
- **Sin verificar:** escucha real > 30 s interrumpida cerrando la ventana de la app empaquetada en los tres sistemas.

## 2026-12-04 · Sincronización de Historia por carpeta compartida (Google Drive)

- **Cómo:** en macOS (Apple Silicon), rama `t3/historia-carpeta-compartida-drive`:
  `cargo build --release` sin avisos, `TMPDIR=/tmp cargo test --release` (86 pruebas en verde,
  incluidas 5 pruebas nuevas multi-equipo `mac-aaaaaa` + `windows-bbbbbb` en
  `src/historia/almacen.rs` con carpetas temporales dentro de `target/` y pruebas de rutas
  `file:///` de macOS y Windows/UNC en `src/historia.rs`),
  `python3 scripts/docs.py index && python3 scripts/docs.py check` en verde, y 4 capturas `--shot`
  en release (`HOME=$(mktemp -d) MUSICPLAYER_SILENT=1`): Opciones › Reproducción sin carpeta
  configurada, con carpeta estilo Google Drive (2 equipos), con carpeta no montada (sin conexión)
  y sección Historia leyendo diarios compartidos de Mac y Windows.
- **Resultado:** cero errores y cero avisos de compilación ni de QML. Las pruebas verificaron copia
  inicial completa, separación estricta local (`historia.sqlite`, `equipo.json`) vs Drive (solo
  `diario-*.jsonl`), fusión con `Y` de ambos equipos sin duplicar, propagación de borrados y notas
  con resolución por marca de tiempo, lectura incremental por `diario_offset:<nombre>` resistente a
  líneas cortadas sin `\n`, comportamiento offline sin crear directorios sobre un montaje
  desmontado y `reconstruir()` completo desde diarios locales y compartidos. La revisión visual de
  las capturas detectó un aviso toast ligeramente truncado en el estado sin conexión y se acortó
  para encajar entero.
- **No verificado:** compilación y ejecución real en Windows, diálogos nativos `FolderDialog` con
  Google Drive para escritorio real (macOS `CloudStorage` y Windows unidad `G:\`), Linux.

## 2026-12-04 · Río Cromático GPU («Orgánica y Fluida», `shaders/rio.frag.qsb`) y opción `rioFlujo`

- **Cambio:** sustitución del `Canvas` completo en CPU de `RioCromatico.qml` por un `Canvas` oculto
  de `128×3 px` (~1,5 KB, muestreo Catmull-Rom) y el sombreador GPU `shaders/rio.frag.qsb` con
  morfismo real de forma y color, antialiasing con corrección de pendiente, profundidad vertical
  sedosa, núcleo luminoso, rayado móvil limpio, crestas elásticas en hover/scrub 1:1, destello
  expansivo en picos/hitos, sonda `TintProbe` compartida del día activo, despliegue fluido de
  sesiones, deslizamiento direccional en `HistoriaView` y opción configurable `rioFlujo`
  (`Continuo` / `Solo al interactuar`) en Opciones › Apariencia, aislada del desenfoque de
  `PlayerBar` vía `stageBackdrop`.
- **Cómo:** `scripts/shaders.sh`, `cargo build --release` sin avisos, `TMPDIR=/tmp cargo test
  --release` (81/81), `python3 scripts/docs.py index && python3 scripts/docs.py check`, capturas
  `--shot` en release (`HOME` temporal, `MUSICPLAYER_SILENT=1`, `--demo-historia`) de noviembre de
  2026 en Vidrio, Grafito, Neón, Medianoche y modo `Plano` con `rioFlujo: "no"`, más escala `Año` y
  Opciones › Apariencia; y mediciones de CPU (25 s acumulados × 2) y `phys_footprint` en Apple M4
  Pro (con la app instalada del propietario abierta).
- **Resultado:** cero errores de QML. La revisión visual inicial detectó que `onLineaChanged`
  construía la textura antes de reevaluar `riverSeries` (dejando `amp = 0`); al enlazar
  `onRiverSeriesChanged` y fijar tamaño explícito a `dataTexSource`, las 4 skins + `Plano` + `Año`
  renderizaron sin artefactos ni bandas. Medidas: Historia en reposo (`rioFlujo: "no"`) = 0,05–0,06 s
  en 25 s (~0,2 % CPU) y 253 MB; flujo continuo (`rioFlujo: "continuo"`, ~18 Hz) = 1,18–1,33 s en
  25 s (~4,7–5,3 % CPU) y 383–387 MB; Inicio con `rioFlujo: "continuo"` = 0,05 s en 25 s y 241 MB.
- **No verificado:** scrub 1:1 interactivo con ratón/trackpad real, destello al cruzar picos en
  vídeo, carátulas reales en `dayProbe`, Linux y Windows.

## 2026-12-04 · Decorados por zonas (rama `t3/decorados-por-zona`)

- **Cambio:** Portada y cierre de «Tu año» con la figura y barra prismática (S15), tarjeta editorial del mes (S28), Hito destacado con la figura entera (S18) e historia vacía (S15d).
- **Cómo y resultado:** capturas `--shot` en release con `HOME` temporal; detalle en el
  [historial de personalizacion](personalizacion.md) y [ADR-29](../../decisions/ADR-29-decorados-en-carpeta.md).
- **No verificado:** Linux, Windows, con sesión y los gestos temporales (ver personalizacion).

## 2026-12-04 · Interfaz completa de Historia musical (Estilo 3: Río Cromático)

- **Cómo:** en macOS (Apple Silicon), `cargo build --release` sin avisos, `TMPDIR=/tmp cargo test`
  (81 pruebas en verde), `python3 scripts/docs.py index && python3 scripts/docs.py check` en verde,
  comprobación automática de cero emojis Unicode en `qml/*.qml`, y 11 capturas `--shot` aisladas
  (`HOME=$(mktemp -d) MUSICPLAYER_SILENT=1 --demo-historia`) revisadas visualmente: Río Cromático
  en Vidrio (`mes` en diciembre y noviembre mediante clic simulado, y `ano`), en Neón (`mes`) y en
  Grafito (`ano`), Recopilación Mensual en cuadrícula anual y ficha abierta de `2026-03`, Patrones,
  Hitos, «Tu año 2026» a pantalla completa y Opciones › Reproducción (`Guardar historia local`).
- **Resultado:** cero errores y cero avisos de QML en stderr en las 11 ejecuciones. La revisión a
  ojo detectó y corrigió el enfoque inicial del cajón del día en `RioCromatico` (orden de evaluación
  de `linea.puntos`), el recorte de las etiquetas `00/06/12/18` del reloj circadiano 24 h en
  `PatronesHitosView`, el factor `× 100` en `comparativa.deltaPorcentaje` (`+98 %` en marzo de 2026),
  las fechas en los banners de huecos y tres avisos de propiedades QML (`ResumenMesView`,
  `PatronesHitosView`, `TuAnoView`).
- **No verificado:** carátulas reales de red, reproducción real vía `Historia.tracksReady`, fichas
  M2 (`ArtistHero`) y M3 (`NowPlayingView`) con escuchas reales, guardado en disco mediante los
  diálogos nativos (importar, exportar JSON/CSV y tarjeta PNG), skin Medianoche, modo `ambiente:
  plano` y `movimiento: reducido` en captura, Linux, Windows y medición de memoria con la sección
  abierta.

## 2026-12-04 · Núcleo Rust de la Historia (sin interfaz)

- **Cómo:** en el Mac del propietario (Apple Silicon), rama `t3/historia-musical-nucleo-rust`:
  `cargo build --release` sin avisos; `cargo test` (también con `TZ=Asia/Tokyo`,
  `Pacific/Kiritimati`, `America/Los_Angeles` y `Europe/Madrid`); `HOME=$(mktemp -d)
  MUSICPLAYER_SILENT=1 target/release/musicplayer --probe historia` y `--probe historia carga`;
  `--demo-historia --shot` con un bloque temporal en `Main.qml` (ya quitado) que llamaba a cada
  invocable de `Historia` e imprimía cada propiedad y señal; `--autoplay --then-next 30000` con
  `HOME` temporal y la sesión de mpv sin sonido.
- **Resultado:** todas las propiedades llegan a QML; de dos `loadLinea` seguidos solo se publica
  el último; `tracksReady`/`aviso` llegan («No hay canciones que se puedan reproducir…» en la
  demostración, que no tiene `videoId`); `setIncognito` cambia `incognito`. La captura real guardó
  la pista saltada a los 30 s (`segundos 30`, `saltada 1`, `contexto playlist`, `dispositivo mac`)
  en el diario y en el índice del `HOME` temporal. Tiempos con la demostración (5 172 escuchas):
  recopilación de un mes 3,9 ms, línea 6–9 ms, patrones 13,7 ms, «Tu año» 12,2 ms. Con 87 844
  escuchas: recopilación 68 ms, línea de mes/semana/día < 1 ms (158 ms la primera tras indexar),
  patrones 73 ms, «Tu año» 79 ms, hitos 61 ms, reconstruir 2,8 s, pico del proceso 33 MB, 27 MB
  de SQLite y 28,5 MB de diario. La primera versión de `candidatas` (con `OR`) recorría la tabla
  entera en cada inserción (más de 2 min para 100 000); con consultas por índice, 3,5 s.
- **No verificado:** nada con sesión real (`FEmusic_history`, sus continuaciones, el corte de
  «Hoy» con `utcOffsetMinutes`, `remove_history`), un Takeout real, Last.fm y ListenBrainz con
  cuentas reales, Linux, Windows, la memoria de la app con la sección abierta (aún sin interfaz) y
  la pista en curso al cerrar la app (se pierde: pendiente).
