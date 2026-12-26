import QtQuick
import QtQuick.Effects
import app.musicplayer

// Hoja centrada sobre un velo: título, cerrar y el contenido que se le ponga dentro. La usan las etiquetas,
// la mezcla de artistas y las listas con reglas; `HojaPlaylist` es igual, con lo suyo.
FocusScope {
    id: root

    property bool abierta: false
    property string titulo
    property real ancho: 520
    default property alias contenido: dentro.data
    // Tiene un menú encima, que se queda con el foco.
    property bool tapada: false

    signal closed()
    // Un clic en la hoja, fuera de sus botones.
    signal pulsada()

    property real shown: abierta ? 1 : 0
    Behavior on shown {
        enabled: !Theme.reducedMotion
        NumberAnimation {
            duration: root.abierta ? Theme.animNormal : Theme.animExit
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.easeOutCurve
        }
    }
    visible: shown > 0.001
    opacity: shown

    function cierra() {
        if (!abierta)
            return
        abierta = false
        closed()
    }

    Keys.onEscapePressed: root.cierra()
    CercoFoco { hoja: root; primero: cerrar; activo: root.abierta && !root.tapada }

    Rectangle {
        anchors.fill: parent
        color: Theme.scrim
        TapHandler {
            acceptedButtons: Qt.AllButtons
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: root.cierra()
        }
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            hoverEnabled: true
            onWheel: wheel => wheel.accepted = true
        }
    }

    RectangularShadow {
        anchors.fill: panel
        offset.y: 24
        radius: panel.radius
        blur: 80
        color: Theme.shadow
    }

    Rectangle {
        id: panel
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(24, (parent.height - height) * 0.42) + (Theme.reducedMotion ? 0 : 14 * (1 - root.shown))
        width: Math.min(root.ancho, root.width - 64)
        height: Math.min(root.height - 48, cabeza.height + dentro.implicitHeight + 56)
        radius: Theme.radiusL
        color: Qt.tint(Theme.ground, Theme.glass)
        border.width: 1
        border.color: Theme.glassBorder

        TapHandler {
            acceptedButtons: Qt.AllButtons
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: root.pulsada()
        }

        Item {
            id: cabeza
            x: 24
            y: 24
            width: parent.width - 48
            height: Theme.hit
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - cerrar.width - 8
                text: root.titulo
                color: Theme.text
                font.pixelSize: Theme.fontHeading
                font.weight: Font.Bold
                elide: Text.ElideRight
            }
            IconButton {
                id: cerrar
                anchors.right: parent.right
                icon: Theme.iconClose
                iconSize: 18
                label: Theme.t("Cerrar")
                onClicked: root.cierra()
            }
        }

        // Si no cabe, se desplaza.
        Flickable {
            id: rollo
            x: 24
            y: cabeza.y + cabeza.height + 8
            width: parent.width - 48
            height: parent.height - y - 24
            contentHeight: dentro.implicitHeight
            clip: contentHeight > height
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds
            WheelScroll { view: rollo }

            Column {
                id: dentro
                width: rollo.width
                spacing: 12
            }
        }
    }
}
