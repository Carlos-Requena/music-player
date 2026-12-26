import QtQuick
import QtQuick.Dialogs
import app.musicplayer

// Recopilación Mensual:
// - Nivel 1: selector de año y cuadrícula de los 12 meses con silueta en miniatura del río y mosaico 2×2.
// - Nivel 2: ficha editorial del mes abierto (onda de 30 días, comparativas, KPIs, trío destacado,
//   Top 10 por canciones/artistas/álbumes, franjas horarias, dispositivos, nota editable y tarjeta PNG).
Item {
    id: root

    // Alto que tapa la cápsula por abajo.
    property real bottomInset: 0

    property string initialMes: ""
    property string openMes: initialMes
    property string topTab: "canciones"
    property string pendingSavePath: ""

    signal editingChanged(bool editing)
    signal dayRequested(string fechaIso)
    signal notified(string text, string id, bool error)

    function parseObj(json) {
        if (!json || json === "" || json === "{}")
            return ({})
        try {
            return JSON.parse(json)
        } catch (error) {
            return ({})
        }
    }

    function formatNumber(n) {
        const value = Math.round(Number(n) || 0)
        return value.toString().replace(/\B(?=(\d{3})+(?!\d))/g, "\u202F")
    }

    function formatHoras(segundos) { return Theme.dura(segundos) }

    function iconFor(key) {
        switch (key) {
        case "laptop": return Theme.iconLaptop
        case "phone": return Theme.iconPhone
        case "flame": return Theme.iconFlame
        case "star": return Theme.iconStar
        case "trophy": return Theme.iconTrophy
        default: return Theme.iconClock
        }
    }

    function fallbackColor(text, explicitColor) {
        if (explicitColor && explicitColor !== "")
            return explicitColor
        let hash = 0
        const str = text || "mes"
        for (let i = 0; i < str.length; ++i)
            hash = ((hash << 5) - hash + str.charCodeAt(i)) | 0
        const hue = (Math.abs(hash) % 360) / 360
        return Qt.hsla(hue, Theme.ambient <= 0.35 ? 0.16 : 0.48, 0.42, 1)
    }

    function monogram(text) {
        const clean = (text || "").trim()
        if (clean === "")
            return "M"
        const parts = clean.split(/\s+/)
        if (parts.length >= 2 && parts[0].length > 0 && parts[1].length > 0)
            return (parts[0][0] + parts[1][0]).toUpperCase()
        return clean.slice(0, 2).toUpperCase()
    }

    function urlToLocalPath(urlStr) {
        let p = decodeURIComponent(urlStr || "")
        if (p.startsWith("file:///")) {
            if (Qt.platform.os === "windows")
                return p.slice(8)
            return p.slice(7)
        }
        return p
    }

    readonly property var mesesData: parseObj(Historia.mesesJson)
    readonly property var resumen: parseObj(Historia.resumenMesJson)
    readonly property var anios: mesesData.anios || []
    readonly property var meses: mesesData.meses || []
    readonly property bool isGrafito: Theme.ambient <= 0.35 && Theme.radius <= 8

    function openMonthDetail(clave) {
        openMes = clave
        topTab = "canciones"
        Historia.loadResumenMes(clave)
        detailFlick.contentY = 0
    }

    function closeMonthDetail() {
        openMes = ""
    }

    onResumenChanged: {
        if (resumen && resumen.clave) {
            noteInput.text = resumen.nota || ""
            monthWaveCanvas.requestPaint()
        }
    }

    Connections {
        target: AppSettings
        function onSkinDataChanged() { monthWaveCanvas.requestPaint() }
        function onRevisionChanged() { monthWaveCanvas.requestPaint() }
    }

    // ── Nivel 1: Selector de meses del año (R24) ────────────────────────────────────────────
    Flickable {
        id: gridFlick
        bottomMargin: root.bottomInset
        anchors.fill: parent
        visible: root.openMes === "" && !root.comparando
        contentWidth: width
        contentHeight: gridCol.implicitHeight + 28
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        WheelScroll { view: gridFlick }

        Column {
            id: gridCol
            x: Theme.margin
            width: gridFlick.width - 2 * Theme.margin
            spacing: 16

            // Cabecera de selector de año + total anual
            Item {
                width: parent.width
                height: Theme.hit + 4

                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 12

                    Tabs {
                        visible: root.anios.length > 0
                        navigate: false
                        well: true
                        current: "" + (root.mesesData.anio || "")
                        tabs: root.anios.map(a => ({ id: "" + a, label: "" + a }))
                        onPicked: id => Historia.loadMeses(parseInt(id))
                    }

                    PillButton {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: Theme.iconSort
                        text: Theme.t("Comparar")
                        visible: (root.mesesData.totales || ({})).escuchas > 0
                        onClicked: root.comparando = true
                    }

                    Text {
                        visible: root.anios.length === 0 && (root.mesesData.anio || 0) > 0
                        anchors.verticalCenter: parent.verticalCenter
                        text: "" + (root.mesesData.anio || "")
                        color: Theme.text
                        font.pixelSize: Theme.fontHeading
                        font.weight: Font.Bold
                        font.features: ({ "tnum": 1 })
                    }
                }

                Text {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !!(root.mesesData.totales && root.mesesData.totales.escuchas > 0)
                    text: root.mesesData.totales
                          ? (root.mesesData.totales.horasTexto + "  ·  " + Theme.tf("{0} escuchas en {1}", root.formatNumber(root.mesesData.totales.escuchas), root.mesesData.anio))
                          : ""
                    color: Theme.textMuted
                    font.pixelSize: Theme.fontSmall
                    font.features: ({ "tnum": 1 })
                }
            }

            // Cuadrícula de los 12 meses (4 columnas en escritorio, 3 si estrecho)
            Grid {
                id: monthsGrid
                readonly property int cols: width >= 1040 ? 4 : 3
                readonly property real gap: 14
                readonly property real tileW: (width - gap * (cols - 1)) / cols

                width: parent.width
                columns: cols
                spacing: gap

                Repeater {
                    model: root.meses

                    Glass {
                        id: monthCard
                        required property var modelData
                        readonly property bool interactive: !modelData.vacio && !modelData.futuro
                        readonly property var mosaico: modelData.mosaico || []
                        readonly property var colores: modelData.colores || []
                        readonly property color mainColor: root.fallbackColor(modelData.nombre, modelData.color)

                        width: monthsGrid.tileW
                        height: 212
                        radius: Theme.radiusM
                        tint: interactive && monthHover.hovered ? Theme.control : Theme.glass
                        opacity: modelData.futuro ? 0.36 : (modelData.vacio ? 0.52 : 1.0)
                        scale: !Theme.reducedMotion && interactive && monthTap.pressed ? Theme.pressScale : 1

                        Behavior on scale {
                            enabled: !Theme.reducedMotion
                            NumberAnimation {
                                duration: Theme.animPress
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Theme.easeOutCurve
                            }
                        }

                        Accessible.role: Accessible.Button
                        Accessible.name: modelData.titulo + (modelData.vacio ? ", " + Theme.t("Sin escuchas") : (", " + modelData.horasTexto))
                        Accessible.onPressAction: if (interactive) root.openMonthDetail(modelData.clave)

                        // Mini-silueta del río del mes (pintada una sola vez)
                        Canvas {
                            id: miniRiver
                            x: 12
                            y: 12
                            width: parent.width - 24
                            height: 44
                            renderStrategy: Canvas.Cooperative

                            readonly property var onda: monthCard.modelData.onda || []
                            readonly property string tintHex: monthCard.modelData.color || ""
                            readonly property string skinSig: AppSettings.skinData

                            onOndaChanged: requestPaint()
                            onWidthChanged: requestPaint()
                            onSkinSigChanged: requestPaint()
                            Component.onCompleted: requestPaint()

                            onPaint: {
                                const ctx = getContext("2d")
                                ctx.reset()
                                ctx.clearRect(0, 0, width, height)
                                const cy = height / 2
                                const vals = onda
                                if (!vals || vals.length === 0) {
                                    ctx.strokeStyle = "rgba(" + Math.round(Theme.textFaint.r * 255) + "," + Math.round(Theme.textFaint.g * 255) + "," + Math.round(Theme.textFaint.b * 255) + ",0.18)"
                                    ctx.lineWidth = 1
                                    ctx.beginPath()
                                    ctx.moveTo(0, cy)
                                    ctx.lineTo(width, cy)
                                    ctx.stroke()
                                    return
                                }
                                const n = vals.length
                                const step = n > 1 ? width / (n - 1) : width
                                const maxA = height * 0.42
                                const c = Qt.color(monthCard.mainColor)
                                const desat = root.isGrafito
                                const lum = 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
                                const r = Math.round((desat ? (c.r * 0.35 + lum * 0.65) : c.r) * 255)
                                const g = Math.round((desat ? (c.g * 0.35 + lum * 0.65) : c.g) * 255)
                                const b = Math.round((desat ? (c.b * 0.35 + lum * 0.65) : c.b) * 255)

                                ctx.beginPath()
                                ctx.moveTo(0, cy - Math.max(1.2, (vals[0] || 0) * maxA))
                                for (let i = 0; i < n - 1; ++i) {
                                    const x0 = i * step
                                    const x1 = (i + 1) * step
                                    const mx = (x0 + x1) * 0.5
                                    const y0 = cy - Math.max(1.2, (vals[i] || 0) * maxA)
                                    const y1 = cy - Math.max(1.2, (vals[i + 1] || 0) * maxA)
                                    ctx.bezierCurveTo(mx, y0, mx, y1, x1, y1)
                                }
                                ctx.lineTo((n - 1) * step, cy + Math.max(1.2, (vals[n - 1] || 0) * maxA))
                                for (let i = n - 1; i > 0; --i) {
                                    const x0 = i * step
                                    const x1 = (i - 1) * step
                                    const mx = (x0 + x1) * 0.5
                                    const y0 = cy + Math.max(1.2, (vals[i] || 0) * maxA)
                                    const y1 = cy + Math.max(1.2, (vals[i - 1] || 0) * maxA)
                                    ctx.bezierCurveTo(mx, y0, mx, y1, x1, y1)
                                }
                                ctx.closePath()
                                ctx.fillStyle = "rgba(" + r + "," + g + "," + b + ",0.62)"
                                ctx.fill()
                                ctx.strokeStyle = "rgba(" + r + "," + g + "," + b + ",0.92)"
                                ctx.lineWidth = 1
                                ctx.stroke()
                            }
                        }

                        // Fila central: mosaico 2×2 + nombre y métricas del mes
                        Row {
                            x: 14
                            y: 68
                            width: parent.width - 28
                            spacing: 12

                            // Mosaico 2×2 de carátulas o bloques cromáticos del mes
                            Grid {
                                columns: 2
                                spacing: 2
                                width: 62
                                height: 62

                                Repeater {
                                    model: 4
                                    Item {
                                        required property int index
                                        readonly property string thumbUrl: index < monthCard.mosaico.length ? monthCard.mosaico[index] : ""
                                        readonly property color cellCol: index < monthCard.colores.length && monthCard.colores[index] !== ""
                                            ? monthCard.colores[index]
                                            : Qt.hsla(((monthCard.mainColor.hslHue < 0 ? 0.55 : monthCard.mainColor.hslHue) + index * 0.09) % 1.0,
                                                      root.isGrafito ? 0.14 : 0.45,
                                                      0.32 + index * 0.05, 1)
                                        width: 30
                                        height: 30

                                        Rectangle {
                                            anchors.fill: parent
                                            radius: Theme.radiusS
                                            gradient: Gradient {
                                                GradientStop { position: 0.0; color: Qt.lighter(cellCol, 1.2) }
                                                GradientStop { position: 1.0; color: Qt.darker(cellCol, 1.55) }
                                            }
                                            opacity: monthCard.modelData.vacio ? 0.35 : 0.95
                                        }

                                        Cover {
                                            anchors.fill: parent
                                            visible: thumbUrl !== ""
                                            thumb: thumbUrl
                                            pixels: 120
                                            radius: Theme.radiusS
                                            placeholder: false
                                        }
                                    }
                                }
                            }

                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 74
                                spacing: 3

                                Row {
                                    width: parent.width
                                    spacing: 6

                                    Text {
                                        text: {
                                            const n = monthCard.modelData.nombre || ""
                                            return n.length > 0 ? (n[0].toUpperCase() + n.slice(1)) : ""
                                        }
                                        color: Theme.text
                                        font.pixelSize: Theme.fontHeading
                                        font.weight: Font.Bold
                                    }

                                    Rectangle {
                                        visible: !!monthCard.modelData.enCurso
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: curLbl.implicitWidth + 12
                                        height: 20
                                        radius: height / 2
                                        color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.2)
                                        border.width: 1
                                        border.color: Theme.accent

                                        Text {
                                            id: curLbl
                                            anchors.centerIn: parent
                                            text: Theme.t("En curso")
                                            color: Theme.accent
                                            font.pixelSize: Theme.fontMini
                                            font.weight: Font.DemiBold
                                        }
                                    }
                                }

                                Text {
                                    width: parent.width
                                    text: monthCard.modelData.futuro ? Theme.t("Próximamente")
                                        : monthCard.modelData.vacio ? Theme.t("Sin escuchas")
                                        : monthCard.modelData.horasTexto
                                    color: monthCard.modelData.vacio ? Theme.textFaint : Theme.text
                                    font.pixelSize: Theme.fontBase
                                    font.weight: Font.DemiBold
                                    font.features: ({ "tnum": 1 })
                                }

                                Text {
                                    width: parent.width
                                    visible: !monthCard.modelData.vacio && !monthCard.modelData.futuro
                                    text: Theme.tf("{0} escuchas", root.formatNumber(monthCard.modelData.escuchas))
                                    color: Theme.textMuted
                                    font.pixelSize: Theme.fontSmall
                                    font.features: ({ "tnum": 1 })
                                }
                            }
                        }

                        // Pie de tarjeta: canción principal del mes
                        Rectangle {
                            x: 14
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 12
                            width: parent.width - 28
                            height: 46
                            radius: Theme.radiusS
                            color: Theme.well
                            visible: !!monthCard.modelData.top

                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 8

                                Icon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    path: Theme.iconWaveform
                                    size: 14
                                    color: Theme.accent
                                }

                                Column {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - 24
                                    spacing: 1

                                    Text {
                                        width: parent.width
                                        text: monthCard.modelData.top ? monthCard.modelData.top.title : ""
                                        color: Theme.text
                                        font.pixelSize: Theme.fontSmall
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        width: parent.width
                                        text: monthCard.modelData.top ? monthCard.modelData.top.artist : ""
                                        color: Theme.textFaint
                                        font.pixelSize: Theme.fontMini
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                        }

                        HoverHandler {
                            id: monthHover
                            enabled: monthCard.interactive
                            cursorShape: Qt.PointingHandCursor
                        }

                        TapHandler {
                            id: monthTap
                            enabled: monthCard.interactive
                            gesturePolicy: TapHandler.ReleaseWithinBounds
                            onTapped: root.openMonthDetail(monthCard.modelData.clave)
                        }
                    }
                }
            }
        }
    }

    // ── Comparar dos meses o dos años ───────────────────────────────────────────────────────
    property bool comparando: false
    Loader {
        anchors.fill: parent
        active: root.comparando
        sourceComponent: CompararView {
            bottomInset: root.bottomInset
            hoy: root.ultimoMes
            Component.onCompleted: empieza(false)
            onCerrada: root.comparando = false
        }
    }
    // El último mes entero con música: uno recién empezado no dice nada.
    readonly property string ultimoMes: {
        const todos = meses.filter(m => !m.vacio && !m.futuro), enteros = todos.filter(m => !m.enCurso)
        const con = enteros.length ? enteros : todos
        return con.length ? con[con.length - 1].clave : new Date().toISOString().slice(0, 7)
    }

    // ── Nivel 2: Ficha editorial del mes abierto ────────────────────────────────────────────
    Flickable {
        id: detailFlick
        bottomMargin: root.bottomInset
        anchors.fill: parent
        visible: root.openMes !== ""
        contentWidth: width
        contentHeight: detailCol.implicitHeight + 36
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        WheelScroll { view: detailFlick }

        readonly property var tot: root.resumen.totales || ({})
        readonly property var comp: root.resumen.comparativa || ({})
        readonly property var hor: root.resumen.horario || ({})
        readonly property var orig: root.resumen.origen || ({})

        Column {
            id: detailCol
            x: Theme.margin
            width: detailFlick.width - 2 * Theme.margin
            spacing: 18

            // Cabecera de navegación: botón Volver arriba a la izquierda (norma ADR-23) + acciones
            Item {
                width: parent.width
                height: Theme.hit

                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10

                    IconButton {
                        icon: Theme.iconBack
                        label: Theme.t("Volver a los meses")
                        solid: true
                        onClicked: root.closeMonthDetail()
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Theme.t("Todos los meses")
                        color: Theme.textMuted
                        font.pixelSize: Theme.fontBase
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10

                    PillButton {
                        text: Theme.t("Guardar tarjeta PNG")
                        icon: Theme.iconImage
                        enabled: !!(root.resumen && root.resumen.clave)
                        onClicked: {
                            savePngDialogLoader.active = true
                            savePngDialogLoader.item.open()
                        }
                    }

                    PillButton {
                        primary: true
                        text: Theme.t("Reproducir el mes")
                        icon: Theme.iconPlay
                        enabled: !!(root.resumen && root.resumen.clave)
                        onClicked: Historia.requestPeriodTracks("mes", root.resumen.clave)
                    }
                }
            }

            // Hero del mes: mosaico 2×2 + titular monumental + comparativas + onda de 30 días
            Glass {
                id: heroCard
                width: parent.width
                height: heroTop.height + monthWaveCanvas.height + 54
                radius: Theme.radiusL
                tint: Theme.glassStrong

                Item {
                    id: heroTop
                    x: 24
                    y: 22
                    width: parent.width - 48
                    height: 118

                    // Mosaico 2×2 grande
                    Grid {
                        id: heroMosaic
                        columns: 2
                        spacing: 4
                        width: 112
                        height: 112
                        anchors.verticalCenter: parent.verticalCenter

                        readonly property var imgs: (root.resumen.portada && root.resumen.portada.mosaico) || []
                        readonly property var cols: (root.resumen.portada && root.resumen.portada.colores) || []

                        Repeater {
                            model: 4
                            Item {
                                required property int index
                                readonly property string url: index < heroMosaic.imgs.length ? heroMosaic.imgs[index] : ""
                                readonly property color c: index < heroMosaic.cols.length && heroMosaic.cols[index] !== ""
                                    ? heroMosaic.cols[index]
                                    : Qt.hsla((0.08 + index * 0.14) % 1.0, root.isGrafito ? 0.15 : 0.48, 0.36, 1)
                                width: 54
                                height: 54

                                Rectangle {
                                    anchors.fill: parent
                                    radius: Theme.coverRadius(width)
                                    gradient: Gradient {
                                        GradientStop { position: 0.0; color: Qt.lighter(c, 1.25) }
                                        GradientStop { position: 1.0; color: Qt.darker(c, 1.65) }
                                    }
                                    border.width: 1
                                    border.color: Qt.rgba(1, 1, 1, 0.12)
                                }

                                Cover {
                                    anchors.fill: parent
                                    // `url` a secas es la de `Cover`: la carátula no llegaba nunca.
                                    visible: parent.url !== ""
                                    thumb: parent.url
                                    pixels: 180
                                    radius: Theme.coverRadius(width)
                                    placeholder: false
                                }
                            }
                        }
                    }

                    // S28 · Tarjeta editorial: a la derecha de la cabecera, un marco de vidrio con
                    // la figura entera del decorado (zona «historia»); el mes y sus cifras, a la
                    // izquierda.
                    Rectangle {
                        id: monthArtFrame
                        readonly property bool active: Theme.decoradoActivoEn("historia") && heroTop.width >= 640
                        visible: active
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: active ? Math.round(height * 0.92) : 0
                        height: parent.height + 24
                        radius: Theme.radiusM
                        color: Theme.well
                        border.width: 1
                        border.color: Theme.glassBorder

                        Rectangle {
                            visible: Theme.prismOn
                            x: Theme.radiusM
                            width: parent.width - 2 * Theme.radiusM
                            height: 2
                            gradient: Theme.prismGradient
                        }

                        Decorado {
                            anchors.fill: parent
                            anchors.margins: parent.width * 0.06
                            zona: "historia"
                            align: Qt.AlignHCenter
                            base: 0.9
                            edge: 0.06
                            wanted: monthArtFrame.active && root.visible && root.openMes !== ""
                        }
                    }

                    Column {
                        x: 136
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 136 - (monthArtFrame.active ? monthArtFrame.width + 20 : 0)
                        spacing: 6

                        SectionLabel {
                            text: root.resumen.cerrado ? Theme.t("Recopilación mensual") : Theme.t("Mes en curso")
                        }

                        Text {
                            width: parent.width
                            text: root.resumen.titulo || root.openMes
                            color: Theme.text
                            font.pixelSize: Theme.fontDisplay
                            font.weight: Font.Bold
                            font.letterSpacing: Theme.displaySpacing
                            elide: Text.ElideRight
                        }

                        // Comparativa frente al mes anterior (R7) y hace un año (R8)
                        Flow {
                            width: parent.width
                            spacing: 12

                            Rectangle {
                                visible: detailFlick.comp && detailFlick.comp.deltaPorcentaje !== null && detailFlick.comp.deltaPorcentaje !== undefined
                                width: compLbl.implicitWidth + 20
                                height: 28
                                radius: height / 2
                                color: Theme.control

                                Text {
                                    id: compLbl
                                    anchors.centerIn: parent
                                    readonly property int pct: detailFlick.comp && detailFlick.comp.deltaPorcentaje !== null ? Math.round(detailFlick.comp.deltaPorcentaje * 100) : 0
                                    text: Theme.tf("{0} % frente al mes anterior ({1})", (pct >= 0 ? "+" : "−") + Math.abs(pct),
                                                   (detailFlick.comp.deltaSegundos >= 0 ? "+" : "−") + root.formatHoras(Math.abs(detailFlick.comp.deltaSegundos || 0)))
                                    color: pct >= 0 ? Theme.accent : Theme.textMuted
                                    font.pixelSize: Theme.fontSmall
                                    font.weight: Font.Medium
                                    font.features: ({ "tnum": 1 })
                                }
                            }

                            Rectangle {
                                visible: !!root.resumen.haceUnAno
                                width: yoyLbl.implicitWidth + 20
                                height: 28
                                radius: height / 2
                                color: Theme.well
                                border.width: 1
                                border.color: Theme.glassBorder

                                Text {
                                    id: yoyLbl
                                    anchors.centerIn: parent
                                    text: {
                                        const yoy = root.resumen.haceUnAno
                                        if (!yoy)
                                            return ""
                                        const top = yoy.top
                                        const topText = typeof top === "string"
                                            ? top
                                            : (top && top.title ? (top.artist ? (top.title + " — " + top.artist) : top.title) : "")
                                        return Theme.tf("Hace un año: {0}", root.formatHoras(yoy.segundos)) + (topText !== "" ? (" · " + topText) : "")
                                    }
                                    color: Theme.textMuted
                                    font.pixelSize: Theme.fontSmall
                                    font.features: ({ "tnum": 1 })
                                }
                            }
                        }
                    }
                }

                // Onda expandida de los días del mes (pulsable para saltar al día en Línea)
                Canvas {
                    id: monthWaveCanvas
                    x: 20
                    y: heroTop.y + heroTop.height + 16
                    width: parent.width - 40
                    height: 92
                    renderStrategy: Canvas.Cooperative

                    property int hoverDay: -1
                    onWidthChanged: requestPaint()

                    onPaint: {
                        const ctx = getContext("2d")
                        ctx.reset()
                        ctx.clearRect(0, 0, width, height)
                        const onda = root.resumen.onda || []
                        const padX = 14
                        const axisH = 18
                        const plotW = Math.max(10, width - 2 * padX)
                        const plotH = height - axisH - 8
                        const cy = 4 + plotH / 2
                        const maxA = plotH * 0.44

                        ctx.strokeStyle = "rgba(" + Math.round(Theme.textFaint.r * 255) + "," + Math.round(Theme.textFaint.g * 255) + "," + Math.round(Theme.textFaint.b * 255) + ",0.22)"
                        ctx.lineWidth = 1
                        ctx.beginPath()
                        ctx.moveTo(padX, cy)
                        ctx.lineTo(width - padX, cy)
                        ctx.stroke()

                        if (!onda || onda.length === 0)
                            return

                        const n = onda.length
                        const step = n > 1 ? plotW / (n - 1) : 0
                        const xs = []
                        const amps = []
                        const grad = ctx.createLinearGradient(padX, 0, width - padX, 0)
                        const desat = root.isGrafito

                        for (let i = 0; i < n; ++i) {
                            const d = onda[i]
                            xs.push(n > 1 ? (padX + i * step) : width / 2)
                            const v = Math.max(0, Math.min(1, Number(d.valor) || 0))
                            amps.push(v > 0 ? (3 + maxA * Math.pow(v, 0.72)) : 1.2)
                            const c = Qt.color(d.color || Theme.accent)
                            const lum = 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
                            const r = Math.round((desat ? (c.r * 0.35 + lum * 0.65) : c.r) * 255)
                            const g = Math.round((desat ? (c.g * 0.35 + lum * 0.65) : c.g) * 255)
                            const b = Math.round((desat ? (c.b * 0.35 + lum * 0.65) : c.b) * 255)
                            grad.addColorStop(n > 1 ? i / (n - 1) : 0.5, "rgba(" + r + "," + g + "," + b + "," + (v > 0 ? 0.8 : 0.16) + ")")
                        }

                        ctx.beginPath()
                        ctx.moveTo(xs[0], cy - amps[0])
                        for (let i = 0; i < n - 1; ++i) {
                            const mx = (xs[i] + xs[i + 1]) * 0.5
                            ctx.bezierCurveTo(mx, cy - amps[i], mx, cy - amps[i + 1], xs[i + 1], cy - amps[i + 1])
                        }
                        ctx.lineTo(xs[n - 1], cy + amps[n - 1])
                        for (let i = n - 1; i > 0; --i) {
                            const mx = (xs[i] + xs[i - 1]) * 0.5
                            ctx.bezierCurveTo(mx, cy + amps[i], mx, cy + amps[i - 1], xs[i - 1], cy + amps[i - 1])
                        }
                        ctx.closePath()
                        ctx.fillStyle = grad
                        ctx.fill()
                        ctx.strokeStyle = "rgba(" + Math.round(Theme.text.r * 255) + "," + Math.round(Theme.text.g * 255) + "," + Math.round(Theme.text.b * 255) + ",0.28)"
                        ctx.lineWidth = 1
                        ctx.stroke()

                        if (hoverDay >= 0 && hoverDay < n) {
                            ctx.strokeStyle = "rgba(" + Math.round(Theme.text.r * 255) + "," + Math.round(Theme.text.g * 255) + "," + Math.round(Theme.text.b * 255) + ",0.75)"
                            ctx.beginPath()
                            ctx.moveTo(xs[hoverDay], 2)
                            ctx.lineTo(xs[hoverDay], plotH + 4)
                            ctx.stroke()
                        }

                        ctx.font = Theme.fontMini + "px sans-serif"
                        ctx.textAlign = "center"
                        ctx.textBaseline = "bottom"
                        ctx.fillStyle = "rgba(" + Math.round(Theme.textFaint.r * 255) + "," + Math.round(Theme.textFaint.g * 255) + "," + Math.round(Theme.textFaint.b * 255) + ",0.85)"
                        const stride = Math.max(1, Math.ceil(n / 10))
                        for (let i = 0; i < n; ++i) {
                            if (i === 0 || i === n - 1 || i % stride === 0)
                                ctx.fillText("" + (i + 1), xs[i], height - 1)
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        function dayIndexAt(mx) {
                            const onda = root.resumen.onda || []
                            if (onda.length <= 1)
                                return onda.length === 1 ? 0 : -1
                            const padX = 14
                            const ratio = Math.max(0, Math.min(1, (mx - padX) / Math.max(1, monthWaveCanvas.width - 2 * padX)))
                            return Math.round(ratio * (onda.length - 1))
                        }
                        onPositionChanged: mouse => {
                            const idx = dayIndexAt(mouse.x)
                            if (idx !== monthWaveCanvas.hoverDay) {
                                monthWaveCanvas.hoverDay = idx
                                monthWaveCanvas.requestPaint()
                            }
                        }
                        onExited: {
                            monthWaveCanvas.hoverDay = -1
                            monthWaveCanvas.requestPaint()
                        }
                        onClicked: mouse => {
                            const onda = root.resumen.onda || []
                            const idx = dayIndexAt(mouse.x)
                            if (idx >= 0 && idx < onda.length && onda[idx].fecha)
                                root.dayRequested(onda[idx].fecha)
                        }
                    }
                }
            }

            // Cinta de 5 KPIs en tnum
            Row {
                width: parent.width
                spacing: 12

                Repeater {
                    model: [
                        { label: Theme.t("Tiempo escuchado"), value: detailFlick.tot.horasTexto || root.formatHoras(detailFlick.tot.segundos) },
                        { label: Theme.t("Escuchas"), value: root.formatNumber(detailFlick.tot.escuchas) },
                        { label: Theme.t("Canciones"), value: root.formatNumber(detailFlick.tot.canciones) },
                        { label: Theme.t("Artistas"), value: root.formatNumber(detailFlick.tot.artistas) },
                        { label: Theme.t("Días activos"), value: (detailFlick.tot.dias || 0) + " / " + (detailFlick.tot.diasDelRango || 30) }
                    ]

                    Glass {
                        required property var modelData
                        width: (detailCol.width - 12 * 4) / 5
                        height: 78
                        radius: Theme.radiusM
                        tint: Theme.glass

                        Column {
                            x: 16
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 32
                            spacing: 4

                            Text {
                                width: parent.width
                                text: modelData.label.toUpperCase()
                                color: Theme.textFaint
                                font.pixelSize: Theme.fontMini
                                font.weight: Font.DemiBold
                                font.letterSpacing: Theme.labelSpacing
                                elide: Text.ElideRight
                            }

                            Text {
                                width: parent.width
                                text: modelData.value
                                color: Theme.text
                                font.pixelSize: Theme.fontHeading
                                font.weight: Font.Bold
                                font.features: ({ "tnum": 1 })
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }

            // Trío destacado: Obsesión (R4), Descubrimiento (R5) y El que volvió (R6)
            Row {
                width: parent.width
                spacing: 14
                visible: !!(root.resumen.obsesion || root.resumen.descubrimiento || root.resumen.regreso)

                readonly property var cards: [
                    {
                        que: "song",
                        pista: root.resumen.obsesion || null,
                        kicker: Theme.t("Obsesión del mes"),
                        icon: Theme.iconFlame,
                        present: !!root.resumen.obsesion,
                        title: root.resumen.obsesion ? root.resumen.obsesion.title : Theme.t("Sin obsesión clara"),
                        subtitle: root.resumen.obsesion ? root.resumen.obsesion.artist : "",
                        detail: root.resumen.obsesion ? (root.resumen.obsesion.texto || (Theme.tf("{0} escuchas en {1} días", root.resumen.obsesion.escuchas, root.resumen.obsesion.dias))) : Theme.t("Ninguna canción repitió lo suficiente este mes."),
                        thumb: root.resumen.obsesion ? (root.resumen.obsesion.thumb || "") : ""
                    },
                    {
                        que: root.resumen.descubrimiento && root.resumen.descubrimiento.tipo === "artista" ? "artist" : "song",
                        pista: root.resumen.descubrimiento || null,
                        kicker: Theme.t("Descubrimiento"),
                        icon: Theme.iconSparkle,
                        present: !!root.resumen.descubrimiento,
                        title: root.resumen.descubrimiento ? (root.resumen.descubrimiento.nombre || root.resumen.descubrimiento.title || "") : Theme.t("Sin novedad destacada"),
                        subtitle: root.resumen.descubrimiento ? (root.resumen.descubrimiento.tipo === "artista" ? Theme.t("Artista nuevo") : (root.resumen.descubrimiento.artist || "")) : "",
                        detail: root.resumen.descubrimiento ? (root.resumen.descubrimiento.texto || Theme.tf("{0} escuchas", root.resumen.descubrimiento.escuchas)) : Theme.t("No hubo artistas nuevos con historial previo suficiente."),
                        thumb: root.resumen.descubrimiento ? (root.resumen.descubrimiento.thumb || "") : ""
                    },
                    {
                        que: "artist",
                        pista: root.resumen.regreso || null,
                        kicker: Theme.t("El que volvió"),
                        icon: Theme.iconRefresh,
                        present: !!root.resumen.regreso,
                        title: root.resumen.regreso ? root.resumen.regreso.artist : Theme.t("Sin regresos"),
                        subtitle: root.resumen.regreso ? (Theme.tf("{0} días sin sonar", root.resumen.regreso.diasSinSonar)) : "",
                        detail: root.resumen.regreso ? (root.resumen.regreso.texto || Theme.tf("{0} escuchas al volver", root.resumen.regreso.escuchas)) : Theme.t("Ningún artista ausente volvió con fuerza este mes."),
                        thumb: root.resumen.regreso ? (root.resumen.regreso.thumb || "") : ""
                    }
                ]

                Repeater {
                    model: parent.cards

                    Glass {
                        id: trioCard
                        required property var modelData
                        readonly property color cTint: root.fallbackColor(modelData.title + modelData.subtitle, "")

                        width: (detailCol.width - 28) / 3
                        height: 146
                        radius: Theme.radiusM
                        tint: modelData.present ? Theme.glass : Theme.well
                        opacity: modelData.present ? 1.0 : 0.6

                        Tocable {
                            pista: trioCard.modelData.present ? trioCard.modelData.pista : null
                            que: trioCard.modelData.que
                            radio: trioCard.radius
                            caratula: trioCara
                        }

                        Column {
                            x: 18
                            y: 16
                            width: parent.width - 36
                            spacing: 10

                            Row {
                                spacing: 7
                                Icon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    path: trioCard.modelData.icon
                                    size: 15
                                    color: trioCard.modelData.present ? Theme.accent : Theme.textFaint
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: trioCard.modelData.kicker.toUpperCase()
                                    color: Theme.textFaint
                                    font.pixelSize: Theme.fontMini
                                    font.weight: Font.DemiBold
                                    font.letterSpacing: Theme.labelSpacing
                                }
                            }

                            Row {
                                width: parent.width
                                spacing: 12

                                Item {
                                    id: trioCara
                                    width: 44
                                    height: 44
                                    anchors.verticalCenter: parent.verticalCenter

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: Theme.coverRadius(width)
                                        gradient: Gradient {
                                            GradientStop { position: 0.0; color: Qt.lighter(trioCard.cTint, 1.2) }
                                            GradientStop { position: 1.0; color: Qt.darker(trioCard.cTint, 1.6) }
                                        }
                                        Text {
                                            visible: trioCard.modelData.thumb === ""
                                            anchors.centerIn: parent
                                            text: root.monogram(trioCard.modelData.title)
                                            color: Theme.text
                                            font.pixelSize: Theme.fontBase
                                            font.weight: Font.Bold
                                        }
                                    }

                                    Cover {
                                        anchors.fill: parent
                                        visible: trioCard.modelData.thumb !== ""
                                        thumb: trioCard.modelData.thumb
                                        pixels: 120
                                        radius: Theme.coverRadius(width)
                                        placeholder: false
                                    }
                                }

                                Column {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - 56
                                    spacing: 2

                                    Text {
                                        width: parent.width
                                        text: trioCard.modelData.title
                                        color: Theme.text
                                        font.pixelSize: Theme.fontBody
                                        font.weight: Font.Bold
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        width: parent.width
                                        visible: text !== ""
                                        text: trioCard.modelData.subtitle
                                        color: Theme.textMuted
                                        font.pixelSize: Theme.fontSmall
                                        elide: Text.ElideRight
                                    }
                                }
                            }

                            Text {
                                width: parent.width
                                text: trioCard.modelData.detail
                                color: Theme.textMuted
                                font.pixelSize: Theme.fontSmall
                                wrapMode: Text.WordWrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }

            // Top 10: Canciones · Artistas · Álbumes
            Glass {
                id: topCard
                width: parent.width
                height: topCol.implicitHeight + 36
                radius: Theme.radiusL
                tint: Theme.glass

                readonly property var activeList: root.topTab === "artistas"
                    ? (root.resumen.topArtistas || [])
                    : root.topTab === "albumes"
                    ? (root.resumen.topAlbumes || [])
                    : (root.resumen.topCanciones || [])
                readonly property real maxEscuchas: activeList.length > 0 ? Math.max(1, activeList[0].escuchas || 1) : 1

                Column {
                    id: topCol
                    x: 22
                    y: 18
                    width: parent.width - 44
                    spacing: 12

                    Item {
                        width: parent.width
                        height: Theme.hit

                        SectionLabel {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            text: Theme.t("Top 10 del mes")
                        }

                        Tabs {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            navigate: false
                            well: true
                            current: root.topTab
                            tabs: [
                                { id: "canciones", label: Theme.t("Canciones") },
                                { id: "artistas", label: Theme.t("Artistas") },
                                { id: "albumes", label: Theme.t("Álbumes") }
                            ]
                            onPicked: id => root.topTab = id
                        }
                    }

                    Text {
                        visible: topCard.activeList.length === 0
                        text: Theme.t("No hay elementos suficientes en esta categoría.")
                        color: Theme.textFaint
                        font.pixelSize: Theme.fontSmall
                        topPadding: 6
                        bottomPadding: 6
                    }

                    Repeater {
                        model: topCard.activeList

                        Item {
                            id: rankRow
                            required property var modelData
                            readonly property string mainTitle: root.topTab === "artistas" ? (modelData.artist || "")
                                : root.topTab === "albumes" ? (modelData.album || "")
                                : (modelData.title || "")
                            readonly property string subTitle: root.topTab === "artistas" ? root.formatHoras(modelData.segundos)
                                : (modelData.artist || "")
                            readonly property color cTint: root.fallbackColor(mainTitle + subTitle, "")

                            width: topCol.width
                            height: 52

                            Tocable {
                                id: rankTocable
                                pista: rankRow.modelData
                                que: root.topTab === "artistas" ? "artist" : root.topTab === "albumes" ? "album" : "song"
                                caratula: rankCara
                            }

                            // Posición
                            Text {
                                x: 8
                                width: 26
                                anchors.verticalCenter: parent.verticalCenter
                                horizontalAlignment: Text.AlignRight
                                text: modelData.pos || ""
                                color: (modelData.pos || 99) <= 3 ? Theme.accent : Theme.textFaint
                                font.pixelSize: Theme.fontBase
                                font.weight: Font.Bold
                                font.features: ({ "tnum": 1 })
                            }

                            // Delta (+2, -1, nueva, =)
                            Text {
                                x: 40
                                width: 44
                                anchors.verticalCenter: parent.verticalCenter
                                horizontalAlignment: Text.AlignHCenter
                                text: {
                                    const d = modelData.delta || ""
                                    if (d === "nueva") return Theme.t("nueva")
                                    if (d.startsWith("+")) return d
                                    if (d.startsWith("-")) return "−" + d.slice(1)
                                    return d === "=" ? "—" : ""
                                }
                                color: {
                                    const d = modelData.delta || ""
                                    if (d === "nueva" || d.startsWith("+")) return Theme.accent
                                    return Theme.textFaint
                                }
                                font.pixelSize: Theme.fontMini
                                font.features: ({ "tnum": 1 })
                            }

                            // Carátula o placa cromática
                            Item {
                                id: rankCara
                                x: 92
                                anchors.verticalCenter: parent.verticalCenter
                                width: 36
                                height: 36

                                Rectangle {
                                    anchors.fill: parent
                                    radius: root.topTab === "artistas" ? width / 2 : Theme.coverRadius(width)
                                    gradient: Gradient {
                                        GradientStop { position: 0.0; color: Qt.lighter(rankRow.cTint, 1.2) }
                                        GradientStop { position: 1.0; color: Qt.darker(rankRow.cTint, 1.6) }
                                    }
                                    Text {
                                        visible: !rankRow.modelData.thumb || rankRow.modelData.thumb === ""
                                        anchors.centerIn: parent
                                        text: root.monogram(rankRow.mainTitle)
                                        color: Theme.text
                                        font.pixelSize: Theme.fontMini
                                        font.weight: Font.Bold
                                    }
                                }

                                Cover {
                                    anchors.fill: parent
                                    visible: !!(rankRow.modelData.thumb && rankRow.modelData.thumb !== "")
                                    thumb: rankRow.modelData.thumb || ""
                                    pixels: 120
                                    radius: root.topTab === "artistas" ? width / 2 : Theme.coverRadius(width)
                                    placeholder: false
                                }
                            }

                            Column {
                                x: 140
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.max(140, parent.width - 140 - 250)
                                spacing: 2

                                Text {
                                    width: parent.width
                                    text: rankRow.mainTitle
                                    color: rankTocable.suena ? Theme.accent : Theme.text
                                    font.pixelSize: Theme.fontBody
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }

                                Text {
                                    width: parent.width
                                    visible: text !== ""
                                    text: rankRow.subTitle
                                    color: Theme.textMuted
                                    font.pixelSize: Theme.fontSmall
                                    elide: Text.ElideRight
                                }
                            }

                            // Barra proporcional fina + recuento en tnum
                            Row {
                                anchors.right: parent.right
                                anchors.rightMargin: 12
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 14

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 110
                                    height: 5
                                    radius: height / 2
                                    color: Theme.well

                                    Rectangle {
                                        width: parent.width * Math.max(0.06, (rankRow.modelData.escuchas || 0) / topCard.maxEscuchas)
                                        height: parent.height
                                        radius: height / 2
                                        color: Theme.accent
                                    }
                                }

                                Text {
                                    width: 96
                                    horizontalAlignment: Text.AlignRight
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: Theme.tf("{0} escuchas", root.formatNumber(rankRow.modelData.escuchas))
                                    color: Theme.text
                                    font.pixelSize: Theme.fontSmall
                                    font.weight: Font.DemiBold
                                    font.features: ({ "tnum": 1 })
                                }
                            }

                        }
                    }
                }
            }

            // Bloque inferior de 2 columnas: Franjas + Dispositivos | Nota personal del mes
            Row {
                width: parent.width
                spacing: 16

                // Izquierda: Franjas horarias (R11) + App frente a móvil (R17)
                Glass {
                    width: (detailCol.width - 16) * 0.54
                    height: Math.max(246, leftSplitCol.implicitHeight + 36)
                    radius: Theme.radiusL
                    tint: Theme.glass

                    Column {
                        id: leftSplitCol
                        x: 20
                        y: 18
                        width: parent.width - 40
                        spacing: 14

                        Row {
                            width: parent.width
                            spacing: 8
                            SectionLabel {
                                anchors.verticalCenter: parent.verticalCenter
                                text: Theme.t("Franjas horarias")
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: !!(detailFlick.hor && detailFlick.hor.etiqueta)
                                text: "· " + (detailFlick.hor.etiqueta || "")
                                color: Theme.accent
                                font.pixelSize: Theme.fontSmall
                                font.weight: Font.DemiBold
                            }
                        }

                        // 4 franjas: Madrugada, Mañana, Tarde, Noche
                        Column {
                            id: horarioCol
                            width: parent.width
                            spacing: 8

                            readonly property real totalHor: Math.max(1,
                                (detailFlick.hor.madrugada || 0) + (detailFlick.hor.manana || 0)
                                + (detailFlick.hor.tarde || 0) + (detailFlick.hor.noche || 0))

                            Repeater {
                                model: [
                                    { key: "madrugada", label: Theme.t("Madrugada (0–6 h)"), val: detailFlick.hor.madrugada || 0 },
                                    { key: "manana", label: Theme.t("Mañana (6–12 h)"), val: detailFlick.hor.manana || 0 },
                                    { key: "tarde", label: Theme.t("Tarde (12–20 h)"), val: detailFlick.hor.tarde || 0 },
                                    { key: "noche", label: Theme.t("Noche (20–24 h)"), val: detailFlick.hor.noche || 0 }
                                ]

                                Item {
                                    required property var modelData
                                    readonly property bool dom: detailFlick.hor.dominante === modelData.key
                                    width: leftSplitCol.width
                                    height: 22

                                    Text {
                                        x: 0
                                        width: 144
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.label
                                        color: dom ? Theme.text : Theme.textMuted
                                        font.pixelSize: Theme.fontSmall
                                        font.weight: dom ? Font.DemiBold : Font.Normal
                                    }

                                    Rectangle {
                                        x: 152
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width - 152 - 84
                                        height: 6
                                        radius: height / 2
                                        color: Theme.well

                                        Rectangle {
                                            width: parent.width * Math.min(1, modelData.val / horarioCol.totalHor)
                                            height: parent.height
                                            radius: height / 2
                                            color: dom ? Theme.accent : Theme.controlActive
                                        }
                                    }

                                    Text {
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: root.formatHoras(modelData.val)
                                        color: Theme.textMuted
                                        font.pixelSize: Theme.fontMini
                                        font.features: ({ "tnum": 1 })
                                    }
                                }
                            }
                        }

                        Rectangle {
                            width: parent.width
                            height: 1
                            color: Theme.glassBorder
                        }

                        SectionLabel { text: Theme.t("App frente a móvil") }

                        Column {
                            width: parent.width
                            spacing: 8

                            Repeater {
                                model: (detailFlick.orig && detailFlick.orig.porDispositivo) || []

                                Item {
                                    required property var modelData
                                    width: leftSplitCol.width
                                    height: 24

                                    Row {
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 8

                                        Icon {
                                            anchors.verticalCenter: parent.verticalCenter
                                            path: root.iconFor(modelData.icono)
                                            size: 14
                                            color: Theme.textMuted
                                        }

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: modelData.etiqueta || modelData.dispositivo
                                            color: Theme.text
                                            font.pixelSize: Theme.fontSmall
                                        }
                                    }

                                    Row {
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 10

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: root.formatHoras(modelData.segundos)
                                            color: Theme.textMuted
                                            font.pixelSize: Theme.fontMini
                                            font.features: ({ "tnum": 1 })
                                        }

                                        Text {
                                            width: 44
                                            horizontalAlignment: Text.AlignRight
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: Math.round((modelData.porcentaje || 0) * 100) + " %"
                                            color: Theme.accent
                                            font.pixelSize: Theme.fontSmall
                                            font.weight: Font.DemiBold
                                            font.features: ({ "tnum": 1 })
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Derecha: Nota personal del mes (R18)
                Glass {
                    width: (detailCol.width - 16) * 0.46
                    height: Math.max(246, leftSplitCol.implicitHeight + 36)
                    radius: Theme.radiusL
                    tint: Theme.glass

                    Column {
                        x: 20
                        y: 18
                        width: parent.width - 40
                        spacing: 12

                        Row {
                            spacing: 8
                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                path: Theme.iconEdit
                                size: 15
                                color: Theme.accent
                            }
                            SectionLabel {
                                anchors.verticalCenter: parent.verticalCenter
                                text: Theme.t("Nota personal del mes")
                            }
                        }

                        Text {
                            width: parent.width
                            text: Theme.t("Un recuerdo breve para acompañar este mes (se guarda en tu diario local al pulsar Intro o salir del campo).")
                            color: Theme.textMuted
                            font.pixelSize: Theme.fontSmall
                            wrapMode: Text.WordWrap
                        }

                        TextField {
                            id: noteInput
                            width: parent.width
                            placeholder: Theme.t("Ej.: Semana de exámenes, viaje, concierto…")
                            onActiveFocusChanged: root.editingChanged(activeFocus)
                            onCommitted: text => {
                                if (root.resumen && root.resumen.clave) {
                                    Historia.saveMonthNote(root.resumen.clave, text.trim())
                                    root.notified(Theme.tf("Nota guardada para {0}", root.resumen.titulo || root.resumen.clave), "nota-mes", false)
                                }
                            }
                        }

                        Row {
                            spacing: 8

                            PillButton {
                                text: Theme.t("Guardar nota")
                                icon: Theme.iconCheck
                                onClicked: {
                                    if (root.resumen && root.resumen.clave) {
                                        Historia.saveMonthNote(root.resumen.clave, noteInput.text.trim())
                                        root.notified(Theme.tf("Nota guardada para {0}", root.resumen.titulo || root.resumen.clave), "nota-mes", false)
                                    }
                                }
                            }

                            PillButton {
                                visible: noteInput.text.trim() !== ""
                                text: Theme.t("Borrar")
                                icon: Theme.iconTrash
                                onClicked: {
                                    noteInput.text = ""
                                    if (root.resumen && root.resumen.clave) {
                                        Historia.saveMonthNote(root.resumen.clave, "")
                                        root.notified(Theme.t("Nota eliminada"), "nota-mes", false)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ── Exportación de tarjeta PNG (R14) con composición dedicada cargada solo al guardar ──
    Loader {
        id: savePngDialogLoader
        active: false
        sourceComponent: FileDialog {
            title: Theme.t("Guardar tarjeta mensual PNG")
            fileMode: FileDialog.SaveFile
            nameFilters: [Theme.t("Imagen PNG") + " (*.png)"]
            onAccepted: {
                let p = root.urlToLocalPath(selectedFile.toString())
                if (p !== "" && !p.toLowerCase().endsWith(".png"))
                    p += ".png"
                root.pendingSavePath = p
                savePngDialogLoader.active = false
                if (p !== "")
                    shareCardLoader.active = true
            }
            onRejected: savePngDialogLoader.active = false
        }
    }

    Loader {
        id: shareCardLoader
        active: false
        x: -2400
        y: -2400
        onLoaded: {
            Qt.callLater(() => {
                if (!item)
                    return
                item.grabToImage(result => {
                    const saved = result.saveToFile(root.pendingSavePath)
                    root.notified(saved ? Theme.t("Tarjeta PNG guardada correctamente") : Theme.t("No se pudo guardar la tarjeta PNG"), "tarjeta", !saved)
                    root.pendingSavePath = ""
                    shareCardLoader.active = false
                })
            })
        }
        sourceComponent: Rectangle {
            width: 960
            height: 540
            color: Theme.ground

            Rectangle {
                anchors.fill: parent
                anchors.margins: 28
                radius: Theme.radiusL
                color: Theme.glassStrong
                border.width: 1
                border.color: Theme.glassBorder

                Column {
                    x: 36
                    y: 32
                    width: parent.width - 72
                    spacing: 16

                    SectionLabel { text: Theme.t("Resumen mensual · Historia musical") }

                    Text {
                        text: root.resumen.titulo || ""
                        color: Theme.text
                        font.pixelSize: Theme.fontDisplay
                        font.weight: Font.Bold
                    }

                    Text {
                        readonly property var t: root.resumen.totales || ({})
                        text: (t.horasTexto || "") + "  ·  " + Theme.tf("{0} escuchas", root.formatNumber(t.escuchas)) + "  ·  "
                              + Theme.tf("{0} canciones", root.formatNumber(t.canciones)) + "  ·  " + Theme.tf("{0} artistas", root.formatNumber(t.artistas))
                        color: Theme.accent
                        font.pixelSize: Theme.fontHeading
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                    }

                    Rectangle {
                        width: parent.width
                        height: 1
                        color: Theme.glassBorder
                    }

                    Column {
                        width: parent.width
                        spacing: 10

                        SectionLabel { text: Theme.t("Top 5 canciones") }

                        Repeater {
                            model: (root.resumen.topCanciones || []).slice(0, 5)
                            Text {
                                required property var modelData
                                text: modelData.pos + ".  " + modelData.title + " — " + modelData.artist + "  (" + modelData.escuchas + ")"
                                color: Theme.text
                                font.pixelSize: Theme.fontBody
                                font.features: ({ "tnum": 1 })
                                elide: Text.ElideRight
                                width: parent.width
                            }
                        }
                    }

                    Text {
                        visible: !!(root.resumen.nota && root.resumen.nota !== "")
                        text: "«" + (root.resumen.nota || "") + "»"
                        color: Theme.textMuted
                        font.pixelSize: Theme.fontBase
                        font.italic: true
                        width: parent.width
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }
}
