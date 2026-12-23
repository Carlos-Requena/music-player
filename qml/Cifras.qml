import QtQuick
import app.musicplayer

// Tiempo («1:24 / 3:10») cuyas cifras ruedan: solo se mueve el dígito que cambia.
Row {
    id: root

    property string text
    property color color: Theme.textMuted
    property int pixelSize: Theme.fontSmall

    Repeater {
        model: root.text.length

        Item {
            id: celda
            required property int index
            readonly property string cifra: root.text.charAt(index)
            width: letra.implicitWidth
            height: letra.implicitHeight
            clip: rueda.running

            onCifraChanged: {
                if (!Theme.reducedMotion && root.visible)
                    rueda.restart()
            }

            Text {
                id: letra
                text: celda.cifra
                color: root.color
                font.pixelSize: root.pixelSize
                font.features: ({ "tnum": 1 })
            }

            NumberAnimation {
                id: rueda
                target: letra
                property: "y"
                from: letra.implicitHeight * 0.8
                to: 0
                duration: Theme.animNormal
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.easeOutCurve
            }
        }
    }
}
