import QtQuick
import QtQuick.Dialogs
import app.musicplayer

// La carpeta donde los equipos comparten los diarios de la Historia (ADR-27): elegirla, quitarla y cuántos hay
// en ella. En Opciones › Cuenta.
Column {
    id: root
    spacing: 10

    property string clave
    readonly property string ruta: AppSettings.opcion(clave, AppSettings.revision)
    readonly property var estado: {
        const todo = Catalog.parse(Historia.estadoJson || "{}")
        return todo && todo.carpetaCompartida && todo.carpetaCompartida.carpeta === ruta ? todo.carpetaCompartida : null
    }
    readonly property bool sinConexion: ruta !== "" && estado !== null && estado.disponible === false
    readonly property int equipos: estado !== null && estado.disponible && estado.equipos ? estado.equipos.length : 0

    Text {
        width: parent.width
        visible: root.ruta !== ""
        text: root.ruta + (root.sinConexion ? " · " + Theme.t("Sin conexión") : root.equipos > 1 ? " · " + Theme.tf("{0} equipos", root.equipos) : "")
        color: root.sinConexion ? Theme.error : Theme.text
        font.pixelSize: Theme.fontSmall
        elide: Text.ElideMiddle
    }

    Row {
        spacing: 8

        PillButton {
            text: Theme.t("Elegir…")
            icon: Theme.iconFolder
            onClicked: {
                selector.active = true
                selector.item.open()
            }
        }
        PillButton {
            visible: root.ruta !== ""
            text: Theme.t("Quitar")
            onClicked: AppSettings.setOpcion(root.clave, "")
        }
    }

    // El selector solo existe mientras se usa.
    Loader {
        id: selector
        active: false
        sourceComponent: FolderDialog {
            title: Theme.t("Elegir carpeta compartida para los diarios de Historia")
            onAccepted: {
                const elegida = selectedFolder.toString()
                selector.active = false
                if (elegida !== "")
                    AppSettings.setOpcion(root.clave, elegida)
            }
            onRejected: selector.active = false
        }
    }
}
