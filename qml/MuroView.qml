import QtQuick
import QtQuick.Effects
import app.musicplayer

// Vista "Muro": cuadrícula de carátulas agrupada por zonas, con la enfocada ampliada.
FocusScope {
    id: root

    property var zonas: []
    // Opciones › Disposición › Carátulas del Muro.
    property int cols: {
        const size = AppSettings.opcion("caratulas", AppSettings.revision)
        return size === "pequenas" ? 8 : size === "grandes" ? 4 : 6
    }
    property int row: 0
    property int col: 0

    // Borde izquierdo y derecho (en una categoría de Explorar abierta, medio margen: ya va tras su carátula).
    property real margin: Theme.margin
    // La elegida destaca mucho (×`Theme.chosenScale`, aro blanco y prisma): lo que sobresale por
    // cada lado (`reach`, medido sobre una carátula algo mayor que la real, así nunca se queda
    // corto) marca el hueco entre carátulas y entre filas, el borde y el espacio bajo cada
    // etiqueta. Con una vecina bajo el ratón (que también crece) siguen sin tocarse.
    readonly property real roughTile: Math.max(0, (width - 2 * margin - (cols - 1) * 18) / cols)
    readonly property real reach: Theme.selectReach(roughTile, Theme.chosenScale)
    readonly property real clearance: Math.max(6, Theme.litReach(roughTile) + 2)
    readonly property real gap: Math.max(18, reach + clearance)
    // Borde: el margen pedido, o más si el aro de la primera o la última columna no cabe.
    readonly property real pad: Math.max(margin, reach + 6)
    readonly property real tile: Math.max(0, (width - 2 * pad - (cols - 1) * gap) / cols)

    // Cada zona se parte en filas de `cols`; solo la primera fila lleva el título.
    readonly property var rows: {
        const out = []
        for (const zona of zonas)
            for (let i = 0; i < zona.items.length; i += cols)
                out.push({ titulo: i === 0 ? zona.titulo : "", items: zona.items.slice(i, i + cols) })
        return out
    }

    readonly property var currentItem: {
        if (rows.length === 0)
            return null
        const items = rows[Math.min(row, rows.length - 1)].items
        return items[Math.min(col, items.length - 1)]
    }

    // Bajo el ratón: con la opción `clic` en «uno» su nombre sale abajo, como el de la elegida
    // (un clic ya la abre, así que no hay que elegirla para leerlo).
    property var hoverItem: null
    readonly property var shownItem: Theme.singleClick && hoverItem ? hoverItem : currentItem

    signal activated(var item)
    // El puntero entra (`on`) o sale de un elemento: la ventana lo precarga si se queda en él.
    signal hinted(var item, bool on)

    onZonasChanged: {
        hoverItem = null
        row = 0
        col = 0
    }
    onRowChanged: reveal()

    function moveRow(delta) {
        if (rows.length === 0)
            return
        row = Math.max(0, Math.min(rows.length - 1, row + delta))
        col = Math.min(col, rows[row].items.length - 1)
    }

    function moveCol(delta) {
        if (rows.length === 0)
            return
        col = Math.max(0, Math.min(rows[row].items.length - 1, col + delta))
    }

    function reveal() {
        const target = flick.itemAtIndex(row)
        // Una fila lejana aún no existe (la lista solo crea las cercanas): se lleva a la vista
        // sin animar y la siguiente vez ya existe.
        if (!target) {
            flick.positionViewAtIndex(row, ListView.Contain)
            return
        }
        const top = target.y - root.reach - 8
        const bottom = target.y + target.height + root.reach + 8
        if (top < flick.contentY)
            flick.contentY = Math.max(flick.originY - flick.topMargin, top)
        else if (bottom > flick.contentY + flick.height)
            flick.contentY = bottom - flick.height
    }

    Keys.onLeftPressed: moveCol(-1)
    Keys.onRightPressed: moveCol(1)
    Keys.onUpPressed: moveRow(-1)
    Keys.onDownPressed: moveRow(1)
    Keys.onReturnPressed: if (currentItem) activated(currentItem)
    Keys.onEnterPressed: if (currentItem) activated(currentItem)

    // Una lista y no una columna con todas las filas: solo existen las filas a la vista y unas
    // pocas más (`cacheBuffer`), no las de toda la sección.
    ListView {
        id: flick
        anchors.fill: parent
        anchors.bottomMargin: info.height
        // Una lista vertical pone cada fila en x = 0: el margen va en la lista.
        leftMargin: root.pad
        // Sin etiqueta encima de la primera fila (una categoría de Explorar abierta), la carátula
        // elegida crece hacia arriba: se reserva el hueco para que su aro no se corte.
        topMargin: root.rows.length && root.rows[0].titulo === "" ? root.reach + 8 : 12
        bottomMargin: Math.max(48, root.reach + 8)
        // Entre filas, el mismo hueco que entre columnas: el aro de la elegida no llega a la fila
        // de arriba ni a la de abajo.
        spacing: root.gap
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        cacheBuffer: Math.max(0, Math.round(root.tile * 2))
        model: root.rows

        Behavior on contentY {
            enabled: !Theme.reducedMotion
            NumberAnimation {
                duration: Theme.animMove
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.easeOutCurve
            }
        }

        WheelScroll { view: flick; behaviorAnimates: true }

        // S23: fin de la sección. La figura entera del decorado (zona «muro»), fundida con el
        // fondo, junto al recuento y «Volver arriba». La figura solo se carga con el pie a la
        // vista.
        footer: Item {
            id: muroEnd
            readonly property bool inView: y - flick.contentY < flick.height
            readonly property bool painting: inView && root.visible && muroArt.source !== ""
            onPaintingChanged: Theme.decorFondoPaused = painting
            Component.onDestruction: if (painting) Theme.decorFondoPaused = false
            readonly property int total: root.zonas.reduce((sum, zona) => sum + zona.items.length, 0)
            width: flick.width - root.pad * 2
            height: root.rows.length > 1 ? Math.round(Math.max(150, 230 * Theme.decorScale)) : 0
            visible: height > 0

            Decorado {
                id: muroArt
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.topMargin: 8
                width: parent.width * 0.42
                height: parent.height - 8
                zona: "muro"
                maxHeight: 230
                minHeight: 90
                base: 0.85
                edge: 0.14
                fadeTop: 0.18
                wanted: muroEnd.inView && root.visible
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                x: 0
                width: parent.width - (muroArt.shown > 0 ? muroArt.width : 0) - 24
                spacing: 12

                Rectangle {
                    width: Math.min(parent.width, 260)
                    height: 1
                    color: Theme.glassBorder
                    gradient: Theme.prismOn ? Theme.prismGradient : null
                }

                Text {
                    text: muroEnd.total === 1 ? Theme.t("Fin · 1 elemento") : Theme.tf("Fin · {0} elementos", muroEnd.total)
                    color: Theme.textMuted
                    font.pixelSize: Theme.fontSmall
                }

                PillButton {
                    text: Theme.t("Volver arriba")
                    onClicked: {
                        root.row = 0
                        root.col = 0
                        flick.positionViewAtBeginning()
                    }
                }
            }
        }

        delegate: Column {
            id: rowItem
            required property var modelData
            required property int index

            // Hueco bajo la etiqueta: la carátula elegida crece y su aro y su prisma no deben pisarla.
            spacing: root.reach + 8
            z: index === root.row ? 2 : 1

            SectionLabel {
                visible: text.length > 0
                text: rowItem.modelData.titulo
                height: 20
                verticalAlignment: Text.AlignVCenter
            }

            Row {
                spacing: root.gap

                Repeater {
                    model: rowItem.modelData.items

                    Item {
                        id: cell
                        required property var modelData
                        required property int index
                        readonly property bool current: rowItem.index === root.row && index === root.col
                        // Bajo el ratón, con la opción `brillo`: crece un poco y brilla con el color
                        // de su carátula, como las tarjetas de Explorar.
                        readonly property bool lit: hover.hovered && Theme.hoverGlow
                        // Opción `esquinas`; los artistas, siempre en círculo.
                        readonly property real corner: modelData.kind === "artist" ? width / 2 : Theme.coverRadius(width)

                        width: root.tile
                        height: root.tile
                        z: current ? 3 : lit ? 2 : 1
                        scale: (!Theme.reducedMotion && tap.pressed ? Theme.pressScale : 1) * (current ? Theme.chosenScale : lit ? Theme.litScale : 1)

                        Accessible.role: Accessible.Button
                        Accessible.name: modelData.title + ", " + modelData.subtitle

                        Behavior on scale {
                            enabled: !Theme.reducedMotion
                            NumberAnimation {
                                duration: tap.pressed ? Theme.animPress : Theme.animFast
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Theme.easeOutCurve
                            }
                        }

                        // Halo y sonda de color: solo existen en la carátula bajo el ratón (una sonda
                        // por carátula serían decenas de lienzos). La sonda queda tapada por la carátula.
                        Loader {
                            id: glowBack
                            anchors.fill: parent
                            property real glowOpacity: cell.lit ? 0.7 : 0
                            Behavior on glowOpacity {
                                enabled: !Theme.reducedMotion
                                NumberAnimation {
                                    duration: Theme.animFast
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: Theme.easeOutCurve
                                }
                            }
                            active: cell.lit || glowOpacity > 0.001
                            readonly property color glow: item ? Theme.glow(item.tint) : Theme.text
                            sourceComponent: Item {
                                property alias tint: probe.tint

                                RectangularShadow {
                                    anchors.fill: parent
                                    radius: cell.corner
                                    blur: 36
                                    spread: 3
                                    color: glowBack.glow
                                    opacity: glowBack.glowOpacity
                                }

                                TintProbe {
                                    id: probe
                                    anchors.centerIn: parent
                                    thumb: cell.modelData.thumb
                                }
                            }
                        }

                        Cover {
                            anchors.fill: parent
                            radius: cell.corner
                            thumb: cell.modelData.thumb
                            // Solo descargan y ocupan memoria las filas a la vista o cerca.
                            load: rowItem.y + rowItem.height > flick.contentY - root.tile * 2
                                  && rowItem.y < flick.contentY + flick.height + root.tile * 2
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: cell.corner
                            color: "black"
                            opacity: cell.current || cell.lit ? 0 : 0.24
                            Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
                        }

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: -Theme.ringGap
                            radius: cell.corner + Theme.ringGap
                            color: "transparent"
                            border.width: Theme.cursorWidth
                            border.color: Theme.text
                            opacity: cell.current ? 1 : 0
                            visible: opacity > 0.001

                            Behavior on opacity {
                                enabled: !Theme.reducedMotion
                                NumberAnimation {
                                    duration: Theme.animFast
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: Theme.easeOutCurve
                                }
                            }

                            // M3: por fuera del aro blanco de la elegida, un halo prismático.
                            Prisma {
                                visible: Theme.prismOn
                                anchors.fill: parent
                                anchors.margins: -Theme.ringGap
                                radius: parent.radius + Theme.ringGap
                                lineWidth: 2
                                opacity: 0.9
                            }
                        }

                        // Brillo: reflejo de luz arriba y borde del color de la carátula.
                        Rectangle {
                            anchors.fill: parent
                            radius: cell.corner
                            opacity: cell.lit && !cell.current ? 1 : 0
                            visible: opacity > 0
                            gradient: Gradient {
                                GradientStop { position: 0.0; color: Qt.rgba(glowBack.glow.r, glowBack.glow.g, glowBack.glow.b, 0.2) }
                                GradientStop { position: 0.45; color: Qt.rgba(glowBack.glow.r, glowBack.glow.g, glowBack.glow.b, 0) }
                            }
                            border.width: 1.5
                            border.color: Qt.rgba(glowBack.glow.r, glowBack.glow.g, glowBack.glow.b, 0.85)
                            Behavior on opacity {
                                enabled: !Theme.reducedMotion
                                NumberAnimation {
                                    duration: Theme.animFast
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: Theme.easeOutCurve
                                }
                            }
                        }

                        HoverHandler {
                            id: hover
                            cursorShape: Qt.PointingHandCursor
                            onHoveredChanged: {
                                root.hinted(cell.modelData, hovered)
                                if (hovered)
                                    root.hoverItem = cell.modelData
                                else if (root.hoverItem === cell.modelData)
                                    root.hoverItem = null
                            }
                        }

                        // Clic derecho: menú con «Añadir a la lista temporal».
                        TapHandler {
                            acceptedButtons: Qt.RightButton
                            onTapped: eventPoint => cell.Window.window.openMenu(cell.modelData, eventPoint.scenePosition)
                        }

                        TapHandler {
                            id: tap
                            // Opción `clic`: «doble» (un clic elige, el doble abre o hace sonar)
                            // o «uno» (un clic ya lo abre o lo hace sonar).
                            onTapped: {
                                root.row = rowItem.index
                                root.col = cell.index
                                root.forceActiveFocus()
                                if (Theme.singleClick && tapCount === 1)
                                    root.activated(cell.modelData)
                            }
                            onDoubleTapped: if (!Theme.singleClick) root.activated(cell.modelData)
                        }
                    }
                }
            }
        }
    }

    FocusedCaption {
        id: info
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        width: parent.width - 2 * root.margin
        height: 100
        // Separado de la última fila de carátulas.
        topPadding: 16
        item: root.shownItem
    }
}
