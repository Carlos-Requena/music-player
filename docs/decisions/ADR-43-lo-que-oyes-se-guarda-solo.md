---
adr: ADR-43
titulo: Lo que oyes se guarda solo, en la caché y con tope
estado: aceptada
fecha: 2026-12-26
areas: [descargas, resolucion, reproduccion]
---

# ADR-43 · Lo que oyes se guarda solo, en la caché y con tope

- **Estado:** Aceptada. Amplía [ADR-34](ADR-34-descargas-en-el-equipo.md): hay dos clases de audio guardado.
- **Registrada:** 2026-12-26
- **Ámbito:** [descargas](../areas/descargas.md), [resolucion](../areas/resolucion.md),
  [reproduccion](../areas/reproduccion.md)

## Decisión

- **Descargas** son del propietario: van en los datos y nada las borra solas. **Lo que vas oyendo** es caché: va en
  `<caché>/musicplayer/oidas/`, con un tope (opción `guardarOido`, 2 GB), y se borra solo lo que lleva más sin
  sonar; cada escucha de más le da una semana, hasta diez.
- Se guarda al acabar una canción oída de verdad (la regla de Last.fm), nunca en incógnito ni una muestra, con **la
  URL que ya estaba resuelta**. Si no queda ninguna, no se pide otra.
- `resolver::cached` mira en las descargas, después aquí y después en la red. Si se pide Premium y lo guardado es
  normal, suena ello mientras llega la Premium ([ADR-39](ADR-39-suena-ya-y-premium-toma-el-relevo.md)), que al
  acabar lo sustituye.
- Descargar una canción guardada la muda a las descargas, sin bajarla.

## Alternativas descartadas

- **`dump-cache` de mpv**, que no vuelve a bajar nada: solo vale si mpv conserva la canción entera. Habría que
  subirle la memoria (hoy, 4 MB hacia atrás), un salto deja huecos, y al empalmar con la siguiente ya no está.
- **Guardar mientras suena:** compite con la reproducción.

## Motivo

Lo ya oído es la mayor parte de lo que se vuelve a oír: 500 canciones, unos 2 GB, son el 65 % de un año de escuchas
del propietario.

## Consecuencias

- Cada canción nueva se baja dos veces la primera vez (~4 MB más).
- La carátula local de una canción borrada deja de existir: la cola guardada vuelve a la de internet.
