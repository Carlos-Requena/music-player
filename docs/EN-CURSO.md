# Trabajo en curso

Nota de la tarea larga que está a medias, para quien la retome sin memoria de la conversación
(otra persona, otro agente o el mismo tras compactar el contexto). Cómo se usa:
[runbooks/retomar-trabajo.md](runbooks/retomar-trabajo.md).

- **Se actualiza al terminar cada paso**, no al final.
- **Se vacía al unir la rama** (deja solo «Ninguna tarea en curso»): lo que valga la pena guardar
  pasa antes a su ficha, a una ADR o al historial.

---

## Ejecutables en las publicaciones de GitHub · rama `feature/publicar-versiones`

- **Objetivo:** «un ejecutable sencillo de distribuir para Windows en el release de mi GitHub,
  igualmente para macOS» (el propietario, 2026-12-04).
- **Áreas:** [reproduccion](areas/reproduccion.md), [resolucion](areas/resolucion.md).
- **Decisiones tomadas en la conversación:** sin firma de pago (no tiene Apple Developer), escrita
  en [ADR-30](decisions/ADR-30-publicar-en-github-con-actions.md). Del agente, a confirmar: solo
  Apple Silicon, `.zip` portátil además del instalador, y que la app de macOS quite la cuarentena
  de sus auxiliares.
- **Hecho:** `audio::bundled_helpers`/`bundled_python`/`release_quarantine`, `daemon::interpreter`,
  `scripts/crear-app-macos.sh --distribuible`, `scripts/crear-instalador-windows.ps1 -Portable` y
  token de GitHub, `.github/workflows/publicar.yml`, `.github/notas-de-version.md`,
  [runbooks/publicar-version.md](runbooks/publicar-version.md), README, COMPILAR, TRAMPAS.
- **Verificado (2026-12-04, M4 Pro):** la app de `--distribuible` con los auxiliares en
  cuarentena, sin Homebrew y con `HOME` temporal suena (`sonando true`), usa su mpv y su Python
  y quita la cuarentena; el `.dmg` monta y su firma pasa `codesign --verify --deep --strict`.
- **Falta:** visto bueno para commit, push y pull request (el pull request lanza el workflow:
  Windows y la app de macOS 15 solo se compilan allí); revisar sus artefactos; que el
  propietario abra el `.dmg` descargado con «Abrir igualmente»; unir y publicar `v0.1.0`.
- **Cómo retomarla:** `git switch feature/publicar-versiones` y
  [runbooks/publicar-version.md](runbooks/publicar-version.md).

## Versión para la TV (webOS) · rama `feature/webos` (sin crear)

- **Objetivo:** «una versión de webOS (lo que utilizo para mi LG)» (el propietario, 2026-12-04).
- **Decisiones tomadas en la conversación** (falta escribirlas en una ADR y una ficha nueva al
  crear la rama): enfoque **C**, el núcleo Rust sin Qt (catálogo, vía rápida, letra) compilado
  para el procesador de la TV dentro del `.ipk` como servidor local, con una app web (HTML/JS) como
  interfaz; el mismo servidor puede correr en el Mac o el PC. Descartadas: A (reescribir el núcleo
  en JavaScript: dos núcleos) y B (solo con el ordenador encendido). La TV del propietario tiene
  **webOS 22 o posterior** (Chromium 87 o más nuevo).
- **Hecho:** propuestas de interfaz A «Muro en filas», B «Escenario» y C «Baldas de salón» en
  `propuestas/tv-webos.html` (fuera de git).
- **Falta:** que el propietario elija la interfaz; prueba de viabilidad en su TV (un `.ipk` que
  arranque un binario Rust para ARM desde el servicio JS, en modo desarrollador); sacar a un crate
  sin Qt lo que no depende de Qt (`ytm.rs`, `stream.rs`, `lyrics.rs` y la parte de cookies de
  `account.rs`); servidor HTTP con API y audio; app web; sesión enviada desde el escritorio;
  `.ipk` en el workflow de publicación.
- **Cuidado:** en la TV no hay yt-dlp ni deno: solo la vía rápida (`stream.rs`, cliente visionOS).

## Decorados por zonas · rama `t3/decorados-por-zona` (incluye la Fase 1 de `t3/decorados-ralsei-prisma`)

- **Objetivo:** la ilustración del propietario (Ralsei) en todos los sitios aprobados de las
  propuestas v1 y v2, con micro-acentos prismáticos M1–M11 y la imagen de cada zona cambiable
  aparte ([ADR-29](decisions/ADR-29-decorados-en-carpeta.md)).
- **Decisiones del propietario:** escala de v1 en Sonando, Lomos/Cubeta, búsqueda, mini e
  Historia; panel de cola algo menor que v1; Ralsei entero en Hitos, fin del Muro y guardar en
  playlist; «Me gusta» con la llama (v2); Opciones tal cual; `decoradoZona:<zona>` = principal,
  ninguno u otro decorado; preferencia en AGENTES §11.
- **Hecho:** núcleo (`Theme.qml`, `Decorado.qml`, `Prisma.qml`, `shaders/arte.frag`,
  `src/settings.rs`, `Player.radioLoading`), todos los sitios S1–S30 salvo los descartados, M1–M11,
  Opciones (filas y «Personalizar cada zona»), documentación, capturas en
  `propuestas/capturas-decorado-v2/` (fuera de git) y medidas.
- **Falta:** visto bueno del propietario para commit y merge (y unir con el trabajo paralelo en
  `Main.qml`, `NowPlayingView.qml`, `DetailView.qml`, `ArtistHero.qml`, `PlayerBar.qml`,
  `SettingsSheet.qml`); probar en CachyOS y con sesión; capturar los sitios temporales (escucha
  tranquila, Zen, revelado al arrastrar, latido, saludo).
- **Cómo retomarla:** `git switch t3/decorados-por-zona`, leer
  [areas/personalizacion.md](areas/personalizacion.md) y repetir las capturas con un `HOME`
  temporal con `decorados/ralsei-llama/` y un segundo decorado ([README](../README.md#decorados)).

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
