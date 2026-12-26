---
adr: ADR-46
titulo: Etiquetas y listas con reglas son datos del propietario, en local, y viajan sumándose
estado: aceptada
fecha: 2026-12-26
areas: [mias, historia, personalizacion]
---

# ADR-46 · Etiquetas y listas con reglas son datos del propietario, en local, y viajan sumándose

- **Estado:** Aceptada. Amplía [ADR-44](ADR-44-los-ajustes-viajan-con-un-clic.md).
- **Registrada:** 2026-12-26
- **Ámbito:** [mias](../areas/mias.md), [historia](../areas/historia.md), [personalizacion](../areas/personalizacion.md)

## Decisión

- Se guardan en `<config>/musicplayer/etiquetas.json` y `listas.json`, aparte de la historia y de los ajustes: ni borrar
  escuchas ni reconstruir el índice los toca.
- Una etiqueta se pone a la **obra** (`clave_obra`), como cuenta la historia, y guarda lo justo para reproducirla.
- De una lista se guardan **las reglas, no las canciones**: se calculan al abrirla, sin red, en el hilo de la historia.
- Las reglas se escriben como **una frase** (el propietario, 2026-12-26: «Reglas: A · Una frase»).
- En la copia de los ajustes **se suman**: traer nunca quita ni sustituye, y deshacer quita solo lo que se sumó.

## Motivo

Son lo único que el propietario escribe a mano en la app: no se pueden recuperar de YouTube Music ni volver a calcular. Por
eso no van con lo que se rehace ni con lo que se sustituye.

## Alternativas descartadas

- **Fichas o formulario de condiciones** para las reglas: propuestas B y C, no elegidas.
- **Guardarlas en `historia.sqlite`:** es un índice que se borra y se rehace desde los diarios.
- **Sustituir al traer,** como las opciones: se perdería lo escrito en este equipo.

## Consecuencias

- Lo borrado en un equipo vuelve si se trae una copia de otro que aún lo tiene.
- Una regla nueva necesita su valor en `Regla`, su sitio en `Reglas.qml` y su frase en los tres idiomas.
