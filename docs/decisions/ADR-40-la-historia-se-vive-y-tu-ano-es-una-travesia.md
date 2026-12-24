---
adr: ADR-40
titulo: La Historia es un sitio al que volver y «Tu año», una travesía por el río
estado: aceptada
fecha: 2026-12-24
areas: [historia]
---

# ADR-40 · La Historia es un sitio al que volver y «Tu año», una travesía por el río

- **Estado:** Aceptada. Amplía [ADR-27](ADR-27-historia-local-con-diario-y-sqlite.md).
- **Registrada:** 2026-12-24
- **Ámbito:** [historia](../areas/historia.md)

## Decisión

- **«Tu año» es la Travesía** (elegida por el propietario entre tres): una cámara recorre el Río del año, para en
  lo que importó, por orden de fecha, y al final se aleja para verlo entero. Es un espectáculo a pantalla
  completa: aquí el movimiento es automático, la excepción a «vida es responder al ratón»
  ([ADR-33](ADR-33-interfaz-vuelo.md)).
- **Cada parada suena con su canción**, si no sonaba ya nada. Son muestras: no se guardan en la historia.
- **La Historia abre en «Hoy»**, y se le suman la historia con cada canción y cada artista, la carrera del
  año, los sellos, las mezclas y comparar dos periodos.
- **Todo lo que tiene nombre se pulsa y suena**, con un clic y sin pasar por la cola.
- **Son consultas sobre el índice**: nada nuevo que guardar ni que sincronizar.

## Alternativas descartadas

- **A · Gira** (un disco que se transforma) y **B · Cartel** (color plano y letra enorme; la recomendada, por barata).
- **Resumen semanal** y **notas en un día**: el propietario no los marcó.

## Motivo

«El wrap o presentacion final es fea y sin vida ni movimiento ni sabor» y «añadir mucho mas para hacerlo una
experiencia rica» (el propietario).

## Consecuencias

- Mientras está abierta, la Travesía gasta CPU y ~100 MB más, como cualquier animación continua de la app
  ([medidas](../areas/historia.md#medidas)); al cerrarla se devuelven.
- YouTube Music sí ve sonar esas muestras (y, si están conectados, los plugins).
