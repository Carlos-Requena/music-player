import QtQuick
import QtQuick.Effects
import app.musicplayer

// Carátula viva de «Vuelo» (ADR-33): se inclina hacia el ratón con un reflejo que lo sigue, lleva el
// nombre dentro (así la inclinación nunca lo tapa), sus vecinas se hunden con la onda del clic
// (`Rebote`) y al acercarse a un borde de la lista se aleja (`hundida`). En reposo, quieta.
Item {
    id: root

    property string thumb: ""
    property string titulo: ""
    property string subtitulo: ""
    // De una canción: enseña su descarga.
    property string videoId: ""
    property real corner: Theme.coverRadius(width)
    property int pixels: 320
    property bool cargar: true
    // La elegida: aro blanco, prisma y `crece`.
    property bool elegida: false
    property real crece: Theme.chosenScale
    // 0 en su sitio … 1 hundida en el borde de la lista.
    property real hundida: 0
    // Nombre siempre a la vista y en grande (la protagonista de Inicio).
    property bool protagonista: false
    property bool conPlaca: true

    readonly property bool encima: sobre.hovered
    // Una de varias elegidas (`Seleccion`).
    property bool marcada: false
    readonly property int teclas: toque.point.modifiers
    readonly property bool lit: encima && Theme.hoverGlow
    // Lo que sale volando al elegirla.
    readonly property alias cara: cuerpo

    signal hinted(bool on)
    signal tapped(int cuenta)
    signal doubleTapped()
    signal menuRequested(point donde)

    z: elegida ? 3 : encima ? 2 : 1
    opacity: 1 - 0.75 * hundida
    scale: (!Theme.reducedMotion && toque.pressed ? Theme.pressScale : 1) * (elegida ? crece : encima ? Theme.litScale : 1)
    Behavior on scale { enabled: !Theme.reducedMotion; SpringAnimation { spring: Theme.springStiff; damping: Theme.springDamp; epsilon: 0.001 } }

    // Hacia dónde está el ratón dentro de ella (-0,5 … 0,5), suavizado.
    property real mx: encima && Theme.bend > 0 && width > 0 ? Math.max(-0.5, Math.min(0.5, sobre.point.position.x / width - 0.5)) : 0
    property real my: encima && Theme.bend > 0 && height > 0 ? Math.max(-0.5, Math.min(0.5, sobre.point.position.y / height - 0.5)) : 0
    Behavior on mx { SmoothedAnimation { velocity: -1; duration: 240 } }
    Behavior on my { SmoothedAnimation { velocity: -1; duration: 240 } }
    // Grados de punta a punta: 14 con «Muy suave», 24 con «Marcada».
    readonly property real giro: Theme.bend > 0 ? 9 + 15 * Theme.bend : 0

    Rebote { id: rebote }

    Item {
        id: cuerpo
        readonly property int pixeles: root.pixels
        anchors.fill: parent
        transform: Matrix4x4 {
            matrix: Theme.plane(root.width, root.height, -root.my * root.giro, root.mx * root.giro,
                                rebote.valor * root.width * 0.42 - root.hundida * 150, 900)
        }

        // Halo del color de la carátula y sonda: solo en la que está bajo el ratón.
        Loader {
            id: halo
            anchors.fill: parent
            property real fuerza: root.lit ? 0.7 : 0
            Behavior on fuerza { NumberAnimation { duration: Theme.animFast } }
            active: root.lit || fuerza > 0.001
            readonly property color luz: item ? Theme.glow(item.tint) : Theme.text
            sourceComponent: Item {
                property alias tint: sonda.tint
                RectangularShadow {
                    anchors.fill: parent
                    radius: root.corner
                    blur: 40
                    spread: 3
                    offset.y: 6
                    color: halo.luz
                    opacity: halo.fuerza
                }
                TintProbe {
                    id: sonda
                    anchors.centerIn: parent
                    thumb: root.thumb
                }
            }
        }

        Cover {
            id: imagen
            anchors.fill: parent
            radius: root.corner
            thumb: root.thumb
            pixels: root.pixels
            load: root.cargar
            onReadyChanged: if (ready) Tintes.pide(root.thumb)
        }

        Descarga {
            anchors.fill: parent
            cover: imagen
            videoId: root.videoId
        }

        Rectangle {
            anchors.fill: parent
            radius: root.corner
            color: "black" // fijo: velo de las que no están elegidas
            opacity: root.elegida || root.encima || root.protagonista ? 0 : 0.2
            visible: opacity > 0.001
            Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
        }

        // Reflejo: una luz que va con el ratón y el borde del color de la carátula.
        Rectangle {
            anchors.fill: parent
            radius: root.corner
            opacity: root.lit ? 1 : 0
            visible: opacity > 0.001
            Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: Math.max(0, root.mx + 0.1); color: Qt.rgba(1, 1, 1, 0) }
                GradientStop { position: root.mx + 0.5; color: Qt.rgba(1, 1, 1, 0.13 - root.my * 0.12) }
                GradientStop { position: Math.min(1, root.mx + 0.9); color: Qt.rgba(1, 1, 1, 0) }
            }
            border.width: root.elegida ? 0 : 1.5
            border.color: Qt.rgba(halo.luz.r, halo.luz.g, halo.luz.b, 0.85)
        }

        // El nombre, dentro de la carátula.
        Rectangle {
            id: placa
            readonly property bool vista: root.conPlaca && (root.elegida || root.encima || root.protagonista)
            readonly property bool redonda: root.corner >= root.width / 2 - 1
            readonly property real aire: root.protagonista ? 14 : 8
            anchors.bottom: parent.bottom
            anchors.bottomMargin: aire + (redonda ? parent.height * 0.1 : 0)
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width - 2 * aire - (redonda ? parent.width * 0.24 : 0)
            height: nombres.implicitHeight + (root.protagonista ? 24 : 14)
            radius: Math.max(4, Math.min(Theme.radiusM, root.corner - 4)) // fijo: sigue a la carátula
            color: Qt.rgba(Theme.ground.r, Theme.ground.g, Theme.ground.b, 0.84)
            opacity: vista ? 1 : 0
            visible: opacity > 0.01
            transform: Translate {
                y: placa.vista ? 0 : 10
                Behavior on y { enabled: !Theme.reducedMotion; SpringAnimation { spring: Theme.springStiff; damping: Theme.springDamp; epsilon: 0.1 } }
            }
            Behavior on opacity { NumberAnimation { duration: Theme.animFast } }

            Column {
                id: nombres
                anchors.verticalCenter: parent.verticalCenter
                x: root.protagonista ? 16 : 10
                width: parent.width - 2 * x
                spacing: 1
                Text {
                    width: parent.width
                    text: root.titulo
                    color: Theme.text
                    font.pixelSize: root.protagonista ? Theme.fontTitle : Theme.fontSmall
                    font.weight: root.protagonista ? Font.Bold : Font.DemiBold
                    font.letterSpacing: root.protagonista ? Theme.displaySpacing : 0
                    horizontalAlignment: placa.redonda ? Text.AlignHCenter : Text.AlignLeft
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
                Text {
                    width: parent.width
                    visible: text !== ""
                    text: root.subtitulo
                    color: Theme.textMuted
                    font.pixelSize: root.protagonista ? Theme.fontBase : Theme.fontLabel
                    horizontalAlignment: placa.redonda ? Text.AlignHCenter : Text.AlignLeft
                    elide: Text.ElideRight
                }
            }
        }

        Rectangle {
            visible: root.marcada
            anchors.fill: parent
            radius: root.corner
            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.28)
            border.width: 3
            border.color: Theme.accent
            Rectangle {
                x: 8
                y: 8
                width: 30
                height: 30
                radius: height / 2
                color: Theme.text
                Icon { anchors.centerIn: parent; path: Theme.iconCheck; size: 18; color: Theme.ground }
            }
        }

        // Aro de la elegida y, por fuera, el halo prismático.
        Rectangle {
            id: aro
            anchors.fill: parent
            anchors.margins: -Theme.ringGap
            radius: root.corner + Theme.ringGap
            color: "transparent"
            border.width: Theme.cursorWidth
            border.color: Theme.text
            opacity: root.elegida ? 1 : 0
            visible: opacity > 0.001
            Behavior on opacity { NumberAnimation { duration: Theme.animFast } }

            Loader {
                active: Theme.prismOn && aro.visible
                anchors.fill: parent
                anchors.margins: -Theme.ringGap
                sourceComponent: Prisma { radius: aro.radius + Theme.ringGap; lineWidth: 2; opacity: 0.9 }
            }
        }
    }

    Accessible.role: Accessible.Button
    Accessible.name: subtitulo !== "" ? titulo + ", " + subtitulo : titulo

    HoverHandler {
        id: sobre
        cursorShape: Qt.PointingHandCursor
        onHoveredChanged: root.hinted(hovered)
    }
    TapHandler {
        acceptedButtons: Qt.RightButton
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: punto => root.menuRequested(punto.scenePosition)
    }
    TapHandler {
        id: toque
        onTapped: {
            Onda.lanzar(root)
            root.tapped(tapCount)
        }
        onDoubleTapped: root.doubleTapped()
    }
}
