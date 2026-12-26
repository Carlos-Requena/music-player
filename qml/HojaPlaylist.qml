import QtQuick
import QtQuick.Effects
import app.musicplayer

// Hoja para crear una playlist o cambiar una propia: nombre, descripción y privacidad. Se abre con
// `crea(item)` (con una canción, un álbum o nada dentro) o `edita(playlist)`. Al editar espera a que
// llegue el detalle, que trae la descripción y la privacidad, y solo envía lo que cambia.
FocusScope {
    id: root

    // "" cerrada, "crear" o "editar".
    property string modo: ""
    // Lo que se mete en la playlist nueva, o la playlist que se edita.
    property var item: null
    property bool enviando: false
    property string privacidad: "PRIVATE"
    // Lo que tenía al abrirla, para enviar solo los cambios. `null` mientras no se sabe.
    property var antes: null

    readonly property bool abierta: modo !== ""
    readonly property bool editar: modo === "editar"
    readonly property bool lista: !editar || antes !== null
    readonly property bool vale: lista && !enviando && nombre.text.trim() !== ""

    signal closed()
    signal notified(string text, string id, bool error)

    property real shown: abierta ? 1 : 0
    Behavior on shown {
        enabled: !Theme.reducedMotion
        NumberAnimation {
            duration: root.abierta ? Theme.animNormal : Theme.animExit
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.easeOutCurve
        }
    }
    visible: shown > 0.001
    opacity: shown

    // `titulo`: el nombre que ya trae puesto.
    function crea(dentro, titulo) {
        item = dentro || null
        antes = null
        enviando = false
        nombre.text = titulo || ""
        descripcion.text = ""
        privacidad = "PRIVATE"
        modo = "crear"
        nombre.forceFocus()
    }

    function edita(playlist) {
        item = playlist
        antes = null
        enviando = false
        nombre.text = playlist.title
        descripcion.text = ""
        privacidad = ""
        modo = "editar"
        rellena()
        nombre.forceFocus()
    }

    // Los datos de la playlist, de su detalle abierto.
    function rellena() {
        const d = Catalog.detalle
        if (!editar || antes !== null || !d || Library.detalleLoading || d.playlistId !== item.playlistId)
            return
        if (!d.propia) {
            cierra()
            notified(Theme.t("Esta playlist no es tuya: no se puede cambiar"), "playlist", true)
            return
        }
        antes = { titulo: d.title, descripcion: d.descripcion || "", privacidad: d.privacidad || "" }
        nombre.text = antes.titulo
        descripcion.text = antes.descripcion
        privacidad = antes.privacidad
    }
    Connections {
        target: Library
        enabled: root.editar
        function onDetalleLoadingChanged() { root.rellena() }
        function onDetalleChanged() { root.rellena() }
    }

    function cierra() {
        if (!abierta)
            return
        modo = ""
        closed()
    }

    function envia() {
        if (!vale)
            return
        const titulo = nombre.text.trim(), texto = descripcion.text.trim()
        if (!editar) {
            enviando = true
            Library.createPlaylist(titulo, texto, privacidad, item ? JSON.stringify(item) : "", Account.name)
            return
        }
        const cambios = {}
        if (titulo !== antes.titulo)
            cambios.titulo = titulo
        if (texto !== antes.descripcion.trim())
            cambios.descripcion = texto
        if (privacidad !== antes.privacidad)
            cambios.privacidad = privacidad
        if (Object.keys(cambios).length === 0) {
            cierra()
            return
        }
        enviando = true
        Library.editPlaylist(item.playlistId, JSON.stringify(cambios))
    }

    // Si falla, la hoja se queda con lo escrito para volver a intentarlo.
    Connections {
        target: Library
        function onPlaylistCambiada(mensaje, error, playlistId, que) {
            if (!root.enviando || que !== (root.editar ? "cambiada" : "creada"))
                return
            root.enviando = false
            if (!error)
                root.cierra()
        }
    }

    CercoFoco { hoja: root; primero: cerrar; activo: root.abierta }
    Keys.onEscapePressed: root.cierra()

    Rectangle {
        anchors.fill: parent
        color: Theme.scrim
        TapHandler {
            acceptedButtons: Qt.AllButtons
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: root.cierra()
        }
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            hoverEnabled: true
            onWheel: wheel => wheel.accepted = true
        }
    }

    RectangularShadow {
        anchors.fill: panel
        offset.y: 24
        radius: panel.radius
        blur: 80
        color: Theme.shadow
    }

    component Etiqueta: Text {
        color: Theme.textMuted
        font.pixelSize: Theme.fontSmall
        font.weight: Font.DemiBold
    }

    Rectangle {
        id: panel
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(24, (parent.height - height) * 0.42) + (Theme.reducedMotion ? 0 : 14 * (1 - root.shown))
        width: Math.min(520, root.width - 64)
        height: contenido.height + 48
        radius: Theme.radiusL
        color: Qt.tint(Theme.ground, Theme.glass)
        border.width: 1
        border.color: Theme.glassBorder

        TapHandler { acceptedButtons: Qt.AllButtons; gesturePolicy: TapHandler.ReleaseWithinBounds }

        Column {
            id: contenido
            x: 24
            y: 24
            width: parent.width - 48
            spacing: 8

            Item {
                width: parent.width
                height: Theme.hit
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - cerrar.width - 8
                    text: root.editar ? Theme.t("Editar playlist") : Theme.t("Nueva playlist")
                    color: Theme.text
                    font.pixelSize: Theme.fontHeading
                    font.weight: Font.Bold
                    elide: Text.ElideRight
                }
                IconButton {
                    id: cerrar
                    anchors.right: parent.right
                    icon: Theme.iconClose
                    iconSize: 18
                    label: Theme.t("Cerrar")
                    onClicked: root.cierra()
                }
            }

            // Lo que se guardará dentro al crearla.
            Text {
                visible: !root.editar && root.item !== null
                width: parent.width
                bottomPadding: 6
                text: root.item ? root.item.pistas ? Theme.tf("Con {0} canciones dentro.", root.item.pistas.length) : Theme.tf("Con «{0}» dentro.", root.item.title) : ""
                color: Theme.textMuted
                font.pixelSize: Theme.fontSmall
                elide: Text.ElideRight
            }

            Etiqueta { text: Theme.t("Nombre") }
            TextField {
                id: nombre
                width: parent.width
                enabled: root.lista
                placeholder: Theme.t("Nombre de la playlist")
                Keys.onReturnPressed: root.envia()
                Keys.onEnterPressed: root.envia()
            }

            Etiqueta { topPadding: 8; text: Theme.t("Descripción") }
            TextField {
                id: descripcion
                width: parent.width
                enabled: root.lista
                placeholder: root.lista ? Theme.t("Opcional") : Theme.t("Cargando…")
                Keys.onReturnPressed: root.envia()
                Keys.onEnterPressed: root.envia()
            }

            Etiqueta { topPadding: 8; text: Theme.t("Quién puede verla") }
            Tabs {
                width: parent.width
                fill: true
                well: true
                navigate: false
                enabled: root.lista
                opacity: root.lista ? 1 : 0.45
                tabs: [{ id: "PRIVATE", label: Theme.t("Solo tú") }, { id: "UNLISTED", label: Theme.t("Con el enlace") }, { id: "PUBLIC", label: Theme.t("Todo el mundo") }]
                current: root.privacidad
                onPicked: id => root.privacidad = id
            }

            Row {
                anchors.right: parent.right
                topPadding: 16
                spacing: 10
                PillButton {
                    text: Theme.t("Cancelar")
                    onClicked: root.cierra()
                }
                PillButton {
                    primary: true
                    enabled: root.vale
                    text: root.enviando ? Theme.t("Guardando…") : root.editar ? Theme.t("Guardar") : Theme.t("Crear")
                    onClicked: root.envia()
                }
            }
        }
    }
}
