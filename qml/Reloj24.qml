import QtQuick
import app.musicplayer

// Las 24 horas del día en un anillo de rayas: cada una crece con lo que sonó a esa hora. Las 0, arriba.
Item {
    id: root

    // 24 valores, en la unidad que sea.
    property var horas: []
    // Otro periodo para comparar: una raya tenue por detrás.
    property var detras: null
    property color color: Theme.accent
    property color colorDetras: Theme.textFaint
    // Hora que va en blanco (-1: la más alta).
    property int marcada: -1
    property bool cifras: true
    // Hueco del centro (0…1 del radio).
    property real hueco: 0.52

    readonly property real maximo: Math.max(1, ...horas.concat(detras || []))
    readonly property int punta: marcada >= 0 ? marcada : horas.indexOf(Math.max(...horas, 0))
    implicitWidth: 200
    implicitHeight: implicitWidth

    property real crece: Theme.reducedMotion ? 1 : 0
    NumberAnimation on crece { running: !Theme.reducedMotion; to: 1; duration: Theme.animSheet * 2; easing.type: Easing.OutCubic }
    onHorasChanged: lienzo.requestPaint()
    onDetrasChanged: lienzo.requestPaint()
    onCreceChanged: lienzo.requestPaint()
    onColorChanged: lienzo.requestPaint()

    Canvas {
        id: lienzo
        anchors.fill: parent
        onWidthChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            const lado = Math.min(width, height), fuera = lado / 2 - (root.cifras ? 18 : 4), dentro = fuera * root.hueco
            const raya = (lista, h, ancho, color, alfa) => {
                const a = h / 24 * Math.PI * 2 - Math.PI / 2, v = (lista[h] || 0) / root.maximo
                const largo = 3 + (fuera - dentro - 3) * Math.pow(v, 0.8) * root.crece
                ctx.beginPath()
                ctx.moveTo(width / 2 + Math.cos(a) * dentro, height / 2 + Math.sin(a) * dentro)
                ctx.lineTo(width / 2 + Math.cos(a) * (dentro + largo), height / 2 + Math.sin(a) * (dentro + largo))
                ctx.lineWidth = ancho
                ctx.globalAlpha = alfa * (v > 0 ? 0.45 + 0.55 * v : 0.22)
                ctx.strokeStyle = color.toString()
                ctx.stroke()
            }
            ctx.lineCap = "round"
            const grueso = Math.max(3, dentro * 0.15)
            for (let h = 0; h < 24; ++h) {
                if (root.detras)
                    raya(root.detras, h, grueso * 1.9, root.colorDetras, 0.55)
                raya(root.horas, h, grueso, h === root.punta && root.horas[h] > 0 ? Theme.text : root.color, 1)
            }
        }
    }
    Repeater {
        model: root.cifras ? [0, 6, 12, 18] : []
        Text {
            required property int modelData
            readonly property real a: modelData / 24 * Math.PI * 2 - Math.PI / 2
            x: root.width / 2 + Math.cos(a) * (Math.min(root.width, root.height) / 2 - 7) - width / 2
            y: root.height / 2 + Math.sin(a) * (Math.min(root.width, root.height) / 2 - 7) - height / 2
            text: modelData
            color: Theme.textFaint
            font.pixelSize: Theme.fontMini
            font.features: ({ "tnum": 1 })
        }
    }
}
