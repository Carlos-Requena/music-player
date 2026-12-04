import QtQuick
import QtQuick.Window
import app.musicplayer

// Línea temporal de Historia musical — «Río Cromático» (Alternativa B «Orgánica y Fluida» con
// flujo continuo configurable mediante `rioFlujo`).
// Un `Canvas` oculto de 128×3 px (~1,5 KB) empaqueta la serie Catmull-Rom actual y anterior para
// el sombreador GPU `shaders/rio.frag.qsb` (morfismo real de forma y color, crestas elásticas,
// profundidad sedosa, rayado móvil y adaptación a las 4 skins + modo Plano). Si `rioFlujo` es
// «no», con `Theme.reducedMotion` o fuera de Historia, el reloj se detiene a 0 % CPU en reposo.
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
            return Theme.harmonizeRiverColor(explicitColor, 0.65)
        let hash = 0
        const str = text || "historia"
        for (let i = 0; i < str.length; ++i)
            hash = ((hash << 5) - hash + str.charCodeAt(i)) | 0
        const hue = (Math.abs(hash) % 360) / 360
        return Theme.harmonizeRiverColor(Qt.hsla(hue, 0.52, 0.48, 1), 0.6)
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
    readonly property bool isGrafito: Theme.isGrafito

    // Mapa rápido de fechas con hito para el overlay y los destellos al cruzar hitos.
    readonly property var hitosSet: {
        const map = ({})
        for (let i = 0; i < hitos.length; ++i)
            map[hitos[i].fecha] = true
        return map
    }

    // Serie continua para el río: conserva los días vacíos dentro del periodo en mes/semana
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

        for (let i = 0; i < picos.length; ++i) {
            const p = byClave[picos[i].clave]
            if (p)
                pushCard(p, "flame", "Pico")
        }
        for (let i = 0; i < hitos.length; ++i) {
            const p = byClave[hitos[i].fecha]
            if (p)
                pushCard(p, hitos[i].tipo || "star", "Hito")
        }
        const sorted = pts.slice().sort((a, b) => (b.segundos || 0) - (a.segundos || 0))
        for (let i = 0; i < sorted.length && chosen.length < 4; ++i) {
            const p = sorted[i]
            pushCard(p, p.pico ? "flame" : (hitosByFecha[p.clave] ? "star" : (p.movil ? "phone" : "clock")),
                     p.pico ? "Pico" : (hitosByFecha[p.clave] ? "Hito" : (p.movil ? "Móvil" : "Destacado")))
        }
        return chosen
    }

    // ── Muestreo Catmull-Rom para la textura GPU de 128×3 px ────────────────────────────────
    readonly property int sampleCount: 128
    property var prevSamples: null
    property var curSamples: null
    property real morph: 1.0

    function catmullRom(p0, p1, p2, p3, t) {
        const t2 = t * t
        const t3 = t2 * t
        return 0.5 * ((2 * p1)
            + (-p0 + p2) * t
            + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2
            + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
    }

    function buildSamples(series) {
        const count = sampleCount
        const out = []
        if (!series || series.length === 0) {
            const fallback = Theme.harmonizeRiverColor(Theme.accent, 0.3)
            const rr = Math.round(fallback.r * 255)
            const gg = Math.round(fallback.g * 255)
            const bb = Math.round(fallback.b * 255)
            for (let i = 0; i < count; ++i)
                out.push({ amp: 0, movil: 0, r: rr, g: gg, b: bb })
            return out
        }
        const n = series.length
        const cols = []
        const amps = []
        const movs = []
        for (let i = 0; i < n; ++i) {
            const p = series[i]
            const inten = (p.segundos || 0) > 0 ? Math.max(0, Math.min(1, Number(p.intensidad) || 0)) : 0
            amps.push(inten)
            movs.push(p.movil ? 1 : 0)
            const rawHex = p.color && p.color !== "" ? p.color : Theme.accent
            const hc = Theme.harmonizeRiverColor(rawHex, inten)
            cols.push([hc.r * 255, hc.g * 255, hc.b * 255])
        }
        // Rellena los colores de días vacíos con el día activo más cercano para que el gradiente
        // longitudinal no caiga a un color extraño en los huecos.
        for (let i = 0; i < n; ++i) {
            if (amps[i] > 0)
                continue
            let best = -1
            let bestDist = 1e9
            for (let j = 0; j < n; ++j) {
                if (amps[j] > 0 && Math.abs(j - i) < bestDist) {
                    bestDist = Math.abs(j - i)
                    best = j
                }
            }
            if (best >= 0)
                cols[i] = cols[best]
        }

        for (let s = 0; s < count; ++s) {
            const u = s / (count - 1)
            if (n === 1) {
                out.push({
                    amp: amps[0],
                    movil: movs[0],
                    r: Math.round(cols[0][0]),
                    g: Math.round(cols[0][1]),
                    b: Math.round(cols[0][2])
                })
                continue
            }
            const pos = u * (n - 1)
            const i1 = Math.min(n - 2, Math.floor(pos))
            const t = pos - i1
            const i0 = Math.max(0, i1 - 1)
            const i2 = Math.min(n - 1, i1 + 1)
            const i3 = Math.min(n - 1, i1 + 2)

            const a = Math.max(0, Math.min(1, catmullRom(amps[i0], amps[i1], amps[i2], amps[i3], t)))
            // Máscara móvil limpia por celda más cercana con transición suave corta.
            const nearest = Math.round(pos)
            const mv = movs[Math.max(0, Math.min(n - 1, nearest))]
            const r = Math.max(0, Math.min(255, Math.round(cols[i1][0] + (cols[i2][0] - cols[i1][0]) * t)))
            const g = Math.max(0, Math.min(255, Math.round(cols[i1][1] + (cols[i2][1] - cols[i1][1]) * t)))
            const b = Math.max(0, Math.min(255, Math.round(cols[i1][2] + (cols[i2][2] - cols[i1][2]) * t)))
            out.push({ amp: a, movil: mv, r: r, g: g, b: b })
        }
        return out
    }

    function updateRiverTexture(animateMorph) {
        const next = buildSamples(riverSeries)
        if (animateMorph && curSamples !== null && !Theme.reducedMotion) {
            prevSamples = curSamples
            curSamples = next
            dataPaintTimer.restart()
            morphAnim.restart()
            settleRemaining = 0.78
        } else {
            prevSamples = next
            curSamples = next
            morphAnim.stop()
            morph = 1.0
            dataPaintTimer.restart()
            if (animateMorph && !Theme.reducedMotion)
                settleRemaining = 0.65
        }
    }

    // Repintado aplazado con `markDirty`, como en `TintProbe.qml` (TRAMPAS).
    Timer {
        id: dataPaintTimer
        interval: 0
        onTriggered: {
            if (!dataCanvas.available)
                return
            dataCanvas.markDirty(Qt.rect(0, 0, dataCanvas.width, dataCanvas.height))
            dataCanvas.requestPaint()
        }
    }

    NumberAnimation {
        id: morphAnim
        target: root
        property: "morph"
        from: 0
        to: 1
        duration: Theme.animMove
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Theme.easeOutCurve
    }

    // ── Flujo continuo configurable (`Theme.rioContinuousFlow`) con 0 % CPU en reposo ────────
    readonly property bool windowShown: Window.visibility !== Window.Hidden && Window.visibility !== Window.Minimized
    readonly property bool riverVisible: visible && windowShown && riverSeries.length > 0
    property real flowPhase: 0
    property real settleRemaining: 0
    readonly property bool flowClockRunning: riverVisible && !Theme.reducedMotion
        && (Theme.rioContinuousFlow || riverMouse.pressed || settleRemaining > 0)
    property real flowActive: flowClockRunning ? 1.0 : 0.0

    Behavior on flowActive {
        enabled: !Theme.reducedMotion
        NumberAnimation { duration: Theme.animMove; easing.type: Easing.OutCubic }
    }

    // ~18 Hz (55 ms): fluidez sedosa con impacto mínimo de CPU; totalmente parado en reposo si
    // `rioFlujo === "no"`, con `Theme.reducedMotion` o fuera de Historia.
    Timer {
        id: flowTimer
        interval: 55
        repeat: true
        running: root.flowClockRunning
        onTriggered: {
            const dt = 0.055
            const speed = riverMouse.pressed ? 2.2
                        : Theme.rioContinuousFlow ? 0.95
                        : 1.25 * Math.min(1, root.settleRemaining / 0.75)
            root.flowPhase += dt * speed
            if (root.settleRemaining > 0)
                root.settleRemaining = Math.max(0, root.settleRemaining - dt)
        }
    }

    // ── Destello expansivo puntual al cruzar picos o hitos ──────────────────────────────────
    property real pulseU: 0.5
    property real pulseAge: 0
    property bool pulseRunning: false
    property int lastPulseIndex: -1

    function triggerPeakPulse(u) {
        if (Theme.reducedMotion)
            return
        pulseU = Math.max(0, Math.min(1, u))
        pulseAnim.restart()
    }

    NumberAnimation {
        id: pulseAnim
        target: root
        property: "pulseAge"
        from: 0
        to: 1
        duration: 340
        easing.type: Easing.OutCubic
        onStarted: root.pulseRunning = true
        onStopped: {
            root.pulseRunning = false
            root.pulseAge = 0
        }
    }

    function selectPoint(clave) {
        if (!clave || clave === "")
            return
        if (linea.escala === "ano" && clave.length === 7) {
            root.currentAnchorDate = clave + "-01"
            root.escalaChangeRequested("mes")
            Historia.loadLinea("mes", clave + "-01", "")
            return
        }
        if (clave.length === 10) {
            selectedDate = clave
            currentAnchorDate = clave
            Historia.loadDia(clave)
            // Si el punto elegido es pico o hito, dispara un destello puntual.
            const idx = selectedIndex
            if (idx >= 0 && riverSeries.length > 0) {
                const pt = riverSeries[idx]
                if (pt.pico || hitosSet[pt.clave]) {
                    const u = riverSeries.length > 1 ? idx / (riverSeries.length - 1) : 0.5
                    triggerPeakPulse(u)
                }
            }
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

    readonly property int selectedIndex: {
        const series = riverSeries
        if (!series || series.length === 0)
            return -1
        for (let i = 0; i < series.length; ++i)
            if (series[i].clave === selectedDate)
                return i
        return series.length - 1
    }

    readonly property real selectedU: {
        const n = riverSeries.length
        if (n <= 1 || selectedIndex < 0)
            return 0.5
        return selectedIndex / (n - 1)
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
            let chosen = pts[pts.length - 1].clave
            if (selectedDate !== "" && pts.some(p => p.clave === selectedDate))
                chosen = selectedDate
            selectedDate = chosen
            currentAnchorDate = chosen
            Historia.loadDia(chosen)
        }
        if (riverSeries.length > 0)
            updateRiverTexture(true)
        yearHeatmap.requestPaint()
    }

    onRiverSeriesChanged: updateRiverTexture(true)
    onLineaChanged: syncFromLinea()
    Component.onCompleted: syncFromLinea()

    property string lastDiaFecha: ""
    onDiaChanged: {
        expandedSessions = ({})
        const f = dia && dia.fecha ? dia.fecha : ""
        if (f !== "" && f !== lastDiaFecha) {
            lastDiaFecha = f
            if (!Theme.reducedMotion)
                drawerEnterAnim.restart()
        }
    }

    // Re-armonizar la textura al cambiar skin o preferencias visuales.
    Connections {
        target: AppSettings
        function onSkinDataChanged() {
            root.updateRiverTexture(false)
            yearHeatmap.requestPaint()
        }
        function onRevisionChanged() {
            root.updateRiverTexture(false)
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

    // ── Tinte cromático del día activo (sonda única compartida + fallback armonizado) ────────
    readonly property color rawDayTint: {
        const pt = riverCard.inspectedPoint
        if (pt && pt.thumb && pt.thumb !== "" && dayProbe.thumb === pt.thumb && dayProbe.tint !== Theme.neutralTint)
            return Theme.harmonizeRiverColor(dayProbe.tint, 0.72)
        if (pt && pt.color && pt.color !== "")
            return Theme.harmonizeRiverColor(pt.color, pt.intensidad || 0.65)
        return Theme.accent
    }
    property color dayTint: rawDayTint
    Behavior on dayTint {
        enabled: !Theme.reducedMotion
        ColorAnimation { duration: Theme.animColor; easing.type: Easing.OutCubic }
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
                        label: Theme.t("Periodo anterior")
                        solid: true
                        enabled: !!(root.linea.anterior && root.linea.anterior !== "")
                        opacity: enabled ? 1 : 0.35
                        onClicked: if (root.linea.anterior) Historia.loadLinea(root.escala, root.linea.anterior, "")
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.linea.titulo || Theme.t("Cargando historia…")
                        color: Theme.text
                        font.pixelSize: Theme.fontHeading
                        font.weight: Font.Bold
                    }

                    IconButton {
                        icon: Theme.iconForward
                        label: Theme.t("Periodo siguiente")
                        solid: true
                        enabled: !!(root.linea.siguiente && root.linea.siguiente !== "")
                        opacity: enabled ? 1 : 0.35
                        onClicked: if (root.linea.siguiente) Historia.loadLinea(root.escala, root.linea.siguiente, "")
                    }

                    PillButton {
                        visible: !!(root.linea.siguiente && root.linea.siguiente !== "")
                        anchors.verticalCenter: parent.verticalCenter
                        text: Theme.t("Hoy")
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
                        transform: Translate {
                            y: !Theme.reducedMotion && peakHover.hovered && !peakTap.pressed ? -2 : 0
                            Behavior on y {
                                enabled: !Theme.reducedMotion
                                NumberAnimation {
                                    duration: Theme.animFast
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: Theme.easeOutCurve
                                }
                            }
                        }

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
                            border.color: peakCard.selected ? peakCard.cardTint : Theme.glassBorder

                            Behavior on border.color { ColorAnimation { duration: Theme.animFast } }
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

            // 3. Tarjeta del Río Cromático (sombreador GPU `shaders/rio.frag.qsb`)
            Glass {
                id: riverCard
                width: parent.width
                height: riverHeader.height + riverPlot.height + (yearHeatmapBox.visible ? yearHeatmapBox.height + 12 : 0) + 28
                radius: Theme.radiusL
                tint: Theme.glass
                clip: true

                property int hoverIndex: -1
                property real pointerU: root.selectedU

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

                // Resplandor superior atmosférico teñido por el día activo (omitido en Plano).
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    height: 82
                    radius: riverCard.radius
                    visible: !Theme.ambientFlat
                    gradient: Gradient {
                        GradientStop {
                            position: 0.0
                            color: Qt.rgba(root.dayTint.r, root.dayTint.g, root.dayTint.b,
                                           Theme.isGrafito ? 0.08 : Theme.isNeon ? 0.24 : 0.16)
                        }
                        GradientStop { position: 1.0; color: "transparent" }
                    }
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
                            text: Theme.t("Río cromático")
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: riverCard.inspectedPoint !== null
                            text: {
                                const p = riverCard.inspectedPoint
                                if (!p)
                                    return ""
                                if ((p.segundos || 0) <= 0)
                                    return root.shortDate(p.clave) + " · " + Theme.t("sin escuchas")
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
                                text: Theme.t("Esta app")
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
                                text: Theme.t("Rayado = móvil")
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
                                text: Theme.t("Pico")
                                color: Theme.textFaint
                                font.pixelSize: Theme.fontMini
                            }
                        }
                    }
                }

                // ── Zona interactiva del Río Cromático (128×3 px Canvas → ShaderEffect GPU) ─
                Item {
                    id: riverPlot
                    x: 16
                    y: riverHeader.y + riverHeader.height + 8
                    width: parent.width - 32
                    height: 186

                    readonly property real padX: 24
                    readonly property real axisH: 24
                    readonly property real plotW: Math.max(10, width - 2 * padX)
                    readonly property real plotH: Math.max(50, height - axisH - 12)
                    readonly property real cy: 8 + plotH / 2
                    readonly property real maxAmp: plotH * 0.42

                    // Seguimiento dual: suave (~85 ms) en hover, 1:1 instantáneo al arrastrar.
                    readonly property bool interacting: riverMouse.containsMouse || riverMouse.pressed
                    readonly property real targetHoverU: interacting ? riverCard.pointerU : root.selectedU
                    property real hoverU: targetHoverU
                    property real hoverStrength: interacting && !Theme.reducedMotion ? 1.0 : 0.0

                    Behavior on hoverU {
                        enabled: !riverMouse.pressed && !Theme.reducedMotion
                        NumberAnimation { duration: 85; easing.type: Easing.OutCubic }
                    }
                    Behavior on hoverStrength {
                        enabled: !Theme.reducedMotion
                        NumberAnimation {
                            duration: Theme.animFast
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Theme.easeOutCurve
                        }
                    }

                    // Canvas diminuto de 128×3 px (~1,5 KB): solo se repinta al cambiar periodo,
                    // escala o skin; nunca al mover el puntero.
                    Canvas {
                        id: dataCanvas
                        width: root.sampleCount
                        height: 3
                        canvasSize: Qt.size(root.sampleCount, 3)
                        renderStrategy: Canvas.Cooperative
                        onAvailableChanged: if (available) dataPaintTimer.restart()

                        onPaint: {
                            const ctx = getContext("2d")
                            const cur = root.curSamples
                            const prev = root.prevSamples || cur
                            if (!cur || cur.length === 0)
                                return
                            ctx.clearRect(0, 0, width, height)
                            for (let i = 0; i < width; ++i) {
                                const c = cur[i]
                                const p = prev[i] || c
                                // Fila 0: R = ampActual, G = ampAnterior, B = movil (A siempre 1).
                                const aCur = Math.max(0, Math.min(255, Math.round(c.amp * 255)))
                                const aPrev = Math.max(0, Math.min(255, Math.round(p.amp * 255)))
                                const mv = Math.max(0, Math.min(255, Math.round(c.movil * 255)))
                                ctx.fillStyle = "rgb(" + aCur + "," + aPrev + "," + mv + ")"
                                ctx.fillRect(i, 0, 1, 1)
                                // Fila 1: color actual armonizado (A siempre 1).
                                ctx.fillStyle = "rgb(" + c.r + "," + c.g + "," + c.b + ")"
                                ctx.fillRect(i, 1, 1, 1)
                                // Fila 2: color anterior armonizado (morfismo de color).
                                ctx.fillStyle = "rgb(" + p.r + "," + p.g + "," + p.b + ")"
                                ctx.fillRect(i, 2, 1, 1)
                            }
                        }
                    }

                    ShaderEffectSource {
                        id: dataTexSource
                        width: root.sampleCount
                        height: 3
                        visible: false
                        sourceItem: dataCanvas
                        hideSource: true
                        live: true
                        smooth: true
                        textureSize: Qt.size(root.sampleCount, 3)
                        wrapMode: ShaderEffectSource.ClampToEdge
                    }

                    // Quad GPU único que pinta todo el río fluido.
                    ShaderEffect {
                        id: riverShader
                        anchors.fill: parent

                        property real viewW: width
                        property real viewH: height
                        property real padX: riverPlot.padX
                        property real plotH: riverPlot.plotH
                        property real cy: riverPlot.cy
                        property real morph: root.morph
                        property real hoverU: riverPlot.hoverU
                        property real hoverStrength: riverPlot.hoverStrength
                        property real dragging: riverMouse.pressed ? 1.0 : 0.0
                        property real flowPhase: root.flowPhase
                        property real flowActive: root.flowActive
                        property real pulseU: root.pulseU
                        property real pulseAge: root.pulseAge
                        property real pulseActive: root.pulseRunning ? 1.0 : 0.0
                        property real flatMode: Theme.ambientFlat ? 1.0 : 0.0
                        property real isGrafito: Theme.isGrafito ? 1.0 : 0.0
                        property real isNeon: Theme.isNeon ? 1.0 : 0.0
                        property real isMedianoche: Theme.isMedianoche ? 1.0 : 0.0
                        property real glowGain: Theme.isGrafito ? 0.0 : Theme.isNeon ? 1.45 : Theme.isMedianoche ? 1.1 : 1.0
                        property real rimAlpha: Theme.isNeon ? 0.72 : 0.34
                        property real hasData: root.riverSeries.length > 0 ? 1.0 : 0.0
                        property real singlePoint: root.riverSeries.length === 1 ? 1.0 : 0.0
                        property color accentColor: Theme.accent
                        property color dayTint: root.dayTint
                        property color textColor: Theme.text
                        property color faintColor: Theme.textFaint
                        property var dataTex: dataTexSource

                        fragmentShader: "qrc:/qt/qml/app/musicplayer/shaders/rio.frag.qsb"
                    }

                    // Nodos discretos de picos e hitos (solo los pocos puntos destacados).
                    readonly property var markerPoints: {
                        const series = root.riverSeries
                        const out = []
                        const n = series.length
                        for (let i = 0; i < n; ++i) {
                            const p = series[i]
                            if (p.pico || root.hitosSet[p.clave]) {
                                out.push({
                                    u: n > 1 ? i / (n - 1) : 0.5,
                                    intensidad: Number(p.intensidad) || 0,
                                    pico: !!p.pico,
                                    color: p.color || ""
                                })
                            }
                        }
                        return out
                    }

                    Repeater {
                        model: riverPlot.markerPoints

                        Item {
                            required property var modelData
                            readonly property real dist: Math.abs(modelData.u - riverPlot.hoverU)
                            readonly property real near: riverPlot.hoverStrength > 0.02
                                ? Math.exp(-(dist * dist) / 0.0044) * riverPlot.hoverStrength : 0
                            readonly property real ampBase: modelData.intensidad > 0
                                ? (6 + riverPlot.maxAmp * Math.pow(modelData.intensidad, 0.72)) : 2
                            readonly property real lift: Theme.reducedMotion ? 1 : (1 + near * (riverMouse.pressed ? 0.34 : 0.24))
                            readonly property real dotR: (modelData.pico ? 3.8 : 3.0) + near * 2.0

                            x: riverPlot.padX + modelData.u * riverPlot.plotW
                            y: riverPlot.cy - Math.min(riverPlot.plotH * 0.48, ampBase * lift) - 7

                            Rectangle {
                                visible: !Theme.ambientFlat && !Theme.isGrafito && (modelData.pico || near > 0.2)
                                anchors.centerIn: parent
                                width: (dotR + 4.5) * 2
                                height: width
                                radius: width / 2
                                color: modelData.pico ? Theme.accent : root.dayTint
                                opacity: 0.24 + near * 0.24
                            }

                            Rectangle {
                                anchors.centerIn: parent
                                width: dotR * 2
                                height: width
                                radius: width / 2
                                color: modelData.pico ? Theme.accent : Theme.text
                            }
                        }
                    }

                    // Guía vertical deslizante + orbe cromático teñido por `dayTint`.
                    Item {
                        visible: root.riverSeries.length > 0
                        readonly property real cxLine: riverPlot.padX + Math.max(0, Math.min(1, riverPlot.hoverU)) * riverPlot.plotW

                        Rectangle {
                            x: parent.cxLine - width / 2
                            y: 6
                            width: riverMouse.pressed ? 2 : 1.5
                            height: riverPlot.plotH + 4
                            color: Theme.text
                            opacity: riverMouse.pressed ? 0.88 : (riverPlot.interacting ? 0.68 : 0.56)
                        }

                        Rectangle {
                            visible: !Theme.ambientFlat
                            x: parent.cxLine - width / 2
                            y: riverPlot.cy - height / 2
                            width: riverMouse.pressed ? 28 : 22
                            height: width
                            radius: width / 2
                            color: root.dayTint
                            opacity: 0.36
                        }

                        Rectangle {
                            x: parent.cxLine - width / 2
                            y: riverPlot.cy - height / 2
                            width: riverMouse.pressed ? 11 : 9
                            height: width
                            radius: width / 2
                            color: Theme.text
                            border.width: 1.5
                            border.color: root.dayTint
                        }
                    }

                    // Etiquetas del eje inferior (espaciadas limpiamente, sin Canvas).
                    readonly property var axisLabels: {
                        const series = root.riverSeries
                        const n = series.length
                        if (n === 0)
                            return []
                        const activeIdx = riverCard.hoverIndex >= 0 ? riverCard.hoverIndex : root.selectedIndex
                        const maxLabels = Math.max(4, Math.floor(plotW / 64))
                        const stride = Math.max(1, Math.ceil(n / maxLabels))
                        const activeX = n > 1 && activeIdx >= 0 ? (padX + (activeIdx / (n - 1)) * plotW) : (width / 2)
                        const out = []
                        for (let i = 0; i < n; ++i) {
                            const isEdge = i === 0 || i === n - 1
                            const isSel = i === activeIdx
                            if (!isEdge && !isSel && i % stride !== 0)
                                continue
                            const px = n > 1 ? (padX + (i / (n - 1)) * plotW) : (width / 2)
                            if (isEdge && !isSel && activeIdx >= 0 && Math.abs(px - activeX) < 36)
                                continue
                            out.push({ x: px, text: series[i].etiqueta || "", active: isSel })
                        }
                        return out
                    }

                    Repeater {
                        model: riverPlot.axisLabels

                        Text {
                            required property var modelData
                            x: modelData.x - implicitWidth / 2
                            y: riverPlot.height - implicitHeight - 2
                            text: modelData.text
                            color: modelData.active ? Theme.text : Theme.textFaint
                            font.pixelSize: Theme.fontMini
                            font.weight: modelData.active ? Font.DemiBold : Font.Normal
                            font.features: ({ "tnum": 1 })
                        }
                    }

                    // Único MouseArea sobre el río: hover suavizado + arrastre 1:1.
                    MouseArea {
                        id: riverMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        preventStealing: true
                        cursorShape: Qt.PointingHandCursor

                        function uAtX(mx) {
                            return Math.max(0, Math.min(1, (mx - riverPlot.padX) / riverPlot.plotW))
                        }

                        function indexForU(u) {
                            const series = root.riverSeries
                            if (!series || series.length === 0)
                                return -1
                            if (series.length === 1)
                                return 0
                            return Math.round(u * (series.length - 1))
                        }

                        function maybePulse(idx, u) {
                            const series = root.riverSeries
                            if (idx < 0 || idx >= series.length)
                                return
                            const pt = series[idx]
                            if ((pt.pico || root.hitosSet[pt.clave]) && root.lastPulseIndex !== idx) {
                                root.lastPulseIndex = idx
                                root.triggerPeakPulse(u)
                            }
                        }

                        function scrubTo(mx, immediate) {
                            const u = uAtX(mx)
                            const idx = indexForU(u)
                            if (idx < 0)
                                return
                            riverCard.pointerU = u
                            riverCard.hoverIndex = idx
                            maybePulse(idx, u)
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
                                if (immediate) {
                                    scrubLoadTimer.stop()
                                    Historia.loadDia(pt.clave)
                                } else {
                                    scrubLoadTimer.targetDate = pt.clave
                                    scrubLoadTimer.restart()
                                }
                            }
                        }

                        onPressed: mouse => {
                            const u = uAtX(mouse.x)
                            riverCard.pointerU = u
                            riverPlot.hoverU = u
                            scrubTo(mouse.x, true)
                        }
                        onPositionChanged: mouse => {
                            const u = uAtX(mouse.x)
                            const idx = indexForU(u)
                            riverCard.pointerU = u
                            if (pressed) {
                                scrubTo(mouse.x, false)
                            } else if (idx !== riverCard.hoverIndex) {
                                riverCard.hoverIndex = idx
                                maybePulse(idx, u)
                            }
                        }
                        onReleased: {
                            if (!Theme.reducedMotion)
                                root.settleRemaining = Math.max(root.settleRemaining, 0.30)
                        }
                        onExited: {
                            if (pressed)
                                return
                            riverCard.hoverIndex = -1
                            root.lastPulseIndex = -1
                        }
                    }
                }

                // Calendario anual de calor (solo en escala «Año»)
                Item {
                    id: yearHeatmapBox
                    visible: root.linea.escala === "ano" && root.diasAnio.length > 0
                    x: 20
                    y: riverPlot.y + riverPlot.height + 8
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
                            const firstDow = (jan1.getDay() + 6) % 7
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
                                    const c = Theme.harmonizeRiverColor(entry.color || Theme.accent, entry.intensidad || 0.5)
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

            // 5. Cajón del día enfocado (teñido por `dayTint` y con despliegue fluido de sesiones)
            Glass {
                id: dayDrawer
                width: parent.width
                height: drawerCol.implicitHeight + 36
                radius: Theme.radiusL
                tint: Theme.glassStrong
                clip: true

                readonly property var sesiones: root.dia.sesiones || []
                readonly property var diaTotales: root.dia.totales || ({})
                readonly property var diaHitos: root.dia.hitos || []

                // Banda de acento superior teñida suavemente con el color del día activo.
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    height: 3
                    visible: !Theme.ambientFlat
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: Qt.rgba(root.dayTint.r, root.dayTint.g, root.dayTint.b, 0.92) }
                        GradientStop { position: 0.65; color: Qt.rgba(root.dayTint.r, root.dayTint.g, root.dayTint.b, 0.25) }
                        GradientStop { position: 1.0; color: "transparent" }
                    }
                }
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    height: 3
                    visible: Theme.ambientFlat
                    color: root.dayTint
                }

                ParallelAnimation {
                    id: drawerEnterAnim
                    NumberAnimation {
                        target: sessionsContent
                        property: "opacity"
                        from: 0.52
                        to: 1
                        duration: Theme.animFast
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.easeOutCurve
                    }
                    NumberAnimation {
                        target: sessionsShift
                        property: "y"
                        from: 6
                        to: 0
                        duration: Theme.animFast
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.easeOutCurve
                    }
                }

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
                                text: root.dia.titulo || (root.selectedDate !== "" ? root.selectedDate : Theme.t("Selecciona un día en el río"))
                                color: Theme.text
                                font.pixelSize: Theme.fontHeading
                                font.weight: Font.Bold
                                elide: Text.ElideRight
                            }

                            Text {
                                visible: (dayDrawer.diaTotales.escuchas || 0) > 0
                                text: (dayDrawer.diaTotales.horasTexto || root.formatHoras(dayDrawer.diaTotales.segundos))
                                      + "  ·  " + Theme.tf("{0} escuchas", root.formatNumber(dayDrawer.diaTotales.escuchas))
                                      + "  ·  " + Theme.tf("{0} canciones", root.formatNumber(dayDrawer.diaTotales.canciones))
                                      + "  ·  " + Theme.tf("{0} artistas", root.formatNumber(dayDrawer.diaTotales.artistas))
                                color: Theme.textMuted
                                font.pixelSize: Theme.fontSmall
                                font.features: ({ "tnum": 1 })
                            }
                        }

                        // Sonda `TintProbe` única para la carátula del día activo, oculta tras el
                        // botón opaco «Reproducir día» (permanece dentro de la zona visible).
                        TintProbe {
                            id: dayProbe
                            anchors.centerIn: playDayBtn
                            z: -1
                            thumb: riverCard.inspectedPoint ? (riverCard.inspectedPoint.thumb || "") : ""
                        }

                        PillButton {
                            id: playDayBtn
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            primary: true
                            icon: Theme.iconPlay
                            text: Theme.t("Reproducir día")
                            enabled: !!(root.dia.fecha && (dayDrawer.diaTotales.escuchas || 0) > 0)
                            onClicked: Historia.requestPeriodTracks("dia", root.dia.fecha)
                        }
                    }

                    // Contenedor animado de canción del día, hitos y sesiones
                    Column {
                        id: sessionsContent
                        width: parent.width
                        spacing: 14
                        transform: Translate { id: sessionsShift; y: 0 }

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
                                color: Qt.rgba(root.dayTint.r, root.dayTint.g, root.dayTint.b, 0.16)
                                border.width: 1
                                border.color: Qt.rgba(root.dayTint.r, root.dayTint.g, root.dayTint.b, 0.48)

                                Row {
                                    id: sotdRow
                                    anchors.centerIn: parent
                                    spacing: 7

                                    Icon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        path: Theme.iconStar
                                        size: 14
                                        color: root.dayTint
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
                            text: Theme.t("Sin escuchas registradas este día.")
                            color: Theme.textFaint
                            font.pixelSize: Theme.fontBody
                            topPadding: 8
                            bottomPadding: 8
                        }

                        // Lista de sesiones del día (L2) con despliegue fluido
                        Repeater {
                            model: dayDrawer.sesiones

                            Item {
                                id: sessionBlock
                                required property var modelData
                                required property int index

                                readonly property bool expanded: root.isSessionExpanded(modelData.id, index)
                                readonly property var pistas: modelData.pistas || []
                                readonly property bool exacta: modelData.precision === "exacta" && !modelData.sinHora
                                property real expandProgress: expanded ? 1 : 0

                                Behavior on expandProgress {
                                    enabled: !Theme.reducedMotion
                                    NumberAnimation {
                                        duration: Theme.animNormal
                                        easing.type: Easing.BezierSpline
                                        easing.bezierCurve: Theme.easeOutCurve
                                    }
                                }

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
                                    color: sessionBlock.exacta ? root.dayTint : "transparent"
                                    border.width: 2
                                    border.color: sessionBlock.exacta ? root.dayTint : Theme.textMuted
                                }

                                Glass {
                                    id: sessionCard
                                    x: 26
                                    width: parent.width - 26
                                    height: sessionHeader.height + tracksWrap.height + 8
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

                                    // Pistas desplegadas de la sesión con recorte y opacidad fluidos
                                    Item {
                                        id: tracksWrap
                                        x: 14
                                        y: sessionHeader.y + sessionHeader.height + 4
                                        width: parent.width - 28
                                        height: sessionBlock.expandProgress > 0.001
                                            ? Math.round((tracksCol.implicitHeight + 12) * sessionBlock.expandProgress)
                                            : 0
                                        opacity: sessionBlock.expandProgress
                                        visible: sessionBlock.expandProgress > 0.001
                                        clip: true

                                        Column {
                                            id: tracksCol
                                            width: parent.width
                                            spacing: 4

                                            Rectangle {
                                                width: parent.width
                                                height: 1
                                                color: Theme.glassBorder
                                            }

                                            Repeater {
                                                model: sessionBlock.expandProgress > 0.001 ? sessionBlock.pistas : []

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
                                                                    color: pistaRow.modelData.saltada ? Theme.error : root.dayTint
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
    }
}
