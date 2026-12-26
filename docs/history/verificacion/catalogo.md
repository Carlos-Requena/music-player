# Historial de verificación · Catálogo de YouTube Music

Cómo se verificó esta área, fecha a fecha. Es un registro: las cifras y lo que «no se verificó»
son de cuando se escribieron. El estado actual está en su [ficha](../../areas/catalogo.md#estado-actual).

Lo nuevo va arriba: añade una sección `## AAAA-MM-DD · qué se verificó` encima de las anteriores.

## 2026-12-26 · «Me gusta» entero y secciones que se refrescan (rama `feature/letra-viva`)

- El corazón solo miraba las 60 primeras (`ZONE_LIMIT`), y la sección acababa en «Fin · 60 elementos». Con 280 en el servidor de pruebas: «Fin · 280 elementos».
- Un arranque sin red dejaba la copia de «Me gusta» en 0 (de 60) y la del historial en 0 (de 161). Ahora se quedan.
- Inicio, Explorar, Álbumes y Playlists solo se cargaban al abrir la app.
- Memoria a los 13 s (sin ventana, 1440×900, tres veces): 126–134 MB frente a 118–121 del binario anterior.
- **No se verificó:** con la cuenta del propietario; el refresco solo a la media hora (se comprobó el manual).

## 2026-12-26 · sugerencias y mezcla de artistas (rama `feature/letra-viva`)

- **Sugerencias**, con un servidor de pruebas y una sesión falsa: la página de la lista solo se pide al abrir; al llegar abajo, una
  petición; sin continuación, tres radios. Dos «+» seguidos llegan en orden.
- **Mezcla:** YOASOBI, Kenshi Yonezu y uno buscado: 60 canciones con cuatro peticiones (una búsqueda y tres radios), aparte de buscar al
  artista. Con YouTube Music de verdad y sin sesión, LiSA y RADWIMPS: 60 canciones. Se colaban canciones de LISA; ahora
  cuentan las mayúsculas si hay con qué distinguir (prueba de Rust, no repetido con la red).
- **No se verificó:** las sugerencias de una playlist real, que piden sesión.

## 2026-12-24 · abrir una canción, un artista o un álbum por su nombre

- **Cómo:** prueba `la_cancion_que_se_busca_por_su_nombre` y un clic simulado en la Historia con un servidor
  local que imita la búsqueda (`MUSICPLAYER_DEBUG_API`): elige la segunda, que es la buena, y suena.
- **Sin verificar:** contra YouTube Music de verdad: `search` devolvía 403 a todo, también a `--probe search`.
  Artistas y álbumes por su nombre.

## 2026-12-24 · selección múltiple, mover, seguir, novedades y «No me gusta»

- **Cómo:** la API falsa local con una cuenta inventada y clics simulados con ⌘ y Mayús
  (`MUSICPLAYER_DEBUG_CLICK`), mirando las peticiones que recibe y las capturas.
- **Resultado:** tramos y ⌘A (160 en «Me gusta»); quitar 3 de una vez; guardarlas en una playlist nueva;
  mover una arrastrando; seguir y dejar de seguir; la fila «De tus artistas» y su punto; «No me gusta» salta la
  canción.
- **No verificado:** con una cuenta real; arrastrar con un ratón de verdad.

## 2026-12-24 · filtrar, ordenar, playlists propias y enlaces

- **Cómo:** una API falsa en Python en `127.0.0.1` con una cuenta inventada y `MUSICPLAYER_DEBUG_API`;
  clics y teclas simulados. Peticiones recibidas: `playlist/create` con `PRIVATE`, `browse/edit_playlist`
  solo con `ACTION_SET_PLAYLIST_NAME` al cambiar el nombre, `ACTION_REMOVE_VIDEO` con su `setVideoId` y
  `playlist/delete` tras la confirmación.
- **Resultado:** «Me gusta» filtrada, 20 de 160 (dos páginas); una lista ajena no ofrece editar; una
  playlist real sin sesión, 4 de 50. `cargo test`: enlaces, peticiones, cabecera propia y cambios.
- **No verificado:** con una cuenta real.

## 2026-12-04 · Hito 1: guardar álbumes, álbum en pistas, sesión caducada y Explorar sin ListenBrainz

- **Cambio:** `ytm::save_album` y `ytm::remove_album` + `Library.saveAlbum` / `albumGuardado` + `Catalog.isLiked` / `isSavedAlbum`; `ytm::Track.album` poblado en `item_track`, `track_row` y `panel_tracks`; aviso de sesión caducada ante 401/403 con sesión en `ytm::post_client`; `set_playlist_cover` normaliza URLs Windows vía `historia::ruta_local`; Explorar sin cuenta ListenBrainz añade «Álbumes más escuchados» (`/stats/sitewide/releases`) y «Según tus «Me gusta»» con sesión.
- **Cómo:** `cargo build --release` sin avisos, `TMPDIR=/tmp cargo test` en verde (incluye `dedupe_albumes_por_artista_y_titulo` y álbum en `pista_de_una_cancion_de_zona`) y `--probe explore` sin sesión (14 álbumes más escuchados + 30 canciones).
- **Sin verificar:** `save_album`/`remove_album`, `like`/`remove_like` y «Según tus «Me gusta»» con sesión real; `set_playlist_cover` en Windows.

## 2026-11-21 · Recomendados en Explorar y categorías como detalle (en `master`)

- **Cambio:** `ytm::recomendados` (filas de canciones del Inicio, reconocidas por su forma),
  delante de Explorar con las dos fuentes (`with_recomendados`), a la vez que `FEmusic_explore`;
  si falla, se queda la copia guardada. `Library.openZona` abre una categoría como detalle sin red
  (`ytm::item_track`, `ytm::all_songs`). Sonda `--probe recomendados`
  ([ADR-22](../../decisions/ADR-22-explorar-por-categorias-con-recomendados.md)).
- **Verificado:** `--probe recomendados` sin sesión, siete veces: 11–33 canciones, nunca vacía.
  El Inicio sin sesión en japonés y en español da la fila con la misma forma («Selecciones
  rápidas», «Mixes de canciones», 「曲のミックス」). Explorar en la app: Recomendados primera;
  su detalle con 20 canciones y el artista bien leído; «Aleatorio» desde él con `--autoplay
  --open --shuffle`: `sonando true`, sin error, cola 20, arranque en 123 ms. `cargo test` (prueba
  nueva de `item_track`).
- **No verificado:** con sesión (la fila personalizada y su forma), con la cuenta en japonés;
  Explorar de ListenBrainz con Recomendados delante (se compiló, no se abrió).

## 2026-11-21 · «Relacionado» y continuación de la radio (en `master`)

- **Cambio:** `ytm::related`, `Library.open_song_related` (`openRelated(item, "related")`),
  `ytm::queue_page`, `ytm::queue_more` y `panel_tracks`; sondas `--probe related` y `radio`.
- **Verificado:** `--probe related 3qmkPx8R--Y`: 20 canciones en «También te puede interesar»,
  «Listas recomendadas» (10), «Artistas similares» (10) y «Toby Fox» (16).
- **No verificado:** una canción sin pestaña «Relacionado» (debería avisar «No se pudieron cargar
  los relacionados»); con sesión.

## 2026-11-18 · Ir al álbum o al artista (rama `feature/artista-y-ecualizador`)

- **Cambio:** `ytm::song_links`, `ytm::album_info`, `header_thumb` y `Library.openRelated` con su
  aviso; sonda `--probe links ID`. `playlist_tracks` toma la carátula de la cabecera (`thumbnail`),
  no la foto del artista (`straplineThumbnail`).
- **Verificado:** `--probe links` con dos videoclips (dQw4w9WgXcQ, kJQP7kiw5Fk): álbum, su lista
  y artista correctos; en la app, búsqueda «despacito» → clic derecho en la canción → «Ir al
  álbum» abre «Despacito (con Daddy Yankee)» con su carátula y su canción, y «Ver artista» abre
  Luis Fonsi con sus canciones.
- **No verificado:** con sesión; una canción sin álbum (el aviso); «Ver artista» de un álbum y
  desde la cola.

## 2026-11-17 · Fuente de Explorar a elegir y sección Historial (rama `feature/explorar-listenbrainz`)

- **Cambio:** opción `explorarFuente` (ListenBrainz o YouTube Music,
  [ADR-20](../../decisions/ADR-20-fuente-de-explorar-a-elegir.md)); sección Historial
  (`FEmusic_history`, con sesión) que se vuelve a pedir al abrirla; `--probe explore-youtube|history`.
- **Verificado:** compila sin avisos y `cargo test` en verde; capturas de Opciones › Vistas (fila
  nueva y vista de Historial), de Explorar con `explorarFuente: youtube` en el `settings.json` de
  prueba (zonas de YouTube) y de Historial sin sesión (aviso de iniciar sesión). Sin errores de QML.
- **No verificado:** Historial con sesión real (no se usan las cookies del propietario); cambiar la
  fuente pulsando en Opciones con la app abierta.

## 2026-11-17 · Explorar con ListenBrainz (rama `feature/explorar-listenbrainz`)

- **Cambio:** Explorar deja `FEmusic_explore` y sale de ListenBrainz (`src/listenbrainz.rs`,
  [ADR-19](../../decisions/ADR-19-explorar-con-listenbrainz.md)), en su propio hilo; las listas de
  ListenBrainz se abren como detalle (`lb:<mbid>`); `ytm::search_one_kind`.
- **Verificado:** `--probe explore mr_monkey` (usuario público de la documentación de
  ListenBrainz) con `HOME` temporal: 24,7 s con la caché vacía y 7,8 s con ella llena; las 50
  canciones de «Exploración semanal» encontradas y comprobadas a mano contra la lista. Capturas de
  Explorar con usuario (`plugins.json` de prueba con token falso) y sin él, y del detalle de una
  lista con Aleatorio (`--autoplay --open --shuffle`): `sonando true`, cola de 50, sin `error` ni
  errores de QML. `cargo test` en verde.
- **No verificado:** con el usuario del propietario (aún sin escuchas en ListenBrainz); música
  japonesa y anime; Linux.

## 2026-11-17 · Cliente HTTP común y búsqueda en paralelo (rama `perf/letra`)

- **Cambio:** `ytm::http`, un cliente HTTP para toda la app que reutiliza las conexiones; la
  búsqueda pide sus cuatro listas a la vez; `to_json` recorta las zonas sin copiarlas;
  `Catalog.categorias` sale de `categoriasJson`; `Catalog.allItems` para Lomos y Cubeta; fuera
  `Catalog.lineProgress`, que no usaba nadie.
- **Verificado:** `--probe search "Vetusta Morla"`, tres veces con cada versión: 1,6–1,8 s → 0,50–0,57 s.
  `cargo test` en verde; capturas de Inicio, Lomos y Opciones sin errores de QML.
- **No verificado:** con sesión (la búsqueda y las secciones de la cuenta); cambiar de categoría de
  playlists tocando otra opción.

## 2026-11-16 · `ytm::remove_like`

- **Cambio:** `Library.like` lleva `gusta` y llama a `ytm::like` o `ytm::remove_like`
  (`like/removelike`); `gustado` añade `videoId` y `gusta`.
- **Verificado:** el camino sin sesión (mensaje de error); compila sin avisos.
- **No verificado:** `like/removelike` con una sesión real.

## 2026-11-15 · `Library.like`

`ytm::like` (`like/like` de InnerTube) y `Library.like` → `gustado`, que después vuelve a pedir
«Me gusta». Compila sin avisos; **no verificado** contra YouTube con una sesión real (no se usan
las cookies del propietario en pruebas). Sin sesión responde «Hace falta iniciar sesión…».

## Hasta el 2026-11-15

Las verificaciones de antes de la estructura por áreas no se apuntaron por área: lo que quedó
escrito está en el [changelog técnico](../CHANGELOG-TECNICO.md) y en la historia de git.
