import QtQuick
import app.musicplayer

// Mezcla de dos a cinco artistas con los que se les parecen: los elegidos arriba, un buscador y, de entrada,
// los que más escuchas.
Hoja {
    id: root

    // `{ nombre, pistas }`: los de la Historia traen canciones suyas y ahorran una petición.
    property var elegidos: []
    property bool montando: false
    property string error: ""
    readonly property int maximo: 5
    readonly property var tuyos: Catalog.lee(Historia.artistasJson).lista || []
    readonly property var hallados: busca.text.trim() !== "" ? Catalog.parse(Library.artistas).map(a => ({ nombre: a.title, thumb: a.thumb, detalle: a.subtitle, pistas: [] })) : tuyos

    signal lista(string pistas)

    titulo: Theme.t("Mezcla de artistas")
    ancho: 560

    function abre(nombre) {
        elegidos = []
        error = ""
        montando = false
        busca.text = ""
        Historia.loadArtistas()
        if (nombre)
            alterna({ nombre: nombre, pistas: [] })
        abierta = true
        busca.forceFocus()
    }
    onClosed: {
        // Lo que esté en camino ya no se quiere.
        montando = false
        Library.buscarArtistas("")
    }
    function clave(nombre) {
        return Catalog.plano(nombre)
    }
    function puesto(nombre) {
        return elegidos.some(e => clave(e.nombre) === clave(nombre))
    }
    function alterna(artista) {
        error = ""
        if (puesto(artista.nombre))
            elegidos = elegidos.filter(e => clave(e.nombre) !== clave(artista.nombre))
        else if (elegidos.length < maximo) {
            // Buscado, pero también de los tuyos: con sus canciones.
            const mio = tuyos.find(t => clave(t.nombre) === clave(artista.nombre))
            elegidos = elegidos.concat([{ nombre: artista.nombre, pistas: (mio || artista).pistas || [] }])
        }
    }
    function monta() {
        if (elegidos.length < 2 || montando)
            return
        montando = true
        error = ""
        Library.mezclarArtistas(JSON.stringify(elegidos))
    }
    Connections {
        target: Library
        enabled: root.abierta
        function onMezclaHecha(pistas, fallo) {
            root.montando = false
            if (fallo !== "") {
                root.error = fallo
                return
            }
            root.lista(pistas)
            root.cierra()
        }
    }

    // Su sitio está siempre: al elegir, las filas no se mueven bajo el ratón.
    Flow {
        id: puestos
        width: parent.width
        height: Math.max(Theme.hit, implicitHeight)
        spacing: 8

        Text {
            visible: root.elegidos.length === 0
            width: puestos.width
            height: Theme.hit
            verticalAlignment: Text.AlignVCenter
            text: Theme.t("Elige de dos a cinco: sonarán ellos y los que se les parecen.")
            color: Theme.textMuted
            font.pixelSize: Theme.fontSmall
            wrapMode: Text.WordWrap
        }
        Repeater {
            model: root.elegidos
            PillButton {
                required property var modelData
                text: modelData.nombre
                icon: Theme.iconClose
                Accessible.name: Theme.tf("Quitar a {0}", modelData.nombre)
                onClicked: {
                    root.alterna(modelData)
                    busca.forceFocus()
                }
            }
        }
    }

    TextField {
        id: busca
        width: parent.width
        placeholder: Theme.t("Buscar un artista")
        onTextChanged: espera.restart()
        Keys.onReturnPressed: if (root.hallados.length && text.trim() !== "") { root.alterna(root.hallados[0]); busca.forceFocus() }
        Timer {
            id: espera
            interval: 350
            onTriggered: if (root.abierta && !root.montando) Library.buscarArtistas(busca.text)
        }
    }

    SectionLabel {
        width: parent.width
        text: busca.text.trim() !== "" ? Theme.t("Resultados") : Theme.t("Los que más escuchas")
    }

    ListView {
        id: filas
        // Con sitio a los lados para el aro del foco.
        x: -4
        width: parent.width + 8
        height: 6 * Theme.hit + 8
        topMargin: 4
        bottomMargin: 4
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.hallados
        WheelScroll { view: filas }
        delegate: Item {
            required property var modelData
            required property int index
            width: filas.width
            height: Theme.hit
            ChoiceRow {
                x: 4
                width: parent.width - 8
                text: modelData.nombre
                detail: modelData.detalle || ""
                chosen: root.elegidos.length >= 0 && root.puesto(modelData.nombre)
                opacity: chosen || root.elegidos.length < root.maximo ? 1 : 0.45
                onActiveFocusChanged: if (activeFocus) filas.positionViewAtIndex(index, ListView.Contain)
                onPicked: root.alterna(modelData)
            }
        }
    }

    Item {
        width: parent.width
        height: Theme.hit
        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - pon.width - 16
            text: root.error !== "" ? root.error
                : root.elegidos.length < 2 ? "" : Theme.t("Sonarán ellos y los que se les parecen, sin repetir.")
            color: root.error !== "" ? Theme.error : Theme.textMuted
            font.pixelSize: Theme.fontSmall
            wrapMode: Text.WordWrap
        }
        PillButton {
            id: pon
            anchors.right: parent.right
            primary: true
            icon: Theme.iconPlay
            enabled: root.elegidos.length >= 2 && !root.montando
            text: root.montando ? Theme.t("Mezclando…") : Theme.t("Mezclar")
            onClicked: root.monta()
        }
    }
}
