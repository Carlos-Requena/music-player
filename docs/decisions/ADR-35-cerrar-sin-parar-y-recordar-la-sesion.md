---
adr: ADR-35
titulo: Cerrar la ventana no para la música y la sesión se recuerda
estado: aceptada
fecha: 2026-12-24
areas: [ventana, reproduccion]
---

# ADR-35 · Cerrar la ventana no para la música y la sesión se recuerda

- **Estado:** Aceptada.
- **Registrada:** 2026-12-24
- **Ámbito:** [ventana](../areas/ventana.md), [reproduccion](../areas/reproduccion.md)

## Decisión

El propietario pidió seguir sonando al cerrar, con la app en la bandeja del sistema, y encontrar al
reabrir el volumen, la cola y la última posición.

- **Cerrar con música oculta la ventana**; el icono de la bandeja (la barra de menús en el Mac) existe
  **solo mientras está cerrada**. Cerrar sin música sale de la app. La opción `cerrar` permite salir
  siempre.
- **Sin bandeja en el escritorio, cerrar sale**: no habría cómo volver. En el Mac está además el Dock.
- **Una sola app abierta**: lanzarla otra vez enseña la que ya está, por un socket local
  (`QLocalServer`). La clave lleva el programa y la carpeta de usuario; con argumentos (los de
  depuración) no se aplica.
- **La sesión va en dos archivos** de `<config>/musicplayer/`: `reproduccion.json` (volumen, canción y
  posición; pequeño y frecuente) y `cola.json` (las pistas; solo si cambian). Al reabrir la canción
  queda puesta en pausa **sin cargarla en mpv**; la opción `reanudar` permite que siga sonando o empezar
  de cero.

## Alternativas descartadas

- **Icono siempre visible**, con cerrar saliendo o no (las otras dos opciones que se le ofrecieron):
  cuesta memoria fija, porque `Qt.labs.platform` carga QtWidgets.
- **`QSystemTrayIcon` desde C++:** exige `QApplication` y QtWidgets desde el arranque.
- **Guardar la sesión en `settings.json`:** el volumen y la posición cambian a cada momento y
  reescribirían todas las preferencias.
- **Cargar la canción en mpv al abrir, en pausa:** descarga audio que quizá no se oiga.

## Motivo

Con la ventana oculta la app baja de 353 a 197 MB y a ~1 % de CPU sonando (2026-12-24, M4 Pro, release):
es la forma más barata de oír música de fondo, la primera prioridad del propietario.

## Consecuencias

- Salir de verdad pasa por cerrar las ventanas: `window.cpp` marca `saliendo` en `Main.qml` al llegar
  `QEvent::Quit`. Quien toque `onClosing` tiene que respetarlo o ⌘Q dejará de funcionar.
- Lo que se dibuje o mida con la ventana oculta gasta en balde.
