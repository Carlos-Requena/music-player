---
adr: ADR-51
titulo: Opciones se abre en una portada, y cada opción es una línea que dice cómo está
estado: aceptada
fecha: 2026-12-26
areas: [personalizacion, interfaz-comun, ventana]
---

# ADR-51 · Opciones se abre en una portada, y cada opción es una línea que dice cómo está

- **Estado:** Aceptada. Sustituye el reparto «Esencial + Avanzado» y la hoja compacta.
- **Registrada:** 2026-12-26
- **Ámbito:** [personalizacion](../areas/personalizacion.md), [interfaz-comun](../areas/interfaz-comun.md), [ventana](../areas/ventana.md)

## Contexto

«ahora mismo es que da hasta cosa entrar de lo cargado que esta» (el propietario). La hoja enseñaba a la vez todos los valores y toda la
explicación de cada opción: 162 botones y unas 1.300 palabras. Y él usa la personalización: había cambiado 20 de 61, la mitad
escondidas en «Avanzado»; cuatro de ellas no hacían nada, porque dependen de otra.

## Decisión

- **Al entrar, una portada**: un buscador y ocho tarjetas (siete secciones y «Lo tuyo»), que dicen cómo está cada cosa.
- **Una línea por opción** (`LineaOpcion`): su nombre y su valor, en acento si no es el de fábrica. Al pulsarla se abre en su sitio con los
  valores, la explicación y «Volver a…»; una abierta cada vez. Lo de sí o no es un interruptor, sin abrir nada.
- **No hay opciones escondidas ni «Avanzado».** Lo que no hace nada ahora mismo no se enseña (`Ajustes.sale`).
- **Siete secciones por lo que se toca**, no por cómo está hecho: Sonido, Escuchar, Aspecto, Pantallas, Letra, La app y Cuenta.
- **Los ajustes de una pantalla, también en ella** (`AjustesAqui`): «Sonando», la letra, y Álbumes y Playlists.
- **Una sola lista** (`Ajustes.lista`) para la hoja, la búsqueda, la portada y las pantallas. Lo de dentro de cada línea se carga al
  abrirla.

## Motivo

El agobio no era por las opciones que hay, sino por verlas todas desplegadas a la vez. Una línea que dice su valor se lee de un
vistazo, y la portada contesta «¿cómo lo tengo?» sin enseñar ninguna.

## Alternativas descartadas

- **Quitar opciones:** las usa.
- **A · Una línea, con las secciones a la izquierda:** igual por dentro, pero se entra directamente a una lista.
- **C · Al lado, con un dibujo de lo que cambia:** la más llena, y un dibujo que mantener por opción. Con los ajustes en cada pantalla, lo
  que cambia se ve de verdad.

## Consecuencias

- Una opción nueva es una entrada en `Ajustes.lista`; si depende de otra, además un caso en `Ajustes.sale`.
- Un clic más para llegar a una opción desde la portada; el buscador y «Lo tuyo» lo ahorran.
