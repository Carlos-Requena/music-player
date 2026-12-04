# Trabajo en curso

Nota de la tarea larga que está a medias, para quien la retome sin memoria de la conversación
(otra persona, otro agente o el mismo tras compactar el contexto). Cómo se usa:
[runbooks/retomar-trabajo.md](runbooks/retomar-trabajo.md).

- **Se actualiza al terminar cada paso**, no al final.
- **Se vacía al unir la rama** (deja solo «Ninguna tarea en curso»): lo que valga la pena guardar
  pasa antes a su ficha, a una ADR o al historial.

---

## Hoja de ruta hacia `v1.0.0` · rama `feature/hito-1-paridad-diaria`

- **Objetivo:** llevar la aplicación a `v1.0.0` en macOS, Windows y Linux/CachyOS según el plan de
  [ROADMAP.md](ROADMAP.md), avanzando hito por hito.
- **Decisiones del propietario (2026-12-04):**
  - Los 3 sistemas (macOS, Windows, Linux/CachyOS) son obligatorios para `v1.0.0`; el propietario ya
    comprobó el funcionamiento general en Windows y Linux, salvo la carátula animada de Apple Music
    en Windows.
  - Distribución sin firma de pago ([ADR-30](decisions/ADR-30-publicar-en-github-con-actions.md));
    incluir `ffmpeg` en el instalador y el `.zip` portátil de Windows para la carátula animada.
  - Simplificar la hoja de Opciones (hoy sobrecargada), pasar **Mesa de luz** a vista por defecto de
    Álbumes y Playlists (`vistaColecciones`), y añadir el estilo visual de canciones del modo focal
    (`FocalTrackPill`) sin el carrusel móvil de `AlbumFocalHero`.
  - Traducir la interfaz a inglés y japonés; mostrar traducción y romaji de la letra solo cuando el
    idioma de la app esté en español.
  - Dejar la versión de TV (webOS) como hito separado posterior a 1.0.
- **Hecho:**
  - Hoja de ruta 1.0 unida en `master`.
  - **Hito 1** completo en `feature/hito-1-paridad-diaria`: carátula animada Windows (`animada::file_url`,
    `fs::rename` seguro, `ffmpeg`/`ffprobe` y `plugins\multimedia` en el instalador/portable),
    `historia::cerrar_y_volcar` al salir + `album` en `ytm::Track`/`plugins::Track`/controles
    multimedia, guardar/quitar álbumes y «Me gusta» en `ContextMenu.qml`, Explorar sin cuenta
    ListenBrainz («Según tus «Me gusta»» + «Álbumes más escuchados»), y resiliencia de sesión
    caducada, `yt-dlp` y recuperación de `mpv`. Verificado en macOS (release sin avisos, tests en
    verde, `--autoplay`, capturas y `--probe explore`).
- **Falta:** visto bueno del propietario para commit y merge de `feature/hito-1-paridad-diaria` a
  `master`; después pasar al **Hito 2** (propuestas visuales A/B/C para simplificar Opciones + Mesa
  de luz por defecto + estilo visual focal de canciones).
- **Cómo retomarla:** `git switch feature/hito-1-paridad-diaria` y revisar [ROADMAP.md](ROADMAP.md).

## Publicar `v0.1.0` · rama `feature/publicar-versiones` ya unida en `master`

- **Objetivo:** «un ejecutable sencillo de distribuir para Windows en el release de mi GitHub,
  igualmente para macOS» (el propietario, 2026-12-04). El código está en `master`
  ([ADR-30](decisions/ADR-30-publicar-en-github-con-actions.md)); etiquetado como `v0.1.0`.
- **Hecho:** Windows compila en Actions (instalador y `.zip`); la app de macOS completa los
  frameworks de Qt que `macdeployqt` no copia y compila con `LANG=C` (verificado en local).
- **Falta:** confirmar que la ejecución de la etiqueta `v0.1.0` (Actions › *Publicar versión*) acabó
  en verde con el `.dmg` de macOS 15, revisar/publicar el borrador en Releases y vaciar esta
  sección.
- **Cómo retomarla:** [runbooks/publicar-version.md](runbooks/publicar-version.md), desde el paso 5.

## Versión para la TV (webOS · posterior a 1.0) · rama `feature/webos` (sin crear)

- **Objetivo:** «una versión de webOS (lo que utilizo para mi LG)» (el propietario, 2026-12-04).
  Acordado como hito independiente tras `v1.0.0`.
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
