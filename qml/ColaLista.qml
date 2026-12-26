import QtQuick
import app.musicplayer

// Las filas de la cola de reproducción (`QueueList` les pone encima sus acciones): clic para saltar a una pista, clic derecho para su menú (lleva
// `queueIndex`) y arrastrar una fila para reordenarla.
//
// El modelo es el número de pistas, no la lista: así, al soltar una fila (la cola cambia pero
// no su tamaño) la vista no se reconstruye ni vuelve arriba; cada fila lee su pista de
// `Catalog.queue`.
ListView {
    id: root

    WheelScroll { view: root }

    readonly property int rowHeight: Theme.rowHeight
    // Al cambiar de pista: true = la que suena arriba del todo; false = basta con que se vea.
    property bool followTop: false
    // Fila elegida con un clic (opción `clic` en «doble»: el doble clic la hace sonar).
    property int chosen: -1

    // Arrastre en curso: fila que se arrastra (-1 ninguna), hueco donde caería, dónde se pulsó
    // (en coordenadas del contenido) y dónde está el puntero (en las de la vista).
    property int dragFrom: -1
    property int dragTo: -1
    property real pressY: 0
    property real pointerY: 0
    readonly property real dragShift: dragFrom < 0 ? 0 : pointerY + contentY - pressY
    // Al soltar, las filas vuelven a su sitio sin animarse (ya muestran el orden nuevo).
    property bool dropping: false

    // Algunas filas llevan encima una etiqueta: la primera de lo añadido al acabar lo elegido y la primera de
    // cada tramo (`seccion`, las épocas de «De entonces a hoy»). Sitio → texto.
    readonly property int rotuloAlto: 34
    readonly property var rotulos: {
        const out = {}, cola = Catalog.queue
        let tramo = ""
        for (let i = 0; i < cola.length; ++i) {
            const suyo = cola[i].seccion || ""
            if (suyo !== "" && suyo !== tramo) {
                out[i] = Theme.tramo(suyo)
                tramo = suyo
            }
        }
        if (Player.parecidasDesde >= 0)
            out[Player.parecidasDesde] = Theme.tf("Parecido a {0}", Player.parecidasA)
        return out
    }
    // Las filas han cambiado de sitio: el resalte vuelve al mover el ratón.
    onRotulosChanged: resalte.fila = null
    readonly property var conRotulo: Object.keys(rotulos).map(Number)
    // Lo que baja la fila `i` por las etiquetas que hay hasta ella.
    function bajada(i) {
        return conRotulo.filter(k => k <= i).length * rotuloAlto
    }

    clip: true
    boundsBehavior: Flickable.StopAtBounds
    interactive: dragFrom < 0
    model: Catalog.queue.length

    // S29: mientras «Radio sin fin» pide más canciones, una fila discreta al pie con la llama del
    // decorado (zona «panel») y un hilo prismático. Desaparece al llegar.
    footer: Item {
        width: root.width
        height: Player.radioLoading ? Theme.rowHeight : 0
        visible: height > 0

        Rectangle {
            anchors.fill: parent
            anchors.topMargin: 6
            anchors.bottomMargin: 6
            radius: Theme.radiusS
            color: "transparent"
            border.width: 1
            border.color: Theme.glassBorder
        }

        Rectangle {
            visible: Theme.prismOn
            x: Theme.radiusS
            y: 6
            width: parent.width - 2 * Theme.radiusS
            height: 1
            gradient: Theme.prismGradient
        }

        Decorado {
            id: radioFlame
            x: 8
            y: 10
            width: 32
            height: parent.height - 20
            zona: "panel"
            recorte: "llama"
            align: Qt.AlignHCenter
            valign: Qt.AlignVCenter
            edge: 0.08
            wanted: Player.radioLoading && root.visible
        }

        Text {
            x: radioFlame.shown > 0 ? 50 : 16
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - x - 12
            text: Theme.t("Buscando más canciones parecidas…")
            color: Theme.textMuted
            font.pixelSize: Theme.fontSmall
            elide: Text.ElideRight
        }
    }

    function follow() {
        if (dragFrom < 0 && count > 0)
            positionViewAtIndex(Math.max(0, Player.index), followTop ? ListView.Beginning : ListView.Contain)
    }
    onCountChanged: {
        chosen = -1
        follow()
    }
    onVisibleChanged: if (visible) follow()
    Connections {
        target: Player
        function onIndexChanged() { root.follow() }
    }

    function startDrag(index, y) {
        dragFrom = index
        dragTo = index
        pressY = y + contentY
        pointerY = y
    }

    onDragShiftChanged: {
        if (dragFrom < 0)
            return
        // El hueco más cercano: las etiquetas ocupan sitio pero no son filas.
        const y = dragFrom * rowHeight + bajada(dragFrom) + dragShift
        let mejor = Math.max(0, Math.min(count - 1, Math.floor(y / rowHeight)))
        while (mejor > 0 && Math.abs((mejor - 1) * rowHeight + bajada(mejor - 1) - y) <= Math.abs(mejor * rowHeight + bajada(mejor) - y))
            mejor--
        dragTo = mejor
    }

    function endDrag() {
        const from = dragFrom
        const to = dragTo
        dropping = true
        if (from >= 0 && to >= 0 && from !== to)
            Player.moveInQueue(from, to)
        dragFrom = -1
        dragTo = -1
        Qt.callLater(() => root.dropping = false)
    }

    // Arrastrando cerca de un borde, la lista se desplaza sola.
    Timer {
        readonly property int edge: 40
        running: root.dragFrom >= 0 && (root.pointerY < edge || root.pointerY > root.height - edge)
        interval: 16
        repeat: true
        onTriggered: {
            const step = root.pointerY < edge ? -8 : 8
            root.contentY = Math.max(0, Math.min(root.contentHeight - root.height, root.contentY + step))
        }
    }

    Recorrido {
        parent: root.parent
        view: root
        z: 3
        width: 14
        x: root.x + root.width - width + 6
        y: root.y
        height: root.height
        visible: root.visible && larga && root.dragFrom < 0
    }

    Resalte {
        id: resalte
        parent: root.contentItem
        radius: Theme.radiusS
        opacity: fila && root.dragFrom < 0 ? 1 : 0
    }

    // «Aleatorio que se ve»: al barajar, las filas que cambian caen en su sitio nuevo cada una por
    // su lado, como cartas.
    property real baraja: 0
    NumberAnimation { id: barajando; target: root; property: "baraja"; from: 1; to: 0; duration: Theme.animSheet * 1.4; easing.type: Easing.OutBack; easing.overshoot: 1.1 }
    Connections {
        target: Player
        function onBarajada() { if (!Theme.reducedMotion && root.visible) barajando.restart() }
    }

    delegate: Item {
        id: row
        required property int index
        readonly property var track: Catalog.queue[index] || ({ title: "", artist: "", thumb: "", duration: 0 })
        readonly property bool current: index === Player.index
        readonly property bool dragged: index === root.dragFrom
        // Desplazamiento mientras se arrastra: la fila arrastrada sigue al puntero y las que
        // quedan entre su sitio y el hueco se apartan una fila.
        readonly property real shift: dragged ? root.dragShift
            : root.dragFrom < 0 ? 0
            : root.dragFrom < root.dragTo && index > root.dragFrom && index <= root.dragTo ? -root.rowHeight
            : root.dragFrom > root.dragTo && index >= root.dragTo && index < root.dragFrom ? root.rowHeight
            : 0

        readonly property string rotulo: root.rotulos[index] || ""

        width: root.width
        height: root.rowHeight + (rotulo !== "" ? root.rotuloAlto : 0)
        z: dragged ? 2 : 0

        Loader {
            active: row.rotulo !== ""
            width: parent.width
            height: root.rotuloAlto
            sourceComponent: SectionLabel {
                leftPadding: 12
                rightPadding: 12
                bottomPadding: 6
                verticalAlignment: Text.AlignBottom
                text: row.rotulo
            }
        }

        // Reparto de cartas al barajar: solo las que van detrás de la que suena.
        readonly property real azar: Math.sin(index * 127.1 + 11.7)
        readonly property bool cae: root.baraja !== 0 && index > Player.index

        Accessible.role: Accessible.Button
        Accessible.name: track.title + ", " + track.artist
        Accessible.onPressAction: Player.playIndex(index)

        // La fila sin su etiqueta: es lo que se mueve.
        Item {
            id: cuerpo
            y: row.rotulo !== "" ? root.rotuloAlto : 0
            width: parent.width
            height: root.rowHeight
            rotation: row.cae ? row.azar * 5 * root.baraja : 0
            opacity: row.cae ? Math.min(1, 1.3 - root.baraja) : 1

            transform: Translate {
                x: row.cae ? row.azar * 90 * root.baraja : 0
                y: row.shift
                Behavior on y {
                    enabled: !row.dragged && !root.dropping
                    NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                }
            }

            TrackRow {
                anchors.fill: parent
                title: row.track.title
                artist: row.track.artist
                thumb: row.track.thumb
                duration: row.track.duration
                marca: Dj.marca(row.track.invitada)
                playing: row.current
                chosen: root.chosen === row.index && !row.dragged
                lifted: row.dragged
                // El fondo bajo el ratón lo pone `Resalte`.
                hoverEnabled: false
                hovered: mouse.containsMouse
            }

            // Un `MouseArea` y no gestores: con `preventStealing` la lista no se queda el arrastre
            // para desplazarse, y el clic no atraviesa a lo que hay debajo.
            MouseArea {
                id: mouse
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                hoverEnabled: true
                preventStealing: true
                onContainsMouseChanged: containsMouse ? resalte.entra(cuerpo) : resalte.sale(cuerpo)
                cursorShape: root.dragFrom >= 0 ? Qt.ClosedHandCursor : Qt.PointingHandCursor

                property bool moved: false
                property real startY: 0

                onPressed: event => {
                    moved = false
                    startY = mapToItem(root, event.x, event.y).y
                }
                onPositionChanged: event => {
                    if (!(event.buttons & Qt.LeftButton))
                        return
                    const y = mapToItem(root, event.x, event.y).y
                    if (!moved) {
                        if (Math.abs(y - startY) < 6)
                            return
                        moved = true
                        root.startDrag(row.index, startY)
                    }
                    root.pointerY = y
                }
                onReleased: if (moved) root.endDrag()
                onCanceled: if (moved) root.endDrag()
                // Un clic hace sonar o elige según la opción `clic`; el doble, siempre suena.
                onClicked: event => {
                    if (moved)
                        return
                    if (event.button === Qt.RightButton)
                        row.Window.window.openMenu(Object.assign({ queueIndex: row.index }, row.track),
                                                   mapToItem(null, event.x, event.y))
                    else if (Theme.singleClick)
                        Player.playIndex(row.index)
                    else
                        root.chosen = row.index
                }
                onDoubleClicked: event => {
                    if (!moved && event.button === Qt.LeftButton && !Theme.singleClick)
                        Player.playIndex(row.index)
                }
            }
        }
    }
}
