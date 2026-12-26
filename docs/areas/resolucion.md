---
area: resolucion
titulo: Resolución del audio y arranque instantáneo
resumen: Obtiene la URL de audio de cada pista (vía rápida, yt-dlp residente o yt-dlp) con caché y precarga, para que suene en décimas de segundo.
archivos: [src/stream.rs, src/resolver.rs, src/daemon.rs, src/ytdlp_daemon.py, src/ytdlp.rs]
opciones: [calidad, ytdlp]
adr: [ADR-03, ADR-05, ADR-08, ADR-24, ADR-25, ADR-30, ADR-34, ADR-36, ADR-39, ADR-43]
---

# Resolución del audio y arranque instantáneo

La pieza que hace que una pista suene al hacer clic. Lo que pasa después (mpv, la cola) es de
[reproduccion](reproduccion.md).

## Qué hace

- Da la URL de audio de un `videoId` en ~0,3 s (vía rápida) o 2–4 s (yt-dlp).
- La **precarga** resuelve por adelantado lo que probablemente se va a pedir, y al hacer clic la
  URL ya está.
- **Calidad** (Opciones › Reproducción): «Alta» da Opus 160k (itag 251) y, si no, AAC 128k (140).
  «Premium · 256 kbps», con sesión, invierte el orden: yt-dlp con las cookies primero.
- **«Actualizar yt-dlp»** (Opciones › Reproducción, con la versión en uso): baja el oficial y lo usa por
  delante del instalado ([ADR-36](../decisions/ADR-36-yt-dlp-que-actualiza-la-app.md)).
- **Sonoridad:** la respuesta de `/player` trae la de cada pista; con yt-dlp o una descarga se pide aparte
  (`stream::measure`). La usa [reproduccion](reproduccion.md) para igualar el volumen.

## Reglas y decisiones

- **Orden de `cached`:** descarga, lo guardado al oírlo ([ADR-43](../decisions/ADR-43-lo-que-oyes-se-guarda-solo.md)) y red. Lo
  guardado en calidad normal no cuenta si se pide Premium: suena mientras llega ella (`suena_mientras`).
- **Lo descargado, antes que nada** ([ADR-34](../decisions/ADR-34-descargas-en-el-equipo.md)): `cached`
  da la ruta del archivo guardado ([descargas](descargas.md)); no se pide ni se precarga su URL.
- **Vía rápida primero, yt-dlp de respaldo**
  ([ADR-03](../decisions/ADR-03-via-rapida-y-yt-dlp-de-respaldo.md)): `/player` con el cliente de
  visionOS, que da URLs directas sin descifrado ni tokens. **Necesita «visitor data»**; sin él,
  `LOGIN_REQUIRED`.
- **Pistas reservadas a cuentas** (`UNPLAYABLE`, muchas «Art Tracks»): sin sesión se avisa al
  momento (`NEEDS_SESSION`, ~0,3 s) en vez de probar yt-dlp. Con sesión van directas a yt-dlp con
  el cliente `web_music` y las cookies, y se recuerdan.
- **Ediciones de otra región:** con la sesión, YouTube Music puede dar la edición de otro país
  de una canción (la japonesa de un single de HOYO-MiX, por ejemplo). Solo la da yt-dlp con las
  cookies (Premium); la vía rápida, sin la cuenta, la ve no disponible. Si una pista no se resuelve
  (calidad normal, o yt-dlp roto), `alternative` busca la canción **sin
  la cuenta** (`ytm::search_songs_anonymous`, título y artista principal) y suena el primer
  resultado que sea la misma canción (`same_song`): un título compatible y, o el mismo artista
  principal y la duración a ±3 s, o (artista traducido, «物語シリーズ» y «MONOGATARI Series») la
  duración a ±1 s; o, con el título traducido («終焉のフィナーレ» y «Caelestinum Finale
  Termini»), el mismo artista principal y la duración a ±1 s entre los cinco primeros resultados.
  Nunca una versión distinta (instrumental, remix, en directo…). La cola apunta a esa edición
  (`Player::replace_video_id`) y se recuerda. Lo que la vía rápida y yt-dlp dan por no
  disponible se apunta (`UNAVAILABLE`): no se reintenta ni se vuelve a pedir, y como la precarga
  ya lo averigua, el clic va directo a la otra edición.
- **Premium se aparca si yt-dlp falla:** si la vía Premium falla con una pista que la vía rápida
  sí da y yt-dlp no dice «no disponible», el fallo es de yt-dlp (p. ej. una versión que ya no
  resuelve los retos de YouTube): durante 10 min (`PREMIUM_PAUSE`) se usa la vía rápida y después
  se vuelve a probar sola. Cambiar la calidad en Opciones anula la pausa. Si yt-dlp dice «no
  disponible» (la cuenta no ve esa pista), solo esa pista pasa a la vía rápida (`FAST_ONLY`).
- **Y si no se deja abrir la URL:** primero la misma URL con el cliente de mpv en vez del de ffmpeg; si
  tampoco, `resolver::rejected` aparca Premium, olvida las demás URLs de esa vía y la pista se carga por la
  vía rápida. Un corte a media pista no aparca nada.
- **Con Premium en frío se piden las dos vías** ([ADR-39](../decisions/ADR-39-suena-ya-y-premium-toma-el-relevo.md)):
  `fast_meanwhile` dice cuándo. No, si Premium está aparcado o la pista solo la da una de las dos.
- **El residente recuerda dos horas lo que no cambia de una canción a otra** (`remember`): la página que dice si
  la cuenta es Premium y la configuración del cliente, 1,6 s de los 2,2. La app guarda una copia (`RECORDADO`, solo en memoria: lleva datos de la
  sesión) y se la da al siguiente residente, porque se cierra al minuto. Son métodos internos de yt-dlp: si
  desaparecen, va como siempre; si una petición falla, se olvida y se repite.
- **El visitor data se pide al abrir la app** (`stream::warm_up`), y no con la primera canción.
- **Un vídeo no cuenta como Premium:** si yt-dlp solo da el formato 18, se usa la vía rápida.
- **Premium nunca baja en silencio:** al aparcarse sale un aviso (`take_premium_notice`).
- **Clientes de yt-dlp:** sin sesión, `web_embedded,mweb` (los de por defecto piden verificación
  anti-bot); con sesión, `web_music` con `player_skip=webpage` (`SESSION_SKIP`). Se pueden forzar con
  `MUSICPLAYER_YTDLP_CLIENTS`.
- **Prefijo según el origen:** las URLs de yt-dlp se cargan como `lavf://URL` y las de la vía
  rápida tal cual ([TRAMPAS](../TRAMPAS.md#youtube-yt-dlp-y-mpv)).
- **Precarga solo de la última petición** (`hint`): recorrer veinte carátulas no lanza veinte
  resoluciones ([ADR-05](../decisions/ADR-05-precarga-de-urls.md)). Lo mismo con las listas de
  álbumes y playlists (`hint_list`, en `player.rs`), que además se guardan como mucho 24 y no se
  descargan dos veces a la vez.
- **El clic no espera a las precargas:** `resolve` (lo que pide el usuario) no cuenta en el límite
  de dos a la vez (`MAX_WORKERS`) y reintenta una vez si falla; una precarga no reintenta (si
  YouTube está rechazando, insistir lo empeora).
- **yt-dlp residente** ([ADR-08](../decisions/ADR-08-yt-dlp-residente.md)), desactivable (`ytdlp`).

## Cómo funciona

`resolve` (en un hilo): caché válida → vía rápida → yt-dlp residente → yt-dlp en un proceso. Si
otra petición ya está resolviendo la misma pista (una precarga), espera a esa. Las URLs se guardan
hasta 10 min antes de su `expire=`.

| Disparador | Qué se resuelve | Dónde |
|---|---|---|
| El foco o el puntero se detienen 250 ms en un elemento (Muro, Lomos; si el puntero sale antes, nada) | Esa canción, o la primera pista del álbum o playlist (y su cola) | `Main.hint` → `Player.prefetchItem` → `hint` o `hint_list` |
| Empieza a sonar una pista | Las tres siguientes de la cola (con repetición, dando la vuelta) | `Player::prefetch_next` → `prefetch` |
| El puntero o el teclado se paran en una canción del detalle, o se elige con un clic (al momento) | Esa canción | `DetailView.apunta`, `DetailView.elige` |
| Se abre un álbum o playlist | Sus seis primeras canciones | `DetailView` → `Player.prefetchTracks` |
| Se carga una sección | Las cuatro primeras canciones sueltas de su primera fila | `SectionView` → `Player.prefetchTracks` |
| Se añade algo a la lista temporal | Esa canción | `Player.addToTemporal` |

El residente (`ytdlp_daemon.py`) se lanza con el intérprete de la línea `#!` del `yt-dlp`
instalado; si yt-dlp es un binario autónomo, `daemon::resolve` devuelve `None` y se usa un proceso
por petición. Se cierra solo tras un minuto sin uso. En Windows, el `yt-dlp.exe` es autónomo y el
residente usa el Python embebido del instalador: el primer `python\python.exe` con `yt-dlp.zip` al
lado en las carpetas de `search_path` ([ADR-25](../decisions/ADR-25-yt-dlp-residente-en-windows.md)).
En la app de macOS para distribuir, el residente usa su propio Python
(`audio::bundled_python`: `Contents/Resources/python/bin/python3`, con yt-dlp instalado dentro y
lanzado con `-B` para no escribir `.pyc` en la app firmada), y `Contents/Helpers/bin/yt-dlp` es un
guion que lanza ese mismo Python ([ADR-30](../decisions/ADR-30-publicar-en-github-con-actions.md)).

## Medidas

| Situación | Desde el clic hasta oír audio | Fecha y máquina |
|---|---|---|
| Vía rápida, sin precarga | ~0,4–0,6 s (resolver 175–360 ms + mpv ~0,2 s) | 2026-11-13, M4 Pro, release |
| Con precarga, o pasando a la siguiente | 64–254 ms | 2026-11-13, M4 Pro, release |
| Álbum sin precarga (incluye bajar su lista) | ~0,8 s | 2026-11-13, M4 Pro, release |
| yt-dlp residente / en un proceso | 2,2–2,5 s / 3,5–4,2 s | 2026-11-13, M4 Pro, release |
| Premium: residente recién reabierto, con lo recordado | 1,3 s | 2026-12-24, M4 Pro, release |
| Vía rápida, sin precarga, con la app ya abierta | 209–246 ms | 2026-12-24, M4 Pro, release |
| Premium, con precarga: suena ya en Premium | 261 ms | 2026-12-24, M4 Pro, release |
| Premium, sin precarga: suena / pasa a Premium desde que su URL llega | 207–264 ms / ~0,4 s | 2026-12-24, M4 Pro, release |
| Premium: resolver con el residente en caliente / la primera / en un proceso | 0,7 s / 2,5–3,4 s / 2,9–3,4 s | 2026-12-24, M4 Pro, release |
| Memoria del residente | ~120 MB mientras vive | 2026-11-13, M4 Pro |
| Windows: vía rápida | ~0,1 s (la primera, 0,3–0,7 s) | 2026-11-22, PC del propietario, Windows 11, release |
| Windows: residente / `yt-dlp.exe` en un proceso (sin sesión) | 2,4–2,5 s (la primera, 4,8 s) / 7,2–7,8 s | 2026-11-22, PC del propietario, Windows 11, release |
| Windows: memoria del residente | ~77 MB en uso, 60 MB privados | 2026-11-22, PC del propietario |
| App de macOS para distribuir: primera pista por el residente (con su arranque) | 3,8–4,7 s | 2026-12-04, M4 Pro, release |

La vía rápida sirve unas 9 de cada 10 pistas.

## Archivos

| Archivo | Contenido |
|---|---|
| `src/stream.rs` | Vía rápida: `/player` con el cliente de visionOS y «visitor data» |
| `src/resolver.rs` | Orden de las vías, caché, precarga, clientes y opciones de yt-dlp |
| `src/daemon.rs` | yt-dlp residente: lanzarlo, pedirle, cerrarlo |
| `src/ytdlp_daemon.py` | El servidor de yt-dlp (Python) |
| `src/ytdlp.rs` | El yt-dlp que actualiza la app: bajarlo, comprobarlo y decidir cuál se usa |

### Dónde está cada cosa

| Concepto | Símbolo |
|---|---|
| Resolver una pista | [`resolve`](../../src/resolver.rs) |
| Precarga de la última petición | [`hint`](../../src/resolver.rs) |
| Precarga de varias | [`prefetch`](../../src/resolver.rs) |
| Orden vía rápida → yt-dlp | [`fast_or_ytdlp`](../../src/resolver.rs) |
| Clientes de yt-dlp | [`ytdlp_clients`](../../src/resolver.rs) |
| Prefijo `lavf://` | [`run_ytdlp`](../../src/resolver.rs) |
| Pistas que exigen cuenta | [`NEEDS_SESSION`](../../src/resolver.rs) |
| Otra edición de una pista no disponible | [`alternative`](../../src/resolver.rs), [`same_song`](../../src/resolver.rs) |
| Premium aparcado tras un fallo de yt-dlp | [`premium_paused`](../../src/resolver.rs) |
| Sonar por la vía rápida mientras llega Premium | [`fast_meanwhile`](../../src/resolver.rs), [`is_premium`](../../src/resolver.rs) |
| Lo que recuerda el residente | [`remember`](../../src/ytdlp_daemon.py), [`RECORDADO`](../../src/daemon.rs) |
| Mejor formato de audio | [`best_audio`](../../src/stream.rs) |
| Visitor data | [`visitor_data`](../../src/stream.rs) |
| Actualizar yt-dlp y cuál se usa | [`actualiza`](../../src/ytdlp.rs), [`activa`](../../src/ytdlp.rs) |
| Premium: qué se pide, vídeo en vez de audio, URL rechazada y sonda | [`SESSION_SKIP`](../../src/resolver.rs), [`video_only`](../../src/resolver.rs), [`rejected`](../../src/resolver.rs), [`probe_premium`](../../src/resolver.rs) |
| Sonoridad de una pista | [`loudness_of`](../../src/stream.rs), [`measure_loudness`](../../src/resolver.rs) |

## Dependencias

- **[descargas](descargas.md)** (`descargas::archivo`): la ruta de una canción guardada.
- **[sesion](sesion.md)** (`account::cookies_copy`, `account::with_session`): cookies para yt-dlp
  y la vía con cuenta.
- **[reproduccion](reproduccion.md)** (`audio::which`): encontrar `yt-dlp` en el `PATH` ampliado.
- **[catalogo](catalogo.md)** (`ytm::http`): el cliente HTTP común para la vía rápida.
- **La usan:** [reproduccion](reproduccion.md) (todas las cargas y precargas),
  [personalizacion](personalizacion.md) (las opciones `calidad` y `ytdlp`).
## Estado actual

- **Última verificación:** 2026-12-24, Premium con la cuenta del propietario y los auxiliares de la app instalada (255–267 kbps), su respaldo sin certificados, y actualizar yt-dlp ([historial](../history/verificacion/resolucion.md)).
- **Pruebas:** `mod tests` de `src/stream.rs` (elección del mejor audio) y de `src/resolver.rs`
  (misma canción en otra edición, artista principal, «no disponible», traducción de errores a
  avisos, caducidad `expire=` y caché en memoria). El resto, con
  `--probe fast`, `--probe resolve` (solo el residente) y `--probe playable` ([verificar-reproduccion](../runbooks/verificar-reproduccion.md)).
- **Sin verificar:** actualizar yt-dlp en Windows, en Linux y en la app de macOS para distribuir, y sin Python (el ejecutable autónomo); Premium 256 kbps con una cuenta Premium real en Linux; en Windows, el
  residente con sesión (`web_music` y cookies), desde la app instalada y con la ventana abierta, y
  las ediciones de otra región y la pausa de Premium; el residente de la app de macOS para
  distribuir con sesión y Premium.
- **Historial:** [docs/history/verificacion/resolucion.md](../history/verificacion/resolucion.md).
