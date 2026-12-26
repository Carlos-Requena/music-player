# Probar en Windows lo que no se puede probar desde el Mac

Para el propietario, con la app compilada o instalada en su PC ([COMPILAR](../../COMPILAR.md#windows)). Cada paso dice qué
tiene que pasar; si no pasa, basta con apuntar el número y lo que sale en la consola (`target\release\musicplayer.exe` desde
PowerShell).

## Botones de la barra de tareas

`src/barra_tareas.rs` solo se ha comprobado con `cargo check` y `cargo clippy` para `x86_64-pc-windows-msvc`, en un crate suelto que
incluye ese archivo; los dibujos, con pruebas. Nada se ha visto en marcha.

1. Pon una canción y deja el ratón sobre el icono de la app: cuatro botones, anterior, pausa, siguiente y corazón.
2. Púlsalos: cada uno hace lo suyo, y la pausa pasa a ser el triángulo (y al revés, también con `Espacio` en la app).
3. Da «Me gusta» desde la app: el corazón se rellena. Sin sesión, está apagado.
4. Cierra la ventana con música (queda en la bandeja) y vuelve a abrirla: los botones siguen ahí.
5. En el Administrador de tareas, reinicia el «Explorador de Windows»: vuelven a salir.
6. Cambia la barra a claro y a oscuro (Configuración › Personalización › Colores): los dibujos se ven en las dos.
7. Con dos pantallas a distinta escala, lleva la app de una a otra: siguen nítidos.
8. Abre la app sin nada puesto: los cuatro, apagados.

## Lo demás de estas funciones

9. **Velocidad y tono:** clic derecho en la cápsula › «Sonido» › «Velocidad y tono…». Si el tono avisa de que este mpv no sabe cambiarlo, falta
   `rubberband` en el que se instala.
10. **Salidas:** cambia de altavoces a auriculares desde el clic derecho en la cápsula › «Sonido», y desenchúfalos con música.
11. **Fundido «Según la canción»** y la silueta de Horizonte: tras un rato, la línea de abajo enseña la canción entera.
12. **Tus ajustes en otro equipo:** guarda una copia en el Mac y tráela en el PC.
