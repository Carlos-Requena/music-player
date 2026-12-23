import QtQuick
import app.musicplayer

// «Resalte que acompaña» (ADR-33): un solo fondo que va de una fila a otra siguiendo al ratón, en vez
// de uno por fila que se enciende y se apaga. Va en el mismo padre que las filas (o en el
// `contentItem` de su lista) y por debajo; cada fila llama a `entra` y `sale`.
Rectangle {
    id: root

    property Item fila: null
    property bool viaja: true

    function entra(item) {
        const p = item.mapToItem(parent, 0, 0)
        // Aparece donde está la fila; ya a la vista, viaja hasta ella.
        viaja = fila !== null || opacity > 0.3
        x = p.x
        y = p.y
        width = item.width
        height = item.height
        viaja = true
        fila = item
    }
    function sale(item) {
        if (fila === item)
            fila = null
    }

    z: -1
    enabled: false
    radius: Theme.radiusM
    color: Theme.control
    opacity: fila ? 1 : 0
    visible: opacity > 0.01

    Behavior on x { enabled: root.viaja && !Theme.reducedMotion; SmoothedAnimation { velocity: -1; duration: 170 } }
    Behavior on y { enabled: root.viaja && !Theme.reducedMotion; SmoothedAnimation { velocity: -1; duration: 170 } }
    Behavior on width { enabled: root.viaja && !Theme.reducedMotion; SmoothedAnimation { velocity: -1; duration: 170 } }
    Behavior on height { enabled: root.viaja && !Theme.reducedMotion; SmoothedAnimation { velocity: -1; duration: 170 } }
    Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
}
