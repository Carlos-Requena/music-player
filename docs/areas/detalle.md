---
area: detalle
titulo: Detalle e inspeccionar
resumen: Detalle de un álbum, playlist o artista con Reproducir y Aleatorio, y el modo inspeccionar que gira la caja, la abre y saca el disco.
archivos: [qml/DetailView.qml, qml/ArtistHero.qml, qml/AlbumFocalHero.qml, qml/InspectView.qml, qml/PistaFila.qml, qml/Sugerencias.qml]
opciones: [detalleAlbum, fichasAlbum, fichasPlaylist, cancionesDetalle]
adr: [ADR-23, ADR-26, ADR-33]
---

# Detalle e inspeccionar

Elegir un álbum, playlist o artista abre su detalle; `I` lo inspecciona.

## Qué hace

- **Detalle** (`Library.openDetail`): se muestra al instante lo conocido (carátula, título) y las
  canciones llegan después. De un artista se usa la playlist de «todas sus canciones» y se añaden
  sus carruseles (álbumes, singles…). Botones Reproducir y Aleatorio.
- **Artista, en disposición «Órbita» («Escenario Vivo»)** (elegida por el propietario): ocupa todo
  el ancho. Arriba (`ArtistHero`), su foto en círculo en el centro con halo suave y «latido» táctil
  al pulsarla, un anillo polar GPU de 168 rayas (`shaders/orbita.frag`) teñido por la foto (`tint`,
  con `ColorAnimation` suave en `DetailView`) que reacciona en abanico al puntero y a la canción
  satélite enfocada mezclando su color (`satProbe`), y respira despacio (~15 Hz) únicamente mientras
  suena música (0 % CPU en reposo y con `Theme.reducedMotion`). Alrededor flotan sus tres canciones
  más escuchadas con jerarquía orbital, estado «sonando ahora» y micro-inclinación 2.5D en GPU; al
  bajar, los tres planos (foto, anillo y tarjetas) hacen paralaje ligado al scroll hacia la lista de
  canciones y la discografía.
- **Álbum en dos disposiciones a elegir en Opciones › Pantallas** (opción `detalleAlbum`, sin selector
  rápido sobre el álbum):
  - **Clásica** (por defecto): la carátula y su información a la izquierda y la cuadrícula de
    canciones a la derecha (la misma que en playlists).
  - **Escenario focal** (`AlbumFocalHero`): ocupa todo el ancho con la carátula protagonista y la
    pista elegida al centro sobre el anillo polar GPU (`shaders/orbita.frag`), flanqueada por las
    tarjetas satélite 2.5D de la pista anterior y la siguiente; debajo, una rejilla compacta de
    píldoras (`FocalTrackPill`) permite saltar a cualquier pista al instante.
- **Canciones en cuadrícula** (`SongTile`), como el Muro de Inicio pero con fichas pequeñas (~110
  px, tantas columnas como quepan) y el título debajo, por petición del propietario: en un
  artista, bajo la cabecera «Órbita», a todo el ancho; en un álbum, playlist, «Relacionado» o
  categoría, a la derecha de la carátula. La elegida lleva el aro blanco y crece un poco; bajo el
  ratón, el brillo del Muro (opción `brillo`). Flechas en las cuatro direcciones.
- **Canciones en lista** (opción `cancionesDetalle`: **Lista**, por defecto, o **Fichas**; [ADR-33](../decisions/ADR-33-interfaz-vuelo.md)): en un
  álbum, una playlist, «Relacionado» o una categoría, filas (`PistaFila`) en dos columnas, o en una si
  no caben; con el número en un álbum y con su carátula en lo demás. La lista está quieta: bajo el
  ratón solo crece un poco la carátula o el número, con un único fondo que va de una fila a otra (`Resalte`).
  Con más de tres pantallas, una barra al borde (`Recorrido`) dice por dónde vas y lleva a cualquier parte. En una playlist, la carátula grande pasa a ser la de la
  canción señalada (`portadaThumb`). En un álbum, el disco asoma por detrás de la carátula.
- **Fichas de álbumes y playlists** (con «Fichas»), cada uno con su opción, a elegir por el propietario:
  - En álbumes (`fichasAlbum`): **Número** (por defecto: número de pista en grande sobre el color
    del álbum, pues todas sus carátulas son la misma) o **Carátula** (con el número en una esquina).
  - En playlists (`fichasPlaylist`): **Automático** (por defecto, «Fichas tipográficas
    inteligentes»: si varias pistas seguidas comparten carátula —p. ej. volúmenes de una BSO—, solo
    la primera enseña su carátula y las siguientes muestran su número en grande teñido con el color
    de ese bloque, muestreado en segundo plano por una única sonda secuencial `runTintProber` de
    8×8 px sobre miniaturas de 60 px que se sueltan al instante), **Carátula** o **Número**.
  - Un artista, «Relacionado» y una categoría van siempre con carátula y sin número.
- **El halo no se corta**: la lista deja `glowRoom` (36 px) alrededor de la cuadrícula, y junto a la
  carátula empieza antes y llega al borde de la ventana para que las fichas queden en su sitio.
- **Relacionado** (`DetailView.related`, `kind` "related"): como un álbum, con la carátula de la
  canción, el título «Relacionado» y «Como «<canción>» · <artista>»; las canciones parecidas bajo
  «También te puede interesar», con Reproducir y Aleatorio, y debajo los carruseles de listas,
  artistas similares y más del artista. Sin el botón de inspeccionar.
- **Categoría de Explorar** (`DetailView.zona`, `kind` "zona", de `Library.openZona`): la carátula
  de su primer elemento, su nombre y «Explorar · N …». Si son canciones, la lista con Reproducir y
  Aleatorio; si no (álbumes, listas), sus elementos en una cuadrícula que llena el ancho
  (columnas de ~170 px), sin el título de la zona repetido. Sin el botón de inspeccionar ni `I`.
- **Inspeccionar:** la caja en grande sobre el escenario desenfocado. Giro de 180° para la
  contraportada con las canciones, pliegue de la tapa para ver el libreto y la bandeja, y el disco,
  que sale y gira mientras suena. Se sale con Esc o con el botón «Volver» de arriba a la
  izquierda, en el mismo sitio que en el detalle y en «Sonando».
- **Fichas de canción** con `SongTile` ([interfaz-comun](interfaz-comun.md)): la que suena, con
  el título en acento y ▸; la elegida, con el aro. Qué hace un clic lo decide la opción `clic` ([reproduccion](reproduccion.md)); el doble clic e Intro
  siempre la hacen sonar. En la discografía y en las cuadrículas de una categoría, los artistas
  van en círculo y lo demás con las esquinas de la opción `esquinas`.
- **Categoría de Explorar con álbumes o listas** (sin canciones): se recorre con el mismo Muro que
  Inicio (`MuroView` con medio margen, para que el aro de la elegida no se corte, a la derecha de su carátula, sin repetir el nombre de la
  zona): un clic elige (aro, brillo, nombre abajo) y el doble lo abre, o lo que diga la opción
  `clic`. Lo pidió el propietario.
- **«Encajarían aquí»** (`Sugerencias`), al pie de una playlist propia sin filtrar: siete canciones, con «+» (la añade y su
  fila se va; si falla, vuelve) y «Otras». Se piden al llegar abajo desplazándose; si la lista cabe entera, con «Ver canciones».
  Nunca al abrir. Las da [catalogo](catalogo.md).
- **Lista que se hace sola** ([mias](mias.md)): sus reglas como subtítulo, «Cambiar las reglas» y «Guardar como playlist».
- **Playlist abierta:** la franja de filtrar y ordenar ([catalogo](catalogo.md)) sobre sus canciones; las
  numeradas conservan su número. Con canciones marcadas, la franja ofrece qué hacer con ellas. En una propia
  se ordena arrastrando o con Alt+↑/↓. En una propia, el lápiz la edita y el clic derecho en una canción la
  quita, sin perder el sitio en la lista. La lista empieza debajo de la franja (`huecoArriba`): las canciones
  se funden al llegar a ella y nunca pasan por detrás. «Descargar todo» y el recuento son de la lista entera.

## Reglas y decisiones

- **Entrada única del contenedor y tacto**
  ([ADR-26](../decisions/ADR-26-movimiento-interaccion-y-microinteracciones.md)): `DetailView` entra
  y sale con opacidad, escala suave (`0,985 → 1`) y desplazamiento corto de 16 px (`Theme.animNormal`
  / `Theme.animExit`, conservando el último detalle durante la salida) mientras el escenario trasero
  retrocede en `Main.qml`; `tint` transiciona con `ColorAnimation` (`Theme.animColor`), las fichas
  (`SongTile` y `ZoneCard`) responden en `pressed` y `ZoneCard` se eleva suavemente en hover.
- **Anillo polar GPU en `ArtistHero`**: `shaders/orbita.frag` (precompilado a `.qsb` con
  `scripts/shaders.sh` y registrado en `build.rs`) dibuja las 168 rayas analíticamente en un único
  quad GPU sin `Shape`/`CurveRenderer` ni `Theme.renderEpoch`, solo existe con un artista (`Loader`
  en la cabecera de la lista) y mantiene 0 % CPU en reposo (la respiración solo avanza si
  `Player.playing && visible && !Theme.reducedMotion`). Una única `TintProbe` compartida (`satProbe`,
  tapada tras la foto circular) aporta el color de la canción satélite enfocada.
- **Cabecera y canciones en la misma `ListView`**: así la rueda baja de la cabecera a la lista
  sin dos zonas de desplazamiento. Cada elemento de la lista es una fila de fichas
  (`tileRows`, de `columns` en `columns`): solo existen las filas a la vista y unas pocas más.
  El margen va dentro del delegado (`inset`), no en la `x` del delegado
  ([TRAMPAS](../TRAMPAS.md#qt-quick-y-qml)).

- **Medidas comunes** ([ADR-23](../decisions/ADR-23-sistema-de-diseno-medidas-y-piezas-comunes.md)):
  el título de un álbum es `Theme.fontTitle`; el nombre del artista, `fontDisplay`; las etiquetas
  («Canciones», carruseles), `SectionLabel`. El botón de volver y la columna de la carátula van en
  `Theme.margin`. El velo que separa el detalle del escenario está en `Main.qml`.
- **Los botones de la columna caben siempre:** en una ventana baja, la carátula encoge (`portadaSide`) para que
  «Descargar» e «Inspeccionar» no queden tras la cápsula. En un artista, los suyos quedan por encima del velo.
- **Al llegar las canciones se resuelven las seis primeras** ([resolucion](resolucion.md)): la que
  elijas suena al momento.
- **La señalada o elegida también se resuelve** (`apunta`, `elige`): con doble clic, el primero ya la pide.
- **La tapa se abre con un pliegue plano** (`Scale` en X), no con una `Rotation`: las rotaciones de
  más de ~70° acercan la pieza a la cámara y la agrandan ([TRAMPAS](../TRAMPAS.md#qt-quick-y-qml)).
- **El aro de la ficha elegida nunca tapa su título** (petición del propietario): `SongTile` pone
  el título por debajo de lo que sobresale la carátula elegida con su aro y su prisma (`reach`,
  `Theme.selectReach(side, Theme.chosenTileScale)`), y la cuadrícula separa fichas y filas con
  `tileGap`, calculado con ese mismo alcance más lo que crece una vecina bajo el ratón. En un
  artista, la primera fila baja `tileReach` bajo «Canciones».

## Medidas

| Situación | Medida | Fecha y máquina |
|---|---|---|
| Recorrer una playlist de 280 canciones con la rueda (1440×900 Retina, 120 Hz) | 8 ms entre fotogramas (mediana y p90); p99 15–19 ms | 2026-12-26, M4 Pro, release |
| Artista abierto (Daddy Yankee, 1440×900 Retina), con la cabecera «Órbita» / sin ella | 290 / 287–290 MB (dentro del ruido) | 2026-11-18, M4 Pro, release |

## Archivos

| Archivo | Contenido |
|---|---|
| `qml/DetailView.qml` | Detalle con la lista de canciones y la discografía |
| `qml/ArtistHero.qml` | Cabecera «Órbita» («Escenario Vivo») de un artista: foto con latido, anillo polar GPU y tres satélites 2.5D |
| `qml/AlbumFocalHero.qml` | Cabecera «Escenario focal» de un álbum: carátula central sobre anillo polar GPU y satélites Anterior/Siguiente 2.5D |
| `qml/InspectView.qml` | Caja 3D: girar, abrir, sacar el disco |
| `shaders/orbita.frag` (+ `.qsb`) | Sombreador polar de 168 rayas, abanico, halo y onda de latido; se compila con `scripts/shaders.sh` |
| `qml/Sugerencias.qml` | «Encajarían aquí» |
| `qml/PistaFila.qml` | Fila de canción de la disposición «Lista» |

### Dónde está cada cosa

| Concepto | Símbolo |
|---|---|
| Reproducir desde una canción | [`play`](../../qml/DetailView.qml) |
| Tarjeta de las tiras y de la cuadrícula de una categoría | [`ZoneCard`](../../qml/DetailView.qml), [`wall`](../../qml/DetailView.qml) |
| Medidas de la cabecera del artista | [`photo`](../../qml/ArtistHero.qml), [`ringOuter`](../../qml/ArtistHero.qml) |
| Anillo polar GPU, latido y tono | [`orbitaShader`](../../qml/ArtistHero.qml), [`beat`](../../qml/ArtistHero.qml), [`shade`](../../qml/ArtistHero.qml) |
| Cabecera «Escenario focal» y píldoras de pista | [`focalRing`](../../qml/AlbumFocalHero.qml), [`focalAlbum`](../../qml/DetailView.qml), [`FocalTrackPill`](../../qml/DetailView.qml) |
| Hueco sobre la primera fila, bajo la franja | [`huecoArriba`](../../qml/DetailView.qml) |
| Margen de la cuadrícula | [`inset`](../../qml/DetailView.qml) |
| Columnas, lado de la ficha y filas | [`columns`](../../qml/DetailView.qml), [`tileSide`](../../qml/DetailView.qml), [`tileRows`](../../qml/DetailView.qml) |
| Número, automático o carátula (`fichasAlbum`, `fichasPlaylist`) | [`numbered`](../../qml/DetailView.qml), [`fichasMode`](../../qml/DetailView.qml), [`trackMeta`](../../qml/DetailView.qml), [`runTintProber`](../../qml/DetailView.qml) |
| Bajar el detalle en pruebas (`--detail-at`) | [`scrollTo`](../../qml/DetailView.qml) |
| Girar la caja | [`turn`](../../qml/InspectView.qml) |
| Abrir la tapa | [`toggleOpen`](../../qml/InspectView.qml) |
| Sacar el disco | [`toggleDisc`](../../qml/InspectView.qml) |
| Lista de canciones y carátula grande | [`listTracks`](../../qml/DetailView.qml), [`portadaThumb`](../../qml/DetailView.qml) |

## Dependencias

- **[descargas](descargas.md)** (`Descarga`, `Descargas.descargarPistas`): descargar un álbum o una lista y su efecto.
- **[catalogo](catalogo.md)** (`Catalog.detalle`, `Library.openDetail`, `Library.openZona`): el
  detalle abierto.
- **[reproduccion](reproduccion.md)** (`Player.playTracks`, `Player.prefetchTracks`): reproducir y
  precargar.
- **[sesion](sesion.md)** (`Account.signedIn`): «Seguir», en la página de un artista, pide sesión.
- **[historia](historia.md)** (`Historia.lookupArtist`, `Historia.artistInfoJson`): línea discreta «La conoces desde…» en `ArtistHero.qml`, que abre su ficha.
- **[vistas](vistas.md)** (`MuroView`): la cuadrícula de una categoría de Explorar con álbumes.
- **[personalizacion](personalizacion.md)** (`AppSettings.opcion`): las opciones `detalleAlbum`, `fichasAlbum` y `fichasPlaylist`.
- **[interfaz-comun](interfaz-comun.md)** (`SongTile`, `WheelScroll`, `Cover`, botones): las fichas de canción, la rueda y las piezas de la cabecera.
- **La usan:** [ventana](ventana.md).
## Estado actual

- **Última verificación:** 2026-12-26, lista de 280 canciones con la rueda y su barra, fila señalada, artista, Escenario focal con «Descargar todo», «Relacionado» y ventana de 1120×720 ([historial](../history/verificacion/detalle.md)); antes, 2026-12-26, sugerencias al pie (pedir, añadir, fallar, otras) y una lista con reglas; la rueda baja 120 px por muesca; antes, 2026-12-24, lista bajada con la franja encima; marcar varias, ordenar arrastrando, «Seguir», filtrar, editar y quitar; capturas con `--open --filtro` ([historial](../history/verificacion/detalle.md)).
- **Pruebas:** capturas con `--autoplay --open`, `--related ID`, `--shuffle`, `--detail-at y` e `--inspect flip|open|disc`
  ([verificar-interfaz](../runbooks/verificar-interfaz.md)).
- **Sin verificar:** la cuadrícula de canciones con el teclado de verdad y en una ventana
  estrecha; la cuadrícula de una categoría con la rueda de verdad y en una ventana
  estrecha; la cabecera del artista en una ventana estrecha (1120 px) y en Linux; bajar
  con la rueda o el trackpad de verdad (la rueda simulada solo mueve la primera muesca); un artista
  con menos de tres canciones.
- **Historial:** [docs/history/verificacion/detalle.md](../history/verificacion/detalle.md).
