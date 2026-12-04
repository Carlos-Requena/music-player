# Historial de verificación · Historia musical

Cómo se verificó esta área, fecha a fecha. Es un registro: las cifras y lo que «no se verificó»
son de cuando se escribieron. El estado actual está en su [ficha](../../areas/historia.md#estado-actual).

Lo nuevo va arriba: añade una sección `## AAAA-MM-DD · qué se verificó` encima de las anteriores.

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
