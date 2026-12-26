import QtQuick
import app.musicplayer

// Qué decorado va en cada zona: el principal, ninguno u otro. En Opciones › Aspecto › Personalizar cada zona.
Column {
    id: root

    // «Principal», «Ninguno» y los demás decorados.
    readonly property var elecciones: [{ id: "", label: Theme.t("Principal") }, { id: "ninguno", label: Theme.t("Ninguno") }]
        .concat(Theme.decorList.filter(item => item.id !== AppSettings.decorado).map(item => ({ id: item.id, label: item.nombre })))

    Repeater {
        model: Theme.decorZones

        Item {
            id: zoneRow
            required property var modelData
            readonly property string pick: Theme.decoradoZonaElegida(modelData.id)
            readonly property bool lit: Theme.decoradoActivoEn(modelData.id)

            width: parent.width
            height: 56

            // Lo que se ve en esa zona, recortado como en la app.
            Rectangle {
                id: zoneThumb
                x: 8
                anchors.verticalCenter: parent.verticalCenter
                width: 44
                height: 44
                radius: Theme.radiusS
                color: Theme.well
                border.width: 1
                border.color: Theme.glassBorder
                clip: true

                Decorado {
                    anchors.fill: parent
                    anchors.margins: 3
                    zona: zoneRow.modelData.id
                    align: Qt.AlignHCenter
                    edge: 0.04
                    strength: 1
                    wanted: true
                }

                Icon {
                    anchors.centerIn: parent
                    visible: !zoneRow.lit
                    path: Theme.iconClose
                    size: 16
                    color: Theme.textFaint
                }
            }

            Column {
                anchors.left: zoneThumb.right
                anchors.leftMargin: 14
                anchors.right: zoneSegments.left
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                Text {
                    width: parent.width
                    text: Theme.t(zoneRow.modelData.label)
                    color: Theme.text
                    font.pixelSize: Theme.fontBase
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    text: zoneRow.pick === "" && !zoneRow.lit && AppSettings.decorado !== ""
                        ? Theme.t("No entra en el perfil elegido") : Theme.t(zoneRow.modelData.hint)
                    color: Theme.textMuted
                    font.pixelSize: Theme.fontSmall
                    elide: Text.ElideRight
                }
            }

            Tabs {
                id: zoneSegments
                navigate: false
                fill: true
                well: true
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(zoneRow.width * 0.5, root.elecciones.length * 104)
                tabs: root.elecciones
                current: root.elecciones.some(option => option.id === zoneRow.pick) ? zoneRow.pick : ""
                onPicked: id => AppSettings.setOpcion("decoradoZona:" + zoneRow.modelData.id, id)
            }
        }
    }
}
