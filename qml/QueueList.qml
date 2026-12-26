import QtQuick
import app.musicplayer

// Cola de reproducción: una línea con cuántas son y qué hacer con ellas, y las filas (`ColaLista`). La usan
// la cápsula, el panel derecho y la pantalla «Sonando».
Item {
    id: root

    property alias followTop: filas.followTop
    readonly property alias count: filas.count
    readonly property real contentHeight: filas.y + filas.contentHeight

    Item {
        id: cabecera
        width: parent.width
        height: Theme.hit

        SectionLabel {
            x: 12
            width: acciones.x - x - 8
            anchors.verticalCenter: parent.verticalCenter
            text: Player.djPedido && Player.djLoading ? Theme.t("El DJ está buscando…") : filas.count === 0 ? Theme.t("Cola vacía") : filas.count === 1 ? Theme.tf("{0} canción", 1) : Theme.tf("{0} canciones", filas.count)
        }

        Row {
            id: acciones
            anchors.right: parent.right

            IconButton {
                id: dj
                icon: Theme.iconDj
                iconSize: 18
                foreground: Dj.puesto ? Theme.accent : Theme.textMuted
                label: Dj.puesto ? Theme.t("DJ invitado, puesto") : Theme.t("DJ invitado")
                onClicked: root.Window.window.openMenu(Dj.menu(), dj.mapToItem(null, 0, dj.height + 4))
            }
            IconButton {
                visible: Player.hayAnterior
                icon: Theme.iconBack
                iconSize: 18
                foreground: Theme.textMuted
                label: Theme.t("Volver a la cola anterior")
                onClicked: Player.volverALaAnterior()
            }
            IconButton {
                visible: filas.count > 0
                icon: Theme.iconSaveList
                iconSize: 18
                foreground: Theme.textMuted
                label: Theme.t("Guardar la cola como playlist")
                onClicked: root.Window.window.guardaCola()
            }
            IconButton {
                // Se queda en su sitio: si se fuera, un doble clic caería en el de al lado.
                visible: filas.count > 0
                enabled: filas.count > 1
                icon: Theme.iconTrash
                iconSize: 18
                foreground: Theme.textMuted
                label: Theme.t("Vaciar la cola")
                onClicked: root.Window.window.vaciaCola()
            }
        }
    }

    ColaLista {
        id: filas
        y: cabecera.height
        width: parent.width
        height: parent.height - y
    }
}
