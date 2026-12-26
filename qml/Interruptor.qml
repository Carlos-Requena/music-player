import QtQuick
import app.musicplayer

// Sí o no, a un clic. Encendido es blanco (o el acento, si no es lo de fábrica: `marcado`).
Item {
    id: root

    property bool on: false
    property bool marcado: false
    property string label
    signal cambia(bool on)

    implicitWidth: 52
    implicitHeight: Theme.hit
    activeFocusOnTab: true

    Accessible.role: Accessible.CheckBox
    Accessible.name: label
    Accessible.checked: on
    Accessible.onPressAction: root.cambia(!on)
    Accessible.onToggleAction: root.cambia(!on)
    Keys.onReturnPressed: root.cambia(!on)
    Keys.onSpacePressed: root.cambia(!on)

    Rectangle {
        id: carril
        anchors.centerIn: parent
        width: 42
        height: 25
        radius: height / 2
        color: root.on ? (root.marcado ? Theme.accent : Theme.text) : hover.hovered ? Theme.controlActive : Theme.control
        border.width: root.on ? 0 : 1
        border.color: root.marcado ? Theme.accent : Theme.glassBorder
        Behavior on color { ColorAnimation { duration: Theme.animFast } }

        Rectangle {
            x: root.on ? parent.width - width - 3 : 3
            anchors.verticalCenter: parent.verticalCenter
            width: 19
            height: 19
            radius: height / 2
            color: root.on ? Theme.ground : Theme.text
            scale: !Theme.reducedMotion && tap.pressed ? 0.88 : 1
            Behavior on x {
                enabled: !Theme.reducedMotion
                NumberAnimation { duration: Theme.animFast; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOutCurve }
            }
            Behavior on scale { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.animPress } }
        }

        FocusRing {
            shown: root.activeFocus
            corner: parent.radius
        }
    }

    HoverHandler {
        id: hover
        cursorShape: Qt.PointingHandCursor
    }
    TapHandler {
        id: tap
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: root.cambia(!root.on)
    }
}
