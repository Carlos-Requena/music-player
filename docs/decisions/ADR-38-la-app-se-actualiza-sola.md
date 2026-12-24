---
adr: ADR-38
titulo: La app avisa de una versión nueva y se cambia a sí misma con un clic
estado: aceptada
fecha: 2026-12-24
areas: [personalizacion, ventana]
---

# ADR-38 · La app avisa de una versión nueva y se cambia a sí misma con un clic

- **Estado:** Aceptada. Amplía [ADR-30](ADR-30-publicar-en-github-con-actions.md): una versión publicada
  llega sola a los equipos.
- **Registrada:** 2026-12-24
- **Ámbito:** [personalizacion](../areas/personalizacion.md), [ventana](../areas/ventana.md)

## Decisión

- **Avisa y un clic lo hace** (elegido por el propietario): una pastilla discreta, y la app baja, comprueba,
  se cambia y se vuelve a abrir donde estaba, sonando si sonaba. Nada se instala sin ese clic.
- **Se mira GitHub Releases** a los 20 s de abrir y como mucho una vez cada 20 horas, sin mandar nada del
  usuario. Opción `actualizar` para no mirar. «Omitir» calla esa versión, no las siguientes.
- **Nada se cambia sin comprobarlo antes:** la suma SHA-256 que publica GitHub y, en el Mac, además
  `codesign --verify` y `--probe salud local` **con la app nueva**, antes de tocar la instalada.
- **En el Mac la app se cambia por renombrado** (`.Reproductor-nueva.app` al lado, la vieja a
  `.Reproductor-anterior.app`): si algo falla, vuelve la que había. La vieja se borra al abrir la nueva.
- **En Windows lo hace el instalador** en silencio, que relanza la app.
- **En los demás casos** (Linux, el `.zip` portátil, una app compilada a mano o sin permiso de escritura) se
  abre la página de la publicación.

## Alternativas descartadas

- **Instalarla sola al cerrar:** sin firma de pago, un cambio que nadie ha pedido es mala idea.
- **Solo avisar y abrir la web:** hay que bajar, arrastrar y pasar otra vez por «Abrir igualmente».
- **Sparkle y WinSparkle:** dos bibliotecas y otra clave de firma para algo que cabe en un archivo.

## Motivo

«Partamos de actualizarse sola» (el propietario, 2026-12-24). La 1.1.0 publicada tenía Premium roto y no
había forma de hacer llegar el arreglo.

## Consecuencias

- La confianza es la de la cuenta de GitHub: la suma protege de una descarga rota, no de que alguien publique
  en ella. Con una firma de pago se podría comprobar también la firma.
- La 1.1.0 y anteriores no traen esto: a la primera versión que lo lleve hay que pasar a mano.
- Los nombres de los archivos de la publicación (`-macos-arm64.dmg`, `-instalador.exe`) son ya un contrato.
- Cada publicación pasa antes por `scripts/comprobar-app.sh` y `scripts/comprobar-app.ps1`.
