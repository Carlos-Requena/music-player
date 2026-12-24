---
adr: ADR-36
titulo: Un yt-dlp propio que la app actualiza desde GitHub
estado: aceptada
fecha: 2026-12-24
areas: [resolucion, personalizacion]
---

# ADR-36 · Un yt-dlp propio que la app actualiza desde GitHub

- **Estado:** Aceptada.
- **Registrada:** 2026-12-24
- **Ámbito:** [resolucion](../areas/resolucion.md), [personalizacion](../areas/personalizacion.md)

## Decisión

El botón «Actualizar» de Opciones › Reproducción baja el yt-dlp oficial a
`<datos>/musicplayer/ytdlp/<versión>/` y la app lo usa por delante del instalado **mientras no sea más
viejo que él**. No toca el del sistema ni el que trae la app.

- Con un Python que ya corra yt-dlp (Homebrew, la app de macOS, el embebido de Windows) se baja el
  paquete de 3 MB, que sirve también al residente; sin él, el ejecutable autónomo (~40 MB).
- Se comprueba la suma SHA-256 publicada y se ejecuta `--version` **antes** de ponerlo; si algo falla, se
  queda el que había.
- Solo al pulsar el botón: la app no comprueba ni baja nada por su cuenta.

## Alternativas descartadas

- **`yt-dlp -U`:** no funciona con Homebrew, pacman ni pip, y en la app de macOS rompería su firma.
- **Lanzar `brew upgrade` o `pacman`:** distinto en cada sistema, y `pacman` pide contraseña.
- **Avisar y enlazar a las instrucciones:** es justo el paso que el propietario quería ahorrarse.

## Motivo

YouTube cambia a menudo y un yt-dlp viejo es la causa habitual de que dejen de sonar las canciones que
necesitan la sesión. El paquete oficial trae `yt_dlp_ejs`, así que no falta nada para resolver sus retos.

## Consecuencias

- `audio::search_path` depende de `ytdlp::activa`, que se llama a veces desde el hilo de Qt: no puede
  lanzar procesos. La versión del instalado se averigua aparte y se guarda con su ruta y su fecha.
- mpv recibe la ruta al arrancar: su gancho usa el nuevo desde el siguiente arranque del motor.
