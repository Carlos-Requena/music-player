import QtQuick
import app.musicplayer

// Vista "Cubeta": los elementos se pasan de uno en uno, como discos en una caja de tienda.
FocusScope {
    id: root

    property var zonas: []
    property int index: 0

    readonly property var items: Catalog.allItems(zonas)
    readonly property var currentItem: items.length ? items[Math.min(index, items.length - 1)] : null

    readonly property real side: Math.min(400, height * 0.6, width * 0.36)
    readonly property real stackX: width * 0.3
    readonly property real frontY: height * 0.3

    signal activated(var item)

    onZonasChanged: index = 0

    function step(delta) {
        if (items.length)
            index = Math.max(0, Math.min(items.length - 1, index + delta))
    }

    Keys.onUpPressed: step(1)
    Keys.onDownPressed: step(-1)
    Keys.onRightPressed: step(1)
    Keys.onLeftPressed: step(-1)
    Keys.onReturnPressed: if (currentItem) activated(currentItem)
    Keys.onEnterPressed: if (currentItem) activated(currentItem)

    WheelHandler {
        property real travelled: 0
        onWheel: event => {
            travelled += event.angleDelta.y
            if (Math.abs(travelled) >= 120) {
                root.step(travelled > 0 ? -1 : 1)
                travelled = 0
            }
        }
    }

    Repeater {
        model: root.items

        Cover {
            id: disc
            required property var modelData
            required property int index

            // 0 = disco de delante; los siguientes asoman por detrás, cada vez más pequeños.
            readonly property int depth: index - root.index
            readonly property real shrink: Math.pow(0.94, Math.max(0, depth))

            thumb: modelData.thumb
            pixels: 544
            load: depth >= -1 && depth <= 5
            // Tamaño fijo y escala GPU pura desde el borde superior (sin `Behavior on width`).
            width: root.side
            height: root.side
            transformOrigin: Item.Top
            scale: shrink
            x: root.stackX - width / 2
            y: depth < 0 ? root.height : root.frontY - 40 * Math.max(0, depth)
            z: 100 - depth
            opacity: depth < 0 || depth > 4 ? 0 : 1
            visible: opacity > 0

            Behavior on y {
                enabled: !Theme.reducedMotion
                NumberAnimation {
                    duration: Theme.animMove
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.easeOutCurve
                }
            }
            Behavior on scale {
                enabled: !Theme.reducedMotion
                NumberAnimation {
                    duration: Theme.animMove
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.easeOutCurve
                }
            }
            Behavior on opacity {
                enabled: !Theme.reducedMotion
                NumberAnimation {
                    duration: Theme.animMove
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.easeOutCurve
                }
            }

            Rectangle {
                anchors.fill: parent
                color: "black"
                opacity: Math.min(0.6, 0.15 * Math.max(0, disc.depth))
            }

            // Clic derecho: menú con «Añadir a la lista temporal».
            TapHandler {
                acceptedButtons: Qt.RightButton
                onTapped: eventPoint => disc.Window.window.openMenu(disc.modelData, eventPoint.scenePosition)
            }

            TapHandler {
                onTapped: {
                    if (disc.depth === 0)
                        root.activated(disc.modelData)
                    else
                        root.index = disc.index
                    root.forceActiveFocus()
                }
            }
        }
    }

    // Frontal de la cubeta, del color de fondo de la skin. Sin rótulo de sección (la navegación ya
    // dice dónde estás, ADR-23): solo la posición, como la etiqueta de la caja.
    Rectangle {
        x: root.stackX - root.side / 2 - 34
        y: root.frontY + root.side - 44
        z: 150
        width: root.side + 68
        height: 120
        radius: Theme.radiusS
        border.width: 1
        border.color: Theme.glassBorder
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.tint(Theme.ground, Qt.rgba(1, 1, 1, 0.07)) }
            GradientStop { position: 1; color: Qt.tint(Theme.ground, Qt.rgba(1, 1, 1, 0.02)) }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 20
            text: root.items.length ? Theme.tf("{0} de {1}", root.index + 1, root.items.length) : ""
            color: Theme.textMuted
            font.pixelSize: Theme.fontSmall
            font.features: ({ "tnum": 1 })
        }
    }

    // S8 · Cartel de la tienda (zona «estanterias»): en la pared libre de la derecha, bajo el
    // título, la figura dentro de un marco muy tenue con el borde de arriba en prisma.
    Item {
        id: poster
        readonly property bool active: Theme.decoradoActivoEn("estanterias") && root.items.length > 0
        x: root.width * 0.56
        y: cubetaCaption.y + cubetaCaption.height + 28
        width: Math.min(root.width - x - Theme.margin, height * 0.78)
        height: Math.max(0, root.height - y - 24)
        visible: active && height >= 180

        Rectangle {
            anchors.fill: parent
            radius: Theme.radiusS
            color: "transparent"
            border.width: 1
            border.color: Theme.glassBorder
        }

        Rectangle {
            visible: Theme.prismOn
            x: Theme.radiusS
            width: parent.width - 2 * Theme.radiusS
            height: 2
            gradient: Theme.prismGradient
        }

        Decorado {
            anchors.fill: parent
            anchors.margins: parent.width * 0.05
            zona: "estanterias"
            align: Qt.AlignHCenter
            base: 0.45
            cap: 0.7
            edge: 0.08
            wanted: poster.visible && root.visible
        }
    }

    FocusedCaption {
        id: cubetaCaption
        x: root.width * 0.56
        y: root.frontY + 20
        width: root.width - x - Theme.margin
        alignment: Text.AlignLeft
        lines: 3
        item: root.currentItem
    }
}
