import QtQuick
import app.musicplayer

// Etiquetas de una canción o de varias: las que ya usas, para ponerlas y quitarlas, y una nueva. Cada una
// se puede renombrar o borrar entera desde su fila.
Hoja {
    id: root

    property var pistas: []
    // Las de cada pista (`[[nombre…]…]`).
    property var suyas: []
    // La que se está renombrando y la que espera la segunda pulsación para borrarse.
    property string editando: ""
    property string borrando: ""

    titulo: pistas.length === 1 ? Theme.tf("Etiquetas de «{0}»", pistas[0].title) : Theme.tf("Etiquetas de {0} canciones", pistas.length)

    function abre(lista) {
        pistas = lista.filter(p => p && p.videoId).map(p => ({
            title: p.title || "", artist: p.artist || Catalog.artistaDe(p), album: p.album || "", thumb: p.thumb || "", videoId: p.videoId, duration: p.duration || 0
        }))
        if (!pistas.length)
            return
        editando = ""
        borrando = ""
        nueva.text = ""
        mira()
        abierta = true
        nueva.forceFocus()
    }
    function mira() {
        suyas = Catalog.parse(Mias.etiquetasDe(JSON.stringify(pistas)))
    }
    function cuantas(nombre) {
        return suyas.filter(s => s.indexOf(nombre) >= 0).length
    }
    function pon(nombre, si) {
        borrando = ""
        Mias.etiquetar(JSON.stringify(pistas), nombre, si)
    }
    function crea() {
        if (nueva.text.trim() === "")
            return
        pon(nueva.text, true)
        nueva.text = ""
    }
    // Ir a otra cosa es haberse echado atrás.
    onPulsada: borrando = ""

    Connections {
        target: Mias
        enabled: root.abierta
        function onEtiquetasChanged() { root.mira() }
    }

    Row {
        width: parent.width
        spacing: 10
        TextField {
            id: nueva
            width: parent.width - anade.width - 10
            placeholder: Theme.t("Una etiqueta nueva: gimnasio, con mamá…")
            onTextChanged: root.borrando = ""
            Keys.onReturnPressed: root.crea()
            Keys.onEnterPressed: root.crea()
        }
        PillButton {
            id: anade
            text: Theme.t("Añadir")
            enabled: nueva.text.trim() !== ""
            onClicked: root.crea()
        }
    }

    Column {
        width: parent.width

        Repeater {
            // Por número y no por la lista: al marcar una, las filas (y el foco) se quedan.
            model: Catalog.etiquetas.length

            Item {
                id: fila
                required property int index
                readonly property var modelData: Catalog.etiquetas[index] || ({ nombre: "", cuantas: 0 })
                readonly property string nombre: modelData.nombre
                readonly property int puestas: root.suyas.length ? root.cuantas(nombre) : 0
                readonly property bool cerca: elige.hovered || elige.activeFocus || sobre.hovered || renombra.activeFocus || borra.activeFocus
                width: parent.width
                height: Theme.hit

                HoverHandler { id: sobre }

                ChoiceRow {
                    id: elige
                    visible: root.editando !== fila.nombre
                    text: fila.nombre
                    detail: fila.modelData.cuantas === 1 ? Theme.tf("{0} canción", 1) : Theme.tf("{0} canciones", fila.modelData.cuantas)
                    chosen: fila.puestas > 0 && fila.puestas === root.pistas.length
                    medias: fila.puestas > 0 && fila.puestas < root.pistas.length
                    rightInset: botones.width
                    onPicked: root.pon(fila.nombre, !chosen)
                }

                Row {
                    id: botones
                    visible: root.editando !== fila.nombre
                    anchors.right: parent.right
                    opacity: fila.cerca || root.borrando === fila.nombre ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
                    IconButton {
                        id: renombra
                        icon: Theme.iconEdit
                        iconSize: 16
                        foreground: Theme.textMuted
                        label: Theme.tf("Renombrar «{0}»", fila.nombre)
                        onClicked: {
                            root.borrando = ""
                            root.editando = fila.nombre
                            campo.text = fila.nombre
                            campo.forceFocus()
                        }
                    }
                    IconButton {
                        id: borra
                        icon: Theme.iconTrash
                        iconSize: 16
                        // La segunda pulsación la borra de todas sus canciones.
                        foreground: root.borrando === fila.nombre ? Theme.error : Theme.textMuted
                        label: root.borrando === fila.nombre ? Theme.tf("Pulsa otra vez para borrar «{0}» de todas sus canciones", fila.nombre)
                                                             : Theme.tf("Borrar «{0}»", fila.nombre)
                        onClicked: {
                            const nombre = fila.nombre, segunda = root.borrando === nombre
                            root.borrando = segunda ? "" : nombre
                            if (segunda)
                                Mias.borrarEtiqueta(nombre)
                        }
                    }
                }

                TextField {
                    id: campo
                    visible: root.editando === fila.nombre
                    width: parent.width
                    function acaba(guarda) {
                        const nombre = fila.nombre
                        if (root.editando !== nombre)
                            return
                        // Con Intro o Esc el foco sigue aquí: vuelve a la fila. Si ya se ha ido, no se toca.
                        const suyo = root.Window.activeFocusItem && root.Window.activeFocusItem.parent === campo
                        root.editando = ""
                        if (guarda && text.trim() !== "" && text !== nombre)
                            Mias.renombrarEtiqueta(nombre, text)
                        if (suyo)
                            elige.forceActiveFocus()
                    }
                    onCommitted: acaba(true)
                    Keys.onEscapePressed: acaba(false)
                }
            }
        }
    }

    Text {
        width: parent.width
        visible: Catalog.etiquetas.length === 0 || root.borrando !== ""
        text: root.borrando !== "" ? Theme.tf("Pulsa otra vez para borrar «{0}» de todas sus canciones", root.borrando)
                                   : Theme.t("Aún no tienes ninguna. Valen para la canción, también si la pones desde otro disco.")
        color: root.borrando !== "" ? Theme.error : Theme.textMuted
        font.pixelSize: Theme.fontSmall
        wrapMode: Text.WordWrap
    }
}
