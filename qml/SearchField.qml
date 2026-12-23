import QtQuick
import app.musicplayer

// Campo de búsqueda en píldora de vidrio.
Glass {
    id: root

    readonly property bool editing: input.activeFocus

    signal submitted(string query)
    signal dismissed()
    // Con la cápsula es un botón: abre la paleta (`Paleta`).
    property bool boton: false
    signal requested()

    function edit() {
        if (boton) {
            requested()
            return
        }
        input.forceActiveFocus()
        input.selectAll()
    }

    implicitHeight: Theme.hit
    radius: height / 2

    Icon {
        x: 14
        anchors.verticalCenter: parent.verticalCenter
        path: Theme.iconSearch
        size: 18
        color: Theme.textMuted
    }

    TextInput {
        id: input
        enabled: !root.boton
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 42
        anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        color: Theme.text
        font.pixelSize: Theme.fontBase
        clip: true
        selectByMouse: true
        selectionColor: Theme.controlActive
        activeFocusOnTab: true

        Accessible.name: Theme.t("Buscar")

        onAccepted: root.submitted(text)
        Keys.onEscapePressed: root.dismissed()

        Text {
            anchors.fill: parent
            visible: input.text === ""
            text: Theme.t("Buscar")
            color: Theme.textMuted
            font: input.font
            verticalAlignment: Text.AlignVCenter
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: "transparent"
        border.width: input.activeFocus && !Theme.prismOn ? 2 : 0
        border.color: Theme.text
    }

    // M9: con el prisma, el foco del campo es un filo iridiscente (más vivo al escribir).
    Prisma {
        visible: input.activeFocus && Theme.prismOn
        anchors.fill: parent
        radius: root.radius
        lineWidth: input.text === "" ? 1.5 : 2
        opacity: input.text === "" ? 0.75 : 1
    }

    HoverHandler { cursorShape: root.boton ? Qt.PointingHandCursor : Qt.IBeamCursor }
    Accessible.role: Accessible.Button
    Accessible.name: Theme.t("Buscar")
    Accessible.onPressAction: root.edit()

    TapHandler {
        onTapped: root.edit()
    }
}
