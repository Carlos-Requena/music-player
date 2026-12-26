import QtQuick
import app.musicplayer

// Franja para encontrar algo dentro de una lista (una playlist abierta, «Me gusta», Descargas):
// filtra mientras escribes y elige el orden, que se recuerda para esa lista (opción `orden:<clave>`).
// Solo enseña y pregunta: quien la usa filtra con `Catalog.arregla`. Con varias canciones elegidas
// (`seleccion`) dice cuántas y qué hacer con ellas, en el mismo sitio y con el mismo tamaño.
Glass {
    id: root

    // Lista a la que pertenece el orden: "megusta", "descargas" o un `playlistId`.
    property string clave
    // Cómo se llama su orden de siempre.
    property string deSerie: Theme.t("Orden de la lista")
    property int total: 0
    property int visibles: 0
    property bool cargando: false
    property Seleccion seleccion: null
    readonly property bool eligiendo: seleccion !== null && seleccion.hay

    readonly property string texto: campo.text
    readonly property string orden: clave !== "" ? AppSettings.opcion("orden:" + clave, AppSettings.revision) : ""
    // Solo las que llevan esta etiqueta del propietario; vacío, todas.
    property string etiqueta: ""
    // La que ya no existe no filtra.
    readonly property string conEtiqueta: Catalog.etiquetas.some(e => e.nombre === etiqueta) ? etiqueta : ""
    readonly property bool activa: texto.trim() !== "" || orden !== "" || conEtiqueta !== ""
    readonly property bool editing: campo.activeFocus

    // El campo toma el foco: buena ocasión para tener la lista entera.
    signal preparar()
    // Intro o ↓: a la lista.
    signal done()

    function edita() {
        campo.forceActiveFocus()
        campo.selectAll()
    }
    function escribe(texto) {
        campo.text = texto
        preparar()
    }
    function limpia() {
        campo.text = ""
        etiqueta = ""
    }
    onEtiquetaChanged: if (etiqueta !== "") preparar()
    onClaveChanged: limpia()
    onOrdenChanged: if (orden !== "" && visible) preparar()
    onVisibleChanged: if (visible && orden !== "") preparar()

    implicitWidth: 460
    implicitHeight: Theme.hit + 8
    radius: height / 2

    // ---- Filtrar y ordenar ----
    Item {
        anchors.fill: parent
        opacity: root.eligiendo ? 0 : 1
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Theme.animFast } }

        Icon {
            x: 18
            anchors.verticalCenter: parent.verticalCenter
            path: Theme.iconFilter
            size: 18
            color: root.texto !== "" ? Theme.text : Theme.textMuted
        }

        TextInput {
            id: campo
            anchors.left: parent.left
            anchors.leftMargin: 46
            anchors.right: borra.visible ? borra.left : cuenta.left
            anchors.rightMargin: 8
            height: parent.height
            verticalAlignment: TextInput.AlignVCenter
            color: Theme.text
            font.pixelSize: Theme.fontBase
            clip: true
            selectByMouse: true
            selectionColor: Theme.controlActive
            activeFocusOnTab: true
            Accessible.name: Theme.t("Filtrar")
            onActiveFocusChanged: if (activeFocus) root.preparar()
            onAccepted: root.done()
            Keys.onDownPressed: root.done()
            Keys.onEscapePressed: {
                if (text !== "")
                    text = ""
                else
                    root.done()
            }

            Text {
                anchors.fill: parent
                visible: campo.text === ""
                text: Theme.t("Filtrar")
                color: Theme.textMuted
                font: campo.font
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
            }
        }

        IconButton {
            id: borra
            visible: root.texto !== ""
            anchors.right: cuenta.left
            anchors.verticalCenter: parent.verticalCenter
            icon: Theme.iconClose
            iconSize: 14
            label: Theme.t("Quitar el filtro")
            onClicked: {
                root.limpia()
                campo.forceActiveFocus()
            }
        }

        Text {
            id: cuenta
            anchors.right: etiquetas.visible ? etiquetas.left : raya.visible ? raya.left : parent.right
            anchors.rightMargin: etiquetas.visible ? 4 : raya.visible ? 12 : 20
            anchors.verticalCenter: parent.verticalCenter
            text: root.cargando ? Theme.t("Cargando…")
                : root.texto.trim() !== "" || root.conEtiqueta !== "" ? Theme.tf("{0} de {1}", root.visibles, root.total)
                : root.total > 0 ? String(root.total) : ""
            color: Theme.textFaint
            font.pixelSize: Theme.fontSmall
            font.features: ({ "tnum": 1 })
        }

        // Por una etiqueta: solo si hay alguna.
        TabButton {
            id: etiquetas
            visible: Catalog.etiquetas.length > 0
            anchors.right: raya.visible ? raya.left : parent.right
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, 170)
            height: Theme.hit
            icon: Theme.iconTag
            text: root.conEtiqueta
            chosen: root.conEtiqueta !== ""
            navigate: false
            Accessible.name: root.conEtiqueta !== "" ? Theme.tf("Con la etiqueta «{0}»", root.conEtiqueta) : Theme.t("Filtrar por etiqueta")
            onClicked: {
                const opciones = Catalog.etiquetas.map(e => ({ id: "e:" + e.nombre, label: e.nombre, checked: e.nombre === root.conEtiqueta }))
                if (root.conEtiqueta !== "")
                    opciones.unshift({ id: "", label: Theme.t("Todas"), icon: Theme.iconClose })
                root.Window.window.openMenu({ kind: "elige", title: Theme.t("Filtrar por etiqueta"), opciones: opciones,
                                              elige: id => { root.etiqueta = id.slice(2) } }, etiquetas.mapToItem(null, 0, etiquetas.height + 6))
            }
        }

        Rectangle {
            id: raya
            visible: ordenar.visible
            anchors.right: ordenar.left
            anchors.verticalCenter: parent.verticalCenter
            width: 1
            height: 22
            color: Theme.glassBorder
        }

        // El orden, con su menú (el mismo del clic derecho).
        TabButton {
            id: ordenar
            // Una lista de paso («Relacionado», una categoría) no guarda orden.
            visible: root.clave !== ""
            anchors.right: parent.right
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            height: Theme.hit
            icon: Theme.iconSort
            text: root.orden === "" ? Theme.t("Ordenar") : Catalog.nombreOrden(root.orden, root.deSerie)
            chosen: false
            navigate: true
            Accessible.name: Theme.t("Ordenar")
            onClicked: {
                const punto = ordenar.mapToItem(null, 0, ordenar.height + 6)
                root.Window.window.openMenu({ kind: "orden", title: Theme.t("Ordenar"), clave: root.clave, deSerie: root.deSerie }, punto)
            }
        }
    }

    // ---- Con canciones elegidas ----
    component Accion: TabButton {
        property string que
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        height: Theme.hit
        chosen: false
        Accessible.role: Accessible.Button
        onClicked: root.actua(que, this)
    }
    // El menú de clic derecho hace el trabajo: aquí solo se elige qué.
    function actua(que, boton) {
        const ventana = root.Window.window
        if (que === "guardar" || que === "quitar") {
            ventana.openMenu(seleccion.paraMenu(que === "guardar" ? "listas" : "confirmarVarias"), boton.mapToItem(null, 0, boton.height + 6))
            return
        }
        ventana.haceConVarias(que, seleccion.paraMenu())
    }
    Item {
        anchors.fill: parent
        opacity: root.eligiendo ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Theme.animFast } }

        IconButton {
            id: suelta
            x: 4
            anchors.verticalCenter: parent.verticalCenter
            icon: Theme.iconClose
            iconSize: 16
            label: Theme.t("Soltar la selección")
            onClicked: root.seleccion.limpia()
        }
        Text {
            anchors.left: suelta.right
            anchors.leftMargin: 2
            anchors.right: acciones.left
            anchors.verticalCenter: parent.verticalCenter
            // Se queda mientras la franja se funde.
            property int ultimas: 0
            readonly property int ahora: root.seleccion ? root.seleccion.cuantas : 0
            onAhoraChanged: if (ahora > 0) ultimas = ahora
            text: ultimas === 1 ? Theme.t("1 elegida") : Theme.tf("{0} elegidas", ultimas)
            color: Theme.text
            font.pixelSize: Theme.fontBase
            font.weight: Font.DemiBold
            font.features: ({ "tnum": 1 })
            elide: Text.ElideRight
        }
        Row {
            id: acciones
            // Estrecha (junto a la franja de Descargas), solo los iconos.
            readonly property bool ancha: root.width >= 440
            anchors.right: parent.right
            anchors.rightMargin: 4
            height: parent.height
            Accion { que: "play"; icon: Theme.iconPlay; Accessible.name: Theme.t("Reproducir") }
            Accion { que: "cola"; icon: acciones.ancha ? "" : Theme.iconAddQueue; text: acciones.ancha ? Theme.t("Cola") : ""; Accessible.name: Theme.t("Añadir a la cola") }
            Accion { que: "guardar"; visible: Account.signedIn; icon: acciones.ancha ? "" : Theme.iconSaveList; text: acciones.ancha ? Theme.t("Guardar") : ""; Accessible.name: Theme.t("Guardar en una playlist") }
            Accion { que: "descargar"; visible: root.seleccion !== null && root.seleccion.origen !== "descargas"; icon: Theme.iconDownload; Accessible.name: Theme.t("Descargar") }
            Accion { que: "quitar"; visible: root.seleccion !== null && root.seleccion.origen !== ""; icon: acciones.ancha ? "" : Theme.iconTrash; text: acciones.ancha ? Theme.t("Quitar") : ""; Accessible.name: Theme.t("Quitar") }
        }
    }
}
