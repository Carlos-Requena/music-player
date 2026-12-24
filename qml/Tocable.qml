import QtQuick
import app.musicplayer

// Hace pulsable una canción, un artista o un álbum de la Historia. Se pone como primer hijo de la fila o
// la tarjeta, que la llena: un clic la hace sonar (o abre el artista o el álbum) y el derecho abre el
// menú de la canción. Pinta el fondo bajo el ratón y, si se le da la carátula, un ▸ sobre ella. Los
// botones propios de la fila van encima y se quedan su clic.
Item {
    id: root

    // `title`, `artist`, `album`, `videoId` y `thumb` de lo que representa. Sin `videoId` (una escucha
    // importada) se busca por su nombre.
    property var pista: null
    property string que: "song"
    property real radio: Theme.radiusS
    property Item caratula: null
    property bool fondo: true
    readonly property bool encima: sobre.hovered && enabled
    readonly property alias pulsado: toque.pressed
    readonly property string nombre: !pista ? "" : (que === "artist" ? pista.artist : que === "album" ? pista.album : pista.title) || ""
    // Lo que suena ahora mismo.
    readonly property bool suena: que === "song" && nombre !== "" && Player.title === nombre && Player.artist === pista.artist

    // Justo antes de abrirlo.
    signal abierto()

    function abre() {
        abierto()
        root.Window.window.abreDeHistoria(pista, que, caratula)
    }

    anchors.fill: parent
    enabled: nombre !== ""
    activeFocusOnTab: enabled

    Accessible.role: Accessible.Button
    Accessible.name: (que === "song" ? Theme.tf("Reproducir «{0}»", nombre) : Theme.tf("Abrir «{0}»", nombre))
    Accessible.ignored: !enabled
    Accessible.onPressAction: abre()
    Keys.onReturnPressed: abre()
    Keys.onEnterPressed: abre()

    Rectangle {
        anchors.fill: parent
        visible: root.fondo
        radius: root.radio
        color: root.suena ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.13)
             : root.pulsado ? Theme.controlActive : root.encima ? Theme.control : "transparent"
        Behavior on color { ColorAnimation { duration: Theme.animFast } }
    }
    FocusRing {
        shown: root.activeFocus
        corner: root.radio
    }

    // Sobre la carátula: qué pasa si pulsas.
    Rectangle {
        parent: root.caratula || root
        anchors.fill: parent
        z: 5
        visible: root.caratula !== null && opacity > 0.01
        opacity: root.encima || root.suena ? 1 : 0
        radius: root.que === "artist" ? height / 2 : Theme.coverRadius(height)
        color: Qt.rgba(0, 0, 0, 0.5)
        Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
        Icon {
            anchors.centerIn: parent
            path: root.que === "song" ? Theme.iconPlay : Theme.iconForward
            filled: root.que === "song"
            size: Math.max(14, Math.min(26, parent.height * 0.42))
            color: root.suena ? Theme.accent : "white" // fijo: sobre el velo oscuro
        }
    }

    HoverHandler {
        id: sobre
        cursorShape: Qt.PointingHandCursor
    }
    TapHandler {
        id: toque
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: root.abre()
    }
    TapHandler {
        acceptedButtons: Qt.RightButton
        gesturePolicy: TapHandler.ReleaseWithinBounds
        enabled: root.que === "song" || root.que === "artist"
        // El menú necesita su `videoId`; sin él, y en un artista, va directo a su ficha.
        onTapped: punto => {
            const ventana = root.Window.window
            if (root.que === "song" && root.pista.videoId)
                ventana.openMenu(ventana.cancionDe(root.pista), punto.scenePosition)
            else
                ventana.abreFicha(root.que, root.pista)
        }
    }
}
