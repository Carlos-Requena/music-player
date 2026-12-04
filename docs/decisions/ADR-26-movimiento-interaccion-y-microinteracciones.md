---
adr: ADR-26
titulo: Sistema de movimiento, microinteracciones y norma de cero emojis en la interfaz
estado: aceptada
fecha: 2026-12-04
areas: [interfaz-comun, personalizacion, ventana, vistas, detalle, reproduccion, mascotas, letra]
---

# ADR-26 · Sistema de movimiento, microinteracciones y norma de cero emojis en la interfaz

- **Estado:** Aceptada.
- **Registrada:** 2026-12-04
- **Ámbito:** [interfaz-comun](../areas/interfaz-comun.md), [personalizacion](../areas/personalizacion.md),
  [ventana](../areas/ventana.md), [vistas](../areas/vistas.md), [detalle](../areas/detalle.md),
  [reproduccion](../areas/reproduccion.md), [mascotas](../areas/mascotas.md), [letra](../areas/letra.md)

## Decisión

Se adopta la alternativa **Coreografía fluida** como lenguaje oficial de movimiento e interacción
del reproductor, documentada en [DISENO-Y-MOVIMIENTO.md](../DISENO-Y-MOVIMIENTO.md), junto con la
norma de cero emojis en toda la interfaz:

- **Tokens de movimiento centralizados en `Theme.qml`**: duraciones (`animPress`, `animFast`,
  `animNormal`, `animExit`, `animMove`, `animSheet`), curvas `BezierSpline` (`easeOutCurve`,
  `easeInOutCurve`, `easeSheetCurve`), escalas (`pressScale: 0.97`, `enterScale: 0.96`) y el
  interruptor reactivo `reducedMotion`.
- **Opción `movimiento`** en Opciones › Apariencia (`Normal` / `Reducido`, valor por defecto
  `normal`), leída por `Theme.reducedMotion` para desactivar o reducir al instante escalas,
  desplazamientos, cascadas y micro-latidos.
- **Norma de cero emojis en la interfaz**: todo icono es un trazo SVG en caja `24×24` declarado en
  `Theme.qml` y pintado con `Icon.qml`. Se amplía el catálogo base de trazos vectoriales en
  `Theme.qml` para cubrir nuevas vistas sin recurrir jamás a emojis Unicode.
- **Piezas comunes y gestos**:
  - Respuesta táctil inmediata en `pressed` (`IconButton`, `PillButton`, `TabButton`, tarjetas y
    controles discretos).
  - Indicador deslizante único en `Tabs`, respetando la regla de dos de
    [ADR-23](ADR-23-sistema-de-diseno-medidas-y-piezas-comunes.md).
  - Nueva pieza común [ToastStack.qml](../../qml/ToastStack.qml) en sustitución del aviso simple
    de `ContextMenu`: pila de hasta 3 avisos en vidrio denso sin `backdrop`, actualización por `id`,
    pausa en hover, arrastre hacia abajo para cerrar y cero temporizadores ociosos.
  - Menú contextual con `transformOrigin` desde `anchorPoint`, entradas de contenedor único en
    `DetailView`, `SettingsSheet` y `SectionView` (sin escalar `Glass` con `backdrop`), y gesto
    drag-to-dismiss 1:1 en «Sonando» sobre la cabecera y la carátula.
  - Sustitución de `Behavior on width` por `scale` en `CubetaView`, cifras tabulares `tnum` en
    `TrackRow` y `CubetaView`, micro-latido único al dar «Me gusta» en `PlayerBar`, compresión desde
    la base en `Mascot`, y respeto de `Theme.reducedMotion` en `LyricsView` sin añadir hover por
    línea.
- **Presupuesto estricto de reposo**: 0 % CPU y 0 fotogramas cuando la interfaz está quieta.

## Alternativas descartadas

- **Sin sistema de movimiento (solo ajustes aislados)**: dejaba curvas, duraciones y respuestas
  táctiles dispares entre pantallas, sin soporte unificado de movimiento reducido.
- **Animación intensa con stagger en listas y efectos físicos continuos**: penalizaba la sensación
  de respuesta instantánea, aumentaba los redibujados con `Glass.backdrop` y contradecía las
  prioridades del propietario.
- **Usar emojis Unicode para iconos secundarios**: rompe la coherencia visual entre macOS, Linux y
  Windows y el propietario lo descartó expresamente.

## Motivo

Tras unificar medidas y piezas en [ADR-23](ADR-23-sistema-de-diseno-medidas-y-piezas-comunes.md),
la aplicación mantenía transiciones heterogéneas (cortes bruscos al abrir el detalle, Opciones o
el menú contextual, pestañas que saltaban de color sin continuidad espacial y un único aviso que
se sobrescribía). Definir tokens de movimiento, una guía específica de Qt Quick y la pila
`ToastStack` mejora la sensación táctil sin alterar la distribución en reposo ni sacrificar
memoria o CPU.

## Consecuencias

- Cualquier pantalla o control nuevo debe usar los tokens de movimiento de `Theme.qml`, respetar
  `Theme.reducedMotion` y utilizar iconos SVG de `Theme.qml` + `Icon.qml` (cero emojis).
- Los avisos breves de toda la aplicación pasan por `ToastStack` en `Main.qml`.
- Las animaciones en delegados se limitan a propiedades aceleradas en GPU (`opacity`, `scale`,
  `Translate`), evitando `Behavior on width`/`height` y `HoverHandler` sobre contenido animado.
