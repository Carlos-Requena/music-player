import QtQuick
import QtQuick.Effects
import app.musicplayer

// Pantalla «Sonando»: la carátula de lo que suena en grande a la izquierda, sobre el fondo
// ambiente de sus colores, y a la derecha su letra (si la hay) y la cola. Sube desde abajo al
// elegir una canción o pulsar la de la barra de reproducción; baja con la flecha o Esc (pulsar la
// carátula la hace «latir»). La barra de reproducción queda encima.
FocusScope {
    id: root

    property bool open: false
    // Alto de la barra de reproducción (y su margen), que queda por encima.
    property real bottomInset: 100
    property color tint: Theme.neutralTint
    // Letra y cola a la derecha. El botón del panel de la barra las quita y la carátula se
    // centra.
    property bool side: true
    property real sideShown: side && !zen ? 1 : 0
    Behavior on sideShown {
        enabled: !Theme.reducedMotion
        // Sale ya y frena al llegar. Con una curva de entrada y salida la carátula se quedaba quieta 130 ms
        // y luego daba un tirón de 130 px en 60 ms: parecía que se atascaba.
        NumberAnimation {
            duration: Theme.animSheet
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.easeSheetCurve
        }
    }
    // La letra y la cola aparecen cuando la carátula ya les ha dejado sitio.
    readonly property real sideOpacity: Math.max(0, (sideShown - 0.35) / 0.65)

    signal closeRequested()

    // Modo Zen (elegido por el propietario): fuera todo menos la carátula, centrada en la ventana
    // sobre el fondo ambiente, y una respiración suave mientras suena. Sin decorado, sin barra
    // ni mascota (las oculta `Main.qml` con `zenShown`), sin letra, cola, título ni botones en
    // reposo. Al mover el ratón asoma «Salir de Zen» y se esconde tras `zenRevealMs` quieto.
    // Salen Esc, ese botón y un clic fuera de la carátula (pulsarla sigue haciéndola «latir»).
    property bool zen: false
    property real zenShown: zen ? 1 : 0
    Behavior on zenShown {
        enabled: !Theme.reducedMotion
        NumberAnimation { duration: Theme.animSheet; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeInOutCurve }
    }
    // Lo que no es la carátula: 1 fuera de Zen, 0 dentro.
    readonly property real chrome: 1 - zenShown
    readonly property int zenRevealMs: 2000
    property bool zenRevealed: false
    onZenChanged: zenRevealed = false
    Timer {
        id: zenRevealTimer
        interval: root.zenRevealMs
        onTriggered: root.zenRevealed = zenButton.hovered
    }
    HoverHandler {
        enabled: root.zen
        property point last
        onPointChanged: {
            const p = point.position
            if (Math.abs(p.x - last.x) + Math.abs(p.y - last.y) < 2)
                return
            last = p
            root.zenRevealed = true
            zenRevealTimer.restart()
        }
    }

    // Respiración de Zen, acorde a la música: un ciclo orgánico (dos senos de periodos sin
    // múltiplo común) que mueve la escala de la carátula y el halo. Lo marca el nivel del audio
    // (`Player.nivel`, que mide mpv solo mientras Zen respira: `Player.medirNivel`), suavizado en
    // `energy`: en un pasaje tranquilo respira hondo y despacio (~6 s) y poco; en uno fuerte, más
    // amplio y más deprisa, con un leve pulso en los golpes. Un `Timer` a 20 Hz solo mientras
    // Zen está a la vista y suena; en pausa la respiración se asienta y el temporizador se para
    // (0 % CPU). Quieta con movimiento reducido. Opciones: `zenRespiracion` (Suave, por defecto:
    // leve y ambiental; Marcada; No) y `zenRitmo` (Con la música, por defecto; Pausado: ritmo
    // fijo y lento, sin medir el nivel).
    readonly property string breathStyle: AppSettings.opcion("zenRespiracion", AppSettings.revision) || "suave"
    readonly property bool breathMarked: breathStyle === "marcada"
    readonly property bool breathFollowsMusic: AppSettings.opcion("zenRitmo", AppSettings.revision) !== "pausado"
    readonly property bool windowShown: Window.visibility !== Window.Hidden && Window.visibility !== Window.Minimized
    readonly property bool breathing: zen && open && visible && windowShown && Player.playing && !Theme.reducedMotion
                                      && breathStyle !== "no"
    readonly property bool measuring: breathing && breathFollowsMusic
    // (Lo pide la ventana, que lo comparte con la línea de «Horizonte»: `Main.midiendo`.)
    // La onda del final sin letra también lo necesita (`LyricsView.measuring`).
    readonly property bool lyricsMeasuring: lyricsLoader.item !== null && lyricsLoader.item.measuring
    readonly property real breathDepth: breathMarked ? 0.03 : 0.012
    property real breathPhase: 0
    // Nivel suavizado (0–1): sube rápido y baja despacio, como una envolvente.
    property real energy: 0
    // Golpe: lo que el nivel instantáneo supera a la envolvente (0–1).
    property real pulse: 0
    property real breathAmount: breathing ? 1 : 0
    Behavior on breathAmount {
        enabled: !Theme.reducedMotion
        NumberAnimation { duration: Theme.animSheet * 2; easing.type: Easing.InOutSine }
    }
    // De -1 a 1, irregular como un respiro, más amplio cuanto más suena.
    readonly property real breath: breathAmount > 0.001
        ? (0.7 * Math.sin(breathPhase) + 0.3 * Math.sin(breathPhase * 1.618 + 0.9)) * breathAmount * (0.35 + 0.65 * energy)
        : 0
    readonly property real breathScale: 1 + breathDepth * breath + (breathMarked ? 0.012 : 0.004) * pulse * breathAmount
    Timer {
        interval: 50
        repeat: true
        running: root.breathing || (root.breathAmount > 0.001 && !Theme.reducedMotion && root.visible)
        onTriggered: {
            // Pausado: una energía media fija y sin golpes.
            const level = !root.breathing ? 0 : root.breathFollowsMusic ? Player.nivel : 0.5
            root.energy += (level - root.energy) * (level > root.energy ? 0.25 : 0.06)
            root.pulse += (Math.min(1, Math.max(0, level - root.energy) * 4) * (root.breathFollowsMusic ? 1 : 0) - root.pulse) * 0.5
            // Suave: de ~8 s (tranquilo) a ~4 s (fuerte) por respiro; Marcada: de ~6 s a ~2 s.
            root.breathPhase += root.breathMarked ? 0.05 + 0.09 * root.energy : 0.04 + 0.04 * root.energy
        }
    }

    // S4 · Escucha tranquila: tras `Theme.decorCalmMs` sin mover el ratón ni pulsar teclas con
    // «Sonando» abierta, el decorado aparece en el margen libre (zona «tranquila»). Un solo
    // temporizador de un disparo; se reinicia al mover el ratón (solo si de verdad se movió).
    property bool calm: false
    readonly property bool calmArmed: open && !zen && Player.title !== "" && Theme.decorCalmMs > 0
                                      && Theme.decoradoActivoEn("tranquila")
    function wake() {
        calm = false
        if (calmArmed)
            calmTimer.restart()
    }
    onCalmArmedChanged: wake()
    Timer {
        id: calmTimer
        interval: Math.max(1000, Theme.decorCalmMs)
        onTriggered: root.calm = root.calmArmed
    }
    HoverHandler {
        enabled: root.calmArmed
        property point last
        onPointChanged: {
            const p = point.position
            if (Math.abs(p.x - last.x) + Math.abs(p.y - last.y) < 2)
                return
            last = p
            root.wake()
        }
    }
    Keys.onPressed: event => {
        root.wake()
        event.accepted = false
    }

    // 0 = escondida abajo, 1 = arriba del todo. Conducida por `sheetAnim` (interrumpible por el
    // gesto drag-to-dismiss 1:1 hacia abajo en la cabecera o la carátula).
    property real shown: 0
    property bool dragging: false

    Component.onCompleted: {
        shown = open ? 1 : 0
        hasLyrics = Catalog.lyrics.length > 0
    }
    onOpenChanged: {
        if (!open)
            zen = false
        animateSheet(open ? 1 : 0)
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
        soltada = true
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

    NumberAnimation {
        id: sheetAnim
        target: root
        property: "shown"
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Theme.easeSheetCurve
    }

    // Dos disposiciones (opción `sonando`):
    // - «grande» (por defecto): carátula sola, todo lo grande que deje el alto (entre «Sonando» y
    //   la barra) y, a su derecha, la letra o la cola, estrechas y a la misma altura que ella. El
    //   conjunto va centrado: el margen exterior es el mismo a los dos lados.
    // - «clasica»: carátula con su título debajo, con el borde derecho algo pasado el centro, y
    //   la letra o la cola anchas, del borde de arriba a la barra.
    readonly property bool big: AppSettings.opcion("sonando", AppSettings.revision) !== "clasica"
    // Título y artista bajo la carátula (opción `sonandoTitulo`): «auto» (por defecto) los pone
    // solo en la Clásica; «si» y «no», en las dos disposiciones.
    readonly property bool showTitle: {
        const mode = AppSettings.opcion("sonandoTitulo", AppSettings.revision)
        return mode === "si" ? true : mode === "no" ? false : !big
    }
    // Alto que ocupa el título bajo la carátula (en «grande», se le quita a la carátula).
    readonly property real titleSpace: showTitle ? 28 + info.height : 0
    readonly property real edge: 48
    readonly property real gutter: 56
    readonly property real artTop: 76
    // Mismo hueco hasta la barra (que empieza un `Theme.gap` por encima de `bottomInset`) que
    // hasta el borde de arriba.
    readonly property real sideMargin: Theme.margin
    readonly property real bottomEdge: height - bottomInset + Theme.gap - sideMargin
    readonly property real sideWidth: big ? Math.max(380, Math.min(460, width * 0.3)) : width * 0.55 - 200
    readonly property real baseArt: big
        ? Math.max(200, Math.min(bottomEdge - artTop - titleSpace, width - 2 * edge - gutter - sideWidth, 1000))
        : Math.max(200, Math.min((height - bottomInset) * 0.68, width * 0.45 - 80, 680))
    // En Zen, la carátula sola en el centro de la ventana entera (sin barra debajo), con aire
    // alrededor para la respiración y el halo.
    readonly property real zenPad: Math.max(64, height * 0.1)
    readonly property real zenArt: Math.max(200, Math.min(height - 2 * zenPad, width - 2 * edge, 1100))
    // Lado de la carátula en pantalla, de la disposición normal a la de Zen.
    // (`root.art`: dentro de este archivo, `art` a secas es la carátula, que tiene ese id.)
    readonly property real art: baseArt + (zenArt - baseArt) * zenShown
    readonly property real groupLeft: Math.max(edge, (width - baseArt - gutter - sideWidth) / 2)
    // Sin letra ni cola (o en Zen), la carátula va al centro.
    readonly property real artLeft: ((big ? groupLeft : width * 0.45 - baseArt) * sideShown
                                    + (width - baseArt) / 2 * (1 - sideShown)) * (1 - zenShown)
                                    + (width - root.art) / 2 * zenShown
    readonly property real artRight: artLeft + root.art
    // Esquinas de la carátula (opción `esquinas`).
    readonly property real artRadius: Theme.coverRadius(root.art)
    readonly property real sideX: (big ? groupLeft + baseArt + gutter : width * 0.45 + 100) + 60 * (1 - sideShown)
    readonly property real tabsHeight: Theme.hit + 8
    // Pestaña de la derecha. Sin letra solo existe «Cola».
    property string tab: "letra"
    readonly property string shownTab: hasLyrics ? tab : "cola"
    // Transición suave Letra (0) ↔ Cola (1) acompañando el deslizamiento de `Tabs`.
    property real tabProgress: shownTab === "cola" ? 1 : 0
    Behavior on tabProgress {
        enabled: !Theme.reducedMotion
        NumberAnimation {
            duration: Theme.animFast
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.easeOutCurve
        }
    }
    // Letra/Cola: en «grande», a la altura de la carátula; en «clásica», del borde a la barra.
    readonly property real sideTop: big ? artTop : sideMargin
    readonly property real sideBottom: big ? artTop + baseArt : bottomEdge
    // Al cambiar de canción la letra tarda un momento en llegar: no se da por perdida hasta que
    // pasa (si no, cada canción pasaba a «Cola» y volvía a «Letra»).
    property bool hasLyrics: false
    Connections {
        target: Catalog
        function onLyricsChanged() {
            if (Catalog.lyrics.length > 0) {
                lyricsLost.stop()
                root.hasLyrics = true
            } else if (root.hasLyrics) {
                lyricsLost.restart()
            }
        }
    }
    Timer {
        id: lyricsLost
        interval: 3000
        onTriggered: root.hasLyrics = Catalog.lyrics.length > 0
    }
    // Carátula grande (opción `caratulaCalidad`): «Máxima» (por defecto) la pide al tamaño que
    // ocupa en pantalla, en píxeles físicos, entre 1200 y 2400 y en escalones de 400 para no
    // pedir otra a cada paso al redimensionar la ventana; «Alta», a 1200. El servidor no la
    // agranda: si el original es menor, llega el original. Los vídeos (i.ytimg.com) no tienen
    // carátula cuadrada: en vez de su miniatura pequeña (con bandas negras), su fotograma a
    // 1280×720 (`hq720`); si no lo tiene, se queda la miniatura de debajo.
    readonly property bool maxCover: AppSettings.opcion("caratulaCalidad", AppSettings.revision) !== "alta"
    readonly property real dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1
    readonly property int bigPixels: maxCover
        ? Math.max(1200, Math.min(2400, Math.ceil(Math.max(baseArt, zenArt) * dpr / 400) * 400))
        : 1200
    readonly property string bigThumb: {
        const video = thumbVista.match(/^https:\/\/i\.ytimg\.com\/vi\/([^\/]+)\//)
        if (video)
            return "https://i.ytimg.com/vi/" + video[1] + "/hq720.jpg"
        return thumbVista.replace("w544-h544", "w" + bigPixels + "-h" + bigPixels)
    }

    // Carátula animada de Apple Music (opción `caratulaAnimada`, desactivada por defecto): con la
    // pantalla a la vista se pide la de lo que suena (`Player.buscarAnimada`, que no repite una
    // pista ya pedida) y, si llega, un vídeo en bucle tapa la carátula fija. `Qt.callLater` agrupa
    // los cambios seguidos de `load()` (index, title, artist) en una sola petición coherente.
    readonly property bool animated: AppSettings.opcion("caratulaAnimada", AppSettings.revision) === "si"
    readonly property bool wantsAnimated: animated && root.visible && Player.title !== ""
    function requestAnimated() {
        if (wantsAnimated)
            Qt.callLater(() => { if (root.wantsAnimated) Player.buscarAnimada() })
    }
    onWantsAnimatedChanged: requestAnimated()
    Connections {
        target: Player
        enabled: root.wantsAnimated
        function onIndexChanged() { root.requestAnimated() }
        function onTitleChanged() { root.requestAnimated() }
        function onArtistChanged() { root.requestAnimated() }
    }

    // Arriba del todo, tapa la ventana entera: lo de debajo no hace falta pintarlo.
    // Con la cápsula (ADR-33) no sube desde abajo: aparece donde está y la carátula llega volando
    // (`Viaje`, en `Main`). Arrastrada, sí baja con el ratón.
    readonly property bool enSitio: Theme.capsule && !dragging && !soltada
    property bool soltada: false
    onShownChanged: if (shown <= 0 || shown >= 1) soltada = false
    readonly property real caida: enSitio ? (1 - shown) * 26 : (1 - shown) * height
    readonly property real velo: enSitio ? Math.min(1, shown * 1.25) : 1
    readonly property Item arte: art
    property bool esperaArte: false
    // Al cambiar de canción la carátula se da la vuelta y enseña la nueva por detrás.
    property int sentido: 1
    property string thumbVista: Player.thumb
    Connections {
        target: Player
        function onThumbChanged() {
            if (!Theme.capsule || Theme.reducedMotion || !root.visible || root.esperaArte || root.thumbVista === "" || Player.thumb === "")
                root.asienta()
            else
                giro.restart()
        }
    }
    function asienta() {
        giro.stop()
        vuelta.angle = 0
        thumbVista = Player.thumb
    }
    SequentialAnimation {
        id: giro
        NumberAnimation { target: vuelta; property: "angle"; to: 90 * root.sentido; duration: Theme.animNormal; easing.type: Easing.InQuad }
        ScriptAction { script: { root.thumbVista = Player.thumb; vuelta.angle = -90 * root.sentido } }
        NumberAnimation { target: vuelta; property: "angle"; to: 0; duration: Theme.animSheet * 1.3; easing.type: Easing.OutBack; easing.overshoot: 1.2 }
    }

    readonly property bool covering: shown >= 1
    // La letra ya se ha pedido desde que se abrió (ver `lyricsLoader`).
    property bool lyricsReady: false
    onVisibleChanged: if (!visible) lyricsReady = false
    // Lo que desenfoca el vidrio de la barra de reproducción: solo el fondo, no la letra ni la
    // carátula. Si fuera toda la pantalla, cada paso del barrido de la letra obligaba a copiar y
    // desenfocar otra vez el fondo de la barra.
    readonly property Item backdrop: background

    visible: shown > 0.001
    clip: true

    Keys.onEscapePressed: {
        if (root.zen)
            root.zen = false
        else
            root.closeRequested()
    }
    Keys.onDownPressed: root.closeRequested()

    // S21 · Revelado al arrastrar: detrás de la hoja, en el hueco que deja al bajar, la figura
    // (zona «sonando») con la opacidad del gesto, 1:1 y sin fundido propio. Solo existe mientras
    // se arrastra.
    Decorado {
        x: Theme.margin
        width: root.width - 2 * Theme.margin
        y: 16
        height: Math.max(0, (1 - root.shown) * root.height - 32)
        zona: "sonando"
        align: Qt.AlignHCenter
        maxHeight: 260
        minHeight: 60
        smoothLevel: false
        strength: Math.min(0.75, (1 - root.shown) / 0.25 * 0.75) * Theme.decoradoOpacidad("sonando", 1, 1)
        wanted: root.dragging && !root.zen
    }

    // El mismo fondo ambiente que el resto de secciones, teñido por la carátula. Fuera de `sheet`
    // (pero subiendo con ella) para que el vidrio de la barra lo capture solo a él.
    Item {
        id: background
        width: root.width
        height: root.height
        y: sheet.y
        opacity: root.velo

        Ambient {
            anchors.fill: parent
            intensity: Theme.ambient
            stageTint: tint.tint
            playingTint: Qt.lighter(tint.tint, 1.25)
            stageCenter: parent.width / 2
            playingCenter: parent.width * 0.85
            moving: Theme.ambientMotion !== "no"
            thumb: Player.thumb
            fluidDarken: 0.35
        }

        // Pulso de luz del «latido» (`beat`): un velo del color de la carátula que sube y se apaga.
        Rectangle {
            id: beatGlow
            anchors.fill: parent
            color: Qt.lighter(tint.tint, 1.7)
            opacity: 0
            visible: opacity > 0.001
        }
    }

    // «Latido» al pulsar la carátula (elegido por el propietario): se encoge, rebota y vuelve, y
    // el fondo da un pulso de luz. Unos 450 ms; no se repite solo. Pulsar la carátula ya no cierra
    // «Sonando» (se cierra con la flecha, con Esc o arrastrando hacia abajo).
    property real beatScale: 1
    function beat() {
        countAnimation.stop()
        if (!Theme.reducedMotion)
            beatAnimation.restart()
    }
    ParallelAnimation {
        id: beatAnimation
        SequentialAnimation {
            NumberAnimation { target: root; property: "beatScale"; to: 0.95; duration: 110; easing.type: Easing.OutQuad }
            NumberAnimation { target: root; property: "beatScale"; to: 1.03; duration: 160; easing.type: Easing.OutQuad }
            NumberAnimation { target: root; property: "beatScale"; to: 1; duration: 180; easing.type: Easing.InOutQuad }
        }
        SequentialAnimation {
            NumberAnimation { target: beatGlow; property: "opacity"; to: 0.16; duration: 150; easing.type: Easing.OutQuad }
            NumberAnimation { target: beatGlow; property: "opacity"; to: 0; duration: 420; easing.type: Easing.OutCubic }
        }
        // S3: con el prisma, un aro iridiscente se abre desde el borde de la carátula y se apaga.
        SequentialAnimation {
            PropertyAction { target: artRing; property: "spread"; value: 0 }
            PropertyAction { target: artRing; property: "opacity"; value: Theme.prismOn ? 0.95 : 0 }
            ParallelAnimation {
                NumberAnimation { target: artRing; property: "spread"; to: 1; duration: 450; easing.type: Easing.OutCubic }
                NumberAnimation { target: artRing; property: "opacity"; to: 0; duration: 450; easing.type: Easing.InQuad }
            }
        }
    }

    // Latido de la cuenta atrás de la letra (`LyricsView.counted`): como el de pulsar la carátula, pero
    // apenas un soplo; uno por punto y otro algo mayor al entrar la voz.
    function countBeat(strength) {
        if (Theme.reducedMotion || beatAnimation.running)
            return
        countAnimation.stop()
        countAnimation.strength = strength
        countAnimation.start()
    }
    ParallelAnimation {
        id: countAnimation
        property real strength: 1
        SequentialAnimation {
            NumberAnimation { target: root; property: "beatScale"; to: 1 + 0.014 * countAnimation.strength; duration: Theme.animPress; easing.type: Easing.OutQuad }
            NumberAnimation { target: root; property: "beatScale"; to: 1; duration: Theme.animSheet; easing.type: Easing.OutCubic }
        }
        SequentialAnimation {
            NumberAnimation { target: beatGlow; property: "opacity"; to: 0.06 * countAnimation.strength; duration: Theme.animPress; easing.type: Easing.OutQuad }
            NumberAnimation { target: beatGlow; property: "opacity"; to: 0; duration: Theme.animSheet; easing.type: Easing.OutCubic }
        }
    }

    // S20: saludo prismático de 300 ms al empezar otra canción, alrededor de la carátula.
    SequentialAnimation {
        id: greetAnimation
        PropertyAction { target: artRing; property: "spread"; value: 0.15 }
        NumberAnimation { target: artRing; property: "opacity"; to: 0.85; duration: 100; easing.type: Easing.OutQuad }
        NumberAnimation { target: artRing; property: "opacity"; to: 0; duration: 200; easing.type: Easing.InQuad }
    }
    Connections {
        target: Player
        enabled: root.visible && Theme.prismOn && !Theme.reducedMotion
        function onTitleChanged() {
            if (Player.title !== "" && !beatAnimation.running)
                greetAnimation.restart()
        }
    }

    // Gesto de cierre arrastrando hacia abajo (Track 1:1 sin easing → Release por distancia o
    // velocidad, 100 % interrumpible). Mide en coordenadas fijas de `root` para no oscilar al
    // mover `sheet`. Si `tapTriggersBeat` es verdadero, un toque sin arrastre dispara `beat()`.
    component DismissDrag: MouseArea {
        property bool tapTriggersBeat: false
        property bool dragActive: false
        property real startY: 0
        property real startX: 0
        property real dragOriginY: 0
        property real startShown: 1
        property real lastY: 0
        property double lastTime: 0
        property real velocityY: 0

        acceptedButtons: Qt.LeftButton
        preventStealing: true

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
                if (dy > 8 && dy > Math.abs(dx)) {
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

        onReleased: {
            if (dragActive) {
                dragActive = false
                root.finishDrag(velocityY)
            } else if (tapTriggersBeat) {
                root.beat()
            } else if (root.zen) {
                // En Zen, un clic fuera de la carátula sale de Zen.
                root.zen = false
            }
        }

        onCanceled: {
            if (dragActive) {
                dragActive = false
                root.finishDrag(0)
            }
        }
    }

    Item {
        id: sheet
        width: root.width
        height: root.height
        y: root.caida
        opacity: root.velo

        // Color dominante de la carátula (lo calcula la ventana: una sonda aquí, fuera de la
        // zona visible, no llega a pintarse y se queda en gris).
        QtObject {
            id: tint
            readonly property color tint: root.tint
        }

        // Los clics y la rueda no atraviesan la pantalla. Un `MouseArea` no basta: los gestores
        // de clic de lo de debajo (las tarjetas) seguían recibiéndolos; un gestor con agarre
        // exclusivo sí los corta.
        TapHandler {
            acceptedButtons: Qt.AllButtons
            gesturePolicy: TapHandler.ReleaseWithinBounds
            // En Zen, un clic fuera de la carátula (aquí, abajo) sale de Zen.
            onTapped: (eventPoint, button) => {
                if (root.zen && button === Qt.LeftButton)
                    root.zen = false
            }
        }
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            onWheel: wheel => wheel.accepted = true
        }

        // Zona superior y lateral izquierda arrastrables hacia abajo para cerrar (no cubre ni
        // compite con el desplazamiento de `LyricsView` ni `QueueList`).
        DismissDrag {
            x: 0
            y: 0
            width: parent.width
            height: root.artTop
        }
        DismissDrag {
            x: 0
            y: root.artTop
            width: root.sideShown > 0.5 ? root.sideX : parent.width
            height: Math.max(0, parent.height - root.artTop - root.bottomInset)
        }

        IconButton {
            x: Theme.margin
            y: 20
            opacity: root.chrome
            visible: opacity > 0.01
            icon: Theme.iconDown
            label: Theme.t("Cerrar la pantalla Sonando")
            solid: true
            onClicked: root.closeRequested()
        }

        SectionLabel {
            x: root.artRight - root.art / 2 - width / 2
            y: 34
            opacity: root.chrome
            visible: opacity > 0.01
            text: Theme.t("Sonando")
        }

        Item {
            id: column
            // En «grande», la carátula sola (el título ya está en la barra de reproducción); en
            // «clásica», con su título debajo, centrada en vertical.
            x: root.artLeft
            width: root.art
            height: root.art + root.titleSpace
            // En Zen, centrada en el alto de la ventana entera.
            y: (root.big ? root.artTop : Math.max(96, (root.height - root.bottomInset - height) / 2 + 42)) * root.chrome
               + (root.height - root.art) / 2 * root.zenShown

            // Halo del color de la carátula detrás de ella. En el ambiente «Plano» no: es un
            // degradado más.
            // En Zen respira con la carátula: crece y se aviva un poco al inspirar.
            RectangularShadow {
                visible: !Theme.ambientFlat
                x: art.x
                y: art.y + root.art * 0.04
                width: root.art
                height: root.art
                scale: root.breathScale
                radius: root.artRadius
                blur: root.art * (0.18 + 0.03 * root.breath)
                spread: root.art * (0.02 + 0.01 * root.breath)
                color: Theme.isLight
                    ? Theme.shadow
                    : Qt.rgba(Math.min(1, tint.tint.r * 1.4), Math.min(1, tint.tint.g * 1.4), Math.min(1, tint.tint.b * 1.4), 0.85)
                opacity: 1 - 0.12 * root.zenShown * (1 - root.breath)
            }

            Item {
                id: art
                readonly property int pixeles: 120
                opacity: root.esperaArte ? 0 : 1
                // Bajo el ratón se inclina apenas hacia él.
                readonly property real giroMax: Theme.bend > 0 && !root.zen ? 3 + 9 * Theme.bend : 0
                property real mx: sobreArte.hovered && giroMax > 0 ? Math.max(-0.5, Math.min(0.5, sobreArte.point.position.x / width - 0.5)) : 0
                property real my: sobreArte.hovered && giroMax > 0 ? Math.max(-0.5, Math.min(0.5, sobreArte.point.position.y / height - 0.5)) : 0
                Behavior on mx { SmoothedAnimation { velocity: -1; duration: 300 } }
                Behavior on my { SmoothedAnimation { velocity: -1; duration: 300 } }
                transform: [
                    Rotation { id: vuelta; origin.x: root.art / 2; origin.y: root.art / 2; axis { x: 0; y: 1; z: 0 } },
                    Matrix4x4 { matrix: Theme.plane(root.art, root.art, -art.my * art.giroMax, art.mx * art.giroMax, 0, 1800) }
                ]
                x: (parent.width - width) / 2
                width: root.art
                height: root.art
                scale: (0.94 + 0.06 * root.shown) * root.beatScale * root.breathScale

                // Mientras llega la grande (a máxima calidad tarda hasta un segundo la primera
                // vez), la de la barra de reproducción ampliada: es la misma URL y el mismo
                // tamaño, así que ya está en memoria. Se suelta en cuanto la grande está lista.
                Cover {
                    anchors.fill: parent
                    thumb: root.thumbVista
                    pixels: 120
                    load: root.visible && !cover.ready
                    visible: !cover.ready
                    radius: root.artRadius
                }

                // Redondeada con su propia forma, sin capa ni máscara: a este tamaño, dos capas
                // costaban varios MB de memoria gráfica.
                Cover {
                    id: cover
                    anchors.fill: parent
                    thumb: root.bigThumb
                    pixels: root.bigPixels
                    load: root.visible
                    radius: root.artRadius
                    placeholder: false
                }

                // Nada sonando: el decorado (Opciones › Aspecto) llena el hueco de la carátula,
                // recortado por luz sobre el recuadro vacío; se suelta al empezar una canción.
                Decorado {
                    anchors.fill: parent
                    anchors.margins: root.art * 0.06
                    zona: "arranque"
                    align: Qt.AlignHCenter
                    wanted: root.visible && Player.title === "" && !root.zen
                }

                // Carátula animada: solo existe con la pantalla a la vista y un vídeo para lo que
                // suena; al bajar «Sonando» se destruye y suelta el decodificador. Aparece con un
                // fundido cuando ya pinta el primer fotograma, encima de la fija.
                Loader {
                    id: motion
                    anchors.fill: parent
                    active: root.wantsAnimated && Player.animada !== ""
                    // En su propio archivo: si falta Qt Multimedia, solo falla la carátula animada
                    // y «Sonando» sigue cargando.
                    source: "MotionCover.qml"
                    onLoaded: {
                        item.source = Qt.binding(() => Player.animada)
                        item.textureSide = Qt.binding(() => Math.min(960, root.art * root.dpr))
                        item.radius = Qt.binding(() => root.artRadius)
                    }
                }

                // Brillo suave arriba a la izquierda, como un vinilo bajo una luz.
                Rectangle {
                    anchors.fill: parent
                    radius: root.artRadius
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.08) }
                        GradientStop { position: 0.4; color: "transparent" }
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    radius: root.artRadius
                    color: "transparent"
                    border.width: 1
                    border.color: Theme.glassBorder
                }

                HoverHandler { id: sobreArte; cursorShape: Qt.PointingHandCursor }
                // Toque: «latido»; arrastre hacia abajo (> 8 px): cierra «Sonando» 1:1.
                DismissDrag {
                    anchors.fill: parent
                    tapTriggersBeat: true
                }
                // Clic derecho: también «late» y abre el menú de la canción (cola, álbum, artista,
                // «Relacionado»…). `art.Window`: dentro de un gestor, `Window.window` es nulo.
                TapHandler {
                    acceptedButtons: Qt.RightButton
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: eventPoint => {
                        root.beat()
                        art.Window.window.openPlayingMenu(eventPoint.scenePosition)
                    }
                }

                Accessible.role: Accessible.Button
                Accessible.name: Theme.tf("Carátula de {0}", Player.title !== "" ? Player.title : Theme.t("lo que suena"))
                Accessible.onPressAction: root.beat()
            }

            // Aro prismático del latido (S3) y del saludo al cambiar de canción (S20). A 0 en
            // reposo: no se pinta.
            Prisma {
                id: artRing
                property real spread: 0
                readonly property real gap: 6 + spread * root.art * 0.06
                x: art.x - gap
                y: art.y - gap
                width: root.art + 2 * gap
                height: root.art + 2 * gap
                radius: root.artRadius + gap
                lineWidth: 3
                conical: true
                opacity: 0
                visible: opacity > 0.001
            }

            Column {
                id: info
                visible: root.showTitle && opacity > 0.01
                opacity: root.chrome
                anchors.horizontalCenter: parent.horizontalCenter
                y: root.art + 28
                width: parent.width + 56
                spacing: 6

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: Player.title !== "" ? Player.title : Theme.t("Nada sonando")
                    color: Theme.text
                    font.pixelSize: Theme.fontTitle
                    font.weight: Font.Bold
                    font.letterSpacing: Theme.displaySpacing
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: Player.artist
                    color: Theme.textMuted
                    font.pixelSize: Theme.fontBody
                    elide: Text.ElideRight
                }
            }
        }

        // S2 · Margen libre (disposición Grande): el grupo carátula + letra va centrado y deja un
        // margen a la derecha; si mide al menos 220 px, la figura (zona «sonando») ocupa ese
        // margen, del alto de la carátula, pegada abajo. Con el panel cerrado, al lado derecho de
        // la carátula centrada. S4: tras un rato sin tocar nada, sube (zona «tranquila»). Nunca
        // detrás de la letra: se mide el hueco real. En Zen no hay decorado.
        Decorado {
            id: marginArt
            readonly property real freeLeft: root.sideShown > 0.5 ? root.sideX + root.sideWidth + 24 : root.artRight + 24
            readonly property bool roomy: root.width - Theme.margin - freeLeft >= 220
            x: freeLeft
            width: Math.max(0, root.width - Theme.margin - freeLeft)
            y: root.big ? root.artTop : column.y
            height: root.baseArt
            zona: root.calm && Theme.decoradoActivoEn("tranquila") ? "tranquila" : "sonando"
            align: Theme.decorAlign
            minHeight: 160
            base: root.calm ? 0.62 : root.sideShown > 0.5 ? 0.35 : 0.42
            cap: 0.62
            edge: 0.1
            wanted: root.visible && !root.zen && Player.title !== "" && root.big && roomy
                    && (root.calm || Theme.decoradoActivoEn("sonando"))
        }

        // Botón discreto «Zen» arriba a la derecha (S22). En Zen solo asoma al mover el ratón.
        PillButton {
            id: zenButton
            readonly property bool hovered: zenHover.hovered
            visible: Player.title !== "" && opacity > 0.01
            opacity: !root.zen || root.zenRevealed || hovered ? 1 : 0
            Behavior on opacity {
                enabled: !Theme.reducedMotion
                NumberAnimation {
                    duration: Theme.animNormal
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.easeOutCurve
                }
            }
            anchors.right: parent.right
            anchors.rightMargin: Theme.margin
            y: 20
            icon: Theme.iconSparkle
            text: root.zen ? Theme.t("Salir de Zen") : Theme.t("Zen")
            Accessible.description: Theme.t("Deja solo la carátula; Esc o un clic fuera de ella vuelven")
            onClicked: root.zen = !root.zen
            HoverHandler { id: zenHover }
        }

        // Los ajustes de esta pantalla, junto a «Zen».
        IconButton {
            visible: Player.title !== "" && !root.zen
            anchors.right: zenButton.left
            anchors.rightMargin: 8
            y: 20
            icon: Theme.iconSettings
            iconSize: 18
            solid: true
            label: Theme.t("Ajustes de «Sonando»")
            onClicked: Window.window.ajustaAqui("sonando", this)
        }

        // ---- Derecha: pestañas Letra (solo si la hay) y Cola ----

        // Pestañas de navegación (regla de dos: lo elegido, en blanco).
        Tabs {
            id: tabs
            opacity: root.sideOpacity
            // Sin letra solo hay cola: una pestaña sola no elige nada.
            visible: opacity > 0.01 && root.hasLyrics
            x: root.sideX
            y: root.sideTop
            width: root.sideWidth
            height: root.tabsHeight
            fontSize: Theme.fontBody
            navigate: true
            fill: true
            well: true
            current: root.shownTab
            tabs: root.hasLyrics
                ? [{ id: "letra", label: Theme.t("Letra") }, { id: "cola", label: Theme.t("Cola") + " · " + Catalog.queue.length }]
                : [{ id: "cola", label: Theme.t("Cola") + " · " + Catalog.queue.length }]
            onPicked: id => root.tab = id
        }

        Rectangle {
            id: lyricsBox
            opacity: root.sideOpacity * (1 - root.tabProgress)
            visible: opacity > 0.01
            x: root.sideX
            y: root.sideTop + root.tabsHeight + 12
            width: root.sideWidth
            height: root.sideBottom - y
            radius: Theme.radiusL
            // La letra va siempre recta: es para leer (lo pidió el propietario).
            transform: Translate { x: Theme.reducedMotion ? 0 : -10 * root.tabProgress }
            color: Theme.ambientFluid || Theme.capsule ? "transparent" : Theme.well
            border.width: Theme.ambientFluid || Theme.capsule ? 0 : 1
            border.color: Theme.glassBorder

            // El ajuste de retraso es el pie discreto de la propia letra (`LyricsTiming`). Solo
            // existe con la pantalla abierta y desde que se pide; luego se queda, escondida y parada:
            // crearla cada vez alargaba el primer fotograma de la animación. (De antemano, sin que nadie la
            // haya pedido, costaba 5–14 MB.)
            Loader {
                id: lyricsLoader
                active: (root.open || root.visible) && (root.lyricsReady || root.sideShown > 0 && root.tabProgress < 0.99)
                asynchronous: true
                onLoaded: root.lyricsReady = true
                x: 24
                y: 12
                width: parent.width - 48
                height: parent.height - 12 - 6
                sourceComponent: LyricsView {
                    // Más pequeña si el recuadro es estrecho, para que quepan las palabras largas.
                    baseSize: Math.max(24, Math.min(34, width / 12))
                    tint: Theme.glow(root.tint)
                    onCounted: strength => root.countBeat(strength)
                }
            }
        }

        Rectangle {
            id: queueBox
            opacity: root.sideOpacity * root.tabProgress
            visible: opacity > 0.01
            x: root.sideX
            // En la Clásica, arriba a la derecha están «Zen» y los ajustes.
            y: root.sideTop + (root.hasLyrics || !root.big ? root.tabsHeight + 12 : 0)
            width: root.sideWidth
            height: root.sideBottom - y
            radius: Theme.radiusL
            transform: Translate { x: Theme.reducedMotion ? 0 : 10 * (1 - root.tabProgress) }
            color: Theme.ambientFluid || Theme.capsule ? "transparent" : Theme.well
            border.width: Theme.ambientFluid || Theme.capsule ? 0 : 1
            border.color: Theme.glassBorder

            // Sin nada sonando ni en cola: el decorado ocupa el recuadro vacío (Opciones ›
            // Aspecto; se suelta al empezar una canción).
            Decorado {
                anchors.fill: parent
                anchors.margins: 12
                zona: "arranque"
                align: Qt.AlignHCenter
                wanted: root.visible && Player.title === "" && Catalog.queue.length === 0
                base: 0.9
            }

            // S13: cola corta, el decorado (zona «panel») asoma desde abajo bajo la última fila.
            Decorado {
                readonly property real free: queueList.height - queueList.contentHeight - 16
                x: 12
                width: parent.width - 24
                height: Math.max(0, Math.min(free, 210 * Theme.decorScale))
                y: queueList.y + queueList.height - height
                zona: "panel"
                recorte: "cara"
                align: Qt.AlignHCenter
                maxHeight: 210
                minHeight: 110
                base: 0.55
                edge: 0.1
                fadeTop: 0.4
                wanted: root.visible && Player.title !== "" && queueList.count > 0
                        && queueList.contentHeight < queueList.height / 2
            }

            QueueList {
                id: queueList
                x: 12
                y: 12
                width: parent.width - 24
                height: parent.height - 24
                followTop: true
            }
        }
    }
}
