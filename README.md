# Reproductor de música

Cliente de escritorio ligero para YouTube Music en macOS, Linux (CachyOS) y Windows, hecho con
**Qt 6 / QML** para la interfaz y **Rust** para el núcleo. El audio lo reproduce **mpv** y las
URLs de audio las obtiene **yt-dlp**. No usa Electron ni un navegador embebido.

Aspecto por defecto: ventana de vidrio con modo ambiente (el fondo toma el color de la
carátula), letra sincronizada palabra a palabra, y cuatro formas de recorrer la biblioteca:

| Vista | Qué es | Sección |
|---|---|---|
| **Mesa de luz** | Carátulas esparcidas en dos filas sobre una mesa en perspectiva, centrada en vertical: la elegida se levanta hacia la cámara con halo de color, con la regleta de colores debajo | Playlists, Álbumes (por defecto, configurable en Opciones › Pantallas) |
| **Baldas** | Pared de hasta tres baldas iluminadas de lomos 3D con atril protagonista a la izquierda (sin tapar ningún otro disco) y regleta de colores debajo | Playlists, Álbumes (opción en Opciones › Pantallas) |
| **Lomos** | Estantería 3D de cajas con reflejo en el suelo, halo de color y barra para recorrerla | Playlists, Álbumes (opción en Opciones › Pantallas) |
| **Muro** | Cuadrícula de carátulas por zonas; en Explorar, una tarjeta por categoría («Recomendados», «Álbumes y singles nuevos»…) que brilla al pasar el ratón y se abre al pulsarla | Inicio, Explorar, Me gusta, Historial |

En el Muro y en Explorar, lo que está bajo el ratón brilla con el color de su carátula
(Opciones › Aspecto › «Brillo al pasar el ratón» lo desactiva).

Las carátulas llevan las esquinas redondeadas con el radio de la skin, o cuadradas (Opciones ›
Aspecto › «Esquinas de las carátulas»); los artistas, siempre en círculo.

En **Opciones**, la portada dice cómo está todo: pulsa una tarjeta, o escribe lo que buscas. Dentro, cada opción es una línea que se
abre al pulsarla; en color, lo que has cambiado, y en «Lo tuyo», todo eso junto. «Sonando», la letra y Álbumes y Playlists tienen
además su botón de ajustes, para verlos cambiar al momento.

Cada sección usa su vista fija (Muro o Mesa de luz). La letra y la cola van en un panel lateral que
se puede poner a la izquierda o a la derecha, o cerrar con el botón de la barra.

> Cliente **no oficial**: depende de cómo YouTube sirva su contenido. Cuando YouTube cambia
> algo, suele bastar con actualizar yt-dlp.

## Calidad y velocidad

- **Arranque de las canciones**: ~0,25 s desde el clic sin precarga y ~0,1 s con ella (lo
  enfocado, lo que está bajo el ratón y la siguiente de la cola se preparan solos). Con Premium, la
  canción suena en Premium desde el principio si ya estaba preparada; si no, empieza igual de
  rápido en calidad normal y pasa a la Premium en cuanto llega, sin cortes.
- **Calidad**: «Alta» (por defecto) da Opus a ~160 kbps, lo máximo que ofrece YouTube Music sin
  Premium. Con **YouTube Premium** y la sesión iniciada, elige «Premium · 256 kbps» en
  Opciones › Sonido › Calidad del audio. El panel muestra el formato real que suena.

## Personalización

En **Opciones** (con buscador instantáneo, bloques Esencial / Avanzado y modo Compacto):

- **Idioma**: Español, English y 日本語, con cambio al momento sin reiniciar. La traducción y el
  romaji de la letra (NetEase y Kugou) se muestran únicamente cuando el idioma de la app es español.
- **Aspecto**: cinco skins integradas (**Vidrio**, **Medianoche**, **Grafito**, **Neón** y la skin
  clara **Papel**), más tus propias skins oscuras o claras.
- **Vistas y detalle**: Mesa de luz (por defecto), Baldas o Lomos para Álbumes y Playlists; detalle
  de álbum Clásica o Escenario focal, y estilo **Píldoras** para las canciones de álbumes y
  playlists; panel de letra y cola a la izquierda o a la derecha.
- **Barra de reproducción** (Aspecto, con el reproductor «Barra»): Islas, Clásica o Compacta.

### Crear una skin

Copia uno de los archivos de [`skins/`](skins) a la carpeta de skins
(`~/Library/Application Support/musicplayer/skins/` en macOS,
`~/.config/musicplayer/skins/` en Linux), cámbiale el nombre y edítalo. Después pulsa el botón
de recargar (la flecha circular) junto a «Skin» en Opciones › Aspecto; el de la carpeta la
abre.

```json
{
  "nombre": "Mi skin",
  "descripcion": "Una línea que se ve en Opciones.",
  "colores": {
    "fondo": "#0A0C11", "texto": "#FFFFFF",
    "textoSecundario": "#BDFFFFFF", "textoTenue": "#80FFFFFF",
    "vidrio": "#12FFFFFF", "vidrioDenso": "#94121419", "bordeVidrio": "#1FFFFFFF",
    "control": "#1AFFFFFF", "controlActivo": "#2EFFFFFF", "acento": "#FFB070",
    "error": "#FF6B6B"
  },
  "radio": 20,
  "ambiente": 1.0
}
```

Los colores admiten `#RRGGBB` y `#AARRGGBB` (los dos primeros dígitos son la opacidad). Lo
que falte toma el valor de Vidrio. `error` es el color de los errores (el acento es para lo
activado y lo que suena). `radio` es el redondeo de los paneles en píxeles (las carátulas, filas
y menús toman una parte de él) y
`ambiente`, la intensidad del color de fondo (0 lo apaga). Una skin con el mismo nombre de
archivo que una incluida la sustituye. También se admiten **skins claras** (se detectan por la
luminosidad de `fondo` y aceptan opcionalmente `velo`, `pozo`, `relleno` y `sombra` en `colores`;
ver [`skins/papel.json`](skins/papel.json)).

### Skins con imagen de fondo

Una skin también puede ser una **carpeta** (`skins/mi-skin/`) con un `skin.json` y sus
imágenes (rutas relativas a la carpeta):

```json
{ "fondo": "fondo.jpg", "fondoOpacidad": 0.8, "fondoVelo": 0.4 }
```

`fondo` va detrás de todo, recortada para llenar la ventana; `fondoVelo` (0–1) pone encima un
velo del color `fondo` para que el texto se lea sobre imágenes claras.

## Mascotas

Un personaje asomado sobre la barra de reproducción que cambia de pose según lo que pasa y
reacciona unos segundos a lo que haces. Va aparte de las skins (cualquier mascota con cualquier
skin) y se elige en **Opciones › Aspecto › Mascota**; con las opciones abiertas se pasa a la esquina
inferior izquierda de su panel. Cada mascota es una carpeta en `mascotas/` junto a la de skins
(`~/Library/Application Support/musicplayer/mascotas/` en macOS,
`~/.config/musicplayer/mascotas/` en Linux) con sus PNG y un `mascota.json`:

```json
{
  "nombre": "Ralsei",
  "descripcion": "Pínchalo mientras suena una canción para darle «Me gusta».",
  "pincharDaMeGusta": true,
  "poses": {
    "reposo":  { "imagen": "reojo.png",      "alto": 180 },
    "sonando": { "imagen": "bufanda.png",    "alto": 140 },
    "clic":    { "imagen": "verguenza.png",  "alto": 129, "segundos": 1.5 },
    "megusta": { "imagen": "alegria.png",    "alto": 147 },
    "saltada": { "imagen": "desilusion.png", "alto": 145 }
  }
}
```

Cada pose es el nombre del PNG (`"reposo": "quieta.png"`) o `{ "imagen", "alto", "segundos" }`:
`alto` es su alto en píxeles (si unas son solo la cabeza y otras el busto) y `segundos`, cuánto
dura si es una reacción. `alto` en la raíz es el de las poses que no lo digan (160 si falta),
`"espejo": true` las voltea y `"pincharDaMeGusta": true` hace que pincharla mientras suena una
canción le dé «Me gusta» (hace falta sesión).

**Reacciones**: duran unos segundos y mandan sobre todo lo demás.

| Pose | Cuándo | Dura | Si falta, usa |
|---|---|---|---|
| `clic` | Al pincharla | 1,5 s | `nueva` |
| `megusta` | Tras `clic`, si el pinchazo dio «Me gusta» | 2,5 s | `clic` |
| `fallo` | Si el «Me gusta» no se pudo dar (sin sesión, sin red) | 2,5 s | `error` |
| `enfado` | Al pincharla 5 veces en 4 segundos | 3 s | `clic` |
| `saltada` | Al pasar a la siguiente canción (no cuando termina sola) | 2,5 s | `sonando` |
| `playlist` | Al guardar algo en una playlist | 3 s | `megusta` |
| `dj` | Al empezar una canción que ha metido el DJ invitado, con un globo que dice por qué | 4,5 s | `nueva` |

**El resto del tiempo** manda la primera que se cumpla:

| Pose | Cuándo | Si falta, usa |
|---|---|---|
| `error` | Algo falla | `cargando` |
| `cargando` | Una pista tarda más de 0,7 s en arrancar | `reposo` |
| `nueva` | Unos segundos al empezar una pista | `sonando` |
| `sonando` | Mientras suena música | `reposo` |
| `navegando` | Sin música, mientras recorres una sección o abres un álbum (4 s tras el último movimiento) | `pausa` |
| `pausa` | Con una pista en pausa | `reposo` |
| `reposo` | Nada de lo anterior (la única obligatoria) | — |

Con solo `reposo` y `sonando`, la mascota está siempre en `reposo` salvo mientras suena música.
Recorta las poses con un corte recto abajo: así parece apoyada en la barra. En macOS, Vista
Previa quita el fondo blanco (Herramientas › Quitar fondo). «Añadir…», en Opciones › Aspecto,
abre la carpeta de mascotas; pulsa el botón de recargar junto a «Mascota» tras añadir o editar
una (en su recuadro sale la pose `reposo`). Solo se carga la pose visible, a su tamaño en pantalla: unos cientos de KB.

## Decorados

Una ilustración tuya que adorna la app en sus huecos: el arranque y las pantallas vacías, la
búsqueda, el margen libre de «Sonando», el fin del Muro, del álbum y de la letra, la cola corta,
Lomos y Cubeta, Historia y sus Hitos, Opciones, el ecualizador y el menú de guardar en una
playlist. Va aparte de la skin y de la mascota, está quieta (no gasta CPU) y no tapa ni recibe
clics. Se elige en **Opciones › Aspecto › Decorado** («Ninguno» la quita del todo), con:

- **Dónde se ve**: Discreto, Equilibrado (por defecto), En toda la app o Personalizado.
- **Presencia** (Sutil, Normal, Destacada), **Tamaño** (Compacto, Medio, Amplio), **Lado sin
  mascota** (Derecha, Centro, Izquierda), **Modo nocturno** (de 22:00 a 07:00, algo más presente) y
  **Escucha tranquila** (en «Sonando», aparece tras 30 s, 45 s o 2 min sin tocar nada).
- **Detalles prismáticos**: los colores de la llama en el progreso, «Me gusta», el foco, las
  pestañas, los avisos, el tirador y más (No, Con decorado, Siempre).
- **Personalizar cada zona** (plegable): en cada zona, el decorado principal, ninguno u otro de tus
  decorados. Así puedes quitar la imagen solo de una zona, o poner otra, sin perder el diseño ni
  los detalles prismáticos.
- En «Sonando», el botón **Zen** quita todo menos la carátula, que respira suavemente con la
  música (sin decorado). Esc, un clic fuera de la carátula o «Salir de Zen» (asoma al mover el
  ratón) vuelven.

Cada decorado es una carpeta en `decorados/` junto a la de skins
(`~/Library/Application Support/musicplayer/decorados/<id>/` en macOS,
`~/.config/musicplayer/decorados/<id>/` en Linux) con su imagen y un `decorado.json`:

```json
{
  "nombre": "Ralsei, llama de mago",
  "autor": "nombre del artista",
  "imagen": "ralsei-llama.jpg",
  "mezcla": "luz",
  "umbral": 0.05,
  "alto": 0.62,
  "prisma": ["#FFB3D9", "#FFF3C4", "#9EF0FF", "#C9B3FF", "#B8FFD9"],
  "recortes": { "llama": [0, 0.12, 0.44, 0.44], "cara": [0.35, 0.04, 0.61, 0.52] },
  "imagenes": { "muro": "otra-imagen.png" }
}
```

- `nombre` e `imagen` son obligatorios (JPG o PNG, con ruta relativa a la carpeta).
- `mezcla`: `"luz"` (por defecto) vuelve transparente el fondo negro de la imagen, ideal para
  dibujos sobre negro; `"normal"` respeta la transparencia de un PNG.
- `umbral` (0–0,5, por defecto 0,05): cuánto negro se quita. Súbelo si queda un velo oscuro
  alrededor; bájalo si se comen las sombras de la figura.
- `alto` (0,2–1, por defecto 0,62): alto en las pantallas vacías, como fracción del espacio libre.
- `autor`: se muestra en Opciones, junto al nombre.
- `prisma`: colores (`#RRGGBB`) para los **detalles prismáticos**: con la opción en «Con
  decorado» (por defecto), la barra de progreso y «Me gusta» se pintan con ese degradado; en
  «Siempre», con el del decorado o uno pastel de serie; en «No», nunca.

- `recortes` (opcional): trozos de la imagen para los sitios pequeños (`llama`: mini,
  aviso de «Me gusta», fin del álbum; `cara`: cola corta, cuenta, librillo del CD), como
  `[x, y, ancho, alto]` en fracciones de la imagen (0–1). Sin ellos, se usa la figura entera.
- `imagenes` (opcional): otra imagen para una zona concreta (`arranque`, `busqueda`, `sonando`,
  `tranquila`, `inspeccionar`, `estanterias`, `detalle`, `muro`, `panel`, `mini`, `historia`,
  `opciones`, `guardar`, `fondo`).

«Añadir…» abre la carpeta de decorados; pulsa el botón de recargar junto a «Decorado» tras añadir
o editar uno. La imagen solo se carga mientras se ve (unos MB) y se suelta al apartarse.

## Plugins

En **Opciones › Cuenta**:

- **Controles del sistema** (activado por defecto): teclas multimedia, Centro de control en
  macOS y MPRIS en Linux (el panel de música del escritorio).
- **Discord** (activado por defecto): muestra «Escuchando *título de la canción*» en tu perfil y
  en la lista de miembros, con el artista, la carátula y el tiempo. Se conecta solo en
  cuanto Discord está abierto, también si lo abres con la música ya sonando. No hay que
  configurar nada.
- **Last.fm** (scrobbling): crea una clave de API gratis en
  [last.fm/api/account/create](https://www.last.fm/api/account/create), pega la clave y el
  secreto, pulsa **Conectar con Last.fm**, acepta en la web que se abre y pulsa **Ya lo he
  autorizado**. Envía «escuchando ahora» y hace el scrobble al escuchar la mitad o 4 minutos.
- **ListenBrainz**: crea una cuenta gratis en [listenbrainz.org](https://listenbrainz.org),
  copia tu token de [listenbrainz.org/settings](https://listenbrainz.org/settings/), pégalo y
  pulsa **Conectar**. Envía tus escuchas como Last.fm y, con ellas, **Explorar** te muestra las
  listas que ListenBrainz genera para ti cada semana (Exploración semanal, Jams), tus
  recomendaciones y las novedades de tus artistas. Tarda unos días en tener datos; puedes
  importar tu historial de Last.fm desde su web. Sin cuenta, Explorar muestra lo más escuchado
  de la semana en ListenBrainz. En Opciones › Pantallas › **Fuente de Explorar** puedes volver al
  Explorar de YouTube Music (novedades, listas de éxitos y ánimos). Con las dos fuentes, Explorar
  empieza por **Recomendados**: las canciones que YouTube Music te propone en su Inicio.

La sección **Historia** guarda tu historial musical en local (lo que escuchas en la app, el móvil
por YouTube Music, Takeout, Last.fm o ListenBrainz) con línea temporal, recopilaciones mensuales,
patrones, sellos y «Tu año», un viaje por la música del año.

### Sincronizar la Historia entre Mac y Windows (Google Drive)

Cada equipo escribe únicamente sus propios diarios (`diario-<equipo>-AAAA-MM.jsonl`) y mantiene su
índice SQLite en local, así que puedes compartirlos sin corrupción ni conflictos con **Google Drive
para escritorio** (también funciona con iCloud, OneDrive o Syncthing):

1. Crea una carpeta en tu Google Drive (p. ej. `Mi unidad/Musica/Historia`).
2. En **macOS** y en **Windows**, abre **Opciones › Cuenta › Carpeta compartida de historia**,
   pulsa **Elegir…** y selecciona esa misma carpeta (`~/Library/CloudStorage/GoogleDrive-…/Mi unidad/…`
   en macOS y `G:\Mi unidad\…` en Windows). Los diarios locales se copian solos y las escuchas,
   borrados y notas de ambos equipos se unifican automáticamente.

La configuración de los plugins (con el secreto y la sesión de Last.fm y el token de
ListenBrainz) se guarda en
`plugins.json`, legible solo por tu usuario.

## Cuenta

Funciona sin cuenta (inicio, explorar, novedades, búsqueda). Con sesión aparecen tu inicio
personalizado, **Playlists** (solo las de tu biblioteca de YouTube Music), tus álbumes y
**Me gusta**, y YouTube rechaza menos peticiones.

Opciones › Cuenta › **Iniciar sesión**. Se abre una ventana con la página de Google; entra con
tu cuenta y, al volver a YouTube Music, la ventana se cierra sola. La ventana es un programa
aparte con una sesión privada: al cerrarse no queda nada salvo las cookies de youtube.com.

- **macOS**: usa el WebKit del sistema; no hace falta nada más ni ningún permiso.
- **Linux**: usa Qt WebEngine (`sudo pacman -S qt6-webengine`, incluido en
  `scripts/instalar-linux.sh --dependencias`). Sin él, la app ofrece importar la sesión del
  navegador.

**Importar desde el navegador** (alternativa): la app usa la sesión que ya tienes abierta en tu
navegador.

1. Abre music.youtube.com en Chrome, Firefox, Brave… e inicia sesión allí.
2. En la app: Opciones › Cuenta → elige el navegador → **Iniciar sesión** (o **Importar de…**).
3. En macOS, importar exige **Acceso total al disco** para la app desde la que abres el
   reproductor, porque el sistema protege los datos de los navegadores.

Si la importación falla, `musicplayer --probe cookies chrome` (o el navegador que uses) explica el motivo sin
mostrar ni guardar ninguna cookie.

Solo se copian las cookies de youtube.com, a `cookies.txt` en la carpeta de configuración,
legible únicamente por tu usuario. **Cerrar sesión** lo borra. Si la sesión caduca, la app lo
detecta al arrancar y te avisa.

## Descargar

Ejecutables listos para usar, con todo dentro (Qt, mpv, yt-dlp y deno), en
**[Releases](https://github.com/Carlos-Requena/music-player/releases)**:

| Sistema | Archivo |
|---|---|
| Windows 10 (1809 o posterior) u 11, 64 bits | `Reproductor-<versión>-instalador.exe`, o el `.zip` portátil para usarla sin instalar |
| macOS 15 o posterior, Apple Silicon | `Reproductor-<versión>-macos-arm64.dmg` |

No llevan una firma de pago, así que la primera vez el sistema avisa. En Windows: «Más
información» › «Ejecutar de todas formas». En macOS: Ajustes del Sistema › Privacidad y seguridad ›
«Abrir igualmente». Cómo se publican: [runbooks/publicar-version](docs/runbooks/publicar-version.md).

## Requisitos

- Rust 1.80 o superior (`cargo`)
- Qt 6.9 o superior: módulos base, declarative (QML/Quick) y shadertools
- mpv
- yt-dlp y un runtime de JavaScript para él: deno (recomendado) o Node.js

### macOS (Homebrew)

```bash
brew install rust qtbase qtdeclarative qtmultimedia qtshadertools mpv yt-dlp deno ffmpeg
```

### CachyOS / Arch Linux

```bash
sudo pacman -S rust qt6-base qt6-declarative qt6-multimedia qt6-shadertools mpv yt-dlp deno ffmpeg
```

### Windows

Un instalador `.exe` que lleva dentro Qt, mpv, yt-dlp y deno: se crea con
`scripts\crear-instalador-windows.ps1` (lo que necesita, en [COMPILAR.md](COMPILAR.md#windows)), o se descarga de [Releases](#descargar).

> La compilación y las pruebas se han hecho en macOS. Linux y Windows no se han probado todavía.

## Compilar e instalar

Guía completa para macOS, CachyOS y Windows, con scripts que crean la app, la entrada del menú o el instalador:
**[COMPILAR.md](COMPILAR.md)**. Para probar rápido:

```bash
cargo run --release
```

La primera compilación tarda un par de minutos (genera el puente C++ de cxx-qt); las
siguientes, unos 10 s.

## Uso

| Acción | Cómo |
|---|---|
| Moverse por la vista | Flechas, rueda del ratón o clic |
| Abrir lo enfocado | `Intro`, doble clic en el Muro o clic en la carátula central. Una canción suena; un álbum, playlist o artista abre su detalle |
| En el detalle | `↑ ↓` elegir canción, `Intro` reproducir, `S` aleatorio, `I` inspeccionar, `Esc` volver. Con el ratón, un clic elige la canción y el doble la hace sonar (en la cola, la temporal y el Muro también); Opciones › Escuchar › «Clic en una canción» › «Un clic» la hace sonar al primero |
| Menú de lo elegido | `Mayús+F10` o la tecla Menú abren el del clic derecho; `↑ ↓` y `Intro` eligen |
| Inspeccionar una caja | `I` sobre un álbum o playlist: `← →` girar (contraportada con las canciones), `Espacio` abrir, `D` sacar el disco, `Intro` reproducir, `Esc` salir |
| Pausa / reanudar | `Espacio` |
| Volumen | Acerca el ratón al altavoz de la cápsula y sale la barra, o gira la rueda sobre él |
| Silenciar | `Mayús+M` o el altavoz |
| Cerrar sin parar la música | Cierra la ventana: sigue sonando y la app queda en la bandeja del sistema (la barra de menús en el Mac), con pausa, siguiente, silenciar y «Salir». Sin música, cerrar sale. Opciones › La app › «Al cerrar la ventana» |
| Volver donde lo dejaste | Al abrir están el volumen, la cola y la canción en su punto, en pausa. Opciones › La app › «Al abrir la app» |
| Temporizador de apagado | La luna de la cápsula o de la barra: de 15 a 90 minutos o al acabar la canción |
| Filtrar y ordenar | La franja sobre una playlist abierta, «Me gusta» y Descargas, o `Mayús+⌘F` / `Ctrl+Mayús+F`. Elegir otra vez el mismo orden le da la vuelta; se recuerda en cada lista |
| Enlaces de YouTube Music | `⌘V` / `Ctrl+V` abre el que tengas copiado (también en «Buscar»). Clic derecho › «Copiar enlace» da el de cualquier canción, álbum, playlist o artista |
| Tus playlists | «Nueva playlist» en la barra de Playlists o en «Guardar en…» del clic derecho. Clic derecho en una tuya para editarla o borrarla, y en una de sus canciones para quitarla |
| Varias canciones a la vez | `⌘`/`Ctrl` y clic marca una, `Mayús` y clic un tramo, `⌘A` todas y `Esc` ninguna. La franja de arriba y el clic derecho dicen qué hacer con ellas: reproducir, a la cola, guardar, descargar o quitar |
| Ordenar una playlist tuya | Arrastra una canción (o las marcadas) a su sitio, o `Alt+↑ ↓`. Con la lista en su orden y sin filtrar |
| Canciones que encajan en tu playlist | Al final de una tuya, «Encajarían aquí»: `+` la añade y «Otras» trae más |
| Listas que se hacen solas | En Playlists, el botón de la estrella: una frase con reglas («que he oído más de 10 veces, pero no en 3 meses»). Pulsa lo resaltado para cambiarlo. Se calculan con tu historia cada vez que las abres |
| Etiquetas tuyas | Clic derecho en una canción › «Guardar en…» › «Etiquetas…» (con varias elegidas, a la vista). Se filtra por ellas en la franja y sirven de regla en las listas |
| DJ invitado | El botón de los auriculares en la cola: mete canciones suyas entre las tuyas (parecidas, del mismo artista o de tu historia), una cada 1, 2, 3 o 5. Van marcadas y tu mascota dice por qué. Si quitas una, no la repone |
| Fijar en Inicio | Clic derecho › «Guardar en…» › «Fijar en Inicio» en una canción, álbum, playlist, artista, lista o mezcla: hasta ocho, arriba. Se ordenan arrastrando o con `Alt+← →` |
| Ordenar Inicio | Clic derecho en el nombre de una fila: subir, bajar u ocultar. Las ocultas, en Opciones › Pantallas |
| Mezclar artistas | Clic derecho en un artista › «Mezclar con…», o la última tarjeta de las mezclas en Historia › Hoy: de dos a cinco, con los que se les parecen |
| De entonces a hoy | La primera mezcla de Historia › Hoy: de lo primero que oías a lo de ahora, en orden; la cola dice la época |
| Seguir a un artista | «Seguir» en su página. Lo nuevo de los que sigues sale en la primera fila de Álbumes, con un punto en la pestaña |
| Canciones de otro país | Si guardaste la edición japonesa de una canción (HOYO-MiX, anime) y aquí no se puede escuchar, suena la misma grabación de la edición de aquí, con tu título |
| «No me gusta» | Clic derecho en una canción: no vuelve a salir en la radio |
| Fundido entre canciones | Opciones › Sonido › «Fundido»: según la canción (escucha cómo acaba cada una) o 3, 6 o 10 segundos. Las de un mismo disco van seguidas, sin hueco |
| Que la música siga | Al acabar un disco, una lista o tus descargas continúa con música parecida a la última canción; en la cola, «Parecido a …» dice dónde empieza. Opciones › Escuchar › «Al acabar la cola» para que pare |
| Volver a oír sin conexión | Lo que escuchas se guarda solo (hasta 2 GB; Opciones › Escuchar › «Guardar lo que vas oyendo»). Está en la sección «Descargas», aparte de tus descargas, con «Vaciar» |
| La cola | Sobre ella: volver a la cola anterior, guardarla como playlist o vaciarla (queda la que suena, y se puede deshacer) |
| Tus ajustes en otro equipo | Opciones › La app: guarda una copia y tráela allí, por la carpeta compartida de la Historia o con un archivo. Lleva opciones, etiquetas y listas que se hacen solas (se suman a las que haya), lo fijado en Inicio, skins, mascotas y decorados; nunca tu cuenta ni tus claves |
| Elegir por dónde suena | Clic derecho en la cápsula › «Sonido» › «Salida de audio», la bandeja u Opciones › Sonido. Si la desconectas, sigue por la del sistema y vuelve a ella cuando reaparece |
| Ecualizador y auriculares | Opciones › Sonido › «Ecualizador». Busca tu modelo de auriculares para cargar su corrección, de [AutoEq](https://github.com/jaakkopasanen/AutoEq) (licencia MIT, © Jaakko Pasanen). «Solo para …» da a esa salida su propio ecualizador |
| Velocidad y tono | Clic derecho en la cápsula › «Sonido» › «Velocidad y tono…», o en Opciones › Sonido: de 0,5× a 2× y de −6 a +6 semitonos, cada uno por su lado. Al abrir la app, normal |
| Qué le pasa al sonido | Pulsa la calidad en el panel de la letra, o clic derecho en la cápsula › «Sonido»: de dónde viene la canción, qué cambios le haces y por dónde sale. Cada paso lleva a su opción |
| La canción entera, de un vistazo | Acerca el ratón a la línea de abajo (Horizonte): sale la silueta de la canción, con lo que falta más tenue |
| Botones en la barra de tareas (Windows) | Deja el ratón sobre el icono de la app: anterior, pausa, siguiente y «Me gusta» |
| Versión nueva | La app avisa cuando la hay y, con un clic, se cambia y se abre donde estaba. En Linux abre la página de descarga. Opciones › La app › «Versión» para buscarla al momento |
| Buscar | `⌘F` / `Ctrl+F` o el campo «Buscar»: encuentra lo que ya está cargado y añade lo de YouTube Music. `↑ ↓` eligen e `Intro` abre |
| Poner al día | `⌘R` / `F5`, o pulsar la sección en la que ya estás. Sola, al volver a la app tras media hora |
| Opciones | `⌘,` / `Ctrl+,` o el botón de ajustes |
| Mini reproductor | `M` o el botón junto al altavoz; `Esc` o la flecha vuelven a la ventana completa |
| Reproductor | Una cápsula abajo, siempre en el mismo sitio y con la pausa en el centro; al acercar el ratón se avivan el resto de botones. El progreso es una línea de luz en el borde de la ventana (Horizonte) o llena la cápsula (Líquida); pulsa o arrastra para saltar. Opciones › Aspecto › «Reproductor», donde también está la barra fija |
| Descargas | Clic derecho › «Descargar» en una canción, un álbum o una playlist: audio, carátula y letra quedan en tu equipo y suenan sin conexión. Están en la sección «Descargas»; se quitan con el clic derecho |
| Pantalla «Sonando» | Se abre con un clic en la cápsula: la carátula en grande sobre sus colores, y a la derecha la letra (si la hay) y la cola. Se cierra con la flecha o `Esc`; un clic en la carátula la hace «latir» |
| Letra | Al estilo de Better Lyrics: la línea que suena, grande y brillante a un tercio de la altura, con sus palabras rellenándose al cantarse; las demás, atenuadas, y en las pausas instrumentales tres puntos. Clic en una línea salta a ese momento. Si en «Sonando» no quieres letra ni cola, el botón del panel de la barra las quita y centra la carátula. Opciones › Letra › «Calidad de la letra»: Calidad (todo a 60 Hz, ~32 % de CPU), Equilibrado (~20 %, por defecto) o Bajo (~14 %, lo mismo que con la cola a la vista) |
| Letra desincronizada | Bajo la letra: `−` la adelanta y `+` la atrasa medio segundo; se guarda para esa canción. Clic en el texto la deja en hora. Si no encaja, prueba otra fuente: pulsa su nombre («· NetEase ↻») y pasa a la siguiente (también se recuerda). Origen preferido, tamaño, tipo de letra y grosor en Opciones › Letra |
| Lista temporal | Clic derecho en una canción, álbum o playlist › «Guardar en…» › «Añadir a la lista temporal». Se ve en la pestaña «Temporal» del panel: «Reproducir en bucle», quitar canciones o vaciarla. No se guarda al cerrar la app |
| Repetir | Botón de repetir junto a «Siguiente»: cada pulsación pasa de desactivado a repetir la cola y a repetir solo la canción (el icono lleva un «1»), y vuelta a desactivado. «Siguiente» sigue saltando de canción |
| Categorías de playlists | En Playlists, pestañas bajo la navegación (Todas, las tuyas y «+»). ↑/↓ o RePág/AvPág cambian de pestaña. Clic derecho en una playlist › «Cambiar…» › «Categorías» › marca las suyas o «Nueva categoría…»; clic derecho en una pestaña para renombrarla o borrarla. Se guardan en este ordenador (YouTube Music no tiene carpetas) |
| Cola | Clic derecho en una canción, álbum o playlist › «Reproducir a continuación» (justo detrás de la que suena) o «Añadir a la cola» (al final). En la pestaña «Cola» (panel o «Sonando») arrastra una canción para cambiarla de sitio; su clic derecho la sube a la siguiente o la quita |
| Guardar en una playlist | Con sesión: clic derecho › «Guardar en…» › elige una de tus playlists. Se guarda en tu cuenta (sin duplicar si ya estaba); un álbum o playlist añade todas sus canciones |
| Registrar escuchas | Con sesión, lo que escuchas cuenta en YouTube Music: historial, recomendaciones y reproducciones para el artista. Opciones › Cuenta › «Registrar en YouTube Music» lo desactiva. YouTube puede pausar otro dispositivo que suene a la vez con tu cuenta |
| Portada de una playlist | Clic derecho en una playlist tuya › «Cambiar…» › «Cambiar portada…» (JPG o PNG de 360 × 360 o más). Se sube a tu cuenta y se ve también en la app del móvil |

Las descargas se guardan en `~/Library/Application Support/musicplayer/descargas/` (macOS),
`~/.local/share/musicplayer/descargas/` (Linux) o `%APPDATA%\musicplayer\descargas\` (Windows).

Las opciones se guardan en `~/Library/Application Support/musicplayer/settings.json`
(macOS) o `~/.config/musicplayer/settings.json` (Linux).

## Problemas frecuentes

- **«No se pudo reproducir esta pista».** YouTube a veces rechaza las peticiones sin sesión,
  sobre todo tras muchas seguidas. Actualiza yt-dlp (`brew upgrade yt-dlp` o
  `sudo pacman -Syu yt-dlp`) y vuelve a intentarlo pasados unos minutos.
- **«No se pudo iniciar el motor de audio (mpv)».** mpv no está instalado o no está en
  `/opt/homebrew/bin`, `/usr/local/bin` ni en el `PATH`.
- **Sin letra.** La letra sincronizada viene de [LRCLIB](https://lrclib.net), NetEase Cloud
  Music y Kugou; no todas las canciones la tienen. Si la que sale no es la buena, pulsa el nombre
  de la fuente bajo la letra para probar la siguiente.

## Documentación

- [docs/GUIA.md](docs/GUIA.md): **guía para aprender el proyecto desde cero** (Rust y QML
  explicados con su propio código, recorrido de un clic, recetas y ejercicios).
- [COMPILAR.md](COMPILAR.md): compilar e instalar en macOS, CachyOS y Windows.
- [docs/AGENTES.md](docs/AGENTES.md): **normas para colaboradores y agentes** (comandos,
  convenciones, cómo verificar, cómo documentar).
- [docs/INDEX.md](docs/INDEX.md): qué leer para cada tarea; una ficha por área del programa en
  [docs/areas/](docs/areas/), decisiones en [docs/decisions/](docs/decisions/README.md) y
  procedimientos en [docs/runbooks/](docs/runbooks/).
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md): cómo encajan las piezas, hilos y memoria.
- [docs/TRAMPAS.md](docs/TRAMPAS.md): errores conocidos de Qt, cxx-qt, mpv y YouTube.
- [docs/ROADMAP.md](docs/ROADMAP.md): qué falta y en qué orden.
