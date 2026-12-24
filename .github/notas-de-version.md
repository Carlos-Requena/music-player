## Reproductor de música v1.2.0

**Si usas YouTube Premium, instala esta versión:** en la 1.1.0, la calidad Premium no sonaba.

- **Premium arreglado y mucho más rápido:** la canción empieza al momento y pasa a 256 kbps en cuanto llega, sin cortes. Lo que ya estaba preparado suena en Premium desde el principio.
- **La app se actualiza sola:** a partir de esta versión avisa cuando hay una nueva y, con un clic, se cambia y se vuelve a abrir donde estabas. También puedes actualizar yt-dlp desde Opciones si YouTube cambia algo.
- **Vuelve donde lo dejaste:** recuerda el volumen, la cola y la canción en su punto.
- **Cierra la ventana y sigue sonando:** la app queda en la bandeja del sistema (la barra de menús en el Mac).
- **Sonido:** todas las canciones al mismo volumen, sin huecos entre ellas, fundido opcional, silencio rápido y temporizador de apagado.
- **Tus playlists:** créalas, edítalas, ordénalas arrastrando y quita canciones. Filtra y ordena cualquier lista, y marca varias canciones a la vez con ⌘/Ctrl o Mayús.
- **Artistas:** síguelos y verás lo nuevo que publican en la primera fila de Álbumes.
- **«No me gusta»** para que una canción no vuelva a salir en la radio, y **enlaces** de YouTube Music que se pegan y se copian.

**Cambia respecto a la 1.1.0:** los botones de la cápsula están siempre en el mismo sitio, con la pausa en el centro. Al cerrar la ventana con música, la app sigue sonando; se cambia en Opciones › Reproducción › «Al cerrar la ventana».

La 1.1.0 y las anteriores no avisan de versiones nuevas: esta hay que descargarla a mano.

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
