import QtQuick
import app.musicplayer

// Canción de un álbum o una lista abiertos, en la disposición «Lista» (ADR-33): número o carátula,
// título, artista y duración. La lista está quieta; bajo el ratón la fila sale un poco hacia ti y las
// de su columna se apartan (`aparta`, px). El fondo que la acompaña lo pone quien la usa.
Item {
    id: root

    property var track: null
    property int number: 0
    property bool conCaratula: false
    property bool conArtista: true
    property bool chosen: false
    property bool playing: false
    property real aparta: 0
    readonly property bool encima: sobre.hovered
    // Una de varias elegidas (`Seleccion`), y si se está arrastrando para cambiarla de sitio.
    property bool marcada: false
    property bool levantada: false

    // Clic con ⌘, Ctrl o Mayús: la selección, si la hay, se lo queda (`true`).
    property var conTeclas: null
    signal menuRequested(point donde)
    signal selected()
    signal activated()
    signal entered(bool on)

    implicitHeight: conCaratula ? 58 : 52
    z: levantada ? 3 : encima ? 2 : 1
    opacity: levantada ? 0.35 : 1

    property real sale: encima ? 1 : 0
    Behavior on sale { enabled: !Theme.reducedMotion; SpringAnimation { spring: Theme.springStiff; damping: Theme.springDamp; epsilon: 0.004 } }

    Accessible.role: Accessible.Button
    Accessible.name: (track ? track.title : "") + (track && track.artist ? ", " + track.artist : "")
    Accessible.onPressAction: root.activated()

    Rebote { id: rebote }

    Item {
        id: cuerpo
        width: parent.width
        height: parent.height
        y: root.aparta
        transformOrigin: Item.Left
        scale: (!Theme.reducedMotion && toque.pressed ? Theme.pressScale : 1) * (1 + 0.022 * root.sale + 0.05 * rebote.valor)

        // Elegida con el teclado o sonando.
        Rectangle {
            anchors.fill: parent
            radius: Theme.radiusM
            color: root.marcada ? Theme.controlActive : root.playing ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.13) : "transparent"
            border.width: root.chosen ? 1.5 : 0
            border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.5)
        }

        // Mientras baja, la fila se llena; guardada, lleva su marca junto a la duración.
        readonly property string id: root.track ? root.track.videoId || "" : ""
        readonly property bool guardada: id !== "" && Catalog.descargadas[id] === true
        readonly property bool espera: id !== "" && Catalog.pendientes[id] === true
        Rectangle {
            visible: cuerpo.espera
            height: parent.height
            width: Math.max(height, parent.width * (Descargas.activa === cuerpo.id ? Descargas.progreso : 0))
            radius: Theme.radiusM
            color: Theme.control
            opacity: Descargas.activa === cuerpo.id ? 1 : 0
            Behavior on width { enabled: !Theme.reducedMotion; SmoothedAnimation { velocity: -1; duration: 240 } }
        }
        Icon {
            id: marca
            anchors.right: tiempo.left
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            visible: cuerpo.guardada || cuerpo.espera
            path: Theme.iconDownload
            size: 15
            color: cuerpo.guardada ? Theme.textMuted : Theme.textFaint
            opacity: cuerpo.guardada ? 1 : 0.5
        }

        Item {
            id: hueco
            x: 10
            width: root.conCaratula ? 42 : 28
            height: 42
            anchors.verticalCenter: parent.verticalCenter

            Cover {
                id: caratula
                readonly property int pixeles: 120
                visible: root.conCaratula
                anchors.fill: parent
                pixels: pixeles
                radius: Theme.radiusS
                load: root.conCaratula
                thumb: root.track ? root.track.thumb || "" : ""
            }
            Descarga {
                anchors.fill: parent
                visible: root.conCaratula
                cover: root.conCaratula ? caratula : null
                videoId: root.track ? root.track.videoId || "" : ""
                conMarca: false
                soloActiva: true
            }
            Rectangle {
                anchors.fill: parent
                visible: root.conCaratula && root.playing
                radius: Theme.radiusS
                color: Qt.rgba(0, 0, 0, 0.5)
            }
            // Elegida: la marca va sobre la carátula o el número.
            Rectangle {
                anchors.centerIn: parent
                width: 26
                height: 26
                radius: height / 2
                visible: root.marcada
                z: 2
                color: Theme.text
                Icon { anchors.centerIn: parent; path: Theme.iconCheck; size: 16; color: Theme.ground }
            }
            Text {
                anchors.centerIn: parent
                visible: !root.conCaratula && !root.playing
                text: root.number
                color: root.encima || root.chosen ? Theme.text : Theme.textFaint
                font.pixelSize: Theme.fontBase
                font.weight: Font.DemiBold
                font.features: ({ "tnum": 1 })
            }
            Row {
                anchors.centerIn: parent
                visible: root.playing
                spacing: 3
                Repeater {
                    model: [0.55, 1, 0.75]
                    Rectangle {
                        required property real modelData
                        required property int index
                        anchors.bottom: parent.bottom
                        width: 3
                        height: 15 * modelData
                        radius: width / 2
                        color: Theme.prismOn ? Theme.prismAt(index / 2) : Theme.accent
                    }
                }
            }
        }

        Column {
            anchors.left: hueco.right
            anchors.leftMargin: 12
            anchors.right: marca.visible ? marca.left : tiempo.left
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Text {
                width: parent.width
                text: root.track ? root.track.title : ""
                color: root.playing ? Theme.accent : Theme.text
                font.pixelSize: Theme.fontBase
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            Text {
                width: parent.width
                visible: root.conArtista && text !== ""
                text: root.track ? root.track.artist || "" : ""
                color: Theme.textMuted
                font.pixelSize: Theme.fontSmall
                elide: Text.ElideRight
            }
        }

        Text {
            id: tiempo
            anchors.right: parent.right
            anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            text: root.track && root.track.duration > 0 ? Theme.mmss(root.track.duration) : ""
            color: Theme.textFaint
            font.pixelSize: Theme.fontSmall
            font.features: ({ "tnum": 1 })
        }
    }

    HoverHandler {
        id: sobre
        cursorShape: Qt.PointingHandCursor
        onHoveredChanged: root.entered(hovered)
    }
    TapHandler {
        acceptedButtons: Qt.RightButton
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: punto => root.menuRequested(punto.scenePosition)
    }
    // Un clic elige o hace sonar según la opción `clic`; el doble, siempre suena.
    TapHandler {
        id: toque
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: {
            if (root.conTeclas && root.conTeclas(toque.point.modifiers))
                return
            Onda.lanzar(root, 0.6)
            root.selected()
            if (Theme.singleClick && tapCount === 1) {
                root.despega()
                root.activated()
            }
        }
        onDoubleTapped: if (!Theme.singleClick && toque.point.modifiers === Qt.NoModifier) {
            root.despega()
            root.activated()
        }
    }
    // La carátula de la fila vuela a la cápsula.
    function despega() {
        if (conCaratula)
            root.Window.window.despega(caratula)
    }
}
