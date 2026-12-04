import QtQuick
import app.musicplayer

// Botón con texto en píldora; `primary` lo rellena de blanco.
Item {
    id: root

    property string text
    property string icon: ""
    property bool primary: false

    signal clicked()

    implicitWidth: row.implicitWidth + 40
    implicitHeight: Theme.hit
    opacity: enabled ? 1 : 0.45
    activeFocusOnTab: true
    scale: !Theme.reducedMotion && tap.pressed && enabled ? Theme.pressScale : 1

    Behavior on scale {
        enabled: !Theme.reducedMotion
        NumberAnimation {
            duration: Theme.animPress
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.easeOutCurve
        }
    }

    Accessible.role: Accessible.Button
    Accessible.name: text
    Accessible.onPressAction: if (enabled) root.clicked()
    Keys.onReturnPressed: if (enabled) root.clicked()

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: root.primary ? Theme.text : (hover.hovered ? Theme.controlActive : Theme.control)

        Behavior on color { ColorAnimation { duration: Theme.animFast } }
    }

    // M8: al soltar, un destello prismático dentro de la píldora (nada con movimiento reducido).
    Rectangle {
        id: flash
        anchors.fill: parent
        radius: height / 2
        gradient: Theme.prismGradient
        opacity: 0
        visible: opacity > 0.001
    }
    SequentialAnimation {
        id: flashAnim
        NumberAnimation { target: flash; property: "opacity"; to: 0.4; duration: Theme.animPress; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOutCurve }
        NumberAnimation { target: flash; property: "opacity"; to: 0; duration: Theme.animNormal; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOutCurve }
    }

    FocusRing {
        shown: root.activeFocus
        corner: height / 2
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 8

        Icon {
            visible: root.icon !== ""
            anchors.verticalCenter: parent.verticalCenter
            path: root.icon
            filled: root.icon === Theme.iconPlay
            size: 18
            color: root.primary ? Theme.ground : Theme.text
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            color: root.primary ? Theme.ground : Theme.text
            font.pixelSize: Theme.fontBase
            font.weight: Font.DemiBold
        }
    }

    HoverHandler {
        id: hover
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        id: tap
        enabled: root.enabled
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: {
            if (Theme.prismOn && !Theme.reducedMotion)
                flashAnim.restart()
            root.clicked()
        }
    }
}
