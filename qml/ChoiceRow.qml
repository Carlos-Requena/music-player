import QtQuick
import app.musicplayer

// Una de varias en columna, con su marca: las salidas de audio, los modelos de auriculares, las etiquetas
// de una canción y los artistas de una mezcla. `medias`: solo la tienen algunas de las elegidas.
Item {
    id: choice
    property string text
    property string detail
    property bool chosen: false
    property bool medias: false
    // Sitio a la derecha para botones de quien la usa.
    property real rightInset: 0
    readonly property bool hovered: choiceHover.hovered
    property real indent: 0
    signal picked()

    width: parent ? parent.width : 0
    height: Theme.hit
    activeFocusOnTab: true

    Accessible.role: Accessible.RadioButton
    Accessible.name: detail === "" ? text : text + ", " + detail
    Accessible.checked: chosen
    Accessible.onPressAction: picked()
    Keys.onReturnPressed: picked()
    Keys.onSpacePressed: picked()

    Rectangle {
        anchors.fill: parent
        radius: Theme.radiusS
        color: choiceHover.hovered ? Theme.control : "transparent"
        Behavior on color { ColorAnimation { duration: Theme.animFast } }

        FocusRing {
            shown: choice.activeFocus
            corner: parent.radius
        }
    }

    Icon {
        x: 12 + choice.indent
        anchors.verticalCenter: parent.verticalCenter
        visible: choice.chosen || choice.medias
        opacity: choice.medias ? 0.4 : 1
        path: Theme.iconCheck
        size: 16
        color: Theme.accent
    }

    Text {
        id: choiceText
        x: 40 + choice.indent
        width: Math.min(implicitWidth, parent.width - x - 12 - choice.rightInset)
        anchors.verticalCenter: parent.verticalCenter
        text: choice.text
        color: Theme.text
        font.pixelSize: Theme.fontBase
        elide: Text.ElideRight
    }

    Text {
        anchors.left: choiceText.right
        anchors.leftMargin: 12
        anchors.right: parent.right
        anchors.rightMargin: 12 + choice.rightInset
        anchors.verticalCenter: parent.verticalCenter
        horizontalAlignment: Text.AlignRight
        text: choice.detail
        color: Theme.textMuted
        font.pixelSize: Theme.fontSmall
        elide: Text.ElideRight
    }

    HoverHandler {
        id: choiceHover
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: choice.picked()
    }
}
