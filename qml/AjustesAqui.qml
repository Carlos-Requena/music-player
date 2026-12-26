import QtQuick
import QtQuick.Effects
import app.musicplayer

// Los ajustes de una pantalla, sin pasar por Opciones: salen junto al botón que los pide, y lo que se cambia se
// ve detrás al momento (ADR-51). Cuáles van en cada una, en `Ajustes.pantallas`.
FocusScope {
    id: root

    // La pantalla: «sonando», «letra» o «colecciones».
    property string que: ""
    readonly property var suya: Ajustes.pantallas[que] || ({ titulo: "", seccion: "", claves: [] })
    property bool abierto: false
    // La línea desplegada (la usa `LineaOpcion`).
    property string abierta: ""
    // El botón que los pidió, para volver a él si se llegó con el teclado; y dónde está.
    property Item boton: null
    property rect sitio
    // Lo que no deben tapar, porque es donde se ve lo que cambian (la letra): se ponen a su lado.
    property rect libre

    // «Todas las opciones»: ir a su sección.
    signal todas(string seccion)
    signal cerrado()

    function abre(cual, desde, sinTapar) {
        const donde = item => { const p = item.mapToItem(root, 0, 0); return Qt.rect(p.x, p.y, item.width, item.height) }
        sitio = donde(desde)
        libre = sinTapar ? donde(sinTapar) : Qt.rect(0, 0, 0, 0)
        boton = desde.activeFocus ? desde : null
        que = cual
        abierta = ""
        rollo.contentY = 0
        abierto = true
        forceActiveFocus()
    }
    function cierra() {
        if (!abierto)
            return
        abierto = false
        if (boton)
            boton.forceActiveFocus(Qt.TabFocusReason)
        else
            cerrado()
        boton = null
    }
    function muestra(item, alto) {
        const y = item.mapToItem(filas, 0, 0).y, falta = y + alto + 8 - rollo.contentY - rollo.tope
        if (y < rollo.contentY)
            rollo.contentY = Math.max(0, y - 8)
        else if (falta > 0)
            rollo.contentY = Math.min(y, rollo.contentY + falta)
    }

    property real shown: abierto ? 1 : 0
    Behavior on shown {
        enabled: !Theme.reducedMotion
        NumberAnimation { duration: root.abierto ? Theme.animFast : 100; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOutCurve }
    }
    visible: shown > 0.001

    CercoFoco { hoja: root; primero: todasLas; activo: root.abierto }
    Keys.onEscapePressed: root.cierra()
    Keys.onUpPressed: root.salta(false)
    Keys.onDownPressed: root.salta(true)
    function salta(adelante) {
        const ahora = Window.window ? Window.window.activeFocusItem : null
        let va = ahora ? ahora.nextItemInFocusChain(adelante) : null
        // De línea en línea: el interruptor es de la suya (se cambia con la barra espaciadora).
        if (va && va.deLinea === true)
            va = va.nextItemInFocusChain(adelante)
        if (va)
            va.forceActiveFocus(Qt.TabFocusReason)
    }

    // Un clic fuera los cierra, y ni él ni la rueda llegan a lo de debajo (como en `ContextMenu`).
    Item {
        anchors.fill: parent
        visible: root.abierto
        TapHandler {
            acceptedButtons: Qt.AllButtons
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: root.cierra()
        }
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            onWheel: wheel => wheel.accepted = true
        }
    }

    RectangularShadow {
        anchors.fill: panel
        anchors.topMargin: 6
        opacity: root.shown
        radius: Theme.radiusM
        blur: 28
        color: Theme.shadow
    }

    Glass {
        id: panel
        // Al lado de lo que no deben tapar, donde quepan. Si no, debajo del botón o encima, por el lado del que
        // esté más cerca.
        readonly property real alLado: root.libre.width <= 0 ? -1 : root.libre.x - width - 12 >= 12 ? root.libre.x - width - 12
                                     : root.libre.x + root.libre.width + width + 24 <= root.width ? root.libre.x + root.libre.width + 12 : -1
        readonly property bool abajo: root.sitio.y < root.height / 2
        readonly property bool derecha: root.sitio.x + root.sitio.width / 2 > root.width / 2
        readonly property real hueco: alLado >= 0 ? root.height - 48 : abajo ? root.height - root.sitio.y - root.sitio.height - 24 : root.sitio.y - 24
        width: 430
        height: Math.min(hueco, cabeza.height + filas.height + pie.height + 20)
        x: alLado >= 0 ? alLado : Math.max(12, Math.min(root.width - width - 12, derecha ? root.sitio.x + root.sitio.width - width : root.sitio.x))
        y: alLado >= 0 ? Math.max(24, Math.min(root.height - height - 24, root.sitio.y + root.sitio.height - height))
           : abajo ? root.sitio.y + root.sitio.height + 8 : root.sitio.y - height - 8
        radius: Theme.radiusM
        tint: Qt.rgba(Theme.ground.r, Theme.ground.g, Theme.ground.b, 0.94)
        opacity: root.shown
        scale: Theme.reducedMotion ? 1 : Theme.enterScale + (1 - Theme.enterScale) * root.shown
        transformOrigin: abajo ? (derecha ? Item.TopRight : Item.TopLeft) : (derecha ? Item.BottomRight : Item.BottomLeft)

        TapHandler {
            acceptedButtons: Qt.AllButtons
            gesturePolicy: TapHandler.ReleaseWithinBounds
        }

        SectionLabel {
            id: cabeza
            x: 24
            width: parent.width - 48
            height: 46
            verticalAlignment: Text.AlignVCenter
            text: Theme.t(root.suya.titulo)
        }

        Flickable {
            id: rollo
            readonly property real tope: panel.height - cabeza.height - pie.height - 20
            x: 10
            y: cabeza.height
            width: parent.width - 20
            height: tope
            contentHeight: filas.height
            clip: true
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds
            WheelScroll { view: rollo }

            Column {
                id: filas
                width: rollo.width
                Repeater {
                    model: root.visible ? root.suya.claves : []
                    LineaOpcion {
                        required property string modelData
                        clave: modelData
                        hoja: root
                    }
                }
            }
        }

        Item {
            id: pie
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 10
            height: Theme.hit + 6
            PillButton {
                id: todasLas
                anchors.bottom: parent.bottom
                x: 14
                text: Theme.t("Todas las opciones")
                onClicked: {
                    const donde = root.suya.seccion
                    root.abierto = false
                    root.boton = null
                    root.todas(donde)
                }
            }
        }
    }
}
