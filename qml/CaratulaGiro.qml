import QtQuick
import app.musicplayer

// Carátula que, al cambiar de canción, se da la vuelta como una carta («volteo», ADR-33). `sentido`:
// 1 al avanzar, -1 al retroceder.
Item {
    id: root

    property string thumb: ""
    property int pixels: 120
    readonly property int pixeles: pixels
    property real radius: 0
    property int sentido: 1
    property bool load: true
    readonly property Cover cover: cara
    // Sin volteo (la carátula llega volando y ya es la nueva).
    property bool quieta: false

    onThumbChanged: {
        if (Theme.reducedMotion || quieta || cara.thumb === "" || !visible) {
            giro.stop()
            vuelta.angle = 0
            cara.thumb = thumb
            return
        }
        giro.restart()
    }

    Cover {
        id: cara
        anchors.fill: parent
        pixels: root.pixels
        radius: root.radius
        load: root.load
    }

    transform: Rotation {
        id: vuelta
        origin.x: root.width / 2
        origin.y: root.height / 2
        axis { x: 0; y: 1; z: 0 }
        angle: 0
    }

    SequentialAnimation {
        id: giro
        NumberAnimation { target: vuelta; property: "angle"; to: 90 * root.sentido; duration: Theme.animFast; easing.type: Easing.InQuad }
        ScriptAction { script: { cara.thumb = root.thumb; vuelta.angle = -90 * root.sentido } }
        NumberAnimation { target: vuelta; property: "angle"; to: 0; duration: Theme.animSheet; easing.type: Easing.OutBack }
    }
    Component.onCompleted: cara.thumb = thumb
}
