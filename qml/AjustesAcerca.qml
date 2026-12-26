import QtQuick
import app.musicplayer

// La versión, buscar otra y copiar el diagnóstico. En Opciones › La app.
Column {
    id: root
    spacing: 10
    property string diagStatus: ""

    // Auxiliar oculto para copiar el diagnóstico al portapapeles sin dependencias extra.
    TextEdit {
        id: clipboardHelper
        visible: false
    }

    Text {
        width: parent.width
        text: Theme.t("Cliente ligero de escritorio para YouTube Music (Qt 6 / QML + Rust). Sin telemetría: solo pregunta a GitHub, una vez al día, si hay una versión nueva.")
        color: Theme.textMuted
        font.pixelSize: Theme.fontSmall
        wrapMode: Text.WordWrap
    }

    Row {
        spacing: 10

        PillButton {
            text: Theme.t("Buscar actualizaciones")
            icon: Theme.iconRefresh
            enabled: !AppSettings.updateBusy
            onClicked: AppSettings.comprobarActualizacion(false)
        }

        PillButton {
            visible: AppSettings.updateUrl !== ""
            primary: true
            enabled: !AppSettings.updateBusy
            text: AppSettings.updateBusy ? Math.round(AppSettings.updateProgress * 100) + " %"
                : AppSettings.updateInstallable ? Theme.tf("Actualizar a la {0}", AppSettings.updateVersion) : Theme.t("Abrir descarga")
            onClicked: root.Window.window.actualiza()
        }

        PillButton {
            text: Theme.t("Copiar diagnóstico")
            onClicked: {
                clipboardHelper.text = AppSettings.diagnostico()
                clipboardHelper.selectAll()
                clipboardHelper.copy()
                root.diagStatus = Theme.t("Diagnóstico copiado al portapapeles.")
            }
        }
    }

    Text {
        visible: AppSettings.updateStatus !== "" || root.diagStatus !== ""
        width: parent.width
        text: [AppSettings.updateStatus, root.diagStatus].filter(s => s !== "").join("\n")
        color: AppSettings.updateUrl !== "" ? Theme.accent : Theme.textMuted
        font.pixelSize: Theme.fontSmall
        wrapMode: Text.WordWrap
    }
}
