import QtQuick
import QtQuick.Effects
import app.musicplayer

// Vista «Mesa de luz»: las carátulas sueltas sobre una mesa vista en perspectiva, cada una un
// poco girada, como fotos esparcidas en dos filas al tresbolillo. La elegida se levanta de la
// mesa, se endereza y te mira; las demás se apartan a los lados y le dejan un claro, de modo que
// la anterior y la siguiente se ven enteras. Debajo, su nombre y la regleta de colores (una
// rayita del color de cada carátula) para recorrer la colección.
//
// Cada carta se proyecta con una matriz 4×4 propia (giro en Z sobre la mesa, mesa inclinada en X
// y perspectiva), como las cajas de Lomos. Todo (sitio, claro, elevación, giro, escala y velo) es
// función continua de la distancia a la posición `pos`, así que al moverse nada salta.
FocusScope {
    id: root

    property var zonas: []
    // Sección (y categoría) que se ve: al cambiar, la mesa vuelve al principio. No se pinta.
    property string seccion: ""
    property int index: 0

    readonly property var items: Catalog.allItems(zonas)
    readonly property var currentItem: items.length ? items[Math.min(index, items.length - 1)] : null

    // Posición continua de la mesa; sigue a `index` con una animación.
    property real pos: 0
    property bool animate: false
    onIndexChanged: pos = index
    Behavior on pos {
        enabled: root.animate && !Theme.reducedMotion
        NumberAnimation {
            duration: Theme.animMove
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.easeOutCurve
        }
    }

    // ---- Geometría, proporcional al espacio ----
    // El conjunto (mesa + título + regleta) se centra en vertical con una proporción holgada para
    // que no sobre espacio vacío debajo ni se pegue a la navegación de arriba.
    readonly property real captionGap: Math.round(Math.max(20, Math.min(32, height * 0.042)))
    readonly property real rulerGap: Math.round(Math.max(14, Math.min(24, height * 0.032)))
    readonly property real captionH: captions.implicitHeight > 0 ? captions.implicitHeight : 68
    readonly property real rulerH: items.length > 1 ? Theme.hit : 0
    readonly property real belowH: captionGap + captionH + (rulerH > 0 ? rulerGap + rulerH : 0)
    // La elegida, levantada y de frente; las de la mesa, algo más de la mitad.
    readonly property real chosenSide: Math.max(170, Math.min((height - belowH) * 0.76, width * 0.30, 420))
    readonly property real totalH: chosenSide + belowH
    readonly property real topY: Math.max(16, (height - totalH) * 0.46)
    readonly property real side: chosenSide / 1.85
    readonly property real tilt: 40                     // inclinación de la mesa (grados)
    readonly property real distance: side * 10          // distancia de la cámara
    readonly property real lift: side * 0.6             // lo que se acerca la elegida al levantarse
    // Paso entre dos cartas de la misma fila; las de la otra fila caen en medio (tresbolillo).
    // Queda un tercio de carta de aire entre vecinas: nada se monta.
    readonly property real colW: side * 1.36
    // Mitad de la distancia entre las dos filas (en la mesa, antes de inclinarla): las filas
    // proyectadas quedan separadas por un hueco y no se pisan.
    readonly property real rowR: side * 0.62
    // Claro alrededor de la elegida: lo que se apartan las demás para que la anterior y la
    // siguiente asomen enteras a sus lados (borde de la elegida + media carta girada + aire).
    readonly property real clearing: chosenSide / 2 + side * 0.75 - colW / 2
    readonly property real centerX: width / 2
    readonly property real centerY: topY + chosenSide / 2
    readonly property real pivotY: centerY - side * 0.04 // eje sobre el que se inclina la mesa
    readonly property real eyeY: centerY - chosenSide * 0.58 // la cámara mira desde arriba de la mesa
    // Escala y altura de la elegida para que, ya acercada, mida `chosenSide` y quede en `centerY`.
    readonly property real chosenScale: chosenSide / side * (distance - lift) / distance
    readonly property real chosenY: eyeY + (centerY - eyeY) * (distance - lift) / distance

    // Cartas que caben a cada lado (más dos) y cartas que existen: no una por elemento.
    readonly property int perSide: Math.ceil((width / 2 + side) / (colW / 2)) + 2
    readonly property int ring: 2 * perSide + 3
    readonly property var emptyItem: ({ title: "", subtitle: "", thumb: "" })

    function smooth(x) {
        return x * x * (3 - 2 * x)
    }

    // Sitio horizontal (respecto al centro) de la carta a distancia `d` de la posición: medio paso
    // por carta y, además, el claro de la elegida, que se abre deprisa al principio y se asienta
    // sin frenazo (derivada 0 en |d| = 1). Vale 0 en d = 0 y es continua: la carta que cruza el
    // centro no salta.
    function slotX(d) {
        const u = Math.min(Math.abs(d), 1)
        return d * colW / 2 + Math.sign(d) * clearing * u * (1.5 - 0.5 * u * u)
    }

    function withAlpha(c, alpha) {
        return Qt.rgba(c.r, c.g, c.b, alpha)
    }

    // Matriz que lleva la carta (lado `side`, coordenadas locales u, v) a la pantalla: centro en
    // (X, Y, Z) con z hacia el fondo, giro `rz` sobre su plano, inclinación `a` en X (el borde de
    // arriba se aleja), escala `s` y proyección con la cámara en (centerX, eyeY).
    function cardMatrix(X, Y, Z, a, rz, s) {
        const ra = a * Math.PI / 180, rr = rz * Math.PI / 180
        const ca = Math.cos(ra), sa = Math.sin(ra), cr = Math.cos(rr), sr = Math.sin(rr)
        const du = [s * cr, s * sr * ca, -s * sr * sa]
        const dv = [-s * sr, s * cr * ca, -s * cr * sa]
        const h = side / 2
        const p = [X - h * (du[0] + dv[0]), Y - h * (du[1] + dv[1]), Z - h * (du[2] + dv[2])]
        const D = distance, ox = centerX, oy = eyeY
        return Qt.matrix4x4(
            du[0] + ox * du[2] / D, dv[0] + ox * dv[2] / D, 0, p[0] + ox * p[2] / D,
            du[1] + oy * du[2] / D, dv[1] + oy * dv[2] / D, 0, p[1] + oy * p[2] / D,
            0, 0, 0, 0,
            du[2] / D, dv[2] / D, 0, 1 + p[2] / D)
    }

    // Lo cerca que está una carta de ser vecina de la elegida: 1 a un paso, 0 desde tres. Las
    // vecinas se inclinan un poco hacia ti y se oscurecen menos: la mesa gana fondo.
    function nearness(u) {
        return u <= 1 ? 1 : 1 - smooth(Math.min(1, (u - 1) / 2))
    }

    signal activated(var item)
    // El puntero entra (`on`) o sale de un elemento: la ventana lo precarga si se queda en él.
    signal hinted(var item, bool on)

    // Otra sección: vuelve al principio sin animar. La misma sección refrescada: conserva el sitio.
    onSeccionChanged: {
        animate = false
        index = 0
        pos = 0
        animate = true
    }
    onItemsChanged: {
        if (index >= items.length)
            index = Math.max(0, items.length - 1)
        regleta.requestPaint()
        prober.next()
    }
    Component.onCompleted: {
        pos = index
        animate = true
        prober.next()
    }
    onVisibleChanged: {
        if (visible)
            prober.next()
        else
            prober.stop()
    }

    function step(delta) {
        if (items.length)
            index = Math.max(0, Math.min(items.length - 1, index + delta))
    }

    Keys.onLeftPressed: step(-1)
    Keys.onRightPressed: step(1)
    Keys.onReturnPressed: if (currentItem) activated(currentItem)
    Keys.onEnterPressed: if (currentItem) activated(currentItem)

    WheelHandler {
        property real travelled: 0
        onWheel: event => {
            travelled += event.angleDelta.y + event.angleDelta.x
            const steps = Math.trunc(travelled / 120)
            if (steps !== 0) {
                root.step(-steps)
                travelled -= steps * 120
            }
        }
    }

    // Arrastrar la mesa la desplaza, como mover las fotos con la mano.
    DragHandler {
        id: drag
        target: null
        xAxis.enabled: true
        yAxis.enabled: false
        property int startIndex: 0
        onActiveChanged: if (active) startIndex = root.index
        onTranslationChanged: if (active && root.items.length)
            root.index = Math.max(0, Math.min(root.items.length - 1,
                                              startIndex - Math.round(translation.x / (root.colW * 0.6))))
    }

    // Sin cabecera de sección: la navegación ya dice dónde estás, y la posición la da la regleta,
    // abajo (ADR-23).

    // Color de la elegida, para el halo de la mesa.
    TintProbe {
        id: currentTint
        x: -width
        thumb: root.currentItem ? root.currentItem.thumb : ""
    }

    // ---- Colores de la regleta ----
    // Los tintes ya medidos los guarda Rust (`AppSettings.tintes`, `src/tintes.rs`): en memoria
    // para toda la sesión y en `<caché>/musicplayer/tintes.json`, así que al entrar en la sección
    // (o al reabrir la app) la regleta sale pintada de golpe. Una sola sonda recorre solo las
    // carátulas que faltan, de una en una (primero las cercanas a la elegida), con la miniatura de
    // 60 px, guarda el color y suelta la imagen. La clave es la URL sin el tamaño (`tintKey`).
    // Valores: "#rrggbb", o "" si no se pudo medir (eso solo en esta vista: se reintenta otro día).
    property var tintCache: loadTints()
    property int tintRevision: 0
    onTintRevisionChanged: regleta.requestPaint()

    function loadTints() {
        try {
            return JSON.parse(AppSettings.tintes()) || {}
        } catch (error) {
            return {}
        }
    }

    function tintKey(thumb) {
        return (thumb || "").replace(/=w\d+-h\d+[^\/=]*$/, "")
    }

    function tintOf(item) {
        const t = item ? tintCache[tintKey(item.thumb)] : undefined
        const base = t ? t : Theme.neutralTint
        if (!Theme.isGrafito)
            return base
        const c = Qt.lighter(base, 1.0)
        return Qt.hsla(c.hslHue < 0 ? 0.6 : c.hslHue, Math.min(0.16, c.hslSaturation * 0.3),
                       Math.max(0.32, Math.min(0.58, c.hslLightness)), 1)
    }

    Canvas {
        id: prober
        x: -width
        width: 8
        height: 8

        property string thumb: ""   // clave (sin tamaño)
        property string url: ""
        property bool busy: false

        function stop() {
            pause.stop()
            timeout.stop()
            repaint.stop()
            if (url !== "")
                unloadImage(url)
            url = ""
            busy = false
        }

        function store(color) {
            const hex = color ? color.toString() : ""
            root.tintCache[thumb] = hex
            if (hex !== "")
                AppSettings.guardarTinte(thumb, hex)
            if (url !== "")
                unloadImage(url)
            url = ""
            busy = false
            root.tintRevision++
            pause.restart()
        }

        function next() {
            if (busy || !root.visible)
                return
            const n = root.items.length
            for (let k = 0; k < n; ++k) {
                for (const i of k === 0 ? [root.index] : [root.index + k, root.index - k]) {
                    if (i < 0 || i >= n)
                        continue
                    const source = root.items[i].thumb || ""
                    const key = root.tintKey(source)
                    if (root.tintCache[key] !== undefined)
                        continue
                    thumb = key
                    busy = true
                    if (key === "") {
                        store(null)
                        return
                    }
                    url = source.replace(/=w\d+-h\d+/, "=w60-h60")
                    loadImage(url)
                    timeout.restart()
                    if (isImageLoaded(url))
                        repaint.restart()
                    return
                }
            }
        }

        onImageLoaded: repaint.restart()
        onAvailableChanged: if (available) repaint.restart()

        Timer {
            id: repaint
            interval: 0
            onTriggered: {
                prober.markDirty(Qt.rect(0, 0, prober.width, prober.height))
                prober.requestPaint()
            }
        }
        // Una carátula que no llega no detiene la regleta.
        Timer {
            id: timeout
            interval: 2500
            onTriggered: if (prober.busy) prober.store(null)
        }
        // Respiro entre una y otra: no compite con lo que se ve.
        Timer {
            id: pause
            interval: 40
            onTriggered: prober.next()
        }

        onPaint: {
            if (!busy || url === "" || !isImageLoaded(url))
                return
            timeout.stop()
            const ctx = getContext("2d")
            ctx.drawImage(url, 0, 0, width, height)
            const data = ctx.getImageData(0, 0, width, height).data
            // La misma media que `TintProbe`: los píxeles saturados pesan más.
            let r = 0, g = 0, b = 0, total = 0
            for (let i = 0; i < data.length; i += 4) {
                const weight = Math.max(data[i], data[i + 1], data[i + 2]) - Math.min(data[i], data[i + 1], data[i + 2]) + 12
                r += data[i] * weight
                g += data[i + 1] * weight
                b += data[i + 2] * weight
                total += weight
            }
            if (total === 0) {
                store(null)
                return
            }
            const mean = Qt.rgba(r / total / 255, g / total / 255, b / total / 255, 1)
            store(Qt.hsla(mean.hslHue, Math.min(1, mean.hslSaturation * 1.25),
                          Math.max(0.3, Math.min(0.6, mean.hslLightness)), 1))
        }
    }

    // S7 · Telón lateral (zona «estanterias»): la figura en la banda derecha, detrás de las fotos.
    Decorado {
        readonly property real floor: root.centerY + root.chosenSide / 2
        x: root.centerX + root.chosenSide * 0.72
        width: Math.max(0, root.width - x - Theme.margin)
        y: 8
        height: Math.max(0, floor - 8)
        zona: "estanterias"
        align: Qt.AlignRight
        valign: Qt.AlignTop
        minHeight: 160
        base: 0.3
        cap: 0.45
        edge: 0.12
        wanted: root.visible && root.items.length > 0
    }

    // Radio de las esquinas de cada carta (en su lado de mesa; la elegida lo escala con ella),
    // el mismo que el resto de carátulas (opción `esquinas`).
    readonly property real cardRadius: Theme.coverRadius(side)

    // Halo de luz sobre la mesa, detrás de la elegida, del color de su carátula: un charco ancho
    // y difuso que se funde con el ambiente, sin borde.
    RectangularShadow {
        x: root.centerX - width / 2
        y: root.centerY - height / 2 + root.side * 0.16
        width: root.chosenSide * 1.15
        height: root.chosenSide * 0.8
        radius: height / 2
        blur: root.side * 0.75
        spread: 0
        color: root.withAlpha(currentTint.tint, 0.5)
        visible: root.items.length > 0 && !Theme.ambientFlat

        Behavior on color { ColorAnimation { duration: Theme.animColor } }
    }

    // Con el prisma, un filo iridiscente quieto bajo la elegida, como en Lomos.
    Rectangle {
        visible: Theme.prismOn && root.items.length > 0
        x: root.centerX - width / 2
        y: root.centerY + root.chosenSide / 2 + 8
        width: root.chosenSide * 0.72
        height: 2
        radius: height / 2
        gradient: Theme.prismGradient
        opacity: 0.65
    }

    Item {
        id: table
        anchors.fill: parent

        Repeater {
            model: root.ring

            Item {
                id: card
                required property int index
                readonly property int at: index + root.ring * Math.round((root.pos - index) / root.ring)
                readonly property bool exists: at >= 0 && at < root.items.length
                readonly property var modelData: exists ? root.items[at] : root.emptyItem

                readonly property real d: at - root.pos
                readonly property real u: Math.abs(d)
                // 1 = la elegida, levantada; 0 = sobre la mesa.
                readonly property real c: 1 - root.smooth(Math.min(u, 1))
                // 1 = vecina de la elegida; 0 = lejos.
                readonly property real n: root.nearness(u)
                // Fila al tresbolillo: las pares detrás, las impares delante.
                readonly property int row: ((at % 2) + 2) % 2
                // Desorden fijo de cada foto: un giro leve y lo que se sale de la fila.
                readonly property real rz: ((at * 73) % 15 + 15) % 15 - 7
                readonly property real jitter: (((at * 37) % 9 + 9) % 9 - 4) / 100 * root.side

                // Sitio horizontal (con el claro de la elegida) y en la mesa (respecto al eje de
                // inclinación); al levantarse, la carta pasa de su sitio en la mesa al de la elegida.
                readonly property real dx: root.slotX(d)
                readonly property real yp: (row ? root.rowR : -root.rowR) + jitter
                readonly property real tiltRad: root.tilt * Math.PI / 180
                readonly property real px: root.centerX + dx
                readonly property real py: root.pivotY + yp * Math.cos(tiltRad) + (root.chosenY - root.pivotY - yp * Math.cos(tiltRad)) * c
                readonly property real pz: -yp * Math.sin(tiltRad) + (-root.lift + yp * Math.sin(tiltRad)) * c
                readonly property real s: 1 + (root.chosenScale - 1) * c

                readonly property bool shown: Math.abs(dx) < root.width / 2 + root.side
                readonly property bool near: exists && (shown || u < 2)
                // Las de los bordes se funden con el fondo.
                readonly property real edgeFade: Math.max(0, Math.min(1, (root.width / 2 + root.side * 0.6 - Math.abs(dx)) / root.side))

                visible: exists && shown && (edgeFade > 0 || c > 0.01)
                opacity: Math.max(edgeFade, c)
                // La elegida (y la que sube o baja) encima; en la mesa, la fila de delante y, en
                // cada fila, las más cercanas al centro.
                z: c > 0.01 ? 3000 + Math.round(c * 100) : 1000 + row * 500 - Math.round(u * 4)
                width: root.side
                height: root.side
                transform: Matrix4x4 {
                    // Las vecinas se inclinan un poco hacia ti: anticipan la elevación.
                    matrix: root.cardMatrix(card.px, card.py, card.pz,
                                            root.tilt * (1 - card.c) * (1 - 0.18 * card.n),
                                            card.rz * (1 - card.c), card.s)
                }

                Accessible.role: Accessible.Button
                Accessible.name: modelData.title + ", " + modelData.subtitle

                function select() {
                    if (at === root.index)
                        root.activated(modelData)
                    else
                        root.index = at
                    root.forceActiveFocus()
                }

                // Sombra sobre la mesa: corta y pegada en reposo; ancha, suave y más abajo al
                // levantarse, como una foto que se despega de la mesa.
                RectangularShadow {
                    anchors.fill: parent
                    anchors.topMargin: 3 + 16 * card.c
                    anchors.leftMargin: 3 + 4 * card.c
                    anchors.rightMargin: 3 + 4 * card.c
                    anchors.bottomMargin: -(5 + 16 * card.c)
                    radius: root.cardRadius
                    blur: 7 + 26 * card.c
                    spread: 0
                    color: Qt.rgba(0, 0, 0, 0.42 + 0.16 * card.c)
                }

                // La carátula a 226 px en todas y, encima, a 544 px solo en la elegida y sus
                // vecinas. Mientras llega la grande, se ve la pequeña.
                Cover {
                    anchors.fill: parent
                    thumb: card.modelData.thumb
                    pixels: 226
                    radius: root.cardRadius
                    load: card.near
                }
                Cover {
                    anchors.fill: parent
                    thumb: card.modelData.thumb
                    pixels: 544
                    radius: root.cardRadius
                    load: card.near && card.u < 1.5
                    visible: load
                    placeholder: false
                }

                // Brillo de foto: un reflejo diagonal arriba a la izquierda, algo más vivo al
                // levantarse (le da la luz).
                Rectangle {
                    anchors.fill: parent
                    radius: root.cardRadius
                    opacity: 0.7 + 0.3 * card.c
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.12) }
                        GradientStop { position: 0.32; color: "transparent" }
                    }
                }

                // Velo de profundidad: las vecinas apenas; cuanto más lejos, más se hunden en la
                // mesa. La elegida, sin velo.
                Rectangle {
                    anchors.fill: parent
                    radius: root.cardRadius
                    color: "black"
                    opacity: (1 - card.c) * (0.42 - 0.26 * card.n)
                }

                // Canto de luz fino, que no recuadra: tenue en la mesa, algo más al levantarse.
                Rectangle {
                    anchors.fill: parent
                    radius: root.cardRadius
                    color: "transparent"
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.07 + 0.11 * card.c)
                    antialiasing: true
                }

                HoverHandler {
                    cursorShape: Qt.PointingHandCursor
                    onHoveredChanged: root.hinted(card.modelData, hovered)
                }

                TapHandler {
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: card.select()
                }
                TapHandler {
                    acceptedButtons: Qt.RightButton
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: eventPoint => card.Window.window.openMenu(card.modelData, eventPoint.scenePosition)
                }
            }
        }
    }

    FocusedCaption {
        id: captions
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.centerY + root.chosenSide / 2 + root.captionGap
        width: parent.width - 2 * Theme.margin
        item: root.currentItem
    }

    // Regleta: una rayita del color de cada carátula; la elegida, más alta y con el filo blanco.
    // Pulsarla o arrastrarla salta a cualquier elemento; las flechas, de uno en uno.
    Row {
        visible: root.items.length > 1
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.min(captions.y + captions.height + root.rulerGap, root.height - height - 12)
        height: Theme.hit
        spacing: 16

        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: totalText.implicitWidth
            horizontalAlignment: Text.AlignRight
            text: root.index + 1
            color: Theme.text
            font.pixelSize: Theme.fontSmall
            font.weight: Font.DemiBold
            font.features: ({ "tnum": 1 })
        }

        Canvas {
            id: regleta
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(620, root.width * 0.48)
            height: 30
            activeFocusOnTab: true

            Accessible.role: Accessible.Slider
            Accessible.name: "Elegir entre " + root.items.length + " (" + (root.index + 1) + ")"
            Keys.onLeftPressed: root.step(-1)
            Keys.onRightPressed: root.step(1)

            readonly property int current: root.index
            readonly property color strokeColor: Theme.text
            readonly property bool grafito: Theme.isGrafito
            onCurrentChanged: requestPaint()
            onWidthChanged: requestPaint()
            onStrokeColorChanged: requestPaint()
            onGrafitoChanged: requestPaint()

            FocusRing {
                shown: regleta.activeFocus
                corner: Theme.radiusS
            }

            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                const n = root.items.length
                if (n === 0)
                    return
                const gap = width / n >= 4 ? 1 : 0
                const bw = (width - gap * (n - 1)) / n
                for (let i = 0; i < n; ++i) {
                    const dist = Math.abs(i - current)
                    const h = i === current ? height - 2 : dist < 4 ? 18 : 13
                    ctx.globalAlpha = i === current ? 1 : dist < 4 ? 0.9 : 0.55
                    ctx.fillStyle = root.tintOf(root.items[i]).toString()
                    ctx.fillRect(i * (bw + gap), height - h, Math.max(1, bw), h)
                }
                // La elegida, con el filo blanco alrededor.
                const x = current * (bw + gap)
                ctx.globalAlpha = 1
                ctx.strokeStyle = Theme.text.toString()
                ctx.lineWidth = 1.5
                ctx.strokeRect(x - 0.75, 1.25, Math.max(1, bw) + 1.5, height - 2)
            }

            MouseArea {
                anchors.fill: parent
                anchors.topMargin: -8
                anchors.bottomMargin: -8
                preventStealing: true
                cursorShape: Qt.PointingHandCursor
                function pick(x) {
                    const n = root.items.length
                    if (n)
                        root.index = Math.max(0, Math.min(n - 1, Math.floor(x / regleta.width * n)))
                }
                onPressed: mouse => {
                    pick(mouse.x)
                    root.forceActiveFocus()
                }
                onPositionChanged: mouse => { if (pressed) pick(mouse.x) }
            }
        }

        Text {
            id: totalText
            anchors.verticalCenter: parent.verticalCenter
            text: root.items.length
            color: Theme.textMuted
            font.pixelSize: Theme.fontSmall
            font.features: ({ "tnum": 1 })
        }
    }
}
