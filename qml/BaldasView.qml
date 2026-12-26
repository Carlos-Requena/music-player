import QtQuick
import QtQuick.Effects
import app.musicplayer

// Vista «Pared de baldas»: la colección ordenada en hasta tres baldas iluminadas de lomos 3D
// (a la derecha) y un atril limpio para la carátula protagonista (a la izquierda), con la regleta
// de colores persistente debajo. Al elegir cualquier disco, su lomo asoma ligeramente de su balda
// y su portada luce en grande en el atril sin tapar ni bloquear jamás ningún otro lomo.
FocusScope {
    id: root

    property var zonas: []
    // Sección (y categoría) que se ve: al cambiar, la pared vuelve al principio. No se pinta.
    property string seccion: ""
    property int index: 0

    readonly property var items: Catalog.allItems(zonas)
    readonly property var currentItem: items.length ? items[Math.min(index, items.length - 1)] : null

    signal activated(var item)
    // El puntero entra (`on`) o sale de un elemento: la ventana lo precarga si se queda en él.
    signal hinted(var item, bool on)

    // ---- Reparto en baldas ----
    // 1 balda con pocos discos, 2 con una colección mediana, 3 con colecciones grandes.
    readonly property int shelfCount: items.length <= 12 ? 1 : items.length <= 28 ? 2 : 3
    readonly property int perShelf: items.length > 0 ? Math.ceil(items.length / shelfCount) : 1
    readonly property int currentShelf: Math.min(shelfCount - 1, Math.floor(index / perShelf))
    readonly property int currentCol: index - currentShelf * perShelf

    // ---- Geometría, proporcional al espacio ----
    readonly property real rulerAreaH: items.length > 1 ? Theme.hit + 22 : 12
    readonly property real bodyTop: 12
    readonly property real bodyH: Math.max(260, height - bodyTop - rulerAreaH)
    readonly property real heroSide: Math.max(196, Math.min(340, width * 0.24, bodyH * 0.60))
    readonly property real heroGap: Math.round(Math.max(36, width * 0.032))
    readonly property real wallX: Theme.margin + heroSide + heroGap
    readonly property real wallW: Math.max(280, width - wallX - Theme.margin)
    readonly property real wallH: Math.min(bodyH - 8, shelfCount * 204)
    readonly property real wallY: bodyTop + Math.max(0, (bodyH - wallH) / 2)
    readonly property real slotH: Math.floor(wallH / shelfCount)
    readonly property real spineH: Math.max(106, slotH - 42)
    readonly property real spineGap: 4
    readonly property real spineW: Math.max(32, Math.min(44, Math.floor((wallW - 24) / Math.max(1, perShelf)) - spineGap))
    readonly property real shelfRowW: perShelf * (spineW + spineGap) - spineGap + 24

    function withAlpha(c, alpha) {
        return Qt.rgba(c.r, c.g, c.b, alpha)
    }

    onSeccionChanged: index = 0
    onItemsChanged: {
        if (index >= items.length)
            index = Math.max(0, items.length - 1)
        regleta.requestPaint()
        prober.next()
    }
    Component.onCompleted: prober.next()
    onVisibleChanged: {
        if (visible)
            prober.next()
        else
            prober.stop()
    }

    function step(delta) {
        if (items.length)
            index = Math.max(0, Math.min(items.length - 1, index + delta))
    }

    function stepRow(deltaRows) {
        if (!items.length || shelfCount <= 1)
            return
        const targetShelf = Math.max(0, Math.min(shelfCount - 1, currentShelf + deltaRows))
        const target = Math.min(items.length - 1, targetShelf * perShelf + currentCol)
        index = target
    }

    Keys.onLeftPressed: step(-1)
    Keys.onRightPressed: step(1)
    Keys.onUpPressed: stepRow(-1)
    Keys.onDownPressed: stepRow(1)
    Keys.onReturnPressed: if (currentItem) activated(currentItem)
    Keys.onEnterPressed: if (currentItem) activated(currentItem)

    WheelHandler {
        property real travelled: 0
        onWheel: event => {
            travelled += event.angleDelta.y + event.angleDelta.x
            const steps = Math.trunc(travelled / 120)
            if (steps !== 0) {
                root.step(-steps)
                travelled -= steps * 120
            }
        }
    }

    // Color de la elegida, para el halo del atril y el brillo de la balda.
    TintProbe {
        id: currentTint
        x: -width
        thumb: root.currentItem ? root.currentItem.thumb : ""
    }

    // ---- Colores de los lomos y de la regleta ----
    // Comparte la caché persistente de Rust (`AppSettings.tintes`, `<caché>/musicplayer/tintes.json`)
    // con Mesa de luz: los lomos y la regleta se colorean al instante y la sonda solo mide las
    // carátulas nuevas (miniaturas de 60 px descargadas al momento).
    property var tintCache: loadTints()
    property int tintRevision: 0
    onTintRevisionChanged: regleta.requestPaint()

    function loadTints() {
        try {
            return JSON.parse(AppSettings.tintes()) || {}
        } catch (error) {
            return {}
        }
    }

    function tintKey(thumb) {
        return (thumb || "").replace(/=w\d+-h\d+[^\/=]*$/, "")
    }

    function tintOf(item, revision) {
        const t = item ? tintCache[tintKey(item.thumb)] : undefined
        const base = t ? t : Theme.neutralTint
        if (!Theme.isGrafito)
            return base
        const c = Qt.lighter(base, 1.0)
        return Qt.hsla(c.hslHue < 0 ? 0.6 : c.hslHue, Math.min(0.16, c.hslSaturation * 0.3),
                       Math.max(0.32, Math.min(0.58, c.hslLightness)), 1)
    }

    Canvas {
        id: prober
        x: -width
        width: 8
        height: 8

        property string thumb: ""
        property string url: ""
        property bool busy: false

        function stop() {
            pause.stop()
            timeout.stop()
            repaint.stop()
            if (url !== "")
                unloadImage(url)
            url = ""
            busy = false
        }

        function store(color) {
            const hex = color ? color.toString() : ""
            root.tintCache[thumb] = hex
            if (hex !== "")
                AppSettings.guardarTinte(thumb, hex)
            if (url !== "")
                unloadImage(url)
            url = ""
            busy = false
            root.tintRevision++
            pause.restart()
        }

        function next() {
            if (busy || !root.visible)
                return
            const n = root.items.length
            for (let k = 0; k < n; ++k) {
                for (const i of k === 0 ? [root.index] : [root.index + k, root.index - k]) {
                    if (i < 0 || i >= n)
                        continue
                    const source = root.items[i].thumb || ""
                    const key = root.tintKey(source)
                    if (root.tintCache[key] !== undefined)
                        continue
                    thumb = key
                    busy = true
                    if (key === "") {
                        store(null)
                        return
                    }
                    url = source.replace(/=w\d+-h\d+/, "=w60-h60")
                    loadImage(url)
                    timeout.restart()
                    if (isImageLoaded(url))
                        repaint.restart()
                    return
                }
            }
        }

        onImageLoaded: repaint.restart()
        onAvailableChanged: if (available) repaint.restart()

        Timer {
            id: repaint
            interval: 0
            onTriggered: {
                prober.markDirty(Qt.rect(0, 0, prober.width, prober.height))
                prober.requestPaint()
            }
        }
        Timer {
            id: timeout
            interval: 2500
            onTriggered: if (prober.busy) prober.store(null)
        }
        Timer {
            id: pause
            interval: 35
            onTriggered: prober.next()
        }

        onPaint: {
            if (!busy || url === "" || !isImageLoaded(url))
                return
            timeout.stop()
            const ctx = getContext("2d")
            ctx.drawImage(url, 0, 0, width, height)
            const data = ctx.getImageData(0, 0, width, height).data
            let r = 0, g = 0, b = 0, total = 0
            for (let i = 0; i < data.length; i += 4) {
                const weight = Math.max(data[i], data[i + 1], data[i + 2]) - Math.min(data[i], data[i + 1], data[i + 2]) + 12
                r += data[i] * weight
                g += data[i + 1] * weight
                b += data[i + 2] * weight
                total += weight
            }
            if (total === 0) {
                store(null)
                return
            }
            const mean = Qt.rgba(r / total / 255, g / total / 255, b / total / 255, 1)
            store(Qt.hsla(mean.hslHue, Math.min(1, mean.hslSaturation * 1.25),
                          Math.max(0.3, Math.min(0.6, mean.hslLightness)), 1))
        }
    }

    // ---- Atril izquierdo: carátula protagonista y datos de la elegida ----
    Column {
        id: heroCol
        visible: root.currentItem !== null
        x: Theme.margin
        y: root.bodyTop + Math.max(0, (root.bodyH - height) / 2)
        width: root.heroSide
        spacing: 14

        // Micro-transición suave al cambiar de álbum en el atril.
        property real swapOpacity: 1
        Connections {
            target: root
            function onIndexChanged() {
                if (Theme.reducedMotion)
                    return
                heroSwap.restart()
            }
        }
        NumberAnimation {
            id: heroSwap
            target: heroCol
            property: "swapOpacity"
            from: 0.72
            to: 1
            duration: Theme.animFast
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.easeOutCurve
        }

        Item {
            id: heroArt
            width: root.heroSide
            height: root.heroSide
            opacity: heroCol.swapOpacity
            scale: !Theme.reducedMotion && heroTap.pressed ? Theme.pressScale
                 : !Theme.reducedMotion && heroHover.hovered ? 1.015 : 1

            readonly property real corner: Theme.coverRadius(width)

            Behavior on scale {
                enabled: !Theme.reducedMotion
                NumberAnimation {
                    duration: heroTap.pressed ? Theme.animPress : Theme.animFast
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.easeOutCurve
                }
            }

            // Halo ambiental teñido por la carátula elegida.
            RectangularShadow {
                anchors.fill: parent
                anchors.topMargin: 14
                anchors.bottomMargin: -10
                radius: heroArt.corner
                blur: 42
                spread: 2
                color: root.withAlpha(currentTint.tint, heroHover.hovered ? 0.62 : 0.45)
                visible: !Theme.ambientFlat

                Behavior on color { ColorAnimation { duration: Theme.animColor } }
            }

            Cover {
                anchors.fill: parent
                thumb: root.currentItem ? root.currentItem.thumb : ""
                pixels: 544
                radius: heroArt.corner
            }

            // Reflejo diagonal sutil, como funda cuidada bajo la luz.
            Rectangle {
                anchors.fill: parent
                radius: heroArt.corner
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.11) }
                    GradientStop { position: 0.34; color: "transparent" }
                }
            }

            // Filo de luz fino y prisma opcional.
            Rectangle {
                anchors.fill: parent
                radius: heroArt.corner
                color: "transparent"
                border.width: 1
                border.color: heroHover.hovered ? Qt.rgba(1, 1, 1, 0.28) : Theme.glassBorder
                Behavior on border.color { ColorAnimation { duration: Theme.animFast } }
            }

            Prisma {
                visible: Theme.prismOn
                anchors.fill: parent
                anchors.margins: -Theme.ringGap
                radius: heroArt.corner + Theme.ringGap
                lineWidth: 2
                opacity: 0.72
            }

            HoverHandler {
                id: heroHover
                cursorShape: Qt.PointingHandCursor
                onHoveredChanged: if (root.currentItem) root.hinted(root.currentItem, hovered)
            }

            TapHandler {
                id: heroTap
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: {
                    root.forceActiveFocus()
                    if (root.currentItem)
                        root.activated(root.currentItem)
                }
            }

            TapHandler {
                acceptedButtons: Qt.RightButton
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: eventPoint => {
                    if (root.currentItem)
                        heroArt.Window.window.openMenu(root.currentItem, eventPoint.scenePosition)
                }
            }
        }

        Column {
            width: parent.width
            spacing: 4
            opacity: heroCol.swapOpacity

            Text {
                width: parent.width
                text: root.currentItem ? root.currentItem.title : ""
                color: Theme.text
                font.pixelSize: Theme.fontTitle
                font.weight: Font.Bold
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }

            Text {
                width: parent.width
                text: root.currentItem ? root.currentItem.subtitle : ""
                color: Theme.textMuted
                font.pixelSize: Theme.fontSmall
                elide: Text.ElideRight
            }
        }

        Row {
            spacing: 10

            PillButton {
                text: Theme.t("Reproducir")
                icon: Theme.iconPlay
                primary: true
                onClicked: {
                    if (root.currentItem && root.currentItem.kind === "regla")
                        root.Window.window.haceConRegla(root.currentItem.regla, "play")
                    else if (root.currentItem)
                        Player.playItem(JSON.stringify(root.currentItem))
                }
            }
            PillButton {
                text: Theme.t("Abrir")
                onClicked: if (root.currentItem) root.activated(root.currentItem)
            }

            IconButton {
                icon: Theme.iconInspect
                label: Theme.t("Inspeccionar")
                solid: true
                onClicked: {
                    if (root.currentItem)
                        heroCol.Window.window.inspect(root.currentItem)
                }
            }
        }
    }

    // ---- Pared de baldas a la derecha: todos los lomos siempre visibles y clicables ----
    Flickable {
        id: wallFlick
        visible: root.items.length > 0
        x: root.wallX
        y: root.wallY
        width: root.wallW
        height: root.wallH
        contentWidth: Math.max(width, root.shelfRowW)
        contentHeight: height
        clip: true
        flickableDirection: Flickable.HorizontalFlick
        boundsBehavior: Flickable.StopAtBounds

        // Cuando la colección rebasa el ancho de la balda, mantiene centrado el lomo elegido.
        readonly property real targetScrollX: {
            if (contentWidth <= width)
                return 0
            const cx = 12 + root.currentCol * (root.spineW + root.spineGap) + root.spineW / 2
            return Math.max(0, Math.min(contentWidth - width, cx - width / 2))
        }
        onTargetScrollXChanged: if (!dragging && !flicking) contentX = targetScrollX
        Behavior on contentX {
            enabled: !Theme.reducedMotion && !wallFlick.dragging && !wallFlick.flicking
            NumberAnimation {
                duration: Theme.animMove
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.easeOutCurve
            }
        }

        Column {
            width: wallFlick.contentWidth
            height: wallFlick.height

            Repeater {
                model: root.shelfCount

                Item {
                    id: shelf
                    required property int index
                    readonly property int rowStart: index * root.perShelf
                    readonly property int rowCount: Math.max(0, Math.min(root.perShelf, root.items.length - rowStart))
                    readonly property bool hasChosen: root.currentShelf === index
                    readonly property real plankY: height - 18

                    width: wallFlick.contentWidth
                    height: root.slotH

                    // Luz difusa sobre la balda justo debajo del lomo elegido.
                    RectangularShadow {
                        visible: shelf.hasChosen && !Theme.ambientFlat
                        x: 12 + root.currentCol * (root.spineW + root.spineGap) + root.spineW / 2 - width / 2
                        y: shelf.plankY - height / 2
                        width: root.spineW * 2.4
                        height: 6
                        radius: height / 2
                        blur: 24
                        spread: 0
                        color: root.withAlpha(Qt.lighter(currentTint.tint, 1.5), 0.55)

                        Behavior on x {
                            enabled: !Theme.reducedMotion
                            NumberAnimation {
                                duration: Theme.animMove
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Theme.easeOutCurve
                            }
                        }
                        Behavior on color { ColorAnimation { duration: Theme.animColor } }
                    }

                    // Balda de vidrio oscuro con canto superior iluminado y sombra suave debajo.
                    Rectangle {
                        x: 4
                        y: shelf.plankY
                        width: parent.width - 8
                        height: 4
                        radius: height / 2
                        color: Theme.glass
                        border.width: 1
                        border.color: shelf.hasChosen ? Qt.rgba(1, 1, 1, 0.22) : Theme.glassBorder

                        Behavior on border.color { ColorAnimation { duration: Theme.animFast } }
                    }

                    // Filo prismático sobre el tramo elegido cuando el prisma está activo.
                    Rectangle {
                        visible: shelf.hasChosen && Theme.prismOn
                        x: 12 + root.currentCol * (root.spineW + root.spineGap) - 8
                        y: shelf.plankY + 1
                        width: root.spineW + 16
                        height: 2
                        radius: height / 2
                        gradient: Theme.prismGradient
                        opacity: 0.85

                        Behavior on x {
                            enabled: !Theme.reducedMotion
                            NumberAnimation {
                                duration: Theme.animMove
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Theme.easeOutCurve
                            }
                        }
                    }

                    // Sombra proyectada bajo la balda.
                    Rectangle {
                        x: 8
                        y: shelf.plankY + 4
                        width: parent.width - 16
                        height: 12
                        gradient: Gradient {
                            GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0.34) }
                            GradientStop { position: 1; color: "transparent" }
                        }
                    }

                    // Lomos de esta balda.
                    Repeater {
                        model: shelf.rowCount

                        Item {
                            id: spine
                            required property int index
                            readonly property int itemIndex: shelf.rowStart + index
                            readonly property var modelData: root.items[itemIndex]
                            readonly property bool chosen: itemIndex === root.index
                            readonly property bool hovered: spineHover.hovered
                            // Pequeña variación orgánica de altura (0..6 px) como cajas reales.
                            readonly property real extraH: ((itemIndex * 19) % 7)
                            readonly property real h: root.spineH - extraH
                            // Al elegir un lomo, los dos contiguos se abren levemente (5 px) para
                            // darle aire sin tapar ni desplazar el resto de la balda.
                            readonly property real nudge: shelf.hasChosen && !chosen
                                ? (index === root.currentCol - 1 ? -5 : index === root.currentCol + 1 ? 5 : 0)
                                : 0
                            readonly property color rawTint: root.tintOf(modelData, root.tintRevision)
                            property color baseTint: rawTint
                            Behavior on baseTint {
                                enabled: !Theme.reducedMotion
                                ColorAnimation { duration: Theme.animColor }
                            }

                            x: 12 + index * (root.spineW + root.spineGap) + nudge
                            y: shelf.plankY - h - (chosen ? 10 : hovered ? 5 : 0)
                            width: root.spineW
                            height: h
                            z: chosen ? 20 : hovered ? 10 : 1
                            scale: !Theme.reducedMotion && spineTap.pressed ? Theme.pressScale
                                 : !Theme.reducedMotion && chosen ? 1.04 : 1

                            Behavior on x {
                                enabled: !Theme.reducedMotion
                                NumberAnimation {
                                    duration: Theme.animFast
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: Theme.easeOutCurve
                                }
                            }
                            Behavior on y {
                                enabled: !Theme.reducedMotion
                                NumberAnimation {
                                    duration: Theme.animFast
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: Theme.easeOutCurve
                                }
                            }
                            Behavior on scale {
                                enabled: !Theme.reducedMotion
                                NumberAnimation {
                                    duration: spineTap.pressed ? Theme.animPress : Theme.animFast
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: Theme.easeOutCurve
                                }
                            }

                            Accessible.role: Accessible.Button
                            Accessible.name: modelData.title + ", " + modelData.subtitle

                            // Sombra sutil del lomo destacado.
                            RectangularShadow {
                                visible: spine.chosen || spine.hovered
                                anchors.fill: parent
                                anchors.topMargin: 4
                                radius: Theme.radiusS * 0.6
                                blur: spine.chosen ? 20 : 12
                                spread: 0
                                color: spine.chosen ? root.withAlpha(spine.baseTint, 0.65) : Qt.rgba(0, 0, 0, 0.55)
                            }

                            // Reflejo tenue del lomo sobre el cristal de la balda.
                            Rectangle {
                                y: spine.height + 6 + (spine.chosen ? 10 : spine.hovered ? 5 : 0)
                                width: parent.width
                                height: 14
                                opacity: spine.chosen ? 0.34 : 0.18
                                gradient: Gradient {
                                    GradientStop { position: 0; color: Qt.darker(spine.baseTint, 1.1) }
                                    GradientStop { position: 1; color: "transparent" }
                                }
                            }

                            // Cuerpo del lomo con volumen cilíndrico/biselado.
                            Rectangle {
                                anchors.fill: parent
                                radius: Theme.roundCovers ? Theme.radiusS * 0.5 : 0
                                color: spine.chosen ? Qt.lighter(spine.baseTint, 1.08)
                                     : spine.hovered ? Qt.darker(spine.baseTint, 1.02)
                                     : Qt.darker(spine.baseTint, 1.24)
                                antialiasing: true

                                // Iluminación lateral 3D: brillo izquierdo, sombra derecha.
                                Rectangle {
                                    anchors.fill: parent
                                    radius: parent.radius
                                    gradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, spine.chosen ? 0.26 : 0.16) }
                                        GradientStop { position: 0.22; color: Qt.rgba(1, 1, 1, 0.05) }
                                        GradientStop { position: 0.72; color: "transparent" }
                                        GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.36) }
                                    }
                                }

                                // Cantos superior e inferior de la caja.
                                Rectangle {
                                    width: parent.width
                                    height: 1.5
                                    color: Qt.rgba(1, 1, 1, spine.chosen ? 0.38 : 0.18)
                                }
                                Rectangle {
                                    y: parent.height - height
                                    width: parent.width
                                    height: 2
                                    color: Qt.rgba(0, 0, 0, 0.35)
                                }

                                // Atenuación suave en lomos no elegidos para dar protagonismo al foco.
                                Rectangle {
                                    anchors.fill: parent
                                    radius: parent.radius
                                    color: "black"
                                    opacity: spine.chosen ? 0 : spine.hovered ? 0.06 : 0.22
                                    Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
                                }

                                // Borde nítido en el elegido o bajo el ratón.
                                Rectangle {
                                    anchors.fill: parent
                                    radius: parent.radius
                                    color: "transparent"
                                    border.width: spine.chosen ? 1.5 : 1
                                    border.color: spine.chosen ? Theme.text
                                                : spine.hovered ? Qt.rgba(1, 1, 1, 0.35)
                                                : Qt.rgba(1, 1, 1, 0.08)
                                    Behavior on border.color { ColorAnimation { duration: Theme.animFast } }
                                }

                                Prisma {
                                    visible: spine.chosen && Theme.prismOn
                                    anchors.fill: parent
                                    anchors.margins: -2
                                    radius: parent.radius + 2
                                    lineWidth: 1.5
                                    opacity: 0.85
                                }

                                // Título vertical del lomo.
                                Text {
                                    anchors.centerIn: parent
                                    width: spine.height - 18
                                    height: spine.width - 4
                                    rotation: 90
                                    text: spine.modelData.title
                                    color: spine.chosen || spine.hovered ? Theme.text : Theme.textMuted
                                    font.pixelSize: Theme.fontMini
                                    font.weight: spine.chosen ? Font.Bold : Font.DemiBold
                                    font.letterSpacing: 0.3
                                    verticalAlignment: Text.AlignVCenter
                                    elide: Text.ElideRight
                                }
                            }

                            HoverHandler {
                                id: spineHover
                                cursorShape: Qt.PointingHandCursor
                                onHoveredChanged: root.hinted(spine.modelData, hovered)
                            }

                            TapHandler {
                                id: spineTap
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: {
                                    root.forceActiveFocus()
                                    if (spine.itemIndex === root.index)
                                        root.activated(spine.modelData)
                                    else
                                        root.index = spine.itemIndex
                                }
                            }

                            TapHandler {
                                acceptedButtons: Qt.RightButton
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: eventPoint => spine.Window.window.openMenu(spine.modelData, eventPoint.scenePosition)
                            }
                        }
                    }
                }
            }
        }
    }

    // ---- Regleta de colores compartida con caché persistente ----
    Row {
        visible: root.items.length > 1
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 14
        height: Theme.hit
        spacing: 16

        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: totalText.implicitWidth
            horizontalAlignment: Text.AlignRight
            text: root.index + 1
            color: Theme.text
            font.pixelSize: Theme.fontSmall
            font.weight: Font.DemiBold
            font.features: ({ "tnum": 1 })
        }

        Canvas {
            id: regleta
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(620, root.width * 0.48)
            height: 30
            activeFocusOnTab: true

            Accessible.role: Accessible.Slider
            Accessible.name: "Elegir entre " + root.items.length + " (" + (root.index + 1) + ")"
            Keys.onLeftPressed: root.step(-1)
            Keys.onRightPressed: root.step(1)

            readonly property int current: root.index
            readonly property color strokeColor: Theme.text
            readonly property bool grafito: Theme.isGrafito
            onCurrentChanged: requestPaint()
            onWidthChanged: requestPaint()
            onStrokeColorChanged: requestPaint()
            onGrafitoChanged: requestPaint()

            FocusRing {
                shown: regleta.activeFocus
                corner: Theme.radiusS
            }

            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                const n = root.items.length
                if (n === 0)
                    return
                const gap = width / n >= 4 ? 1 : 0
                const bw = (width - gap * (n - 1)) / n
                for (let i = 0; i < n; ++i) {
                    const dist = Math.abs(i - current)
                    const h = i === current ? height - 2 : dist < 4 ? 18 : 13
                    ctx.globalAlpha = i === current ? 1 : dist < 4 ? 0.9 : 0.55
                    ctx.fillStyle = root.tintOf(root.items[i], root.tintRevision).toString()
                    ctx.fillRect(i * (bw + gap), height - h, Math.max(1, bw), h)
                }
                const x = current * (bw + gap)
                ctx.globalAlpha = 1
                ctx.strokeStyle = Theme.text.toString()
                ctx.lineWidth = 1.5
                ctx.strokeRect(x - 0.75, 1.25, Math.max(1, bw) + 1.5, height - 2)
            }

            MouseArea {
                anchors.fill: parent
                anchors.topMargin: -8
                anchors.bottomMargin: -8
                preventStealing: true
                cursorShape: Qt.PointingHandCursor
                function pick(x) {
                    const n = root.items.length
                    if (n)
                        root.index = Math.max(0, Math.min(n - 1, Math.floor(x / regleta.width * n)))
                }
                onPressed: mouse => {
                    pick(mouse.x)
                    root.forceActiveFocus()
                }
                onPositionChanged: mouse => { if (pressed) pick(mouse.x) }
            }
        }

        Text {
            id: totalText
            anchors.verticalCenter: parent.verticalCenter
            text: root.items.length
            color: Theme.textMuted
            font.pixelSize: Theme.fontSmall
            font.features: ({ "tnum": 1 })
        }
    }
}
