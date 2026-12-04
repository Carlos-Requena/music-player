## Reproductor de música v1.0.0

Primera versión estable para **macOS**, **Windows** y **Linux (CachyOS / Arch)**:

- **Vistas de colecciones y detalle:** **Mesa de luz** como vista por defecto para Álbumes y Playlists (con Baldas y Lomos en Opciones), estilo compacto **Píldoras** para canciones de álbumes y playlists, y **Escenario focal** opcional en álbumes.
- **Opciones simplificadas:** seis categorías con buscador instantáneo, bloques plegables Esencial / Avanzado y sección **Acerca de** con diagnóstico copiable y comprobación manual de actualizaciones.
- **Skins oscuras y claras:** cinco skins integradas (**Vidrio**, **Medianoche**, **Grafito**, **Neón** y la nueva skin clara **Papel**), además de soporte completo para skins claras personalizadas.
- **Idiomas y letra:** interfaz en **Español**, **English** y **日本語** con cambio en caliente; traducción y romaji de letra desde NetEase y Kugou (mostrados cuando la app está en español).
- **Paridad y fiabilidad:** carátula animada de Apple Music arreglada en Windows (`ffmpeg` incluido en el instalador y portable), «Me gusta» y «Guardar álbum» desde el menú contextual, Explorar funcional también sin cuenta de ListenBrainz, recuperación automática de `mpv` y guardado limpio de Historia al salir.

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
