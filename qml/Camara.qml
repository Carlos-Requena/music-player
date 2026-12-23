pragma Singleton
import QtQuick
import app.musicplayer

// Hacia dónde mira la vista doblada (ADR-33): el ratón respecto al centro de la ventana, de -0,5 a
// 0,5 en cada eje, suavizado. Lo apunta `Main` y lo leen la Mesa, el Muro y el río; con el ratón
// quieto (o `Theme.bend` a 0) no cambia nada.
QtObject {
    id: root

    property real x: 0
    property real y: 0

    function mira(px, py) {
        if (Theme.bend <= 0) {
            x = 0
            y = 0
            return
        }
        // A pasos de medio punto por ciento: un temblor del ratón no repinta la ventana.
        x = Math.round(px * 200) / 200
        y = Math.round(py * 200) / 200
    }

    Behavior on x { SmoothedAnimation { velocity: -1; duration: 420 } }
    Behavior on y { SmoothedAnimation { velocity: -1; duration: 420 } }
}
