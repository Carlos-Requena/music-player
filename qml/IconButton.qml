import QtQuick
import app.musicplayer

// Botón de icono con área táctil de 44 px, foco por teclado y nombre accesible.
Item {
    id: root

    property string icon
    property string label
    property bool filled: false
    property bool active: false
    property bool solid: false
    property real iconSize: 20
    // Enseña `label` al dejar el ratón encima (`Rotulo`).
    property bool conRotulo: true
    property color background: active ? Theme.text : (solid || hover.hovered ? Theme.control : "transparent")
    property color foreground: active ? Theme.ground : Theme.text

    signal clicked()

    function rotula(si) {
        const rotulo = Window.window && Window.window.rotulo
        if (rotulo)
            si && conRotulo && label !== "" ? rotulo.entra(root, label) : rotulo.sale(root)
    }
    onLabelChanged: if (hover.hovered && Window.window && Window.window.rotulo) Window.window.rotulo.cambia(root, label)
    onVisibleChanged: if (!visible && hover.hovered) rotula(false)
    Component.onDestruction: if (hover.hovered) rotula(false)

    implicitWidth: Theme.hit
    implicitHeight: Theme.hit
    activeFocusOnTab: true
    scale: !Theme.reducedMotion && tap.pressed ? Theme.pressScale : 1

    Behavior on scale {
        enabled: !Theme.reducedMotion
        NumberAnimation {
            duration: Theme.animPress
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.easeOutCurve
        }
    }

    Behavior on foreground { ColorAnimation { duration: Theme.animFast } }

    Accessible.role: Accessible.Button
    Accessible.name: label
    Accessible.onPressAction: root.clicked()

    Keys.onReturnPressed: root.clicked()
    Keys.onEnterPressed: root.clicked()

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: root.background

        Behavior on color { ColorAnimation { duration: Theme.animFast } }
    }

    FocusRing {
        shown: root.activeFocus
        corner: height / 2
    }

    Icon {
        anchors.centerIn: parent
        path: root.icon
        filled: root.filled
        size: root.iconSize
        color: root.foreground
    }

    HoverHandler {
        id: hover
        cursorShape: Qt.PointingHandCursor
        onHoveredChanged: root.rotula(hovered)
    }

    // Agarre exclusivo al pulsar: el clic no llega a lo que haya debajo (sin esto, cerrar
    // «Sonando» con su flecha pulsaba también el botón de opciones, en el mismo sitio).
    TapHandler {
        id: tap
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onPressedChanged: if (pressed) root.rotula(false)
        onTapped: root.clicked()
    }
}
