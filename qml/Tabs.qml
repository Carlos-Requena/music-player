import QtQuick
import app.musicplayer

// Pestañas o segmentos en fila (o en columna): `tabs` es `[{ id, label, icon? }]`, `current` el id
// elegido y `picked(id)` avisa al pulsar uno. Las cinco variantes de la app son esta pieza:
// navegación superior, Letra/Cola/Temporal del panel y de «Sonando», segmentos de Opciones y sus
// categorías. `navigate` sigue la regla de dos (ver `TabButton`); `fill` reparte el ancho a
// partes iguales; `well` pone el pozo oscuro detrás (dentro de un panel; la navegación superior
// va sobre vidrio y no lo lleva); `vertical`, en columna con el texto a la izquierda.
Item {
    id: root

    property var tabs: []
    property string current
    property bool navigate: true
    property bool fill: false
    property bool vertical: false
    property bool well: false
    property int fontSize: Theme.fontBase

    signal picked(string id)

    // El botón de la pestaña `id`, o null.
    function boton(id) {
        const at = tabs.findIndex(t => t.id === id)
        return at >= 0 ? repeater.itemAt(at) : null
    }

    readonly property int pad: well ? 4 : 0
    readonly property int activeIndex: {
        for (let i = 0; i < tabs.length; ++i)
            if (tabs[i].id === current)
                return i
        return -1
    }
    readonly property Item activeItem: activeIndex >= 0 && activeIndex < repeater.count ? repeater.itemAt(activeIndex) : null

    implicitWidth: row.implicitWidth + 2 * pad
    implicitHeight: row.implicitHeight + 2 * pad

    Rectangle {
        anchors.fill: parent
        visible: root.well
        radius: root.navigate ? height / 2 : Theme.radiusM
        color: Theme.well
    }

    // Indicador deslizante único (regla de dos: blanco en navegación, vidrio claro en segmentos).
    // Se asienta sin animar en el primer layout para evitar saltos desde (0, 0).
    Rectangle {
        id: indicator
        property bool settled: false
        readonly property bool hasTarget: root.activeItem !== null && root.activeItem.width > 0 && root.activeItem.height > 0
        readonly property bool animate: settled && root.visible && !Theme.reducedMotion

        onHasTargetChanged: {
            if (!hasTarget)
                settled = false
            else
                Qt.callLater(() => { if (indicator.hasTarget && root.visible) indicator.settled = true })
        }

        Connections {
            target: root
            function onVisibleChanged() {
                if (!root.visible)
                    indicator.settled = false
                else if (indicator.hasTarget)
                    Qt.callLater(() => { if (indicator.hasTarget && root.visible) indicator.settled = true })
            }
        }

        // Elástica (ADR-33): el borde que va por delante llega antes y el otro se queda atrás; la
        // píldora se estira al salir y se recoge al llegar.
        readonly property real quiereIzq: hasTarget ? row.x + root.activeItem.x : 0
        readonly property real quiereDer: hasTarget ? quiereIzq + root.activeItem.width : 0
        property bool aDerecha: true
        onQuiereIzqChanged: aDerecha = quiereIzq > izq
        property real izq: quiereIzq
        property real der: quiereDer
        x: izq
        y: hasTarget ? row.y + root.activeItem.y : 0
        width: Math.max(0, der - izq)
        height: hasTarget ? root.activeItem.height : 0
        radius: root.navigate ? height / 2 : Math.max(0, Theme.radiusM - 4)
        color: root.navigate ? Theme.text : Theme.controlActive
        opacity: hasTarget ? 1 : 0
        visible: opacity > 0

        Behavior on izq { enabled: indicator.animate; NumberAnimation { duration: indicator.aDerecha ? Theme.animSheet : Theme.animNormal; easing.type: indicator.aDerecha ? Easing.OutBack : Easing.OutCubic; easing.overshoot: 0.9 } }
        Behavior on der { enabled: indicator.animate; NumberAnimation { duration: indicator.aDerecha ? Theme.animNormal : Theme.animSheet; easing.type: indicator.aDerecha ? Easing.OutCubic : Easing.OutBack; easing.overshoot: 0.9 } }
        Behavior on y { enabled: indicator.animate; NumberAnimation { duration: Theme.animNormal; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOutCurve } }
        Behavior on height { enabled: indicator.animate; NumberAnimation { duration: Theme.animNormal; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOutCurve } }
        Behavior on opacity { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.animFast } }

        // M2: bajo la píldora blanca de la navegación, un hilo prismático de 2 px y 40 % del
        // ancho (la píldora sigue blanca: regla de dos). Viaja con ella.
        Rectangle {
            visible: Theme.prismOn && root.navigate && !root.vertical
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.bottom
            anchors.topMargin: 3
            width: parent.width * 0.4
            height: 2
            radius: height / 2
            gradient: Theme.prismGradient
        }
    }

    Grid {
        id: row
        x: root.pad
        y: root.pad
        columns: root.vertical ? 1 : Math.max(1, root.tabs.length)
        spacing: root.vertical || root.well ? 4 : 2

        Repeater {
            id: repeater
            model: root.tabs

            TabButton {
                required property var modelData

                width: root.vertical ? root.width - 2 * root.pad
                     : root.fill ? (root.width - 2 * root.pad - row.spacing * (root.tabs.length - 1)) / Math.max(1, root.tabs.length)
                     : implicitWidth
                text: modelData.label
                icon: modelData.icon || ""
                chosen: modelData.id === root.current
                navigate: root.navigate
                alignLeft: root.vertical
                externalIndicator: true
                fontSize: root.fontSize
                onClicked: root.picked(modelData.id)
            }
        }
    }
}
