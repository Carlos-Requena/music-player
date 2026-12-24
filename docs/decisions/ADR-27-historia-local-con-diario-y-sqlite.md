---
adr: ADR-27
titulo: Historia local con diarios de solo añadir y un índice SQLite reconstruible
estado: ampliada por ADR-40
fecha: 2026-12-04
areas: [historia]
---

# ADR-27 · Historia local con diarios de solo añadir y un índice SQLite reconstruible

- **Estado:** Ampliada por [ADR-40](ADR-40-la-historia-se-vive-y-tu-ano-es-una-travesia.md).
- **Registrada:** 2026-12-04
- **Ámbito:** [historia](../areas/historia.md)

## Decisión

La historia de escuchas vive en `<datos>/musicplayer/historia/` (alternativa **S-A** de la
propuesta aprobada por el propietario):

- **Diarios de solo añadir**, uno por equipo y mes de escritura
  (`diario-<equipo>-AAAA-MM.jsonl`): cada línea es una escucha cruda (con un `uid` estable), un
  borrado o una nota. Nunca se reescriben. Son la fuente de verdad. Se escriben siempre primero en
  local y, si el propietario configura una carpeta compartida (`historiaCarpeta`, p. ej. Google
  Drive, iCloud, OneDrive o Syncthing), **solo** los archivos `diario-*.jsonl` se intercambian en
  esa carpeta (cada equipo escribe únicamente los suyos y lee los demás de forma incremental por
  desplazamiento en bytes y líneas completas terminadas en `\n`).
- **Índice SQLite derivado** (`historia.sqlite`, crate `rusqlite` con `bundled`) y `equipo.json`:
  permanecen **siempre** en local (`<datos>/musicplayer/historia/`), nunca en una carpeta
  compartida. Guarda escuchas fusionadas, obras, pistas, agregados por día, recopilaciones hechas,
  notas y cursores de sincronización (`sync_estado`, incluidos los desplazamientos
  `diario_offset:<nombre>`). `PRAGMA cache_size = -1024`, WAL, `synchronous = NORMAL`, sin `mmap`.
  Se puede borrar y rehacer desde los diarios locales y compartidos (`Almacen::reconstruir`); solo
  los cursores de sincronización en red viven únicamente en él.
- **Un solo hilo es dueño de la conexión**; la interfaz pide por un canal y recibe con
  `qt_thread().queue(...)`.

## Alternativas descartadas

- **S-B, solo SQLite**: una base SQLite no se puede sincronizar entre equipos con una carpeta
  compartida (Syncthing, iCloud) sin corromperla, y mezcla los datos crudos del propietario con
  los derivados.
- **S-C, sin dependencias (JSONL + resúmenes JSON)**: «tal día como hoy» de varios años, «la
  conoces desde…», los hitos o buscar exigirían recorrer todos los ficheros o mantener índices a
  mano.
- **Crate `zip`** para los Takeout: se lee con un lector propio y pequeño sobre `flate2`
  (que ya estaba), sin dependencias nuevas.

## Motivo

La app genera historia de calidad (segundos escuchados, saltos, contexto) y la regalaba a YouTube
y a los scrobblers sin quedarse con nada. El propietario quiere que lo suyo esté en su disco,
legible y exportable, y la prioridad es poca memoria y respuesta instantánea: SQLite solo carga
las páginas que consulta. Medido en release (2026-12-04, Mac): con 87 844 escuchas, la
recopilación de un mes en 68 ms, la línea de un mes en menos de 1 ms, reconstruir el índice en
2,8 s, y 27 MB de base en disco.

## Consecuencias

- `<datos>/musicplayer/historia/` es dato del propietario: las pruebas usan `HOME` temporal,
  `MUSICPLAYER_HISTORIA_DIR`, `--probe historia` o `--demo-historia` (carpetas temporales).
- Todo lo que entra en la historia pasa por el diario con un `uid` estable; si no, no sobrevive a
  una reconstrucción.
- `rusqlite` con `bundled` añade SQLite compilado con `cc` (más tiempo de compilación y ~1 MB de
  binario, también en Windows).
- Un cambio de esquema del índice no necesita migraciones: basta con reconstruirlo.
