import QtQuick
import QtQuick.Effects
import QtQuick.Window
import app.musicplayer

// Cabecera «Órbita» del detalle de un artista (Alternativa C «Escenario Vivo»): foto circular
// central con halo y «latido» interactivo, anillo polar GPU de 168 rayas (`shaders/orbita.frag`)
// reactivo en abanico al puntero y a la canción satélite enfocada con mezcla de color dual,
// jerarquía orbital con micro-inclinación 2.5D en las tres tarjetas satélite y paralaje en tres
// planos ligado al desplazamiento. Mantiene 0 % CPU en reposo: la respiración solo corre mientras
// suena música y nunca con `Theme.reducedMotion`.
Item {
    id: root

    property var detail: null
    property var tracks: []
    // Color dominante de la foto (la sonda de la ventana): tiñe el anillo y el halo.
    property color tint: Theme.neutralTint
    // Desplazamiento vertical de la lista contenedora (`DetailView.list.contentY`), para paralaje.
    property real scrollY: 0

    signal play(int index, bool shuffle)

    // Ficha M2 de Historia: «La conoces desde… · N escuchas» para el artista abierto.
    readonly property var artistHistory: {
        const raw = Historia.artistInfoJson
        if (!raw || raw === "" || raw === "{}")
            return null
        try {
            const data = JSON.parse(raw)
            if (!data || !(data.escuchas > 0) || !data.texto)
                return null
            if (root.detail && root.detail.title && data.artist
                    && data.artist.toLowerCase() !== root.detail.title.toLowerCase())
                return null
            return data
        } catch (error) {
            return null
        }
    }

    // Coreografía de entrada única al abrir un artista.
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
        hoveredTrack = -1
        pointerActive = false
        playEntry()
        if (detail && detail.title && detail.title !== "")
            Historia.lookupArtist(detail.title)
    }

    Component.onCompleted: {
        playEntry()
        if (detail && detail.title && detail.title !== "")
            Historia.lookupArtist(detail.title)
    }

    // Medidas: el anillo y el bloque del nombre tienen que caber en el alto disponible.
    readonly property real textBlock: 150
    readonly property real photo: Math.max(150, Math.min(300, width * 0.24, height - textBlock - 260))
    readonly property real ringInner: photo / 2 + 16
    readonly property real ringOuter: Math.max(ringInner + 50, Math.min(photo / 2 + 150, (height - textBlock - 30) / 2))
    readonly property real cx: width / 2
    readonly property real cy: 24 + ringOuter
    readonly property var satAngles: [-2.45, 2.55, 0.28]

    // Progreso normalizado de paralaje (0..1).
    readonly property real scrollP: Theme.reducedMotion ? 0 : Math.max(0, Math.min(1, scrollY / Math.max(200, height * 0.55)))

    // Estado de foco orbital (tarjeta satélite enfocada o puntero libre sobre el anillo).
    property int hoveredTrack: -1
    property bool pointerActive: false
    property real rawAngle: -2.45
    property real unwrappedAngle: -2.45
    property real focusAngle: unwrappedAngle
    property real focusStrength: (!Theme.reducedMotion && (hoveredTrack >= 0 || pointerActive))
        ? (hoveredTrack >= 0 ? 1.0 : 0.68)
        : 0.0
    property real satMix: hoveredTrack >= 0 ? 0.85 : 0.35

    function aimAt(angleRad) {
        let diff = angleRad - unwrappedAngle
        while (diff > Math.PI)
            diff -= 2 * Math.PI
        while (diff < -Math.PI)
            diff += 2 * Math.PI
        unwrappedAngle += diff
    }

    onHoveredTrackChanged: {
        if (hoveredTrack >= 0 && hoveredTrack < satAngles.length)
            aimAt(satAngles[hoveredTrack])
    }
    onRawAngleChanged: {
        if (hoveredTrack < 0 && pointerActive)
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
    Behavior on satMix {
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

    // «Latido» interactivo al pulsar la foto circular del artista (disparo único ~380 ms).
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
                to: 0.95
                duration: 95
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.easeOutCurve
            }
            NumberAnimation {
                target: root
                property: "beatScale"
                to: 1.035
                duration: 135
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
            duration: 380
            easing.type: Easing.OutCubic
        }
    }

    // Color de las rayas y controles: el tono de la foto, respetando Grafito si aplica.
    function shade(lightness, alpha) {
        const hue = root.tint.hslHue < 0 ? 0.6 : root.tint.hslHue
        const sat = Theme.isGrafito ? Math.min(0.18, root.tint.hslSaturation) : Math.max(0.45, root.tint.hslSaturation)
        return Qt.hsla(hue, sat, lightness, alpha)
    }

    // Tinte de la canción satélite enfocada (sonda única compartida, tapada tras la foto).
    property color satColor: (hoveredTrack >= 0 && satProbe.thumb !== "" && satProbe.tint !== Theme.neutralTint)
        ? satProbe.tint
        : Theme.accent
    Behavior on satColor {
        enabled: !Theme.reducedMotion
        ColorAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic }
    }

    // Seguimiento polar del puntero sobre el área del anillo (un solo gestor).
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        hoverEnabled: !Theme.reducedMotion
        onPositionChanged: mouse => {
            const dx = mouse.x - root.cx
            const dy = mouse.y - (root.cy + root.scrollY * 0.22)
            root.rawAngle = Math.atan2(dy, dx)
            root.pointerActive = true
        }
        onExited: root.pointerActive = false
    }

    // Plano 2: Anillo polar GPU de 168 rayas (`shaders/orbita.frag.qsb`).
    ShaderEffect {
        id: orbitaShader
        anchors.fill: parent
        opacity: Math.max(0, Math.min(1, root.entryProgress * (1 - root.scrollP * 0.85)))
        transform: Translate { y: Theme.reducedMotion ? 0 : root.scrollY * 0.22 }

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
        property real satMix: root.satMix
        property real breathPhase: root.breathPhase
        property real breathAmount: root.breathAmount
        property real beatAge: root.beatAge
        property real beatActive: root.beatRunning ? 1.0 : 0.0
        property real desat: Theme.isGrafito ? 1.0 : 0.0
        property real flatMode: Theme.ambientFlat ? 1.0 : 0.0
        property real ambientGain: Math.max(0.3, Math.min(1.4, Theme.ambient > 0 ? Theme.ambient : 0.8))
        property real pad0: 0.0
        property color artistColor: root.tint
        property color satColor: root.satColor

        fragmentShader: "qrc:/qt/qml/app/musicplayer/shaders/orbita.frag.qsb"
    }

    // Plano 1: Foto circular central con halo, borde reactivo y «latido» al pulsar.
    Item {
        id: photoWrap
        x: root.cx - width / 2
        y: root.cy - height / 2
        width: root.photo
        height: root.photo
        opacity: Math.max(0, Math.min(1, root.entryProgress * (1 - root.scrollP * 0.6)))
        scale: (Theme.reducedMotion ? 1 : (0.94 + 0.06 * root.entryProgress) * (1 - root.scrollP * 0.06))
             * root.beatScale
             * (!Theme.reducedMotion && photoTap.pressed ? Theme.pressScale : 1)
        transform: Translate { y: Theme.reducedMotion ? 0 : root.scrollY * 0.14 }

        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: root.detail ? ("Foto de " + root.detail.title + ", pulsar para latir") : "Foto del artista"
        Accessible.onPressAction: root.beat()
        Keys.onReturnPressed: root.beat()
        Keys.onSpacePressed: root.beat()

        Behavior on scale {
            enabled: !Theme.reducedMotion && !root.beatRunning
            NumberAnimation {
                duration: Theme.animPress
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.easeOutCurve
            }
        }

        // Sonda única para el tinte de la canción satélite enfocada: visible tras la foto (TRAMPAS).
        TintProbe {
            id: satProbe
            anchors.centerIn: parent
            z: -1
            thumb: root.hoveredTrack >= 0 && root.hoveredTrack < root.tracks.length
                   ? (root.tracks[root.hoveredTrack].thumb || "")
                   : ""
        }

        // Sombra / halo sutil circular tras la foto (omitido en Plano).
        RectangularShadow {
            visible: !Theme.ambientFlat
            anchors.fill: parent
            radius: width / 2
            blur: photoHover.hovered ? 36 : 24
            spread: photoHover.hovered ? 4 : 1
            color: root.shade(0.55, Theme.isGrafito ? 0.35 : 0.62)
            opacity: photoHover.hovered ? 0.85 : 0.45

            Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
        }

        Cover {
            anchors.fill: parent
            radius: width / 2
            thumb: root.detail ? root.detail.thumb : ""
            pixels: 544
        }

        Rectangle {
            anchors.fill: parent
            anchors.margins: -2
            radius: width / 2
            color: "transparent"
            border.width: 1.5
            border.color: photoHover.hovered ? root.shade(0.75, 0.85) : root.shade(0.62, 0.42)

            Behavior on border.color { ColorAnimation { duration: Theme.animFast } }
        }

        FocusRing {
            shown: photoWrap.activeFocus
            corner: width / 2
        }

        HoverHandler {
            id: photoHover
            cursorShape: Qt.PointingHandCursor
        }

        TapHandler {
            acceptedButtons: Qt.RightButton
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: punto => photoWrap.Window.window.openMenu({ kind: "artist", title: root.detail.title, subtitle: root.detail.subtitle, thumb: root.detail.thumb, browseId: root.detail.canal || "", abierto: true }, punto.scenePosition)
        }
        TapHandler {
            id: photoTap
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: root.beat()
        }
    }

    // S11 · Guardián de la Órbita: solo en ventanas anchas (1500 px o más), la figura del
    // decorado (zona «detalle») en la esquina inferior derecha, fuera del anillo, de la canción
    // flotante de la derecha y del nombre. No toca el anillo (su color es el de la foto).
    Decorado {
        readonly property real startX: Math.max(root.cx + 380, root.cx + root.ringOuter * 0.75)
        x: startX
        width: Math.max(0, root.width - startX - Theme.margin)
        y: root.cy + root.ringOuter * 0.22 + 70
        height: Math.max(0, root.height - y - 8)
        zona: "detalle"
        minHeight: 150
        base: 0.22
        cap: 0.3
        edge: 0.12
        wanted: root.visible && root.width >= 1500
    }

    // Plano 3: Las tres canciones más escuchadas en órbita, con jerarquía visual, estado «sonando»,
    // entrada radial, paralaje y micro-inclinación 2.5D al mover el puntero.
    Repeater {
        model: Math.min(3, root.tracks.length)

        Glass {
            id: card
            required property int index
            readonly property var track: root.tracks[index]
            readonly property real angle: root.satAngles[index]
            readonly property real reach: root.ringOuter * 0.92 + width / 2
            readonly property bool focused: cardHover.hovered || card.activeFocus
            readonly property bool dimmed: root.hoveredTrack >= 0 && root.hoveredTrack !== index
            readonly property bool isPlayingTrack: Player.queue !== "" && track
                && Player.title === track.title && Player.artist === track.artist

            // Micro-inclinación 2.5D (atenuada en Grafito, desactivada con movimiento reducido).
            readonly property real tiltGain: Theme.reducedMotion ? 0 : (Theme.isGrafito ? 0.4 : 1.0)
            readonly property real normX: cardHover.hovered && width > 0
                ? Math.max(-1, Math.min(1, (cardHover.point.position.x / width) * 2 - 1)) : 0
            readonly property real normY: cardHover.hovered && height > 0
                ? Math.max(-1, Math.min(1, (cardHover.point.position.y / height) * 2 - 1)) : 0
            readonly property real tiltX: -normY * 5.0 * tiltGain
            readonly property real tiltY: normX * 6.0 * tiltGain

            readonly property real radialShift: (Theme.reducedMotion ? 0 : (1 - root.entryProgress) * 16)
                                              + (!Theme.reducedMotion && focused && !cardTap.pressed ? 5 : 0)

            width: 268
            height: 76
            radius: Theme.radiusM
            x: Math.max(16, Math.min(root.width - width - 16, root.cx + Math.cos(angle) * reach - width / 2))
            y: Math.max(8, root.cy + Math.sin(angle) * root.ringOuter * 0.82 - height / 2)
            z: focused ? 6 : 4
            tint: Qt.rgba(Theme.ground.r, Theme.ground.g, Theme.ground.b, focused ? 0.82 : 0.72)
            opacity: Math.max(0, Math.min(1, root.entryProgress * (1 - root.scrollP * 1.15))) * (dimmed ? 0.80 : 1.0)
            scale: !Theme.reducedMotion && cardTap.pressed ? Theme.pressScale : 1

            transform: [
                Translate {
                    x: Math.cos(card.angle) * card.radialShift
                    y: Math.sin(card.angle) * card.radialShift + (Theme.reducedMotion ? 0 : root.scrollY * 0.30)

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
                    origin.x: card.width / 2
                    origin.y: card.height / 2
                    axis { x: 1; y: 0; z: 0 }
                    angle: card.tiltX

                    Behavior on angle {
                        enabled: !Theme.reducedMotion
                        NumberAnimation {
                            duration: Theme.animPress
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Theme.easeOutCurve
                        }
                    }
                },
                Rotation {
                    origin.x: card.width / 2
                    origin.y: card.height / 2
                    axis { x: 0; y: 1; z: 0 }
                    angle: card.tiltY

                    Behavior on angle {
                        enabled: !Theme.reducedMotion
                        NumberAnimation {
                            duration: Theme.animPress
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

            activeFocusOnTab: true
            onActiveFocusChanged: {
                if (activeFocus)
                    root.hoveredTrack = index
                else if (root.hoveredTrack === index && !cardHover.hovered)
                    root.hoveredTrack = -1
            }

            Accessible.role: Accessible.Button
            Accessible.name: (isPlayingTrack && Player.playing ? "Pausar " : "Reproducir ") + track.title
            Accessible.onPressAction: root.play(index, false)
            Keys.onReturnPressed: root.play(index, false)
            Keys.onSpacePressed: root.play(index, false)

            // Halo suave bajo la tarjeta satélite enfocada (omitido en Plano).
            RectangularShadow {
                visible: !Theme.ambientFlat && opacity > 0.001
                anchors.fill: parent
                z: -1
                radius: card.radius
                blur: 28
                spread: 1
                color: card.isPlayingTrack ? Theme.accent : root.shade(0.62, 0.85)
                opacity: card.focused ? (Theme.isGrafito ? 0.22 : 0.46) : 0

                Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
            }

            Rectangle {
                anchors.fill: parent
                radius: card.radius
                color: "transparent"
                border.width: card.focused || card.isPlayingTrack ? 1.5 : 1
                border.color: card.isPlayingTrack ? Theme.accent
                            : card.focused ? root.shade(0.72, 0.72)
                            : Qt.rgba(1, 1, 1, 0.08)

                Behavior on border.color { ColorAnimation { duration: Theme.animFast } }
            }

            FocusRing {
                shown: card.activeFocus
                corner: card.radius
            }

            Cover {
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                width: 52
                height: 52
                radius: Theme.coverRadius(width)
                thumb: card.track.thumb
                pixels: 120
            }

            Column {
                x: 76
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 76 - 58
                spacing: 2

                Text {
                    width: parent.width
                    text: card.track.title
                    color: card.isPlayingTrack ? Theme.accent : Theme.text
                    font.pixelSize: Theme.fontBase
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    text: card.isPlayingTrack && Player.playing
                          ? "Sonando ahora"
                          : ("Nº " + (card.index + 1) + " · más escuchada")
                    color: Theme.textMuted
                    font.pixelSize: Theme.fontSmall
                    elide: Text.ElideRight
                }
            }

            // Botón de reproducir, redondo y del color de la foto (o acento si está sonando).
            Rectangle {
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                width: 40
                height: 40
                radius: height / 2
                color: card.isPlayingTrack ? Theme.accent : root.shade(0.42, 1)
                scale: !Theme.reducedMotion && card.focused ? 1.07 : 1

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
                    path: card.isPlayingTrack && Player.playing ? Theme.iconPause : Theme.iconPlay
                    filled: true
                    size: 16
                    color: card.isPlayingTrack ? Theme.ground : Theme.text
                }
            }

            HoverHandler {
                id: cardHover
                cursorShape: Qt.PointingHandCursor
                onHoveredChanged: {
                    if (hovered)
                        root.hoveredTrack = card.index
                    else if (root.hoveredTrack === card.index && !card.activeFocus)
                        root.hoveredTrack = -1
                }
            }

            TapHandler {
                acceptedButtons: Qt.RightButton
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: eventPoint => card.Window.window.openMenu(card.track, eventPoint.scenePosition)
            }

            TapHandler {
                id: cardTap
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: {
                    root.beat()
                    if (card.isPlayingTrack)
                        Player.toggle()
                    else
                        root.play(card.index, false)
                }
            }
        }
    }

    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.cy + root.ringOuter + 6
        width: Math.min(parent.width - 2 * Theme.margin, 720)
        spacing: 10
        opacity: Math.max(0, Math.min(1, root.entryProgress * (1 - root.scrollP * 0.95)))
        transform: Translate { y: Theme.reducedMotion ? 0 : (1 - root.entryProgress) * 10 }

        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: root.detail ? root.detail.title : ""
            color: Theme.text
            font.pixelSize: Theme.fontDisplay
            font.weight: Font.Bold
            font.letterSpacing: Theme.displaySpacing
            elide: Text.ElideRight
        }

        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            visible: text !== ""
            text: root.detail && root.detail.subtitle ? root.detail.subtitle : ""
            color: Theme.textMuted
            font.pixelSize: Theme.fontBody
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.artistHistory !== null
            spacing: 6

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                path: Theme.iconClock
                size: 14
                color: Theme.textFaint
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.artistHistory ? root.artistHistory.texto : ""
                color: sobreHistoria.hovered ? Theme.text : Theme.textFaint
                font.pixelSize: Theme.fontSmall
                font.features: ({ "tnum": 1 })
                font.underline: sobreHistoria.hovered
                Accessible.role: Accessible.Button
                Accessible.name: Theme.t("Tu historia con este artista")
                Accessible.onPressAction: abreHistoria()
                function abreHistoria() { root.Window.window.abreFicha("artist", { artist: root.detail.title, thumb: root.detail.thumb }) }
                HoverHandler { id: sobreHistoria; cursorShape: Qt.PointingHandCursor }
                TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; margin: 14; onTapped: parent.abreHistoria() }
            }
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 10

            PillButton {
                text: Theme.t("Reproducir")
                icon: Theme.iconPlay
                primary: true
                enabled: root.tracks.length > 0
                onClicked: {
                    root.beat()
                    root.play(0, false)
                }
            }

            PillButton {
                text: Theme.t("Aleatorio")
                icon: Theme.iconShuffle
                enabled: root.tracks.length > 0
                onClicked: {
                    root.beat()
                    root.play(0, true)
                }
            }

            // Sus discos nuevos salen en Álbumes, en «De tus artistas».
            PillButton {
                readonly property bool sigue: root.detail !== null && root.detail.seguido === true
                visible: Account.signedIn && root.detail !== null && (root.detail.canal || "") !== ""
                text: sigue ? Theme.t("Siguiendo") : Theme.t("Seguir")
                icon: sigue ? Theme.iconCheck : Theme.iconPlus
                onClicked: Library.seguirArtista(root.detail.canal, root.detail.title, !sigue)
            }
        }
    }
}
