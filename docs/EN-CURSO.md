# Trabajo en curso

Nota de la tarea larga que está a medias, para quien la retome sin memoria de la conversación
(otra persona, otro agente o el mismo tras compactar el contexto). Cómo se usa:
[runbooks/retomar-trabajo.md](runbooks/retomar-trabajo.md).

- **Se actualiza al terminar cada paso**, no al final.
- **Se vacía al unir la rama** (deja solo «Ninguna tarea en curso»): lo que valga la pena guardar
  pasa antes a su ficha, a una ADR o al historial.

---

## Hoja de ruta hacia `v1.0.0` · rama `feature/hito-4-idiomas-y-traduccion-letra`

- **Objetivo:** llevar la aplicación a `v1.0.0` en macOS, Windows y Linux/CachyOS según el plan de
  [ROADMAP.md](ROADMAP.md), avanzando hito por hito.
- **Decisiones del propietario (2026-12-04):**
  - Los 3 sistemas (macOS, Windows, Linux/CachyOS) son obligatorios para `v1.0.0`; distribución sin
    firma de pago ([ADR-30](decisions/ADR-30-publicar-en-github-con-actions.md)); incluir `ffmpeg`
    en Windows; versión de TV (webOS) como hito separado tras 1.0.
  - Opciones con **Propuesta A (Esencial + Avanzado + buscador)**, **Mesa de luz** por defecto para
    Álbumes y Playlists (`vistaColecciones`), y estilo visual **Píldoras** (`FocalTrackPill`) en
    detalle de álbumes y playlists sin carrusel móvil.
  - Traducir la interfaz a inglés y japonés; traducción/romaji de la letra solo cuando la interfaz
    esté en español ([ADR-31](decisions/ADR-31-internacionalizacion-unificada.md)).
- **Hecho:**
  - Hoja de ruta 1.0, **Hito 1**, **Hito 2** y **Hito 3** unidos en `master`.
  - **Hito 4** completo en `feature/hito-4-idiomas-y-traduccion-letra`:
    [ADR-31](decisions/ADR-31-internacionalizacion-unificada.md), `src/i18n.rs`, `i18n/en.json`,
    `i18n/ja.json`, `AppSettings.traducciones`, `Theme.lang`/`t`/`tf`, opción `idioma` en
    Apariencia, traducción de vistas QML y mensajes de Rust, y romaji + traducción de letra de
    NetEase y Kugou en `LyricsView.qml` solo cuando `Theme.lang === "es"` (`letraTraduccion`).
- **Falta:** visto bueno del propietario para commit y merge de
  `feature/hito-4-idiomas-y-traduccion-letra` a `master`; después pasar al **Hito 5** (rendimiento,
  memoria al minimizar en macOS, skins claras y acabado 1.0).
- **Cómo retomarla:** `git switch feature/hito-4-idiomas-y-traduccion-letra` y revisar
  [ROADMAP.md](ROADMAP.md).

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
