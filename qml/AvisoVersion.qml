import QtQuick
import app.musicplayer

// «Hay una versión nueva»: una pastilla sobre el reproductor con su botón. Al pulsarlo, la app baja la
// versión, la comprueba y se cambia por ella (`AppSettings.instalarActualizacion`, ADR-38); mientras, la
// pastilla enseña cuánto lleva. La × la quita hasta la versión siguiente.
Rectangle {
    id: root

    readonly property string version: AppSettings.updateVersion
    readonly property string omitida: AppSettings.opcion("actualizarOmitida", AppSettings.revision)
    readonly property bool visto: AppSettings.updateBusy || (version !== "" && version !== omitida)
    // Lo que tapa otra cosa (Zen) la esconde sin quitarla.
    property bool cabe: true

    signal actualizar()

    width: fila.width + 28
    height: 52
    radius: height / 2
    color: Qt.tint(Theme.ground, Theme.controlActive)
    border.width: 1
    border.color: Theme.glassBorder
    opacity: visto && cabe ? 1 : 0
    visible: opacity > 0.01
    clip: true
    Behavior on opacity { NumberAnimation { duration: Theme.animFast } }

    // El clic no llega a lo de debajo.
    TapHandler { acceptedButtons: Qt.AllButtons; gesturePolicy: TapHandler.ReleaseWithinBounds }

    Rectangle {
        visible: AppSettings.updateBusy
        width: parent.width * AppSettings.updateProgress
        height: parent.height
        radius: parent.radius
        color: Theme.control
        Behavior on width { enabled: !Theme.reducedMotion; SmoothedAnimation { velocity: -1; duration: 240 } }
    }

    Row {
        id: fila
        x: 20
        height: parent.height
        spacing: 12

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: AppSettings.updateBusy ? AppSettings.updateStatus : Theme.tf("Hay una versión nueva: {0}", root.version)
            color: Theme.text
            font.pixelSize: Theme.fontBase
            font.weight: Font.DemiBold
        }
        PillButton {
            visible: !AppSettings.updateBusy
            anchors.verticalCenter: parent.verticalCenter
            primary: true
            text: AppSettings.updateInstallable ? Theme.t("Actualizar") : Theme.t("Ver la descarga")
            onClicked: root.actualizar()
        }
        IconButton {
            visible: !AppSettings.updateBusy
            anchors.verticalCenter: parent.verticalCenter
            icon: Theme.iconClose
            iconSize: 14
            label: Theme.t("Ahora no")
            onClicked: AppSettings.setOpcion("actualizarOmitida", root.version)
        }
    }
}
