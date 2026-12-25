## Reproductor de música v1.3.2

### Arreglado desde la 1.3.0

- **Lo importado de Google Takeout, con su carátula:** la app busca sola la carátula, el álbum y la duración de cada canción, así que las horas de tu historia también son más exactas.
- **Sin escuchas repetidas en Historia:** si usas la app en dos equipos con una carpeta compartida, algunas canciones se contaban dos veces. La primera vez que abras esta versión, tu historia se corrige sola.
- **Google Takeout en japonés:** se puede importar tal cual, con los títulos limpios.

Actualiza todos tus equipos: cada uno corrige su propia historia.

## Lo nuevo de la 1.3.0

**Si usas YouTube Premium, instala esta versión:** en la 1.1.0, la calidad Premium no sonaba.

### Tu historia musical, nueva entera

- **«Tu año» es un viaje:** la cámara recorre el río de tu música, para en lo que importó (tu obsesión, quién llegó nuevo, el mes que se desbordó) y suena con sus canciones. Al final ves el año entero y puedes volver a cualquier mes.
- **Hoy:** la Historia se abre con tu día en 24 horas, la semana, la racha y lo que escuchabas hace un año.
- **Mezclas que salen solas:** «Las olvidadas», «Tu verano», «De madrugada»… para oírlas o guardarlas como playlist.
- **Tu historia con cada canción y cada artista:** desde cuándo, cuántas veces y a qué horas. Con el clic derecho en cualquier canción.
- **La carrera del año, sellos** para tus hitos y **comparar** dos meses o dos años.
- **Todo se pulsa y suena**, y en «Canciones» buscas entre todo lo que has escuchado.

### Arreglado

- En Álbumes y Playlists, el disco ya no se queda suelto al pasar de una carátula a otra.
- Al bajar por una playlist, las canciones ya no se ven por detrás de la barra de filtrar.
- La letra va siempre recta y no se corta en los bordes.

### Si vienes de la 1.1.0

- **Premium arreglado y mucho más rápido:** la canción empieza al momento y pasa a 256 kbps en cuanto llega, sin cortes.
- **La app se actualiza sola:** a partir de ahora avisa cuando hay una versión nueva y se cambia con un clic. La 1.1.0 y las anteriores no avisan: esta hay que descargarla a mano.
- **Vuelve donde lo dejaste** y, al cerrar la ventana con música, **sigue sonando** desde la bandeja (se cambia en Opciones › Reproducción › «Al cerrar la ventana»).
- **Sonido:** mismo volumen en todas las canciones, sin huecos, fundido opcional, silencio rápido y temporizador de apagado.
- **Tus playlists:** créalas, edítalas, ordénalas arrastrando, fíltralas y marca varias canciones a la vez.
- **Artistas** que se siguen, **«No me gusta»** y **enlaces** de YouTube Music que se pegan y se copian.
- Los botones de la cápsula están siempre en el mismo sitio, con la pausa en el centro.

## Descargar

| Sistema | Archivo |
|---|---|
| Windows 10 (1809 o posterior) u 11, 64 bits | `Reproductor-…-instalador.exe` (o `Reproductor-…-windows-portable.zip`, para usarla sin instalar) |
| macOS 15 o posterior, con Apple Silicon (M1 o posterior) | `Reproductor-…-macos-arm64.dmg` |
| Linux (CachyOS / Arch) | Compilar e instalar con `cd scripts/arch && makepkg -si` (ver `COMPILAR.md`) |

Todo lo que necesita (Qt, mpv, yt-dlp, deno y, en Windows, ffmpeg para la carátula animada) va dentro de los paquetes de macOS y Windows: no hay que instalar nada más.

### La primera vez

Los ejecutables no llevan una firma de pago, así que el sistema avisa al abrirlos la primera vez:

- **Windows:** si aparece «Windows protegió tu PC», pulsa **Más información** y luego
  **Ejecutar de todas formas**.
- **macOS:** abre el `.dmg`, arrastra «Reproductor» a «Aplicaciones» y ábrela. Cuando macOS
  diga que no puede comprobarla, ve a **Ajustes del Sistema › Privacidad y seguridad** y, abajo,
  pulsa **Abrir igualmente** junto a «Reproductor».

Para iniciar sesión: Opciones › Cuenta › **Iniciar sesión**.
