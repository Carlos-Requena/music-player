# Historial de verificación · Etiquetas y listas que se hacen solas

Cómo se verificó esta área, fecha a fecha. Es un registro: las cifras y lo que «no se verificó»
son de cuando se escribieron. El estado actual está en su [ficha](../../areas/mias.md#estado-actual).

Lo nuevo va arriba: añade una sección `## AAAA-MM-DD · qué se verificó` encima de las anteriores.

## 2026-12-26 · archivos que no se pueden leer (rama `feature/letra-viva`)

- Un archivo con bytes que no son texto se aparta; con la carpeta de solo lectura ni se aparta ni se pisa (pruebas de Rust).
- El aviso de borrar una etiqueta se quita al borrarla y al pulsar en otro sitio de la hoja.

## 2026-12-26 · etiquetas y listas con reglas (rama `feature/letra-viva`)

- **Etiquetas**, en una playlist propia de un servidor de pruebas: poner dos nuevas a una canción, una a dos marcadas,
  renombrar con el teclado y filtrar («2 de 14»). El archivo, revisado.
- **Listas**, con la historia de demostración y `videoId` inventados: crear desde un ejemplo, cambiar, abrir (24 canciones),
  reproducir, una vacía, la confirmación de borrar y «Guardar como playlist» hasta su hoja. Con el teclado: nombre, añadir una regla,
  escribir el número y quitarla.
- **La frase** con cinco reglas y con las doce, en español, inglés y japonés; con 960×600 y 1120×720.
- **Copia entre dos equipos** por una carpeta: `Gimnasio` (1) y `gimnasio` (1) quedan en una con 2; una lista con el mismo
  `id` y distinta entra aparte; «Deshacer lo traído» lo deja como estaba.
- **Medida:** cinco reglas sobre 87 844 escuchas, 78 ms.
- **No se verificó:** con la historia real, crear la playlist fija en una cuenta, Windows ni Linux.
