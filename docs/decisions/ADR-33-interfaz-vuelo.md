---
adr: ADR-33
titulo: Interfaz «Vuelo», una cápsula que cambia de forma y todo responde al ratón
estado: ampliada por ADR-37
fecha: 2026-12-23
areas: [ventana, reproduccion, vistas, detalle, historia, letra, interfaz-comun, personalizacion, mascotas]
---

# ADR-33 · Interfaz «Vuelo», una cápsula que cambia de forma y todo responde al ratón

- **Estado:** Ampliada por [ADR-37](ADR-37-la-capsula-no-se-mueve.md). Amplía [ADR-23](ADR-23-sistema-de-diseno-medidas-y-piezas-comunes.md) y
  cambia dos reglas de [ADR-26](ADR-26-movimiento-interaccion-y-microinteracciones.md): admite muelles
  (`SpringAnimation`) y movimiento de los vecinos de lo que se señala o se pulsa.
- **Registrada:** 2026-12-23
- **Ámbito:** interfaz de escritorio (macOS, Windows y Linux). La de la TV no cambia.

## Decisión

El propietario pidió rehacer la interfaz para que se sienta viva «sin perder la esencia» y eligió,
tras cinco vueltas de prototipos:

- **Reproductor en una cápsula** centrada abajo, que se abre al acercar el ratón. Dos formas de ver
  el progreso, a elegir (opción `reproductor`): **Horizonte** (por defecto), una línea de luz en el
  borde de la ventana, y **Líquida**, que llena la cápsula y en «Sonando» no se agranda. La barra de
  siempre queda como tercera opción (`barra`).
- **«Vida» es responder al ratón, no moverse solo.** Lo señalado se levanta, se inclina hacia el
  ratón y aparta a sus vecinas; quieto el ratón, todo está quieto. Nada va al compás de la música.
- **Vista doblada, muy suave** (opción `inclinacion`: Muy suave, Suave, Marcada o No). Las listas de
  un álbum o una playlist no se doblan: solo responde la fila señalada.
- **La carátula viaja**: de la rejilla a la cápsula, de la cápsula a «Sonando», de la Mesa al álbum,
  y vuelve. Al cambiar de canción se da la vuelta.
- **Por pantalla:** Inicio con protagonista (`inicioProtagonista`), Explorar en mosaico que llena la
  ventana, Mesa de luz viva, canciones del detalle en lista de dos columnas (`cancionesDetalle`),
  búsqueda en paleta, letra en profundidad sin recuadro y Río con las carátulas en las crestas y un
  abanico con las del día señalado. El color de cada tramo es el de su carátula, fundido con sus
  vecinos, y un día sin música deja un hilo en vez de cortar el río.
- **Elegir una canción ya no abre «Sonando»** con la cápsula: suena, la carátula vuela a ella y la
  pantalla no cambia. «Sonando» se abre pulsando la cápsula.
- **La TV (webOS) conserva su diseño** (ADR-32, en la rama `feature/webos`): calca la barra y
  las vistas anteriores, porque esto costaría más en su procesador.

## Alternativas descartadas

- **Marea** (todo flota y se mece): «muy cargante». De ella quedan la onda del rebote y la Líquida.
- **Faro**, y los diseños libres **Revista** y **Habitación**.
- **Movimiento automático** en listas e Historia (Corriente, Latido, Paseo) y **carátula giratoria**.
- **Cápsula de vidrio con desenfoque**: lo que se mueve detrás obliga a rehacerlo en cada fotograma
  (de 195 a 320 MB en las medidas de [personalizacion](../areas/personalizacion.md#medidas)). Es un
  color casi opaco con sombra.

- **Otras paletas del río:** B «Acuarela» (mezcla de las carátulas del día), C «Un solo tinte» y D
  «Plata» (gris hasta señalar un día).

## Motivo

La interfaz anterior cambiaba de estado sin decir de dónde venía cada cosa. La cápsula deja la
pantalla a las carátulas y reúne en un sitio lo que suena, la cola y los avisos; la carátula que
viaja une las pantallas. Responder solo al ratón mantiene la primera prioridad: en reposo no se
pinta nada.

## Consecuencias

- Claves de opción nuevas en vez de reutilizar `barra` o `fichasPlaylist`: quien ya las tenía
  guardadas ve el diseño nuevo sin que se toquen sus preferencias, y las recupera al elegir «Barra» o
  «Fichas».
- Cada muelle lleva `epsilon` y se omite con `Theme.reducedMotion`; ninguna pieza deja un reloj en
  marcha en reposo. Las medidas están en [ventana](../areas/ventana.md#medidas).
- `Theme.plane` da la perspectiva de todo lo doblado; los clics y el «hover» de Qt siguen la matriz.
