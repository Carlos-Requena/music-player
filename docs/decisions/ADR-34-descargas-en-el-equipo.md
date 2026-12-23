---
adr: ADR-34
titulo: Descargas en la carpeta de datos, que el resolutor da antes que la red
estado: aceptada
fecha: 2026-12-23
areas: [descargas, resolucion, reproduccion, catalogo]
---

# ADR-34 · Descargas en la carpeta de datos, que el resolutor da antes que la red

- **Estado:** Aceptada.
- **Registrada:** 2026-12-23
- **Ámbito:** [descargas](../areas/descargas.md), [resolucion](../areas/resolucion.md),
  [reproduccion](../areas/reproduccion.md), [catalogo](../areas/catalogo.md)

## Decisión

El propietario pidió poder descargar canciones «para tenerlas en caso de que las retiren o funcionar sin
conexión», con un efecto propio.

- **Archivos sueltos en `<datos>/musicplayer/descargas/`**: el audio original, la carátula y la letra, con
  el `videoId` por nombre, y un `indice.json`. Son datos del propietario, no caché: nada los borra solo.
- **`resolver::cached` da la ruta local antes que cualquier URL.** El reproductor, la cola y la precarga
  no cambian, y una canción guardada suena igual desde cualquier sitio.
- **Descarga propia por HTTP a trozos**, con la URL que ya obtiene el resolutor, de una en una.

## Alternativas descartadas

- **Descargar con `yt-dlp` y `ffmpeg`:** más lento (2–4 s de arranque por canción), sin progreso fino y
  con un proceso de Python en marcha durante toda una playlist.
- **Guardar en `<caché>`:** el sistema puede vaciarla, y lo descargado puede no volver a estar en YouTube.
- **Recodificar a MP3 y etiquetar:** pierde calidad y necesita `ffmpeg`. Queda abierta como exportación.
- **Meter el audio en SQLite:** los archivos sueltos se pueden copiar y abrir con otro reproductor.

## Motivo

Poner el archivo local donde ya se busca la URL resuelve a la vez las tres peticiones: sonar sin red,
sonar aunque se retire y sonar al instante, sin un segundo camino de reproducción que mantener.

## Consecuencias

- Ocupan unos 4 MB por canción; no hay límite automático. La sección dice cuánto llevan.
- Cambiar la calidad en Opciones no cambia lo ya descargado.
- La letra guardada es la del día de la descarga: no se vuelve a buscar.
