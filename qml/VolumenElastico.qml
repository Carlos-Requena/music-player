import QtQuick
import app.musicplayer

// Volumen de la cápsula: engorda bajo el ratón y, si se arrastra más allá del tope, se estira y
// vuelve. La rueda lo cambia de 4 en 4.
Item {
    id: root

    property real value: Player.volume / 100
    // Lo que se ha pasado del tope (−1…1).
    property real exceso: 0
    readonly property alias pressed: area.pressed
    signal moved(real value)

    implicitWidth: 96
    implicitHeight: Theme.hit
    activeFocusOnTab: true

    Accessible.role: Accessible.Slider
    Accessible.name: Theme.t("Volumen")
    Keys.onLeftPressed: root.moved(Math.max(0, root.value - 0.05))
    Keys.onRightPressed: root.moved(Math.min(1, root.value + 0.05))

    Behavior on exceso { enabled: !area.pressed && !Theme.reducedMotion; SpringAnimation { spring: Theme.springStiff; damping: 0.2; epsilon: 0.002 } }

    Rectangle {
        id: pista
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: area.containsMouse || area.pressed || root.activeFocus ? 12 : 5
        radius: height / 2
        color: Theme.controlActive
        transform: Scale {
            origin.x: root.exceso < 0 ? pista.width : 0
            origin.y: pista.height / 2
            xScale: 1 + 0.28 * Math.abs(root.exceso)
            yScale: 1 - 0.4 * Math.abs(root.exceso)
        }
        Behavior on height { enabled: !Theme.reducedMotion; SpringAnimation { spring: Theme.springStiff; damping: Theme.springDamp; epsilon: 0.1 } }

        Rectangle {
            width: Math.max(root.value > 0 ? height : 0, parent.width * root.value)
            height: parent.height
            radius: height / 2
            color: Theme.text
            gradient: Theme.prismOn ? Theme.prismGradient : null
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        preventStealing: true
        cursorShape: Qt.PointingHandCursor
        function lleva(x) {
            const u = x / root.width, fuera = u > 1 ? u - 1 : u < 0 ? u : 0
            root.exceso = Theme.reducedMotion ? 0 : Math.sign(fuera) * (1 - Math.exp(-Math.abs(fuera) * 1.6))
            root.moved(Math.max(0, Math.min(1, u)))
        }
        onPressed: mouse => lleva(mouse.x)
        onPositionChanged: mouse => { if (pressed) lleva(mouse.x) }
        onReleased: root.exceso = 0
        onCanceled: root.exceso = 0
        onWheel: wheel => root.moved(Math.max(0, Math.min(1, root.value + (wheel.angleDelta.y > 0 ? 0.04 : -0.04))))
    }
}
