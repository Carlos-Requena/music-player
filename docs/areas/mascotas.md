---
area: mascotas
titulo: Mascotas
resumen: Una imagen que cambia de pose según lo que pasa en el reproductor, reacciona unos segundos a lo que haces (pincharla, pasar canción, guardar en una playlist) y puede dar «Me gusta»; carpetas del usuario con PNG por pose.
archivos: [qml/Mascot.qml, qml/GloboDj.qml]
opciones: [mascotaContenido]
adr: [ADR-26, ADR-33, ADR-47]
---

# Mascotas

Opciones › Aspecto › Mascota. Van aparte de las skins, en `<config>/musicplayer/mascotas/<id>/` (un
`mascota.json` y los PNG de las poses). El formato, para quien usa la app:
[README](../../README.md#mascotas).

## Qué hace

- **Pose de fondo** por prioridad según el estado del reproductor (error, cargando, recién
  empezada, sonando, navegando, en pausa, reposo). `Main.qml` le avisa al navegar (`browsed`).
- **Reacciones breves**, por encima de todo lo demás durante unos segundos (`react`):
  - `clic` al pincharla. Si `mascota.json` lleva `"pincharDaMeGusta": true` y suena una canción,
    además le da «Me gusta» (`Library.like`) y, tras `clic`, pasa a `megusta`; si falla (sin
    sesión, sin red), a `fallo`. El resultado se avisa con el aviso breve del menú contextual.
  - `enfado` al pincharla 5 veces en 4 segundos.
  - `saltada` cuando el usuario pasa a la siguiente canción (`Player.saltada`: botón, mini
    reproductor o teclas multimedia; no cuando una pista termina sola).
  - `playlist` al guardar algo en una playlist (`Library.guardado` sin error).
- **Cuenta por qué suena una canción del DJ** ([reproduccion](reproduccion.md)): al empezar una suya, pose `dj` (o `nueva`) 4,5 s y un globo
  con el motivo. No sale con la ventana inactiva, el mini, Zen, Opciones, «Tu año» ni inspeccionando, ni si taparía el panel de la letra a
  la izquierda o la cola abierta. Agachada, el globo sale sobre la cabeza.
- **En Opciones** se muda a la esquina inferior izquierda del panel, bajo las categorías, y vuelve a
  la barra al cerrarlas (`Main.qml`, `mascotLoader`). Es la misma instancia: no pierde lo que
  estaba haciendo.
- **Con la cápsula** ([ADR-33](../decisions/ADR-33-interfaz-vuelo.md)) está de pie a su izquierda, más pequeña (`factor`); mira hacia el lado en
  que está el ratón (`mira`) y da un saltito con cada clic en una carátula (`salta`).
- **No tapa el contenido** (opción `mascotaContenido`, Opciones › Aspecto): con **Se aparta**
  (por defecto) se agacha tras la barra en cuanto el ratón entra en su sitio y solo asoma la
  cabeza (un tercio de su alto, 44 px como mínimo), que se sigue pudiendo pinchar; se levanta
  0,9 s después de irse el ratón. **Asomada**: siempre agachada. **De pie**: siempre entera.
  En Opciones va siempre de pie (allí no tapa nada).
- Si una pose no existe en la carpeta se usa la que la sustituye (tabla `fallback`).
- **En Opciones › Aspecto** cada mascota sale en su recuadro con la pose `reposo`
  ([personalizacion](personalizacion.md)).

## Reglas y decisiones

- **Sin código para crear una**: solo la carpeta. Qué imagen sale en cada momento, su alto, cuánto
  dura cada reacción (`segundos`) y si pincharla da «Me gusta» se escriben en `mascota.json`. Un
  estado nuevo se añade en `mood` (o como reacción con `react`) y en `fallback`, y en la tabla del
  README.
- **Pincharla da «Me gusta» solo si la mascota lo pide** (`pincharDaMeGusta`) y solo con música
  sonando; sin música, pincharla solo cambia la pose. Pedido por el propietario para Ralsei.
- **Una petición por canción**: pincharla otra vez con la misma canción no repite el «Me gusta»
  (`likedId`); tras un fallo, o si se quitó desde la barra (`gustado` con `gusta` falso), se puede
  volver a dar. La mascota nunca lo quita.
- **Se queda el clic** (`gesturePolicy: TapHandler.ReleaseWithinBounds`): como pincharla puede dar
  «Me gusta», el clic no debe llegar también a la tarjeta que haya debajo.
- **Agacharse no quita clics al contenido:** el sitio de pie lo vigila un `HoverHandler` pasivo
  (`around`), que no bloquea el «hover» ni el clic de lo de debajo; el clic de la mascota solo
  está en la parte que se ve (`hit`), así que lo que queda encima de la cabeza vuelve a ser de la
  tarjeta o la gráfica. La parte agachada la recorta `mascotLayer` (`Main.qml`) por el borde
  superior de la barra, para que no asome entre las islas ni bajo la barra. Bajar y subir usa
  `Theme.animNormal` con `Theme.easeOutCurve` y es instantáneo con `Theme.reducedMotion`; en
  reposo no hay nada en marcha.
- Las rutas las resuelve `Theme.mascotImage` a partir de `AppSettings.mascotaData` (que añade
  `carpeta`).
- **Compresión táctil desde la base y aterrizaje suave**
  ([ADR-26](../decisions/ADR-26-movimiento-interaccion-y-microinteracciones.md)): al pincharla se
  comprime desde su base (`origin.y: height`, `yScale: 0.94`) y el saltito aterriza con
  `Theme.easeOutCurve`; ambos se omiten con `Theme.reducedMotion`.
- **Cada pose se carga fuera del hilo de la interfaz** (`asynchronous`), con la anterior a la vista
  hasta que llega (`retainWhileLoading`): la pose cambia justo al empezar una pista y un PNG grande
  trababa ese momento.

## Archivos

| Archivo | Contenido |
|---|---|
| `qml/Mascot.qml` | Poses, prioridad, reacciones breves, «Me gusta» al pincharla y saltito |
| `qml/GloboDj.qml` | El globo; dónde y cuándo, en `qml/Main.qml` |

### Dónde está cada cosa

| Concepto | Símbolo |
|---|---|
| Estado que decide la pose | [`mood`](../../qml/Mascot.qml) |
| Poses que se sustituyen | [`fallback`](../../qml/Mascot.qml) |
| Reacción breve y su duración | [`react`](../../qml/Mascot.qml), [`seconds`](../../qml/Mascot.qml) |
| Pincharla («Me gusta», enfado) | [`poke`](../../qml/Mascot.qml) |
| Agacharse para no tapar | [`ducked`](../../qml/Mascot.qml), [`sink`](../../qml/Mascot.qml), [`around`](../../qml/Mascot.qml) |
| Aviso al navegar | [`browsed`](../../qml/Mascot.qml) |
| Ruta de cada imagen | [`mascotImage`](../../qml/Theme.qml) |
| Sitio en la barra y en Opciones, y recorte | [`mascotLoader`](../../qml/Main.qml), [`mascotLayer`](../../qml/Main.qml) |
| Mirada y saltito con la cápsula | [`mira`](../../qml/Mascot.qml), [`salta`](../../qml/Mascot.qml) |

## Dependencias

- **[reproduccion](reproduccion.md)** (`Player`): el estado que decide la pose y `saltada`.
- **[catalogo](catalogo.md)** (`Library.like`, `gustado`, `guardado`; `Catalog.currentVideoId`):
  dar «Me gusta» y enterarse de lo guardado en playlists.
- La mascota elegida llega por `Theme.mascotImage` ([personalizacion](personalizacion.md)).
- **La usan:** [ventana](ventana.md) (la coloca en la barra o en Opciones y muestra el aviso del
  «Me gusta»).

## Estado actual

- **Última verificación:** 2026-12-26, el globo del DJ en 1440×900 y 1120×720, en «Sonando» y en los tres idiomas; antes, 2026-12-23, a la izquierda de la cápsula, mirando hacia el ratón; capturas ([historial](../history/verificacion/mascotas.md)).
- **Pruebas:** ninguna automática.
- **Sin verificar:** el «Me gusta» de verdad (con sesión y música sonando), la reacción a
  «Guardar en una playlist», pinchar la cabeza agachada con un ratón real, la animación de bajar y
  subir a la vista (solo capturas fijas), Linux y Windows.
- **Historial:** [docs/history/verificacion/mascotas.md](../history/verificacion/mascotas.md).
