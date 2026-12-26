# Trabajo en curso

Nota de la tarea larga que está a medias, para quien la retome sin memoria de la conversación
(otra persona, otro agente o el mismo tras compactar el contexto). Cómo se usa:
[runbooks/retomar-trabajo.md](runbooks/retomar-trabajo.md).

- **Se actualiza al terminar cada paso**, no al final.
- **Se vacía al unir la rama** (deja solo «Ninguna tarea en curso»): lo que valga la pena guardar
  pasa antes a su ficha, a una ADR o al historial.

---

## Comprobar la 1.4.0 en los equipos del propietario

La 1.4.0 (19 funciones, letra viva, clic derecho corto, Opciones en portada, repaso de la app y cápsula «Compacta») está unida en
`master`. Lo que solo se puede probar con su cuenta, su música y sus equipos:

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
    los cambios de la 1.4.0.
  - **En Linux:** [ ] nada de la 1.4.0 se ha probado; lo primero, que `mpv` tenga `rubberband` y la lista de salidas.
  - **Lo último:**
    - [ ] Su playlist guardada en japonés: que suene, que siga con la siguiente y que pase a Premium; y lo que tarda la primera.
    - [ ] El corazón de una canción antigua y el refresco solo, a la media hora.
    - [ ] La rueda que acelera, arrastrar la barra de una lista larga y la de volumen, sobre el altavoz.
    - [ ] Abrir y cerrar la letra, a ojo, en su pantalla.
    - [ ] En Opciones: conectar Last.fm o ListenBrainz, la carpeta compartida y guardar una copia.
- **Pendiente, sin elegir por el propietario:** sin red, el detalle se abre en blanco y las carátulas no se guardan en disco; en «Sonando»
  Clásica, las pestañas tapan el botón de ajustes; y Álbumes, con muchos discos, no tiene rótulos.
- **El manual:** `docs/guia/capitulos/` está al día; `docs/guia/guia.pdf` hay que volver a generarlo (hace falta LaTeX).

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
