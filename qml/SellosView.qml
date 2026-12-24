import QtQuick
import app.musicplayer

// Los sellos (Historia › Hitos): los que están al caer y la colección de los ganados. Pulsar uno lleva al
// día en que se ganó.
Column {
    id: root

    signal dayRequested(string fechaIso)

    readonly property var datos: {
        try {
            return JSON.parse(Historia.sellosJson)
        } catch (error) {
            return ({})
        }
    }
    readonly property var ganados: datos.ganados || []
    property bool todos: false
    function corta(iso) {
        return new Date(parseInt(iso.slice(0, 4)), parseInt(iso.slice(5, 7)) - 1, parseInt(iso.slice(8, 10))).toLocaleDateString(Qt.locale(Theme.lang), "d MMM yyyy")
    }

    spacing: 16
    visible: (datos.siguientes || []).length > 0

    Item {
        width: parent.width
        height: 22
        SectionLabel { anchors.verticalCenter: parent.verticalCenter; text: Theme.t("Al caer") }
    }
    Row {
        width: parent.width
        spacing: 12
        Repeater {
            model: (root.datos.siguientes || []).slice(0, root.width > 1180 ? 5 : 4)
            Glass {
                id: cerca
                required property var modelData
                width: (root.width - 12 * ((root.width > 1180 ? 5 : 4) - 1)) / (root.width > 1180 ? 5 : 4)
                height: 112
                radius: Theme.radiusM
                tint: Theme.glass
                Sello { id: anillo; x: 12; anchors.verticalCenter: parent.verticalCenter; width: 88; height: 88; sello: Object.assign({}, cerca.modelData, { texto: "" }) }
                Column {
                    x: 112
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - x - 10
                    spacing: 3
                    Text { width: parent.width; text: cerca.modelData.texto; color: Theme.text; font.pixelSize: Theme.fontBase; font.weight: Font.DemiBold; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight }
                    Text { width: parent.width; text: cerca.modelData.falta; color: Theme.textMuted; font.pixelSize: Theme.fontSmall; font.features: ({ "tnum": 1 }); elide: Text.ElideRight }
                }
            }
        }
    }
    Item {
        width: parent.width
        height: Theme.hit
        SectionLabel { anchors.verticalCenter: parent.verticalCenter; text: Theme.t("Tus sellos") + " · " + root.ganados.length }
        PillButton {
            visible: root.ganados.length > coleccion.columns * 2
            anchors.right: parent.right
            text: root.todos ? Theme.t("Ver menos") : Theme.t("Ver todos")
            onClicked: root.todos = !root.todos
        }
    }
    Grid {
        id: coleccion
        columns: Math.max(4, Math.floor((width + 14) / 132))
        columnSpacing: (width - columns * 118) / Math.max(1, columns - 1)
        rowSpacing: 16
        width: parent.width
        Repeater {
            model: root.todos ? root.ganados : root.ganados.slice(0, coleccion.columns * 2)
            Column {
                id: uno
                required property var modelData
                width: 118
                spacing: 5
                Sello { width: 118; height: 118; sello: uno.modelData; onPulsado: root.dayRequested(uno.modelData.fecha) }
                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: uno.modelData.detalle || root.corta(uno.modelData.fecha)
                    color: Theme.textMuted
                    font.pixelSize: Theme.fontMini
                    elide: Text.ElideRight
                }
            }
        }
    }
}
