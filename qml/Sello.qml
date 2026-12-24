import QtQuick
import app.musicplayer

// Un hito como sello de colección: ganado, a color y con el borde ondulado; por ganar, un anillo que se va
// llenando con lo que falta.
Item {
    id: root

    // De `sellosJson`: `familia`, `cifra`, `texto`, `icono` y `fecha` o `progreso` y `falta`.
    property var sello: null
    readonly property bool ganado: sello !== null && sello.fecha !== undefined
    readonly property var familias: ["escuchas", "horas", "racha", "artistas", "canciones", "cancion", "artista", "maraton", "madrugada", "anos"]
    readonly property color tono: {
        const base = Theme.accent.hslHue < 0 ? 0.08 : Theme.accent.hslHue
        const i = sello ? Math.max(0, familias.indexOf(sello.familia)) : 0
        return Qt.hsla((base + i * 0.1) % 1, Theme.isGrafito ? 0.12 : 0.62, Theme.isLight ? 0.62 : 0.66, 1)
    }
    readonly property color tinta: Qt.hsla(tono.hslHue, Theme.isGrafito ? 0.1 : 0.55, 0.13, 1)

    signal pulsado()

    implicitWidth: 112
    implicitHeight: 112

    Accessible.role: Accessible.Button
    Accessible.name: sello ? sello.cifra + " " + sello.texto + (ganado ? ", " + sello.fechaTexto : ", " + sello.falta) : ""
    Accessible.onPressAction: if (ganado) pulsado()
    activeFocusOnTab: ganado
    Keys.onReturnPressed: if (ganado) pulsado()

    Item {
        anchors.fill: parent
        rotation: !Theme.reducedMotion && sobre.hovered && root.ganado ? -9 : 0
        scale: !Theme.reducedMotion && toque.pressed ? Theme.pressScale : !Theme.reducedMotion && sobre.hovered && root.ganado ? 1.06 : 1
        Behavior on rotation { enabled: !Theme.reducedMotion; SpringAnimation { spring: Theme.springStiff; damping: Theme.springDamp; epsilon: 0.1 } }
        Behavior on scale { enabled: !Theme.reducedMotion; SpringAnimation { spring: Theme.springStiff; damping: Theme.springDamp; epsilon: 0.002 } }

        Canvas {
            id: lienzo
            anchors.fill: parent
            property color a: root.tono
            property color b: root.tinta
            property var s: root.sello
            onAChanged: requestPaint()
            onSChanged: requestPaint()
            onWidthChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d"), c = width / 2, r = width / 2 - 3
                ctx.reset()
                if (root.ganado) {
                    // Borde ondulado, como el de un sello de lacre.
                    ctx.beginPath()
                    for (let i = 0; i <= 160; ++i) {
                        const g = i / 160 * Math.PI * 2, q = r - 2.6 + 2.6 * Math.cos(g * 20)
                        ctx.lineTo(c + Math.cos(g) * q, c + Math.sin(g) * q)
                    }
                    ctx.fillStyle = a.toString()
                    ctx.fill()
                    ctx.beginPath()
                    ctx.arc(c, c, r - 9, 0, Math.PI * 2)
                    ctx.lineWidth = 1.2
                    ctx.globalAlpha = 0.45
                    ctx.strokeStyle = b.toString()
                    ctx.stroke()
                    return
                }
                ctx.lineWidth = 4
                ctx.beginPath()
                ctx.arc(c, c, r - 2, 0, Math.PI * 2)
                ctx.globalAlpha = 0.18
                ctx.strokeStyle = Theme.text.toString()
                ctx.stroke()
                ctx.beginPath()
                ctx.lineCap = "round"
                ctx.arc(c, c, r - 2, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * Math.max(0.01, s ? s.progreso || 0 : 0))
                ctx.globalAlpha = 1
                ctx.strokeStyle = a.toString()
                ctx.stroke()
            }
        }
        Column {
            anchors.centerIn: parent
            width: parent.width - 30
            spacing: 1
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: root.sello ? root.sello.cifra : ""
                color: root.ganado ? root.tinta : Theme.text
                font.pixelSize: Theme.fontHeading
                font.weight: Font.Bold
                font.features: ({ "tnum": 1 })
            }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: root.sello ? root.sello.texto : ""
                color: root.ganado ? root.tinta : Theme.textMuted
                font.pixelSize: Theme.fontMini
                font.weight: Font.DemiBold
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                lineHeight: 0.95
            }
        }
    }
    HoverHandler { id: sobre; cursorShape: root.ganado ? Qt.PointingHandCursor : Qt.ArrowCursor }
    TapHandler {
        id: toque
        enabled: root.ganado
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: root.pulsado()
    }
}
