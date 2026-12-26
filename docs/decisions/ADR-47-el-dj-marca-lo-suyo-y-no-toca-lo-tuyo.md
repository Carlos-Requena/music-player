---
adr: ADR-47
titulo: El DJ invitado marca lo suyo en la cola y no toca lo tuyo
estado: aceptada
fecha: 2026-12-26
areas: [reproduccion, mascotas, historia]
---

# ADR-47 · El DJ invitado marca lo suyo en la cola y no toca lo tuyo

- **Estado:** Aceptada.
- **Registrada:** 2026-12-26
- **Ámbito:** [reproduccion](../areas/reproduccion.md), [mascotas](../areas/mascotas.md), [historia](../areas/historia.md)

## Decisión

- Sus canciones van en la misma cola, con una marca (`ytm::Track::invitada`) que dice por qué están. No hay una segunda
  cola: arrastrar, quitar, guardar y reabrir valen igual para todas.
- Dónde va cada una lo decide una función pura (`dj::huecos`) mirando solo la cola, lo oído y lo vetado: el resultado es
  el mismo al avanzar, al reabrir la app y tras deshacer.
- **Manda el propietario:** la que quita no se repone (queda vetado ese hueco), la que mueve se queda donde la deja y al
  barajar solo se mezclan las suyas.
- **Cerca del final no se toca la cola:** el empalme, el fundido y la precarga ya cuentan con la siguiente.
- **Al pulsarlo se nota:** la primera entra ya, detrás de la que suena (o de la siguiente, si está preparada), y se dice cuál es o por qué no
  hay ninguna. En silencio parecía roto.
- **Lo cuenta la mascota** (el propietario, 2026-12-26: «DJ: A · Asoma y lo cuenta»); sin mascota, la tarjeta de «A
  continuación». Los motivos son verdad: salen de la radio de esa canción o de la historia.
- En la historia se apunta con contexto `dj` y la canción que lo trajo.

## Motivo

La cola tiene ya mucho encima (parecidas, radio sin fin, restos por llegar, fundido, sesión recuperada). Una cola aparte
obligaría a repetir cada caso; con una marca por canción y una función que solo mira la cola, cada caso es una prueba.

## Alternativas descartadas

- **Decidir la invitada al acabar cada canción:** no se ve venir y rompe el empalme.
- **Solo una marca, o solo la tarjeta:** propuestas B y C, no elegidas.

## Consecuencias

- Una función nueva que cambie la cola tiene que acabar en `repasa_dj` (lo hace `extend_radio`).
