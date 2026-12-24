import QtQuick
import QtQuick.Window
import app.musicplayer

// Línea temporal de Historia musical — «Río Cromático» (Alternativa B «Orgánica y Fluida» con
// flujo continuo configurable mediante `rioFlujo`).
// Un `Canvas` oculto de 256×3 px (~3 KB) empaqueta la serie Catmull-Rom actual y anterior para
// el sombreador GPU `shaders/rio.frag.qsb` (morfismo real de forma y color, crestas elásticas,
// profundidad sedosa, rayado móvil y adaptación a las 4 skins + modo Plano). Si `rioFlujo` es
// «no», con `Theme.reducedMotion` o fuera de Historia, el reloj se detiene a 0 % CPU en reposo.
Item {
    id: root

    // Alto que tapa la cápsula por abajo.
    property real bottomInset: 0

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

    // Sin carátula: un tono apagado que solo depende del nombre.
    function fallbackColor(text, thumb) {
        const propio = colorDeCaratula(thumb || "", Tintes.revision)
        if (propio)
            return propio
        let hash = 0
        const str = text || "historia"
        for (let i = 0; i < str.length; ++i)
            hash = ((hash << 5) - hash + str.charCodeAt(i)) | 0
        return fiel(Qt.hsla((Math.abs(hash) % 360) / 360, 0.34, 0.46, 1))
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
    // La demostración (`--demo-historia`) no trae carátulas: toma prestadas las de Álbumes.
    readonly property var prestadas: Qt.application.arguments.indexOf("--demo-historia") >= 0 ? Catalog.allItems(Catalog.albumes) : []
    readonly property var puntos: {
        const lista = linea.puntos || [], c = prestadas
        if (!c.length)
            return lista
        return lista.map((p, i) => {
            const o = (p.obras || []).map((x, k) => Object.assign({}, x, { thumb: c[(i * 7 + k * 3) % c.length].thumb }))
            return Object.assign({}, p, { obras: o, thumb: o.length ? o[0].thumb : "" })
        })
    }

    // ── Color del río: el de la carátula de cada día (paleta «Carátula», ADR-33) ─────────────
    // Los colores que faltan los mide `Tintes` de uno en uno; al llegar, el río se repinta.
    onPuntosChanged: {
        for (const p of puntos)
            Tintes.pide(p.thumb || "")
    }
    onDiasAnioChanged: {
        for (const d of diasAnio)
            Tintes.pide(d.thumb || "")
    }
    Connections {
        target: Tintes
        function onRevisionChanged() { repinta.start() }
    }
    Timer {
        id: repinta
        interval: 700
        onTriggered: {
            if (!root.visible)
                return
            root.updateRiverTexture(true)
            if (yearHeatmap.visible)
                yearHeatmap.requestPaint()
        }
    }

    // El color de la imagen, sin exagerarlo: una carátula gris da un tramo gris.
    function fiel(color) {
        const c = Qt.color(color), h = c.hslHue < 0 ? 0.6 : c.hslHue
        const tope = Theme.isGrafito ? 0.16 : Theme.isNeon ? 0.85 : 0.62
        return Qt.hsla(h, Math.min(tope, c.hslSaturation * (Theme.isNeon ? 1.15 : 0.9)), Math.max(0.42, Math.min(0.62, c.hslLightness)), 1)
    }
    // Color de la carátula, o null si no se sabe (`revision`: `Tintes.revision`, para que se rehaga).
    function colorDeCaratula(thumb, revision) {
        const t = Tintes.de(thumb)
        return t !== "" ? fiel(t) : null
    }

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

    // ── Muestreo para la textura GPU de 256×3 px ────────────────────────────────
    readonly property int sampleCount: 256
    property var prevSamples: null
    property var curSamples: null
    property real morph: 1.0

    // Pendientes de una curva que pasa por todos los valores sin pasarse (cúbica monótona): las
    // crestas quedan redondas y los días vacíos, planos, sin picos ni cortes entre unos y otros.
    function pendientes(v) {
        const n = v.length, d = [], m = []
        for (let i = 0; i < n - 1; ++i)
            d.push(v[i + 1] - v[i])
        for (let i = 0; i < n; ++i)
            m.push(i === 0 ? d[0] || 0 : i === n - 1 ? d[n - 2] || 0
                 : d[i - 1] * d[i] <= 0 ? 0 : 2 * d[i - 1] * d[i] / (d[i - 1] + d[i]))
        return m
    }

    function buildSamples(series) {
        const count = sampleCount, n = series ? series.length : 0, out = []
        const alto = [], cols = [], lin = c => c * c, raiz = c => Math.round(255 * Math.sqrt(Math.max(0, Math.min(1, c))))
        for (let i = 0; i < n; ++i) {
            const p = series[i]
            const v = (p.segundos || 0) > 0 ? Math.max(0, Math.min(1, Number(p.intensidad) || 0)) : 0
            alto.push(Math.pow(v, 0.72))
            const c = v > 0 ? colorDeCaratula(p.thumb || "", 0) : null
            cols.push(c ? [lin(c.r), lin(c.g), lin(c.b)] : null)
        }
        const base = fiel(Theme.neutralTint), m = pendientes(alto)
        const suelto = [lin(base.r), lin(base.g), lin(base.b)]
        for (let s = 0; s < count; ++s) {
            const pos = n > 1 ? s / (count - 1) * (n - 1) : 0
            const i = Math.max(0, Math.min(n - 2, Math.floor(pos))), t = n > 1 ? pos - i : 0
            let amp = n === 0 ? 0 : alto[0]
            if (n > 1) {
                const t2 = t * t, t3 = t2 * t
                amp = (2 * t3 - 3 * t2 + 1) * alto[i] + (t3 - 2 * t2 + t) * m[i]
                    + (3 * t2 - 2 * t3) * alto[i + 1] + (t3 - t2) * m[i + 1]
            }
            // Color fundido: la media de los días cercanos, cada uno con el peso de lo que sonó. En un
            // hueco largo mandan los lejanos y el hilo pasa poco a poco de un color al otro.
            let r = 0, g = 0, b = 0, w = 0
            for (let k = 0; k < n; ++k) {
                if (!cols[k])
                    continue
                const d = (k - pos) / fusion
                const q = (0.15 + alto[k]) * (Math.exp(-d * d) + 0.012 / (1 + d * d))
                r += cols[k][0] * q
                g += cols[k][1] * q
                b += cols[k][2] * q
                w += q
            }
            const c = w > 0 ? [r / w, g / w, b / w] : suelto
            out.push({ amp: Math.max(0, Math.min(1, amp)), r: raiz(c[0]), g: raiz(c[1]), b: raiz(c[2]) })
        }
        return out
    }
    // Días que se mezclan a cada lado.
    readonly property real fusion: 1.15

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

    // ── Estela del puntero: cuatro ondas que nacen al moverlo y se apagan solas ───────────────
    property vector4d estelaU: Qt.vector4d(0, 0, 0, 0)
    property vector4d estelaT: Qt.vector4d(9, 9, 9, 9)
    property int estelaTurno: 0
    property real estelaDesde: -1
    function deja(u) {
        if (Theme.reducedMotion)
            return
        if (estelaDesde >= 0 && Math.abs(u - estelaDesde) < 0.035)
            return
        estelaDesde = u
        const eje = ["x", "y", "z", "w"][estelaTurno]
        const us = estelaU, ts = estelaT
        us[eje] = u
        ts[eje] = 0
        estelaU = us
        estelaT = ts
        estelaTurno = (estelaTurno + 1) % 4
    }
    FrameAnimation {
        running: root.riverVisible && Math.min(root.estelaT.x, root.estelaT.y, root.estelaT.z, root.estelaT.w) < 2
        onTriggered: {
            const t = root.estelaT, dt = Math.min(0.05, frameTime)
            root.estelaT = Qt.vector4d(t.x + dt, t.y + dt, t.z + dt, t.w + dt)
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
        return pt && pt.obra ? fallbackColor(pt.artista + pt.obra, pt.thumb) : fiel(Theme.neutralTint)
    }
    property color dayTint: rawDayTint
    Behavior on dayTint {
        enabled: !Theme.reducedMotion
        ColorAnimation { duration: Theme.animColor; easing.type: Easing.OutCubic }
    }

    // ── Contenido desplazable principal ─────────────────────────────────────────────────────
    Flickable {
        id: flick
        bottomMargin: root.bottomInset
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
                        readonly property color cardTint: root.fallbackColor(modelData.artista + modelData.obra, modelData.thumb)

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
                                return when + " · " + root.formatHoras(p.segundos) + what + (p.movil ? " · " + Theme.t("Móvil") : "")
                            }
                            color: Theme.textMuted
                            font.pixelSize: Theme.fontSmall
                            font.features: ({ "tnum": 1 })
                            elide: Text.ElideRight
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 14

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

                // ── Zona interactiva del Río Cromático (256×3 px Canvas → ShaderEffect GPU) ─
                Item {
                    id: riverPlot
                    x: 16
                    y: riverHeader.y + riverHeader.height + 8
                    width: parent.width - 32
                    height: 186 + cielo
                    // Aire sobre las crestas para sus carátulas y el abanico del día.
                    readonly property real cielo: 60
                    // Un poco doblado, y se vence apenas hacia el ratón (`Theme.bend`).
                    transform: Matrix4x4 {
                        matrix: Theme.plane(riverPlot.width, riverPlot.height, (18 - Camara.y * 14) * Theme.bend, Camara.x * 10 * Theme.bend, 0, 1100)
                    }

                    readonly property real padX: 24
                    readonly property real axisH: 24
                    readonly property real plotW: Math.max(10, width - 2 * padX)
                    readonly property real plotH: Math.max(50, height - cielo - axisH - 12)
                    readonly property real cy: 8 + cielo + plotH / 2
                    readonly property real maxAmp: plotH * 0.42
                    // Medio grueso del río en un día sin música: nunca se corta.
                    readonly property real hilo: 4

                    // Seguimiento dual: suave (~85 ms) en hover, 1:1 instantáneo al arrastrar.
                    readonly property bool interacting: riverMouse.containsMouse || riverMouse.pressed
                    readonly property real targetHoverU: interacting ? riverCard.pointerU : root.selectedU
                    property real hoverU: targetHoverU
                    property real hoverStrength: interacting && !Theme.reducedMotion ? 1.0 : 0.0

                    property real hoverY: interacting ? riverMouse.mouseY : cy
                    Behavior on hoverY { enabled: !Theme.reducedMotion; SmoothedAnimation { velocity: -1; duration: 160 } }
                    // Borde de arriba del río: la misma cuenta que `evalAmp` y `evalEje` en rio.frag.
                    function borde(u, intensidad) {
                        const campana = Math.exp(-Math.pow(u - hoverU, 2) / 0.0044) * hoverStrength
                        const d = (u - hoverU) * plotW
                        const alto = hilo + maxAmp * Math.pow(Math.max(0, intensidad), 0.72)
                        const boost = 1 + campana * (riverMouse.pressed ? 0.36 : 0.3)
                        return cy + Math.max(-60, Math.min(60, hoverY - cy)) * 0.26 * hoverStrength * Math.exp(-d * d / 11025)
                             - Math.min(plotH * 0.56, alto * boost + 5 * campana)
                    }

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

                    // Canvas diminuto de 256×3 px (~3 KB): solo se repinta al cambiar periodo,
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
                                // Fila 0: R = alto actual, G = alto anterior (A siempre 1).
                                const aCur = Math.max(0, Math.min(255, Math.round(c.amp * 255)))
                                const aPrev = Math.max(0, Math.min(255, Math.round(p.amp * 255)))
                                ctx.fillStyle = "rgb(" + aCur + "," + aPrev + ",0)"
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
                        property real hilo: riverPlot.hilo
                        property real cy: riverPlot.cy
                        property real morph: root.morph
                        property real hoverU: riverPlot.hoverU
                        property real hoverStrength: riverPlot.hoverStrength
                        property real dragging: riverMouse.pressed ? 1.0 : 0.0
                        property real flowPhase: root.flowPhase
                        property real flowActive: root.flowActive
                        property real hoverY: riverPlot.hoverY
                        property vector4d estelaU: root.estelaU
                        property vector4d estelaT: root.estelaT
                        property real flatMode: Theme.ambientFlat ? 1.0 : 0.0
                        property real isGrafito: Theme.isGrafito ? 1.0 : 0.0
                        property real isNeon: Theme.isNeon ? 1.0 : 0.0
                        property real isMedianoche: Theme.isMedianoche ? 1.0 : 0.0
                        property real glowGain: Theme.isGrafito ? 0.0 : Theme.isNeon ? 1.1 : 0.45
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

                    // Hitos: un punto bajo el río (los picos llevan su carátula con el filo de acento).
                    Repeater {
                        model: root.riverSeries.map((p, i) => ({ i: i, clave: p.clave, v: Number(p.intensidad) || 0 })).filter(p => root.hitosSet[p.clave])
                        Rectangle {
                            required property var modelData
                            x: riverPlot.padX + (root.riverSeries.length > 1 ? modelData.i / (root.riverSeries.length - 1) : 0.5) * riverPlot.plotW - width / 2
                            y: riverPlot.cy + riverPlot.hilo + riverPlot.maxAmp * Math.pow(modelData.v, 0.72) + 7
                            width: 6
                            height: 6
                            radius: width / 2
                            color: Theme.text
                        }
                    }

                    RioCaratulas {
                        id: rioCaratulas
                        anchors.fill: parent
                        serie: root.riverSeries
                        senalado: riverMouse.containsMouse && !riverMouse.pressed ? riverCard.hoverIndex : -1
                        elegido: root.selectedIndex
                        padX: riverPlot.padX
                        plotW: riverPlot.plotW
                        borde: (u, i) => riverPlot.borde(u, i)
                        marea: riverPlot.hoverU + riverPlot.hoverStrength + riverPlot.hoverY
                        colorDe: obra => root.fallbackColor(obra.artista + obra.titulo, obra.thumb)
                        siglasDe: texto => root.monogram(texto)
                    }

                    // El día elegido, subrayado en el eje.
                    Rectangle {
                        visible: root.selectedIndex >= 0 && root.riverSeries.length > 0
                        width: 18
                        height: 2.5
                        radius: height / 2
                        x: riverPlot.padX + root.selectedU * riverPlot.plotW - width / 2
                        y: riverPlot.height - 2
                        color: Theme.text
                        gradient: Theme.prismOn ? Theme.prismGradient : null
                        Behavior on x { enabled: !Theme.reducedMotion; SmoothedAnimation { velocity: -1; duration: 240 } }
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
                            font.pixelSize: modelData.active ? Theme.fontBase : Theme.fontMini
                            font.weight: modelData.active ? Font.Bold : Font.Normal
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

                        function scrubTo(mx, immediate) {
                            const u = uAtX(mx)
                            const idx = indexForU(u)
                            if (idx < 0)
                                return
                            riverCard.pointerU = u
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
                                if (immediate) {
                                    scrubLoadTimer.stop()
                                    Historia.loadDia(pt.clave)
                                } else {
                                    scrubLoadTimer.targetDate = pt.clave
                                    scrubLoadTimer.restart()
                                }
                            }
                        }

                        // Pulsar una carátula del abanico la hace sonar; en el río, elige el día que
                        // está señalado (aunque el abanico tape a otro). Arrastrar recorre los días.
                        property var tocada: null
                        property real desdeX: 0
                        property bool arrastra: false
                        onPressed: mouse => {
                            desdeX = mouse.x
                            arrastra = false
                            tocada = rioCaratulas.sobre ? rioCaratulas.sobre.obra : null
                            if (tocada)
                                return
                            const pt = root.riverSeries[riverCard.hoverIndex]
                            if (pt)
                                root.selectPoint(pt.clave)
                        }
                        onPositionChanged: mouse => {
                            const u = uAtX(mouse.x)
                            if (pressed) {
                                if (tocada || !arrastra && Math.abs(mouse.x - desdeX) < 6)
                                    return
                                arrastra = true
                                scrubTo(mouse.x, false)
                                return
                            }
                            // Mientras apuntas al abanico, su día no cambia.
                            if (rioCaratulas.enPunto(mouse.x, mouse.y))
                                return
                            riverCard.pointerU = u
                            root.deja(u)
                            riverCard.hoverIndex = indexForU(u)
                        }
                        onReleased: mouse => {
                            if (tocada && Math.abs(mouse.x - desdeX) < 6 && tocada.videoId)
                                Player.playItem(JSON.stringify({ kind: "song", videoId: tocada.videoId, title: tocada.titulo, subtitle: tocada.artista, thumb: tocada.thumb }))
                            tocada = null
                            if (!Theme.reducedMotion)
                                root.settleRemaining = Math.max(root.settleRemaining, 0.30)
                        }
                        onExited: {
                            if (pressed)
                                return
                            riverCard.hoverIndex = -1
                            rioCaratulas.sobre = null
                            root.estelaDesde = -1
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
                                    const c = root.colorDeCaratula(entry.thumb || "", 0) || Theme.accent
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
                                height: Theme.hit
                                radius: height / 2

                                Tocable {
                                    pista: root.dia.cancionDelDia || null
                                    radio: height / 2
                                }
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
                                    height: Theme.hit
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
                                                    readonly property color tileTint: root.fallbackColor(modelData.artist + modelData.title, modelData.thumb)

                                                    width: tracksCol.width
                                                    height: 48

                                                    Tocable {
                                                        id: pistaTocable
                                                        pista: pistaRow.modelData
                                                        caratula: pistaCara
                                                    }

                                                    // Miniatura o placa cromática
                                                    Item {
                                                        id: pistaCara
                                                        x: 7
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
                                                            color: pistaTocable.suena ? Theme.accent : pistaRow.modelData.saltada ? Theme.textMuted : Theme.text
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
