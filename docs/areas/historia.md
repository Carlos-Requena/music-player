---
area: historia
titulo: Historia musical
resumen: Registro local de lo que escuchas (en esta app, en el móvil y en el pasado importado), fusionado en una sola línea temporal con recopilaciones mensuales, patrones, hitos y «Tu año».
archivos: [src/historia.rs, src/historia/almacen.rs, src/historia/analitica.rs, src/historia/analitica/memoria.rs, src/historia/demo.rs, src/historia/fusion.rs, src/historia/tiempo.rs, src/historia/fuentes/mod.rs, src/historia/fuentes/lastfm_sync.rs, src/historia/fuentes/listenbrainz_sync.rs, src/historia/fuentes/takeout.rs, src/historia/fuentes/ytm_sync.rs, src/historia/fuentes/zip.rs, qml/HistoriaView.qml, qml/RioCromatico.qml, qml/ResumenMesView.qml, qml/PatronesHitosView.qml, qml/TuAnoView.qml, qml/RioCaratulas.qml, qml/CancionesView.qml, qml/Tocable.qml, qml/HoyView.qml, qml/Travesia.qml, qml/FichaHistoria.qml, qml/CarreraView.qml, qml/Sello.qml, qml/SellosView.qml, qml/CompararView.qml, qml/CaraHistoria.qml, qml/Palabras.qml, qml/Reloj24.qml, qml/CarpetaCompartida.qml]
opciones: [historia, historiaCarpeta, rioFlujo, tuAnoMusica]
adr: [ADR-27, ADR-28, ADR-33, ADR-40, ADR-44, ADR-46, ADR-47]
---

# Historia musical

El núcleo (Rust) y la interfaz (Qt 6 / QML) de la Historia: guarda cada escucha en el disco del
propietario, la une con lo que saben YouTube Music, Google Takeout, Last.fm y ListenBrainz,
publica en el singleton QML `Historia` todas las consultas y presenta la sección **Historia** con
la portada **Hoy**, el **Río Cromático**, las **Canciones**, la **Recopilación Mensual**, **Patrones**, **Hitos y Memoria** y **«Tu año»**
a pantalla completa.

## Qué hace

- **Guarda lo que suena en la app** (fuente `L`): al terminar cada pista con 10 s o más
  escuchados, con los segundos reales, si se saltó, desde dónde sonó (álbum, playlist, radio,
  lista, lista temporal) y en qué equipo. Opción `historia` (activada por defecto; `"no"` la
  desactiva) e incógnito temporal (`Historia.setIncognito`, solo hasta cerrar la app).
- **Recoge lo del móvil y el pasado**: el historial de la cuenta de YouTube Music (`Y`, con la
  hora estimada), Google Takeout (`T`), Last.fm (`F`) y ListenBrainz (`B`), sin duplicar: la
  misma escucha vista por varias fuentes es una sola, con todas sus fuentes
  ([ADR-28](../decisions/ADR-28-fusion-de-fuentes-de-escucha.md)).
- **Sincroniza entre equipos por carpeta compartida** (opción `historiaCarpeta`, pensado para
  Google Drive en macOS y Windows, y compatible con iCloud, OneDrive y Syncthing): solo los
  diarios `diario-<equipo>-AAAA-MM.jsonl` se intercambian en la carpeta elegida; `historia.sqlite`
  y `equipo.json` se quedan siempre en local.
- **Calcula** la línea temporal por año, mes, semana y día con sesiones, la recopilación de cada
  mes, los patrones (reloj de 24 h, mapa de calor, rachas, saltos, idiomas, dispositivos…), los
  hitos y «Tal día como hoy», y «Tu año». Exporta a JSON y CSV.
- **Todo lo que tiene nombre se pulsa** (petición del propietario): una canción de un día, de un top, de un
  recuerdo o de «Tu año» suena con **un clic** (aquí no hay nada que elegir, así que la opción `clic` no
  cuenta) y con el derecho abre su menú; un artista o un álbum de un top se abre. Lo hace `Tocable`, y
  `Main.abreDeHistoria` decide. Lo importado sin `videoId` se busca por su nombre ([catalogo](catalogo.md)).
- **Canciones**: pestaña con todo lo que ha sonado, una fila por canción, con buscador (título, artista o
  álbum, sin tildes) y orden por recientes, más escuchadas o las primeras. Intro pone la primera.
- **Hoy** ([ADR-40](../decisions/ADR-40-la-historia-se-vive-y-tu-ano-es-una-travesia.md)), por donde se abre: el día en
  24 horas frente a un día normal, la semana, la racha, «Tal día como hoy», las mezclas, lo último y el sello
  más cercano.
- **De entonces a hoy** (`viaje`, la primera de las mezclas): unas 60 canciones en orden, de lo primero que sonó a lo de
  ahora, de hasta 20 épocas repartidas. Cada una sale a sorteo con más papeletas cuanto más sonó en su época, así que cambia
  cada vez. La cola lleva la época encima («Noviembre de 2024»). Por meses; con menos de tres, por semanas; con menos de 12
  canciones con `videoId`, no sale.
- **Mezcla de artistas** (última tarjeta de las mezclas): abre su hoja ([catalogo](catalogo.md)).
- **Mezclas** (`mezclas`): «Las de las N h», «Las olvidadas», «Recién llegadas», «Tu verano», «Las de siempre», «De
  madrugada» y «Hace un año». Solo salen con 5 canciones o más. Se abren como una lista, suenan con ▸ o se guardan como playlist.
- **Tu historia con una canción o un artista** (`FichaHistoria`): desde el clic derecho en cualquier canción de la
  app, la línea «La conoces desde…» de un artista o el clic derecho en un artista de la Historia.
- **La carrera del año** (Patrones): los artistas adelantándose semana a semana; incluye a los que fueron
  delante y se quedaron atrás.
- **Sellos** (Hitos): los hitos como colección, por familias, y lo que falta para el siguiente de cada una.
- **Comparar** (Meses): dos meses o dos años. Las subidas y bajadas van en parte del tiempo de cada
  periodo, así uno a medias se puede poner junto a uno entero.
- **«Tu año», la Travesía** (`TuAnoView`, `Travesia`): la cámara recorre el río del año parada a parada y al final lo
  enseña entero, con los meses pulsables. Avanza sola; flechas, rueda, clic a los lados, espacio (pausa) y Esc. Cada parada
  suena con su canción (`tuAnoMusica`; `"no"` la quita) si no sonaba ya nada, y esas muestras no se guardan (`setMuestra`).
- **El río responde al ratón** ([ADR-33](../decisions/ADR-33-interfaz-vuelo.md); «sin latido», por petición del propietario): visto en
  perspectiva, un poco doblado hacia el ratón. En reposo solo corren unas vetas de luz muy despacio;
  bajo el puntero se abomba y se acerca a él, y al moverlo deja una estela que se apaga
  (`estelaT`). Sobre las crestas van las carátulas de lo más escuchado (`RioCaratulas`) y el día
  señalado las despliega en abanico: pulsar una la hace sonar; pulsar el río elige el día señalado.
  Un pico lleva el filo del color de acento y un hito, un punto bajo el río.
- **Cada día, del color de su carátula, y todo fundido** (elegido por el propietario entre cuatro
  paletas): el color real de lo más escuchado (`colorDeCaratula`), sin exagerarlo, mezclado con el de
  los días cercanos según lo que sonó (`fusion`). Un día sin música no corta el río: queda un hilo
  (`hilo`) que pasa de un color al otro. Los colores que faltan los mide `Tintes` de uno en uno y el río
  se repinta al llegar. El mapa del año usa los mismos. Que un día lleva escuchas del móvil lo dice el
  texto de arriba al señalarlo.
- **Río Cromático GPU («Orgánica y Fluida») y opción `rioFlujo`**: `RioCromatico.qml` empaqueta el
  perfil actual y anterior en un `Canvas` oculto de `256×3 px` (`~3 KB`) y lo pinta en
  GPU con `shaders/rio.frag` (morfismo real de forma y color al cambiar escala o periodo,
  antialiasing con corrección de pendiente, profundidad vertical sedosa, núcleo luminoso
  y adaptación a las cuatro skins + modo `Plano`). Una `TintProbe` compartida del día
  activo tiñe el halo y el cajón del día, con despliegue fluido de sesiones. La opción `rioFlujo`
  (Opciones › Pantallas: **Continuo** por defecto o **Solo al interactuar** `"no"`) controla la
  corriente suave (~18 Hz, aislada del vidrio de `PlayerBar` mediante `stageBackdrop`); apagada, con
  `Theme.reducedMotion` o fuera de Historia › Línea, el reloj se detiene a 0 % CPU en reposo.

## Reglas y decisiones

- **En la carpeta compartida puede haber además copias de ajustes** (`ajustes-<equipo>.zip`,
  [ADR-44](../decisions/ADR-44-los-ajustes-viajan-con-un-clic.md)): la historia solo mira los `diario-*.jsonl`.
- **La deriva de la Travesía va con un `Timer`, no con `FrameAnimation`**, salvo mientras la cámara viaja: la
  animación por fotograma redibuja la ventana a la frecuencia de la pantalla ([TRAMPAS](../TRAMPAS.md#qt-quick-y-qml)).
- **Un solo ratón para toda la Travesía** (`enPunto`): sin gestores en las carátulas, que se mueven.
- **Hitos no repite lo de Hoy**: «Tal día como hoy» y la canción de hoy viven en la portada.

- **Diario de solo añadir por equipo + índice SQLite reconstruible** en
  `<datos>/musicplayer/historia/` ([ADR-27](../decisions/ADR-27-historia-local-con-diario-y-sqlite.md)).
  `historia.sqlite` (y sus `-wal`/`-shm`) y `equipo.json` permanecen **siempre** en local: nunca
  se escriben en Google Drive ni en carpetas compartidas. Con `historiaCarpeta`, los diarios
  locales se escriben primero en local y solo los `diario-*.jsonl` se replican y leen de forma
  incremental (por desplazamiento `diario_offset:<nombre>`, solo líneas completas terminadas en
  `\n`). Si la carpeta compartida aún no está montada o está sin conexión, no falla ni crea
  carpetas sobre el punto de montaje y se pone al día automáticamente en cuanto vuelve a estar
  disponible. Son datos del propietario ([AGENTES §7](../AGENTES.md#7-norma-los-datos-del-propietario-no-se-tocan)):
  las pruebas usan `HOME` temporal, `MUSICPLAYER_HISTORIA_DIR`, `--probe historia` o la
  demostración, que siempre van a carpetas temporales.
- **Un solo hilo es dueño de la conexión SQLite** (`historia`); el hilo de Qt nunca espera. La red
  va en hilos aparte (`historia-red`, `historia-importar`) y vuelve como otra tarea.
- **Captura en el hilo de plugins** ([ADR-15](../decisions/ADR-15-plugins-en-un-hilo-propio.md)):
  `plugins::worker` llama a `historia::registrar_evento` con cada evento; el arranque de la pista no
  espera a nada de la historia («clic y que suene»).
- **Fusión idempotente** (ADR-28): cada cruda tiene un `uid` estable; reimportar no duplica, lo
  borrado no vuelve y lo que gana en cada campo depende de la fuente, no del orden.
- **No castigar a YouTube**: el historial de la cuenta se consulta como mucho una vez cada 10 min,
  nunca al arrancar (la primera, 60 s después; luego cada 45 min si no suena nada), una página
  (hasta 3 si no aparece el ancla) y 6 h de pausa ante un 403 o «not a bot».
- **ListenBrainz no se recorre entero por la API**: la primera vez, los últimos 30 días; el resto,
  con su exportación. Last.fm, una petición por segundo y reanudable.
- **Cero emojis en lo que genera**: etiquetas en español («Mac», «Móvil», «Exacta», «Estimada») y
  claves de icono de `Icon.qml` (`laptop`, `phone`, `flame`, `star`, `trophy`, `clock`).
- **Hora local de cuando sonó**: cada escucha guarda UTC y su desfase; día, hora y día de la
  semana salen de ese desfase (un viaje o el cambio de hora no mueven el pasado).

## Cómo funciona

1. **Captura (F1).** `player.rs` emite `plugins::Event::Ended { saltada, segundos_escuchados }`
   antes de cada `Track` nuevo o `Stopped` (y en cada vuelta de «repetir la canción»), y el
   `Track` lleva `contexto` y `contexto_id`. `registrar_evento` guarda la pista al empezar y, al
   acabar, manda `Almacen::registrar` al hilo de la historia.
2. **Diario e índice.** `Almacen::registrar`/`importar` comprueban el `uid` en `crudas`, añaden la
   línea al diario (`diario-<equipo>-AAAA-MM.jsonl`, mes de escritura, una escritura y `fsync` por
   lote) e indexan: buscan candidatas por tiempo, vídeo y artista (`candidatas`, con índices),
   eligen con `fusion::elegir` y unen con `fusion::fusionar`, o crean una escucha nueva. Al cerrar
   el lote rehacen `dias` de las fechas tocadas y borran las recopilaciones guardadas afectadas.
   Una cruda `Y` busca antes la misma entrada vista en otra consulta (`buscar_y_duplicada`), sea de
   otro equipo o de un segundo relleno. Al abrir, `poner_al_dia` rehace una vez el índice si cambió
   `VERSION_INDICE`, y solo si puede leer todos los diarios ya indexados.
3. **YouTube Music (F2).** `ytm::history_page` (con `utcOffsetMinutes` y `timeZone`) y
   `ytm_sync`: diferencia con la instantánea anterior (`ancla`), intervalo
   `[consulta anterior − 5 min, ahora]` ∩ grupo (`intervalo_de_grupo`), estrechado con las
   escuchas exactas ya conocidas y las duraciones (`estrechar`). La primera vez recorre hasta 50
   páginas (una cada 2 s) con la precisión del grupo (día, semana o mes).
4. **Importar (F3, F6).** `takeout::importar_archivo` lee en streaming (visitante de serde, un
   elemento cada vez; `zip.rs` descomprime con `flate2` sin copiar el ZIP) y entrega lotes de 2000;
   el hilo lector espera a que se indexe cada lote. Admite Takeout (JSON o ZIP), exportación de
   ListenBrainz (ZIP con `listens/…jsonl`, JSON o JSONL), Last.fm (CSV o JSON de
   `getRecentTracks`) y el propio formato (exportación JSON o diarios). `limpiar_titulo` quita el
   texto de la actividad de Takeout, que va en el idioma de la cuenta: delante en español e inglés,
   detrás en japonés (« を視聴しました»). Takeout puede traer solo la última escucha de cada canción
   por día UTC, así que no decide qué sobra: solo añade y precisa. Tampoco trae carátula, álbum ni
   duración: `completar_fichas` (al importar y en la primera sincronización) los pide a YouTube
   Music con `ytm::track_details`, sin la cuenta, en lotes de 100 cada 2 s, y los guarda en el
   diario como `Registro::Pista`, así que llegan a los demás equipos sin volver a pedirlos. Una
   canción que ya no está disponible se queda con la miniatura de su vídeo.
5. **Last.fm y ListenBrainz (F4, F5).** Lectura incremental con cursor en `sync_estado`
   (`lastfm:ultimo_uts`, `listenbrainz:ultimo_ts`); se indexan antes que YouTube Music para que
   sus horas exactas anclen los intervalos. «Year in music» de ListenBrainz, una vez por semana.
6. **Carpeta compartida entre equipos.** `Almacen::sincronizar_carpeta` sube los tramos nuevos de
   cada `diario-<mi-equipo>-*.jsonl` local a `historiaCarpeta` (añadiendo por la cola si el
   prefijo coincide, o con copia atómica `.tmp-*.part` + renombrado si es nuevo) y baja de forma
   incremental desde `diario_offset:<nombre>` los diarios de otros equipos (y los propios si el
   compartido es más grande). Si el tamaño en disco no ha crecido (`len <= offset`), no abre el
   archivo (0 ms, 0 % CPU). Aplica escuchas (deduplicando también `Y` consultado por ambos
   equipos), borrados (`Registro::Borrar`) y notas por marca de tiempo más reciente
   (`Registro::Nota`). `diarios()` combina local y carpeta compartida (deduplicando por nombre y
   tomando el más grande), por lo que `reconstruir()` rehace el índice completo de todos los
   equipos.
7. **Consultas.** `analitica.rs` lee SQLite y devuelve JSON; las recopilaciones de meses cerrados y
   la lista de hitos se guardan hechas en `resumenes` (claves `mes:AAAA-MM`, `hitos`).

### Tablas del índice

`obras` (canción como idea: artista principal + título normalizados), `pistas` (`videoId` → obra),
`escuchas` (fusionadas: inicio, intervalo, desfase, precisión, fuentes, pista, segundos, saltada,
contexto, dispositivo, fecha/hora/día de la semana locales), `crudas` (`uid` → escucha; `NULL` si
se borró), `dias` (agregado por fecha local: escuchas, segundos, obra del día, carátula y color,
si hubo móvil), `resumenes`, `notas` (por mes o día) y `sync_estado` (cursores, instantánea de
YouTube Music, pausas). Ver `ESQUEMA` en `almacen.rs`.

## Interfaz

El singleton `Historia` (QML: `import app.musicplayer`). Todas las propiedades `*Json` son texto
JSON (`JSON.parse`), empiezan en `"{}"` y cambian cuando llega la respuesta de su `load*`; cada
propiedad descarta las respuestas de peticiones anteriores. Los errores de lectura llegan como
`aviso(mensaje, true)`.

### Propiedades, señales e invocables

| QML | Tipo | Qué |
|---|---|---|
| `cancionesJson` | `string` | `busca`, `orden`, `total` y `canciones` (hasta 400): `title`, `artist`, `album`, `thumb`, `videoId`, `duration`, `escuchas`, `segundos`, `primera`, `ultima` |
| `loadCanciones(busca, orden)` | | `orden`: `recientes`, `escuchas` o `primeras` |
| `hoyJson` · `mezclasJson` · `fichaJson` · `carreraJson` · `sellosJson` · `comparaJson` | `string` | Resultado de `loadHoy()`, `loadMezclas()`, `loadFicha(que, videoId, artista, titulo)`, `loadCarrera(anio)`, `loadSellos()` y `loadCompara(a, b)` |
| `setMuestra(bool)` | | Lo que empiece a sonar mientras está puesta no se guarda |
| `lineaJson` · `diaJson` · `mesesJson` · `resumenMesJson` · `patronesJson` · `hitosJson` · `tuAnoJson` · `artistInfoJson` · `trackInfoJson` | `string` | Resultado de su `load*`/`lookup*` |
| `estadoJson` | `string` | Estado; se actualiza solo (al abrir, tras cada escucha, importación o sincronización) |
| `incognito` | `bool` (solo lectura) | Cambia con `setIncognito` |
| `enabled` | `bool` (solo lectura) | Opción `historia` (y `setEnabled`) |
| `tracksReady(titulo, tracksJson)` | señal | Pistas de un periodo: `tracksJson` es `[ytm::Track]` (`title`, `artist`, `thumb`, `videoId`, `duration`), listo para `Player.playTracks(tracksJson, 0, false)` o la lista temporal |
| `aviso(mensaje, esError)` | señal | Texto corto en español para la interfaz |
| `loadLinea(escala, fechaIso, filtroJson)` | | `escala`: `ano`, `mes`, `semana`, `dia`; `fechaIso` (`AAAA-MM-DD`, vacío = hoy); `filtroJson`: `{"artista": "YOASOBI", "fuente": "LYTFB", "dispositivo": "mac", "soloCompletas": true}` (todo opcional; `""` sin filtro) |
| `loadDia(fechaIso)` · `loadMeses(anio)` · `loadResumenMes("AAAA-MM")` · `loadHitos()` · `loadTuAno(anio)` | | `anio` ≤ 0 = el de hoy |
| `loadPatrones(rango)` | | `todo`, `ano:2026`, `mes:2026-11`, `90d` o vacío (el año de hoy) |
| `requestPeriodTracks(tipo, clave)` | | `dia` (`AAAA-MM-DD`), `sesion` (`s-<id>`), `mes` (`AAAA-MM`), `ano` (`AAAA`), `recuerdo` (fecha): emite `tracksReady`, o `aviso` si no hay nada reproducible |
| `syncNow()` · `syncFolderNow()` · `importFile(ruta)` · `exportHistory(ruta, "json"\|"csv")` | | `syncFolderNow()` comprueba solo la carpeta compartida en disco (sin red); `ruta` puede ser una URL `file://` (macOS, Linux o Windows) |
| `setSyncFolder(ruta)` | | Configura (o quita si está vacía) la carpeta compartida en esta sesión y sincroniza al momento (para que dure, `AppSettings.setOpcion("historiaCarpeta", ruta)`) |
| `saveMonthNote("AAAA-MM" o "AAAA-MM-DD", nota)` | | Vacía la borra |
| `setIncognito(bool)` · `setEnabled(bool)` | | `setEnabled` no guarda la opción: para que dure, `AppSettings.setOpcion("historia", activo ? "" : "no")` |
| `lookupArtist(artista)` · `lookupTrack(videoId, artista, titulo)` | | Fichas M2 y M3 |
| `removeListen(id, tambienYtm)` | | Quita una escucha (`id` de una pista) y, si tiene `feedbackToken`, también del historial de YouTube Music |

### Objetos comunes

- **Pista** (cada escucha): `id`, `obraId`, `videoId`, `title`, `artist`, `album`, `thumb`,
  `duration` (s), `inicio` (UTC, s), `hora` (`HH:MM` local), `fecha` (`AAAA-MM-DD` local),
  `segundos` (escuchados o estimados), `porcentaje` (0…1, o `null` si no lo midió esta app),
  `saltada`, `completada`, `precision` (`exacta`, `intervalo`, `dia`, `semana`, `mes`),
  `precisionEtiqueta` («Exacta», «Estimada», «En algún momento del día/de la semana/del mes»),
  `fuentes` (letras `LYTFB`), `dispositivo` (`mac`, `linux`, `windows`, `movil`, vacío),
  `dispositivoEtiqueta` («Mac», «Linux», «Windows», «Móvil», «Otro»), `icono` (`laptop`, `phone`,
  `clock`), `contexto`, `contextoEtiqueta` («Álbum», «Playlist», «Radio», «Lista», «Lista
  temporal», «Desconocido»), `contextoId`. La canción del día añade `escuchasEseDia`.
- **Sesión**: `id` (`s-<id>` de su primera escucha), `fecha`, `inicio`, `fin` (UTC),
  `horaInicio`, `horaFin`, `segundos`, `escuchas`, `saltadas`, `dispositivo`,
  `dispositivoEtiqueta`, `icono`, `precision` (`exacta`, `estimada`, o `dia`/`semana`/`mes` para
  las que no tienen hora), `sinHora`, `contexto`, `contextoEtiqueta`, `thumbs` (hasta 4),
  `artistas` (hasta 3) y, salvo en la escala `mes`, `pistas` ([Pista]).
- **Hito**: `fecha`, `tipo` (`trophy` recuentos, `star` artista descubierto, `clock` horas,
  `flame` racha), `titulo` («100 escuchas de «Lemon»», «Descubres a YOASOBI», «250 horas de
  música», «Racha de 21 días seguidos con música»), `detalle`, `thumb`, `videoId`.
- **Totales**: `escuchas`, `segundos`, `minutos`, `horasTexto` («6 h 12 min»), `canciones`,
  `artistas`, `albumes`, `dias` (con música), `diasDelRango`.
- **Puesto de canción**: `pos`, `title`, `artist`, `album`, `thumb`, `videoId`, `duration`,
  `escuchas`, `segundos`, `delta` (`+2`, `-1`, `=`, `nueva`).

### `lineaJson`

`escala`, `desde`, `hasta`, `titulo` («Marzo de 2026», «Semana del … al …», «martes, 3 de …»,
«2026»), `anterior` (fecha para `loadLinea` del periodo anterior), `siguiente` (vacío si es
futuro), `hoy`, `totales`, `puntos`, `picos`, `hitos` ([Hito] del rango), `huecos`, `sesiones`
([Sesión]; vacío en `ano`) y, solo en `ano`, `dias` (calendario de calor).

- `puntos[]` (horas en `dia`, días en `semana` y `mes`, meses en `ano`; solo los que tienen
  música): `clave` (`HH`, `AAAA-MM-DD` o `AAAA-MM`), `etiqueta` («21 h», «3», «nov»), `escuchas`,
  `segundos`, `intensidad` (0…1), `obra`, `artista`, `thumb`, `color` (`#rrggbb`), `movil`,
  `pico` y `obras` (hasta cinco, de más a menos escuchada: `titulo`, `artista`, `thumb`, `videoId`,
  `color`; la primera es `obra`).
- `picos[]`: `clave`, `segundos`, `texto` («El martes más intenso: 6 h 12 min»).
- `huecos[]` (3 días o más sin música, hasta hoy): `desde`, `hasta`, `dias`, `antesDeTodo`
  (anterior a la primera escucha), `motivo` (texto que invita a importar, o «Sin escuchas
  registradas…»).
- `dias[]`: `fecha`, `segundos`, `intensidad`, `color`, `thumb`.

### `diaJson`

`fecha`, `titulo`, `anterior`, `siguiente`, `totales`, `cancionDelDia` ([Pista] o `null`),
`sesiones` ([Sesión] con `pistas`), `horas` (24 segundos por hora local), `nota`, `hitos`.

### `mesesJson`

`anio`, `anios` (años con datos), `totales` (`escuchas`, `segundos`, `horasTexto`) y `meses[12]`:
`clave`, `mes`, `nombre`, `titulo`, `escuchas`, `segundos`, `horasTexto`, `vacio`, `futuro`,
`enCurso`, `mosaico` (hasta 4 carátulas), `colores`, `color`, `top` (`title`, `artist`, `thumb`,
`videoId` o `null`), `onda` (valores 0…1 por día).

### `resumenMesJson`

`clave`, `titulo`, `nombreMes`, `anio`, `cerrado`, `vacio`,
`portada` (`mosaico`, `colores`; R1), `totales` (R2), `topCanciones` (10 [Puesto]),
`topArtistas` (10: `pos`, `artist`, `thumb`, `escuchas`, `segundos`, `delta`),
`topAlbumes` (10: `pos`, `album`, `artist`, `thumb`, `escuchas`, `segundos`) (R3),
`obsesion` (R4: `title`, `artist`, `thumb`, `videoId`, `escuchas`, `dias`,
`record` {`fecha`, `escuchas`}, `texto`; o `null`),
`descubrimiento` (R5: `tipo` `artista`|`cancion`, `nombre`, `artist`, `title`, `thumb`, `videoId`,
`escuchas`, `primera`, `texto`; o `null`; `null` también si no hay historia anterior al mes),
`regreso` (R6: `artist`, `thumb`, `escuchas`, `diasSinSonar`, `texto`; o `null`),
`comparativa` (R7: `anterior`, `segundos`, `deltaSegundos`, `deltaPorcentaje` (o `null`),
`escuchas`, `deltaEscuchas`, `nuevasEnTop` [{`title`, `artist`}], `suben` y `caen`
[{`artist`, `deltaSegundos`}]),
`haceUnAno` (R8: `clave`, `segundos`, `escuchas`, `top`; o `null`),
`horario` (R11: segundos en `madrugada` 0–6, `manana` 6–12, `tarde` 12–20, `noche` 20–24,
`dominante`, `etiqueta`), `origen` (R17: `app`, `movil`, `porDispositivo` [{`dispositivo`,
`etiqueta`, `icono`, `escuchas`, `segundos`, `porcentaje`}]), `nota` (R18),
`onda` (Río Cromático: un elemento por día con `fecha`, `valor` 0…1, `segundos`, `color`) y
`reproducibles` (canciones del top con `videoId`, para R9 «Reproducir el mes»:
`requestPeriodTracks("mes", clave)`).

### `patronesJson`

`rango`, `desde`, `hasta`, `totales`, `reloj` (24 segundos, hora local; A1), `relojNorm` (0…1),
`calor` (7×24, lunes primero; A2), `calorMax`,
`rachas` (A4: `actual`, `maxima`, `maximaDesde`, `maximaHasta`, `artista` {`artist`, `dias`,
`desde`, `hasta`}),
`fidelidad` (A5: `artistas` [{`artist`, `meses` seguidos}], `top10Porcentaje`),
`saltos` (A6, solo lo medido en esta app: `total` 0…1, `escuchasMedidas`, `porContexto`
[{`contexto`, `etiqueta`, `escuchas`, `saltadas`, `porcentaje`}], `masSaltada` {`title`,
`artist`, `saltos`}),
`diversidad` (A7: `entropia`, `entropiaNorm` 0…1, `artistas`, `nuevas` y `conocidas` 0…1,
`perfil` «Explorador» | «Equilibrado» | «Zona de confort»),
`dispositivos` (A13, como `porDispositivo`),
`idiomas` (A14: [{`escritura` `japones`|`coreano`|`kanji`|`latino`|`otro`, `etiqueta`, `escuchas`,
`porcentaje`}]; un título solo con kanji de un artista con títulos en kana cuenta como japonés),
`estratos` (T-D: `meses` [`AAAA-MM`], `artistas` [{`artist`, `color`, `valores` segundos por mes}],
los seis con más tiempo).

### `hitosJson`

`hoy`, `talDiaComoHoy` (M1: [{`haceAnos`, `etiqueta` «Hace 1 año», `fecha`, `titulo`,
`escuchas`, `segundos`, `cancion` [Pista]}]), `haceUnMes` ({`fecha`, `titulo`, `escuchas`,
`segundos`} o `null`), `cancionDelDia` (M8, hoy), `hitos` (M4: los 60 más recientes, [Hito]),
`capsula` (M9: [{`title`, `artist`, `thumb`, `videoId`, `escuchasEntonces`, `ultimaVez`,
`texto`}]).

### `tuAnoJson`

`anio`, `vacio`, `totales`, `pistas` (top 25 reproducible, `[ytm::Track]`), `listenbrainz` («year in music» guardado, tal
cual, o `null`), `cauce` (los doce meses: `clave`, `nombre`, `titulo`, `escuchas`, `segundos`, `horasTexto` y `obras`, hasta
cuatro [Canción]) y `paradas[]`, en el orden del viaje. Cada parada lleva `tipo`, `mes` (dónde para: 0 es enero y
11, diciembre; siempre crece) y, si la hay, `cancion` ([Canción], sin repetir entre paradas si se puede):

| `tipo` | Campos |
|---|---|
| `portada` | `anio`, `canciones`, `artistas`, `texto`, `fechaTexto` |
| `mes` | `clave`, `nombre`, `minutos`, `texto`, `fecha` |
| `obsesion` | los de `obsesion` y `fechaTexto` |
| `descubrimiento` | los de `descubrimiento`, con su tipo en `que`, y `fechaTexto` |
| `artista` | `artist`, `thumb`, `escuchas`, `dias`, `horasTexto`, `otros` [{`artist`, `thumb`, `escuchas`}] |
| `horario` | `hora`, `reloj` (24), `etiqueta` |
| `racha` | `dias`, `texto`, `artista` (como en `rachas`) |
| `mapa` | `idiomas`, `dispositivos` |
| `canciones` | `lista` (5 [Canción]) |
| `cierre` | `minutos`, `escuchas`, `dias`, `canciones`, `artistas`, `comparacion` (vacía si el año anterior no está entero), `ultima` |

**[Canción]**: lo de `ytm::Track` más `album` y `escuchas`.

### Hoy, fichas, carrera, sellos y comparar

- `hoyJson`: `fecha`, `titulo`, `totales`, `horas` (24), `normal` (segundos de un día con música, de las últimas ocho
  semanas), `racha` {`actual`, `maxima`}, `semana` [{`fecha`, `dia`, `segundos`, `thumb`}], `recientes` (8 [Canción]),
  `cancionDelDia`, `recuerdos`, `haceUnMes`, `sello` y `ultimoSello`.
- `artistasJson` (`loadArtistas()`): `lista` [{`nombre`, `thumb`, `pistas`}], los 24 más escuchados con hasta 15 canciones.
- `previaJson` (`loadPrevia(lista)`): {`de` (las reglas pedidas), `total`, `entran`, `pistas` (hasta 8)}; `loadLista(lista, para)`
  contesta con la señal `listaHecha` ([mias](mias.md)).
- `mezclasJson`: `lista` [{`id`, `titulo`, `detalle`, `pistas` (hasta 40 [Canción])}]. Aparte de `hoyJson` porque repasa toda la historia.
- `fichaJson`: `que`, `title`, `artist`, `thumb`, `videoId`, `escuchas`, `horasTexto`, `dias`, `canciones`, `puesto`, `delArtista`,
  `primera`, `ultima` (y su `…Texto`), `record`, `racha`, `horas` (24), `meses`, `calendario` [[fecha, veces]] del último año, `frases`,
  `topCanciones` y `estreno`.
- `carreraJson`: `anio`, `puestos`, `pasos` [{`fecha`, `etiqueta`}] y `artistas` [{`artist`, `thumb`, `acumulado`}].
- `sellosJson`: `ganados` [{`familia`, `cifra`, `texto`, `icono`, `fecha`, `fechaTexto`, `detalle`}] y `siguientes` (con `progreso` 0…1 y `falta`).
- `comparaJson`: `a` y `b` {`clave`, `titulo`, `totales`, `reloj`, `horario`, `nuevas`, `topCanciones`, `topArtistas`}, `parecido` (0…1),
  `suben`, `bajan` [{`artist`, `delta`}], `enComun`, `comunes`, `meses` y `anios` (los periodos que se pueden elegir).

### `estadoJson`

`activa`, `incognito`, `demo`, `escuchas`, `desde` (primera fecha o `null`), `directorio`,
`equipo` {`id`, `tipo`, `etiqueta`}, `ultimaSincronizacion` (UTC), `carpetaCompartida` {`carpeta`,
`disponible`, `equipos`}, `tarea` ({`tipo` `sync`|`importar`, `texto`} o `null`) y `fuentes`:
`local` {`conectada`, `escuchas`}, `youtube` {`conectada` (hay sesión), `escuchas`, `ultima`,
`pausaHasta`}, `takeout` {`escuchas`, `ultima`}, `lastfm` {`conectada`, `usuario`, `escuchas`,
`cursor`}, `listenbrainz` {`conectada`, `usuario`, `escuchas`, `cursor`}. Si la historia no se
puede abrir: {`error`, `activa`, `incognito`}.

### `artistInfoJson` y `trackInfoJson`

- Artista (M2): `artist`, `escuchas`, `segundos`, `canciones`, `primera`, `texto` («La conoces
  desde el 3 de marzo de 2021 · 412 escuchas»), `topCanciones` (5 [Puesto]), `ultimos12Meses`
  [{`mes`, `escuchas`}]. Sin escuchas: `escuchas` 0 y `texto` vacío.
- Pista (M3): `videoId`, `title`, `artist`, `escuchas`, `ordinal` («47.ª escucha»: la que suena
  aún no está guardada, así que es el recuento + 1), `primera`, `ultima`, `saltos`, `texto`
  («47.ª escucha · la primera, el 12 de agosto de 2023» o «Primera escucha»).

### Probar sin datos reales

- `--demo-historia` (o `MUSICPLAYER_DEMO_HISTORIA=1`): la Historia con datos sintéticos
  deterministas (noviembre de 2025 a «hoy» = 4 de diciembre de 2026: Mac y móvil, saltos, hueco
  del 10 al 20 de febrero, maratón el 14 de marzo, obsesión con «アイドル» en marzo, Vetusta Morla
  descubierta en junio, Eve que vuelve en octubre, notas de abril y agosto) en
  `<tmp>/musicplayer-demo-historia`. Sin `videoId` ni carátulas: «reproducir» avisa de que no hay
  nada reproducible. Ni captura, ni sincroniza, ni importa.
- `--probe historia [archivo|carga]`: el motor en una carpeta temporal, con tiempos.

- `--historia-tab tuano --parada n` abre la Travesía en esa parada y `--ficha "artista|canción"` (o solo el artista), una ficha.

## Medidas

| Situación | Medida | Fecha y máquina |
|---|---|---|
| Demostración (6 360 crudas → 5 172 escuchas): generar e indexar | 200–400 ms | 2026-12-04, Mac (Apple Silicon), release, `--probe historia` |
| 5 172 escuchas: recopilación de un mes · línea (mes) · patrones del año · «Tu año» | 3,9 ms · 5,9 ms · 13,7 ms · 12,2 ms | Igual |
| Carga: +101 760 crudas en años anteriores (87 844 escuchas) | 3,5 s indexar; pico de memoria del proceso 33 MB | 2026-12-04, `--probe historia carga` |
| 87 844 escuchas: recopilación de un mes · línea (mes, semana, día) · patrones del año · «Tu año» · hitos | 68 ms · 0,3–0,4 ms · 73 ms · 79 ms · 61 ms (la primera línea tras indexar: 158 ms, recalcula los hitos) | Igual |
| 87 844 escuchas: reconstruir desde los diarios · exportar CSV | 2,8 s · 179 ms | Igual |
| 87 844 escuchas en disco | `historia.sqlite` 27 MB; diario 28,5 MB (108 120 crudas) | Igual |
| Historia abierta (`--demo-historia`, 1440×900 Retina) con `rioFlujo: "no"` (reposo) | 0,05–0,06 s de CPU en 25 s (~0,2 %); 253 MB `phys_footprint` | 2026-12-04, Apple M4 Pro, release |
| Historia abierta (`--demo-historia`, 1440×900 Retina) con `rioFlujo: "continuo"` (~18 Hz, `stageBackdrop` aislado) | 1,18–1,33 s de CPU en 25 s (~4,7–5,3 %); 383–387 MB `phys_footprint` | 2026-12-04, Apple M4 Pro, release |
| Historia abierta con las carátulas y las vetas (`rioFlujo: "continuo"`), frente a la versión anterior en la misma prueba | 1,31 s de CPU en 20 s y 344 MB; antes de ADR-33, 1,30 s y 351 MB | 2026-12-23, M4 Pro, release |
| Hoy · Hitos, en reposo (`--demo-historia`, 1440×900 Retina) | 0,09 · 0,06 s de CPU en 20 s; 307–337 · 314 MB | 2026-12-24, M4 Pro, release |
| Travesía: parada · avanzando sola | 1,25 · 2,8 s de CPU en 20 s; 427–458 MB. Tras cerrarla, 0,02 s en 10 s y 311–316 MB | 2026-12-24, M4 Pro, release |
| 87 844 escuchas: hoy · mezclas · ficha de artista · carrera · sellos · comparar años · «Tu año» | 182 · 301 · 47 · 2 · 72 · 136 · 99 ms | 2026-12-24; mezclas, 2026-12-26, `--probe historia carga` |
| Inicio en reposo con `rioFlujo: "continuo"` | 0,05 s de CPU en 25 s (~0,2 %); 241 MB `phys_footprint` | 2026-12-04, Apple M4 Pro, release |

## Archivos

| Archivo | Contenido |
|---|---|
| `src/historia.rs` | Singleton `Historia`, hilo de la historia, captura (F1), sincronización, importación y sonda |
| `src/historia/almacen.rs` | Diario, índice SQLite, indexar, reconstruir, borrar, notas y estado |
| `src/historia/fusion.rs` | Modelo (`Escucha`, `Precision`, fuentes) y reglas de fusión |
| `src/historia/analitica.rs` | Consultas: línea, día, meses, recopilación, patrones, hitos, «Tu año», exportación |
| `src/historia/analitica/memoria.rs` | Hoy, fichas, carrera, sellos, mezclas, comparar y las paradas de la Travesía |
| `src/historia/tiempo.rs` | Fechas, ISO 8601, nombres en español y desfase local |
| `src/historia/demo.rs` | Datos de demostración y prueba de carga |
| `src/historia/fuentes/mod.rs` | Turnos por servicio (`esperar_turno`) |
| `src/historia/fuentes/ytm_sync.rs` | Historial de YouTube Music por diferencia con ancla (F2) |
| `src/historia/fuentes/takeout.rs` | Importadores en streaming (F3, F6) |
| `src/historia/fuentes/lastfm_sync.rs` | Last.fm incremental (F4) |
| `src/historia/fuentes/listenbrainz_sync.rs` | ListenBrainz incremental y «year in music» (F5) |
| `src/historia/fuentes/zip.rs` | Lector de ZIP con `flate2` |
| `qml/HistoriaView.qml` | Contenedor de la sección Historia, franja `HistoriaBar`, carga diferida, deslizamiento direccional y diálogos de importar/exportar |
| `qml/RioCromatico.qml` | Línea temporal «Río Cromático» GPU (`shaders/rio.frag`, textura `256×3 px`, curva monótona, flujo configurable `rioFlujo`), picos, huecos y cajón del día fluido |
| `shaders/rio.frag` (+ `.qsb`) | Sombreador fluido del Río Cromático (4 skins + `Plano`, morfismo, crestas y eje elásticos, estela, y vetas); se compila con `scripts/shaders.sh` |
| `qml/ResumenMesView.qml` | Recopilación mensual: cuadrícula anual de 12 meses, ficha abierta del mes, nota personal y tarjeta PNG |
| `qml/PatronesHitosView.qml` | Patrones (estratos, reloj 24 h, mapa 7×24, rachas, saltos, diversidad, idiomas, dispositivos) e Hitos y Memoria |
| `qml/TuAnoView.qml` | «Tu año»: las paradas, su texto, su música y los gestos |
| `qml/Travesia.qml` | El río del año, la cámara y las carátulas a la deriva |
| `shaders/travesia.frag` (+ `.qsb`) | Fondo, río en cinco capas y vetas; las cuentas del eje y del ancho, iguales que en `Travesia.qml` |
| `qml/HoyView.qml` | La portada «Hoy» y las mezclas |
| `qml/FichaHistoria.qml` | Tu historia con una canción o un artista |
| `qml/CarreraView.qml` | La carrera del año |
| `qml/SellosView.qml`, `qml/Sello.qml` | La colección y un sello |
| `qml/CompararView.qml` | Dos periodos, uno frente al otro |
| `qml/CaraHistoria.qml`, `qml/Palabras.qml`, `qml/Reloj24.qml` | Carátula o placa con iniciales, titular que entra palabra a palabra y anillo de 24 horas |
| `qml/RioCaratulas.qml` | Carátulas en las crestas y abanico del día señalado |
| `qml/CancionesView.qml` | Pestaña «Canciones»: buscador, orden y lista |
| `qml/Tocable.qml` | Hace pulsable una canción, un artista o un álbum |

### Dónde está cada cosa

| Concepto | Símbolo |
|---|---|
| Captura desde el hilo de plugins | [`registrar_evento`](../../src/historia.rs) |
| Escucha de esta app | [`escucha_local`](../../src/historia.rs) |
| Hilo de la historia | [`enviar`](../../src/historia.rs), [`Motor`](../../src/historia.rs) |
| Respuesta a QML con su contador | [`pedir`](../../src/historia.rs) |
| Sincronización automática y a mano | [`programar_sincronizacion`](../../src/historia.rs), [`sincronizar`](../../src/historia.rs) |
| Opción `historia` | [`set_activa`](../../src/historia.rs) |
| Opción `historiaCarpeta` y sincronización en disco | [`set_carpeta_compartida`](../../src/historia.rs), [`sincronizar_carpeta`](../../src/historia/almacen.rs) |
| Carpeta de la historia | [`directorio`](../../src/historia.rs) |
| Esquema SQLite | [`ESQUEMA`](../../src/historia/almacen.rs) |
| Registrar e importar | [`registrar`](../../src/historia/almacen.rs), [`importar`](../../src/historia/almacen.rs) |
| Candidatas a la misma escucha | [`candidatas`](../../src/historia/almacen.rs) |
| Reconstruir desde los diarios | [`reconstruir`](../../src/historia/almacen.rs) |
| Reglas de fusión | [`empareja`](../../src/historia/fusion.rs), [`fusionar`](../../src/historia/fusion.rs) |
| Obra (clave normalizada) | [`clave_obra`](../../src/historia/fusion.rs) |
| Sesiones (hueco de 30 min) | [`sesiones`](../../src/historia/analitica.rs) |
| Recopilación mensual | [`resumen_mes`](../../src/historia/analitica.rs) |
| Canciones para encontrar | [`canciones`](../../src/historia/analitica.rs) |
| Dónde para la cámara | [`paradas`](../../src/historia/analitica/memoria.rs), [`en_el_rio`](../../src/historia/analitica/memoria.rs) |
| La cámara y su reloj | [`avanza`](../../qml/Travesia.qml) |
| Música de las paradas | [`ponMusica`](../../qml/TuAnoView.qml), [`empiezaMusica`](../../qml/TuAnoView.qml) |
| Familias de sellos y umbrales | [`sellos`](../../src/historia/analitica/memoria.rs) |
| Listas que salen solas | [`mezclas`](../../src/historia/analitica/memoria.rs) |
| Qué pasa al pulsar | [`abreDeHistoria`](../../qml/Main.qml) |
| Hitos guardados | [`hitos_guardados`](../../src/historia/analitica.rs) |
| Escrituras de un título | [`escritura`](../../src/historia/analitica.rs) |
| Ancla e intervalos de YouTube Music | [`ancla`](../../src/historia/fuentes/ytm_sync.rs), [`estrechar`](../../src/historia/fuentes/ytm_sync.rs), [`intervalo_de_grupo`](../../src/historia/fuentes/ytm_sync.rs) |
| Takeout | [`desde_takeout`](../../src/historia/fuentes/takeout.rs) |
| Desfase local | [`desfase_local`](../../src/historia/tiempo.rs) |
| Color y grosor del río | [`buildSamples`](../../qml/RioCromatico.qml), [`fiel`](../../qml/RioCromatico.qml), [`fusion`](../../qml/RioCromatico.qml) |
| Carátulas del río: crestas, abanico y qué hay en un punto | [`crestas`](../../qml/RioCaratulas.qml), [`abanicos`](../../qml/RioCaratulas.qml), [`enPunto`](../../qml/RioCaratulas.qml) |

## Dependencias

- **[plugins](plugins.md)** (`plugins::Event`, `plugins::Track`, `plugins::lastfm_lectura`,
  `plugins::listenbrainz_user`): los eventos del reproductor y las cuentas de Last.fm y
  ListenBrainz (sin secretos). Hay que leer su ficha para tocar la captura.
- **[catalogo](catalogo.md)** (`ytm::history_page`, `ytm::remove_history`, `ytm::http`,
  `listenbrainz::{normalize, same_name, main_artist, get, encode}`): el historial de la cuenta, el
  cliente HTTP y la normalización de nombres.
- **[sesion](sesion.md)** (`account::with_session`): sin sesión no se consulta YouTube Music.
- **[interfaz-comun](interfaz-comun.md)** (`WheelScroll`, piezas comunes): desplazamiento con rueda de PC y controles compartidos.
- **[personalizacion](personalizacion.md)** (`AppSettings`, `Ambient`): opción `historia`, adaptación a las skins y la opción `tuAnoMusica`.
- **[reproduccion](reproduccion.md)** (`Player`): reproducción directa desde la cápsula del tiempo y avisos de pistas listas.
- **[mias](mias.md)** (`mias::canciones_de`, `reglas::lista`): las etiquetas y las listas con reglas, que se calculan en su hilo.
- **[descargas](descargas.md)** (`descargas::pistas`): la regla «descargadas».
- **La usan:** [plugins](plugins.md) (`historia::registrar_evento`,
  `historia::programar_sincronizacion`), [personalizacion](personalizacion.md) (la opción),
  [ventana](ventana.md) (`HistoriaView`, `TuAnoView`, `TopNav`),
  [detalle](detalle.md) (`ArtistHero`) y `main.rs` (`--probe historia`, `--demo-historia`).

## Estado actual

- **Última verificación:** 2026-12-26, rachas, meses, patrones, hitos y un mes abierto en japonés e inglés, con una copia de la historia real; antes, 2026-12-26, «De entonces a hoy» y la tarjeta de mezclar artistas, con la demostración; antes, 2026-12-25, carátulas, álbum y duración de lo importado, con una copia de la historia real; el mismo día, un Takeout real exportado en japonés y las escuchas `Y` repetidas entre equipos, con copias de los diarios reales de Mac y Windows; el 2026-12-24, Hoy, fichas, carrera, sellos, mezclas, comparar y la Travesía, con `--demo-historia` y con una historia de prueba con canciones reales; el 2026-12-23, río en perspectiva con carátulas en las crestas, abanico del día y estela, sin destello; `obras` en `lineaJson`; capturas con `--demo-historia` y medidas ([historial](../history/verificacion/historia.md)).
- **Pruebas:** `mod tests` de `src/historia.rs`, `analitica/memoria.rs`, `almacen.rs` (incluye sincronización Mac/Windows,
  fusión con `Y` de ambos equipos, notas y borrados, línea incompleta sin `\n`, carpeta offline y
  `reconstruir()`), `analitica.rs`, `demo.rs`, `fusion.rs`, `tiempo.rs`, `fuentes/takeout.rs`,
  `fuentes/ytm_sync.rs`, `fuentes/lastfm_sync.rs`, `fuentes/listenbrainz_sync.rs` y
  `fuentes/zip.rs`; `filas_del_historial` en `src/ytm.rs`; capturas `--shot`.
- **Sin verificar:** sincronización real sobre Google Drive para escritorio en macOS y en Windows
  (y compilación/ejecución real en Windows); con sesión real: `FEmusic_history` y sus
  continuaciones (si colapsa las reescuchas, si `utcOffsetMinutes`/`timeZone` cambian el corte de
  «Hoy»), `remove_history`; un Takeout real en español o en inglés (el prefijo del título);
  Last.fm y ListenBrainz con cuentas reales (el orden de `max_ts` y la ruta de «year in music»);
  carátulas reales en la sonda `dayProbe`, reproducción real vía `tracksReady`, ficha M2 en
  `ArtistHero` con escuchas reales, exportación de tarjeta PNG y diálogos nativos de archivo y
  carpeta, arrastre interactivo real con ratón sobre el río y Linux/Windows.
- **Historial:** [docs/history/verificacion/historia.md](../history/verificacion/historia.md).

## Pendiente

- Excluir contextos (P5), unir o separar obras a mano (I8), resumen semanal y estacional (R20,
  R21) y el resto de la propuesta ([ROADMAP](../ROADMAP.md)).
