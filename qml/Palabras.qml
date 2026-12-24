import QtQuick
import app.musicplayer

// Un titular que entra palabra a palabra, subiendo desde su renglón. Se anima una vez, al crearse.
Flow {
    id: root

    property string text
    property color color: Theme.text
    property int pixelSize: Theme.fontHero
    property int retraso: 0

    spacing: Math.round(pixelSize * 0.24)

    Accessible.role: Accessible.StaticText
    Accessible.name: text

    Repeater {
        model: root.text.split(/\s+/).filter(p => p !== "")

        Item {
            id: hueco
            required property string modelData
            required property int index
            width: Math.min(palabra.implicitWidth, root.width)
            height: Math.round(root.pixelSize * 1.16)
            clip: entra.running || !hecho
            property bool hecho: Theme.reducedMotion

            Text {
                id: palabra
                width: parent.width
                y: hueco.hecho ? 0 : parent.height
                text: hueco.modelData
                color: root.color
                elide: Text.ElideRight
                font.pixelSize: root.pixelSize
                font.weight: Font.Bold
                font.letterSpacing: -root.pixelSize * 0.03
                lineHeight: 1
            }
            SequentialAnimation {
                id: entra
                running: !Theme.reducedMotion
                PauseAnimation { duration: root.retraso + hueco.index * 65 }
                NumberAnimation { target: palabra; property: "y"; to: 0; duration: Theme.animSheet * 1.7; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOutCurve }
                ScriptAction { script: hueco.hecho = true }
            }
        }
    }
}
