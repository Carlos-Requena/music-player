import QtQuick
import QtQuick.Window
import app.musicplayer

// Mini reproductor: ventana pequeña, siempre encima y sin marco. Mientras está abierto la
// ventana principal se oculta y libera su memoria gráfica.
Window {
    id: mini

    // Al volver de oculta o minimizada, recrea los iconos (ver `Theme.renderEpoch`).
    property bool wasAway: false
    onVisibilityChanged: state => {
        if (state === Window.Hidden || state === Window.Minimized)
            wasAway = true
        else if (wasAway) {
            wasAway = false
            Theme.renderEpoch++
        }
    }

    signal restore()

    width: 400
    height: 112
    flags: Qt.Window | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
    color: "transparent"
    title: Theme.t("Mini reproductor")

    Rectangle {
        id: card
        anchors.fill: parent
        radius: Theme.radiusL
        color: Theme.glassStrong
        border.width: 1
        border.color: Theme.glassBorder

        // Fondo opaco bajo el vidrio: el escritorio no se puede desenfocar.
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: Theme.ground
            z: -1
        }

        // Arrastrar desde cualquier zona libre mueve la ventana.
        DragHandler {
            target: null
            onActiveChanged: if (active) mini.startSystemMove()
        }

        Cover {
            id: art
            x: 14
            anchors.verticalCenter: parent.verticalCenter
            width: 80
            height: 80
            radius: Theme.coverRadius(width)
            thumb: Player.thumb
            pixels: 160
        }

        Column {
            anchors.left: art.right
            anchors.leftMargin: 14
            anchors.right: parent.right
            anchors.rightMargin: 14
            y: 16
            spacing: 2

            Text {
                width: parent.width - 36
                text: Player.title !== "" ? Player.title : Theme.t("Nada sonando")
                color: Theme.text
                font.pixelSize: Theme.fontBase
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            Text {
                width: parent.width - 36
                text: Player.artist
                color: Theme.textMuted
                font.pixelSize: Theme.fontSmall
                elide: Text.ElideRight
            }

            Row {
                spacing: 2

                IconButton {
                    icon: Theme.iconPrevious
                    label: Theme.t("Anterior")
                    filled: true
                    iconSize: 18
                    onClicked: Player.previous()
                }

                IconButton {
                    icon: Player.playing ? Theme.iconPause : Theme.iconPlay
                    label: Player.playing ? Theme.t("Pausa") : Theme.t("Reproducir")
                    filled: true
                    active: true
                    iconSize: 18
                    onClicked: Player.toggle()
                }

                IconButton {
                    icon: Theme.iconNext
                    label: Theme.t("Siguiente")
                    filled: true
                    iconSize: 18
                    onClicked: Player.next()
                }
            }
        }

        // S14: en pausa, la llama del decorado (zona «mini») en el hueco a la derecha de los
        // botones, como una vela mientras esperas.
        Decorado {
            x: 250
            y: 8
            width: parent.width - x - 12
            height: parent.height - 18
            zona: "mini"
            recorte: "llama"
            base: 0.45
            edge: 0.1
            wanted: mini.visible && !Player.playing && mini.width >= 340
        }

        // Sonando: un borde prismático de 1 px alrededor del mini, quieto.
        Prisma {
            visible: Theme.prismOn && Player.playing
            anchors.fill: parent
            radius: card.radius
            lineWidth: 1
            opacity: 0.85
        }

        IconButton {
            anchors.right: parent.right
            anchors.rightMargin: 6
            y: 6
            icon: Theme.iconExpand
            label: Theme.t("Volver a la ventana completa")
            iconSize: 16
            onClicked: mini.restore()
        }

        // Progreso: una línea fina en el borde inferior, en píxeles enteros (sin avanzar un píxel
        // no se redibuja).
        Rectangle {
            x: card.radius
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 6
            width: Math.round((parent.width - 2 * card.radius) * (Player.duration > 0 ? Math.min(1, Player.position / Player.duration) : 0))
            height: 3
            radius: height / 2
            color: Theme.accent
            gradient: Theme.prismOn ? Theme.prismGradient : null
        }
    }

    Shortcut { sequence: "Space"; onActivated: Player.toggle() }
    Shortcut { sequence: "Escape"; onActivated: mini.restore() }
}
