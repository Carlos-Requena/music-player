import QtQuick
import app.musicplayer

// Franja de la sección Descargas, bajo la navegación: cuánto hay guardado, lo que está bajando y
// cuánto falta, dejarlo y abrir la carpeta.
Glass {
    id: root

    readonly property int total: Catalog.descargas.length
    readonly property real megas: Catalog.descargas.reduce((s, d) => s + (d.bytes || 0), 0) / 1048576
    readonly property var cola: Catalog.colaDescargas
    readonly property var baja: cola.length ? cola.find(p => p.videoId === Descargas.activa) || cola[0] : null

    // Lo que puede ocupar: el título de la que baja se acorta para caber.
    property real ancho: 720

    implicitWidth: fila.implicitWidth + 28
    implicitHeight: Theme.hit + 8
    radius: height / 2

    // Lo que lleva la que baja, por debajo del texto.
    Rectangle {
        visible: root.baja !== null
        x: root.radius
        anchors.bottom: parent.bottom
        width: (parent.width - 2 * root.radius) * Descargas.progreso
        height: 2
        color: Theme.accent
        gradient: Theme.prismOn ? Theme.prismGradient : null
    }

    Row {
        id: fila
        x: 18
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: (root.total === 1 ? Theme.tf("{0} canción", root.total) : Theme.tf("{0} canciones", root.total))
                  + (root.megas >= 1000 ? " · " + (root.megas / 1024).toFixed(1) + " GB" : " · " + Math.round(root.megas) + " MB")
            color: Theme.text
            font.pixelSize: Theme.fontSmall
            font.weight: Font.DemiBold
            font.features: ({ "tnum": 1 })
        }
        Text {
            visible: root.baja !== null
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, 340, Math.max(80, root.ancho - 270))
            text: root.baja ? Theme.tf("Bajando «{0}»", root.baja.title) + (root.cola.length > 1 ? " · " + Theme.tf("quedan {0}", root.cola.length - 1) : "") : ""
            color: Theme.textMuted
            font.pixelSize: Theme.fontSmall
            elide: Text.ElideMiddle
        }
        IconButton {
            visible: root.cola.length > 1
            anchors.verticalCenter: parent.verticalCenter
            icon: Theme.iconClose
            iconSize: 16
            label: Theme.t("Dejar las que faltan")
            onClicked: Descargas.cancelar()
        }
        IconButton {
            anchors.verticalCenter: parent.verticalCenter
            icon: Theme.iconFolder
            iconSize: 18
            label: Theme.t("Abrir la carpeta de descargas")
            onClicked: Descargas.abrirCarpeta()
        }
    }
}
