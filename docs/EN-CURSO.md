# Trabajo en curso

Nota de la tarea larga que está a medias, para quien la retome sin memoria de la conversación
(otra persona, otro agente o el mismo tras compactar el contexto). Cómo se usa:
[runbooks/retomar-trabajo.md](runbooks/retomar-trabajo.md).

- **Se actualiza al terminar cada paso**, no al final.
- **Se vacía al unir la rama** (deja solo «Ninguna tarea en curso»): lo que valga la pena guardar
  pasa antes a su ficha, a una ADR o al historial.

---

## Historia musical y sistema de movimiento · rama `feature/historia-musical`

- **Objetivo:** reforzar la interfaz con movimiento («Coreografía fluida», sin emojis) e implantar
  la sección «Historia» con estilo «Río Cromático» (registro local fusionado con móvil y pasado,
  línea temporal, recopilación mensual, patrones, hitos y «Tu año 2026»).
- **Áreas:** [historia](areas/historia.md) (nueva), [interfaz-comun](areas/interfaz-comun.md),
  [personalizacion](areas/personalizacion.md), [ventana](areas/ventana.md), [vistas](areas/vistas.md),
  [detalle](areas/detalle.md), [reproduccion](areas/reproduccion.md), [plugins](areas/plugins.md),
  [catalogo](areas/catalogo.md), [mascotas](areas/mascotas.md), [letra](areas/letra.md).
- **Decisiones tomadas en la conversación:** movimiento «Coreografía fluida» y cero emojis en la
  interfaz ([DISENO-Y-MOVIMIENTO.md](DISENO-Y-MOVIMIENTO.md),
  [ADR-26](decisions/ADR-26-movimiento-interaccion-y-microinteracciones.md)); almacenamiento S-A
  diario + SQLite ([ADR-27](decisions/ADR-27-historia-local-con-diario-y-sqlite.md)); fusión por
  reglas ([ADR-28](decisions/ADR-28-fusion-de-fuentes-de-escucha.md)); estilo «Río Cromático»;
  preferencias en AGENTES §11.
- **Hecho:** sistema de movimiento y skill `.agents/skills/qml-motion/SKILL.md`, núcleo Rust
  completo (`src/historia.rs`, `src/historia/`, hooks en `player.rs`, `plugins.rs`, `settings.rs`,
  `ytm.rs`, `main.rs`) e interfaz completa (`HistoriaView.qml`, `RioCromatico.qml`,
  `ResumenMesView.qml`, `PatronesHitosView.qml`, `TuAnoView.qml`, `ToastStack.qml`,
  micro-integraciones en `ArtistHero.qml`, `NowPlayingView.qml`, `SettingsSheet.qml` y `TopNav.qml`).
- **Falta:** visto bueno del propietario para cerrar commits/merge a `master`; probar con su sesión
  real (`FEmusic_history`, Takeout real, Last.fm/ListenBrainz reales); medir memoria en release con
  Historia abierta; guardar la pista en curso al cerrar la app.
- **Cómo retomarla:** `git switch feature/historia-musical`, leer
  [areas/historia.md](areas/historia.md) y lanzar
  `HOME=$(mktemp -d) MUSICPLAYER_SILENT=1 ./target/release/musicplayer --demo-historia --section historial`.
- **Cuidado:** un puente cxx-qt no puede ir en `src/historia/mod.rs` (TRAMPAS).

## Versión de Windows · rama `feature/windows`

- **Objetivo:** «Ahora hace falta una versión para windows» (el propietario).
- **Áreas:** [reproduccion](areas/reproduccion.md), [sesion](areas/sesion.md),
  [plugins](areas/plugins.md), [resolucion](areas/resolucion.md), [ventana](areas/ventana.md).
- **Decisiones tomadas en la conversación:** inicio de sesión con WebView2 (preguntó si tenía poca
  resolución: no, si se declara el DPI por monitor) e instalador `.exe` con Inno Setup. Escritas
  en [ADR-24](decisions/ADR-24-version-de-windows.md) y en AGENTES §11.
- **Hecho:** código de Windows (`src/tuberia.rs`, `audio::command`, Discord, señales, controles
  multimedia, `login/src/login_windows.rs`), `scripts/crear-instalador-windows.ps1`,
  `scripts/windows/reproductor.iss`, `assets/icon.ico` y la documentación. En macOS: release sin
  avisos, `cargo test`, `docs.py check`, `--autoplay` y captura de Opciones › Cuenta. Para Windows,
  solo `cargo check` desde macOS de lo que no usa Qt.
- **Falta:** compilar y probar en un PC con Windows: `scripts\crear-instalador-windows.ps1`,
  instalar, que suene, iniciar sesión con WebView2 (nitidez a 125–150 %), Discord, teclas
  multimedia, que no aparezcan consolas y que al cerrar no quede ningún `mpv.exe`. Apuntar lo
  visto en el historial de cada área y vaciar esta nota.
- **Cómo retomarla:** `git switch feature/windows` y [COMPILAR.md, Windows](../COMPILAR.md#windows).
- **Cuidado:** `player.rs`, `main.rs` y `signals.cpp` no se han compilado nunca para Windows; los
  primeros errores de compilación saldrán ahí.

<!--
Esqueleto (cópialo encima de «Ninguna tarea en curso» y bórrala):

## <Tarea> · rama `<feature/nombre>`

- **Objetivo:** <qué pidió el propietario, con sus palabras si importan>.
- **Áreas:** [<area>](areas/<area>.md).
- **Decisiones tomadas en la conversación:** <cada una, con dónde se ha escrito ya (ficha, ADR,
  AGENTES §11) o «falta escribirla»>.
- **Hecho:** <pasos terminados, con el commit si lo hay>.
- **Falta:** <pasos, en orden>.
- **Cómo retomarla:** <el primer comando o archivo que hay que abrir>.
- **Cuidado:** <lo que se probó y no funcionó, para no repetirlo>.
-->
