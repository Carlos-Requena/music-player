## Reproductor de música v1.1.0

Una interfaz nueva que responde al ratón y descargas para oír tu música sin conexión:

- **Reproductor en cápsula:** abajo y centrado, se abre al acercar el ratón. El progreso puede ser una línea de luz en el borde de la ventana (**Horizonte**) o llenar la cápsula (**Líquida**). La barra de siempre sigue en Opciones › Apariencia › Reproductor.
- **Todo responde al ratón:** las carátulas se inclinan y apartan a sus vecinas, y viajan de la rejilla a la cápsula, a «Sonando» o al álbum. Cuánto se inclinan se elige en Opciones (o se quita).
- **Descargas:** clic derecho › **Descargar** en una canción, un álbum o una playlist. Se guardan en tu equipo con su carátula y su letra, y suenan sin conexión, desde la nueva sección **Descargas**. Con tres efectos a elegir mientras bajan.
- **Álbumes y playlists en lista** de dos columnas, Inicio con una recomendación protagonista y Explorar en mosaico.
- **Búsqueda en paleta:** encuentra al instante lo que ya tienes cargado y añade lo de YouTube Music.
- **Historia:** el río lleva el color y las carátulas de lo que escuchaste cada día; señala un día para ver sus canciones.

**Cambia respecto a la 1.0:** con la cápsula, elegir una canción ya no abre «Sonando»; se abre pulsando la cápsula. Tus opciones guardadas no se tocan.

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
