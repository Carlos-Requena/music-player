import QtQuick
import app.musicplayer

// Las filas de Inicio en Opciones › Vistas: subirlas, bajarlas, ocultarlas y devolver las ocultas.
Column {
    id: root
    spacing: 2

    Text {
        width: parent.width
        text: Theme.t("Filas de Inicio")
        color: Theme.text
        font.pixelSize: Theme.fontBody
        font.weight: Font.DemiBold
    }
    Text {
        width: parent.width
        text: Catalog.accesos.length ? Theme.t("El orden en que salen. YouTube las cambia: las nuevas aparecen donde él las ponga.")
                                     : Theme.t("El orden en que salen. YouTube las cambia: las nuevas aparecen donde él las ponga. Y con clic derecho › «Guardar en…» › «Fijar en Inicio» pones lo tuyo encima de todas.")
        color: Theme.textMuted
        font.pixelSize: Theme.fontSmall
        wrapMode: Text.WordWrap
        bottomPadding: 6
    }

    Repeater {
        // Por número: al mover una, los botones (y el foco) se quedan donde están.
        model: Catalog.filasInicio.length

        Item {
            id: fila
            required property int index
            readonly property var suya: Catalog.filasInicio[index] || ({ titulo: "", oculta: false })
            readonly property var vistas: Catalog.filasInicio.filter(f => !f.oculta)
            width: root.width
            height: Theme.hit

            Text {
                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.right: botones.left
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                text: fila.suya.titulo
                color: fila.suya.oculta ? Theme.textFaint : Theme.text
                font.pixelSize: Theme.fontBase
                elide: Text.ElideRight
            }
            Row {
                id: botones
                anchors.right: parent.right
                IconButton {
                    enabled: !fila.suya.oculta && fila.vistas[0] !== fila.suya
                    icon: Theme.iconUp
                    iconSize: 16
                    opacity: enabled ? 1 : 0.3
                    foreground: Theme.textMuted
                    label: Theme.tf("Subir «{0}»", fila.suya.titulo)
                    onClicked: root.Window.window.hazConFila(fila.index, "sube")
                }
                IconButton {
                    enabled: !fila.suya.oculta && fila.vistas[fila.vistas.length - 1] !== fila.suya
                    icon: Theme.iconDown
                    iconSize: 16
                    opacity: enabled ? 1 : 0.3
                    foreground: Theme.textMuted
                    label: Theme.tf("Bajar «{0}»", fila.suya.titulo)
                    onClicked: root.Window.window.hazConFila(fila.index, "baja")
                }
                TabButton {
                    // La última a la vista no se oculta: Inicio se quedaría vacío.
                    enabled: fila.suya.oculta || fila.vistas.length > 1
                    opacity: enabled ? 1 : 0.4
                    width: 104
                    height: Theme.hit
                    text: fila.suya.oculta ? Theme.t("Mostrar") : Theme.t("Ocultar")
                    chosen: false
                    Accessible.name: fila.suya.oculta ? Theme.tf("Mostrar «{0}»", fila.suya.titulo) : Theme.tf("Ocultar «{0}»", fila.suya.titulo)
                    onClicked: Catalog.cambiaFila(fila.index, fila.suya.oculta ? "muestra" : "oculta")
                }
            }
        }
    }
}
