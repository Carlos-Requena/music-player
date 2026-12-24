---
adr: ADR-37
titulo: En la cápsula nada de lo que se ve cambia de sitio
estado: aceptada
fecha: 2026-12-24
areas: [reproduccion, ventana]
---

# ADR-37 · En la cápsula nada de lo que se ve cambia de sitio

- **Estado:** Aceptada. Amplía [ADR-33](ADR-33-interfaz-vuelo.md): la cápsula deja de cambiar de ancho.
- **Registrada:** 2026-12-24
- **Ámbito:** [reproduccion](../areas/reproduccion.md), [ventana](../areas/ventana.md)

## Decisión

- **Ancho constante** (880 px, o lo que quepa) y **anterior, reproducir y siguiente clavados en el centro
  de la ventana**, igual en reposo, con el ratón encima, con la cola, con un aviso y en «Sonando».
- **Las herramientas están siempre en su lugar**, tenues en reposo; el ratón las aviva, no las trae. Lo que
  está puesto (silencio, temporizador, repetir) se ve vivo siempre.
- **Solo se crece hacia arriba** (la cola, el progreso de «Líquida»), con la fila de botones quieta.
- **Los avisos van en una pastilla encima**, no en lugar de los botones.
- **Pulsar entre dos mandos no hace nada**: fallar la pausa por poco no abre «Sonando».

## Alternativas descartadas

- **Abrirse a lo ancho al acercar el ratón** (la cápsula de ADR-33): el botón de pausa se iba de debajo del
  puntero justo al ir a pulsarlo.
- **Las cuatro maquetas que se le enseñaron** (dos alturas, esencial, barra fija y tres piezas): en casi
  todas los mandos seguían moviéndose al abrirse. El propietario lo señaló y el criterio salió de ahí.

## Motivo

«Si vas a parar […] al expandirse o moverse la barra ya no le das» (el propietario, 2026-12-24).

## Consecuencias

- Un botón nuevo ocupa un sitio fijo o va en el menú de clic derecho; nunca aparece desplazando a otros.
- En reposo la cápsula ocupa más ancho que antes (440 px); a cambio, no hay estado «cerrada».
