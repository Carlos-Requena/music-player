# Verificar la interfaz con capturas

Toda pantalla tocada se captura y se revisa a ojo antes de dar la tarea por terminada
([AGENTES §8](../AGENTES.md#8-norma-verificar-antes-de-dar-algo-por-terminado)). `Main.qml` acepta
argumentos de depuración; con `--shot` guarda una captura, escribe una línea `estado: …` con el
estado del reproductor (con `nivel`, el del audio mientras Zen respira, y `zen`: `no`, `respira` o
`quieto`) y sale.

## Aislar las pruebas

Siempre, antes de lanzar nada:

```bash
cargo build --release
export PRUEBA="$(mktemp -d)"          # HOME de pruebas: preferencias, caché y sesión propias
HOME="$PRUEBA" MUSICPLAYER_SILENT=1 ./target/release/musicplayer --shot "$PRUEBA/captura.png" --delay 3000
```

- `HOME=$PRUEBA` aísla `settings.json`, la sesión y la caché del propietario.
- `MUSICPLAYER_SILENT=1` hace que mpv reproduzca sin sonido (`--ao=null`).
- Sin ventana visible: `QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software` (el desenfoque y el
  vidrio cambian: compruébalos con ventana).
- La sección Historia con datos ricos: `--demo-historia` (datos sintéticos en una carpeta
  temporal, nunca la historia real; ver [historia](../areas/historia.md#probar-sin-datos-reales)).
- Para probar con una opción puesta, escribe un `settings.json` en el `HOME` de pruebas
  (`$PRUEBA/Library/Application Support/musicplayer/` en macOS, `$PRUEBA/.config/musicplayer/` en
  Linux) con `{"opciones": {"clave": "valor"}}`.

## Argumentos de Main.qml

```bash
HOME="$PRUEBA" MUSICPLAYER_SILENT=1 ./target/release/musicplayer \
  --shot "$PRUEBA/captura.png" --delay 20000 \
  --section albumes --index 5 \
  --autoplay --autoplay-delay 6000 --then-next 15000
```

| Argumento | Efecto |
|---|---|
| `--shot ruta.png` | Captura la ventana y sale |
| `--delay ms` | Espera antes de capturar (por defecto 1500) |
| `--section id` | `inicio`, `explorar`, `playlists`, `albumes`, `megusta`, `historial` o `buscar` |
| `--historia-tab id` | Abre la sección Historia en esa pestaña (`hoy`, `linea`, `canciones`, `meses`, `patrones`, `hitos` o `tuano`) |
| `--parada n` | (con `--historia-tab tuano`) va a esa parada y se queda en ella |
| `--ficha "artista\|canción"` | Abre «Tu historia con ella»; solo con el artista, la suya |
| `--historia-mes AAAA-MM` | Abre la sección Historia directamente en la ficha mensual de ese mes (p. ej. `2026-03`) |
| `--historia-escala id` | Escala inicial de la línea temporal de Historia (`ano`, `mes`, `semana` o `dia`) |
| `--index n` | Lleva Lomos, Cubeta o las tarjetas de Explorar al elemento `n` |
| `--step n` | Mueve la vista `n` elementos (negativo = izquierda) a los `--step-delay` ms (1500 por defecto); con `--delay` se captura en mitad del movimiento |
| `--search texto` | Busca al arrancar |
| `--play ID` | Reproduce esa canción al arrancar (como un clic en su tarjeta); `--play-title texto` le pone título |
| `--related ID` | Abre «Relacionado» de esa canción (como el clic derecho); `--related-title texto` le pone título y `--detail-at y` lo baja a los 5 s |
| `--play-index N` | (con `--play`) salta a la pista N en cuanto llega la cola; con N cerca del final, la radio pide más canciones |
| `--settings` | Abre las opciones |
| `--settings-end` | Abre las opciones desplazadas hasta el final |
| `--settings-cat que` | Abre las opciones en esa sección (`sonido`, `escuchar`, `aspecto`, `pantallas`, `letra`, `app`, `cuenta` o `mias`) o en una opción, ya desplegada (`fundido`, `skin`, `ecualizador`…) |
| `--settings-at y` | Abre las opciones desplazadas `y` píxeles |
| `--minimize ms` | Minimiza la ventana tras ese tiempo; con `--hide` la oculta y con `--mini` abre el mini reproductor (la captura toma entonces el mini) |
| `--restore ms` | (con `--minimize`) vuelve a la ventana grande tras ese tiempo; con `--mini`, como el botón del mini |
| `--ventana 1120x720` | Abre la ventana de ese tamaño (el mínimo es ese) |
| `--filtro texto` | Lo escribe a los 3 s en la franja de filtrar que haya a la vista |
| `--enlace url` | Abre ese enlace de YouTube Music, como al pegarlo |
| `--temporizador valor` | Pone el temporizador de apagado (minutos, con decimales, o `cancion`) |
| `--cerrar ms` | Cierra la ventana como su botón (con música, se oculta); `--despierta ms` la vuelve a enseñar después |
| `--set clave valor` | Cambia esa opción al segundo de arrancar, como en Opciones; la línea `opciones:` de la salida dice si se aplicó sin reiniciar |
| `--set-vista vista` | Lo mismo con la vista de la sección (`muro`, `lomos`, `cubeta`) |
| `--now` | Arranca con la pantalla «Sonando» abierta |
| `--zen` | Arranca con «Sonando» abierta en modo Zen |
| `--tab id` | Abre esa pestaña del panel (`letra`, `cola`, `temporal`) |
| `--temporal` | (con `--autoplay`) añade el elemento enfocado a la lista temporal y abre el menú sobre él |
| `--panel` | Arranca con el panel de letra y cola abierto (sin él, arranca oculto) |
| `--autoplay` | Reproduce el elemento enfocado |
| `--autoplay-delay ms` | Espera antes de reproducir (deja tiempo a la precarga) |
| `--then-next ms` | Pasa a la pista siguiente tras ese tiempo |
| `--open` | (con `--autoplay`) abre el detalle del elemento enfocado en vez de reproducirlo |
| `--shuffle` | (con `--open`) pulsa «Aleatorio» a los 5 s |
| `--detail-at y` | (con `--open`) baja el detalle `y` píxeles a los 5 s (la rueda simulada solo mueve la primera muesca) |
| `--inspect [flip\|open\|disc]` | (con `--autoplay`) inspecciona el elemento y deja la caja girada, abierta o con el disco fuera |

Un argumento nuevo se añade a `Main.qml` (`arg`) y a esta tabla en la misma tarea.

## Clics de verdad

`MUSICPLAYER_DEBUG_CLICK="x,y,boton,ms;…"` envía clics de ratón a la ventana (`boton`: `left` o
`right`; coordenadas lógicas; `ms` desde el arranque). Por ejemplo,
`"120,250,right,5000;245,348,left,5500"` abre el menú de la primera tarjeta de Inicio y pulsa
«Reproducir a continuación». `"x,y,drag,ms,x2,y2"` arrastra con el botón izquierdo hasta
`(x2, y2)` y `draghold` lo hace sin soltar (para capturar a mitad del gesto, p. ej. reordenando
la cola). `--cola` arranca con la cola abierta, `--paleta texto` con la paleta de búsqueda y `--play-thumb url`
da carátula a `--play`. `"x,y,wheel,ms,pasos"` gira la rueda `pasos` muescas (positivo, hacia abajo); antes
mueve el ratón allí, así que con `0` pasos sirve para ver el «hover» sin pulsar (un `drag` no lo
deja). `"0,0,teclas,ms,texto"` escribe donde esté el foco y, con `=` delante, es una combinación
(`=Return`, `=Ctrl+V`, que en el Mac es ⌘V). Copiar y pegar, con `QT_QPA_PLATFORM=offscreen`: así no se
toca el portapapeles del equipo. Las teclas simuladas, a partir de los 4,5 s: antes la app aún arranca y alguna se pierde. `ctrl` y `shift` como botón son un clic con ⌘/Ctrl o Mayús. Con la ventana
tapada del todo macOS no dibuja y `--shot` no acaba: ponle un tiempo límite.

`MUSICPLAYER_DEBUG_RELEASES=http://127.0.0.1:…` cambia GitHub por un servidor local para probar la
actualización de la app; hazlo con una copia instalada en una carpeta temporal.

## Qué mirar

1. **La pantalla que tocaste**, en su estado normal y en el raro (vacía, sin sesión, con un título
   largo, con el panel a la izquierda).
2. **Con otra skin** si tocaste colores (al menos Vidrio y Neón).
3. **La terminal:** QML escribe ahí sus errores (`qrc:/…qml:123: …`); ninguno nuevo.
4. **La línea `estado:`** si había reproducción.

## Trampas del entorno (no son fallos de la app)

- **Inicio cambia de una ejecución a otra**: compara capturas de Álbumes o de una búsqueda fija.
- **La red tarda**: si la captura sale vacía, sube `--delay` antes de concluir nada.
- **YouTube rechaza la IP** tras muchas pruebas seguidas ([TRAMPAS](../TRAMPAS.md#youtube-yt-dlp-y-mpv)).
- **Offscreen y software** no pintan igual el desenfoque: lo visual se comprueba con ventana.
