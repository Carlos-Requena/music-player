---
area: descargas
titulo: Descargas
resumen: Guarda canciones, álbumes y playlists en el equipo (audio, carátula y letra) para oírlos sin conexión o aunque YouTube los retire, con un efecto propio mientras bajan.
archivos: [src/descargas.rs, qml/Descarga.qml, qml/DescargasBar.qml]
opciones: [descargaEfecto]
adr: [ADR-34]
---

# Descargas

Clic derecho en una canción, un álbum o una playlist › **Descargar**; en un álbum o una lista abiertos,
el botón con la flecha. Lo guardado está en la sección **Descargas** de la navegación.

## Qué hace

- **Guarda tres cosas por canción:** el audio tal cual lo da YouTube (Opus o AAC, sin recodificar, unos
  4 MB), la carátula en grande y la letra. Con eso suena sin red, también con su letra.
- **Suena desde el equipo siempre que esté guardada**, se pulse donde se pulse: al momento y aunque
  YouTube la haya retirado. Desde la sección Descargas suena toda la lista, a partir de la elegida.
- **Un álbum o una playlist** ponen a la espera las que falten. Se bajan de una en una; si se cierra la
  app, siguen al abrirla, y sin red se paran y siguen cuando vuelva.
- **El efecto** (elegido por el propietario: «dale un efecto propio»): la carátula se apaga y vuelve a
  la vida según llega la canción. Opción `descargaEfecto`: **Tinta** (por defecto, elegido por el propietario: el color sube como un
  líquido con una línea de luz), **Surco** (una aguja la graba en espiral, de fuera adentro) o
  **Revelado** (aparece por cuadros). Al acabar la cruza un destello y cae la marca de guardada en la
  esquina. Al pedirla desde el menú, la carátula vuela a la pestaña Descargas, que lleva un hilo con lo
  que falta. En un álbum abierto, la carátula grande lleva la cuenta de todo.
- **Quitar:** clic derecho › Quitar la descarga, con una segunda pulsación para confirmar (puede que ya
  no esté en YouTube). La franja de la sección dice cuántas hay y cuánto ocupan, deja las que faltan y
  abre la carpeta.
- **Filtrar y ordenar** con la franja de [catalogo](catalogo.md), junto a la de lo que ocupan.
- Cada canción guarda su sonoridad, para igualar el volumen también sin conexión
  ([reproduccion](reproduccion.md)).

## Reglas y decisiones

- **Son datos del propietario** ([AGENTES §7](../AGENTES.md#7-norma-los-datos-del-propietario-no-se-tocan)):
  van en `<datos>/musicplayer/descargas/`, no en la caché. Nada las borra salvo «Quitar la descarga». Un
  índice ilegible se aparta como `indice.json.roto`, no se pisa.
- **El reproductor no sabe que existen** ([ADR-34](../decisions/ADR-34-descargas-en-el-equipo.md)):
  `resolver::cached` devuelve la ruta del archivo como si fuera una URL ya resuelta, así que ni el clic ni
  la precarga piden nada a la red.
- **De una en una, a trozos de 1 MB y con 1,2 s entre canciones** (`TROZO`, `RESPIRO`): googlevideo
  frena las peticiones sin rango y YouTube rechaza las ráfagas.
- **Un archivo a medias nunca cuenta**: se baja como `.parcial`, se comprueba el tamaño y se renombra.
- **El efecto va por detrás de la descarga**: una canción llega en menos de un segundo, y `nivel` tarda
  algo más de uno en llenarse. Sin descargas no crea nada; con movimiento reducido, sin oleaje.
- **Discord, Last.fm y la historia reciben la miniatura de internet** (`miniatura_publica`), no la ruta
  local.

## Cómo funciona

`Descargas.descargar` (canción, álbum o playlist) → `espera` (sin repetir, `pendientes.json`) → un hilo
(`trabaja`): `resolver::resolve` (o la otra edición, `alternative`) → `baja` → carátula y letras →
`indice.json` → señal `guardada`. Un fallo de red se reintenta a los 4, 15 y 45 s; una canción que YouTube
no da se quita de la espera con un aviso. En QML, `Catalog.descargadas` y `Catalog.pendientes` dicen por
`videoId` cómo está cada una.

Para verlo a medias, `MUSICPLAYER_DESCARGA_LENTA=ms` espera eso cada 64 KB. `--probe descarga <videoId>`
baja una a una carpeta temporal y la borra.

## Medidas

| Situación | Medida | Fecha y máquina |
|---|---|---|
| Bajar el audio de una canción de 4 min (3,8 MB), con su resolución | 0,7 s | 2026-12-23, M4 Pro, release |
| Sección Descargas con cinco canciones, quieta | 201 MB; 0,07 s de CPU en 20 s | 2026-12-23, M4 Pro, release |

## Archivos

| Archivo | Contenido |
|---|---|
| `src/descargas.rs` | Singleton `Descargas`: espera, descarga, índice, borrar y sonda |
| `qml/Descarga.qml` | Efecto y marca sobre una carátula |
| `qml/DescargasBar.qml` | Franja de la sección: cuánto hay, qué baja, dejarlo y abrir la carpeta |
| `shaders/descarga.frag` (+ `.qsb`) | Los tres efectos y el destello; se compila con `scripts/shaders.sh` |

### Dónde está cada cosa

| Concepto | Símbolo |
|---|---|
| Ruta de una canción guardada | [`archivo`](../../src/descargas.rs) |
| Bajar a trozos | [`baja`](../../src/descargas.rs), [`TROZO`](../../src/descargas.rs) |
| El hilo que baja la espera | [`trabaja`](../../src/descargas.rs), [`REINTENTOS`](../../src/descargas.rs) |
| Nivel que se ve y destello | [`nivel`](../../qml/Descarga.qml), [`destello`](../../qml/Descarga.qml) |

## Dependencias

- **[resolucion](resolucion.md)** (`resolver::resolve`, `alternative`): la URL de cada audio.
- **[letra](letra.md)** (`lyrics::fetch`, `rank`): la letra que se guarda.
- **[reproduccion](reproduccion.md)** (`player::album_queue`, `track_from`): las canciones de un álbum.
- **[catalogo](catalogo.md)** (`ytm::http`, `Catalog`): cliente HTTP y estado para la interfaz.
- **[sesion](sesion.md)** (`account::cookies_file`): el mensaje de error con o sin cuenta.
- **[ventana](ventana.md)** (`animada::file_url`): la URL local de la carátula.
- **La usan:** [resolucion](resolucion.md), [reproduccion](reproduccion.md), [vistas](vistas.md),
  [detalle](detalle.md), [interfaz-comun](interfaz-comun.md) y [ventana](ventana.md).

## Estado actual

- **Última verificación:** 2026-12-24, franja de filtro y orden junto a la de lo que ocupan (captura con un índice falso) ([historial](../history/verificacion/descargas.md)).
- **Pruebas:** `mod tests` de `src/descargas.rs` (nombres seguros, tipo y tamaño, índice roto).
- **Sin verificar:** con sesión (Premium y canciones que solo da la cuenta); una playlist larga; cortar la
  red a mitad de una descarga; borrar la que está sonando, sobre todo en Windows (el archivo está en uso y
  puede quedarse en la carpeta); Linux y Windows.
- **Historial:** [docs/history/verificacion/descargas.md](../history/verificacion/descargas.md).
