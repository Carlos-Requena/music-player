import QtQuick
import app.musicplayer

// Patrones de escucha (Estratos del año, reloj circadiano 24 h, mapa de calor 7×24, rachas,
// fidelidad, saltos, diversidad, idiomas y dispositivos) e Hitos y Memoria («Tal día como hoy»,
// canción de hoy, hace un mes, muro de hitos y cápsula del tiempo).
Item {
    id: root

    // Alto que tapa la cápsula por abajo.
    property real bottomInset: 0

    property string mode: "patrones"
    property int highlightedArtist: -1
    property int selectedMemoryIdx: 0

    signal dayRequested(string fechaIso)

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
        default: return Theme.iconStar
        }
    }

    function fallbackColor(text, explicitColor) {
        if (explicitColor && explicitColor !== "")
            return explicitColor
        let hash = 0
        const str = text || "patron"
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

    function shortMonthLabel(ym) {
        if (!ym || ym.length < 7)
            return ym || ""
        const meses = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"]
        const m = parseInt(ym.slice(5, 7)) - 1
        return meses[m] || ym.slice(5, 7)
    }

    function shortDate(iso) {
        if (!iso || iso.length < 10)
            return iso || ""
        const meses = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"]
        const m = parseInt(iso.slice(5, 7)) - 1
        const d = parseInt(iso.slice(8, 10))
        return d + " " + (meses[m] || "") + " " + iso.slice(0, 4)
    }

    readonly property var patrones: parseObj(Historia.patronesJson)
    readonly property var hitosData: parseObj(Historia.hitosJson)
    readonly property bool isGrafito: Theme.ambient <= 0.35 && Theme.radius <= 8

    function repaintCharts() {
        if (mode === "patrones") {
            strataCanvas.requestPaint()
            clockCanvas.requestPaint()
            heatCanvas.requestPaint()
        }
    }

    onPatronesChanged: {
        highlightedArtist = -1
        repaintCharts()
    }

    onHighlightedArtistChanged: strataCanvas.requestPaint()

    onHitosDataChanged: selectedMemoryIdx = 0

    Connections {
        target: AppSettings
        function onSkinDataChanged() { root.repaintCharts() }
        function onRevisionChanged() { root.repaintCharts() }
    }

    // ── MODO PATRONES ───────────────────────────────────────────────────────────────────────
    Flickable {
        id: patronesFlick
        bottomMargin: root.bottomInset
        anchors.fill: parent
        visible: root.mode === "patrones"
        contentWidth: width
        contentHeight: patCol.implicitHeight + 32
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        WheelScroll { view: patronesFlick }

        readonly property var estratos: root.patrones.estratos || ({})
        readonly property var rachas: root.patrones.rachas || ({})
        readonly property var fidelidad: root.patrones.fidelidad || ({})
        readonly property var saltos: root.patrones.saltos || ({})
        readonly property var diversidad: root.patrones.diversidad || ({})
        readonly property var idiomas: root.patrones.idiomas || []
        readonly property var dispositivos: root.patrones.dispositivos || []
        readonly property var reloj: root.patrones.reloj || []
        readonly property var relojNorm: root.patrones.relojNorm || []

        readonly property int peakHour: {
            let best = 0
            let bestVal = -1
            for (let h = 0; h < reloj.length; ++h) {
                if ((reloj[h] || 0) > bestVal) {
                    bestVal = reloj[h] || 0
                    best = h
                }
            }
            return best
        }

        Column {
            id: patCol
            x: Theme.margin
            width: patronesFlick.width - 2 * Theme.margin
            spacing: 16

            // 1. Estratos del año (T-D) a ancho completo
            Glass {
                id: strataCard
                width: parent.width
                height: strataHeader.height + strataCanvas.height + strataLegend.implicitHeight + 48
                radius: Theme.radiusL
                tint: Theme.glass

                readonly property var months: patronesFlick.estratos.meses || []
                readonly property var artists: patronesFlick.estratos.artistas || []

                Item {
                    id: strataHeader
                    x: 22
                    y: 16
                    width: parent.width - 44
                    height: 24

                    SectionLabel {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Estratos de artistas en el tiempo"
                    }

                    Text {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !!(root.patrones.totales && root.patrones.totales.escuchas > 0)
                        text: root.patrones.totales
                              ? (root.patrones.totales.horasTexto + "  ·  " + root.formatNumber(root.patrones.totales.escuchas) + " escuchas")
                              : ""
                        color: Theme.textMuted
                        font.pixelSize: Theme.fontSmall
                        font.features: ({ "tnum": 1 })
                    }
                }

                // Canvas estático de corrientes apiladas simétricas (streamgraph)
                Canvas {
                    id: strataCanvas
                    x: 18
                    y: strataHeader.y + strataHeader.height + 10
                    width: parent.width - 36
                    height: 176
                    renderStrategy: Canvas.Cooperative

                    onWidthChanged: requestPaint()

                    function bandColor(hex, alpha) {
                        const c = Qt.color(hex || Theme.accent)
                        if (root.isGrafito) {
                            const lum = 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
                            return "rgba(" + Math.round((c.r * 0.35 + lum * 0.65) * 255) + ","
                                   + Math.round((c.g * 0.35 + lum * 0.65) * 255) + ","
                                   + Math.round((c.b * 0.35 + lum * 0.65) * 255) + "," + alpha + ")"
                        }
                        return "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + alpha + ")"
                    }

                    onPaint: {
                        const ctx = getContext("2d")
                        ctx.reset()
                        ctx.clearRect(0, 0, width, height)

                        const months = strataCard.months
                        const artists = strataCard.artists
                        const padX = 20
                        const axisH = 22
                        const plotW = Math.max(10, width - 2 * padX)
                        const plotH = Math.max(40, height - axisH - 12)
                        const cy = 6 + plotH / 2

                        if (!months || months.length === 0 || !artists || artists.length === 0)
                            return

                        const mCount = months.length
                        const aCount = artists.length
                        const stepX = mCount > 1 ? plotW / (mCount - 1) : 0

                        // Suma por mes para centrar verticalmente cada columna
                        const totals = []
                        let maxTotal = 1
                        for (let m = 0; m < mCount; ++m) {
                            let s = 0
                            for (let a = 0; a < aCount; ++a)
                                s += (artists[a].valores && artists[a].valores[m]) ? artists[a].valores[m] : 0
                            totals.push(s)
                            if (s > maxTotal)
                                maxTotal = s
                        }

                        const scaleY = (plotH * 0.86) / maxTotal
                        const xs = []
                        for (let m = 0; m < mCount; ++m)
                            xs.push(mCount > 1 ? (padX + m * stepX) : width / 2)

                        // Acumulado inferior por mes
                        const base = []
                        for (let m = 0; m < mCount; ++m)
                            base.push(cy - (totals[m] * scaleY) / 2)

                        for (let a = 0; a < aCount; ++a) {
                            const vals = artists[a].valores || []
                            const topY = []
                            const botY = []
                            for (let m = 0; m < mCount; ++m) {
                                const h = (vals[m] || 0) * scaleY
                                topY.push(base[m])
                                botY.push(base[m] + h)
                                base[m] += h
                            }

                            const dimmed = root.highlightedArtist >= 0 && root.highlightedArtist !== a
                            const alpha = dimmed ? 0.16 : (root.highlightedArtist === a ? 0.92 : 0.78)

                            ctx.beginPath()
                            if (mCount === 1) {
                                ctx.rect(xs[0] - 40, topY[0], 80, Math.max(2, botY[0] - topY[0]))
                            } else {
                                ctx.moveTo(xs[0], topY[0])
                                for (let m = 0; m < mCount - 1; ++m) {
                                    const mx = (xs[m] + xs[m + 1]) * 0.5
                                    ctx.bezierCurveTo(mx, topY[m], mx, topY[m + 1], xs[m + 1], topY[m + 1])
                                }
                                ctx.lineTo(xs[mCount - 1], botY[mCount - 1])
                                for (let m = mCount - 1; m > 0; --m) {
                                    const mx = (xs[m] + xs[m - 1]) * 0.5
                                    ctx.bezierCurveTo(mx, botY[m], mx, botY[m - 1], xs[m - 1], botY[m - 1])
                                }
                                ctx.closePath()
                            }
                            ctx.fillStyle = bandColor(artists[a].color, alpha)
                            ctx.fill()
                            ctx.strokeStyle = "rgba(" + Math.round(Theme.ground.r * 255) + "," + Math.round(Theme.ground.g * 255) + "," + Math.round(Theme.ground.b * 255) + ",0.35)"
                            ctx.lineWidth = 1
                            ctx.stroke()
                        }

                        // Etiquetas de meses en el eje inferior
                        ctx.font = Theme.fontMini + "px sans-serif"
                        ctx.textAlign = "center"
                        ctx.textBaseline = "bottom"
                        ctx.fillStyle = "rgba(" + Math.round(Theme.textFaint.r * 255) + "," + Math.round(Theme.textFaint.g * 255) + "," + Math.round(Theme.textFaint.b * 255) + ",0.88)"
                        const stride = Math.max(1, Math.ceil(mCount / 12))
                        for (let m = 0; m < mCount; ++m) {
                            if (m === 0 || m === mCount - 1 || m % stride === 0)
                                ctx.fillText(root.shortMonthLabel(months[m]), xs[m], height - 1)
                        }
                    }
                }

                // Leyenda interactiva de los 6 artistas
                Flow {
                    id: strataLegend
                    x: 22
                    y: strataCanvas.y + strataCanvas.height + 10
                    width: parent.width - 44
                    spacing: 8

                    Repeater {
                        model: strataCard.artists

                        Item {
                            id: legChip
                            required property var modelData
                            required property int index
                            readonly property bool chosen: root.highlightedArtist === index

                            width: chipRow.implicitWidth + 20
                            height: 28

                            Rectangle {
                                anchors.fill: parent
                                radius: height / 2
                                color: legChip.chosen ? Theme.controlActive : (chipHover.hovered ? Theme.control : Theme.well)
                                border.width: 1
                                border.color: legChip.chosen ? Theme.text : Theme.glassBorder
                            }

                            Row {
                                id: chipRow
                                anchors.centerIn: parent
                                spacing: 7

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 9
                                    height: 9
                                    radius: width / 2
                                    color: legChip.modelData.color || Theme.accent
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: legChip.modelData.artist || ""
                                    color: root.highlightedArtist < 0 || legChip.chosen ? Theme.text : Theme.textFaint
                                    font.pixelSize: Theme.fontMini
                                    font.weight: legChip.chosen ? Font.DemiBold : Font.Normal
                                }
                            }

                            HoverHandler {
                                id: chipHover
                                cursorShape: Qt.PointingHandCursor
                            }

                            TapHandler {
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: root.highlightedArtist = root.highlightedArtist === legChip.index ? -1 : legChip.index
                            }
                        }
                    }
                }
            }

            // 2. Fila Bento 1: Reloj circadiano 24 h (A1) + Mapa de calor 7×24 (A2)
            Row {
                width: parent.width
                spacing: 16

                // Reloj circadiano 24 h (A1)
                Glass {
                    width: (patCol.width - 16) * 0.42
                    height: 312
                    radius: Theme.radiusL
                    tint: Theme.glass

                    SectionLabel {
                        x: 20
                        y: 16
                        text: "Reloj circadiano 24 h"
                    }

                    Text {
                        anchors.right: parent.right
                        anchors.rightMargin: 20
                        y: 16
                        text: "Hora local"
                        color: Theme.textFaint
                        font.pixelSize: Theme.fontMini
                    }

                    Canvas {
                        id: clockCanvas
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 44
                        width: Math.min(parent.width - 28, 248)
                        height: 248
                        renderStrategy: Canvas.Cooperative

                        onWidthChanged: requestPaint()

                        onPaint: {
                            const ctx = getContext("2d")
                            ctx.reset()
                            ctx.clearRect(0, 0, width, height)

                            const cx = width / 2
                            const cy = height / 2
                            const innerR = Math.min(width, height) * 0.22
                            const maxBar = Math.min(width, height) * 0.16
                            const labelR = innerR + maxBar + 16
                            const norm = patronesFlick.relojNorm || []

                            // Anillo base sutil
                            ctx.beginPath()
                            ctx.arc(cx, cy, innerR, 0, Math.PI * 2)
                            ctx.strokeStyle = "rgba(" + Math.round(Theme.glassBorder.r * 255) + "," + Math.round(Theme.glassBorder.g * 255) + "," + Math.round(Theme.glassBorder.b * 255) + ",0.9)"
                            ctx.lineWidth = 1
                            ctx.stroke()

                            ctx.beginPath()
                            ctx.arc(cx, cy, innerR + maxBar, 0, Math.PI * 2)
                            ctx.strokeStyle = "rgba(" + Math.round(Theme.textFaint.r * 255) + "," + Math.round(Theme.textFaint.g * 255) + "," + Math.round(Theme.textFaint.b * 255) + ",0.12)"
                            ctx.stroke()

                            for (let h = 0; h < 24; ++h) {
                                const angle = (h / 24) * Math.PI * 2 - Math.PI / 2
                                const v = Math.max(0, Math.min(1, Number(norm[h]) || 0))
                                const len = 4 + v * maxBar
                                const isPeak = h === patronesFlick.peakHour && v > 0
                                const cos = Math.cos(angle)
                                const sin = Math.sin(angle)

                                ctx.beginPath()
                                ctx.moveTo(cx + cos * (innerR + 3), cy + sin * (innerR + 3))
                                ctx.lineTo(cx + cos * (innerR + 3 + len), cy + sin * (innerR + 3 + len))
                                ctx.lineWidth = isPeak ? 6 : 4.5
                                ctx.lineCap = "round"
                                if (isPeak) {
                                    ctx.strokeStyle = "rgba(" + Math.round(Theme.accent.r * 255) + "," + Math.round(Theme.accent.g * 255) + "," + Math.round(Theme.accent.b * 255) + ",1.0)"
                                } else {
                                    const a = 0.20 + 0.72 * v
                                    ctx.strokeStyle = "rgba(" + Math.round(Theme.accent.r * 255) + "," + Math.round(Theme.accent.g * 255) + "," + Math.round(Theme.accent.b * 255) + "," + a + ")"
                                }
                                ctx.stroke()
                            }

                            // Etiquetas cardinales 00, 06, 12, 18
                            ctx.font = Theme.fontMini + "px sans-serif"
                            ctx.textAlign = "center"
                            ctx.textBaseline = "middle"
                            ctx.fillStyle = "rgba(" + Math.round(Theme.textFaint.r * 255) + "," + Math.round(Theme.textFaint.g * 255) + "," + Math.round(Theme.textFaint.b * 255) + ",0.9)"
                            const marks = [[0, "00"], [6, "06"], [12, "12"], [18, "18"]]
                            for (let i = 0; i < marks.length; ++i) {
                                const ang = (marks[i][0] / 24) * Math.PI * 2 - Math.PI / 2
                                ctx.fillText(marks[i][1], cx + Math.cos(ang) * labelR, cy + Math.sin(ang) * labelR)
                            }
                        }

                        // Hora pico centrada en tnum
                        Column {
                            anchors.centerIn: parent
                            spacing: 2

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "PICO"
                                color: Theme.textFaint
                                font.pixelSize: Theme.fontMini
                                font.letterSpacing: Theme.labelSpacing
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: (patronesFlick.peakHour < 10 ? "0" : "") + patronesFlick.peakHour + ":00"
                                color: Theme.text
                                font.pixelSize: Theme.fontHeading
                                font.weight: Font.Bold
                                font.features: ({ "tnum": 1 })
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: root.formatHoras(patronesFlick.reloj[patronesFlick.peakHour] || 0)
                                color: Theme.accent
                                font.pixelSize: Theme.fontMini
                                font.features: ({ "tnum": 1 })
                            }
                        }
                    }
                }

                // Mapa de calor 7×24 (A2)
                Glass {
                    width: (patCol.width - 16) * 0.58
                    height: 312
                    radius: Theme.radiusL
                    tint: Theme.glass

                    SectionLabel {
                        x: 20
                        y: 16
                        text: "Mapa de calor · Día × Hora"
                    }

                    Text {
                        anchors.right: parent.right
                        anchors.rightMargin: 20
                        y: 16
                        text: "Lunes a domingo · 0–23 h"
                        color: Theme.textFaint
                        font.pixelSize: Theme.fontMini
                        font.features: ({ "tnum": 1 })
                    }

                    Canvas {
                        id: heatCanvas
                        x: 20
                        y: 52
                        width: parent.width - 40
                        height: 238
                        renderStrategy: Canvas.Cooperative

                        onWidthChanged: requestPaint()

                        onPaint: {
                            const ctx = getContext("2d")
                            ctx.reset()
                            ctx.clearRect(0, 0, width, height)

                            const grid = root.patrones.calor || []
                            const maxV = Math.max(1, Number(root.patrones.calorMax) || 1)
                            const leftPad = 28
                            const topPad = 22
                            const gap = 4
                            const cols = 24
                            const rows = 7
                            const cellW = Math.max(6, (width - leftPad - gap * (cols - 1)) / cols)
                            const cellH = Math.max(10, Math.min(26, (height - topPad - gap * (rows - 1)) / rows))
                            const days = ["L", "M", "X", "J", "V", "S", "D"]

                            ctx.font = Theme.fontMini + "px sans-serif"
                            ctx.textAlign = "center"
                            ctx.textBaseline = "middle"
                            ctx.fillStyle = "rgba(" + Math.round(Theme.textFaint.r * 255) + "," + Math.round(Theme.textFaint.g * 255) + "," + Math.round(Theme.textFaint.b * 255) + ",0.85)"

                            for (let h = 0; h < 24; h += 3) {
                                const cx = leftPad + h * (cellW + gap) + cellW / 2
                                ctx.fillText(h < 10 ? ("0" + h) : ("" + h), cx, 10)
                            }

                            for (let r = 0; r < rows; ++r) {
                                const y = topPad + r * (cellH + gap)
                                ctx.textAlign = "right"
                                ctx.fillStyle = "rgba(" + Math.round(Theme.textMuted.r * 255) + "," + Math.round(Theme.textMuted.g * 255) + "," + Math.round(Theme.textMuted.b * 255) + ",0.85)"
                                ctx.fillText(days[r], leftPad - 8, y + cellH / 2)

                                const rowArr = grid[r] || []
                                for (let c = 0; c < cols; ++c) {
                                    const x = leftPad + c * (cellW + gap)
                                    const val = Number(rowArr[c]) || 0
                                    const ratio = Math.min(1, val / maxV)
                                    ctx.fillStyle = "rgba(" + Math.round(Theme.well.r * 255) + "," + Math.round(Theme.well.g * 255) + "," + Math.round(Theme.well.b * 255) + ",0.65)"
                                    ctx.fillRect(x, y, cellW, cellH)
                                    if (ratio > 0) {
                                        const a = 0.14 + 0.84 * Math.pow(ratio, 0.75)
                                        ctx.fillStyle = "rgba(" + Math.round(Theme.accent.r * 255) + "," + Math.round(Theme.accent.g * 255) + "," + Math.round(Theme.accent.b * 255) + "," + a + ")"
                                        ctx.fillRect(x, y, cellW, cellH)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // 3. Fila Bento 2: Rachas y fidelidad (A4, A5) + Saltos por contexto (A6)
            Row {
                width: parent.width
                spacing: 16

                // Rachas y fidelidad
                Glass {
                    width: (patCol.width - 16) / 2
                    height: Math.max(250, streakCol.implicitHeight + 36, skipCol.implicitHeight + 36)
                    radius: Theme.radiusL
                    tint: Theme.glass

                    Column {
                        id: streakCol
                        x: 20
                        y: 18
                        width: parent.width - 40
                        spacing: 14

                        Row {
                            spacing: 8
                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                path: Theme.iconFlame
                                size: 15
                                color: Theme.accent
                            }
                            SectionLabel {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Rachas y fidelidad"
                            }
                        }

                        Row {
                            width: parent.width
                            spacing: 12

                            Rectangle {
                                width: (parent.width - 24) / 3
                                height: 74
                                radius: Theme.radiusM
                                color: Theme.well

                                Column {
                                    x: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 2
                                    Text {
                                        text: "ACTUAL"
                                        color: Theme.textFaint
                                        font.pixelSize: Theme.fontMini
                                        font.letterSpacing: Theme.labelSpacing
                                    }
                                    Text {
                                        text: (patronesFlick.rachas.actual || 0) + " días"
                                        color: Theme.accent
                                        font.pixelSize: Theme.fontHeading
                                        font.weight: Font.Bold
                                        font.features: ({ "tnum": 1 })
                                    }
                                }
                            }

                            Rectangle {
                                width: (parent.width - 24) / 3
                                height: 74
                                radius: Theme.radiusM
                                color: Theme.well

                                Column {
                                    x: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 2
                                    Text {
                                        text: "RÉCORD"
                                        color: Theme.textFaint
                                        font.pixelSize: Theme.fontMini
                                        font.letterSpacing: Theme.labelSpacing
                                    }
                                    Text {
                                        text: (patronesFlick.rachas.maxima || 0) + " días"
                                        color: Theme.text
                                        font.pixelSize: Theme.fontHeading
                                        font.weight: Font.Bold
                                        font.features: ({ "tnum": 1 })
                                    }
                                }
                            }

                            Rectangle {
                                width: (parent.width - 24) / 3
                                height: 74
                                radius: Theme.radiusM
                                color: Theme.well

                                Column {
                                    x: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - 24
                                    spacing: 2
                                    Text {
                                        text: "CONCENTRACIÓN TOP 10"
                                        color: Theme.textFaint
                                        font.pixelSize: Theme.fontMini
                                        elide: Text.ElideRight
                                        width: parent.width
                                    }
                                    Text {
                                        text: Math.round((patronesFlick.fidelidad.top10Porcentaje || 0) * 100) + " %"
                                        color: Theme.text
                                        font.pixelSize: Theme.fontHeading
                                        font.weight: Font.Bold
                                        font.features: ({ "tnum": 1 })
                                    }
                                }
                            }
                        }

                        Text {
                            visible: !!(patronesFlick.rachas.artista && patronesFlick.rachas.artista.artist)
                            width: parent.width
                            text: patronesFlick.rachas.artista
                                  ? ("Racha de artista: " + patronesFlick.rachas.artista.artist + " durante " + patronesFlick.rachas.artista.dias + " días seguidos.")
                                  : ""
                            color: Theme.textMuted
                            font.pixelSize: Theme.fontSmall
                            font.features: ({ "tnum": 1 })
                            wrapMode: Text.WordWrap
                        }

                        Column {
                            width: parent.width
                            spacing: 6
                            visible: (patronesFlick.fidelidad.artistas || []).length > 0

                            Text {
                                text: "Artistas más constantes"
                                color: Theme.textFaint
                                font.pixelSize: Theme.fontMini
                            }

                            Repeater {
                                model: (patronesFlick.fidelidad.artistas || []).slice(0, 4)

                                Item {
                                    required property var modelData
                                    width: streakCol.width
                                    height: 22

                                    Text {
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.artist || ""
                                        color: Theme.text
                                        font.pixelSize: Theme.fontSmall
                                    }

                                    Text {
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.meses + (modelData.meses === 1 ? " mes seguido" : " meses seguidos")
                                        color: Theme.textMuted
                                        font.pixelSize: Theme.fontSmall
                                        font.features: ({ "tnum": 1 })
                                    }
                                }
                            }
                        }
                    }
                }

                // Saltos por contexto (A6)
                Glass {
                    width: (patCol.width - 16) / 2
                    height: Math.max(250, streakCol.implicitHeight + 36, skipCol.implicitHeight + 36)
                    radius: Theme.radiusL
                    tint: Theme.glass

                    Column {
                        id: skipCol
                        x: 20
                        y: 18
                        width: parent.width - 40
                        spacing: 12

                        Item {
                            width: parent.width
                            height: 22

                            SectionLabel {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Saltos por contexto"
                            }

                            Text {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Global: " + Math.round((patronesFlick.saltos.total || 0) * 100) + " % (" + root.formatNumber(patronesFlick.saltos.escuchasMedidas) + " medidas)"
                                color: Theme.textMuted
                                font.pixelSize: Theme.fontMini
                                font.features: ({ "tnum": 1 })
                            }
                        }

                        Repeater {
                            model: (patronesFlick.saltos.porContexto || []).slice(0, 5)

                            Item {
                                required property var modelData
                                width: skipCol.width
                                height: 26

                                Text {
                                    x: 0
                                    width: 118
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.etiqueta || modelData.contexto
                                    color: Theme.text
                                    font.pixelSize: Theme.fontSmall
                                    elide: Text.ElideRight
                                }

                                Rectangle {
                                    x: 126
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - 126 - 92
                                    height: 6
                                    radius: height / 2
                                    color: Theme.well

                                    Rectangle {
                                        width: parent.width * Math.min(1, Number(modelData.porcentaje) || 0)
                                        height: parent.height
                                        radius: height / 2
                                        color: (modelData.porcentaje || 0) > 0.2 ? Theme.error : Theme.accent
                                    }
                                }

                                Text {
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: Math.round((modelData.porcentaje || 0) * 100) + " % (" + modelData.saltadas + ")"
                                    color: Theme.textMuted
                                    font.pixelSize: Theme.fontMini
                                    font.features: ({ "tnum": 1 })
                                }
                            }
                        }

                        Rectangle {
                            visible: !!(patronesFlick.saltos.masSaltada && patronesFlick.saltos.masSaltada.title)
                            width: parent.width
                            height: 44
                            radius: Theme.radiusS
                            color: Theme.well

                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                spacing: 8

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Más saltada:"
                                    color: Theme.textFaint
                                    font.pixelSize: Theme.fontMini
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - 140
                                    text: patronesFlick.saltos.masSaltada
                                          ? (patronesFlick.saltos.masSaltada.title + " — " + patronesFlick.saltos.masSaltada.artist)
                                          : ""
                                    color: Theme.text
                                    font.pixelSize: Theme.fontSmall
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: patronesFlick.saltos.masSaltada ? (patronesFlick.saltos.masSaltada.saltos + "×") : ""
                                    color: Theme.error
                                    font.pixelSize: Theme.fontSmall
                                    font.weight: Font.DemiBold
                                    font.features: ({ "tnum": 1 })
                                }
                            }
                        }
                    }
                }
            }

            // 4. Fila Bento 3: Diversidad e Idiomas (A7, A14) + Dispositivos (A13)
            Row {
                width: parent.width
                spacing: 16

                // Diversidad + Idiomas / escrituras
                Glass {
                    width: (patCol.width - 16) * 0.56
                    height: Math.max(220, divCol.implicitHeight + 36, devCol.implicitHeight + 36)
                    radius: Theme.radiusL
                    tint: Theme.glass

                    Column {
                        id: divCol
                        x: 20
                        y: 18
                        width: parent.width - 40
                        spacing: 12

                        Item {
                            width: parent.width
                            height: 26

                            SectionLabel {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Diversidad e idiomas"
                            }

                            Rectangle {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                width: profLbl.implicitWidth + 18
                                height: 24
                                radius: height / 2
                                color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.18)
                                border.width: 1
                                border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.5)

                                Text {
                                    id: profLbl
                                    anchors.centerIn: parent
                                    text: patronesFlick.diversidad.perfil || "Equilibrado"
                                    color: Theme.accent
                                    font.pixelSize: Theme.fontMini
                                    font.weight: Font.DemiBold
                                }
                            }
                        }

                        // Barra de entropía y nuevas vs conocidas
                        Row {
                            width: parent.width
                            spacing: 16

                            Column {
                                width: (parent.width - 16) / 2
                                spacing: 4
                                Text {
                                    text: "Entropía musical · " + Math.round((patronesFlick.diversidad.entropiaNorm || 0) * 100) + " %"
                                    color: Theme.textMuted
                                    font.pixelSize: Theme.fontMini
                                    font.features: ({ "tnum": 1 })
                                }
                                Rectangle {
                                    width: parent.width
                                    height: 6
                                    radius: height / 2
                                    color: Theme.well
                                    Rectangle {
                                        width: parent.width * Math.min(1, patronesFlick.diversidad.entropiaNorm || 0)
                                        height: parent.height
                                        radius: height / 2
                                        color: Theme.accent
                                    }
                                }
                            }

                            Column {
                                width: (parent.width - 16) / 2
                                spacing: 4
                                Text {
                                    text: "Nuevas " + Math.round((patronesFlick.diversidad.nuevas || 0) * 100) + " %  ·  Conocidas " + Math.round((patronesFlick.diversidad.conocidas || 0) * 100) + " %"
                                    color: Theme.textMuted
                                    font.pixelSize: Theme.fontMini
                                    font.features: ({ "tnum": 1 })
                                }
                                Rectangle {
                                    width: parent.width
                                    height: 6
                                    radius: height / 2
                                    color: Theme.controlActive
                                    Rectangle {
                                        width: parent.width * Math.min(1, patronesFlick.diversidad.nuevas || 0)
                                        height: parent.height
                                        radius: height / 2
                                        color: Theme.accent
                                    }
                                }
                            }
                        }

                        Rectangle {
                            width: parent.width
                            height: 1
                            color: Theme.glassBorder
                        }

                        Repeater {
                            model: patronesFlick.idiomas

                            Item {
                                required property var modelData
                                width: divCol.width
                                height: 22

                                Text {
                                    x: 0
                                    width: 112
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.etiqueta || modelData.escritura
                                    color: Theme.text
                                    font.pixelSize: Theme.fontSmall
                                }

                                Rectangle {
                                    x: 120
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - 120 - 82
                                    height: 6
                                    radius: height / 2
                                    color: Theme.well

                                    Rectangle {
                                        width: parent.width * Math.min(1, Number(modelData.porcentaje) || 0)
                                        height: parent.height
                                        radius: height / 2
                                        color: Theme.accent
                                    }
                                }

                                Text {
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: Math.round((modelData.porcentaje || 0) * 100) + " %"
                                    color: Theme.textMuted
                                    font.pixelSize: Theme.fontSmall
                                    font.features: ({ "tnum": 1 })
                                }
                            }
                        }
                    }
                }

                // Dispositivos (A13)
                Glass {
                    width: (patCol.width - 16) * 0.44
                    height: Math.max(220, divCol.implicitHeight + 36, devCol.implicitHeight + 36)
                    radius: Theme.radiusL
                    tint: Theme.glass

                    Column {
                        id: devCol
                        x: 20
                        y: 18
                        width: parent.width - 40
                        spacing: 12

                        SectionLabel { text: "Dispositivos" }

                        Repeater {
                            model: patronesFlick.dispositivos

                            Column {
                                required property var modelData
                                width: devCol.width
                                spacing: 5

                                Item {
                                    width: parent.width
                                    height: 22

                                    Row {
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 8

                                        Icon {
                                            anchors.verticalCenter: parent.verticalCenter
                                            path: root.iconFor(modelData.icono)
                                            size: 15
                                            color: Theme.accent
                                        }

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: modelData.etiqueta || modelData.dispositivo
                                            color: Theme.text
                                            font.pixelSize: Theme.fontBase
                                            font.weight: Font.DemiBold
                                        }
                                    }

                                    Text {
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: root.formatHoras(modelData.segundos) + " · " + Math.round((modelData.porcentaje || 0) * 100) + " %"
                                        color: Theme.textMuted
                                        font.pixelSize: Theme.fontSmall
                                        font.features: ({ "tnum": 1 })
                                    }
                                }

                                Rectangle {
                                    width: parent.width
                                    height: 6
                                    radius: height / 2
                                    color: Theme.well

                                    Rectangle {
                                        width: parent.width * Math.min(1, Number(modelData.porcentaje) || 0)
                                        height: parent.height
                                        radius: height / 2
                                        color: Theme.accent
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ── MODO HITOS Y MEMORIA ────────────────────────────────────────────────────────────────
    Flickable {
        id: hitosFlick
        bottomMargin: root.bottomInset
        anchors.fill: parent
        visible: root.mode === "hitos"
        contentWidth: width
        contentHeight: hitosCol.implicitHeight + 32
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        WheelScroll { view: hitosFlick }

        readonly property var recuerdos: root.hitosData.talDiaComoHoy || []
        readonly property var activeRecuerdo: recuerdos.length > 0
            ? recuerdos[Math.min(root.selectedMemoryIdx, recuerdos.length - 1)]
            : null
        readonly property var hitosList: root.hitosData.hitos || []
        readonly property var capsulaList: root.hitosData.capsula || []

        Column {
            id: hitosCol
            x: Theme.margin
            width: hitosFlick.width - 2 * Theme.margin
            spacing: 18

            // 1. Banner «Tal día como hoy» (M1)
            Glass {
                id: memoryBanner
                width: parent.width
                height: Math.max(152, memCol.implicitHeight + 40)
                radius: Theme.radiusL
                tint: Theme.glassStrong

                Column {
                    id: memCol
                    x: 24
                    y: 20
                    width: parent.width - 48
                    spacing: 12

                    Item {
                        width: parent.width
                        height: 36

                        Row {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8

                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                path: Theme.iconCalendar
                                size: 16
                                color: Theme.accent
                            }

                            SectionLabel {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Tal día como hoy"
                            }
                        }

                        Tabs {
                            visible: hitosFlick.recuerdos.length > 0
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            navigate: false
                            well: true
                            current: "" + root.selectedMemoryIdx
                            tabs: hitosFlick.recuerdos.map((r, i) => ({ id: "" + i, label: r.etiqueta || ("Hace " + r.haceAnos + " año(s)") }))
                            onPicked: id => root.selectedMemoryIdx = parseInt(id)
                        }
                    }

                    Text {
                        visible: !hitosFlick.activeRecuerdo
                        text: "Todavía no hay escuchas registradas en este mismo día de años anteriores. Cuando cumplas un año con tu historia, tus recuerdos aparecerán aquí."
                        color: Theme.textMuted
                        font.pixelSize: Theme.fontBody
                        wrapMode: Text.WordWrap
                        width: parent.width
                    }

                    Item {
                        id: memRow
                        visible: !!hitosFlick.activeRecuerdo
                        width: parent.width
                        height: 76

                        readonly property var mem: hitosFlick.activeRecuerdo
                        readonly property color cTint: root.fallbackColor(mem && mem.cancion ? mem.cancion.artist : "recuerdo", "")

                        // Portada o monograma de la canción del recuerdo
                        Item {
                            x: 0
                            anchors.verticalCenter: parent.verticalCenter
                            width: 68
                            height: 68

                            Rectangle {
                                anchors.fill: parent
                                radius: Theme.coverRadius(width)
                                gradient: Gradient {
                                    GradientStop { position: 0.0; color: Qt.lighter(memRow.cTint, 1.25) }
                                    GradientStop { position: 1.0; color: Qt.darker(memRow.cTint, 1.65) }
                                }
                                Text {
                                    visible: !(memRow.mem && memRow.mem.cancion && memRow.mem.cancion.thumb)
                                    anchors.centerIn: parent
                                    text: root.monogram(memRow.mem && memRow.mem.cancion ? memRow.mem.cancion.artist : "H")
                                    color: Theme.text
                                    font.pixelSize: Theme.fontHeading
                                    font.weight: Font.Bold
                                }
                            }

                            Cover {
                                anchors.fill: parent
                                visible: !!(memRow.mem && memRow.mem.cancion && memRow.mem.cancion.thumb)
                                thumb: memRow.mem && memRow.mem.cancion ? (memRow.mem.cancion.thumb || "") : ""
                                pixels: 160
                                radius: Theme.coverRadius(width)
                                placeholder: false
                            }
                        }

                        Column {
                            x: 84
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 84 - memActions.implicitWidth - 16
                            spacing: 4

                            Text {
                                width: parent.width
                                text: memRow.mem ? (memRow.mem.titulo || memRow.mem.fecha) : ""
                                color: Theme.text
                                font.pixelSize: Theme.fontHeading
                                font.weight: Font.Bold
                                elide: Text.ElideRight
                            }

                            Text {
                                width: parent.width
                                text: {
                                    const m = memRow.mem
                                    if (!m)
                                        return ""
                                    const base = root.formatHoras(m.segundos) + " · " + root.formatNumber(m.escuchas) + " escuchas"
                                    return m.cancion ? (base + "  —  " + m.cancion.title + " (" + m.cancion.artist + ")") : base
                                }
                                color: Theme.textMuted
                                font.pixelSize: Theme.fontBody
                                font.features: ({ "tnum": 1 })
                                elide: Text.ElideRight
                            }
                        }

                        Row {
                            id: memActions
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8

                            PillButton {
                                text: "Ver día"
                                icon: Theme.iconClock
                                onClicked: if (hitosFlick.activeRecuerdo) root.dayRequested(hitosFlick.activeRecuerdo.fecha)
                            }

                            PillButton {
                                primary: true
                                text: "Escuchar recuerdo"
                                icon: Theme.iconPlay
                                onClicked: if (hitosFlick.activeRecuerdo) Historia.requestPeriodTracks("recuerdo", hitosFlick.activeRecuerdo.fecha)
                            }
                        }
                    }
                }
            }

            // 2. Fila de 2 tarjetas: Canción de hoy (M8) + Hace un mes
            Row {
                width: parent.width
                spacing: 16
                visible: !!(root.hitosData.cancionDelDia || root.hitosData.haceUnMes)

                // Canción de hoy (M8)
                Glass {
                    id: todayCard
                    width: (hitosCol.width - 16) / 2
                    height: 112
                    radius: Theme.radiusM
                    tint: Theme.glass

                    readonly property var song: root.hitosData.cancionDelDia
                    readonly property color cTint: root.fallbackColor(song ? (song.artist + song.title) : "hoy", "")

                    Item {
                        x: 18
                        anchors.verticalCenter: parent.verticalCenter
                        width: 60
                        height: 60

                        Rectangle {
                            anchors.fill: parent
                            radius: Theme.coverRadius(width)
                            gradient: Gradient {
                                GradientStop { position: 0.0; color: Qt.lighter(todayCard.cTint, 1.25) }
                                GradientStop { position: 1.0; color: Qt.darker(todayCard.cTint, 1.65) }
                            }
                            Text {
                                visible: !(todayCard.song && todayCard.song.thumb)
                                anchors.centerIn: parent
                                text: root.monogram(todayCard.song ? todayCard.song.artist : "H")
                                color: Theme.text
                                font.pixelSize: Theme.fontHeading
                                font.weight: Font.Bold
                            }
                        }

                        Cover {
                            anchors.fill: parent
                            visible: !!(todayCard.song && todayCard.song.thumb)
                            thumb: todayCard.song ? (todayCard.song.thumb || "") : ""
                            pixels: 140
                            radius: Theme.coverRadius(width)
                            placeholder: false
                        }
                    }

                    Column {
                        x: 92
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 92 - 20
                        spacing: 3

                        Row {
                            spacing: 6
                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                path: Theme.iconStar
                                size: 13
                                color: Theme.accent
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "CANCIÓN DE HOY"
                                color: Theme.textFaint
                                font.pixelSize: Theme.fontMini
                                font.letterSpacing: Theme.labelSpacing
                            }
                        }

                        Text {
                            width: parent.width
                            text: todayCard.song ? todayCard.song.title : "Sin escuchas hoy"
                            color: Theme.text
                            font.pixelSize: Theme.fontHeading
                            font.weight: Font.Bold
                            elide: Text.ElideRight
                        }

                        Text {
                            width: parent.width
                            text: todayCard.song
                                  ? (todayCard.song.artist + (todayCard.song.escuchasEseDia > 1 ? (" · " + todayCard.song.escuchasEseDia + " veces hoy") : ""))
                                  : ""
                            color: Theme.textMuted
                            font.pixelSize: Theme.fontSmall
                            font.features: ({ "tnum": 1 })
                            elide: Text.ElideRight
                        }
                    }
                }

                // Hace un mes
                Glass {
                    id: monthAgoCard
                    width: (hitosCol.width - 16) / 2
                    height: 112
                    radius: Theme.radiusM
                    tint: Theme.glass

                    readonly property var hm: root.hitosData.haceUnMes

                    Column {
                        x: 20
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 40 - (hmBtn.visible ? hmBtn.width + 12 : 0)
                        spacing: 4

                        Row {
                            spacing: 6
                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                path: Theme.iconClock
                                size: 13
                                color: Theme.accent
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "HACE UN MES"
                                color: Theme.textFaint
                                font.pixelSize: Theme.fontMini
                                font.letterSpacing: Theme.labelSpacing
                            }
                        }

                        Text {
                            width: parent.width
                            text: monthAgoCard.hm ? (monthAgoCard.hm.titulo || monthAgoCard.hm.fecha) : "Sin escuchas hace un mes"
                            color: Theme.text
                            font.pixelSize: Theme.fontHeading
                            font.weight: Font.Bold
                            elide: Text.ElideRight
                        }

                        Text {
                            width: parent.width
                            visible: !!monthAgoCard.hm
                            text: monthAgoCard.hm
                                  ? (root.formatHoras(monthAgoCard.hm.segundos) + " · " + root.formatNumber(monthAgoCard.hm.escuchas) + " escuchas")
                                  : ""
                            color: Theme.textMuted
                            font.pixelSize: Theme.fontSmall
                            font.features: ({ "tnum": 1 })
                        }
                    }

                    PillButton {
                        id: hmBtn
                        visible: !!monthAgoCard.hm
                        anchors.right: parent.right
                        anchors.rightMargin: 18
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Abrir día"
                        onClicked: if (monthAgoCard.hm) root.dayRequested(monthAgoCard.hm.fecha)
                    }
                }
            }

            // S18 · Hito destacado: el principal (el primero del muro) en grande, con una franja
            // prismática a la izquierda y la figura entera del decorado (zona «historia») a la
            // derecha, dentro de la tarjeta. El texto, en el 60 % izquierdo.
            Glass {
                id: featuredHito
                readonly property var hito: hitosFlick.hitosList.length > 0 ? hitosFlick.hitosList[0] : null
                readonly property bool art: Theme.decoradoActivoEn("historia")
                width: parent.width
                height: Math.round(250 * Math.max(1, Theme.decorScale))
                radius: Theme.radiusL
                tint: Theme.glassStrong
                visible: hito !== null && (art || Theme.prismOn)

                Rectangle {
                    visible: Theme.prismOn
                    x: 0
                    y: Theme.radiusL
                    width: 3
                    height: parent.height - 2 * Theme.radiusL
                    radius: height / 2
                    gradient: Gradient {
                        GradientStop { position: 0; color: Theme.prismAt(0) }
                        GradientStop { position: 0.5; color: Theme.prismAt(0.5) }
                        GradientStop { position: 1; color: Theme.prismAt(1) }
                    }
                }

                Column {
                    x: 32
                    anchors.verticalCenter: parent.verticalCenter
                    width: (featuredHito.art ? parent.width * 0.6 : parent.width) - 48
                    spacing: 8

                    SectionLabel { text: "Hito destacado" }

                    Text {
                        width: parent.width
                        text: featuredHito.hito ? featuredHito.hito.titulo || "" : ""
                        color: Theme.text
                        font.pixelSize: Theme.fontTitle
                        font.weight: Font.Bold
                        font.letterSpacing: Theme.displaySpacing
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }

                    Text {
                        width: parent.width
                        visible: text !== ""
                        text: featuredHito.hito ? featuredHito.hito.detalle || "" : ""
                        color: Theme.textMuted
                        font.pixelSize: Theme.fontBody
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }

                    Text {
                        text: featuredHito.hito ? root.shortDate(featuredHito.hito.fecha) : ""
                        color: Theme.textFaint
                        font.pixelSize: Theme.fontSmall
                        font.features: ({ "tnum": 1 })
                    }
                }

                Decorado {
                    x: parent.width * 0.6
                    y: 12
                    width: parent.width * 0.4 - 20
                    height: parent.height - 12
                    zona: "historia"
                    align: Qt.AlignHCenter
                    base: 0.95
                    edge: 0.08
                    wanted: featuredHito.visible && root.visible && root.mode === "hitos"
                }
            }

            // 3. Muro de hitos (M4)
            Column {
                width: parent.width
                spacing: 12

                Item {
                    width: parent.width
                    height: 22

                    SectionLabel {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Muro de hitos"
                    }

                    Text {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: hitosFlick.hitosList.length + " logros registrados"
                        color: Theme.textFaint
                        font.pixelSize: Theme.fontMini
                        font.features: ({ "tnum": 1 })
                    }
                }

                Grid {
                    id: hitosGrid
                    readonly property int cols: width >= 1040 ? 3 : 2
                    readonly property real gap: 12
                    readonly property real cardW: (width - gap * (cols - 1)) / cols

                    width: parent.width
                    columns: cols
                    spacing: gap

                    Repeater {
                        model: hitosFlick.hitosList.slice(0, 24)

                        Glass {
                            id: hitoCard
                            required property var modelData
                            width: hitosGrid.cardW
                            height: 92
                            radius: Theme.radiusM
                            tint: hitoHover.hovered ? Theme.control : Theme.glass
                            scale: !Theme.reducedMotion && hitoTap.pressed ? Theme.pressScale : 1

                            Behavior on scale {
                                enabled: !Theme.reducedMotion
                                NumberAnimation {
                                    duration: Theme.animPress
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: Theme.easeOutCurve
                                }
                            }

                            Rectangle {
                                x: 16
                                anchors.verticalCenter: parent.verticalCenter
                                width: 42
                                height: 42
                                radius: height / 2
                                color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)
                                border.width: 1
                                border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45)

                                Icon {
                                    anchors.centerIn: parent
                                    path: root.iconFor(hitoCard.modelData.tipo)
                                    size: 18
                                    color: Theme.accent
                                }
                            }

                            Column {
                                x: 72
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 88
                                spacing: 3

                                Text {
                                    width: parent.width
                                    text: hitoCard.modelData.titulo || ""
                                    color: Theme.text
                                    font.pixelSize: Theme.fontBase
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }

                                Text {
                                    width: parent.width
                                    visible: text !== ""
                                    text: hitoCard.modelData.detalle || ""
                                    color: Theme.textMuted
                                    font.pixelSize: Theme.fontMini
                                    elide: Text.ElideRight
                                }

                                Text {
                                    width: parent.width
                                    text: root.shortDate(hitoCard.modelData.fecha)
                                    color: Theme.textFaint
                                    font.pixelSize: Theme.fontMini
                                    font.features: ({ "tnum": 1 })
                                }
                            }

                            HoverHandler {
                                id: hitoHover
                                cursorShape: Qt.PointingHandCursor
                            }

                            TapHandler {
                                id: hitoTap
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: if (hitoCard.modelData.fecha) root.dayRequested(hitoCard.modelData.fecha)
                            }
                        }
                    }
                }
            }

            // 4. Cápsula del tiempo (M9) — «¿La recuerdas?»
            Column {
                width: parent.width
                spacing: 12
                visible: hitosFlick.capsulaList.length > 0

                SectionLabel { text: "Cápsula del tiempo · ¿La recuerdas?" }

                Grid {
                    id: capGrid
                    readonly property int cols: width >= 1040 ? 3 : 2
                    readonly property real gap: 12
                    readonly property real cardW: (width - gap * (cols - 1)) / cols

                    width: parent.width
                    columns: cols
                    spacing: gap

                    Repeater {
                        model: hitosFlick.capsulaList.slice(0, 6)

                        Glass {
                            id: capCard
                            required property var modelData
                            readonly property color cTint: root.fallbackColor(modelData.artist + modelData.title, "")

                            width: capGrid.cardW
                            height: 92
                            radius: Theme.radiusM
                            tint: Theme.glass

                            Item {
                                x: 14
                                anchors.verticalCenter: parent.verticalCenter
                                width: 52
                                height: 52

                                Rectangle {
                                    anchors.fill: parent
                                    radius: Theme.coverRadius(width)
                                    gradient: Gradient {
                                        GradientStop { position: 0.0; color: Qt.lighter(capCard.cTint, 1.2) }
                                        GradientStop { position: 1.0; color: Qt.darker(capCard.cTint, 1.65) }
                                    }
                                    Text {
                                        visible: !capCard.modelData.thumb || capCard.modelData.thumb === ""
                                        anchors.centerIn: parent
                                        text: root.monogram(capCard.modelData.artist || capCard.modelData.title)
                                        color: Theme.text
                                        font.pixelSize: Theme.fontBase
                                        font.weight: Font.Bold
                                    }
                                }

                                Cover {
                                    anchors.fill: parent
                                    visible: !!(capCard.modelData.thumb && capCard.modelData.thumb !== "")
                                    thumb: capCard.modelData.thumb || ""
                                    pixels: 120
                                    radius: Theme.coverRadius(width)
                                    placeholder: false
                                }
                            }

                            Column {
                                x: 78
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 78 - 58
                                spacing: 2

                                Text {
                                    width: parent.width
                                    text: capCard.modelData.title || ""
                                    color: Theme.text
                                    font.pixelSize: Theme.fontBase
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }

                                Text {
                                    width: parent.width
                                    text: capCard.modelData.artist || ""
                                    color: Theme.textMuted
                                    font.pixelSize: Theme.fontSmall
                                    elide: Text.ElideRight
                                }

                                Text {
                                    width: parent.width
                                    text: capCard.modelData.texto || (capCard.modelData.escuchasEntonces + " escuchas entonces")
                                    color: Theme.textFaint
                                    font.pixelSize: Theme.fontMini
                                    font.features: ({ "tnum": 1 })
                                    elide: Text.ElideRight
                                }
                            }

                            IconButton {
                                anchors.right: parent.right
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                icon: Theme.iconPlay
                                filled: true
                                solid: true
                                iconSize: 16
                                label: "Reproducir " + capCard.modelData.title
                                onClicked: {
                                    if (capCard.modelData.videoId && capCard.modelData.videoId !== "") {
                                        Player.playItem(JSON.stringify({
                                            kind: "song",
                                            videoId: capCard.modelData.videoId,
                                            title: capCard.modelData.title,
                                            artist: capCard.modelData.artist,
                                            subtitle: capCard.modelData.artist,
                                            thumb: capCard.modelData.thumb || ""
                                        }))
                                    } else if (capCard.modelData.ultimaVez) {
                                        Historia.requestPeriodTracks("recuerdo", capCard.modelData.ultimaVez)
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
