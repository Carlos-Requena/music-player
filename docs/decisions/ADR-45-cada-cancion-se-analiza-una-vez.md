---
adr: ADR-45
titulo: Cada canción se analiza una vez, y la siguiente se baja entera antes de que le toque
estado: aceptada
fecha: 2026-12-26
areas: [reproduccion, descargas]
---

# ADR-45 · Cada canción se analiza una vez, y la siguiente se baja entera antes de que le toque

- **Estado:** Aceptada. Amplía [ADR-43](ADR-43-lo-que-oyes-se-guarda-solo.md).
- **Registrada:** 2026-12-26
- **Ámbito:** [reproduccion](../areas/reproduccion.md), [descargas](../areas/descargas.md)

## Decisión

- De cada canción se guarda para siempre, en `<caché>/musicplayer/analisis.sqlite`, su forma, dónde empieza y acaba el
  sonido y el detalle de su entrada y su final: unos 500 bytes. Ni compás ni tono: nadie los usa.
- Lo mide un proceso aparte con prioridad baja (ffmpeg o, si no está, mpv), de una en una y nunca en los 3 s siguientes
  a cargar una pista; si empieza otra, se deja y se repite.
- **Solo se analiza lo que está en el equipo.** Para que esté, se baja entera **la que suena**, a los 10 s, y **la
  siguiente**, a mitad de la actual y si lleva 6 s siendo ella. Suena ya desde el archivo: una sola bajada. Ninguna más
  por adelantado, y lo que no se oye de verdad se borra.
- Con «Guardar lo que vas oyendo» en «No», o en incógnito, no se baja nada: solo se analiza lo descargado. En
  incógnito, además, el análisis no se escribe.

## Alternativas descartadas

- **Analizar lo que va sonando:** no se sabe el final hasta que llega, que es cuando hace falta.
- **Con «No», bajarla a un temporal:** quien pide no guardar no espera archivos suyos en el disco.

## Motivo

El propietario eligió «la pieza que abre varias puertas»: la silueta entera y el fundido que escucha cada final.

## Consecuencias

- La primera canción que se pone en frío se baja dos veces (suena por la red mientras tanto); las siguientes, una.
- Si se salta la siguiente con la actual pasada la mitad, sus ~4 MB se han bajado para nada.
