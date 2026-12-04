import QtQuick
import app.musicplayer

// «Tu año <anio>» (R22): experiencia a pantalla completa que sube con `Theme.easeSheetCurve`,
// soporta drag-to-dismiss 1:1 hacia abajo, Esc, ←/→ y clic en zonas laterales, y renderiza todas
// las diapositivas de `Historia.tuAnoJson` con tipografía monumental y cero emojis.
FocusScope {
    id: root

    property bool open: false
    property int anio: 0
    property int slideIndex: 0

    signal closeRequested()

    property real shown: 0
    property bool dragging: false
    readonly property bool covering: shown >= 1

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
        default: return Theme.iconClock
        }
    }

    function fallbackColor(text) {
        let hash = 0
        const str = text || "tuano"
        for (let i = 0; i < str.length; ++i)
            hash = ((hash << 5) - hash + str.charCodeAt(i)) | 0
        const hue = (Math.abs(hash) % 360) / 360
        return Qt.hsla(hue, Theme.ambient <= 0.35 ? 0.16 : 0.52, 0.42, 1)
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

    readonly property var tuAno: parseObj(Historia.tuAnoJson)
    readonly property var slides: tuAno.diapositivas || []
    readonly property var currentSlide: slides.length > 0 ? slides[Math.max(0, Math.min(slideIndex, slides.length - 1))] : null
    readonly property int displayYear: tuAno.anio || anio || new Date().getFullYear()

    // Color ambiente suave por diapositiva (derivado de Theme.accent y el índice)
    readonly property color slideTint: {
        const baseHue = Theme.accent.hslHue < 0 ? 0.08 : Theme.accent.hslHue
        const hue = (baseHue + slideIndex * 0.06) % 1.0
        return Qt.hsla(hue, Theme.ambient <= 0.35 ? 0.12 : 0.46, 0.24, 1)
    }

    Component.onCompleted: shown = open ? 1 : 0
    onOpenChanged: {
        if (open)
            slideIndex = 0
        animateSheet(open ? 1 : 0)
    }

    onSlideIndexChanged: {
        if (currentSlide && currentSlide.tipo === "horario")
            miniClockCanvas.requestPaint()
    }

    onTuAnoChanged: {
        slideIndex = 0
        miniClockCanvas.requestPaint()
    }

    function animateSheet(target) {
        sheetAnim.stop()
        if (Theme.reducedMotion) {
            shown = target
            return
        }
        sheetAnim.to = target
        sheetAnim.duration = target > shown ? Theme.animSheet : 340
        sheetAnim.start()
    }

    function finishDrag(velocityY) {
        dragging = false
        const dismissed = 1 - shown
        if (dismissed > 0.25 || velocityY > 0.55) {
            if (open)
                root.closeRequested()
            else
                animateSheet(0)
        } else {
            animateSheet(1)
        }
    }

    function nextSlide() {
        if (slides.length > 0 && slideIndex < slides.length - 1)
            slideIndex++
    }

    function prevSlide() {
        if (slideIndex > 0)
            slideIndex--
    }

    NumberAnimation {
        id: sheetAnim
        target: root
        property: "shown"
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Theme.easeSheetCurve
    }

    visible: shown > 0.001
    clip: true

    Keys.onEscapePressed: root.closeRequested()
    Keys.onDownPressed: root.closeRequested()
    Keys.onRightPressed: root.nextSlide()
    Keys.onSpacePressed: root.nextSlide()
    Keys.onLeftPressed: root.prevSlide()

    Item {
        id: sheet
        width: root.width
        height: root.height
        y: (1 - root.shown) * root.height

        // Fondo reactivo suave (en modo Plano, color sólido limpio sin degradados)
        Rectangle {
            anchors.fill: parent
            color: Theme.ambientFlat ? Qt.darker(root.slideTint, 1.55) : Theme.ground

            Behavior on color { ColorAnimation { duration: Theme.animMove } }
        }

        Ambient {
            anchors.fill: parent
            visible: !Theme.ambientFlat
            intensity: Math.max(0.55, Theme.ambient)
            stageTint: root.slideTint
            playingTint: Theme.accent
            stageCenter: parent.width * 0.48
            playingCenter: parent.width * 0.78
            moving: false
        }

        // Bloquea clics y rueda hacia el fondo
        TapHandler {
            acceptedButtons: Qt.AllButtons
            gesturePolicy: TapHandler.ReleaseWithinBounds
        }
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            onWheel: wheel => wheel.accepted = true
        }

        // Gesto drag-to-dismiss 1:1 en la franja superior y el fondo
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton
            preventStealing: true

            property bool dragActive: false
            property real startX: 0
            property real startY: 0
            property real dragOriginY: 0
            property real startShown: 1
            property real lastY: 0
            property double lastTime: 0
            property real velocityY: 0

            onPressed: mouse => {
                const p = mapToItem(root, mouse.x, mouse.y)
                dragActive = false
                startX = p.x
                startY = p.y
                lastY = p.y
                lastTime = Date.now()
                velocityY = 0
            }

            onPositionChanged: mouse => {
                if (!pressed)
                    return
                const p = mapToItem(root, mouse.x, mouse.y)
                const now = Date.now()
                if (!dragActive) {
                    const dy = p.y - startY
                    const dx = p.x - startX
                    if (dy > 10 && dy > Math.abs(dx)) {
                        dragActive = true
                        sheetAnim.stop()
                        root.dragging = true
                        startShown = root.shown
                        dragOriginY = p.y
                        lastY = p.y
                        lastTime = now
                        velocityY = 0
                    }
                    return
                }
                const dt = Math.max(1, now - lastTime)
                velocityY = (p.y - lastY) / dt
                lastY = p.y
                lastTime = now
                const moved = Math.max(0, p.y - dragOriginY)
                root.shown = Math.max(0, Math.min(1, startShown - moved / Math.max(1, root.height)))
            }

            onReleased: mouse => {
                if (dragActive) {
                    dragActive = false
                    root.finishDrag(velocityY)
                } else {
                    // Clic en tercio izquierdo retrocede; resto avanza
                    if (mouse.x < width * 0.32)
                        root.prevSlide()
                    else
                        root.nextSlide()
                }
            }

            onCanceled: {
                if (dragActive) {
                    dragActive = false
                    root.finishDrag(0)
                }
            }
        }

        // ── Barra de segmentos de progreso superior ─────────────────────────────────────────
        Row {
            id: progressBar
            x: Theme.margin
            y: 18
            width: parent.width - 2 * Theme.margin
            height: 6
            spacing: 6
            visible: root.slides.length > 0

            Repeater {
                model: root.slides.length

                Item {
                    required property int index
                    width: (progressBar.width - progressBar.spacing * (root.slides.length - 1)) / root.slides.length
                    height: 16
                    anchors.verticalCenter: parent.verticalCenter

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: 4
                        radius: height / 2
                        // Con el prisma, lo visto toma los colores de la llama (S15a).
                        color: index <= root.slideIndex
                               ? (Theme.prismOn ? Theme.prismAt(index / Math.max(1, root.slides.length - 1)) : Theme.text)
                               : Theme.controlActive
                        opacity: index === root.slideIndex ? 1.0 : (index < root.slideIndex ? 0.65 : 0.35)

                        Behavior on opacity { ColorAnimation { duration: Theme.animFast } }
                    }

                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    TapHandler {
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: root.slideIndex = index
                    }
                }
            }
        }

        // ── Cabecera: cerrar arriba a la izquierda + indicador + Reproducir tu año ─────────
        IconButton {
            x: Theme.margin
            y: 40
            icon: Theme.iconDown
            label: "Cerrar Tu año"
            solid: true
            onClicked: root.closeRequested()
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 52
            spacing: 8

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                path: Theme.iconSparkle
                size: 16
                color: Theme.accent
            }

            SectionLabel {
                anchors.verticalCenter: parent.verticalCenter
                text: "Tu año " + root.displayYear + (root.slides.length > 0 ? ("  ·  " + (root.slideIndex + 1) + " / " + root.slides.length) : "")
            }
        }

        PillButton {
            anchors.right: parent.right
            anchors.rightMargin: Theme.margin
            y: 40
            primary: true
            icon: Theme.iconPlay
            text: "Reproducir tu año"
            enabled: !root.tuAno.vacio
            onClicked: Historia.requestPeriodTracks("ano", "" + root.displayYear)
        }

        // ── Flechas laterales de navegación ─────────────────────────────────────────────────
        IconButton {
            visible: root.slideIndex > 0
            x: Theme.margin
            anchors.verticalCenter: parent.verticalCenter
            icon: Theme.iconBack
            label: "Diapositiva anterior"
            solid: true
            onClicked: root.prevSlide()
        }

        IconButton {
            visible: root.slideIndex < root.slides.length - 1
            anchors.right: parent.right
            anchors.rightMargin: Theme.margin
            anchors.verticalCenter: parent.verticalCenter
            icon: Theme.iconForward
            label: "Siguiente diapositiva"
            solid: true
            onClicked: root.nextSlide()
        }

        // S15a/S15b · Portada y cierre de «Tu año»: la figura entera del decorado (zona
        // «historia») a la derecha, fuera del escenario de texto (nunca encima de él), como la
        // portada de un recopilatorio. En el cierre, más tenue.
        Decorado {
            readonly property bool cover: slideStage.tipo === "portada"
            readonly property bool closing: slideStage.tipo === "cierre"
            x: Math.max(slideStage.x + slideStage.width + 12, parent.width * 0.6)
            width: Math.max(0, parent.width - x - Theme.margin - 56)
            y: 80
            height: parent.height - 80 - 40
            zona: "historia"
            align: Qt.AlignHCenter
            minHeight: 200
            base: cover ? 0.8 : 0.5
            edge: 0.1
            wanted: root.visible && (cover || closing)
        }

        // ── Escenario central de la diapositiva activa ──────────────────────────────────────
        Item {
            id: slideStage
            anchors.centerIn: parent
            width: Math.min(820, parent.width - 2 * Theme.margin - 140)
            height: Math.min(620, parent.height - 200)

            readonly property var slide: root.currentSlide || ({})
            readonly property string tipo: slide.tipo || ""

            // Vacío
            EmptyState {
                anchors.centerIn: parent
                width: Math.min(460, parent.width)
                visible: !!root.tuAno.vacio || root.slides.length === 0
                icon: Theme.iconSparkle
                text: "Aún no hay suficientes escuchas en " + root.displayYear + " para construir tu resumen anual."
            }

            // 1. PORTADA
            Column {
                anchors.centerIn: parent
                width: parent.width
                spacing: 22
                visible: slideStage.tipo === "portada"

                // Mosaico 2×2 o 4 bloques cromáticos
                Grid {
                    id: portadaMosaic
                    anchors.horizontalCenter: parent.horizontalCenter
                    columns: 2
                    spacing: 8
                    width: 196
                    height: 196

                    readonly property var imgs: slideStage.slide.mosaico || []

                    Repeater {
                        model: 4
                        Item {
                            required property int index
                            readonly property string url: index < portadaMosaic.imgs.length ? portadaMosaic.imgs[index] : ""
                            readonly property color c: Qt.hsla(((Theme.accent.hslHue < 0 ? 0.08 : Theme.accent.hslHue) + index * 0.16) % 1.0,
                                                               Theme.ambient <= 0.35 ? 0.16 : 0.5, 0.36 + index * 0.04, 1)
                            width: 94
                            height: 94

                            Rectangle {
                                anchors.fill: parent
                                radius: Theme.radiusM
                                gradient: Gradient {
                                    GradientStop { position: 0.0; color: Qt.lighter(c, 1.25) }
                                    GradientStop { position: 1.0; color: Qt.darker(c, 1.65) }
                                }
                                border.width: 1
                                border.color: Theme.glassBorder
                            }

                            Cover {
                                anchors.fill: parent
                                visible: url !== ""
                                thumb: url
                                pixels: 220
                                radius: Theme.radiusM
                                placeholder: false
                            }
                        }
                    }
                }

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: slideStage.slide.titulo || ("Tu año " + root.displayYear)
                    color: Theme.text
                    font.pixelSize: Theme.fontDisplay
                    font.weight: Font.Bold
                    font.letterSpacing: Theme.displaySpacing
                    font.features: ({ "tnum": 1 })
                }

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: slideStage.slide.subtitulo || ""
                    color: Theme.textMuted
                    font.pixelSize: Theme.fontHeading
                    wrapMode: Text.WordWrap
                }

                // 4 KPIs rápidos de portada
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 14
                    visible: !!root.tuAno.totales

                    Repeater {
                        model: root.tuAno.totales ? [
                            { l: "Tiempo", v: root.tuAno.totales.horasTexto || root.formatHoras(root.tuAno.totales.segundos) },
                            { l: "Escuchas", v: root.formatNumber(root.tuAno.totales.escuchas) },
                            { l: "Canciones", v: root.formatNumber(root.tuAno.totales.canciones) },
                            { l: "Artistas", v: root.formatNumber(root.tuAno.totales.artistas) }
                        ] : []

                        Glass {
                            required property var modelData
                            width: 162
                            height: 76
                            radius: Theme.radiusM
                            tint: Theme.glassStrong

                            Column {
                                anchors.centerIn: parent
                                spacing: 4
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: modelData.l.toUpperCase()
                                    color: Theme.textFaint
                                    font.pixelSize: Theme.fontMini
                                    font.letterSpacing: Theme.labelSpacing
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: modelData.v
                                    color: Theme.text
                                    font.pixelSize: Theme.fontHeading
                                    font.weight: Font.Bold
                                    font.features: ({ "tnum": 1 })
                                }
                            }
                        }
                    }
                }
            }

            // 2. MINUTOS
            Column {
                anchors.centerIn: parent
                width: parent.width
                spacing: 18
                visible: slideStage.tipo === "minutos"

                SectionLabel {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Tiempo con música"
                }

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: root.formatNumber(slideStage.slide.valor) + " minutos"
                    color: Theme.accent
                    font.pixelSize: Theme.fontDisplay
                    font.weight: Font.Bold
                    font.features: ({ "tnum": 1 })
                }

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: slideStage.slide.texto || ""
                    color: Theme.text
                    font.pixelSize: Theme.fontHeading
                    wrapMode: Text.WordWrap
                }

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    visible: !!(slideStage.slide.comparacion && slideStage.slide.comparacion !== "")
                    text: slideStage.slide.comparacion || ""
                    color: Theme.accent
                    font.pixelSize: Theme.fontBody
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                }

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 24
                    topPadding: 8

                    Repeater {
                        model: [
                            { v: root.formatNumber(slideStage.slide.escuchas), l: "escuchas" },
                            { v: root.formatNumber(slideStage.slide.dias), l: "días con música" },
                            { v: root.formatNumber(slideStage.slide.canciones), l: "canciones" },
                            { v: root.formatNumber(slideStage.slide.artistas), l: "artistas" }
                        ]

                        Column {
                            required property var modelData
                            spacing: 2
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.v
                                color: Theme.text
                                font.pixelSize: Theme.fontTitle
                                font.weight: Font.Bold
                                font.features: ({ "tnum": 1 })
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.l
                                color: Theme.textMuted
                                font.pixelSize: Theme.fontSmall
                            }
                        }
                    }
                }
            }

            // 3. TOP ARTISTA
            Column {
                anchors.centerIn: parent
                width: parent.width
                spacing: 16
                visible: slideStage.tipo === "topArtista"

                SectionLabel {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Tu artista del año"
                }

                Item {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 148
                    height: 148

                    Rectangle {
                        id: topArtistPlate
                        anchors.fill: parent
                        radius: width / 2
                        readonly property color c: root.fallbackColor(slideStage.slide.artist)
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: Qt.lighter(topArtistPlate.c, 1.25) }
                            GradientStop { position: 1.0; color: Qt.darker(topArtistPlate.c, 1.65) }
                        }
                        border.width: 2
                        border.color: Theme.accent

                        Text {
                            visible: !(slideStage.slide.thumb && slideStage.slide.thumb !== "")
                            anchors.centerIn: parent
                            text: root.monogram(slideStage.slide.artist)
                            color: Theme.text
                            font.pixelSize: Theme.fontDisplay
                            font.weight: Font.Bold
                        }
                    }

                    Cover {
                        anchors.fill: parent
                        visible: !!(slideStage.slide.thumb && slideStage.slide.thumb !== "")
                        thumb: slideStage.slide.thumb || ""
                        pixels: 320
                        radius: width / 2
                        placeholder: false
                    }
                }

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: slideStage.slide.artist || ""
                    color: Theme.text
                    font.pixelSize: Theme.fontDisplay
                    font.weight: Font.Bold
                }

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: slideStage.slide.texto || (root.formatHoras(slideStage.slide.segundos) + " · " + root.formatNumber(slideStage.slide.escuchas) + " escuchas")
                    color: Theme.textMuted
                    font.pixelSize: Theme.fontHeading
                    font.features: ({ "tnum": 1 })
                    wrapMode: Text.WordWrap
                }

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 10
                    visible: (slideStage.slide.otros || []).length > 0

                    Repeater {
                        model: (slideStage.slide.otros || []).slice(0, 4)

                        Glass {
                            required property var modelData
                            width: otherCol.implicitWidth + 28
                            height: 44
                            radius: height / 2
                            tint: Theme.glass

                            Row {
                                id: otherCol
                                anchors.centerIn: parent
                                spacing: 6
                                Text {
                                    text: modelData.artist || ""
                                    color: Theme.text
                                    font.pixelSize: Theme.fontSmall
                                    font.weight: Font.DemiBold
                                }
                                Text {
                                    text: "· " + root.formatNumber(modelData.escuchas)
                                    color: Theme.textMuted
                                    font.pixelSize: Theme.fontSmall
                                    font.features: ({ "tnum": 1 })
                                }
                            }
                        }
                    }
                }
            }

            // 4. TOP CANCIONES
            Column {
                anchors.centerIn: parent
                width: Math.min(parent.width, 640)
                spacing: 14
                visible: slideStage.tipo === "topCanciones"

                SectionLabel {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Tus 5 canciones del año"
                }

                Repeater {
                    model: slideStage.slide.lista || []

                    Glass {
                        required property var modelData
                        width: parent.width
                        height: 62
                        radius: Theme.radiusM
                        tint: Theme.glassStrong

                        Text {
                            x: 18
                            width: 28
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.pos || ""
                            color: modelData.pos === 1 ? Theme.accent : Theme.textFaint
                            font.pixelSize: Theme.fontHeading
                            font.weight: Font.Bold
                            font.features: ({ "tnum": 1 })
                        }

                        Column {
                            x: 56
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 170
                            spacing: 2

                            Text {
                                width: parent.width
                                text: modelData.title || ""
                                color: Theme.text
                                font.pixelSize: Theme.fontBody
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }

                            Text {
                                width: parent.width
                                text: modelData.artist || ""
                                color: Theme.textMuted
                                font.pixelSize: Theme.fontSmall
                                elide: Text.ElideRight
                            }
                        }

                        Text {
                            anchors.right: parent.right
                            anchors.rightMargin: 18
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.formatNumber(modelData.escuchas) + " esc."
                            color: Theme.accent
                            font.pixelSize: Theme.fontBase
                            font.weight: Font.DemiBold
                            font.features: ({ "tnum": 1 })
                        }
                    }
                }
            }

            // 5. OBSESIÓN / DESCUBRIMIENTO / MES MÁS INTENSO / RACHA / CIERRE
            Column {
                anchors.centerIn: parent
                width: Math.min(parent.width, 680)
                spacing: 18
                visible: slideStage.tipo === "obsesion"
                      || slideStage.tipo === "descubrimiento"
                      || slideStage.tipo === "mesMasIntenso"
                      || slideStage.tipo === "racha"
                      || slideStage.tipo === "cierre"

                Icon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    path: slideStage.tipo === "obsesion" ? Theme.iconFlame
                        : slideStage.tipo === "descubrimiento" ? Theme.iconSparkle
                        : slideStage.tipo === "mesMasIntenso" ? Theme.iconCalendar
                        : slideStage.tipo === "racha" ? Theme.iconTrophy
                        : Theme.iconWaveform
                    size: 36
                    color: Theme.accent
                }

                SectionLabel {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: slideStage.tipo === "obsesion" ? "Tu gran obsesión"
                        : slideStage.tipo === "descubrimiento" ? "Tu descubrimiento"
                        : slideStage.tipo === "mesMasIntenso" ? "Tu mes más intenso"
                        : slideStage.tipo === "racha" ? "Tu mayor racha"
                        : "Hasta el año que viene"
                }

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: {
                        const s = slideStage.slide
                        if (slideStage.tipo === "obsesion") return s.title || ""
                        if (slideStage.tipo === "descubrimiento") {
                            const d = s.detalle || ({})
                            return d.nombre || d.title || ""
                        }
                        if (slideStage.tipo === "mesMasIntenso") return s.titulo || s.mes || ""
                        if (slideStage.tipo === "racha") {
                            const r = s.detalle || ({})
                            return (r.maxima || 0) + " días seguidos"
                        }
                        return "Gracias por un año de música"
                    }
                    color: Theme.text
                    font.pixelSize: Theme.fontDisplay
                    font.weight: Font.Bold
                    font.features: ({ "tnum": 1 })
                    wrapMode: Text.WordWrap
                }

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: {
                        const s = slideStage.slide
                        if (slideStage.tipo === "obsesion") return s.texto || ((s.artist || "") + " · " + root.formatNumber(s.escuchas) + " escuchas")
                        if (slideStage.tipo === "descubrimiento") {
                            const d = s.detalle || ({})
                            return d.texto || ""
                        }
                        if (slideStage.tipo === "mesMasIntenso") return s.texto || root.formatHoras(s.segundos)
                        if (slideStage.tipo === "racha") {
                            const r = s.detalle || ({})
                            return r.artista && r.artista.artist
                                ? ("Y con " + r.artista.artist + " encadenaste " + r.artista.dias + " días consecutivos.")
                                : "Días sin faltar a tu cita diaria con la música."
                        }
                        return s.texto || ""
                    }
                    color: Theme.textMuted
                    font.pixelSize: Theme.fontHeading
                    font.features: ({ "tnum": 1 })
                    wrapMode: Text.WordWrap
                }
            }

            // 6. HORARIO (con mini-reloj 24 h estático)
            Column {
                anchors.centerIn: parent
                width: Math.min(parent.width, 640)
                spacing: 16
                visible: slideStage.tipo === "horario"

                SectionLabel {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Tu horario musical"
                }

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: (slideStage.slide.horario && slideStage.slide.horario.etiqueta) || "Tu ritmo diario"
                    color: Theme.text
                    font.pixelSize: Theme.fontDisplay
                    font.weight: Font.Bold
                }

                Canvas {
                    id: miniClockCanvas
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 240
                    height: 240
                    renderStrategy: Canvas.Cooperative

                    onPaint: {
                        const ctx = getContext("2d")
                        ctx.reset()
                        ctx.clearRect(0, 0, width, height)
                        const reloj = (slideStage.slide && slideStage.slide.reloj) || []
                        let maxV = 1
                        for (let i = 0; i < reloj.length; ++i)
                            if (reloj[i] > maxV) maxV = reloj[i]

                        const cx = width / 2
                        const cy = height / 2
                        const innerR = 54
                        const maxBar = 46

                        for (let h = 0; h < 24; ++h) {
                            const ang = (h / 24) * Math.PI * 2 - Math.PI / 2
                            const v = (reloj[h] || 0) / maxV
                            const len = 4 + v * maxBar
                            ctx.beginPath()
                            ctx.moveTo(cx + Math.cos(ang) * innerR, cy + Math.sin(ang) * innerR)
                            ctx.lineTo(cx + Math.cos(ang) * (innerR + len), cy + Math.sin(ang) * (innerR + len))
                            ctx.lineWidth = 5
                            ctx.lineCap = "round"
                            ctx.strokeStyle = "rgba(" + Math.round(Theme.accent.r * 255) + "," + Math.round(Theme.accent.g * 255) + "," + Math.round(Theme.accent.b * 255) + "," + (0.2 + 0.8 * v) + ")"
                            ctx.stroke()
                        }

                        ctx.font = Theme.fontMini + "px sans-serif"
                        ctx.textAlign = "center"
                        ctx.textBaseline = "middle"
                        ctx.fillStyle = "rgba(" + Math.round(Theme.textMuted.r * 255) + "," + Math.round(Theme.textMuted.g * 255) + "," + Math.round(Theme.textMuted.b * 255) + ",0.9)"
                        const marks = [[0, "00"], [6, "06"], [12, "12"], [18, "18"]]
                        for (let i = 0; i < marks.length; ++i) {
                            const a = (marks[i][0] / 24) * Math.PI * 2 - Math.PI / 2
                            ctx.fillText(marks[i][1], cx + Math.cos(a) * (innerR + maxBar + 15), cy + Math.sin(a) * (innerR + maxBar + 15))
                        }
                    }
                }
            }

            // 7. IDIOMAS / DISPOSITIVOS
            Column {
                anchors.centerIn: parent
                width: Math.min(parent.width, 580)
                spacing: 14
                visible: slideStage.tipo === "idiomas" || slideStage.tipo === "dispositivos"

                SectionLabel {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: slideStage.tipo === "idiomas" ? "Escrituras e idiomas" : "Dónde escuchaste"
                }

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: slideStage.tipo === "idiomas" ? "El mapa de tus canciones" : "Tus dispositivos"
                    color: Theme.text
                    font.pixelSize: Theme.fontTitle
                    font.weight: Font.Bold
                }

                Repeater {
                    model: (slideStage.slide.lista || []).slice(0, 6)

                    Glass {
                        required property var modelData
                        width: parent.width
                        height: 54
                        radius: Theme.radiusM
                        tint: Theme.glassStrong

                        Row {
                            x: 18
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 10

                            Icon {
                                visible: !!(modelData.icono && modelData.icono !== "")
                                anchors.verticalCenter: parent.verticalCenter
                                path: root.iconFor(modelData.icono)
                                size: 16
                                color: Theme.accent
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.etiqueta || modelData.escritura || modelData.dispositivo || ""
                                color: Theme.text
                                font.pixelSize: Theme.fontBody
                                font.weight: Font.DemiBold
                            }
                        }

                        Text {
                            anchors.right: parent.right
                            anchors.rightMargin: 18
                            anchors.verticalCenter: parent.verticalCenter
                            text: Math.round((modelData.porcentaje || 0) * 100) + " %"
                            color: Theme.accent
                            font.pixelSize: Theme.fontHeading
                            font.weight: Font.Bold
                            font.features: ({ "tnum": 1 })
                        }
                    }
                }
            }

            // 8. PRIMERA Y ÚLTIMA CANCIÓN DEL AÑO
            Column {
                anchors.centerIn: parent
                width: Math.min(parent.width, 640)
                spacing: 18
                visible: slideStage.tipo === "primeraYUltima"

                SectionLabel {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Principio y final de " + root.displayYear
                }

                Repeater {
                    model: [
                        { tag: "Primera canción del año", pista: slideStage.slide.primera },
                        { tag: "Última canción registrada", pista: slideStage.slide.ultima }
                    ]

                    Glass {
                        required property var modelData
                        visible: !!modelData.pista
                        width: parent.width
                        height: 108
                        radius: Theme.radiusL
                        tint: Theme.glassStrong

                        Column {
                            x: 24
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 48
                            spacing: 4

                            Text {
                                text: modelData.tag.toUpperCase()
                                color: Theme.accent
                                font.pixelSize: Theme.fontMini
                                font.letterSpacing: Theme.labelSpacing
                            }

                            Text {
                                width: parent.width
                                text: modelData.pista ? (modelData.pista.title || "") : ""
                                color: Theme.text
                                font.pixelSize: Theme.fontTitle
                                font.weight: Font.Bold
                                elide: Text.ElideRight
                            }

                            Text {
                                width: parent.width
                                text: modelData.pista ? ((modelData.pista.artist || "") + "  ·  " + (modelData.pista.fecha || "")) : ""
                                color: Theme.textMuted
                                font.pixelSize: Theme.fontBody
                                font.features: ({ "tnum": 1 })
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }
        }

        // Pie discreto con pista de navegación
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 24
            text: "Flechas ← → para navegar · Esc o arrastra hacia abajo para cerrar"
            color: Theme.textFaint
            font.pixelSize: Theme.fontMini
        }
    }
}
