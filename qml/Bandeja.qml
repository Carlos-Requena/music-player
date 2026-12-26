import QtQuick
import Qt.labs.platform as Sistema
import app.musicplayer

// Icono de la bandeja del sistema (la barra de menús en el Mac): los mandos de lo que suena con la
// ventana cerrada. `Main` solo lo carga entonces, así que con la ventana a la vista no ocupa memoria
// (trae QtWidgets). Si falta el módulo o el escritorio no tiene bandeja, cerrar la ventana sale.
Sistema.SystemTrayIcon {
    id: root

    signal abrir()
    signal salir()

    readonly property bool mac: Qt.platform.os === "osx"
    // Un «&» suelto en un menú subraya la letra siguiente.
    function plano(texto) {
        return texto.replace(/&/g, "&&")
    }

    visible: true
    icon.source: mac ? "qrc:/qt/qml/app/musicplayer/assets/bandeja.png" : "qrc:/qt/qml/app/musicplayer/assets/bandeja-color.png"
    icon.mask: mac
    tooltip: Player.title !== "" ? Player.title + (Player.artist !== "" ? " · " + Player.artist : "") : Theme.t("Reproductor de música")

    // Aviso del sistema al cambiar de canción con la ventana cerrada (opción `avisoCancion`).
    readonly property bool conAvisos: AppSettings.opcion("avisoCancion", AppSettings.revision) === "si"
    readonly property Connections cambio: Connections {
        target: Player
        enabled: root.conAvisos && root.supportsMessages
        function onIndexChanged() { Qt.callLater(root.dice) }
    }
    function dice() {
        if (Player.title !== "")
            showMessage(Player.title, Player.artist, Sistema.SystemTrayIcon.NoIcon, 4000)
    }

    // En el Mac el clic abre el menú; en los demás, la ventana.
    onActivated: motivo => {
        if (!mac && motivo !== Sistema.SystemTrayIcon.Context)
            root.abrir()
    }

    menu: Sistema.Menu {
        Sistema.MenuItem {
            visible: Player.title !== ""
            enabled: false
            text: root.plano(Player.title + (Player.artist !== "" ? " · " + Player.artist : ""))
        }
        Sistema.MenuItem {
            text: Player.playing ? Theme.t("Pausa") : Theme.t("Reproducir")
            onTriggered: Player.toggle()
        }
        Sistema.MenuItem {
            text: Theme.t("Siguiente")
            onTriggered: Player.next()
        }
        Sistema.MenuItem {
            text: Theme.t("Anterior")
            onTriggered: Player.previous()
        }
        Sistema.MenuItem {
            text: Player.mudo ? Theme.t("Devolver el sonido") : Theme.t("Silenciar")
            onTriggered: Player.alternarMudo()
        }
        Sistema.Menu {
            id: apagado
            title: Player.temporizadorResta > 0 ? Theme.tf("Temporizador · {0} min", Player.temporizadorResta) : Theme.t("Temporizador de apagado")

            Instantiator {
                model: Catalog.temporizadores
                delegate: Sistema.MenuItem {
                    required property var modelData
                    checkable: true
                    checked: Player.temporizador === modelData.id
                    text: modelData.label
                    onTriggered: Player.ponerTemporizador(modelData.id)
                }
                onObjectAdded: (indice, objeto) => apagado.insertItem(indice, objeto)
                onObjectRemoved: (indice, objeto) => apagado.removeItem(objeto)
            }
        }
        Sistema.Menu {
            id: salidas
            title: Theme.t("Salida de audio")

            Instantiator {
                model: Catalog.salidas
                delegate: Sistema.MenuItem {
                    required property var modelData
                    checkable: true
                    checked: modelData.elegida
                    text: root.plano(Catalog.nombreSalida(modelData))
                    onTriggered: Catalog.eligeSalida(modelData.id)
                }
                onObjectAdded: (indice, objeto) => salidas.insertItem(indice, objeto)
                onObjectRemoved: (indice, objeto) => salidas.removeItem(objeto)
            }
        }
        Sistema.MenuSeparator {}
        Sistema.MenuItem {
            text: Theme.t("Abrir la ventana")
            onTriggered: root.abrir()
        }
        Sistema.MenuItem {
            text: Theme.t("Salir")
            role: Sistema.MenuItem.NoRole
            onTriggered: root.salir()
        }
    }
}
