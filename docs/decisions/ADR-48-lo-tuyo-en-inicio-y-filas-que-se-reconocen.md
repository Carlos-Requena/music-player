---
adr: ADR-48
titulo: Lo tuyo en Inicio va arriba, y sus filas se reconocen por su clase y no por su rótulo
estado: aceptada
fecha: 2026-12-26
areas: [vistas, catalogo, personalizacion]
---

# ADR-48 · Lo tuyo en Inicio va arriba, y sus filas se reconocen por su clase y no por su rótulo

- **Estado:** Aceptada. Amplía [ADR-44](ADR-44-los-ajustes-viajan-con-un-clic.md).
- **Registrada:** 2026-12-26
- **Ámbito:** [vistas](../areas/vistas.md), [catalogo](../areas/catalogo.md), [personalizacion](../areas/personalizacion.md)

## Decisión

- Hasta ocho accesos en fichas bajas sobre las recomendaciones (el propietario, 2026-12-26: «Inicio: A · Accesos arriba»).
- Una fila se reconoce por la página que abre su «Más» o por el número de clase que YouTube pone en el botón «Reproducir
  todo» (campo 19.8 de su `clickTrackingParams`); si no trae nada o ha cambiado, por su rótulo.
- Las filas nuevas se quedan donde las pone YouTube: detrás de la que llevaban delante.
- Las dos cosas son opciones (`inicioAccesos`, `inicioFilas`) y viajan en la copia de los ajustes. Al traer una copia que
  no las lleva o no se entiende, se quedan las de este equipo.

## Motivo

El `shelfId` de cada fila es distinto en cada petición y el rótulo cambia cuando YouTube quiere. La clase es la misma en
español, inglés y japonés.

## Alternativas descartadas

- **Una fila más del Muro o un protagonista propio:** propuestas B y C, no elegidas.
- **Solo por el rótulo:** al cambiarlo YouTube, volvería lo que se ocultó.

## Consecuencias

- El número de clase no está documentado: si un día no es estable, queda el rótulo.
