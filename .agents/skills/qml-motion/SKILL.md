---
name: qml-motion
description: Reglas de diseño, movimiento, microinteracciones y presupuesto GPU en Qt 6 / QML para este reproductor. Actívala al crear o modificar animaciones, transiciones, gestos, avisos o piezas interactivas en `qml/`.
---

# Movimiento e interacción en Qt 6 / QML

Esta skill no duplica normas: las fuentes únicas del repositorio mandan siempre. Antes de editar
archivos en `qml/`, lee:

1. **[docs/DISENO-Y-MOVIMIENTO.md](../../../docs/DISENO-Y-MOVIMIENTO.md)** — tokens de movimiento
   de `Theme.qml`, compuerta por frecuencia, reglas por patrón (`pressed`, `Tabs`, `ContextMenu`,
   `ToastStack`, gestos Track 1:1 → Release, `tnum`, cero emojis) y presupuesto Qt Quick.
2. **[docs/TRAMPAS.md](../../../docs/TRAMPAS.md)** (sección *Qt Quick y QML*) — trampas de
   `TapHandler`, `Glass.backdrop`, `HoverHandler` sobre contenido animado, `qmlcachegen` y
   `Shape`.
3. **[docs/AGENTES.md](../../../docs/AGENTES.md)** (§6 Normas de interfaz y §8 Verificación) —
   medidas de `Theme`, regla de dos de ADR-23, verificación con `--shot` y `docs.py check`.

## Comprobaciones rápidas antes de terminar

- Todos los iconos son trazos SVG de `Theme.qml` pintados con `Icon.qml` (cero emojis).
- Toda animación nueva usa tokens de `Theme.qml`, respeta `Theme.reducedMotion` y deja 0 % CPU y
  0 fotogramas en reposo.
- Sin `scale: 0`, sin `Easing.In*` en UI, sin escalar `Glass` con `backdrop` activo y sin
  `Behavior on width`/`height` en delegados.
- `cargo build --release`, `cargo test` y `python3 scripts/docs.py check` en verde, más captura
  `--shot` aislada (`HOME=$(mktemp -d) MUSICPLAYER_SILENT=1`).
