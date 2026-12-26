import QtQuick
import QtQuick.Effects
import QtQuick.Window
import app.musicplayer

// Cabecera «Escenario focal» del detalle de un álbum (opción `detalleAlbum` = «focal»):
// traslada el lenguaje visual de «Órbita» (`ArtistHero`) al álbum, con la pista enfocada en el
// centro sobre el anillo polar GPU de 168 rayas (`shaders/orbita.frag`), flanqueada por las
// tarjetas satélite 2.5D de la pista anterior y la siguiente, y paralaje suave al bajar hacia la
// rejilla compacta de pistas. Mantiene 0 % CPU en reposo: la respiración solo corre mientras suena
// música y nunca con `Theme.reducedMotion`.
Item {
    id: root

    property var detail: null
    property var tracks: []
    property int current: 0
    property color tint: Theme.neutralTint
    property real totalSeconds: 0
    property real scrollY: 0

    signal selected(int index)
    signal play(int index, bool shuffle)
    signal inspect()
    // «Descargar todo», como en la disposición Clásica.
    property bool descargada: false
    property bool bajando: false
    signal descarga()

    readonly property int count: tracks.length
    readonly property int safeIndex: count > 0 ? Math.max(0, Math.min(count - 1, current)) : 0
    readonly property var focalTrack: count > 0 ? tracks[safeIndex] : null
    readonly property int prevIndex: count > 1 ? (safeIndex - 1 + count) % count : -1
    readonly property int nextIndex: count > 1 ? (safeIndex + 1) % count : -1
    readonly property var prevTrack: prevIndex >= 0 ? tracks[prevIndex] : null
    readonly property var nextTrack: nextIndex >= 0 ? tracks[nextIndex] : null
    readonly property bool focalPlaying: focalTrack !== null && Player.queue !== ""
                                         && Player.title === focalTrack.title
                                         && Player.artist === focalTrack.artist

    // Coreografía de entrada única al abrir un álbum en Escenario focal.
    property real entryProgress: Theme.reducedMotion ? 1 : 0
    NumberAnimation {
        id: entryAnim
        target: root
        property: "entryProgress"
        from: 0
        to: 1
        duration: Theme.animMove
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Theme.easeOutCurve
    }

    function playEntry() {
        if (Theme.reducedMotion) {
            entryAnim.stop()
            entryProgress = 1
        } else {
            entryAnim.restart()
        }
    }

    onDetailChanged: {
        hoveredSide = 0
        pointerActive = false
        playEntry()
    }
    Component.onCompleted: playEntry()

    // Medidas: el anillo, la carátula protagonista y el bloque de texto caben holgados.
    readonly property real textBlock: 162
    readonly property real artArea: Math.max(220, height - textBlock)
    readonly property real coverSide: Math.max(148, Math.min(212, artArea * 0.62, width * 0.19))
    readonly property real ringInner: coverSide * 0.62
    readonly property real ringOuter: Math.max(ringInner + 38, Math.min(coverSide * 0.96, artArea * 0.48))
    readonly property real cx: width / 2
    readonly property real cy: 20 + artArea / 2

    // Progreso normalizado de paralaje (0..1).
    readonly property real scrollP: Theme.reducedMotion ? 0 : Math.max(0, Math.min(1, scrollY / Math.max(180, height * 0.55)))

    // Foco polar: -1 satélite anterior (izquierda), +1 siguiente (derecha), 0 puntero libre.
    property int hoveredSide: 0
    property bool pointerActive: false
    property real rawAngle: 0
    property real unwrappedAngle: 0
    property real focusAngle: unwrappedAngle
    property real focusStrength: (!Theme.reducedMotion && (hoveredSide !== 0 || pointerActive))
        ? (hoveredSide !== 0 ? 1.0 : 0.62)
        : 0.0

    function aimAt(angleRad) {
        let diff = angleRad - unwrappedAngle
        while (diff > Math.PI)
            diff -= 2 * Math.PI
        while (diff < -Math.PI)
            diff += 2 * Math.PI
        unwrappedAngle += diff
    }

    onHoveredSideChanged: {
        if (hoveredSide < 0)
            aimAt(Math.PI)
        else if (hoveredSide > 0)
            aimAt(0)
    }
    onRawAngleChanged: {
        if (hoveredSide === 0 && pointerActive)
            aimAt(rawAngle)
    }

    Behavior on focusAngle {
        enabled: !Theme.reducedMotion
        NumberAnimation {
            duration: Theme.animFast
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.easeOutCurve
        }
    }
    Behavior on focusStrength {
        enabled: !Theme.reducedMotion
        NumberAnimation {
            duration: Theme.animNormal
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.easeOutCurve
        }
    }

    // Respiración suave del anillo: corre a ~15 Hz ÚNICAMENTE mientras suena música y el héroe es
    // visible; 0 % CPU en reposo o con `Theme.reducedMotion`.
    readonly property bool windowShown: Window.visibility !== Window.Hidden && Window.visibility !== Window.Minimized
    readonly property bool breathing: visible && windowShown && Player.playing && !Theme.reducedMotion
    property real breathPhase: 0
    property real breathAmount: breathing ? 1 : 0

    Behavior on breathAmount {
        enabled: !Theme.reducedMotion
        NumberAnimation { duration: Theme.animMove; easing.type: Easing.OutCubic }
    }

    Timer {
        interval: 66
        repeat: true
        running: root.breathing
        onTriggered: root.breathPhase += 0.11
    }

    // «Latido» interactivo al pulsar la carátula central o cambiar de pista destacada.
    property real beatScale: 1
    property real beatAge: 0
    property bool beatRunning: false

    function beat() {
        if (Theme.reducedMotion)
            return
        beatAnim.restart()
    }

    ParallelAnimation {
        id: beatAnim
        onStarted: root.beatRunning = true
        onStopped: {
            root.beatRunning = false
            root.beatAge = 0
            root.beatScale = 1
        }
        SequentialAnimation {
            NumberAnimation {
                target: root
                property: "beatScale"
                to: 0.96
                duration: 90
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.easeOutCurve
            }
            NumberAnimation {
                target: root
                property: "beatScale"
                to: 1.03
                duration: 130
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.easeOutCurve
            }
            NumberAnimation {
                target: root
                property: "beatScale"
                to: 1.0
                duration: 150
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.easeOutCurve
            }
        }
        NumberAnimation {
            target: root
            property: "beatAge"
            from: 0
            to: 1
            duration: 370
            easing.type: Easing.OutCubic
        }
    }

    function shade(lightness, alpha) {
        const hue = root.tint.hslHue < 0 ? 0.6 : root.tint.hslHue
        const sat = Theme.isGrafito ? Math.min(0.18, root.tint.hslSaturation) : Math.max(0.45, root.tint.hslSaturation)
        return Qt.hsla(hue, sat, lightness, alpha)
    }

    // Seguimiento polar del puntero sobre el escenario del anillo.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        hoverEnabled: !Theme.reducedMotion
        onPositionChanged: mouse => {
            const dx = mouse.x - root.cx
            const dy = mouse.y - (root.cy + root.scrollY * 0.2)
            root.rawAngle = Math.atan2(dy, dx)
            root.pointerActive = true
        }
        onExited: root.pointerActive = false
    }

    // Plano 2: Anillo polar GPU de 168 rayas (`shaders/orbita.frag.qsb`).
    ShaderEffect {
        id: focalRing
        anchors.fill: parent
        opacity: Math.max(0, Math.min(1, root.entryProgress * (1 - root.scrollP * 0.85)))
        transform: Translate { y: Theme.reducedMotion ? 0 : root.scrollY * 0.2 }

        property real viewW: width
        property real viewH: height
        property real cx: root.cx
        property real cy: root.cy
        property real ringInner: root.ringInner
        property real ringOuter: root.ringOuter
        property real entryProgress: root.entryProgress
        property real scrollProgress: root.scrollP
        property real focusAngle: root.focusAngle
        property real focusStrength: root.focusStrength
        property real satMix: root.hoveredSide !== 0 ? 0.55 : 0.25
        property real breathPhase: root.breathPhase
        property real breathAmount: root.breathAmount
        property real beatAge: root.beatAge
        property real beatActive: root.beatRunning ? 1.0 : 0.0
        property real desat: Theme.isGrafito ? 1.0 : 0.0
        property real flatMode: Theme.ambientFlat ? 1.0 : 0.0
        property real ambientGain: Math.max(0.3, Math.min(1.4, Theme.ambient > 0 ? Theme.ambient : 0.8))
        property real pad0: 0.0
        property color artistColor: root.tint
        property color satColor: Theme.accent

        fragmentShader: "qrc:/qt/qml/app/musicplayer/shaders/orbita.frag.qsb"
    }

    // Tarjeta satélite 2.5D (pista anterior a la izquierda o siguiente a la derecha).
    component SatelliteCard: Glass {
        id: sat
        property int sideDir: -1
        property int trackIndex: -1
        property var track: null

        readonly property bool shownCard: track !== null && trackIndex >= 0
        readonly property bool focused: satHover.hovered || sat.activeFocus
        readonly property bool isPlayingTrack: shownCard && Player.queue !== ""
            && Player.title === track.title && Player.artist === track.artist
        readonly property real tiltGain: Theme.reducedMotion ? 0 : (Theme.isGrafito ? 0.4 : 1.0)
        readonly property real baseAngle: sideDir < 0 ? 11 * tiltGain : -11 * tiltGain
        readonly property real cardWidth: Math.max(204, Math.min(264, (root.width - 2 * Theme.margin - root.ringOuter * 2 - 48) / 2))
        readonly property real offsetFromCenter: root.ringOuter + 24

        visible: shownCard && root.width >= 820
        width: cardWidth
        height: 76
        radius: Theme.radiusM
        x: sideDir < 0
           ? Math.max(Theme.margin, root.cx - offsetFromCenter - width)
           : Math.min(root.width - Theme.margin - width, root.cx + offsetFromCenter)
        y: root.cy - height / 2 + 6
        z: focused ? 6 : 4
        tint: Qt.rgba(Theme.ground.r, Theme.ground.g, Theme.ground.b, focused ? 0.84 : 0.72)
        opacity: Math.max(0, Math.min(1, root.entryProgress * (1 - root.scrollP * 1.1))) * (focused ? 1.0 : 0.86)
        scale: !Theme.reducedMotion && satTap.pressed ? Theme.pressScale : 1

        transform: [
            Translate {
                x: (Theme.reducedMotion ? 0 : sat.sideDir * (1 - root.entryProgress) * 18)
                   + (!Theme.reducedMotion && sat.focused && !satTap.pressed ? sat.sideDir * 4 : 0)
                y: Theme.reducedMotion ? 0 : (sat.focused ? -3 : 0) + root.scrollY * 0.28

                Behavior on x {
                    enabled: !Theme.reducedMotion && root.entryProgress >= 0.99
                    NumberAnimation {
                        duration: Theme.animFast
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.easeOutCurve
                    }
                }
                Behavior on y {
                    enabled: !Theme.reducedMotion && root.entryProgress >= 0.99 && root.scrollY < 1
                    NumberAnimation {
                        duration: Theme.animFast
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.easeOutCurve
                    }
                }
            },
            Rotation {
                origin.x: sat.width / 2
                origin.y: sat.height / 2
                axis { x: 0; y: 1; z: 0 }
                angle: sat.focused ? 0 : sat.baseAngle

                Behavior on angle {
                    enabled: !Theme.reducedMotion
                    NumberAnimation {
                        duration: Theme.animFast
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.easeOutCurve
                    }
                }
            }
        ]

        Behavior on opacity {
            enabled: !Theme.reducedMotion && root.entryProgress >= 0.99 && root.scrollY < 1
            NumberAnimation { duration: Theme.animFast }
        }
        Behavior on scale {
            enabled: !Theme.reducedMotion
            NumberAnimation {
                duration: Theme.animPress
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.easeOutCurve
            }
        }

        activeFocusOnTab: visible
        onActiveFocusChanged: {
            if (activeFocus)
                root.hoveredSide = sideDir
            else if (root.hoveredSide === sideDir && !satHover.hovered)
                root.hoveredSide = 0
        }

        Accessible.role: Accessible.Button
        Accessible.name: (sideDir < 0 ? "Pista anterior: " : "Pista siguiente: ") + (track ? track.title : "")
        Accessible.onPressAction: if (trackIndex >= 0) { root.beat(); root.selected(trackIndex) }
        Keys.onReturnPressed: if (trackIndex >= 0) { root.beat(); root.selected(trackIndex) }
        Keys.onSpacePressed: if (trackIndex >= 0) { root.beat(); root.selected(trackIndex) }

        RectangularShadow {
            visible: !Theme.ambientFlat && opacity > 0.001
            anchors.fill: parent
            z: -1
            radius: sat.radius
            blur: 26
            spread: 1
            color: sat.isPlayingTrack ? Theme.accent : root.shade(0.62, 0.85)
            opacity: sat.focused ? (Theme.isGrafito ? 0.22 : 0.44) : 0

            Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
        }

        Rectangle {
            anchors.fill: parent
            radius: sat.radius
            color: "transparent"
            border.width: sat.focused || sat.isPlayingTrack ? 1.5 : 1
            border.color: sat.isPlayingTrack ? Theme.accent
                        : sat.focused ? root.shade(0.74, 0.72)
                        : Theme.glassBorder

            Behavior on border.color { ColorAnimation { duration: Theme.animFast } }
        }

        FocusRing {
            shown: sat.activeFocus
            corner: sat.radius
        }

        // Insignia numérica con el color dominante del álbum.
        Rectangle {
            id: numBadge
            x: 12
            anchors.verticalCenter: parent.verticalCenter
            width: 44
            height: 44
            radius: Theme.coverRadius(width)
            gradient: Gradient {
                GradientStop { position: 0.0; color: sat.isPlayingTrack ? Theme.accent : Qt.lighter(root.tint, 1.32) }
                GradientStop { position: 1.0; color: sat.isPlayingTrack ? Qt.darker(Theme.accent, 1.25) : Qt.darker(root.tint, 1.55) }
            }

            Text {
                anchors.centerIn: parent
                text: sat.trackIndex >= 0 ? (sat.trackIndex + 1) : ""
                color: sat.isPlayingTrack ? Theme.ground : Theme.text
                font.pixelSize: Theme.fontHeading
                font.weight: Font.Bold
                font.features: ({ "tnum": 1 })
            }
        }

        Column {
            x: numBadge.x + numBadge.width + 12
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - x - 14
            spacing: 2

            Text {
                width: parent.width
                text: (sat.sideDir < 0 ? "ANTERIOR · #" : "SIGUIENTE · #") + (sat.trackIndex + 1)
                color: Theme.textFaint
                font.pixelSize: Theme.fontMini
                font.weight: Font.DemiBold
                font.letterSpacing: Theme.labelSpacing
                font.features: ({ "tnum": 1 })
                elide: Text.ElideRight
            }

            Text {
                width: parent.width
                text: sat.track ? sat.track.title : ""
                color: sat.isPlayingTrack ? Theme.accent : Theme.text
                font.pixelSize: Theme.fontBase
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            Text {
                width: parent.width
                visible: text !== ""
                text: sat.track && sat.track.duration > 0 ? Theme.mmss(sat.track.duration) : ""
                color: Theme.textMuted
                font.pixelSize: Theme.fontMini
                font.features: ({ "tnum": 1 })
            }
        }

        HoverHandler {
            id: satHover
            cursorShape: Qt.PointingHandCursor
            onHoveredChanged: {
                if (hovered)
                    root.hoveredSide = sat.sideDir
                else if (root.hoveredSide === sat.sideDir && !sat.activeFocus)
                    root.hoveredSide = 0
            }
        }

        TapHandler {
            acceptedButtons: Qt.RightButton
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: eventPoint => {
                if (sat.track)
                    sat.Window.window.openMenu(sat.track, eventPoint.scenePosition)
            }
        }

        TapHandler {
            id: satTap
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: {
                if (sat.trackIndex < 0)
                    return
                root.beat()
                root.selected(sat.trackIndex)
                if (Theme.singleClick && tapCount === 1)
                    root.play(sat.trackIndex, false)
            }
            onDoubleTapped: {
                if (!Theme.singleClick && sat.trackIndex >= 0) {
                    root.beat()
                    root.play(sat.trackIndex, false)
                }
            }
        }
    }

    SatelliteCard {
        sideDir: -1
        trackIndex: root.prevIndex
        track: root.prevTrack
    }

    SatelliteCard {
        sideDir: 1
        trackIndex: root.nextIndex
        track: root.nextTrack
    }

    // Plano 1: Carátula central protagonista del álbum con botón de reproducir la pista enfocada.
    Item {
        id: coverWrap
        x: root.cx - width / 2
        y: root.cy - height / 2
        width: root.coverSide
        height: root.coverSide
        z: 5
        opacity: Math.max(0, Math.min(1, root.entryProgress * (1 - root.scrollP * 0.6)))
        scale: (Theme.reducedMotion ? 1 : (0.94 + 0.06 * root.entryProgress) * (1 - root.scrollP * 0.06))
             * root.beatScale
             * (!Theme.reducedMotion && coverTap.pressed ? Theme.pressScale : 1)
        transform: Translate { y: Theme.reducedMotion ? 0 : root.scrollY * 0.14 }

        readonly property real corner: Theme.coverRadius(width)

        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: root.focalTrack
            ? ((root.focalPlaying && Player.playing ? "Pausar " : "Reproducir ") + root.focalTrack.title)
            : (root.detail ? root.detail.title : "Álbum")
        Accessible.onPressAction: coverWrap.activate()
        Keys.onReturnPressed: coverWrap.activate()
        Keys.onSpacePressed: coverWrap.activate()

        function activate() {
            if (!root.count)
                return
            root.beat()
            if (root.focalPlaying)
                Player.toggle()
            else
                root.play(root.safeIndex, false)
        }

        Behavior on scale {
            enabled: !Theme.reducedMotion && !root.beatRunning
            NumberAnimation {
                duration: Theme.animPress
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.easeOutCurve
            }
        }

        RectangularShadow {
            visible: !Theme.ambientFlat
            anchors.fill: parent
            radius: coverWrap.corner
            blur: coverHover.hovered ? 38 : 26
            spread: coverHover.hovered ? 4 : 1
            color: root.shade(0.54, Theme.isGrafito ? 0.35 : 0.65)
            opacity: coverHover.hovered ? 0.88 : 0.52

            Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
        }

        Cover {
            anchors.fill: parent
            radius: coverWrap.corner
            thumb: root.detail ? root.detail.thumb : ""
            pixels: 544
        }

        Rectangle {
            anchors.fill: parent
            anchors.margins: -2
            radius: coverWrap.corner + 2
            color: "transparent"
            border.width: 1.5
            border.color: coverHover.hovered ? root.shade(0.78, 0.9) : root.shade(0.64, 0.52)

            Behavior on border.color { ColorAnimation { duration: Theme.animFast } }

            Prisma {
                visible: Theme.prismOn
                anchors.fill: parent
                anchors.margins: -Theme.ringGap
                radius: parent.radius + Theme.ringGap
                lineWidth: 2
                opacity: 0.78
            }
        }

        // Botón circular de reproducir/pausar la pista enfocada en la esquina inferior derecha.
        Rectangle {
            visible: root.count > 0
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 10
            width: Theme.hit
            height: Theme.hit
            radius: height / 2
            color: root.focalPlaying ? Theme.accent : Theme.text
            scale: !Theme.reducedMotion && coverHover.hovered ? 1.06 : 1

            Behavior on color { ColorAnimation { duration: Theme.animFast } }
            Behavior on scale {
                enabled: !Theme.reducedMotion
                NumberAnimation {
                    duration: Theme.animPress
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.easeOutCurve
                }
            }

            Icon {
                anchors.centerIn: parent
                path: root.focalPlaying && Player.playing ? Theme.iconPause : Theme.iconPlay
                filled: true
                size: 16
                color: Theme.ground
            }
        }

        FocusRing {
            shown: coverWrap.activeFocus
            corner: coverWrap.corner
        }

        HoverHandler {
            id: coverHover
            cursorShape: Qt.PointingHandCursor
        }

        TapHandler {
            acceptedButtons: Qt.RightButton
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: eventPoint => {
                if (root.focalTrack)
                    coverWrap.Window.window.openMenu(root.focalTrack, eventPoint.scenePosition)
            }
        }

        TapHandler {
            id: coverTap
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: coverWrap.activate()
        }
    }

    // Bloque tipográfico de la pista enfocada y acciones del álbum.
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.cy + root.ringOuter + 10
        width: Math.min(parent.width - 2 * Theme.margin, 720)
        spacing: 8
        opacity: Math.max(0, Math.min(1, root.entryProgress * (1 - root.scrollP * 0.95)))
        transform: Translate { y: Theme.reducedMotion ? 0 : (1 - root.entryProgress) * 10 }

        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: {
                const name = root.detail ? root.detail.title : ""
                if (root.count === 0)
                    return name.toUpperCase()
                const cur = (root.safeIndex + 1 < 10 ? "0" : "") + (root.safeIndex + 1)
                const tot = (root.count < 10 ? "0" : "") + root.count
                return (name + " · " + cur + " / " + tot).toUpperCase()
            }
            color: Theme.textFaint
            font.pixelSize: Theme.fontLabel
            font.weight: Font.DemiBold
            font.letterSpacing: Theme.labelSpacing
            font.features: ({ "tnum": 1 })
            elide: Text.ElideRight
        }

        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: root.focalTrack ? root.focalTrack.title : (root.detail ? root.detail.title : "")
            color: root.focalPlaying ? Theme.accent : Theme.text
            font.pixelSize: Theme.fontTitle
            font.weight: Font.Bold
            font.letterSpacing: Theme.displaySpacing
            elide: Text.ElideRight
        }

        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: {
                const parts = []
                if (root.detail && root.detail.subtitle)
                    parts.push(Catalog.sinCuenta(root.detail.subtitle, root.count > 0))
                if (root.count > 0)
                    parts.push((root.count === 1 ? Theme.tf("{0} canción", 1) : Theme.tf("{0} canciones", root.count))
                               + (root.totalSeconds > 0 ? " · " + Theme.dura(root.totalSeconds) : ""))
                return parts.join(" · ")
            }
            color: Theme.textMuted
            font.pixelSize: Theme.fontSmall
            font.features: ({ "tnum": 1 })
            elide: Text.ElideRight
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 10

            PillButton {
                text: Theme.t("Reproducir")
                icon: Theme.iconPlay
                primary: true
                enabled: root.count > 0
                onClicked: {
                    root.beat()
                    root.play(0, false)
                }
            }

            PillButton {
                text: Theme.t("Aleatorio")
                icon: Theme.iconShuffle
                enabled: root.count > 0
                onClicked: {
                    root.beat()
                    root.play(0, true)
                }
            }

            IconButton {
                visible: root.count > 0
                icon: root.descargada ? Theme.iconCheck : Theme.iconDownload
                label: root.descargada ? Theme.t("Todo está descargado") : Theme.t("Descargar todo")
                solid: true
                opacity: root.bajando ? 0.5 : 1
                onClicked: if (!root.descargada && !root.bajando) root.descarga()
            }

            IconButton {
                icon: Theme.iconInspect
                label: Theme.t("Inspeccionar")
                solid: true
                onClicked: root.inspect()
            }
        }
    }
}
