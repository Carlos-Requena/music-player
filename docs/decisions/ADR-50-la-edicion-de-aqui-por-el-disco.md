---
adr: ADR-50
titulo: Una canción guardada en la edición de otro país suena por la de aquí, emparejadas por su disco
estado: aceptada
fecha: 2026-12-26
areas: [resolucion, reproduccion, catalogo]
---

# ADR-50 · Una canción guardada en la edición de otro país suena por la de aquí, emparejadas por su disco

- **Estado:** Aceptada.
- **Registrada:** 2026-12-26
- **Ámbito:** [resolucion](../areas/resolucion.md), [reproduccion](../areas/reproduccion.md), [catalogo](../areas/catalogo.md)

## Contexto

«en mi playlist la guarde en japones, por lo que busca la de titulo en japones pero si busco solo hay en ingles» (el propietario).
Muchos discos de videojuegos y anime están dos veces en YouTube Music, uno para Japón y otro para el resto: las mismas grabaciones,
con otro `videoId`, otro título y otro disco. La que no es de tu país no suena por ninguna vía.

## Decisión

- **Se empareja por el disco, no por el título** (`ediciones.rs`): YouTube enseña la ficha y el disco de lo que no deja escuchar. El
  de aquí es el del mismo artista con tantas canciones y las mismas duraciones en los mismos puestos; la canción, la de su puesto.
- Un disco emparejado sirve para todas sus canciones y se recuerda en `<caché>/musicplayer/ediciones.json`.
- Sin lista que comparar (un single, un recopilatorio), la búsqueda por título, artista y duración (`same_song`).
- **La cola pasa a la edición de aquí con el título que se guardó** (`Track::pasa_a`) y recuerda la elegida (`edicionDe`). La playlist de
  la cuenta no se toca.
- Todo se pide **sin la cuenta**: es lo que se puede escuchar desde aquí.

## Motivo

La duración y el orden de un disco no se traducen. Adivinar que «スネージナヤのレクイエム» es «Rekviem of Snezhnaya» por el parecido
puede acabar en otra canción del mismo disco.

## Alternativas descartadas

- **Pedir las canciones «desde Japón»** (`gl=JP`): YouTube mira la dirección desde la que te conectas y contesta lo mismo.
- **Salir a internet por otro país:** otro servicio, más espera en cada canción y saltarse el bloqueo en vez de usar lo que aquí sí está.
- **Cambiar las canciones en la playlist del propietario:** perdería los títulos que eligió, y al viajar dejarían de valer.

## Consecuencias

- La primera canción de cada disco cuesta unas peticiones más (1,7–3 s); las precargas lo adelantan.
- Si la edición de aquí se retira, o estás en el país de la otra, la pareja se olvida y vuelve la elegida.
