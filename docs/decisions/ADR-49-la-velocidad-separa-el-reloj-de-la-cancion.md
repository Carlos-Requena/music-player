---
adr: ADR-49
titulo: La velocidad y el tono son de la sesión, y separan los segundos de reloj de los de canción
estado: aceptada
fecha: 2026-12-26
areas: [reproduccion, letra, plugins]
---

# ADR-49 · La velocidad y el tono son de la sesión, y separan los segundos de reloj de los de canción

- **Estado:** Aceptada.
- **Registrada:** 2026-12-26
- **Ámbito:** [reproduccion](../areas/reproduccion.md), [letra](../areas/letra.md), [plugins](../areas/plugins.md)

## Decisión

- La velocidad es la propiedad `speed` de mpv, que conserva el tono; el tono, el filtro `rubberband` de mpv. Con lo normal no hay
  ni filtro ni opción: la cadena es la de siempre, letra por letra (una prueba lo compara).
- El filtro del tono va **el último**: `rubberband` también se queda con la velocidad y mpv pierde el tiempo si detrás hay un `lavfi`.
  Las bandas del ecualizador se corren al revés, para que la corrección de unos auriculares caiga donde toca.
- Las posiciones, el análisis y un `Cruce` son **segundos de canción**. Los plazos (`EMPALME`, `ASENTADA`…) y lo que se mueve en
  pantalla, **segundos de reloj**: se comparan con `quedan`/`hasta` o pasan por `ritmo`.
- **Lo escuchado se cuenta en segundos de canción:** oírla entera a 2× es oírla entera. Historia, Last.fm, ListenBrainz y YouTube no
  notan nada.
- No se guardan ni son una opción: al abrir la app, normal.

## Motivo

Casi todo lo que depende del tiempo suponía que un segundo de canción es uno de reloj. Decir de cada plazo cuál es evita que el
próximo se equivoque.

## Alternativas descartadas

- **El `rubberband` de `lavfi`:** el ffmpeg de Homebrew no lo trae.
- **Guardarlos como opción:** abrir la app a 1,5× sin acordarse parece un fallo.

## Consecuencias

- Un plazo nuevo en `player.rs` tiene que decir de qué segundos habla.
- Un mpv sin `rubberband` no abriría ninguna canción con el tono cambiado: se mira antes (`tone_supported`) y se avisa.
