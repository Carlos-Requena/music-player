import QtQuick
import QtQuick.Effects
import app.musicplayer

// Barra de reproducción flotante, en uno de tres estilos (opción `barra`, `Theme.barStyle`):
// - «islas»: tres islas de vidrio sueltas (lo que suena, controles con la posición, extras).
// - «clasica»: una barra; los botones con la posición debajo, en el centro.
// - «compacta»: una barra baja; la posición es una línea fina en el borde de arriba y el tiempo
//   va en texto junto a los extras.
// Las piezas (carátula y títulos, «Me gusta», botones, extras) son las mismas en los tres.
Item {
    id: root

    property bool lyricsOn: true
    property Item backdrop: null
    // Tinte dominante de la pista actual (`playingProbe.tint`), con transición cromática suave.
    property color tint: Theme.neutralTint
    Behavior on tint {
        enabled: !Theme.reducedMotion
        ColorAnimation { duration: Theme.animColor; easing.type: Easing.OutCubic }
    }
    readonly property color trackAccent: Theme.isGrafito ? Theme.accent : Theme.glow(tint)
    readonly property real tintStrength: Player.title !== "" && !Theme.ambientFlat
        ? (Theme.isGrafito ? 0.06 : Theme.isNeon ? 0.20 : 0.14)
        : 0
    signal lyricsToggled()
    signal miniRequested()
    // Pulsar en cualquier sitio de la barra que no sea un control abre la pantalla «Sonando».
    signal expandRequested()

    // «Me gusta» de lo que suena: lo que se acaba de dar o quitar (aquí o con la mascota) manda
    // sobre la sección «Me gusta», que tarda en volver a pedirse.
    property var likeOverride: ({ id: "", gusta: false })
    readonly property bool liked: {
        const id = Catalog.currentVideoId
        if (id === "")
            return false
        if (id === likeOverride.id)
            return likeOverride.gusta
        for (const zona of Catalog.megusta)
            for (const item of zona.items)
                if (item.videoId === id)
                    return true
        return false
    }

    // Pulsar el corazón da «Me gusta» en la cuenta; pulsarlo otra vez lo quita. Mientras va la
    // petición no se aceptan más clics: dos peticiones a la vez podrían llegar en desorden y dejar
    // la cuenta al revés que el corazón.
    property string likePending: ""
    function like() {
        const id = Catalog.currentVideoId
        if (id === "" || likePending === id)
            return
        const gusta = !liked
        likePending = id
        likeOverride = { id: id, gusta: gusta }
        Library.like(id, Player.title, gusta)
    }

    // El aviso del resultado lo muestra el menú contextual; aquí se apunta el nuevo estado o, si
    // falla, se vuelve al de antes.
    Connections {
        target: Library
        function onGustado(mensaje, error, videoId, gusta) {
            if (root.likePending === videoId)
                root.likePending = ""
            if (!error)
                root.likeOverride = { id: videoId, gusta: gusta }
            else if (root.likeOverride.id === videoId && root.likeOverride.gusta === gusta)
                root.likeOverride = { id: "", gusta: false }
        }
    }

    Loader {
        anchors.fill: parent
        sourceComponent: Theme.barStyle === "clasica" ? classic
                       : Theme.barStyle === "compacta" ? compact : islands
    }

    // ---------------------------------------------------------------- Piezas comunes

    // Pulsar fuera de los controles abre «Sonando» (los controles se quedan su clic).
    component ExpandTap: TapHandler {
        enabled: Player.title !== ""
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: root.expandRequested()
    }

    // Carátula, título y artista, y el corazón de «Me gusta». `natural` es el ancho que pide.
    component NowPlaying: Item {
        id: now
        property real coverSize: 46
        // En Islas, redonda: concéntrica con su píldora. En Clásica y Compacta, la de la opción
        // `esquinas`.
        property real coverRadius: coverSize / 2
        readonly property real natural: coverSize + 12 + Math.min(180, Math.max(titleText.implicitWidth, artistText.implicitWidth)) + 6 + Theme.hit

        height: parent ? parent.height : 0

        HoverHandler {
            enabled: Player.title !== ""
            cursorShape: Qt.PointingHandCursor
        }
        Accessible.role: Accessible.Button
        Accessible.name: Theme.t("Abrir la pantalla Sonando")

        Cover {
            id: cover
            anchors.verticalCenter: parent.verticalCenter
            width: now.coverSize
            height: now.coverSize
            radius: now.coverRadius
            thumb: Player.thumb
            pixels: 120
        }

        // S20: saludo prismático de 300 ms alrededor de la carátula al empezar otra canción.
        Prisma {
            id: greet
            anchors.centerIn: cover
            width: cover.width + 8
            height: cover.height + 8
            radius: now.coverRadius + 4
            lineWidth: 2
            conical: true
            opacity: 0
            visible: opacity > 0.001
        }
        SequentialAnimation {
            id: greetAnim
            NumberAnimation { target: greet; property: "opacity"; to: 1; duration: 100; easing.type: Easing.OutQuad }
            NumberAnimation { target: greet; property: "opacity"; to: 0; duration: 200; easing.type: Easing.InQuad }
        }
        Connections {
            target: Player
            enabled: now.visible && Theme.prismOn && !Theme.reducedMotion
            function onTitleChanged() {
                if (Player.title !== "")
                    greetAnim.restart()
            }
        }

        Column {
            id: trackMeta
            anchors.left: cover.right
            anchors.leftMargin: 12
            anchors.right: heart.left
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            spacing: 1
            transform: Translate { id: metaShift; y: 0 }

            Connections {
                target: Player
                function onTitleChanged() {
                    if (Theme.reducedMotion || Player.title === "") {
                        metaAnim.stop()
                        trackMeta.opacity = 1
                        metaShift.y = 0
                        return
                    }
                    metaAnim.restart()
                }
            }

            ParallelAnimation {
                id: metaAnim
                NumberAnimation {
                    target: trackMeta
                    property: "opacity"
                    from: 0.4
                    to: 1
                    duration: Theme.animPress
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.easeOutCurve
                }
                NumberAnimation {
                    target: metaShift
                    property: "y"
                    from: 5
                    to: 0
                    duration: Theme.animPress
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.easeOutCurve
                }
            }

            Text {
                id: titleText
                width: parent.width
                text: Player.title !== "" ? Player.title : Theme.t("Nada sonando")
                color: Theme.text
                font.pixelSize: Theme.fontBase
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            Text {
                id: artistText
                width: parent.width
                text: Player.error !== "" ? Player.error : (Player.loading ? Theme.t("Cargando…") : Player.artist)
                color: Player.error !== "" ? Theme.error : Theme.textMuted
                font.pixelSize: Theme.fontSmall
                elide: Text.ElideRight
            }
        }

        IconButton {
            id: heart
            property real pulseScale: 1
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            visible: Catalog.currentVideoId !== ""
            icon: Theme.iconHeart
            iconSize: 20
            filled: root.liked
            foreground: root.liked ? (Theme.prismOn ? Theme.prismHeart : Theme.accent) : Theme.textMuted
            label: root.liked ? Theme.t("Quitar «Me gusta»") : Theme.t("Me gusta")
            transform: Scale {
                origin.x: heart.width / 2
                origin.y: heart.height / 2
                xScale: heart.pulseScale
                yScale: heart.pulseScale
            }
            // Destello prismático detrás del corazón al dar «Me gusta» (solo con `Theme.prismOn`):
            // un círculo con el degradado de la llama que aparece y se apaga con el latido. En
            // reposo está a 0 y no se pinta.
            Rectangle {
                id: heartFlash
                z: -1
                anchors.centerIn: parent
                width: 30
                height: 30
                radius: width / 2
                rotation: -35
                gradient: Theme.prismGradient
                opacity: 0
                visible: opacity > 0.001
            }
            // Micro-latido único (240 ms) al activar «Me gusta»; omitido en movimiento reducido.
            SequentialAnimation {
                id: heartFlashAnim
                NumberAnimation { target: heartFlash; property: "opacity"; to: 0.55; duration: Theme.animPress; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOutCurve }
                NumberAnimation { target: heartFlash; property: "opacity"; to: 0; duration: Theme.animSheet; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOutCurve }
            }
            SequentialAnimation {
                id: heartPulse
                NumberAnimation {
                    target: heart
                    property: "pulseScale"
                    to: 1.22
                    duration: 110
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.easeOutCurve
                }
                NumberAnimation {
                    target: heart
                    property: "pulseScale"
                    to: 1.0
                    duration: 130
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.easeOutCurve
                }
            }
            onClicked: {
                const willLike = !root.liked
                root.like()
                if (willLike && !Theme.reducedMotion) {
                    heartPulse.restart()
                    if (Theme.prismOn)
                        heartFlashAnim.restart()
                }
            }
        }
    }

    component PreviousButton: IconButton {
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        icon: Theme.iconPrevious
        label: Theme.t("Anterior")
        filled: true
        iconSize: 18
        onClicked: Player.previous()
    }

    component NextButton: IconButton {
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        icon: Theme.iconNext
        label: Theme.t("Siguiente")
        filled: true
        iconSize: 18
        onClicked: Player.next()
    }

    component PlayButton: IconButton {
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        width: 46
        height: 46
        icon: Player.playing ? Theme.iconPause : Theme.iconPlay
        label: Player.playing ? Theme.t("Pausa") : Theme.t("Reproducir")
        filled: true
        active: true
        onClicked: Player.toggle()

        // Late mientras la pista se está resolviendo.
        SequentialAnimation on opacity {
            running: Player.loading && !Theme.reducedMotion
            loops: Animation.Infinite
            alwaysRunToEnd: true
            NumberAnimation { to: 0.45; duration: 500; easing.type: Easing.InOutSine }
            NumberAnimation { to: 1; duration: 500; easing.type: Easing.InOutSine }
        }
    }

    // Aleatorio: baraja lo que queda de la cola detrás de la que suena.
    component ShuffleButton: IconButton {
        readonly property bool usable: Player.index + 2 < Catalog.queue.length
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        icon: Theme.iconShuffle
        label: Theme.t("Barajar lo que queda de la cola")
        iconSize: 18
        foreground: Theme.textMuted
        opacity: usable ? 1 : 0.4
        onClicked: if (usable) Player.shuffleQueue()
    }

    component RepeatButton: IconButton {
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        icon: Player.repetirUna ? Theme.iconRepeatOne : Theme.iconRepeat
        label: Player.repetirUna ? Theme.t("Repetir esta canción (pulsa para desactivar)")
             : Player.repetir ? Theme.t("Repetir la cola (pulsa para repetir solo esta canción)")
             : Theme.t("Repetir")
        iconSize: 18
        foreground: Player.repetir || Player.repetirUna ? Theme.accent : Theme.textMuted
        onClicked: Player.cycleRepeat()
    }

    // Aleatorio, anterior, reproducir, siguiente y repetir (clásica y compacta).
    component Transport: Row {
        spacing: 6
        ShuffleButton {}
        PreviousButton {}
        PlayButton {}
        NextButton {}
        RepeatButton {}
    }

    component Time: Text {
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        width: 38
        color: Theme.textMuted
        font.pixelSize: Theme.fontSmall
        font.features: { "tnum": 1 }
    }

    // Tiempo, deslizador de la posición y duración.
    component Seek: Row {
        height: 20
        spacing: 10

        Time {
            horizontalAlignment: Text.AlignRight
            text: Theme.mmss(Player.position)
        }

        Slider {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 2 * (38 + 10)
            label: Theme.t("Posición")
            fill: Theme.text
            // Lo escuchado, con el prisma de la llama si está activado (quieto).
            prism: Theme.prismOn
            value: Player.duration > 0 ? Player.position / Player.duration : 0
            onMoved: value => Player.seek(value * Player.duration)
        }

        Time {
            text: Theme.mmss(Player.duration)
        }
    }

    // Mini reproductor, panel de letra y cola, y volumen.
    component Extras: Row {
        spacing: 6

        IconButton {
            anchors.verticalCenter: parent.verticalCenter
            icon: Theme.iconMini
            label: Theme.t("Mini reproductor")
            onClicked: root.miniRequested()
        }

        IconButton {
            anchors.verticalCenter: parent.verticalCenter
            icon: Theme.iconLyrics
            label: Theme.t("Panel de letra y cola")
            solid: root.lyricsOn
            onClicked: root.lyricsToggled()
        }

        Icon {
            anchors.verticalCenter: parent.verticalCenter
            path: Theme.iconVolume
            color: Theme.textMuted
        }

        Slider {
            anchors.verticalCenter: parent.verticalCenter
            width: 104
            label: Theme.t("Volumen")
            fill: Theme.text
            // M6: el volumen, con el prisma como el progreso.
            prism: Theme.prismOn
            value: Player.volume / 100
            onMoved: value => Player.changeVolume(value * 100)
        }
    }

    // ---------------------------------------------------------------- Islas

    Component {
        id: islands

        Item {
            id: bar
            readonly property int islandGap: Theme.gap

            // Un solo desenfoque para las tres islas: se captura la franja de la barra y se
            // recorta con su forma. Con un desenfoque por isla costaba ~6 MB más.
            ShaderEffectSource {
                id: grab
                anchors.fill: parent
                visible: false
                live: bar.visible && Theme.blur
                sourceItem: root.backdrop
                // A media resolución, como `Glass`.
                textureSize: Qt.size(Math.max(1, Math.ceil(width * Screen.devicePixelRatio / 2)),
                                     Math.max(1, Math.ceil(height * Screen.devicePixelRatio / 2)))
                sourceRect: {
                    if (!root.backdrop)
                        return Qt.rect(0, 0, 0, 0)
                    // Dependencias explícitas: mapToItem no es reactivo por sí solo.
                    void (root.x + root.y + root.width + root.height + root.backdrop.x + root.backdrop.y + root.backdrop.width + root.backdrop.height)
                    const origin = bar.mapToItem(root.backdrop, 0, 0)
                    return Qt.rect(origin.x, origin.y, bar.width, bar.height)
                }
            }

            Item {
                id: shapes
                anchors.fill: parent
                visible: false
                layer.enabled: true

                Repeater {
                    model: [left, middle, right]

                    Rectangle {
                        required property Item modelData
                        x: modelData.x
                        width: modelData.width
                        height: shapes.height
                        radius: height / 2
                        color: "black"
                    }
                }
            }

            MultiEffect {
                anchors.fill: parent
                visible: root.backdrop !== null && Theme.blur
                source: grab
                blurEnabled: true
                blur: 1
                blurMax: 48
                saturation: 0.25
                maskEnabled: true
                maskSource: shapes
            }

            // Isla: solo el tinte y el borde del vidrio (el desenfoque va debajo, común).
            component Island: Glass {
                height: bar.height
                radius: height / 2
                tint: Theme.glassStrong
                ExpandTap {}
            }

            Island {
                id: left
                width: Math.min(320, 9 + now.natural + 8)

                // Reflejo cromático sutil de la pista actual en la isla izquierda.
                Rectangle {
                    anchors.fill: parent
                    radius: left.radius
                    visible: root.tintStrength > 0
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: Qt.rgba(root.trackAccent.r, root.trackAccent.g, root.trackAccent.b, root.tintStrength) }
                        GradientStop { position: 0.72; color: "transparent" }
                    }
                    border.width: 1
                    border.color: Qt.rgba(root.trackAccent.r, root.trackAccent.g, root.trackAccent.b, root.tintStrength * 1.8)
                }

                NowPlaying {
                    id: now
                    x: 9
                    width: parent.width - 9 - 8
                }
            }

            Island {
                id: middle
                // Centrada en la ventana mientras quepa entre las otras dos; si no, ocupa el hueco.
                readonly property real room: bar.width - 2 * Math.max(left.width, right.width) - 2 * bar.islandGap
                readonly property real between: bar.width - left.width - right.width - 2 * bar.islandGap
                width: room >= 420 ? Math.min(760, room) : between
                x: room >= 420 ? (bar.width - width) / 2 : left.width + bar.islandGap

                Row {
                    id: buttons
                    x: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    PreviousButton {}
                    PlayButton {}
                    NextButton {}
                }

                Seek {
                    anchors.left: buttons.right
                    anchors.leftMargin: 10
                    anchors.right: modes.left
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                }

                Row {
                    id: modes
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    ShuffleButton {}
                    RepeatButton {}
                }
            }

            Island {
                id: right
                anchors.right: parent.right
                width: extras.implicitWidth + 30

                Extras {
                    id: extras
                    x: 10
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }
    }

    // ---------------------------------------------------------------- Clásica

    Component {
        id: classic

        Glass {
            id: bar
            tint: Theme.glassStrong
            radius: Theme.radiusL
            backdrop: root.backdrop

            ExpandTap {}

            // Reflejo cromático sutil de la pista actual en el extremo izquierdo de la barra.
            Rectangle {
                anchors.fill: parent
                radius: bar.radius
                visible: root.tintStrength > 0
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Qt.rgba(root.trackAccent.r, root.trackAccent.g, root.trackAccent.b, root.tintStrength * 0.85) }
                    GradientStop { position: 0.36; color: "transparent" }
                }
            }

            NowPlaying {
                id: now
                x: 14
                width: Math.min(300, now.natural)
                coverSize: 56
                coverRadius: Theme.coverRadius(coverSize)
            }

            // Botones y posición centrados en la barra, siempre en el mismo sitio: el margen de
            // los dos lados es el mismo y se calcula con el ancho máximo de lo que suena (300),
            // no con el de su título, para que la zona central no se mueva al cambiar de canción.
            Column {
                readonly property real side: Math.max(now.x + 300, bar.width - extras.x) + 20
                x: side
                width: Math.max(0, bar.width - 2 * side)
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                Transport {
                    anchors.horizontalCenter: parent.horizontalCenter
                }

                Seek {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(parent.width, 600)
                }
            }

            Extras {
                id: extras
                anchors.right: parent.right
                anchors.rightMargin: 18
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    // ---------------------------------------------------------------- Compacta

    Component {
        id: compact

        Glass {
            id: bar
            tint: Theme.glassStrong
            radius: Theme.radiusL
            backdrop: root.backdrop

            ExpandTap {}

            Rectangle {
                anchors.fill: parent
                radius: bar.radius
                visible: root.tintStrength > 0
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Qt.rgba(root.trackAccent.r, root.trackAccent.g, root.trackAccent.b, root.tintStrength * 0.85) }
                    GradientStop { position: 0.34; color: "transparent" }
                }
            }

            // Posición: una línea fina en el borde de arriba, del color de acento. Se puede
            // pulsar o arrastrar (la zona sensible es más alta que la línea) y, con el foco,
            // las flechas mueven 5 s.
            Item {
                id: progress
                x: bar.radius
                width: bar.width - 2 * bar.radius
                height: 12
                activeFocusOnTab: true

                // En píxeles enteros: sin avanzar un píxel no se redibuja (ver `Slider.drawn`).
                readonly property real ratio: Player.duration > 0 && width > 0
                    ? Math.round(Math.min(1, Player.position / Player.duration) * width) / width : 0

                Accessible.role: Accessible.Slider
                Accessible.name: Theme.t("Posición")
                Keys.onLeftPressed: Player.seek(Math.max(0, Player.position - 5))
                Keys.onRightPressed: Player.seek(Math.min(Player.duration, Player.position + 5))

                Rectangle {
                    y: 1
                    width: parent.width
                    height: progressArea.containsMouse || progressArea.pressed || progress.activeFocus ? 5 : 3
                    radius: height / 2
                    color: Theme.control

                    Behavior on height {
                        enabled: !Theme.reducedMotion
                        NumberAnimation {
                            duration: Theme.animPress
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Theme.easeOutCurve
                        }
                    }

                    Rectangle {
                        width: parent.width * progress.ratio
                        height: parent.height
                        radius: height / 2
                        color: Theme.accent
                        gradient: Theme.prismOn ? Theme.prismGradient : null
                    }
                }

                MouseArea {
                    id: progressArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor

                    function report(mouse) {
                        if (Player.duration > 0)
                            Player.seek(Math.max(0, Math.min(1, mouse.x / width)) * Player.duration)
                    }

                    onPressed: mouse => report(mouse)
                    onPositionChanged: mouse => { if (pressed) report(mouse) }
                }
            }

            NowPlaying {
                id: now
                x: 10
                width: Math.min(300, now.natural)
                coverSize: 46
                coverRadius: Theme.coverRadius(coverSize)
            }

            Transport {
                id: transport
                anchors.verticalCenter: parent.verticalCenter
                // Centrado en la barra mientras no pise lo de los lados.
                x: Math.max(now.x + now.width + 8, Math.min((bar.width - width) / 2, side.x - width - 8))
            }

            Row {
                id: side
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                spacing: 14

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Theme.mmss(Player.position) + " / " + Theme.mmss(Player.duration)
                    color: Theme.textMuted
                    font.pixelSize: Theme.fontSmall
                    font.features: { "tnum": 1 }
                }

                Extras {
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }
    }
}
