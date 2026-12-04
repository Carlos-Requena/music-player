---
adr: ADR-29
titulo: Los decorados son ilustraciones en carpeta, aparte de skins y mascotas, recortadas por luz con un sombreador propio
estado: aceptada
fecha: 2026-12-04
areas: [personalizacion, ventana, letra, reproduccion]
---

# ADR-29 · Los decorados son ilustraciones en carpeta, aparte de skins y mascotas, recortadas por luz con un sombreador propio

- **Estado:** Aceptada.
- **Registrada:** 2026-12-04
- **Ámbito:** [personalizacion](../areas/personalizacion.md), [ventana](../areas/ventana.md),
  [letra](../areas/letra.md), [reproduccion](../areas/reproduccion.md)

## Decisión

Un **decorado** es una carpeta del usuario, `<config>/musicplayer/decorados/<id>/`, con un
`decorado.json` (`nombre`, `imagen`; opcionales `mezcla`, `umbral`, `alto`, `autor`, `prisma`) y su
imagen. Se elige en Opciones › Apariencia («Ninguno» por defecto) y se guarda en la clave
`decorado` de `settings.json`. Es **escenario**: una sola pieza, `qml/Decorado.qml`, quieta, sin
clics, que solo existe mientras se quiere ver (un `Loader` que se desactiva al terminar el fundido
de salida y una `Image` sin caché). La opción `decoradoSitios` dice dónde: Reposo (vacíos,
arranque, «Sonando» sin música, letra vacía), Reposo y Opciones (por defecto) o Siempre (además,
tenue detrás del contenido).

**Ampliación por zonas (2026-12-04, elegida por el propietario entre las propuestas v1 y v2):** cada
sitio pertenece a una **zona** (`Theme.decorZones`: arranque, busqueda, sonando, tranquila,
inspeccionar, estanterias, detalle, muro, panel, mini, historia, opciones, guardar, fondo).
`decoradoSitios` pasa a ser un perfil (Discreto, Equilibrado —por defecto—, En toda la app,
Personalizado; los valores antiguos se leen como Discreto, Equilibrado y En toda la app) y cada
zona se puede cambiar aparte con `decoradoZona:<zona>`: vacío = el principal, `ninguno` = sin
imagen, o el id de otro decorado de la carpeta. Toda la resolución vive en `Theme.qml`
(`decorZoneMap`, `decoradoFor`, `decoradoActivoEn`, `decoradoOpacidad`, `decorScale`), y cada
sitio solo declara `Decorado { zona: "…"; recorte: "llama"; base: 0.35; wanted: … }`. El
`decorado.json` gana `recortes` (fracciones de la imagen) e `imagenes` por zona. Presencia, tamaño,
lado sin mascota, modo nocturno y escucha tranquila son opciones aparte. Los micro-acentos
prismáticos dependen solo de `prisma`, nunca de la zona.

En la mezcla «luz» (por defecto), `shaders/arte.frag` vuelve transparente el negro de la imagen por
su luminosidad (`smoothstep` desde `umbral`) y funde los bordes; con «normal» respeta el alfa de un
PNG. El mismo sombreador recorta un trozo (`recorte`), funde solo el borde de arriba
(`fundidoArriba`, la figura que asoma) y desatura (`saturacion`, sin red).

Los **detalles prismáticos** (opción `prisma`: No, Con decorado —por defecto—, Siempre) pintan la
barra de progreso y «Me gusta» con un degradado quieto de los colores `prisma` del decorado (o de
la skin, o los de serie en `Theme`).

## Alternativas descartadas

- **La ilustración como fondo de una skin de carpeta** (ya posible con `fondo`): ata el arte a una
  paleta, lo pone siempre detrás del contenido y no sabe fundir el negro.
- **Solo el motivo de la llama, sin la ilustración**: el propietario quiere ver el personaje.
- **Meter la imagen en el binario o en el repositorio**: es arte de otra persona y pesa; vive en la
  carpeta del usuario, como las mascotas.
- **Recortar el negro con `MultiEffect` o una máscara**: más capas y memoria; el sombreador es una
  pasada sobre la textura.
- **Un interruptor por zona en vez de un selector de imagen por zona**: no deja quitar a Ralsei de
  un sitio sin quitarlo de los demás ni poner otro decorado en una zona concreta, que es lo que
  pidió el propietario.
- **Compartir una textura entre sitios (`cache: true`)**: ahorra al ver dos a la vez, pero la deja
  viva fuera de pantalla; cada sitio decodifica a su alto real y la suelta.

## Motivo

El propietario eligió (2026-12-04), entre cuatro propuestas, la «D · Decorados» con los detalles
prismáticos de la «C», desactivable desde Opciones y visible en el arranque y los vacíos. Medido
el 2026-12-04 (M4 Pro, release, 2880×1800, sección vacía): con el decorado a la vista, ~+9 MB de
memoria máxima residente y la misma CPU en reposo que sin él (0,88 s de usuario a los 7 s y a los
25 s: solo cuesta la carga); con «Ninguno», nada.

## Consecuencias

- Un sitio nuevo para el decorado pone `Decorado { zona: …; wanted: … }` con su condición (y su
  zona en `Theme.decorZones` si es nueva); nunca encima de texto o controles, del lado contrario a la
  mascota, y sin agrandar la imagen por encima de su tamaño real. La zona «fondo» cede cuando otro
  sitio ya enseña la figura en el mismo sitio.
- Medido con la ampliación (M4 Pro, release, 2880×1800): búsqueda vacía +6 MB de máximo residente
  y la misma CPU en reposo; «Sonando» con el margen libre +10 MB.
- Los colores del prisma salen siempre de `Theme.prismColors`/`prismGradient`.
- El decorado no anima mientras se ve: cualquier movimiento continuo bajo un vidrio obligaría a
  redesenfocar cada fotograma.
