import QtQuick
import app.musicplayer

// Deslizador horizontal: `value` va de 0 a 1 y `moved` avisa al arrastrar o pulsar.
Item {
    id: root

    property real value: 0
    property string label
    property color fill: Theme.accent
    // Relleno con el degradado prismático (`Theme.prismGradient`) en vez de `fill`.
    property bool prism: false
    // Lo que mueve cada flecha del teclado (0–1).
    property real stepSize: 0.05

    signal moved(real value)

    // Parte rellena tal como se dibuja, en píxeles enteros: la posición de la canción cambia diez
    // veces por segundo y, mientras no avance un píxel, la barra no cambia y no se redibuja.
    readonly property real drawn: width > 0 ? Math.round(Math.max(0, Math.min(1, value)) * width) / width : 0

    implicitHeight: 20
    activeFocusOnTab: true

    Accessible.role: Accessible.Slider
    Accessible.name: label

    Keys.onLeftPressed: root.moved(Math.max(0, root.value - root.stepSize))
    Keys.onRightPressed: root.moved(Math.min(1, root.value + root.stepSize))

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: 4
        radius: height / 2
        color: Qt.rgba(1, 1, 1, 0.22)

        Rectangle {
            width: parent.width * root.drawn
            height: parent.height
            radius: height / 2
            color: root.fill
            gradient: root.prism ? Theme.prismGradient : null
        }
    }

    Rectangle {
        x: root.width * root.drawn - width / 2
        anchors.verticalCenter: parent.verticalCenter
        width: 12
        height: 12
        radius: width / 2
        color: Theme.text
        scale: !Theme.reducedMotion && (area.containsMouse || area.pressed || root.activeFocus) ? 1.25 : 1

        Behavior on scale {
            enabled: !Theme.reducedMotion
            NumberAnimation {
                duration: Theme.animPress
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.easeOutCurve
            }
        }

        FocusRing {
            shown: root.activeFocus
            corner: width / 2
        }

        // M11: aro prismático alrededor del tirador al arrastrar (con el prisma activo).
        Prisma {
            visible: Theme.prismOn && area.pressed
            anchors.fill: parent
            anchors.margins: -3
            radius: width / 2
            lineWidth: 2
            conical: true
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        anchors.margins: -8
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor

        function report(mouse) {
            root.moved(Math.max(0, Math.min(1, (mouse.x - 8) / root.width)))
        }

        onPressed: mouse => report(mouse)
        onPositionChanged: mouse => { if (pressed) report(mouse) }
    }
}
