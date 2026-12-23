import QtQuick
import app.musicplayer

// El disco que asoma por detrás de una carátula (Mesa de luz, álbum abierto; ADR-33). Gira solo
// mientras `gira` (el ratón encima de la carátula): en reposo no pinta nada.
Item {
    id: root

    property color tint: Theme.neutralTint
    property bool gira: false

    Item {
        id: plato
        anchors.fill: parent

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: "#0B0C10" // fijo: vinilo
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.14)
        }
        Repeater {
            model: 5
            Rectangle {
                required property int index
                anchors.centerIn: parent
                width: root.width * (0.93 - index * 0.115)
                height: width
                radius: height / 2
                color: "transparent"
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.055)
            }
        }
        // Brillo de los surcos: dos cuñas de luz enfrentadas, que son lo que se ve girar.
        Repeater {
            model: 2
            Rectangle {
                required property int index
                anchors.centerIn: parent
                width: root.width * 0.94
                height: 1.5
                rotation: 38 + index * 9
                antialiasing: true
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0) }
                    GradientStop { position: 0.16; color: Qt.rgba(1, 1, 1, 0.28) }
                    GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0) }
                    GradientStop { position: 0.84; color: Qt.rgba(1, 1, 1, 0.28) }
                    GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0) }
                }
            }
        }
        Rectangle {
            anchors.centerIn: parent
            width: root.width * 0.34
            height: width
            radius: height / 2
            color: root.tint
            Rectangle {
                anchors.centerIn: parent
                width: root.width * 0.035
                height: width
                radius: height / 2
                color: "#0B0C10" // fijo: agujero del vinilo
            }
        }
    }

    FrameAnimation {
        running: root.gira && root.visible && !Theme.reducedMotion
        onTriggered: plato.rotation = (plato.rotation + frameTime * 200) % 360
    }
}
