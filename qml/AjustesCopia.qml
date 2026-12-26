import QtQuick
import QtQuick.Dialogs
import app.musicplayer

// Llevarse los ajustes a otro equipo (ADR-44): guardar una copia y traerla. En Opciones › La app.
Column {
    id: root
    spacing: 10

    readonly property bool conCarpeta: AppSettings.opcion("historiaCarpeta", AppSettings.revision) !== ""
    readonly property var copias: Catalog.parse(AppSettings.copias)
    // Se busca al enseñarlo: otro equipo puede haber dejado una hace un momento.
    Component.onCompleted: AppSettings.mirarCopias()

    Text {
        width: parent.width
        text: root.conCarpeta
            ? Theme.t("La copia va a tu carpeta compartida, la de la Historia. Lleva las opciones, tus etiquetas y listas que se hacen solas, y tus skins, mascotas y decorados.")
            : Theme.t("Guarda un archivo y tráelo en el otro equipo, o elige una carpeta compartida en Cuenta › Carpeta compartida de historia. Lleva las opciones, tus etiquetas y listas que se hacen solas, y tus skins, mascotas y decorados.")
        color: Theme.textMuted
        font.pixelSize: Theme.fontSmall
        wrapMode: Text.WordWrap
    }

    Text {
        width: parent.width
        text: Theme.t("Nunca salen de aquí tu cuenta, las claves de los plugins, la salida de audio ni las carpetas de este equipo.")
        color: Theme.textMuted
        font.pixelSize: Theme.fontSmall
        wrapMode: Text.WordWrap
    }

    Row {
        spacing: 10

        PillButton {
            text: Theme.t("Guardar una copia")
            icon: Theme.iconExport
            enabled: !AppSettings.copiaOcupada
            onClicked: root.conCarpeta ? AppSettings.guardarCopia("") : copiaDialogo.abre(true)
        }

        PillButton {
            text: root.conCarpeta ? Theme.t("Traer de un archivo…") : Theme.t("Traer…")
            icon: Theme.iconImport
            enabled: !AppSettings.copiaOcupada
            onClicked: copiaDialogo.abre(false)
        }

        PillButton {
            visible: AppSettings.copiaDeshacer
            text: Theme.t("Deshacer lo traído")
            enabled: !AppSettings.copiaOcupada
            onClicked: AppSettings.deshacerCopia()
        }
    }

    Column {
        visible: root.copias.length > 0
        width: parent.width

        Repeater {
            model: root.copias
            ChoiceRow {
                required property var modelData
                text: Theme.tf("Traer los de {0}", modelData.equipo)
                detail: Theme.hace(modelData.fecha)
                onPicked: AppSettings.traerCopia(modelData.ruta)
            }
        }
    }

    // El selector de archivos solo existe mientras se usa.
    Loader {
        id: copiaDialogo
        property bool guarda: false
        active: false
        function abre(guardar) {
            guarda = guardar
            active = true
            item.open()
        }
        sourceComponent: FileDialog {
            title: copiaDialogo.guarda ? Theme.t("Guardar una copia de los ajustes") : Theme.t("Traer una copia de los ajustes")
            fileMode: copiaDialogo.guarda ? FileDialog.SaveFile : FileDialog.OpenFile
            defaultSuffix: "zip"
            nameFilters: [Theme.t("Copia de los ajustes (*.zip)")]
            onAccepted: {
                const elegido = selectedFile.toString(), guarda = copiaDialogo.guarda
                copiaDialogo.active = false
                if (guarda)
                    AppSettings.guardarCopia(elegido)
                else
                    AppSettings.traerCopia(elegido)
            }
            onRejected: copiaDialogo.active = false
        }
    }
}
