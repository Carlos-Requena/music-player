import QtQuick
import QtQuick.Effects
import app.musicplayer

// Cápsula de «Vuelo» (ADR-33, ADR-37): el reproductor en una píldora centrada abajo. **Nada de lo que se
// ve cambia de sitio**: su ancho es fijo, los mandos están clavados en el centro de la ventana y las
// herramientas, siempre en su lugar, solo se avivan al acercar el ratón. Solo crece hacia arriba (la cola,
// el progreso de «Líquida»), con la fila de botones quieta. El progreso va en la línea de
// luz del borde de la ventana (`Horizonte`) o llenándola («Líquida», opción `reproductor`).
//
// Sin vidrio con desenfoque a propósito: lo que se mueve detrás obligaba a rehacerlo en cada
// fotograma. Ocupa toda la ventana, pero solo la píldora y lo que cuelga de ella reciben clics.
Item {
    id: root

    property bool lyricsOn: false
    // «Sonando» abierta: la carátula vive allí y aquí queda su disco.
    property bool sonando: false
    property color tint: Theme.neutralTint
    // Carátula en vuelo hacia aquí (la pinta `Viaje`).
    property bool esperaCaratula: false
    property bool cola: false

    signal expandRequested()
    signal lyricsToggled()
    // Con «Sonando» abierta la cola es su pestaña, no un panel encima.
    property bool colaVista: false
    signal colaRequested()
    signal miniRequested()

    readonly property alias caratula: disco
    readonly property alias cuerpo: cuerpo
    readonly property bool midiendo: horizonte.item !== null && horizonte.item.midiendo

    // Tras abrir «Sonando» con un clic el ratón sigue encima: con «Líquida» no se abre hasta que
    // salga y vuelva a entrar.
    property bool espera: false
    readonly property bool cerca: encima.hovered && !espera
    readonly property bool abierta: cerca || cola || volumenVisto || (sonando && !Theme.liquid)
    readonly property bool avisando: aviso !== ""
    property string aviso: ""

    onSonandoChanged: {
        espera = sonando && Theme.liquid && encima.hovered
        if (sonando)
            cola = false
    }

    // Aviso breve, en una pastilla sobre la cápsula.
    function avisar(texto) {
        aviso = texto
        quitaAviso.restart()
    }
    Timer { id: quitaAviso; interval: 2200; onTriggered: root.aviso = "" }

    // Hacia dónde cambió la canción (para el volteo y el texto).
    property int sentido: 1
    property int anterior: -1
    Connections {
        target: Player
        function onIndexChanged() {
            root.sentido = root.anterior >= 0 && Player.index < root.anterior ? -1 : 1
            root.anterior = Player.index
        }
    }

    MeGusta { id: gustar }

    // Canción siguiente, para «la siguiente asoma».
    readonly property var siguiente: Player.index >= 0 && Player.index + 1 < Catalog.queue.length ? Catalog.queue[Player.index + 1] : null
    // Al barajar también asoma un momento: con la cola cerrada no se veía que hubiera cambiado nada.
    property bool ensena: false
    Timer { id: quitaSiguiente; interval: 2600; onTriggered: root.ensena = false }
    Connections {
        target: Player
        function onBarajada() {
            root.ensena = !(root.sonando && root.colaVista)
            quitaSiguiente.restart()
        }
    }
    readonly property bool asoma: siguiente !== null && !cola && !avisando
        && (ensena || botonSiguiente.hovered || (Player.playing && Player.duration > 30 && (Player.duration - Player.position) / Player.velocidad < 12))

    // El artista deja sitio al verso que suena cuando nadie toca la cápsula.
    readonly property bool susurra: !abierta && !sonando && Player.playing && Catalog.lyrics.length > 0 && Player.position > 5
    readonly property string verso: {
        if (!susurra)
            return ""
        const at = Catalog.lineAt(Catalog.lyricsTime + 0.1)
        return at >= 0 ? Catalog.lyrics[at].text : ""
    }

    Loader {
        id: horizonte
        active: !Theme.liquid
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        sourceComponent: Horizonte {
            tint: root.tint
            evitaDesde: cuerpo.x
            evitaHasta: cuerpo.x + cuerpo.width
            evitaAlto: cuerpo.height + Theme.capsuleBottom
        }
    }

    // ---- La siguiente, asomando por detrás ----
    Rectangle {
        id: proxima
        x: cuerpo.x + cuerpo.width - width - 40
        y: cuerpo.y + 8 - (root.asoma ? height + 4 : 0)
        width: 268
        height: 62
        radius: Theme.radiusM
        color: Qt.tint(Theme.ground, Theme.controlActive)
        border.width: 1
        border.color: Theme.glassBorder
        opacity: root.asoma ? 1 : 0
        visible: opacity > 0.01
        Behavior on y { enabled: !Theme.reducedMotion; SpringAnimation { spring: Theme.springStiff; damping: Theme.springDamp; epsilon: 0.3 } }
        Behavior on opacity { NumberAnimation { duration: Theme.animFast } }

        Cover {
            id: miniProxima
            x: 7
            anchors.verticalCenter: parent.verticalCenter
            width: 48
            height: 48
            pixels: 120
            radius: Theme.radiusS
            load: proxima.visible
            thumb: root.siguiente ? root.siguiente.thumb : ""
        }
        Column {
            anchors.left: miniProxima.right
            anchors.leftMargin: 10
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            Text {
                // Sin mascota que lo cuente, el DJ firma aquí.
                readonly property bool firma: !Theme.mascotOn && root.siguiente !== null && root.siguiente.invitada !== undefined
                width: parent.width
                text: firma ? Theme.tf("La mete tu DJ · {0}", Dj.marca(root.siguiente.invitada)) : Theme.t("A continuación")
                color: firma ? Theme.accent : Theme.textMuted
                elide: Text.ElideRight
                font.pixelSize: Theme.fontLabel
            }
            Text {
                width: parent.width
                text: root.siguiente ? root.siguiente.title : ""
                color: Theme.text
                font.pixelSize: Theme.fontSmall
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
        }
    }

    RectangularShadow {
        anchors.fill: cuerpo
        offset.y: 14
        radius: cuerpo.radius
        blur: 44
        color: Theme.shadow
    }

    // ---- La píldora ----
    Rectangle {
        id: cuerpo
        readonly property real quiereAlto: root.cola ? Math.min(540, root.height - 140) : root.abierta && Theme.liquid ? 110 : Theme.capsuleHeight
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.height - Theme.capsuleBottom - height
        width: Math.min(root.width - 48, 776)
        height: quiereAlto
        radius: Math.min(Theme.capsuleHeight / 2, height / 2)
        color: Qt.tint(Theme.isLight ? Qt.rgba(1, 1, 1, 0.94) : Qt.tint(Theme.ground, Qt.rgba(1, 1, 1, 0.045)),
                       Qt.rgba(root.tint.r, root.tint.g, root.tint.b, Theme.isGrafito ? 0.03 : 0.12))
        border.width: 1
        border.color: Theme.glassBorder
        clip: true

        Behavior on height { enabled: !Theme.reducedMotion; SpringAnimation { spring: Theme.springStiff; damping: Theme.springDamp; epsilon: 0.4 } }

        HoverHandler {
            id: encima
            onHoveredChanged: if (!hovered) root.espera = false
        }
        // Pulsar fuera de los botones abre «Sonando» (o la cierra), y el clic no llega a lo de debajo.
        TapHandler {
            acceptedButtons: Qt.LeftButton
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: if (Player.title !== "" && !root.cola) root.expandRequested()
        }
        // Clic derecho: el menú de lo que suena.
        TapHandler {
            acceptedButtons: Qt.RightButton
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: punto => { if (!root.cola) cuerpo.Window.window.openPlayingMenu(punto.scenePosition) }
        }
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            onWheel: wheel => wheel.accepted = true
        }

        // «Líquida»: el relleno. El frente se mece mientras suena; en pausa, quieto.
        Loader {
            anchors.fill: parent
            anchors.margins: 1
            active: Theme.liquid
            sourceComponent: ShaderEffect {
                id: agua
                property real ancho: width
                property real alto: height
                property real radio: Math.max(0, cuerpo.radius - 1)
                property real avance: Player.duration > 0 ? Math.min(1, Player.position / Player.duration) : 0
                property real tiempo: 0
                property real oleaje: Player.playing && !Theme.reducedMotion ? 1 : 0
                property color color1: Theme.isGrafito ? Theme.controlActive : Theme.glow(root.tint)
                property color color2: Qt.darker(color1, 1.5)
                Behavior on oleaje { NumberAnimation { duration: Theme.animSheet * 2 } }
                fragmentShader: "qrc:/qt/qml/app/musicplayer/shaders/liquida.frag.qsb"
                Timer {
                    // 12 Hz: el oleaje es lento y cada paso repinta la ventana.
                    interval: 80
                    repeat: true
                    running: root.visible && agua.oleaje > 0.01
                    onTriggered: agua.tiempo += 0.08
                }
            }
        }

        // ---- Cola, creciendo hacia arriba ----
        Loader {
            id: colaLoader
            anchors.horizontalCenter: parent.horizontalCenter
            y: 14
            width: Math.min(720, parent.width - 28)
            height: Math.max(0, cuerpo.height - Theme.capsuleHeight - (Theme.liquid ? 42 : 0) - 14)
            active: root.cola || opacity > 0.01
            opacity: root.cola ? 1 : 0
            visible: height > 40
            Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
            sourceComponent: QueueList { followTop: false }
        }

        // ---- Buscar un punto en «Líquida» (abierta) ----
        Item {
            id: busca
            x: 26
            width: parent.width - 52
            height: 34
            y: cuerpo.height - Theme.capsuleHeight - height
            opacity: Theme.liquid && root.abierta ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
            Cifras { anchors.verticalCenter: parent.verticalCenter; text: Theme.mmss(Player.position); color: Theme.text }
            Cifras { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: Theme.mmss(Player.duration); color: Theme.text }
            MouseArea {
                id: zonaBusca
                x: -busca.x
                width: cuerpo.width
                height: parent.height
                enabled: Player.duration > 0 && Theme.liquid && root.abierta
                hoverEnabled: true
                preventStealing: true
                cursorShape: Qt.PointingHandCursor
                readonly property real u: Math.max(0, Math.min(0.999, mouseX / Math.max(1, width)))
                onPressed: Player.seek(u * Player.duration)
                onPositionChanged: if (pressed) Player.seek(u * Player.duration)
            }
        }

        // ---- La fila: la canción, los mandos y las herramientas ----
        Item {
            id: fila
            x: 8
            width: parent.width - 16
            height: 52
            y: cuerpo.height - height - 8

            // ---- La canción ----
            // Con «Sonando» abierta la carátula está allí; aquí queda el disco, con su color. Así el nombre
            // nunca se queda solo y la píldora es la misma en toda la app.
            Vinilo {
                anchors.fill: disco
                tint: root.tint
                gira: sobreCancion.hovered && Player.playing
                visible: Player.title !== "" && disco.opacity < 1
            }
            CaratulaGiro {
                id: disco
                width: 52
                height: 52
                radius: height / 2
                thumb: Player.thumb
                sentido: root.sentido
                quieta: root.esperaCaratula
                opacity: root.sonando || root.esperaCaratula ? 0 : 1
                visible: Player.title !== ""
            }

            Item {
                id: textos
                anchors.left: parent.left
                anchors.leftMargin: Player.title !== "" ? disco.width + 10 : 14
                anchors.right: mandos.left
                anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                // Sin nada debajo (una canción sin artista), el nombre va en el centro del alto.
                height: titulo.height + (segunda.text !== "" || tiempos.visto ? segunda.height + 1 : 0)
                Behavior on height { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }

                TextoVivo {
                    id: titulo
                    width: parent.width
                    text: Player.title !== "" ? Player.title : Theme.t("Nada sonando")
                    weight: Font.DemiBold
                    sentido: root.sentido
                    // Un nombre largo se recorre al pasar el ratón.
                    recorre: sobreCancion.hovered
                }
                // El artista (o el verso, o el error) y, con el ratón cerca, por dónde va la canción.
                TextoVivo {
                    id: segunda
                    anchors.bottom: parent.bottom
                    width: parent.width
                    opacity: tiempos.visto ? 0 : 1
                    text: Player.error !== "" ? Player.error : Player.loading ? Theme.t("Cargando…")
                        : root.verso !== "" ? root.verso : Player.artist
                    color: Player.error !== "" ? Theme.error : Theme.textMuted
                    pixelSize: Theme.fontSmall
                    sentido: root.sentido
                    Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
                }
                Cifras {
                    id: tiempos
                    readonly property bool visto: root.cerca && !Theme.liquid && Player.duration > 0 && Player.error === "" && !Player.loading
                    anchors.bottom: parent.bottom
                    text: Theme.mmss(Player.position) + " / " + Theme.mmss(Player.duration)
                    opacity: visto ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
                }
            }
            Item {
                anchors.left: parent.left
                anchors.right: mandos.left
                height: parent.height
                HoverHandler { id: sobreCancion }
            }

            HoverHandler { enabled: Player.title !== ""; cursorShape: Qt.PointingHandCursor }

            // ---- Los mandos, en el centro exacto: tres botones a cada lado de la pausa ----
            // Lo que cae entre dos botones no abre «Sonando»: fallar por poco no hace nada.
            Item {
                id: mandos
                anchors.horizontalCenter: parent.horizontalCenter
                width: filaMandos.width
                height: parent.height
                TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds }

                Row {
                    id: filaMandos
                    height: parent.height
                    spacing: 2

                    IconButton {
                        id: corazon
                        anchors.verticalCenter: parent.verticalCenter
                        // Apagado y no quitado: guarda su sitio, y con él el centro.
                        enabled: Catalog.currentVideoId !== ""
                        opacity: enabled ? 1 : 0
                        property real late: 1
                        // Destello: nueve rayas del prisma, una sola vez.
                        property real chispa: 1
                        icon: Theme.iconHeart
                        filled: gustar.liked
                        foreground: gustar.liked ? (Theme.prismOn ? Theme.prismHeart : Theme.accent) : Theme.textMuted
                        label: gustar.liked ? Theme.t("Quitar «Me gusta»") : Theme.t("Me gusta")
                        transform: Scale { origin.x: 22; origin.y: 22; xScale: corazon.late; yScale: corazon.late }
                        onClicked: {
                            const dar = !gustar.liked
                            gustar.like()
                            if (dar && !Theme.reducedMotion)
                                fiesta.restart()
                        }
                        ParallelAnimation {
                            id: fiesta
                            SequentialAnimation {
                                PropertyAction { target: corazon; property: "late"; value: 0.6 }
                                SpringAnimation { target: corazon; property: "late"; to: 1; spring: 5; damping: 0.16; epsilon: 0.005 }
                            }
                            NumberAnimation { target: corazon; property: "chispa"; from: 0; to: 1; duration: 520; easing.type: Easing.OutCubic }
                        }
                        Repeater {
                            model: corazon.chispa < 1 ? 9 : 0
                            Rectangle {
                                required property int index
                                x: 21
                                y: 17
                                width: 3
                                height: 9
                                radius: width / 2
                                color: Theme.prismAt(index / 8)
                                opacity: corazon.chispa < 0.35 ? corazon.chispa / 0.35 : (1 - corazon.chispa) / 0.65
                                transform: [Translate { y: -7 - 16 * corazon.chispa }, Rotation { origin.x: 1.5; origin.y: 4.5; angle: index * 40 }]
                            }
                        }
                    }
                    Tenue {
                        activo: Catalog.queue.length > 2
                        IconButton {
                            icon: Theme.iconShuffle
                            iconSize: 18
                            foreground: Theme.textMuted
                            label: Theme.t("Barajar la cola")
                            onClicked: if (Catalog.queue.length > 2) Player.shuffleQueue()
                        }
                    }
                    IconButton { anchors.verticalCenter: parent.verticalCenter; icon: Theme.iconPrevious; filled: true; iconSize: 18; label: Theme.t("Anterior"); onClicked: Player.previous() }
                    BotonPlay {
                        anchors.verticalCenter: parent.verticalCenter
                        onClicked: Player.toggle()
                    }
                    IconButton {
                        id: botonSiguiente
                        readonly property bool hovered: sobreSiguiente.hovered
                        anchors.verticalCenter: parent.verticalCenter
                        icon: Theme.iconNext
                        filled: true
                        iconSize: 18
                        label: Theme.t("Siguiente")
                        onClicked: Player.next()
                        HoverHandler { id: sobreSiguiente }
                    }
                    Tenue {
                        puesto: Player.repetir || Player.repetirUna
                        IconButton {
                            icon: Player.repetirUna ? Theme.iconRepeatOne : Theme.iconRepeat
                            iconSize: 18
                            foreground: Player.repetir || Player.repetirUna ? Theme.accent : Theme.textMuted
                            label: Player.repetirUna ? Theme.t("Repetir esta canción (pulsa para desactivar)")
                                 : Player.repetir ? Theme.t("Repetir la cola (pulsa para repetir solo esta canción)")
                                 : Theme.t("Repetir")
                            onClicked: Player.cycleRepeat()
                        }
                    }
                    // Con minutos puestos, los enseña en lugar de la luna: así no cambia de ancho.
                    Tenue {
                        puesto: Player.temporizador !== ""
                        IconButton {
                            id: luna
                            readonly property bool cuenta: Player.temporizadorResta > 0
                            icon: cuenta ? "" : Theme.iconMoon
                            iconSize: 18
                            solid: Player.temporizador !== ""
                            foreground: solid ? Theme.accent : Theme.textMuted
                            label: cuenta ? Theme.tf("Temporizador · {0} min", Player.temporizadorResta) : Theme.t("Temporizador de apagado")
                            onClicked: cuerpo.Window.window.openTimerMenu(luna)
                            Text {
                                visible: luna.cuenta
                                anchors.centerIn: parent
                                text: Player.temporizadorResta
                                color: Theme.accent
                                font.pixelSize: Theme.fontSmall
                                font.weight: Font.DemiBold
                                font.features: ({ "tnum": 1 })
                            }
                        }
                    }
                }
            }

            // ---- Las herramientas ----
            // Tenue en reposo y viva con el ratón cerca, o siempre si hay algo puesto que conviene saber.
            component Tenue: Item {
                property bool puesto: false
                property bool activo: true
                default property alias contenido: dentro.data
                anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                width: dentro.childrenRect.width
                height: Theme.hit
                opacity: !activo ? 0.22 : puesto || root.abierta || dentro.activeFocus ? 1 : 0.42
                Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
                FocusScope { id: dentro; width: parent.width; height: parent.height }
            }

            Row {
                id: herramientas
                anchors.right: parent.right
                anchors.rightMargin: 8
                height: parent.height

                Tenue {
                    puesto: root.cola || root.sonando && root.colaVista
                    IconButton { icon: Theme.iconQueue; solid: root.cola || root.sonando && root.colaVista; label: Theme.t("Cola"); onClicked: root.sonando ? root.colaRequested() : root.cola = !root.cola }
                }
                Tenue {
                    IconButton { icon: Theme.iconLyrics; solid: root.lyricsOn && !(root.sonando && root.colaVista); label: Theme.t("Panel de letra y cola"); onClicked: root.lyricsToggled() }
                }
                Tenue {
                    IconButton { icon: Theme.iconMini; label: Theme.t("Mini reproductor"); onClicked: root.miniRequested() }
                }
                Tenue {
                    puesto: Player.mudo || root.volumenVisto
                    IconButton {
                        id: altavoz
                        icon: Player.mudo ? Theme.iconMute : Theme.iconVolume
                        iconSize: 18
                        foreground: Player.mudo ? Theme.accent : Theme.textMuted
                        label: Player.mudo ? Theme.t("Devolver el sonido") : Theme.t("Silenciar")
                        // Encima sale la barra de volumen.
                        conRotulo: false
                        onClicked: Player.alternarMudo()
                        HoverHandler { id: sobreAltavoz }
                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.NoButton
                            onWheel: wheel => volumen.mueve(wheel.angleDelta.y > 0 ? 0.04 : -0.04)
                        }
                    }
                }
            }
        }
    }

    // ---- El volumen, sobre el altavoz: sale al acercarse a él y no mueve nada ----
    readonly property bool quiereVolumen: sobreAltavoz.hovered || sobreVolumen.hovered || volumen.pressed || volumen.activeFocus || altavoz.activeFocus
    property bool volumenVisto: false
    onQuiereVolumenChanged: {
        if (quiereVolumen) {
            quitaVolumen.stop()
            volumenVisto = true
        } else {
            quitaVolumen.restart()
        }
    }
    // Lo que se tarda en ir del altavoz a la barra.
    Timer { id: quitaVolumen; interval: 280; onTriggered: root.volumenVisto = false }

    Rectangle {
        // Sobre el altavoz, sin salirse de la píldora.
        x: cuerpo.x + cuerpo.width - width - 8
        y: cuerpo.y + cuerpo.height - Theme.capsuleHeight - height - 6 + (root.volumenVisto || Theme.reducedMotion ? 0 : 6)
        z: 1
        width: 190
        height: Theme.hit
        radius: height / 2
        color: cuerpo.color
        border.width: 1
        border.color: Theme.glassBorder
        opacity: root.volumenVisto ? 1 : 0
        visible: opacity > 0.01
        Behavior on y { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
        HoverHandler { id: sobreVolumen }
        TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds }

        VolumenElastico {
            id: volumen
            x: 18
            width: 116
            opacity: Player.mudo ? 0.4 : 1
            function mueve(cuanto) { Player.changeVolume(Math.max(0, Math.min(1, value + cuanto)) * 100) }
            onMoved: value => Player.changeVolume(value * 100)
        }
        Text {
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            text: Math.round(Player.volume)
            opacity: volumen.opacity
            color: Theme.textMuted
            font.pixelSize: Theme.fontSmall
            font.features: ({ "tnum": 1 })
        }
    }

    // ---- Aviso, en una pastilla sobre la cápsula: nunca encima de los mandos ----
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        y: cuerpo.y - height - 10 + (root.avisando || Theme.reducedMotion ? 0 : 8)
        width: contenidoAviso.width + 40
        height: 44
        radius: height / 2
        color: Qt.tint(Theme.ground, Theme.controlActive)
        border.width: 1
        border.color: Theme.glassBorder
        opacity: root.avisando ? 1 : 0
        visible: opacity > 0.01
        Behavior on y { enabled: !Theme.reducedMotion; SpringAnimation { spring: Theme.springStiff; damping: Theme.springDamp; epsilon: 0.3 } }
        Behavior on opacity { NumberAnimation { duration: Theme.animFast } }

        Row {
            id: contenidoAviso
            anchors.centerIn: parent
            spacing: 10
            Icon {
                anchors.verticalCenter: parent.verticalCenter
                path: Theme.iconCheck
                size: 18
                color: Theme.text
            }
            Text {
                id: textoAviso
                anchors.verticalCenter: parent.verticalCenter
                // Se queda mientras la pastilla se desvanece.
                property string ultimo: ""
                text: ultimo
                color: Theme.text
                font.pixelSize: Theme.fontBase
                font.weight: Font.DemiBold
                width: Math.min(implicitWidth, root.width - 120)
                elide: Text.ElideRight
                Connections {
                    target: root
                    function onAvisoChanged() { if (root.aviso !== "") textoAviso.ultimo = root.aviso }
                }
            }
        }
    }

    BurbujaTiempo {
        visto: Theme.liquid && root.abierta && (zonaBusca.containsMouse || zonaBusca.pressed)
        segundos: zonaBusca.u * Player.duration
        centro: cuerpo.x + zonaBusca.mouseX
        base: cuerpo.y - 6
    }
}
