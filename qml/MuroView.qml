import QtQuick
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

    // Alto que tapa la cápsula por abajo: la lista llega hasta el borde y lo deja como margen.
    property real bottomInset: 0
    // «Protagonista» (Inicio): la primera de la primera zona ocupa 2 × 2 y las demás la rodean.
    property bool protagonista: false
    readonly property int heroCount: 1 + 2 * (cols - 2)

    // Cada zona se parte en filas de `cols`; solo la primera fila lleva el título.
    readonly property var rows: {
        const out = []
        for (const zona of zonas) {
            let i = 0
            if (protagonista && out.length === 0 && cols >= 4 && zona.items.length >= cols) {
                out.push({ titulo: zona.titulo, items: zona.items.slice(0, heroCount), hero: true })
                i = heroCount
            }
            for (; i < zona.items.length; i += cols)
                out.push({ titulo: i === 0 ? zona.titulo : "", items: zona.items.slice(i, i + cols), hero: false })
        }
        return out
    }

    readonly property var currentItem: {
        if (rows.length === 0)
            return null
        const items = rows[Math.min(row, rows.length - 1)].items
        return items[Math.min(col, items.length - 1)]
    }

    signal activated(var item)
    // Varias canciones a la vez (`Main`): sus pistas son las de estas carátulas.
    property Seleccion seleccion: null
    function sitio(item) {
        return seleccion && item && item.kind === "song" ? seleccion.lista.findIndex(t => t.videoId === item.videoId) : -1
    }
    // El puntero entra (`on`) o sale de un elemento: la ventana lo precarga si se queda en él.
    signal hinted(var item, bool on)

    onZonasChanged: {
        row = 0
        col = 0
    }
    onRowChanged: reveal()

    function moveRow(delta) {
        if (rows.length === 0)
            return
        // Dentro de la fila de la protagonista hay dos: se baja o se sube sin salir de ella.
        const lado = cols - 2, aqui = rows[row]
        if (aqui.hero && delta > 0 && col >= 1 && col <= lado && col + lado < aqui.items.length) {
            col += lado
            return
        }
        if (aqui.hero && delta < 0 && col > lado) {
            col -= lado
            return
        }
        // Columna en la que se ve la elegida, para caer debajo.
        const columna = !aqui.hero ? col : col === 0 ? 0 : 2 + (col - 1) % lado
        row = Math.max(0, Math.min(rows.length - 1, row + delta))
        const destino = rows[row]
        col = Math.min(!destino.hero ? columna : columna < 2 ? 0 : columna - 1 + (delta < 0 ? lado : 0), destino.items.length - 1)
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
        else if (bottom > flick.contentY + flick.height - bottomInset)
            flick.contentY = Math.min(top, bottom - flick.height + bottomInset)
    }

    Keys.onLeftPressed: moveCol(-1)
    Keys.onRightPressed: moveCol(1)
    Keys.onUpPressed: moveRow(-1)
    Keys.onDownPressed: moveRow(1)
    Keys.onReturnPressed: abre()
    Keys.onEnterPressed: abre()

    // La carátula elegida, para que salga volando también con el teclado.
    property Item elegidaCara: null
    function abre() {
        if (!currentItem)
            return
        Window.window.despega(elegidaCara)
        activated(currentItem)
    }

    // Una lista y no una columna con todas las filas: solo existen las filas a la vista y unas
    // pocas más (`cacheBuffer`), no las de toda la sección.
    ListView {
        id: flick
        anchors.fill: parent
        // Una lista vertical pone cada fila en x = 0: el margen va en la lista.
        leftMargin: root.pad
        // Sin etiqueta encima de la primera fila (una categoría de Explorar abierta), la carátula
        // elegida crece hacia arriba: se reserva el hueco para que su aro no se corte.
        topMargin: root.rows.length && root.rows[0].titulo === "" ? root.reach + 8 : 12
        bottomMargin: Math.max(48, root.reach + 8) + root.bottomInset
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

        // La pared entera se dobla apenas hacia el ratón.
        transform: Matrix4x4 {
            matrix: Theme.plane(flick.width, flick.height, -Camara.y * 6 * Theme.bend, Camara.x * 7 * Theme.bend, 0, 1700)
        }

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

            Item {
                id: huecos
                readonly property bool hero: rowItem.modelData.hero
                width: flick.width - 2 * root.pad
                height: hero ? 2 * root.tile + root.gap : root.tile

                Repeater {
                    model: rowItem.modelData.items

                    CartaViva {
                        id: cell
                        required property var modelData
                        required property int index
                        readonly property bool grande: huecos.hero && index === 0
                        // Sitio en la rejilla: con protagonista, las demás en dos filas a su derecha.
                        readonly property int columna: !huecos.hero ? index : grande ? 0 : 2 + (index - 1) % (root.cols - 2)
                        readonly property int filaDentro: huecos.hero && !grande ? Math.floor((index - 1) / (root.cols - 2)) : 0
                        // Lo que asoma por arriba o por abajo de la lista, de 0 a 1.
                        readonly property real arriba: rowItem.y + huecos.y + y - flick.contentY
                        readonly property real suelo: flick.height - root.bottomInset

                        x: columna * (root.tile + root.gap)
                        y: filaDentro * (root.tile + root.gap)
                        width: grande ? 2 * root.tile + root.gap : root.tile
                        height: width
                        thumb: modelData.thumb
                        titulo: modelData.title
                        subtitulo: modelData.subtitle || ""
                        videoId: modelData.kind === "song" ? modelData.videoId || "" : ""
                        // Opción `esquinas`; los artistas, siempre en círculo.
                        corner: modelData.kind === "artist" ? width / 2 : Theme.coverRadius(root.tile)
                        pixels: grande ? 544 : 320
                        protagonista: grande
                        crece: 1 + (Theme.chosenScale - 1) * root.tile / Math.max(1, width)
                        elegida: rowItem.index === root.row && index === root.col
                        onElegidaChanged: if (elegida) root.elegidaCara = cara
                        Component.onCompleted: if (elegida) root.elegidaCara = cara
                        hundida: Theme.reducedMotion || root.bottomInset === 0 ? 0
                               : Math.max(0, Math.min(1, Math.max((arriba + height * 0.45 - suelo) / (height * 0.75),
                                                                  (-arriba - height * 0.12) / (height * 0.8))))
                        // Solo descargan y ocupan memoria las filas a la vista o cerca.
                        cargar: rowItem.y + rowItem.height > flick.contentY - root.tile * 2
                                && rowItem.y < flick.contentY + flick.height + root.tile * 2

                        function abre() {
                            cell.Window.window.despega(cara)
                            root.activated(modelData)
                        }
                        onHinted: on => root.hinted(modelData, on)
                        // Clic derecho: menú con «Añadir a la lista temporal».
                        marcada: root.seleccion !== null && modelData.kind === "song" && root.seleccion.marcas[modelData.videoId] === true
                        onMenuRequested: donde => cell.Window.window.openMenu(marcada ? root.seleccion.paraMenu() : modelData, donde)
                        // Opción `clic`: «doble» (un clic elige, el doble abre o hace sonar) o «uno»
                        // (un clic ya lo abre o lo hace sonar).
                        onTapped: cuenta => {
                            root.row = rowItem.index
                            root.col = index
                            root.forceActiveFocus()
                            if (root.seleccion && root.seleccion.toca(root.sitio(modelData), teclas))
                                return
                            if (Theme.singleClick && cuenta === 1)
                                abre()
                        }
                        onDoubleTapped: if (!Theme.singleClick && teclas === Qt.NoModifier) abre()
                    }
                }
            }
        }
    }
}
