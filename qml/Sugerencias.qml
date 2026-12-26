import QtQuick
import app.musicplayer

// Al pie de una playlist propia, canciones que encajarían en ella: «+» la añade y su fila se va. Se piden al
// llegar abajo desplazándose o, si la lista cabe entera, con un botón: nunca al abrirla.
Column {
    id: root

    property var detail: null
    // Se ha llegado al final de la lista desplazándola.
    property bool alFinal: false
    readonly property int porTanda: 7

    property int tanda: 0
    // Añadidas (o en camino): ya no salen.
    property var puestas: ({})
    readonly property var todas: Catalog.parse(Library.sugerencias)
    readonly property bool pedidas: Library.sugerencias !== "" || Library.sugerenciasLoading
    readonly property var visibles: todas.slice(tanda * porTanda, (tanda + 1) * porTanda)
    // Quedan bastantes para otra tanda: si no, se piden más (una corta movería el botón de su sitio).
    readonly property bool quedan: todas.length >= (tanda + 1) * porTanda + 6
    // El foco del teclado ha llegado a algo de aquí, que puede no estar a la vista.
    signal enfocado(var item)

    readonly property string lista: detail ? detail.playlistId || "" : ""
    onListaChanged: { tanda = 0; puestas = ({}) }
    onAlFinalChanged: if (alFinal && !pedidas) Library.loadSugerencias()
    onTodasChanged: tanda = 0

    function otras() {
        if (quedan)
            tanda++
        else
            Library.loadSugerencias()
    }
    // Una detrás de otra, para saber de cuál es cada respuesta.
    property var enCamino: []
    function anade(pista, sitio) {
        // Con el teclado, el foco pasa a la siguiente que queda.
        for (let i = sitio + 1; i < filas.count; ++i) {
            if (!filas.itemAt(i).puesta) {
                filas.itemAt(i).enfoca()
                break
            }
        }
        marca(pista.videoId, true)
        enCamino = enCamino.concat([{ lista: lista, titulo: detail.title, pista: pista }])
        if (enCamino.length === 1)
            manda()
    }
    function mio(item) {
        for (let i = item; i; i = i.parent)
            if (i === root)
                return true
        return false
    }
    function manda() {
        const va = enCamino[0]
        Library.addToPlaylist(va.lista, va.titulo, JSON.stringify(va.pista))
    }
    function marca(id, si) {
        const copia = Object.assign({}, puestas)
        copia[id] = si
        puestas = copia
    }
    Connections {
        target: Library
        enabled: root.enCamino.length > 0
        function onGuardado(mensaje, error) {
            // No ha podido: la fila vuelve. Si ha entrado, la lista la enseña en cuanto te paras.
            if (error)
                root.marca(root.enCamino[0].pista.videoId, false)
            else
                refresca.restart()
            root.enCamino = root.enCamino.slice(1)
            if (root.enCamino.length)
                root.manda()
        }
    }
    Timer {
        id: refresca
        interval: 1500
        onTriggered: Library.refrescaDetalle()
    }

    spacing: 4
    topPadding: 16

    Item {
        width: parent.width
        height: Theme.hit
        SectionLabel {
            x: 8
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - x - boton.width - 12
            text: Theme.t("Encajarían aquí")
        }
        PillButton {
            id: boton
            anchors.right: parent.right
            enabled: !Library.sugerenciasLoading
            onActiveFocusChanged: if (activeFocus) root.enfocado(this)
            icon: root.pedidas ? Theme.iconRefresh : ""
            text: Library.sugerenciasLoading ? Theme.t("Buscando…") : root.pedidas ? Theme.t("Otras") : Theme.t("Ver canciones")
            onClicked: root.otras()
        }
    }

    Text {
        x: 8
        visible: root.pedidas && !Library.sugerenciasLoading && root.todas.length === 0
        text: Theme.t("Ahora mismo no hay nada que sugerir.")
        color: Theme.textMuted
        font.pixelSize: Theme.fontSmall
    }

    Repeater {
        id: filas
        model: root.visibles

        Item {
            id: fila
            required property var modelData
            required property int index
            function enfoca() {
                if (root.Window.activeFocusItem && root.mio(root.Window.activeFocusItem))
                    mas.forceActiveFocus(Qt.TabFocusReason)
            }
            readonly property bool puesta: root.puestas[modelData.videoId] === true
            width: root.width
            height: puesta ? 0 : Theme.rowHeight
            opacity: puesta ? 0 : 1
            visible: height > 0.5
            clip: height < Theme.rowHeight
            Behavior on height { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.animNormal; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOutCurve } }
            Behavior on opacity { NumberAnimation { duration: Theme.animFast } }

            function suena() {
                Player.playItem(JSON.stringify({ kind: "song", title: modelData.title, subtitle: modelData.artist, artist: modelData.artist, thumb: modelData.thumb, videoId: modelData.videoId, browseId: "", playlistId: "" }))
            }

            TrackRow {
                id: cancion
                width: parent.width
                height: Theme.rowHeight
                title: fila.modelData.title
                artist: fila.modelData.artist
                thumb: fila.modelData.thumb
                duration: fila.modelData.duration
                rightInset: mas.width
                activeFocusOnTab: !fila.puesta
                onActiveFocusChanged: if (activeFocus) root.enfocado(this)
                chosen: activeFocus
                playing: Player.title === fila.modelData.title && Player.artist === fila.modelData.artist
                Keys.onReturnPressed: fila.suena()
                Accessible.onPressAction: fila.suena()
                TapHandler {
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: if (tapCount === 2 || Theme.singleClick) fila.suena()
                }
                TapHandler {
                    acceptedButtons: Qt.RightButton
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: punto => fila.Window.window.openMenu(fila.modelData, punto.scenePosition)
                }
            }
            IconButton {
                id: mas
                anchors.right: parent.right
                y: (Theme.rowHeight - height) / 2
                icon: Theme.iconPlus
                iconSize: 18
                onActiveFocusChanged: if (activeFocus) root.enfocado(this)
                label: Theme.tf("Añadir «{0}» a esta playlist", fila.modelData.title)
                onClicked: root.anade(fila.modelData, fila.index)
            }
        }
    }
}
