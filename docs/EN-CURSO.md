# Trabajo en curso

Nota de la tarea larga que está a medias, para quien la retome sin memoria de la conversación
(otra persona, otro agente o el mismo tras compactar el contexto). Cómo se usa:
[runbooks/retomar-trabajo.md](runbooks/retomar-trabajo.md).

- **Se actualiza al terminar cada paso**, no al final.
- **Se vacía al unir la rama** (deja solo «Ninguna tarea en curso»): lo que valga la pena guardar
  pasa antes a su ficha, a una ADR o al historial.

---

## Qué incluir de otros reproductores · sin rama todavía

- **Objetivo:** «barajar todas las opciones y caracteristicas de Plexamp para ver que incluir en mi aplicacion
  y ver que faltaria por poner», contrastando también con Swinsian, foobar2000, MusicBee «o mas si consideras
  que hay mejores en el mercado» (el propietario, 2026-12-26).
- **Hecho:** la comparativa, `propuestas/comparativa-reproductores.html` (fuera de git), con las fuentes al pie.
- **Comprobado, para no repetirlo:**
  - **Al acabar un disco o una lista la música se para:** `Event::Ended` de `src/player.rs`, cuando `tras_esta`
    no da nada. `ytm::queue_page(<última canción>, "")` y `radio_more` ya saben seguir.
  - **Corrección para auriculares:** los `FixedBandEQ.txt` de [AutoEq](https://github.com/jaakkopasanen/AutoEq)
    (licencia MIT, índice en `results/INDEX.md`) usan las mismas diez bandas que `EQ_BANDS` y su Q de 1,41 es
    la octava de `effects_chain`: se cargan tal cual.
  - **Analizar una canción entera** (volumen, silencios, compás) con `astats` y `ametadata=print:file=`: 4
    minutos en 0,8 s y 125 MB de pico con el mpv de la app (`--ao=null --ao-null-untimed=yes`), y en 0,3 s y
    16 MB con ffmpeg, que no va en el `.dmg` de macOS. El compás, solo probado con un tono sintético.
  - **El mpv empaquetado** trae `crossfeed`, `rubberband`, `aspectralstats`, `aexciter` y `stereotools`; `bs2b`, no.
    `--audio-device=help` da las salidas.
  - **Sugerencias en las listas propias:** YouTube Music las pone bajo la lista; `ytm::playlist_page` las deja fuera.
  - **De qué anime es una canción:** `api.animethemes.moe` contesta 503 a las peticiones automáticas.
- **Falta:** que elija. Lo visual, con propuestas antes de hacerlo.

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
