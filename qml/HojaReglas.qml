import QtQuick
import app.musicplayer

// Crear o cambiar una lista que se hace sola: su nombre, la frase con sus reglas (`Frase`) y, debajo, lo que
// sale de ella ahora mismo.
Hoja {
    id: root

    property var lista: ({ id: "", nombre: "", reglas: [], orden: "oidas", tope: 50 })
    readonly property bool nueva: lista.id === ""
    property bool borrando: false
    readonly property var previa: Catalog.lee(Historia.previaJson)
    // Lo que se ve es de estas reglas y no de las de antes.
    readonly property bool alDia: previa.de === JSON.stringify(lista)
    readonly property bool vale: nombre.text.trim() !== "" && lista.reglas.length > 0

    signal guardada(var lista)

    titulo: nueva ? Theme.t("Lista nueva") : Theme.t("Cambiar la lista")
    ancho: 820

    function abre(que) {
        lista = Object.assign({ id: "", nombre: "", reglas: [], orden: "oidas", tope: 50 }, que || {})
        nombre.text = lista.nombre
        borrando = false
        Historia.loadArtistas()
        abierta = true
        prueba.restart()
        nombre.forceFocus()
    }
    onPulsada: borrando = false
    function pon(otra) {
        borrando = false
        lista = otra
        prueba.restart()
    }
    function guarda() {
        if (!vale)
            return
        const suya = alDia && previa.pistas && previa.pistas.length ? previa.pistas[0].thumb : lista.thumb || ""
        const queda = Object.assign({}, lista, { nombre: nombre.text.trim(), thumb: suya })
        queda.id = Mias.guardarLista(JSON.stringify(queda))
        guardada(queda)
        cierra()
    }
    Timer {
        id: prueba
        interval: 180
        onTriggered: Historia.loadPrevia(JSON.stringify(root.lista))
    }
    TextField {
        id: nombre
        width: parent.width
        placeholder: Theme.t("Cómo se llama")
        onTextChanged: root.borrando = false
        Keys.onReturnPressed: root.guarda()
        Keys.onEnterPressed: root.guarda()
    }

    Frase {
        width: parent.width
        lista: root.lista
        onCambia: otra => root.pon(otra)
    }

    // De entrada, tres para empezar.
    Column {
        width: parent.width
        spacing: 8
        visible: root.nueva && root.lista.reglas.length === 0
        SectionLabel { text: Theme.t("O empieza por una de estas") }
        Flow {
            width: parent.width
            spacing: 10
            Repeater {
                model: Reglas.ejemplos
                PillButton {
                    required property var modelData
                    text: modelData.nombre
                    onClicked: {
                        if (nombre.text.trim() === "")
                            nombre.text = modelData.nombre
                        root.pon(Object.assign({}, root.lista, { reglas: modelData.reglas, orden: modelData.orden, tope: modelData.tope }))
                    }
                }
            }
        }
    }

    Row {
        id: sale
        visible: root.lista.reglas.length > 0
        height: 52
        spacing: 10
        opacity: root.alDia ? 1 : 0.5
        Behavior on opacity { NumberAnimation { duration: Theme.animFast } }

        Repeater {
            model: (root.previa.pistas || []).slice(0, 5)
            CaraHistoria {
                required property var modelData
                anchors.verticalCenter: parent.verticalCenter
                width: 48
                height: 48
                pista: modelData
            }
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Text {
                text: root.previa.total === undefined ? "" : root.previa.total === 0 ? Theme.t("Ninguna canción cumple todo eso ahora")
                    : root.previa.total === 1 ? Theme.t("1 canción ahora mismo") : Theme.tf("{0} canciones ahora mismo", root.previa.total)
                color: Theme.text
                font.pixelSize: Theme.fontBody
                font.weight: Font.DemiBold
            }
            Text {
                visible: root.previa.total > root.previa.entran
                text: Theme.tf("Entran {0}. Cambia sola cada día.", root.previa.entran)
                color: Theme.textMuted
                font.pixelSize: Theme.fontSmall
            }
        }
    }

    Item {
        width: parent.width
        height: Theme.hit + 8

        PillButton {
            visible: !root.nueva
            anchors.bottom: parent.bottom
            icon: Theme.iconTrash
            primary: root.borrando
            text: root.borrando ? Theme.t("Pulsa otra vez para borrarla") : Theme.t("Borrar")
            onClicked: {
                if (!root.borrando) {
                    root.borrando = true
                    return
                }
                Mias.borrarLista(root.lista.id)
                root.guardada(null)
                root.cierra()
            }
        }
        Row {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            spacing: 10
            PillButton {
                text: Theme.t("Cancelar")
                onClicked: root.cierra()
            }
            PillButton {
                primary: true
                enabled: root.vale
                text: root.nueva ? Theme.t("Crear") : Theme.t("Guardar")
                onClicked: root.guarda()
            }
        }
    }
}
