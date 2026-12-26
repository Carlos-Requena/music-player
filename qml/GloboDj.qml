import QtQuick
import app.musicplayer

// Lo que dice la mascota cuando empieza una canción que ha metido el DJ. Solo dibuja: cuándo y dónde, `Main`.
Rectangle {
    id: root

    property string texto
    property bool dentro: false
    property real maximo: 280
    // Dónde cae el pico, desde la izquierda.
    property real pico: 40

    width: Math.min(maximo, medida.implicitWidth + 28)
    height: letras.implicitHeight + 20
    radius: Theme.radiusM
    color: Qt.tint(Theme.ground, Theme.controlActive)
    border.width: 1
    border.color: Theme.glassBorder
    opacity: dentro ? 1 : 0
    visible: opacity > 0.01
    transform: Translate {
        y: root.dentro || Theme.reducedMotion ? 0 : 8
        Behavior on y { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.animNormal; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOutCurve } }
    }
    Behavior on opacity { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.animFast } }

    Accessible.role: Accessible.AlertMessage
    Accessible.name: texto

    Rectangle {
        x: Math.max(12, Math.min(root.width - 24, root.pico)) - width / 2
        y: root.height - height / 2 - 1
        width: 12
        height: 12
        rotation: 45
        color: root.color
    }
    Text {
        id: medida
        visible: false
        text: root.texto
        font: letras.font
    }
    Text {
        id: letras
        x: 14
        y: 10
        width: parent.width - 28
        text: root.texto
        color: Theme.text
        font.pixelSize: Theme.fontSmall
        font.weight: Font.DemiBold
        wrapMode: Text.WordWrap
    }
}
