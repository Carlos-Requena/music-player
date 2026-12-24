# Historial de verificación · Descargas

Cómo se verificó esta área, fecha a fecha. Es un registro: las cifras y lo que «no se verificó»
son de cuando se escribieron. El estado actual está en su [ficha](../../areas/descargas.md#estado-actual).

Lo nuevo va arriba: añade una sección `## AAAA-MM-DD · qué se verificó` encima de las anteriores.

## 2026-12-24 · franja de filtro y orden, y sonoridad guardada

- **Cómo:** índice falso con tres canciones en el `HOME` de pruebas y `orden:descargas = duracion`.
- **No verificado:** una descarga nueva guardando su sonoridad de principio a fin.

## 2026-12-23 · Primera versión (ADR-34)

- **Cambio:** `src/descargas.rs`, sección Descargas, entradas en el menú y en el detalle, efecto con tres
  estilos y `resolver::cached` que da primero el archivo local.
- **Cómo:** `cargo build --release` sin avisos, `cargo test` (112/112), `docs.py check`, `--probe descarga`
  y capturas en `HOME` aislado, sin sesión. Sin red simulada con `HTTPS_PROXY` a un puerto cerrado:
  «Palillos y Panderos» suena con carátula y letra (`sonando true`, sin `error`).
- **Sin verificar:** con sesión; playlists largas; cortar la red a mitad; Linux y Windows.
