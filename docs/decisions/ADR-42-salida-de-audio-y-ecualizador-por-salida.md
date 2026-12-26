---
adr: ADR-42
titulo: La salida de audio se elige en la app y puede tener su ecualizador
estado: aceptada
fecha: 2026-12-26
areas: [reproduccion]
---

# ADR-42 · La salida de audio se elige en la app y puede tener su ecualizador

- **Estado:** Aceptada.
- **Registrada:** 2026-12-26
- **Ámbito:** [reproduccion](../areas/reproduccion.md)

## Decisión

- La lista de salidas es la de mpv (`audio-device-list`), de un solo motor de audio. `src/salidas.rs` guarda la
  elegida y calcula la **efectiva**: la elegida si está y se deja abrir; si no, la del sistema. Todos los motores
  arrancan con ella y `Player.aplicaSalida` la cambia en todos.
- mpv va con `--audio-fallback-to-null=yes`: perder la salida no acaba la canción.
- El ecualizador de siempre es el **general**. Una salida puede tener el suyo, con las mismas claves dentro de
  `ecualizadorSalida:<id de mpv>`; al dejar de usarlo se conserva.
- Las correcciones de auriculares se piden a AutoEq (licencia MIT) cuando se busca un modelo. No van dentro de la
  app.

## Alternativas descartadas

- **Preguntar al sistema qué aparato es el suyo ahora** (CoreAudio, WASAPI, PipeWire) para darle su ecualizador: código
  nativo por plataforma. Con «La del sistema» hay un ecualizador para ella, sea cual sea el aparato.
- **Llevar el índice de AutoEq dentro:** 850 KB para quien no lo usa, y envejece.

## Motivo

El propietario pidió «elegir por dónde suena» y «corrección para tus auriculares», y una corrección solo vale para
los auriculares, no para los altavoces.

## Consecuencias

- Sin ninguna salida, la canción avanza en silencio en vez de dar un error; al aparecer una, suena por ella.
