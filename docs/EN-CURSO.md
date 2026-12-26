# Trabajo en curso

Nota de la tarea larga que está a medias, para quien la retome sin memoria de la conversación
(otra persona, otro agente o el mismo tras compactar el contexto). Cómo se usa:
[runbooks/retomar-trabajo.md](runbooks/retomar-trabajo.md).

- **Se actualiza al terminar cada paso**, no al final.
- **Se vacía al unir la rama** (deja solo «Ninguna tarea en curso»): lo que valga la pena guardar
  pasa antes a su ficha, a una ADR o al historial.

---

## 19 funciones de otros reproductores · rama `feature/letra-viva`

- **Objetivo:** «barajar todas las opciones y caracteristicas de Plexamp para ver que incluir en mi aplicacion» y,
  vista la comparativa (`propuestas/comparativa-reproductores.html`, fuera de git), «vas a hacer todo» (el
  propietario, 2026-12-26), con esta lista. Lo implementa un agente, bloque a bloque, y se revisa cada uno.
- **Sin parar entre bloques:** «quiero que hagas todas las fases igualmente porque me voy a dormir» (2026-12-26). Las
  dudas se resuelven con lo más prudente y se apuntan aquí para contárselas; el commit sigue esperando su visto bueno.
- **Bloques, en orden** (se tacha aquí al terminar cada uno):
  1. ~~Que la música no se pare al acabar · Elegir por dónde suena (con su ecualizador) · Corrección para auriculares.~~
     Hecho ([reproduccion](areas/reproduccion.md), [ADR-42](decisions/ADR-42-salida-de-audio-y-ecualizador-por-salida.md)).
  2. ~~Guardar lo que vas oyendo · Llevarte los ajustes a otro equipo · Guardar y vaciar la cola.~~ Hecho
     ([ADR-43](decisions/ADR-43-lo-que-oyes-se-guarda-solo.md), [ADR-44](decisions/ADR-44-los-ajustes-viajan-con-un-clic.md)).
  3. ~~Analizar cada canción una vez · La forma de la canción en la barra · Fundido que escucha cada final.~~ Hecho
     ([ADR-45](decisions/ADR-45-cada-cancion-se-analiza-una-vez.md)). La silueta, solo en Horizonte.
  4. ~~Sugerencias al pie de tus listas · Mezcla de los artistas que elijas · Radio de tu propia historia · Etiquetas
     tuyas · Listas que se hacen solas con tus reglas.~~ Hecho ([mias](areas/mias.md),
     [ADR-46](decisions/ADR-46-etiquetas-y-listas-son-datos-del-propietario.md)).
  5. ~~Un DJ que mete canciones entre las tuyas · Fijar lo tuyo y ordenar Inicio.~~ Hecho
     ([ADR-47](decisions/ADR-47-el-dj-marca-lo-suyo-y-no-toca-lo-tuyo.md), [ADR-48](decisions/ADR-48-lo-tuyo-en-inicio-y-filas-que-se-reconocen.md)).
  6. ~~Botones en la barra de tareas de Windows · Velocidad y tono · Ver qué le pasa al sonido.~~ Hecho
     ([ADR-49](decisions/ADR-49-la-velocidad-separa-el-reloj-de-la-cancion.md), [probar-windows](runbooks/probar-windows.md)).
- **Aspecto, elegido por el propietario** (`propuestas/tres-decisiones.html`, 2026-12-26):
  - **Reglas de las listas: una frase.** «Canciones que he oído [más de 10 veces], pero no [en 3 meses]…»: se
    pulsa lo resaltado y se cambia, con «+ otra regla» y, debajo, carátulas y cuántas canciones salen ahora.
  - **DJ: asoma y lo cuenta.** La mascota sale solo al empezar una canción suya, dice por qué la ha metido unos
    segundos y se agacha; en la cola, sus canciones llevan una marca. Sin mascota puesta, lo dice la tarjeta de «A
    continuación», con su firma.
  - **Lo suyo en Inicio: accesos arriba.** Hasta ocho fichas bajas sobre las recomendaciones, que siguen a la
    vista; se ordenan arrastrando.
- **No elegidas** (no hacerlas de paso): quitar silencios, atajos globales, visualizador, compartir como imagen,
  mezcla de DJ al compás y el resto de la comparativa.
- **Comprobado, para no repetirlo:**
  - **El mpv empaquetado** trae `crossfeed`, `rubberband`, `aspectralstats`, `aexciter` y `stereotools`; `bs2b`, no.
    `--audio-device=help` da las salidas.
  - **Sugerencias en las listas propias:** YouTube Music las pone bajo la lista; `ytm::playlist_page` las deja fuera.
  - **De qué anime es una canción:** `api.animethemes.moe` contesta 503 a las peticiones automáticas.
- **Falta:** que el propietario recorra esta lista (lo que no se ha podido probar sin él) y dé el visto bueno al commit.
  - **De oído, con música de verdad:**
    - [ ] Seguir con algo parecido al acabar un disco, y el fundido «Según la canción».
    - [ ] La corrección de sus auriculares y un ecualizador solo para una salida.
    - [ ] Desenchufar los auriculares con música: sigue por los altavoces y vuelve al enchufarlos.
    - [ ] Velocidad a 0,75× y 1,5×, y el tono; moverlos mientras suena.
    - [ ] La silueta de Horizonte con canciones suyas.
  - **Con su cuenta:**
    - [ ] «Encajarían aquí» al pie de una playlist suya: que salgan, añadir una y «Otras».
    - [ ] Guardar la cola y una lista que se hace sola como playlist.
    - [ ] Premium: lo que vas oyendo guardado y sustituido por la Premium; el relevo con una canción del DJ y a otra velocidad.
    - [ ] Inicio con sus filas («Vuelve a escucharlo»…): ordenarlas, ocultar alguna y ver al día siguiente que sigue igual.
  - **Con su historia:**
    - [ ] «De entonces a hoy», las listas con reglas (que los números cuadren) y el DJ en «Tu historia».
  - **En la app:**
    - [ ] El DJ con su mascota: no tiene pose `dj` y usa la sustituta. También con el mini abierto.
    - [ ] El panel del sonido con una canción Premium y su salida de verdad (con una normal de internet, ya visto).
    - [ ] Discord y el Centro de control a otra velocidad: que el tiempo cuadre.
    - [ ] «Salida de audio» en el menú de la bandeja, y el selector de archivos al guardar y traer los ajustes.
    - [ ] Lo que vas oyendo en incógnito (no se guarda) y con el disco lleno.
    - [ ] Los textos en japonés, con alguien que lo hable: la frase de las listas, el DJ y el panel del sonido.
  - **Entre sus dos equipos:** [ ] traer los ajustes del Mac en el PC, con etiquetas, listas y lo fijado en Inicio.
  - **En Windows:** [ ] los doce pasos de [probar-windows](runbooks/probar-windows.md). La app entera no se ha compilado allí con
    estos cambios.
  - **En Linux:** [ ] nada de esta tanda se ha probado; lo primero, que `mpv` tenga `rubberband` y la lista de salidas.
- **El clic derecho, más corto:** hecho. «siento que el click derecho ha escalado demasiado» (el propietario, 2026-12-26); de tres propuestas
  (`propuestas/clic-derecho.html`) se queda con la A, Botones arriba, tras probar la B, Lo de siempre y «Más» ([ventana](areas/ventana.md)).
- **Canciones guardadas en japonés:** hecho ([ADR-50](decisions/ADR-50-la-edicion-de-aqui-por-el-disco.md)). «canciones japonesas de hoyo-mix no
  funcionan […] en mi playlist la guarde en japones» (el propietario, 2026-12-26).
  - [ ] Con su cuenta y Premium: poner su playlist en japonés, que suene, que siga con la siguiente y que pase a Premium.
- **Lo que sigue:** «Mi intencion es en este chat pulir todos los detalles de esta app» (el propietario, 2026-12-26).
- **Opciones, sin agobio:** hecho ([ADR-51](decisions/ADR-51-opciones-portada-y-una-linea-por-opcion.md)). «da hasta cosa entrar de lo cargado que
  esta» (el propietario, 2026-12-26); de tres propuestas (`propuestas/opciones.html`) eligió la B, Portada, con ajustes en cada pantalla.
  - [ ] Que la recorra él: conectar Last.fm o ListenBrainz, la carpeta compartida y guardar una copia desde la hoja nueva.
  - [ ] El manual: `docs/guia/capitulos/` está al día, pero `docs/guia/guia.pdf` hay que volver a generarlo (aquí no hay LaTeX).
- **Repaso de la app** (2026-12-26): el propietario eligió de la lista los puntos 1, 5, 7 a 12 y 15 a 20, y pidió arreglar el DJ y el
  desplazamiento de las playlists. Hecho. El 13 (canciones sin nombre) se queda como está, a su gusto.
  - **No elegidos, sin hacer:** 3 (sin red, el detalle se abre en blanco), 4 (las carátulas no se guardan en disco), 6 (en la Clásica, las
    pestañas tapan los ajustes) y 14 (Álbumes sin rótulos). El 2 (la copia que se vaciaba sin red) entró con el 5.
  - [ ] Con su cuenta: el corazón de una canción antigua, el refresco a la media hora, y lo que tarda la primera japonesa con Premium.
  - [ ] Con su ratón o su trackpad: la rueda que acelera y arrastrar la barra de una lista larga.
- **Cómo retomarla:** `git status`, este orden y la ficha del área de cada bloque. Nada tiene commit: se pide al
  propietario al terminar.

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
