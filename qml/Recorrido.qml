import QtQuick
import app.musicplayer

// Por dónde va una lista larga (`view`) y un sitio del que tirar para saltar a cualquier parte. Solo existe si hay más
// de tres pantallas; asoma al desplazarse o al acercar el ratón al borde, y se va sola.
Item {
    id: root

    property Flickable view
    // Lo que tapan por arriba y por abajo la cabecera y la cápsula.
    property real arriba: 0
    property real abajo: 0

    readonly property real primero: view ? view.originY - view.topMargin : 0
    readonly property real tramo: view ? Math.max(1, view.contentHeight + view.topMargin + view.bottomMargin - view.height) : 1
    readonly property bool larga: view !== null && view.contentHeight > view.height * 3
    readonly property real carril: height - arriba - abajo
    readonly property real alto: Math.max(44, carril * Math.min(1, view ? view.height / Math.max(1, view.contentHeight) : 1))
    readonly property real parte: Math.max(0, Math.min(1, view ? (view.contentY - primero) / tramo : 0))
    readonly property bool encima: sobre.hovered || tira.active
    property bool reciente: false

    width: 24
    visible: larga && carril > 120

    Connections {
        target: root.visible ? root.view : null
        function onContentYChanged() {
            root.reciente = true
            calma.restart()
        }
    }
    Timer { id: calma; interval: 900; onTriggered: root.reciente = false }

    function va(y) {
        view.cancelFlick()
        view.contentY = primero + Math.max(0, Math.min(1, (y - arriba - alto / 2) / Math.max(1, carril - alto))) * tramo
    }

    Rectangle {
        anchors.right: parent.right
        anchors.rightMargin: 4
        y: root.arriba + (root.carril - root.alto) * root.parte
        width: root.encima ? 8 : 5
        height: root.alto
        radius: width / 2
        color: root.encima ? Theme.textMuted : Theme.textFaint
        opacity: root.encima ? 0.9 : root.reciente ? 0.6 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
        Behavior on width { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.animFast } }
    }

    HoverHandler { id: sobre }
    TapHandler {
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: punto => root.va(punto.position.y)
    }
    DragHandler {
        id: tira
        target: null
        xAxis.enabled: false
        dragThreshold: 2
        onCentroidChanged: if (active) root.va(centroid.position.y)
    }
}
