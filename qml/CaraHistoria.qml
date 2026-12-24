import QtQuick
import app.musicplayer

// Carátula de algo de la Historia. Lo importado puede no traerla: entonces, una placa del color que le
// toca por su nombre con sus iniciales.
Item {
    id: root

    // Con `title`, `artist` y `thumb`.
    property var pista: null
    property int pixels: 120
    property bool redonda: false
    property bool load: true
    readonly property int pixeles: pixels
    readonly property string thumb: Catalog.cara(pista)
    readonly property real radio: redonda ? height / 2 : Theme.coverRadius(height)

    Rectangle {
        id: placa
        readonly property color tono: Catalog.colorDe(root.pista)
        visible: root.thumb === ""
        anchors.fill: parent
        radius: root.radio
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.lighter(placa.tono, 1.2) }
            GradientStop { position: 1; color: Qt.darker(placa.tono, 1.6) }
        }
        Text {
            anchors.centerIn: parent
            readonly property string nombre: root.pista ? (root.pista.artist || root.pista.title || "").trim() : ""
            readonly property var partes: nombre.split(/\s+/)
            text: (partes.length > 1 ? partes[0].charAt(0) + partes[1].charAt(0) : nombre.slice(0, 2)).toUpperCase()
            color: Theme.text
            font.pixelSize: root.height > 90 ? Theme.fontTitle : root.height > 50 ? Theme.fontHeading : Theme.fontMini
            font.weight: Font.Bold
        }
    }
    Cover {
        visible: root.thumb !== ""
        anchors.fill: parent
        thumb: root.thumb
        pixels: root.pixels
        radius: root.radio
        load: root.load && root.thumb !== ""
    }
}
