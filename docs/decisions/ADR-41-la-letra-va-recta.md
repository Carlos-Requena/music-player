---
adr: ADR-41
titulo: La letra va recta y se funde en los bordes
estado: aceptada
fecha: 2026-12-24
areas: [letra, ventana]
---

# ADR-41 · La letra va recta y se funde en los bordes

- **Estado:** Aceptada. Amplía [ADR-33](ADR-33-interfaz-vuelo.md), que la ponía «en profundidad».
- **Registrada:** 2026-12-24
- **Ámbito:** [letra](../areas/letra.md), [ventana](../areas/ventana.md)

## Decisión

- La letra de «Sonando» no se inclina, ni quieta ni con el ratón. La opción `inclinacion` no la toca.
- Cada línea se funde entera antes de llegar a un borde, y tras la última no hay adornos.

## Alternativas descartadas

- **Una máscara de degradado** sobre toda la letra: es una capa que se copia en cada paso del barrido y deja el
  texto menos nítido.

## Motivo

«La letra se siente rara al estar inclinada», y el final era «nefasto» (el propietario).

## Consecuencias

- Una línea de dos renglones aparece y se va de una pieza.
