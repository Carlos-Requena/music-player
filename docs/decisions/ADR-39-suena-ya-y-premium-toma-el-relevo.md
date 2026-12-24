---
adr: ADR-39
titulo: Con Premium, la canción suena ya y la calidad Premium toma el relevo
estado: aceptada
fecha: 2026-12-24
areas: [reproduccion, resolucion]
---

# ADR-39 · Con Premium, la canción suena ya y la calidad Premium toma el relevo

- **Estado:** Aceptada. Amplía [ADR-03](ADR-03-via-rapida-y-yt-dlp-de-respaldo.md).
- **Registrada:** 2026-12-24
- **Ámbito:** [reproduccion](../areas/reproduccion.md), [resolucion](../areas/resolucion.md)

## Decisión

- Con calidad Premium y la URL sin preparar, se piden **las dos vías a la vez**: suena la rápida (~0,25 s) y,
  cuando llega la de yt-dlp, **un segundo mpv** la abre en silencio, se pone a la par y toma el relevo en
  un cuarto de segundo. La canción no se corta ni salta.
- **El relevo no puede hacerse esperar** («lo ideal es que la premium suene en cuanto esté», el propietario):
  el segundo mpv se abre con el clic, no al llegar la Premium.
- **Se pone a la par esperando:** se abre en pausa 0,2 s por delante y se lanza cuando la que suena llega ahí.
  Con dos medidas iguales y 20 ms de desfase o menos, se cruzan los volúmenes: ~0,4 s desde que llega.
- **En pausa o al saltar** no hace falta relevo: ya hay un corte, y se sigue con la Premium.
- **Con menos de 45 s por sonar** no se releva.
- La siguiente de la cola y lo precargado ya están en Premium: ni relevo ni segundo motor.

## Alternativas descartadas

- **Esperar a Premium:** 2–3,5 s en cada clic sin precarga.
- **Cargar la Premium en el mismo mpv:** un hueco de 0,2–0,4 s a media canción.
- **Igualar las posiciones cambiando la velocidad:** más lento y se oye si el volumen ya no es 0.
- **Dejar yt-dlp siempre cargado:** ~120 MB por algo que solo se nota en el primer clic. La memoria manda.

## Motivo

«Quiero optimizar el tiempo que tarda en arrancar canciones» y «clic y que suene» (el propietario).

## Consecuencias

- El primer segundo largo de una canción pulsada en frío suena en calidad normal (~3 s, la primera tras abrir la app); el panel dice en cada
  momento lo que suena de verdad.
- Desde el clic hasta el relevo hay dos mpv.
- Con Premium, cada clic en frío hace una petición más a YouTube.
