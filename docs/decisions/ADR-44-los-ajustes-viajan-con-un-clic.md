---
adr: ADR-44
titulo: Los ajustes viajan a otro equipo con un clic y sin nada privado
estado: aceptada
fecha: 2026-12-26
areas: [personalizacion, historia]
---

# ADR-44 · Los ajustes viajan a otro equipo con un clic y sin nada privado

- **Estado:** Aceptada. Matiza [ADR-27](ADR-27-historia-local-con-diario-y-sqlite.md) y
  [ADR-28](ADR-28-fusion-de-fuentes-de-escucha.md): en la carpeta compartida, además de los diarios, puede haber copias
  de ajustes.
- **Registrada:** 2026-12-26
- **Ámbito:** [personalizacion](../areas/personalizacion.md), [historia](../areas/historia.md)

## Decisión

- Una copia es un ZIP (`ajustes-<equipo>.zip`) con las opciones, la skin, la mascota y el decorado elegidos y sus
  carpetas. Se guarda y se trae **con un clic**, nunca sola, en la carpeta de `historiaCarpeta` o en un archivo.
- **Va solo lo que está en una lista** (`VIAJAN`, en `src/copia.rs`). La cuenta, `plugins.json`, la salida de audio, las
  carpetas y el tope de disco se quedan. Una opción nueva sin clasificar hace fallar una prueba.
- Lo que se trae se desempaqueta aparte y se comprueba entero antes de cambiar nada. Lo que había y es
  distinto se aparta en `<config>/musicplayer/antes-de-traer/<cuándo>/`, una carpeta por vez y sin caducar: puede ser el
  único original de una skin. «Deshacer» devuelve lo último; lo que no se pueda devolver sigue apartado, y lo traído que
  se haya editado no se borra.

## Alternativas descartadas

- **Sincronizar solo:** dos equipos con gustos distintos se pisarían, y un fallo se propagaría.
- **Copiar `settings.json` tal cual:** lleva rutas y aparatos de un equipo que en otro no existen.

## Motivo

El propietario usa la app en el Mac y en Windows y quiere «llevarte los ajustes a otro equipo».

## Consecuencias

- Traer sustituye una skin con el mismo nombre; las que solo están aquí no se tocan.
- Una opción que la copia no trae vuelve a su valor por defecto, para que se vea igual.
