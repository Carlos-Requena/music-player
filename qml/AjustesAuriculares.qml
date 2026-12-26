import QtQuick
import app.musicplayer

// Corrección de AutoEq (`src/autoeq.rs`) para el modelo de auriculares que se busque. En Opciones › Sonido.
Column {
    id: root
    spacing: 10

    Row {
        width: parent.width
        spacing: 8

        TextField {
            id: modeloBuscado
            width: parent.width - (quita.visible ? quita.width + 8 : 0)
            placeholder: Theme.t("Tu modelo de auriculares")
            onTextChanged: espera.restart()

            Timer {
                id: espera
                interval: 350
                onTriggered: AppSettings.buscarAuriculares(modeloBuscado.text)
            }
        }
        PillButton {
            id: quita
            visible: Ecualizador.correccion !== null
            text: Theme.t("Quitar")
            onClicked: Ecualizador.quitaCorreccion()
        }
    }

    Text {
        width: parent.width
        visible: Ecualizador.correccion !== null
        text: Ecualizador.correccion === null ? ""
            : (Ecualizador.retocada ? Theme.tf("A partir de {0}, con tus cambios", Ecualizador.correccion.modelo)
                                    : Theme.tf("Corrección: {0} · AutoEq", Ecualizador.correccion.modelo)) + "\n"
              + Theme.tf("Medida de {0}; baja {1} dB antes para no saturar", Ecualizador.correccion.fuente, Theme.numero(Math.abs(Ecualizador.correccion.previo), 1))
        color: Theme.textMuted
        font.pixelSize: Theme.fontSmall
        wrapMode: Text.WordWrap
    }

    Text {
        width: parent.width
        visible: text !== ""
        color: Theme.textMuted
        font.pixelSize: Theme.fontSmall
        wrapMode: Text.WordWrap
        text: AppSettings.auricularesEstado !== "" ? AppSettings.auricularesEstado
            : AppSettings.auricularesOcupado && !cascosLista.visible ? Theme.t("Buscando en AutoEq…")
            : cascosLista.hallados !== null && cascosLista.hallados.length === 0 ? Theme.t("AutoEq no tiene ese modelo.") : ""
    }

    // Los modelos hallados; el elegido enseña debajo sus otras mediciones.
    Column {
        id: cascosLista
        readonly property var hallados: Ecualizador.leeJson(AppSettings.auricularesHallados)
        visible: hallados !== null && hallados.length > 0
        width: parent.width

        Repeater {
            model: cascosLista.hallados || []

            Column {
                id: modelo
                required property var modelData
                readonly property bool elegido: Ecualizador.correccion !== null && Ecualizador.correccion.modelo === modelData.modelo
                width: cascosLista.width

                ChoiceRow {
                    text: modelo.modelData.modelo
                    detail: modelo.modelData.mediciones.length > 1
                        ? Theme.tf("{0} y {1} más", modelo.modelData.mediciones[0].fuente, modelo.modelData.mediciones.length - 1)
                        : modelo.modelData.mediciones[0].fuente
                    chosen: modelo.elegido
                    onPicked: Ecualizador.corrige(modelo.modelData.modelo, modelo.modelData.mediciones[0])
                }

                Repeater {
                    model: modelo.elegido && modelo.modelData.mediciones.length > 1 ? modelo.modelData.mediciones : []
                    ChoiceRow {
                        required property var modelData
                        indent: 28
                        text: modelData.fuente
                        chosen: Ecualizador.correccion !== null && Ecualizador.correccion.ruta === modelData.ruta
                        onPicked: Ecualizador.corrige(modelo.modelData.modelo, modelData)
                    }
                }
            }
        }
    }
}
