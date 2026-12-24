import QtQuick
import app.musicplayer

// Burbuja al buscar un punto de la canción: el tiempo y, si hay letra sincronizada, el verso que
// suena ahí. `centro` y `base` son el punto sobre el que se pone, en coordenadas de su padre.
Rectangle {
    id: root

    property real segundos: 0
    property bool visto: false
    property string texto: ""
    property real centro: 0
    property real base: 0
    readonly property string verso: {
        if (!visto || texto !== "" || Catalog.lyrics.length === 0)
            return ""
        const at = Catalog.lineAt(segundos - Catalog.lyricsDelay)
        return at >= 0 ? Catalog.lyrics[at].text : ""
    }

    x: Math.max(8, Math.min(parent.width - width - 8, centro - width / 2))
    y: base - height
    width: columna.width + 24
    height: columna.height + 12
    radius: Theme.radiusM
    color: Theme.text
    opacity: visto ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: Theme.animPress } }

    Column {
        id: columna
        anchors.centerIn: parent
        width: Math.min(396, Math.max(tiempo.implicitWidth, root.verso !== "" ? linea.implicitWidth : 0))
        Text {
            id: tiempo
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.texto !== "" ? root.texto : Theme.mmss(root.segundos)
            color: Theme.ground
            font.pixelSize: Theme.fontSmall
            font.weight: Font.DemiBold
            font.features: ({ "tnum": 1 })
        }
        Text {
            id: linea
            visible: root.verso !== ""
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: root.verso
            color: Theme.ground
            opacity: 0.72
            font.pixelSize: Theme.fontLabel
            elide: Text.ElideRight
        }
    }
}
