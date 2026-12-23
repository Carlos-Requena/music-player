import QtQuick
import app.musicplayer

// Sigue la onda de `Onda` en el elemento que lo lleva: `valor` va de -1 (hundido) a 1 (levantado) y
// vale 0 en reposo. Quien lo usa lo suma a su escala y a su sitio.
Item {
    id: root

    property Item de: parent
    property real distancia: 1e6
    readonly property real valor: Onda.activa && distancia < 1100 && distancia > 4 ? Onda.en(distancia) : 0

    visible: false

    Connections {
        target: Onda
        function onVueltaChanged() {
            if (!root.de || !root.de.visible) {
                root.distancia = 1e6
                return
            }
            const p = root.de.mapToItem(null, root.de.width / 2, root.de.height / 2)
            root.distancia = Math.hypot(p.x - Onda.x, p.y - Onda.y)
        }
    }
}
