import QtQuick
import app.musicplayer

// Qué le pasa al sonido: el camino de la canción que suena, de arriba abajo y en palabras (`src/sonido.rs`, con lo
// que contesta mpv). Cada paso lleva a su opción. Pregunta al abrirse y cada segundo mientras está a la vista;
// cerrada, nada.
Hoja {
    id: root

    readonly property var camino: Catalog.lee(Player.sonido)
    readonly property var lineas: camino.lineas || []
    readonly property var iconos: ({
        origen: Theme.iconWaveform, normalizar: Theme.iconVolume, volumen: Theme.iconVolume, auriculares: Theme.iconDj, ecualizador: Theme.iconSettings,
        amplificador: Theme.iconVolume, limitador: Theme.iconSettings, velocidad: Theme.iconRitmo, tono: Theme.iconRitmo, fundido: Theme.iconShuffle, salida: Theme.iconVolume
    })

    signal opcion(string cual)

    titulo: Theme.t("Qué le pasa al sonido")
    ancho: 480

    function abre() {
        abierta = true
        Player.miraSonido()
        forceActiveFocus()
    }
    Timer {
        interval: 1000
        repeat: true
        running: root.abierta
        onTriggered: Player.miraSonido()
    }

    Text {
        width: parent.width
        visible: root.lineas.length === 0
        text: Theme.t("Ahora no suena nada.")
        color: Theme.textMuted
        font.pixelSize: Theme.fontBody
    }

    Column {
        width: parent.width

        Repeater {
            // Por número: al refrescar, las filas (y el foco) se quedan.
            model: root.lineas.length

            Item {
                id: paso
                required property int index
                readonly property var suyo: root.lineas[index] || ({ titulo: "", detalle: "", que: "", opcion: "" })
                width: parent.width
                height: Math.max(Theme.hit + 8, textos.implicitHeight + 16)
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: suyo.titulo + (suyo.detalle !== "" ? ", " + suyo.detalle : "")
                Accessible.onPressAction: root.opcion(suyo.opcion)
                Keys.onReturnPressed: root.opcion(suyo.opcion)
                Keys.onSpacePressed: root.opcion(suyo.opcion)

                Rectangle {
                    anchors.fill: parent
                    radius: Theme.radiusS
                    color: sobre.hovered ? Theme.control : "transparent"
                    Behavior on color { ColorAnimation { duration: Theme.animFast } }
                    FocusRing { shown: paso.activeFocus; corner: parent.radius }
                }
                // El hilo que une un paso con el siguiente.
                Rectangle {
                    x: 21
                    y: parent.height / 2 + 12
                    width: 1
                    height: parent.height - 24
                    visible: paso.index < root.lineas.length - 1
                    color: Theme.glassBorder
                    z: 1
                }
                Icon {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    path: root.iconos[paso.suyo.que] || Theme.iconWaveform
                    size: 18
                    color: paso.index === 0 || paso.index === root.lineas.length - 1 ? Theme.textMuted : Theme.accent
                }
                Column {
                    id: textos
                    anchors.left: parent.left
                    anchors.leftMargin: 46
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    Text {
                        width: parent.width
                        text: paso.suyo.titulo
                        color: Theme.text
                        font.pixelSize: Theme.fontBody
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    Text {
                        width: parent.width
                        visible: text !== ""
                        text: paso.suyo.detalle
                        color: Theme.textMuted
                        font.pixelSize: Theme.fontSmall
                        wrapMode: Text.WordWrap
                    }
                }
                HoverHandler { id: sobre; cursorShape: Qt.PointingHandCursor }
                TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.opcion(paso.suyo.opcion) }
            }
        }
    }

    Text {
        width: parent.width
        leftPadding: 12
        topPadding: 4
        visible: root.lineas.length > 0
        text: root.camino.final_ || ""
        color: Theme.text
        font.pixelSize: Theme.fontBase
        font.weight: Font.Bold
        wrapMode: Text.WordWrap
    }
}
