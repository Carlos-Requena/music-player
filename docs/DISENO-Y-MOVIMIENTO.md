# Diseño, movimiento e interacción (Qt 6 / QML)

Guía normativa de movimiento, tacto visual y microinteracciones del reproductor. Complementa el
sistema de medidas y piezas comunes de
[ADR-23](decisions/ADR-23-sistema-de-diseno-medidas-y-piezas-comunes.md) y formaliza el lenguaje
«Coreografía fluida» ([ADR-26](decisions/ADR-26-movimiento-interaccion-y-microinteracciones.md)).

---

## 1. Principios rectores

1. **Prioridades del proyecto**: consumo bajo de memoria · respuesta instantánea · personalización
   total · estética cuidada ([AGENTES §1](AGENTES.md#1-qué-es)). Ninguna animación puede violar
   las dos primeras.
2. **0 % CPU y 0 fotogramas en reposo**: prohibidas las animaciones ociosas en bucle cuando nada
   cambia ni los temporizadores activos sin trabajo pendiente. Si la ventana está quieta, el grafo
   de escena no se redibuja.
3. **Cero emojis en la interfaz**: todo icono de la aplicación es un trazo SVG minimalista en caja
   `24×24` declarado en `Theme.qml` y pintado con `Icon.qml`. No se insertan emojis Unicode en
   etiquetas, botones, pestañas, avisos ni cabeceras.
4. **Fidelidad en reposo**: el movimiento refuerza el tacto y la continuidad espacial sin alterar
   la distribución, las skins ni la regla de dos de [ADR-23](decisions/ADR-23-sistema-de-diseno-medidas-y-piezas-comunes.md).
5. **Accesibilidad y movimiento reducido**: toda transición decorativa, escala de pulsación,
   cascada o elevación respeta `Theme.reducedMotion` (opción `movimiento` en Opciones › Aspecto).
   Con `movimiento: "reducido"`, los cambios pasan a ser instantáneos o a un fundido mínimo sin
   desplazamiento ni escala.

6. **«Vida» es responder, no moverse** ([ADR-33](decisions/ADR-33-interfaz-vuelo.md)): lo señalado se
   levanta y aparta a sus vecinas, y la vista se dobla apenas hacia el ratón (`Theme.bend`). Con el
   ratón quieto no se mueve nada, y nada va al compás de la música. Las listas de canciones no se
   doblan.

---

## 2. Compuerta de decisión por frecuencia

No todo lo interactivo debe animarse. La duración se decide según cuántas veces ocurre la acción
en una sesión normal:

| Frecuencia / tipo de interacción | Duración objetivo | Criterio |
|---|---|---|
| Atajos de teclado, tecleo, navegación rápida con flechas | `0 ms` (instantáneo) | Cero latencia percibida; el foco y la selección responden al instante. |
| Pulsación táctil (`pressed`), hover, foco, cambio de estado frecuente | `100–160 ms` (`animPress`, `animFast`) | Confirmación inmediata sin entorpecer clics seguidos. |
| Cambio de pestaña, micro-entrada de sección, cierre rápido de capa | `140–220 ms` (`animExit`, `animNormal`) | Continuidad espacial; la salida siempre es más rápida que la entrada. |
| Hojas modales, panel lateral, avisos (`ToastStack`), «Sonando» | `180–420 ms` (`animMove`, `animSheet`) | Sensación física con entrada suave y salida ágil. |
| Deleite puntual (latido de carátula, micro-latido de «Me gusta», saltito de mascota) | `240–450 ms`, disparo único | Nunca en bucle; omitido o suavizado si `Theme.reducedMotion` está activo. |

---

## 3. Tokens de movimiento en `Theme.qml`

Todas las duraciones, curvas y escalas viven en [Theme.qml](../qml/Theme.qml) para mantener un
ritmo homogéneo y centralizar el soporte de `Theme.reducedMotion`.

| Token | Valor normal | Con `reducedMotion` | Uso principal |
|---|---|---|---|
| `Theme.reducedMotion` | `false` | `true` | Opción `movimiento === "reducido"` (`AppSettings.opcion("movimiento", AppSettings.revision)`). |
| `Theme.animPress` | `110 ms` | `0 ms` | Respuesta táctil en `pressed`, crecimiento del tirador de `Slider`. |
| `Theme.animFast` | `160 ms` | `0 ms` | Hover de color, brillo de carátulas, entrada de menús contextuales y paneles rápidos. |
| `Theme.animNormal` | `220 ms` | `0 ms` | Indicador deslizante de `Tabs`, entrada de hojas y detalle, avisos `ToastStack`. |
| `Theme.animExit` | `150 ms` | `0 ms` | Salida de hojas, detalle, avisos y capas (siempre más corta que la entrada). |
| `Theme.animMove` | `320 ms` | `0 ms` | Desplazamientos estructurales (navegación al abrir panel, `MuroView`, `LomosView`, `CubetaView`, morfismo de `RioCromatico`, entrada de `ArtistHero`). |
| `Theme.animSheet` | `420 ms` | `0 ms` | Subida de pantalla completa («Sonando»); su bajada usa `340 ms` (o `0 ms` en reducido). |
| `Theme.animColor` | `420 ms` | `0 ms` | Transiciones suaves de tinte dominante (`DetailView`, `PlayerBar`, `RioCromatico`). |
| `Theme.shiftS` | `14 px` | `0 px` | Micro-deslizamiento direccional al cambiar de sección o pestaña en `SectionView` e `HistoriaView`. |
| `Theme.rioContinuousFlow` | `true` (si `rioFlujo !== "no"`) | `false` | Flujo continuo sedoso (~18 Hz) del Río Cromático mientras Historia › Línea está visible. |
| `Theme.easeOutCurve` | `[0.23, 1.0, 0.32, 1.0, 1.0, 1.0]` | — | `Easing.BezierSpline`: curva por defecto para entradas, pulsaciones e indicadores. |
| `Theme.easeInOutCurve` | `[0.77, 0.0, 0.175, 1.0, 1.0, 1.0]` | — | `Easing.BezierSpline`: cambios de disposición que nadie espera (p. ej. entrar en Zen). Nunca la respuesta a un botón: apenas se mueve el primer tercio y parece un atasco. |
| `Theme.easeSheetCurve` | `[0.32, 0.72, 0.0, 1.0, 1.0, 1.0]` | — | `Easing.BezierSpline`: hojas grandes que suben o bajan desde un borde. |
| `Theme.pressScale` | `0.97` | `1.0` | Compresión táctil en `pressed` de botones y tarjetas interactivas. |
| `Theme.enterScale` | `0.96` | `1.0` | Escala inicial de popovers y menús (nunca `0`). |

---

## 4. Reglas por patrón de interacción

### Respuesta táctil inmediata (`pressed`)
- Los botones (`IconButton`, `PillButton`, `TabButton`), las carátulas pulsables y los controles
  discretos (`LyricsTiming`) comprimen su escala a `Theme.pressScale` (`0.97`) mientras el puntero
  está presionado (`tap.pressed`), con `Theme.animPress` y `Theme.easeOutCurve`.
- Con `Theme.reducedMotion` no hay compresión de escala.
- Todo control interactivo mantiene `gesturePolicy: TapHandler.ReleaseWithinBounds` para evitar
  clics que atraviesan capas ([TRAMPAS](TRAMPAS.md#qt-quick-y-qml)).

### Curvas y escalas prohibidas en UI
- **Prohibido `scale: 0`** al abrir menús, tarjetas o diálogos: el objeto nace desde
  `Theme.enterScale` (`0.96`) combinado con `opacity: 0 → 1`.
- **Prohibido `Easing.In*`** en entradas, cierres interactivos o apagados perceptibles (da
  sensación de pesadez y retraso). Usar `Easing.BezierSpline` con `Theme.easeOutCurve` o
  `Easing.OutCubic`.

### Menús y popovers con origen en el clic
- `ContextMenu` calcula su `transformOrigin` a partir del punto de anclaje (`anchorPoint`)
  relativo a su geometría colocada, de modo que despliega desde la esquina más cercana al clic.
- Entra con `Theme.enterScale → 1` y `opacity: 0 → 1` en `Theme.animFast`, y sale más rápido
  (`100 ms`, o `0 ms` en reducido).

### Indicador deslizante único en pestañas (`Tabs`)
- `Tabs` pinta un único indicador de fondo que se desliza en `x`, `y`, `width` y `height` hasta la
  pestaña activa (`Theme.animNormal`, `Theme.easeOutCurve`), respetando la regla de dos de
  [ADR-23](decisions/ADR-23-sistema-de-diseno-medidas-y-piezas-comunes.md): píldora blanca
  (`Theme.text`) en `navigate: true` y vidrio claro (`Theme.controlActive`) en segmentos
  (`navigate: false`).
- En el primer layout (antes de asentarse la posición inicial) el indicador se coloca sin animar
  para evitar cualquier salto desde `(0, 0)`.

### Gestos directos: Track 1:1 → Release interrumpible
- Un gesto de arrastre tiene dos fases limpias:
  1. **Track (seguimiento 1:1)**: mientras el dedo o botón está abajo, el desplazamiento sigue al
     puntero directamente **sin `Behavior` ni easing**.
  2. **Release (soltar)**: al soltar se decide completar o cancelar según la distancia recorrida
     (p. ej. > 25 % del recorrido) o la velocidad del impulso (*flick*), y se reactiva la curva
     de asentamiento (`Theme.easeSheetCurve` o `Theme.easeOutCurve`).
- El gesto debe ser **100 % interrumpible** si el usuario vuelve a agarrar la superficie durante la
  animación, y nunca debe competir con el desplazamiento de listas internas (`QueueList`,
  `LyricsView`). En «Sonando», el arrastre hacia abajo vive en la cabecera y la zona de la
  carátula.

### Coreografía de entradas y ausencia de stagger
- **Una entrada por contenedor**: al abrir `DetailView`, `SettingsSheet` o cambiar de vista en
  `SectionView`, se anima el contenedor completo (`opacity` + un `Translate` corto de `10 px` o
  solo micro-fundido en `SectionView`), nunca cada fila o tarjeta en cascada.
- Las listas y cuadrículas frecuentes (`MuroView`, `SongTile`, `TrackRow`, `QueueList`) omiten el
  stagger de entrada para no retrasar la lectura.
- En `SettingsSheet`, la animación se aplica a la envoltura con `Translate` y `opacity`, **sin
  escalar el `Glass` con `backdrop` activo** para no deformar ni recomponer la captura de fondo.

### Muelles, onda y vuelos
- Lo que cambia de sitio o de tamaño se asienta con `SpringAnimation` (`Theme.springStiff`,
  `Theme.springDamp`), siempre con `epsilon` y `enabled: !Theme.reducedMotion`.
- El rebote de las vecinas es **una** animación (`Onda`) que leen todas, no una por carátula.
- Una carátula que viaja (`Viaje`) mide su destino en cada fotograma: puede estar moviéndose.

### Avisos apilables (`ToastStack`)
- Todos los avisos breves pasan por [ToastStack.qml](../qml/ToastStack.qml) (en `Main.qml`),
  con un máximo de **3 avisos simultáneos** apilados en vidrio denso (`Theme.glassStrong`, sin
  `backdrop` pesado).
- `show(text, id, error)` actualiza el aviso existente en su sitio cuando coincide `id`, sin
  duplicar tarjetas.
- Pasar el ratón por encima pausa su temporizador de cierre automático; arrastrar hacia abajo
  descarta el aviso.
- Cuando la pila está vacía no queda ningún `Timer` en marcha.

### Cifras tabulares (`tnum`) y composición explícita
- Todo número que cambia en vivo o se alinea en columna (tiempos de reproducción, duraciones en
  `TrackRow`, contador de `CubetaView`, retraso en `LyricsTiming`, dB en `SettingsSheet`) usa
  `font.features: ({ "tnum": 1 })` para evitar vibraciones horizontales.
- Las piezas comunes de [interfaz-comun](areas/interfaz-comun.md) mantienen contratos explícitos y
  acotados: cada pieza tiene un solo papel y no acumula banderas booleanas contradictorias.

---

## 5. Presupuesto de rendimiento en Qt Quick

- **Solo propiedades aceleradas en GPU**: animar `opacity`, `scale`, `Translate`, `Rotation` y
  `color` de `Rectangle`.
- **Prohibido `Behavior on width` o `Behavior on height` en delegados** (la cápsula, que es una sola, sí cambia de tamaño) (como `CubetaView`):
  provocan recálculo de geometría y texturas por fotograma; usar `scale` con tamaño fijo.
- **`Glass` con `backdrop`**: nunca escalarlo durante transiciones ni apilar múltiples vidrios con
  `backdrop` en avisos efímeros (`ToastStack` usa `Theme.glassStrong` sin `backdrop`).
- **Sin `HoverHandler` sobre contenido animado**: `LyricsView` conserva un único `TapHandler` con
  `childAt` y cero manejadores de hover por línea ([TRAMPAS](TRAMPAS.md#qt-quick-y-qml)).
- **Medición obligatoria en release**: cualquier animación continua o que suene durante la
  reproducción se mide en compilación `release` con CPU acumulada y `footprint`
  ([runbooks/medir-rendimiento.md](runbooks/medir-rendimiento.md)).
