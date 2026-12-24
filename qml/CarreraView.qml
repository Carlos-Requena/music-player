import QtQuick
import app.musicplayer

// La carrera del año (Historia › Patrones): los artistas adelantándose semana a semana. Se ve pasar con ▸ o
// se recorre arrastrando la línea. Parada, no pinta nada.
Glass {
    id: root

    property int anio: 0

    readonly property var datos: {
        try {
            return JSON.parse(Historia.carreraJson)
        } catch (error) {
            return ({})
        }
    }
    readonly property var artistas: datos.artistas || []
    readonly property var pasos: datos.pasos || []
    readonly property int puestos: datos.puestos || 6
    // Semana que se ve, con decimales: entre una y otra las barras crecen seguidas.
    property real paso: 0
    onPasosChanged: { pasa.stop(); paso = Math.max(0, pasos.length - 1) }

    function valor(artista, p) {
        const a = artista.acumulado, i = Math.floor(p), f = p - i
        return i + 1 < a.length ? a[i] + (a[i + 1] - a[i]) * f : a[a.length - 1] || 0
    }
    // Puesto de cada uno ahora mismo (por su índice en `artistas`).
    readonly property var orden: {
        const v = artistas.map((a, i) => ({ i: i, v: valor(a, paso) })).sort((a, b) => b.v - a.v || a.i - b.i), out = []
        v.forEach((x, puesto) => out[x.i] = puesto)
        return out
    }
    readonly property real maximo: Math.max(1, ...artistas.map(a => valor(a, paso)))

    readonly property real fila: 46
    height: 78 + puestos * fila + 58
    radius: Theme.radiusL
    tint: Theme.glass
    visible: artistas.length > 1 && pasos.length > 2

    NumberAnimation {
        id: pasa
        target: root
        property: "paso"
        from: 0
        to: root.pasos.length - 1
        duration: Math.max(4000, root.pasos.length * 330)
    }

    Column {
        x: 22
        y: 16
        spacing: 1
        SectionLabel { text: Theme.t("La carrera del año") }
        Text { text: Theme.t("Escuchas acumuladas, semana a semana"); color: Theme.textMuted; font.pixelSize: Theme.fontSmall }
    }
    Text {
        anchors.right: parent.right
        anchors.rightMargin: 24
        y: 14
        text: root.pasos.length ? root.pasos[Math.round(root.paso)].etiqueta : ""
        color: Theme.text
        opacity: 0.85
        font.pixelSize: Theme.fontTitle
        font.weight: Font.Bold
        font.features: ({ "tnum": 1 })
    }

    Item {
        id: pista
        x: 22
        y: 74
        width: parent.width - 44
        height: root.puestos * root.fila
        clip: true

        Repeater {
            model: root.artistas
            Item {
                id: corredor
                required property var modelData
                required property int index
                readonly property int puesto: root.orden[index] !== undefined ? root.orden[index] : 99
                readonly property real lleva: root.valor(modelData, root.paso)
                readonly property color tono: {
                    const c = Catalog.colorDe(modelData)
                    return Qt.hsla(c.hslHue < 0 ? 0.6 : c.hslHue, Math.min(Theme.isGrafito ? 0.15 : 0.6, c.hslSaturation), 0.52, 1)
                }
                Component.onCompleted: Tintes.pide(Catalog.cara(modelData))
                width: pista.width
                height: root.fila - 6
                y: puesto * root.fila
                opacity: puesto < root.puestos && lleva > 0 ? 1 : 0
                visible: opacity > 0.01
                Behavior on y { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.animSheet; easing.type: Easing.InOutCubic } }
                Behavior on opacity { NumberAnimation { duration: Theme.animMove } }

                Tocable { pista: corredor.modelData; que: "artist"; caratula: cara; radio: Theme.radiusS }
                CaraHistoria { id: cara; x: 4; anchors.verticalCenter: parent.verticalCenter; width: 34; height: 34; redonda: true; pista: corredor.modelData }
                Rectangle {
                    x: 48
                    anchors.verticalCenter: parent.verticalCenter
                    height: 30
                    width: Math.max(6, (parent.width - 48 - 70) * corredor.lleva / root.maximo)
                    radius: Theme.radiusS
                    color: corredor.tono
                }
                Text {
                    x: 60
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - x - 80
                    text: corredor.modelData.artist
                    color: "white" // fijo: sobre la barra de color
                    font.pixelSize: Theme.fontBase
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    style: Text.Raised
                    styleColor: Qt.rgba(0, 0, 0, 0.35)
                }
                Text {
                    x: 48 + (parent.width - 48 - 70) * corredor.lleva / root.maximo + 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: Math.round(corredor.lleva)
                    color: Theme.text
                    font.pixelSize: Theme.fontSmall
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                }
            }
        }
    }

    Row {
        x: 18
        y: parent.height - height - 8
        width: parent.width - 42
        spacing: 12
        IconButton {
            icon: pasa.running ? Theme.iconPause : Theme.iconPlay
            filled: true
            label: pasa.running ? Theme.t("Parar la carrera") : Theme.t("Ver la carrera")
            onClicked: {
                if (pasa.running)
                    pasa.stop()
                else if (Theme.reducedMotion)
                    root.paso = 0
                else
                    pasa.restart()
            }
        }
        Slider {
            width: parent.width - Theme.hit - 12
            anchors.verticalCenter: parent.verticalCenter
            value: root.pasos.length > 1 ? root.paso / (root.pasos.length - 1) : 0
            label: Theme.t("Semana del año")
            onMoved: v => { pasa.stop(); root.paso = v * (root.pasos.length - 1) }
        }
    }
}
