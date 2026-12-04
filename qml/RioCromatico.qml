import QtQuick
import app.musicplayer

// Línea temporal de Historia musical — Estilo 3: «Río Cromático».
// Todo el lienzo es estático (se pinta una sola vez al cambiar datos, selección, tamaño o skin)
// y usa un único gestor de puntero sobre el río para ofrecer arrastre 1:1 sin coste en reposo.
Item {
    id: root

    property string escala: "mes"
    property string pendingFocusDate: ""
    property string selectedDate: ""
    property string currentAnchorDate: ""
    property var expandedSessions: ({})

    signal importRequested()
    signal openRelatedRequested(var item, string que)
    signal escalaChangeRequested(string nextEscala)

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

    function formatHoras(segundos) {
        const s = Math.max(0, Math.round(Number(segundos) || 0))
        const h = Math.floor(s / 3600)
        const m = Math.floor((s % 3600) / 60)
        if (h > 0 && m > 0)
            return h + " h " + m + " min"
        if (h > 0)
            return h + " h"
        if (m > 0)
            return m + " min"
        return s > 0 ? "< 1 min" : "0 min"
    }

    function iconFor(key) {
        switch (key) {
        case "laptop": return Theme.iconLaptop
        case "phone": return Theme.iconPhone
        case "flame": return Theme.iconFlame
        case "star": return Theme.iconStar
        case "trophy": return Theme.iconTrophy
        case "clock": return Theme.iconClock
        default: return Theme.iconClock
        }
    }

    function fallbackColor(text, explicitColor) {
        if (explicitColor && explicitColor !== "")
            return explicitColor
        let hash = 0
        const str = text || "historia"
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

    function shortDate(iso) {
        if (!iso || iso.length < 10)
            return iso || ""
        const meses = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"]
        const m = parseInt(iso.slice(5, 7)) - 1
        const d = parseInt(iso.slice(8, 10))
        return d + " " + (meses[m] || "")
    }

    readonly property var linea: parseObj(Historia.lineaJson)
    readonly property var dia: parseObj(Historia.diaJson)
    readonly property var puntos: linea.puntos || []
    readonly property var picos: linea.picos || []
    readonly property var hitos: linea.hitos || []
    readonly property var huecos: linea.huecos || []
    readonly property var diasAnio: linea.dias || []
    readonly property var totales: linea.totales || ({})
    readonly property bool isGrafito: Theme.ambient <= 0.35 && Theme.radius <= 8

    // Serie continua para el lienzo del río: conserva los días vacíos dentro del periodo en mes/semana
    // para que los huecos se estrechen visiblemente y el arrastre sea continuo.
    readonly property var riverSeries: {
        const pts = puntos
        if (!pts || pts.length === 0)
            return []
        if (linea.escala === "mes" && linea.desde && linea.desde.length === 10) {
            const byKey = {}
            let maxDay = 1
            for (let i = 0; i < pts.length; ++i) {
                byKey[pts[i].clave] = pts[i]
                const d = parseInt(pts[i].clave.slice(8, 10))
                if (d > maxDay)
                    maxDay = d
            }
            const prefix = linea.desde.slice(0, 8)
            const totalDays = linea.siguiente && linea.siguiente !== ""
                              ? parseInt((linea.hasta || linea.desde).slice(8, 10))
                              : Math.max(maxDay, 4)
            const out = []
            for (let d = 1; d <= totalDays; ++d) {
                const dd = d < 10 ? ("0" + d) : ("" + d)
                const key = prefix + dd
                const p = byKey[key]
                if (p) {
                    out.push(p)
                } else {
                    out.push({
                        clave: key,
                        etiqueta: "" + d,
                        escuchas: 0,
                        segundos: 0,
                        intensidad: 0,
                        obra: "",
                        artista: "",
                        thumb: "",
                        color: "",
                        movil: false,
                        pico: false
                    })
                }
            }
            return out
        }
        return pts
    }

    // Hasta 4 tarjetas destacadas arriba del río: picos, días con hito y días más intensos.
    readonly property var keyCards: {
        const pts = puntos
        if (!pts || pts.length === 0)
            return []
        const hitosByFecha = {}
        for (let i = 0; i < hitos.length; ++i) {
            if (!hitosByFecha[hitos[i].fecha])
                hitosByFecha[hitos[i].fecha] = hitos[i]
        }
        const byClave = {}
        for (let i = 0; i < pts.length; ++i)
            byClave[pts[i].clave] = pts[i]

        const chosen = []
        const seen = {}
        function pushCard(p, badgeType, badgeText) {
            if (!p || seen[p.clave] || chosen.length >= 4)
                return
            seen[p.clave] = true
            chosen.push({
                clave: p.clave,
                etiqueta: linea.escala === "mes" || linea.escala === "semana" ? shortDate(p.clave) : p.etiqueta,
                obra: p.obra || p.artista || p.etiqueta,
                artista: p.artista || "",
                thumb: p.thumb || "",
                color: p.color || "",
                segundos: p.segundos || 0,
                escuchas: p.escuchas || 0,
                movil: !!p.movil,
                badgeType: badgeType,
                badgeText: badgeText
            })
        }

        // 1. Picos primero
        for (let i = 0; i < picos.length; ++i) {
            const p = byClave[picos[i].clave]
            if (p)
                pushCard(p, "flame", "Pico")
        }
        // 2. Días con hitos
        for (let i = 0; i < hitos.length; ++i) {
            const p = byClave[hitos[i].fecha]
            if (p)
                pushCard(p, hitos[i].tipo || "star", "Hito")
        }
        // 3. Resto por mayor duración
        const sorted = pts.slice().sort((a, b) => (b.segundos || 0) - (a.segundos || 0))
        for (let i = 0; i < sorted.length && chosen.length < 4; ++i) {
            const p = sorted[i]
            pushCard(p, p.pico ? "flame" : (hitosByFecha[p.clave] ? "star" : (p.movil ? "phone" : "clock")),
                     p.pico ? "Pico" : (hitosByFecha[p.clave] ? "Hito" : (p.movil ? "Móvil" : "Destacado")))
        }
        return chosen
    }

    function selectPoint(clave) {
        if (!clave || clave === "")
            return
        if (linea.escala === "ano" && clave.length === 7) {
            // En escala año, pulsar un mes salta a ese mes en escala «mes».
            root.currentAnchorDate = clave + "-01"
            root.escalaChangeRequested("mes")
            Historia.loadLinea("mes", clave + "-01", "")
            return
        }
        if (clave.length === 10) {
            selectedDate = clave
            currentAnchorDate = clave
            Historia.loadDia(clave)
            riverCanvas.requestPaint()
        }
    }

    function isSessionExpanded(sesionId, index) {
        if (expandedSessions[sesionId] !== undefined)
            return expandedSessions[sesionId]
        return index === 0
    }

    function toggleSession(sesionId, index) {
        const next = Object.assign({}, expandedSessions)
        next[sesionId] = !isSessionExpanded(sesionId, index)
        expandedSessions = next
    }

    function syncFromLinea() {
        if (!linea || !linea.escala)
            return
        const pts = linea.puntos || []
        const dias = linea.dias || []
        if (pendingFocusDate !== "") {
            const target = pendingFocusDate
            pendingFocusDate = ""
            selectedDate = target
            currentAnchorDate = target
            Historia.loadDia(target)
        } else if (linea.escala === "dia" && linea.desde) {
            selectedDate = linea.desde
            currentAnchorDate = linea.desde
            Historia.loadDia(linea.desde)
        } else if (linea.escala === "ano") {
            const target = dias.length > 0 ? dias[dias.length - 1].fecha : (linea.hoy || "")
            if (target !== "") {
                selectedDate = target
                currentAnchorDate = target
                Historia.loadDia(target)
            }
        } else if (pts.length > 0) {
            // Enfocar el último día con escuchas del periodo (o conservar la selección si sigue en rango).
            let chosen = pts[pts.length - 1].clave
            if (selectedDate !== "" && pts.some(p => p.clave === selectedDate))
                chosen = selectedDate
            selectedDate = chosen
            currentAnchorDate = chosen
            Historia.loadDia(chosen)
        }
        riverCanvas.requestPaint()
        yearHeatmap.requestPaint()
    }

    onLineaChanged: syncFromLinea()
    Component.onCompleted: syncFromLinea()

    onDiaChanged: {
        // Al cambiar de día, la primera sesión aparece desplegada por defecto.
        expandedSessions = ({})
    }

    // Re-pintar al cambiar skin o modo plano (sin temporizadores ni bucles).
    Connections {
        target: AppSettings
        function onSkinDataChanged() {
            riverCanvas.requestPaint()
            yearHeatmap.requestPaint()
        }
        function onRevisionChanged() {
            riverCanvas.requestPaint()
            yearHeatmap.requestPaint()
        }
    }

    // Temporizador puntual (solo activo durante un arrastre horizontal) para no saturar SQLite.
    Timer {
        id: scrubLoadTimer
        interval: 90
        repeat: false
        property string targetDate: ""
        onTriggered: {
            if (targetDate !== "")
                Historia.loadDia(targetDate)
        }
    }

    // ── Contenido desplazable principal ─────────────────────────────────────────────────────
    Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: mainCol.implicitHeight + 28
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        WheelScroll { view: flick }

        Column {
            id: mainCol
            x: Theme.margin
            width: flick.width - 2 * Theme.margin
            spacing: 16

            // 1. Cabecera del periodo
            Item {
                width: parent.width
                height: Theme.hit

                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    IconButton {
                        icon: Theme.iconBack
                        label: "Periodo anterior"
                        solid: true
                        enabled: !!(root.linea.anterior && root.linea.anterior !== "")
                        opacity: enabled ? 1 : 0.35
                        onClicked: if (root.linea.anterior) Historia.loadLinea(root.escala, root.linea.anterior, "")
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.linea.titulo || "Cargando historia…"
                        color: Theme.text
                        font.pixelSize: Theme.fontHeading
                        font.weight: Font.Bold
                    }

                    IconButton {
                        icon: Theme.iconForward
                        label: "Periodo siguiente"
                        solid: true
                        enabled: !!(root.linea.siguiente && root.linea.siguiente !== "")
                        opacity: enabled ? 1 : 0.35
                        onClicked: if (root.linea.siguiente) Historia.loadLinea(root.escala, root.linea.siguiente, "")
                    }

                    PillButton {
                        visible: !!(root.linea.siguiente && root.linea.siguiente !== "")
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Hoy"
                        onClicked: Historia.loadLinea(root.escala, "", "")
                    }
                }

                // Totales compactos del periodo en tnum
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 14
                    visible: (root.totales.escuchas || 0) > 0

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: (root.totales.horasTexto || root.formatHoras(root.totales.segundos))
                              + "  ·  " + root.formatNumber(root.totales.escuchas) + " escuchas"
                              + "  ·  " + root.formatNumber(root.totales.artistas) + " artistas"
                        color: Theme.textMuted
                        font.pixelSize: Theme.fontSmall
                        font.features: ({ "tnum": 1 })
                    }
                }
            }

            // 2. Tira superior de días clave / picos (hasta 4 tarjetas limpias)
            Row {
                id: peaksRow
                width: parent.width
                spacing: 12
                visible: root.keyCards.length > 0

                Repeater {
                    model: root.keyCards

                    Glass {
                        id: peakCard
                        required property var modelData
                        required property int index

                        readonly property bool selected: modelData.clave === root.selectedDate
                        readonly property color cardTint: root.fallbackColor(modelData.artista + modelData.obra, modelData.color)

                        width: (peaksRow.width - peaksRow.spacing * (root.keyCards.length - 1)) / root.keyCards.length
                        height: 68
                        radius: Theme.radiusM
                        tint: selected ? Theme.controlActive : (peakHover.hovered ? Theme.control : Theme.glass)
                        scale: !Theme.reducedMotion && peakTap.pressed ? Theme.pressScale : 1

                        Behavior on scale {
                            enabled: !Theme.reducedMotion
                            NumberAnimation {
                                duration: Theme.animPress
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Theme.easeOutCurve
                            }
                        }

                        Accessible.role: Accessible.Button
                        Accessible.name: modelData.etiqueta + ", " + modelData.obra + ", " + root.formatHoras(modelData.segundos)
                        Accessible.onPressAction: root.selectPoint(modelData.clave)

                        Rectangle {
                            anchors.fill: parent
                            radius: peakCard.radius
                            color: "transparent"
                            border.width: peakCard.selected ? 1.5 : 1
                            border.color: peakCard.selected ? Theme.accent : Theme.glassBorder
                        }

                        // Carátula o placa cromática elegante si no hay thumb (ej. en demo).
                        Item {
                            x: 10
                            anchors.verticalCenter: parent.verticalCenter
                            width: 48
                            height: 48

                            Rectangle {
                                anchors.fill: parent
                                radius: Theme.coverRadius(width)
                                gradient: Gradient {
                                    GradientStop { position: 0.0; color: Qt.lighter(peakCard.cardTint, 1.25) }
                                    GradientStop { position: 1.0; color: Qt.darker(peakCard.cardTint, 1.7) }
                                }
                                border.width: 1
                                border.color: Qt.rgba(1, 1, 1, 0.14)

                                Text {
                                    visible: peakCard.modelData.thumb === ""
                                    anchors.centerIn: parent
                                    text: root.monogram(peakCard.modelData.artista || peakCard.modelData.obra)
                                    color: Theme.text
                                    font.pixelSize: Theme.fontBase
                                    font.weight: Font.Bold
                                    opacity: 0.92
                                }
                            }

                            Cover {
                                anchors.fill: parent
                                visible: peakCard.modelData.thumb !== ""
                                thumb: peakCard.modelData.thumb
                                pixels: 120
                                radius: Theme.coverRadius(width)
                                placeholder: false
                            }
                        }

                        Column {
                            x: 68
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 68 - 76
                            spacing: 2

                            Row {
                                width: parent.width
                                spacing: 6

                                Text {
                                    text: peakCard.modelData.etiqueta
                                    color: peakCard.selected ? Theme.accent : Theme.textFaint
                                    font.pixelSize: Theme.fontMini
                                    font.weight: Font.DemiBold
                                    font.features: ({ "tnum": 1 })
                                }

                                Text {
                                    text: "· " + peakCard.modelData.badgeText
                                    color: Theme.textFaint
                                    font.pixelSize: Theme.fontMini
                                }
                            }

                            Text {
                                width: parent.width
                                text: peakCard.modelData.obra
                                color: Theme.text
                                font.pixelSize: Theme.fontBase
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }

                            Text {
                                width: parent.width
                                visible: text !== ""
                                text: peakCard.modelData.artista
                                color: Theme.textMuted
                                font.pixelSize: Theme.fontMini
                                elide: Text.ElideRight
                            }
                        }

                        Column {
                            anchors.right: parent.right
                            anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4

                            Icon {
                                anchors.right: parent.right
                                path: root.iconFor(peakCard.modelData.badgeType)
                                size: 14
                                color: peakCard.modelData.badgeType === "flame" || peakCard.selected ? Theme.accent : Theme.textMuted
                            }

                            Text {
                                anchors.right: parent.right
                                text: root.formatHoras(peakCard.modelData.segundos)
                                color: Theme.text
                                font.pixelSize: Theme.fontMini
                                font.weight: Font.DemiBold
                                font.features: ({ "tnum": 1 })
                            }
                        }

                        HoverHandler {
                            id: peakHover
                            cursorShape: Qt.PointingHandCursor
                        }

                        TapHandler {
                            id: peakTap
                            gesturePolicy: TapHandler.ReleaseWithinBounds
                            onTapped: root.selectPoint(peakCard.modelData.clave)
                        }
                    }
                }
            }

            // 3. Lienzo del Río Cromático (Estilo 3)
            Glass {
                id: riverCard
                width: parent.width
                height: riverHeader.height + riverCanvas.height + (yearHeatmapBox.visible ? yearHeatmapBox.height + 12 : 0) + 28
                radius: Theme.radiusL
                tint: Theme.glass

                property int hoverIndex: -1

                readonly property var inspectedPoint: {
                    const series = root.riverSeries
                    if (!series || series.length === 0)
                        return null
                    if (hoverIndex >= 0 && hoverIndex < series.length)
                        return series[hoverIndex]
                    for (let i = 0; i < series.length; ++i)
                        if (series[i].clave === root.selectedDate)
                            return series[i]
                    return series[series.length - 1]
                }

                Item {
                    id: riverHeader
                    x: 20
                    y: 14
                    width: parent.width - 40
                    height: 24

                    Row {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 12

                        SectionLabel {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Río cromático"
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: riverCard.inspectedPoint !== null
                            text: {
                                const p = riverCard.inspectedPoint
                                if (!p)
                                    return ""
                                if ((p.segundos || 0) <= 0)
                                    return root.shortDate(p.clave) + " · sin escuchas"
                                const when = (root.linea.escala === "mes" || root.linea.escala === "semana") ? root.shortDate(p.clave) : p.etiqueta
                                const what = p.obra ? (" · " + p.obra + (p.artista ? " — " + p.artista : "")) : ""
                                return when + " · " + root.formatHoras(p.segundos) + what
                            }
                            color: Theme.textMuted
                            font.pixelSize: Theme.fontSmall
                            font.features: ({ "tnum": 1 })
                            elide: Text.ElideRight
                        }
                    }

                    // Leyenda discreta de precisión y móvil
                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 14

                        Row {
                            spacing: 6
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 8
                                height: 8
                                radius: width / 2
                                color: Theme.accent
                            }
                            Text {
                                text: "Esta app"
                                color: Theme.textFaint
                                font.pixelSize: Theme.fontMini
                            }
                        }

                        Row {
                            spacing: 6
                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                path: Theme.iconPhone
                                size: 12
                                color: Theme.textFaint
                            }
                            Text {
                                text: "Rayado = móvil"
                                color: Theme.textFaint
                                font.pixelSize: Theme.fontMini
                            }
                        }

                        Row {
                            spacing: 6
                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                path: Theme.iconFlame
                                size: 12
                                color: Theme.accent
                            }
                            Text {
                                text: "Pico"
                                color: Theme.textFaint
                                font.pixelSize: Theme.fontMini
                            }
                        }
                    }
                }

                // Canvas estático: se pinta una sola vez al cambiar datos, tamaño, selección o skin.
                Canvas {
                    id: riverCanvas
                    x: 16
                    y: riverHeader.y + riverHeader.height + 8
                    width: parent.width - 32
                    height: 174
                    renderStrategy: Canvas.Cooperative

                    onWidthChanged: requestPaint()
                    onHeightChanged: requestPaint()

                    function hexToRgba(hex, alpha, desat) {
                        const c = Qt.color(hex || Theme.accent)
                        if (desat) {
                            const lum = 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
                            const r = Math.round((c.r * 0.35 + lum * 0.65) * 255)
                            const g = Math.round((c.g * 0.35 + lum * 0.65) * 255)
                            const b = Math.round((c.b * 0.35 + lum * 0.65) * 255)
                            return "rgba(" + r + "," + g + "," + b + "," + alpha + ")"
                        }
                        return "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + alpha + ")"
                    }

                    function qmlColorRgba(c, alpha) {
                        return "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + alpha + ")"
                    }

                    onPaint: {
                        const ctx = getContext("2d")
                        ctx.reset()
                        ctx.clearRect(0, 0, width, height)

                        const series = root.riverSeries
                        const padX = 24
                        const axisH = 24
                        const plotW = Math.max(10, width - 2 * padX)
                        const plotH = Math.max(40, height - axisH - 12)
                        const cy = 8 + plotH / 2
                        const maxAmp = plotH * 0.44

                        // Línea guía central punteada
                        ctx.save()
                        ctx.strokeStyle = qmlColorRgba(Theme.textFaint, 0.25)
                        ctx.lineWidth = 1
                        ctx.setLineDash([3, 5])
                        ctx.beginPath()
                        ctx.moveTo(padX, cy)
                        ctx.lineTo(width - padX, cy)
                        ctx.stroke()
                        ctx.restore()

                        if (!series || series.length === 0)
                            return

                        const n = series.length
                        const stepX = n > 1 ? plotW / (n - 1) : 0
                        const xs = []
                        const amps = []

                        for (let i = 0; i < n; ++i) {
                            const p = series[i]
                            const x = n > 1 ? (padX + i * stepX) : (width / 2)
                            const raw = Math.max(0, Math.min(1, Number(p.intensidad) || 0))
                            const amp = raw > 0 ? (6 + maxAmp * Math.pow(raw, 0.72)) : 1.5
                            xs.push(x)
                            amps.push(amp)
                        }

                        // Degradado cromático horizontal del río
                        const grad = ctx.createLinearGradient(padX, 0, width - padX, 0)
                        const desat = root.isGrafito
                        for (let i = 0; i < n; ++i) {
                            const stop = n > 1 ? i / (n - 1) : 0.5
                            const col = series[i].color && series[i].color !== "" ? series[i].color : Theme.accent
                            const alpha = (series[i].segundos || 0) > 0 ? (desat ? 0.62 : 0.84) : 0.14
                            grad.addColorStop(stop, hexToRgba(col, alpha, desat))
                        }

                        function traceRiver(scaleAmp) {
                            ctx.beginPath()
                            if (n === 1) {
                                const x0 = xs[0]
                                const a0 = amps[0] * scaleAmp
                                ctx.ellipse(x0 - 48, cy - a0, 96, a0 * 2)
                                return
                            }
                            ctx.moveTo(xs[0], cy - amps[0] * scaleAmp)
                            for (let i = 0; i < n - 1; ++i) {
                                const mx = (xs[i] + xs[i + 1]) * 0.5
                                const y0 = cy - amps[i] * scaleAmp
                                const y1 = cy - amps[i + 1] * scaleAmp
                                ctx.bezierCurveTo(mx, y0, mx, y1, xs[i + 1], y1)
                            }
                            ctx.lineTo(xs[n - 1], cy + amps[n - 1] * scaleAmp)
                            for (let i = n - 1; i > 0; --i) {
                                const mx = (xs[i] + xs[i - 1]) * 0.5
                                const y0 = cy + amps[i] * scaleAmp
                                const y1 = cy + amps[i - 1] * scaleAmp
                                ctx.bezierCurveTo(mx, y0, mx, y1, xs[i - 1], y1)
                            }
                            ctx.closePath()
                        }

                        // Halo suave detrás del río (omitido en modo Plano)
                        if (!Theme.ambientFlat && !desat) {
                            ctx.save()
                            traceRiver(1.06)
                            ctx.globalAlpha = 0.18
                            ctx.fillStyle = grad
                            ctx.fill()
                            ctx.restore()
                        }

                        // Cuerpo principal del río
                        ctx.save()
                        traceRiver(1.0)
                        ctx.fillStyle = grad
                        ctx.fill()

                        // Rayado diagonal sutil en los tramos con escuchas de móvil (precisión estimada)
                        ctx.clip()
                        ctx.strokeStyle = qmlColorRgba(Theme.text, 0.24)
                        ctx.lineWidth = 1.2
                        const bandW = n > 1 ? stepX : 96
                        for (let i = 0; i < n; ++i) {
                            if (!series[i].movil)
                                continue
                            const xL = xs[i] - bandW * 0.5
                            const xR = xs[i] + bandW * 0.5
                            ctx.beginPath()
                            for (let sx = xL - plotH; sx < xR + plotH; sx += 7) {
                                ctx.moveTo(sx, 0)
                                ctx.lineTo(sx + plotH, plotH + 16)
                            }
                            ctx.stroke()
                        }
                        ctx.restore()

                        // Banda luminosa interior (profundidad sedosa; plana si ambientFlat)
                        if (!Theme.ambientFlat) {
                            ctx.save()
                            traceRiver(0.42)
                            ctx.fillStyle = qmlColorRgba(Theme.text, desat ? 0.08 : 0.16)
                            ctx.fill()
                            ctx.restore()
                        }

                        // Borde fino arquitectónico superior e inferior
                        ctx.save()
                        traceRiver(1.0)
                        ctx.strokeStyle = desat ? qmlColorRgba(Theme.accent, 0.72) : qmlColorRgba(Theme.text, 0.28)
                        ctx.lineWidth = desat ? 1.5 : 1.1
                        ctx.stroke()
                        ctx.restore()

                        // Marcas discretas en picos e hitos
                        const hitosSet = {}
                        for (let i = 0; i < root.hitos.length; ++i)
                            hitosSet[root.hitos[i].fecha] = true

                        for (let i = 0; i < n; ++i) {
                            const p = series[i]
                            if (p.pico || hitosSet[p.clave]) {
                                const topY = cy - amps[i] - 5
                                ctx.beginPath()
                                ctx.arc(xs[i], topY, p.pico ? 3.5 : 2.8, 0, Math.PI * 2)
                                ctx.fillStyle = p.pico ? qmlColorRgba(Theme.accent, 0.95) : qmlColorRgba(Theme.text, 0.85)
                                ctx.fill()
                            }
                        }

                        // Índice activo (seleccionado y hover)
                        let selIdx = -1
                        for (let i = 0; i < n; ++i) {
                            if (series[i].clave === root.selectedDate) {
                                selIdx = i
                                break
                            }
                        }

                        if (riverCard.hoverIndex >= 0 && riverCard.hoverIndex < n && riverCard.hoverIndex !== selIdx) {
                            const hx = xs[riverCard.hoverIndex]
                            ctx.save()
                            ctx.strokeStyle = qmlColorRgba(Theme.text, 0.35)
                            ctx.lineWidth = 1
                            ctx.beginPath()
                            ctx.moveTo(hx, 8)
                            ctx.lineTo(hx, 8 + plotH)
                            ctx.stroke()
                            ctx.restore()
                        }

                        if (selIdx >= 0) {
                            const sx = xs[selIdx]
                            ctx.save()
                            ctx.strokeStyle = qmlColorRgba(Theme.text, 0.75)
                            ctx.lineWidth = 1.5
                            ctx.beginPath()
                            ctx.moveTo(sx, 6)
                            ctx.lineTo(sx, 10 + plotH)
                            ctx.stroke()

                            if (!Theme.ambientFlat) {
                                ctx.beginPath()
                                ctx.arc(sx, cy, 10, 0, Math.PI * 2)
                                ctx.fillStyle = qmlColorRgba(Theme.accent, 0.35)
                                ctx.fill()
                            }

                            ctx.beginPath()
                            ctx.arc(sx, cy, 4.5, 0, Math.PI * 2)
                            ctx.fillStyle = qmlColorRgba(Theme.text, 1.0)
                            ctx.fill()
                            ctx.restore()
                        }

                        // Etiquetas del eje inferior (espaciadas para no solaparse)
                        const maxLabels = Math.max(4, Math.floor(plotW / 68))
                        const stride = Math.max(1, Math.ceil(n / maxLabels))
                        ctx.font = Theme.fontMini + "px sans-serif"
                        ctx.textAlign = "center"
                        ctx.textBaseline = "bottom"
                        for (let i = 0; i < n; ++i) {
                            const isEdge = i === 0 || i === n - 1
                            const isSel = i === selIdx
                            if (!isEdge && !isSel && i % stride !== 0)
                                continue
                            if (isEdge && selIdx >= 0 && Math.abs(xs[i] - xs[selIdx]) < 36 && !isSel)
                                continue
                            ctx.fillStyle = isSel ? qmlColorRgba(Theme.text, 0.95) : qmlColorRgba(Theme.textFaint, 0.85)
                            ctx.fillText(series[i].etiqueta || "", xs[i], height - 2)
                        }
                    }

                    // Único MouseArea sobre el lienzo: clic y arrastre horizontal 1:1.
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        preventStealing: true
                        cursorShape: Qt.PointingHandCursor

                        function indexAtX(mx) {
                            const series = root.riverSeries
                            if (!series || series.length === 0)
                                return -1
                            if (series.length === 1)
                                return 0
                            const padX = 24
                            const plotW = Math.max(1, riverCanvas.width - 2 * padX)
                            const ratio = Math.max(0, Math.min(1, (mx - padX) / plotW))
                            return Math.round(ratio * (series.length - 1))
                        }

                        function scrubTo(mx, immediate) {
                            const idx = indexAtX(mx)
                            if (idx < 0)
                                return
                            riverCard.hoverIndex = idx
                            const pt = root.riverSeries[idx]
                            if (!pt)
                                return
                            if (root.linea.escala === "ano") {
                                if (immediate)
                                    root.selectPoint(pt.clave)
                                return
                            }
                            if (pt.clave.length === 10 && pt.clave !== root.selectedDate) {
                                root.selectedDate = pt.clave
                                root.currentAnchorDate = pt.clave
                                riverCanvas.requestPaint()
                                if (immediate) {
                                    scrubLoadTimer.stop()
                                    Historia.loadDia(pt.clave)
                                } else {
                                    scrubLoadTimer.targetDate = pt.clave
                                    scrubLoadTimer.restart()
                                }
                            }
                        }

                        onPressed: mouse => scrubTo(mouse.x, true)
                        onPositionChanged: mouse => {
                            const idx = indexAtX(mouse.x)
                            if (pressed) {
                                scrubTo(mouse.x, false)
                            } else if (idx !== riverCard.hoverIndex) {
                                riverCard.hoverIndex = idx
                                riverCanvas.requestPaint()
                            }
                        }
                        onExited: {
                            if (riverCard.hoverIndex !== -1) {
                                riverCard.hoverIndex = -1
                                riverCanvas.requestPaint()
                            }
                        }
                    }
                }

                // Calendario anual de calor (solo en escala «Año»)
                Item {
                    id: yearHeatmapBox
                    visible: root.linea.escala === "ano" && root.diasAnio.length > 0
                    x: 20
                    y: riverCanvas.y + riverCanvas.height + 8
                    width: parent.width - 40
                    height: visible ? 112 : 0

                    Text {
                        x: 0
                        y: 0
                        text: "Mapa diario del año (" + root.diasAnio.length + " días con música)"
                        color: Theme.textFaint
                        font.pixelSize: Theme.fontMini
                        font.features: ({ "tnum": 1 })
                    }

                    Canvas {
                        id: yearHeatmap
                        x: 0
                        y: 20
                        width: parent.width
                        height: 86
                        renderStrategy: Canvas.Cooperative

                        onWidthChanged: requestPaint()

                        onPaint: {
                            const ctx = getContext("2d")
                            ctx.reset()
                            ctx.clearRect(0, 0, width, height)
                            const dias = root.diasAnio
                            if (!dias || dias.length === 0)
                                return

                            const year = parseInt((root.linea.desde || "2026").slice(0, 4))
                            const byDate = {}
                            for (let i = 0; i < dias.length; ++i)
                                byDate[dias[i].fecha] = dias[i]

                            const cols = 53
                            const rows = 7
                            const gap = 3
                            const cell = Math.max(4, Math.min(10, Math.floor((width - gap * (cols - 1)) / cols), Math.floor((height - gap * (rows - 1)) / rows)))
                            const totalW = cols * cell + (cols - 1) * gap
                            const startX = Math.max(0, Math.floor((width - totalW) / 2))

                            const jan1 = new Date(year, 0, 1)
                            const firstDow = (jan1.getDay() + 6) % 7 // 0 = lunes
                            const daysInYear = ((year % 4 === 0 && year % 100 !== 0) || year % 400 === 0) ? 366 : 365

                            for (let d = 0; d < daysInYear; ++d) {
                                const dt = new Date(year, 0, 1 + d)
                                const mm = dt.getMonth() + 1
                                const dd = dt.getDate()
                                const iso = year + "-" + (mm < 10 ? "0" + mm : mm) + "-" + (dd < 10 ? "0" + dd : dd)
                                const slot = firstDow + d
                                const col = Math.floor(slot / 7)
                                const row = slot % 7
                                const x = startX + col * (cell + gap)
                                const y = row * (cell + gap)
                                const entry = byDate[iso]
                                if (entry) {
                                    const c = Qt.color(entry.color || Theme.accent)
                                    const a = 0.25 + 0.72 * Math.max(0, Math.min(1, entry.intensidad || 0))
                                    ctx.fillStyle = "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + a + ")"
                                } else {
                                    ctx.fillStyle = "rgba(" + Math.round(Theme.textFaint.r * 255) + "," + Math.round(Theme.textFaint.g * 255) + "," + Math.round(Theme.textFaint.b * 255) + ",0.10)"
                                }
                                ctx.fillRect(x, y, cell, cell)
                                if (iso === root.selectedDate) {
                                    ctx.strokeStyle = "rgba(" + Math.round(Theme.text.r * 255) + "," + Math.round(Theme.text.g * 255) + "," + Math.round(Theme.text.b * 255) + ",0.95)"
                                    ctx.lineWidth = 1.5
                                    ctx.strokeRect(x - 0.5, y - 0.5, cell + 1, cell + 1)
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: mouse => {
                                const year = parseInt((root.linea.desde || "2026").slice(0, 4))
                                const cols = 53
                                const rows = 7
                                const gap = 3
                                const cell = Math.max(4, Math.min(10, Math.floor((yearHeatmap.width - gap * (cols - 1)) / cols), Math.floor((yearHeatmap.height - gap * (rows - 1)) / rows)))
                                const totalW = cols * cell + (cols - 1) * gap
                                const startX = Math.max(0, Math.floor((yearHeatmap.width - totalW) / 2))
                                const col = Math.floor((mouse.x - startX) / (cell + gap))
                                const row = Math.floor(mouse.y / (cell + gap))
                                if (col < 0 || col >= cols || row < 0 || row >= rows)
                                    return
                                const jan1 = new Date(year, 0, 1)
                                const firstDow = (jan1.getDay() + 6) % 7
                                const dayIndex = col * 7 + row - firstDow
                                if (dayIndex < 0 || dayIndex >= 366)
                                    return
                                const dt = new Date(year, 0, 1 + dayIndex)
                                if (dt.getFullYear() !== year)
                                    return
                                const mm = dt.getMonth() + 1
                                const dd = dt.getDate()
                                const iso = year + "-" + (mm < 10 ? "0" + mm : mm) + "-" + (dd < 10 ? "0" + dd : dd)
                                root.selectPoint(iso)
                                yearHeatmap.requestPaint()
                            }
                        }
                    }
                }
            }

            // 4. Huecos explicados (si el periodo tiene 3 o más días seguidos sin datos)
            Repeater {
                model: root.huecos.slice(0, root.linea.escala === "ano" ? 1 : 2)

                Glass {
                    required property var modelData
                    width: mainCol.width
                    height: Math.max(56, gapText.implicitHeight + 24)
                    radius: Theme.radiusM
                    tint: Theme.well

                    Icon {
                        x: 18
                        anchors.verticalCenter: parent.verticalCenter
                        path: Theme.iconCalendar
                        size: 18
                        color: Theme.textMuted
                    }

                    Text {
                        id: gapText
                        x: 48
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 48 - gapBtn.width - 32
                        text: root.shortDate(modelData.desde) + " – " + root.shortDate(modelData.hasta)
                              + " (" + modelData.dias + " días) · "
                              + (modelData.motivo || "Sin escuchas registradas.")
                        color: Theme.textMuted
                        font.pixelSize: Theme.fontSmall
                        font.features: ({ "tnum": 1 })
                        wrapMode: Text.WordWrap
                    }

                    PillButton {
                        id: gapBtn
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Importar Takeout"
                        icon: Theme.iconImport
                        onClicked: root.importRequested()
                    }
                }
            }

            // 5. Cajón del día enfocado (Glass en Theme.glassStrong sin backdrop)
            Glass {
                id: dayDrawer
                width: parent.width
                height: drawerCol.implicitHeight + 36
                radius: Theme.radiusL
                tint: Theme.glassStrong

                readonly property var sesiones: root.dia.sesiones || []
                readonly property var diaTotales: root.dia.totales || ({})
                readonly property var diaHitos: root.dia.hitos || []

                Column {
                    id: drawerCol
                    x: 22
                    y: 18
                    width: parent.width - 44
                    spacing: 14

                    // Cabecera del día
                    Item {
                        width: parent.width
                        height: Math.max(Theme.hit, dayTitleCol.implicitHeight)

                        Column {
                            id: dayTitleCol
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - playDayBtn.width - 20
                            spacing: 4

                            Text {
                                width: parent.width
                                text: root.dia.titulo || (root.selectedDate !== "" ? root.selectedDate : "Selecciona un día en el río")
                                color: Theme.text
                                font.pixelSize: Theme.fontHeading
                                font.weight: Font.Bold
                                elide: Text.ElideRight
                            }

                            Text {
                                visible: (dayDrawer.diaTotales.escuchas || 0) > 0
                                text: (dayDrawer.diaTotales.horasTexto || root.formatHoras(dayDrawer.diaTotales.segundos))
                                      + "  ·  " + root.formatNumber(dayDrawer.diaTotales.escuchas) + " escuchas"
                                      + "  ·  " + root.formatNumber(dayDrawer.diaTotales.canciones) + " canciones"
                                      + "  ·  " + root.formatNumber(dayDrawer.diaTotales.artistas) + " artistas"
                                color: Theme.textMuted
                                font.pixelSize: Theme.fontSmall
                                font.features: ({ "tnum": 1 })
                            }
                        }

                        PillButton {
                            id: playDayBtn
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            primary: true
                            icon: Theme.iconPlay
                            text: "Reproducir día"
                            enabled: !!(root.dia.fecha && (dayDrawer.diaTotales.escuchas || 0) > 0)
                            onClicked: Historia.requestPeriodTracks("dia", root.dia.fecha)
                        }
                    }

                    // Canción del día (M8) + badges de hitos del día
                    Flow {
                        width: parent.width
                        spacing: 8
                        visible: !!root.dia.cancionDelDia || dayDrawer.diaHitos.length > 0

                        Rectangle {
                            visible: !!root.dia.cancionDelDia
                            width: Math.min(parent.width, sotdRow.implicitWidth + 24)
                            height: 34
                            radius: height / 2
                            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)
                            border.width: 1
                            border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45)

                            Row {
                                id: sotdRow
                                anchors.centerIn: parent
                                spacing: 7

                                Icon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    path: Theme.iconStar
                                    size: 14
                                    color: Theme.accent
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: {
                                        const c = root.dia.cancionDelDia
                                        if (!c)
                                            return ""
                                        return "Canción del día: " + c.title + " — " + c.artist
                                               + (c.escuchasEseDia > 1 ? (" (" + c.escuchasEseDia + " veces)") : "")
                                    }
                                    color: Theme.text
                                    font.pixelSize: Theme.fontSmall
                                    font.weight: Font.Medium
                                    font.features: ({ "tnum": 1 })
                                }
                            }
                        }

                        Repeater {
                            model: dayDrawer.diaHitos

                            Rectangle {
                                required property var modelData
                                width: Math.min(drawerCol.width, hitoRow.implicitWidth + 24)
                                height: 34
                                radius: height / 2
                                color: Theme.control
                                border.width: 1
                                border.color: Theme.glassBorder

                                Row {
                                    id: hitoRow
                                    anchors.centerIn: parent
                                    spacing: 6

                                    Icon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        path: root.iconFor(modelData.tipo)
                                        size: 14
                                        color: Theme.accent
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.titulo || ""
                                        color: Theme.text
                                        font.pixelSize: Theme.fontSmall
                                    }
                                }
                            }
                        }
                    }

                    // Vacío para un día sin escuchas
                    Text {
                        visible: dayDrawer.sesiones.length === 0
                        text: "Sin escuchas registradas este día."
                        color: Theme.textFaint
                        font.pixelSize: Theme.fontBody
                        topPadding: 8
                        bottomPadding: 8
                    }

                    // Lista de sesiones del día (L2)
                    Repeater {
                        model: dayDrawer.sesiones

                        Item {
                            id: sessionBlock
                            required property var modelData
                            required property int index

                            readonly property bool expanded: root.isSessionExpanded(modelData.id, index)
                            readonly property var pistas: modelData.pistas || []
                            readonly property bool exacta: modelData.precision === "exacta" && !modelData.sinHora

                            width: drawerCol.width
                            height: sessionCard.height

                            // Espina vertical de la línea de sesiones
                            Rectangle {
                                x: 7
                                y: 24
                                width: 2
                                height: parent.height + 14
                                visible: sessionBlock.index < dayDrawer.sesiones.length - 1
                                color: Theme.glassBorder
                            }

                            // Nodo de precisión: círculo sólido (exacta) o anillo (estimada / sin hora)
                            Rectangle {
                                x: 2
                                y: 20
                                width: 12
                                height: 12
                                radius: width / 2
                                color: sessionBlock.exacta ? Theme.accent : "transparent"
                                border.width: 2
                                border.color: sessionBlock.exacta ? Theme.accent : Theme.textMuted
                            }

                            Glass {
                                id: sessionCard
                                x: 26
                                width: parent.width - 26
                                height: sessionHeader.height + (sessionBlock.expanded ? tracksCol.implicitHeight + 12 : 0) + 8
                                radius: Theme.radiusM
                                tint: Theme.glass

                                // Cabecera de la sesión (desplegable)
                                Item {
                                    id: sessionHeader
                                    x: 14
                                    y: 4
                                    width: parent.width - 28
                                    height: 48

                                    TapHandler {
                                        gesturePolicy: TapHandler.ReleaseWithinBounds
                                        onTapped: root.toggleSession(sessionBlock.modelData.id, sessionBlock.index)
                                    }

                                    Row {
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 10

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: sessionBlock.modelData.sinHora
                                                  ? (sessionBlock.modelData.precision === "mes" ? "Sin hora (mes)"
                                                     : sessionBlock.modelData.precision === "semana" ? "Sin hora (semana)"
                                                     : "Sin hora del día")
                                                  : (sessionBlock.modelData.horaInicio + " — " + sessionBlock.modelData.horaFin)
                                            color: Theme.text
                                            font.pixelSize: Theme.fontBase
                                            font.weight: Font.DemiBold
                                            font.features: ({ "tnum": 1 })
                                        }

                                        Rectangle {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: devRow.implicitWidth + 16
                                            height: 24
                                            radius: height / 2
                                            color: Theme.control

                                            Row {
                                                id: devRow
                                                anchors.centerIn: parent
                                                spacing: 5

                                                Icon {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    path: root.iconFor(sessionBlock.modelData.icono)
                                                    size: 13
                                                    color: Theme.textMuted
                                                }

                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: sessionBlock.modelData.dispositivoEtiqueta || "Dispositivo"
                                                    color: Theme.textMuted
                                                    font.pixelSize: Theme.fontMini
                                                }
                                            }
                                        }

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            visible: sessionBlock.modelData.contextoEtiqueta && sessionBlock.modelData.contextoEtiqueta !== "Desconocido"
                                            text: sessionBlock.modelData.contextoEtiqueta
                                            color: Theme.textFaint
                                            font.pixelSize: Theme.fontSmall
                                        }

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            visible: !sessionBlock.exacta
                                            text: "· estimada"
                                            color: Theme.textFaint
                                            font.pixelSize: Theme.fontMini
                                        }
                                    }

                                    Row {
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 8

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: sessionBlock.modelData.escuchas + " pistas · " + root.formatHoras(sessionBlock.modelData.segundos)
                                            color: Theme.textMuted
                                            font.pixelSize: Theme.fontSmall
                                            font.features: ({ "tnum": 1 })
                                        }

                                        IconButton {
                                            anchors.verticalCenter: parent.verticalCenter
                                            icon: Theme.iconPlay
                                            filled: true
                                            iconSize: 16
                                            label: "Reproducir sesión"
                                            onClicked: Historia.requestPeriodTracks("sesion", sessionBlock.modelData.id)
                                        }

                                        Icon {
                                            anchors.verticalCenter: parent.verticalCenter
                                            path: Theme.iconDown
                                            size: 16
                                            color: Theme.textMuted
                                            rotation: sessionBlock.expanded ? 180 : 0

                                            Behavior on rotation {
                                                enabled: !Theme.reducedMotion
                                                NumberAnimation {
                                                    duration: Theme.animFast
                                                    easing.type: Easing.BezierSpline
                                                    easing.bezierCurve: Theme.easeOutCurve
                                                }
                                            }
                                        }
                                    }
                                }

                                // Pistas desplegadas de la sesión
                                Column {
                                    id: tracksCol
                                    visible: sessionBlock.expanded
                                    x: 14
                                    y: sessionHeader.y + sessionHeader.height + 4
                                    width: parent.width - 28
                                    spacing: 4

                                    Rectangle {
                                        width: parent.width
                                        height: 1
                                        color: Theme.glassBorder
                                    }

                                    Repeater {
                                        model: sessionBlock.expanded ? sessionBlock.pistas : []

                                        Item {
                                            id: pistaRow
                                            required property var modelData
                                            readonly property color tileTint: root.fallbackColor(modelData.artist + modelData.title, "")

                                            width: tracksCol.width
                                            height: 48

                                            // Miniatura o placa cromática
                                            Item {
                                                x: 4
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: 34
                                                height: 34

                                                Rectangle {
                                                    anchors.fill: parent
                                                    radius: Theme.coverRadius(width)
                                                    gradient: Gradient {
                                                        GradientStop { position: 0.0; color: Qt.lighter(pistaRow.tileTint, 1.2) }
                                                        GradientStop { position: 1.0; color: Qt.darker(pistaRow.tileTint, 1.65) }
                                                    }

                                                    Text {
                                                        visible: pistaRow.modelData.thumb === ""
                                                        anchors.centerIn: parent
                                                        text: root.monogram(pistaRow.modelData.artist || pistaRow.modelData.title)
                                                        color: Theme.text
                                                        font.pixelSize: Theme.fontMini
                                                        font.weight: Font.Bold
                                                    }
                                                }

                                                Cover {
                                                    anchors.fill: parent
                                                    visible: pistaRow.modelData.thumb !== ""
                                                    thumb: pistaRow.modelData.thumb
                                                    pixels: 120
                                                    radius: Theme.coverRadius(width)
                                                    placeholder: false
                                                }
                                            }

                                            // Título y artista
                                            Column {
                                                x: 48
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: Math.max(120, parent.width - 48 - metaRow.implicitWidth - 20)
                                                spacing: 1

                                                Text {
                                                    width: parent.width
                                                    text: pistaRow.modelData.title || ""
                                                    color: pistaRow.modelData.saltada ? Theme.textMuted : Theme.text
                                                    font.pixelSize: Theme.fontBase
                                                    font.weight: Font.Medium
                                                    elide: Text.ElideRight
                                                }

                                                Text {
                                                    width: parent.width
                                                    text: pistaRow.modelData.artist
                                                          + (pistaRow.modelData.album ? (" · " + pistaRow.modelData.album) : "")
                                                    color: Theme.textFaint
                                                    font.pixelSize: Theme.fontMini
                                                    elide: Text.ElideRight
                                                }
                                            }

                                            // Métricas: barra de % escuchado, saltada, hora, duración y acciones
                                            Row {
                                                id: metaRow
                                                anchors.right: parent.right
                                                anchors.verticalCenter: parent.verticalCenter
                                                spacing: 10

                                                Rectangle {
                                                    visible: !!pistaRow.modelData.saltada
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: skipLbl.implicitWidth + 12
                                                    height: 20
                                                    radius: height / 2
                                                    color: Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.16)
                                                    border.width: 1
                                                    border.color: Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.45)

                                                    Text {
                                                        id: skipLbl
                                                        anchors.centerIn: parent
                                                        text: "saltada"
                                                        color: Theme.error
                                                        font.pixelSize: Theme.fontMini
                                                    }
                                                }

                                                // Barra fina de % escuchado (solo cuando esta app midió el porcentaje)
                                                Item {
                                                    visible: pistaRow.modelData.porcentaje !== null && pistaRow.modelData.porcentaje !== undefined
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: 56
                                                    height: 16

                                                    Rectangle {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: parent.width
                                                        height: 4
                                                        radius: height / 2
                                                        color: Theme.well

                                                        Rectangle {
                                                            width: parent.width * Math.max(0.06, Math.min(1, Number(pistaRow.modelData.porcentaje) || 0))
                                                            height: parent.height
                                                            radius: height / 2
                                                            color: pistaRow.modelData.saltada ? Theme.error : Theme.accent
                                                        }
                                                    }
                                                }

                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: pistaRow.modelData.hora || ""
                                                    color: Theme.textFaint
                                                    font.pixelSize: Theme.fontMini
                                                    font.features: ({ "tnum": 1 })
                                                }

                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: 40
                                                    horizontalAlignment: Text.AlignRight
                                                    text: Theme.mmss(pistaRow.modelData.segundos || pistaRow.modelData.duration || 0)
                                                    color: Theme.textMuted
                                                    font.pixelSize: Theme.fontSmall
                                                    font.features: ({ "tnum": 1 })
                                                }

                                                IconButton {
                                                    visible: !!(pistaRow.modelData.videoId && pistaRow.modelData.videoId !== "")
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    icon: Theme.iconArtist
                                                    iconSize: 15
                                                    label: "Ver artista de " + pistaRow.modelData.title
                                                    onClicked: root.openRelatedRequested({
                                                        kind: "song",
                                                        videoId: pistaRow.modelData.videoId,
                                                        title: pistaRow.modelData.title,
                                                        artist: pistaRow.modelData.artist,
                                                        subtitle: pistaRow.modelData.artist,
                                                        thumb: pistaRow.modelData.thumb
                                                    }, "artist")
                                                }

                                                IconButton {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    icon: Theme.iconTrash
                                                    iconSize: 15
                                                    label: "Quitar escucha de " + pistaRow.modelData.title
                                                    onClicked: Historia.removeListen(pistaRow.modelData.id, false)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
