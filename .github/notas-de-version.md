## Reproductor de música v1.4.0

La versión más grande desde la 1.0. Actualiza todos tus equipos.

### La letra

- **Va fina:** sin tirones, siempre en su sitio al volver, y se abre y se cierra de un solo movimiento.
- **Léela con la rueda:** a los tres segundos vuelve sola a la voz.
- **Los silencios cuentan atrás:** un punto respira, se abre en tres y cae en el verso siguiente. Si la canción sigue sin letra, una onda se mueve con la música.

### Escuchar

- **La música no se para:** al acabar un disco o una lista sigue con algo parecido (se puede quitar).
- **DJ invitado:** mete canciones entre las tuyas y te dice por qué. Está apagado hasta que lo enciendas.
- **Elige por dónde suena**, con un ecualizador para cada salida y corrección para tus auriculares.
- **Velocidad y tono**, cada uno por su lado, y **«Qué le pasa al sonido»**: todo lo que cambia la canción hasta tus altavoces.
- **La silueta de la canción entera** en la barra, y un fundido que escucha cómo acaba cada una.
- **Canciones guardadas en la edición japonesa** que aquí no sonaban: ahora suena la de aquí, sin tocar tu playlist.

### Lo tuyo

- **Listas que se hacen solas**, dichas en una frase, y **etiquetas** para tus canciones.
- **«Encajarían aquí»** al pie de tus playlists, mezcla de los artistas que elijas y «De entonces a hoy», con tu historia.
- **Lo que oyes se guarda solo** en el equipo, con un tope, aparte de tus descargas.
- **Lleva tus ajustes a otro equipo** con un clic, sin nada privado.
- **Inicio a tu gusto:** hasta ocho accesos arriba, y filas que se ordenan y se ocultan.

### Más limpia

- **La cápsula es más corta y simétrica.** El volumen sale al acercarte al altavoz. En «Sonando», la carátula deja su vinilo.
- **Opciones nuevas:** una portada con buscador, y dentro una línea por opción.
- **Clic derecho corto:** lo más usado, en botones arriba.
- **Listas largas:** la rueda corre más si la giras deprisa, y hay una barra para saltar a cualquier parte.
- **Los iconos dicen qué hacen** al dejar el ratón encima.
- **Windows:** anterior, pausa y siguiente en la miniatura de la barra de tareas.

### Arreglado

- «Me gusta» enseña todas tus canciones, y el corazón acierta con las antiguas.
- Las secciones se ponen al día solas, o con `⌘R` / `F5`.
- Abrir la app sin conexión ya no vacía «Me gusta» ni el historial.
- La Historia, entera en inglés y en japonés, y con una sola racha en todas partes.

## Descargar

| Sistema | Archivo |
|---|---|
| Windows 10 (1809 o posterior) u 11, 64 bits | `Reproductor-…-instalador.exe` (o `Reproductor-…-windows-portable.zip`, para usarla sin instalar) |
| macOS 15 o posterior, con Apple Silicon (M1 o posterior) | `Reproductor-…-macos-arm64.dmg` |
| Linux (CachyOS / Arch) | Compilar e instalar con `cd scripts/arch && makepkg -si` (ver `COMPILAR.md`) |

Todo lo que necesita (Qt, mpv, yt-dlp, deno y, en Windows, ffmpeg para la carátula animada) va dentro de los paquetes de macOS y Windows: no hay que instalar nada más.

### La primera vez

Los ejecutables no llevan una firma de pago, así que el sistema avisa al abrirlos la primera vez:

- **Windows:** si aparece «Windows protegió tu PC», pulsa **Más información** y luego
  **Ejecutar de todas formas**.
- **macOS:** abre el `.dmg`, arrastra «Reproductor» a «Aplicaciones» y ábrela. Cuando macOS
  diga que no puede comprobarla, ve a **Ajustes del Sistema › Privacidad y seguridad** y, abajo,
  pulsa **Abrir igualmente** junto a «Reproductor».

Para iniciar sesión: Opciones › Cuenta › **Iniciar sesión**.
