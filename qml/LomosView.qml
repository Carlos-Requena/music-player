import QtQuick
import QtQuick.Effects
import app.musicplayer

// Vista "Lomos": estantería de cajas en 3D. La elegida se ve casi de frente y más grande; sus
// vecinas, giradas hacia ella; el resto asoma como lomos apretados. Cada caja se refleja en
// el suelo y la elegida proyecta un halo de su color.
//
// Cada caja es un cuerpo con frontal y dos lomos que se proyectan con una matriz 4×4 propia
// (rotación en Y + perspectiva). La posición de la estantería es continua (`pos`): al
// desplazarse, cada caja interpola ángulo, tamaño y sitio, sin saltos al cruzar el centro.
FocusScope {
    id: root

    property var zonas: []
    // Sección (y categoría) que se ve: al cambiar, la estantería vuelve al principio. No se pinta.
    property string seccion: ""
    property int index: 0

    readonly property var items: Catalog.allItems(zonas)
    readonly property var currentItem: items.length ? items[Math.min(index, items.length - 1)] : null

    // Posición continua de la estantería; sigue a `index` con una animación.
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

    // Geometría, proporcional al espacio. Medidas tomadas del vídeo de referencia.
    readonly property real side: Math.max(80, Math.min(height * 0.34, width * 0.17, 320))
    readonly property real thickness: side * 0.11      // grosor de la caja (lomo)
    readonly property real centerScale: 1.35           // la elegida, más grande
    readonly property real centerTilt: 16              // giro leve que deja ver su lomo
    readonly property real centerGap: side * 0.17      // hueco a cada lado de la elegida
    readonly property real distance: side * 18         // distancia de la cámara (perspectiva suave)
    readonly property real centerX: width / 2
    readonly property real centerY: Math.max(70 + side * centerScale / 2, height * 0.4)
    readonly property real reflection: 0.38            // alto del reflejo respecto a la caja

    // Ángulo (grados) y escala de la caja a `u` puestos del centro.
    function angleAt(u) {
        return u <= 1 ? 50 * u : u <= 2 ? 50 + 28 * (u - 1) : 78
    }
    function scaleAt(u) {
        return u >= 1 ? 1 : centerScale + (1 - centerScale) * u
    }
    // Ángulo con signo para un desplazamiento continuo `d` (negativo = izquierda): monótono y
    // continuo, así una caja que cruza el centro gira sin saltos.
    function signedAngle(d) {
        const u = Math.abs(d)
        const tilt = centerTilt * Math.max(0, 1 - u)
        return (d < 0 ? angleAt(u) : -angleAt(u)) + tilt
    }

    // Extremos horizontales proyectados de una caja girada `a` grados con escala `s`,
    // relativos a su eje. Se usan para encajar los lomos sin huecos ni solapes.
    function extents(a, s) {
        const r = a * Math.PI / 180
        const c = Math.cos(r), n = Math.sin(r)
        const w = side * s / 2, t = thickness * s / 2
        let lo = 1e9, hi = -1e9
        for (const bx of [-w, w]) {
            for (const bz of [-t, t]) {
                const x = bx * c - bz * n
                const z = bx * n + bz * c
                const p = x * distance / (distance + z)
                lo = Math.min(lo, p)
                hi = Math.max(hi, p)
            }
        }
        return [lo, hi]
    }

    // Distancia al centro del eje de la caja a `k` puestos (k entero), hacia la derecha.
    // Por simetría vale para la izquierda cambiando el signo.
    readonly property var slots: {
        const out = [0]
        let edge = extents(-centerTilt, centerScale)[1]
        for (let k = 1; k <= 14; ++k) {
            const e = extents(-angleAt(k), 1)
            const gap = k === 1 ? centerGap : 0
            const axis = edge + gap - e[0]
            out.push(axis)
            edge = axis + e[1]
        }
        return out
    }

    // Cajas que caben a cada lado sin salirse del escenario.
    readonly property int perSide: {
        const room = width / 2 - 16
        let k = 0
        while (k < 13 && slots[k + 1] + extents(-angleAt(k + 1), 1)[1] <= room)
            ++k
        return k
    }

    function slotAt(u) {
        const k = Math.floor(u)
        if (k >= slots.length - 1)
            return slots[slots.length - 1]
        return slots[k] + (slots[k + 1] - slots[k]) * (u - k)
    }

    // Matriz que lleva el plano local (u, v) de una cara a la pantalla. La cara empieza en
    // el punto `o` del cuerpo de la caja y avanza según `du` y `dv` (vectores 3D, en el
    // espacio de la caja sin girar, con z hacia el fondo). Luego se gira `a` grados en Y, se
    // escala, se lleva a (X, Y) y se proyecta con la cámara delante del eje de la caja.
    function faceMatrix(o, du, dv, a, s, X, Y) {
        const r = a * Math.PI / 180
        const c = Math.cos(r), n = Math.sin(r)
        function rot(v) { return [s * (v[0] * c - v[2] * n), s * v[1], s * (v[0] * n + v[2] * c)] }
        const p = rot(o), u = rot(du), v = rot(dv)
        const D = distance
        return Qt.matrix4x4(
            u[0] + X * u[2] / D, v[0] + X * v[2] / D, 0, p[0] + X * (1 + p[2] / D),
            u[1] + Y * u[2] / D, v[1] + Y * v[2] / D, 0, p[1] + Y * (1 + p[2] / D),
            0, 0, 0, 0,
            u[2] / D, v[2] / D, 0, 1 + p[2] / D)
    }

    function withAlpha(c, alpha) {
        return Qt.rgba(c.r, c.g, c.b, alpha)
    }

    signal activated(var item)
    // El puntero entra (`on`) o sale de un elemento: la ventana lo precarga si se queda en él.
    signal hinted(var item, bool on)

    // Otra sección: vuelve al principio sin animar. La misma sección refrescada (la caché y
    // luego la red): conserva el sitio.
    onSeccionChanged: {
        animate = false
        index = 0
        pos = 0
        animate = true
    }
    onItemsChanged: if (index >= items.length) index = Math.max(0, items.length - 1)
    Component.onCompleted: {
        pos = index
        animate = true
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

    // Sin cabecera de sección: la navegación ya dice dónde estás, y la posición la da la barra de
    // recorrer, abajo (ADR-23).

    // Color de la elegida, para el halo del suelo.
    TintProbe {
        id: currentTint
        x: -width
        thumb: root.currentItem ? root.currentItem.thumb : ""
    }

    // S7 · Telón lateral (zona «estanterias»): la figura en la banda derecha, pegada arriba y
    // detrás de las cajas, que la tapan por abajo como un telón. Lejos de la mascota.
    Decorado {
        readonly property real floor: root.centerY + root.side * root.centerScale / 2
        x: root.centerX + root.side * root.centerScale * 0.9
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

    // Halo de luz en el suelo, bajo la caja elegida.
    RectangularShadow {
        x: root.centerX - width / 2
        y: root.centerY + root.side * root.centerScale / 2 - height / 2
        width: root.side * root.centerScale * 0.95
        height: root.side * 0.12
        radius: height / 2
        blur: root.side * 0.3
        spread: root.side * 0.02
        color: root.withAlpha(Qt.lighter(currentTint.tint, 1.6), 0.75)
        visible: root.items.length > 0

        Behavior on color { ColorAnimation { duration: Theme.animMove } }
    }

    // Con el prisma, el halo del suelo gana un filo iridiscente quieto bajo la elegida.
    Rectangle {
        visible: Theme.prismOn && root.items.length > 0
        x: root.centerX - width / 2
        y: root.centerY + root.side * root.centerScale / 2 - height / 2
        width: root.side * root.centerScale * 0.8
        height: Math.max(3, root.side * 0.025)
        radius: height / 2
        gradient: Theme.prismGradient
        opacity: 0.6
    }

    // Cajas que existen: las que caben a cada lado y unas pocas más, no una por elemento (una
    // sección con cientos de álbumes creaba cientos de cajas, con su sonda de color cada una).
    // Cada caja `k` del anillo muestra el elemento `at` más cercano a la posición con `at ≡ k`
    // (módulo `ring`): al avanzar uno, solo la caja que sale por un lado pasa al otro, y lo hace
    // lejos del centro, donde ya no se ve.
    readonly property int ring: 2 * (perSide + 3) + 1
    readonly property var emptyItem: ({ title: "", subtitle: "", thumb: "" })

    Item {
        id: shelf
        anchors.fill: parent

        Repeater {
            model: root.ring

            Item {
                id: box
                required property int index
                readonly property int at: index + root.ring * Math.round((root.pos - index) / root.ring)
                readonly property bool exists: at >= 0 && at < root.items.length
                readonly property var modelData: exists ? root.items[at] : root.emptyItem

                readonly property real d: at - root.pos
                readonly property real u: Math.abs(d)
                readonly property bool shown: u < root.perSide + 1
                readonly property bool near: exists && u <= root.perSide + 2
                readonly property real a: root.signedAngle(d)
                readonly property real s: root.scaleAt(u)
                readonly property real bx: root.centerX + (d < 0 ? -1 : 1) * root.slotAt(u)
                readonly property real by: root.centerY
                readonly property real w: root.side
                readonly property real t: root.thickness
                // Lo que pasa del último puesto se desvanece.
                readonly property real fadeOut: Math.max(0, Math.min(1, root.perSide + 1 - u))
                readonly property color tint: probe.tint

                visible: exists && shown && fadeOut > 0
                opacity: fadeOut
                z: 1000 - Math.round(u * 10)

                Accessible.role: Accessible.Button
                Accessible.name: modelData.title + ", " + modelData.subtitle

                function select() {
                    if (at === root.index)
                        root.activated(modelData)
                    else
                        root.index = at
                    root.forceActiveFocus()
                }

                // ---- Reflejos (debajo de las caras) ----

                // Frontal reflejado: la carátula volteada que nace del borde inferior y se funde
                // hacia abajo. Un sombreador (`shaders/reflejo.frag`) que lee la textura de la
                // carátula pequeña de la caja: antes era una capa con máscara por caja, con su propia
                // copia de la imagen.
                ShaderEffect {
                    readonly property Image picture: cover.picture
                    width: box.w
                    height: box.w * root.reflection
                    transform: Matrix4x4 {
                        matrix: root.faceMatrix([-box.w / 2, box.w / 2, -box.t / 2], [1, 0, 0], [0, 1, 0],
                                                box.a, box.s, box.bx, box.by)
                    }
                    opacity: 0.3
                    property var source: picture
                    property real ratio: root.reflection
                    property real loaded: picture.status === Image.Ready ? 1 : 0
                    // Recorte al centro si la carátula no es cuadrada (miniaturas de vídeo).
                    readonly property real aspect: picture.implicitHeight > 0 ? picture.implicitWidth / picture.implicitHeight : 1
                    property real cropX: Math.min(1, 1 / aspect)
                    property real cropY: Math.min(1, aspect)
                    property color base: Qt.darker(box.tint, 1.4)
                    fragmentShader: "qrc:/qt/qml/app/musicplayer/shaders/reflejo.frag.qsb"
                }

                // Lomos reflejados: su color fundiéndose hacia abajo.
                Repeater {
                    model: [{ side: -1 }, { side: 1 }]

                    Rectangle {
                        required property var modelData
                        readonly property bool isLeft: modelData.side < 0
                        visible: isLeft ? box.a > 0.5 : box.a < -0.5
                        width: box.t
                        height: box.w * root.reflection
                        transform: Matrix4x4 {
                            matrix: isLeft
                                ? root.faceMatrix([-box.w / 2, box.w / 2, box.t / 2], [0, 0, -1], [0, 1, 0],
                                                  box.a, box.s, box.bx, box.by)
                                : root.faceMatrix([box.w / 2, box.w / 2, -box.t / 2], [0, 0, 1], [0, 1, 0],
                                                  box.a, box.s, box.bx, box.by)
                        }
                        gradient: Gradient {
                            GradientStop { position: 0; color: root.withAlpha(Qt.darker(box.tint, 1.3), 0.3) }
                            GradientStop { position: 0.5; color: root.withAlpha(Qt.darker(box.tint, 1.3), 0.05) }
                            GradientStop { position: 1; color: "transparent" }
                        }
                    }
                }

                // ---- Lomos ----
                Repeater {
                    model: [{ side: -1 }, { side: 1 }]

                    Rectangle {
                        id: spine
                        required property var modelData
                        readonly property bool isLeft: modelData.side < 0
                        // Solo se ve el lomo que mira a la cámara.
                        visible: isLeft ? box.a > 0.5 : box.a < -0.5
                        width: box.t
                        height: box.w
                        color: Qt.darker(box.tint, 1.2)
                        antialiasing: true
                        transform: Matrix4x4 {
                            matrix: spine.isLeft
                                ? root.faceMatrix([-box.w / 2, -box.w / 2, box.t / 2], [0, 0, -1], [0, 1, 0],
                                                  box.a, box.s, box.bx, box.by)
                                : root.faceMatrix([box.w / 2, -box.w / 2, -box.t / 2], [0, 0, 1], [0, 1, 0],
                                                  box.a, box.s, box.bx, box.by)
                        }

                        // Volumen: luz en el canto delantero, sombra en el trasero.
                        Rectangle {
                            anchors.fill: parent
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0; color: spine.isLeft ? Qt.rgba(0, 0, 0, 0.30) : Qt.rgba(1, 1, 1, 0.22) }
                                GradientStop { position: 0.5; color: "transparent" }
                                GradientStop { position: 1; color: spine.isLeft ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(0, 0, 0, 0.30) }
                            }
                        }

                        // Cantos de plástico arriba y abajo.
                        Rectangle { width: parent.width; height: Math.max(1, box.w * 0.012); color: Qt.rgba(1, 1, 1, 0.18) }
                        Rectangle { y: parent.height - height; width: parent.width; height: Math.max(1, box.w * 0.012); color: Qt.rgba(0, 0, 0, 0.3) }

                        Text {
                            anchors.centerIn: parent
                            width: spine.height - box.w * 0.12
                            height: spine.width
                            rotation: 90
                            text: box.modelData.title
                            color: Theme.text
                            font.pixelSize: Math.max(8, Math.round(box.t * 0.42))
                            font.weight: Font.DemiBold
                            font.letterSpacing: 0.4
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
                        }

                        TapHandler { onTapped: box.select() }
                        TapHandler {
                            acceptedButtons: Qt.RightButton
                            onTapped: eventPoint => box.Window.window.openMenu(box.modelData, eventPoint.scenePosition)
                        }
                    }
                }

                // ---- Frontal ----
                Item {
                    id: front
                    width: box.w
                    height: box.w
                    transform: Matrix4x4 {
                        matrix: root.faceMatrix([-box.w / 2, -box.w / 2, -box.t / 2], [1, 0, 0], [0, 1, 0],
                                                box.a, box.s, box.bx, box.by)
                    }

                    // Queda tapado por la carátula.
                    TintProbe {
                        id: probe
                        thumb: box.near ? box.modelData.thumb : ""
                    }

                    // La carátula a 226 px en todas las cajas cercanas y, encima, a 544 px solo en la
                    // elegida y sus vecinas: las de los lados se ven como una franja estrecha y
                    // pedirlas a 544 px costaba ~1,2 MB cada una. Mientras llega la grande, se ve la
                    // pequeña.
                    Cover {
                        id: cover
                        anchors.fill: parent
                        thumb: box.modelData.thumb
                        pixels: 226
                        load: box.near
                    }
                    Cover {
                        anchors.fill: parent
                        thumb: box.modelData.thumb
                        pixels: 544
                        load: box.near && box.u < 2.5
                        visible: load
                        placeholder: false
                    }

                    // Brillo del plástico: reflejo diagonal arriba a la izquierda.
                    Rectangle {
                        anchors.fill: parent
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.10) }
                            GradientStop { position: 0.35; color: Qt.rgba(1, 1, 1, 0.03) }
                            GradientStop { position: 0.36; color: "transparent" }
                        }
                    }
                    Rectangle {
                        anchors.fill: parent
                        gradient: Gradient {
                            GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.08) }
                            GradientStop { position: 0.25; color: "transparent" }
                            GradientStop { position: 0.8; color: "transparent" }
                            GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.18) }
                        }
                    }

                    // Marco de la caja, del color de la carátula.
                    Rectangle {
                        anchors.fill: parent
                        color: "transparent"
                        border.width: Math.max(1.5, box.w * 0.014)
                        border.color: root.withAlpha(Qt.lighter(box.tint, 1.35), 0.85)
                        antialiasing: true
                    }

                    // Las de los lados, algo más oscuras.
                    Rectangle {
                        anchors.fill: parent
                        color: "black"
                        opacity: 0.2 * Math.min(1, box.u)
                    }

                    HoverHandler {
                        cursorShape: Qt.PointingHandCursor
                        onHoveredChanged: root.hinted(box.modelData, hovered)
                    }

                    TapHandler { onTapped: box.select() }
                    TapHandler {
                        acceptedButtons: Qt.RightButton
                        onTapped: eventPoint => box.Window.window.openMenu(box.modelData, eventPoint.scenePosition)
                    }
                }
            }
        }
    }

    FocusedCaption {
        id: captions
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.centerY + root.side * root.centerScale / 2 + 22
        width: parent.width - 2 * Theme.margin
        item: root.currentItem
    }

    // Barra para recorrer la estantería: arrastrarla salta a cualquier álbum o playlist; las
    // flechas, de uno en uno.
    Row {
        visible: root.items.length > 1
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.min(captions.y + captions.height + 30, root.height - height - 12)
        height: Theme.hit
        spacing: 16

        // Posición de la elegida y total (lo que antes iba en la cabecera, «1 / 60»).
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

        Slider {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(560, root.width * 0.5)
            label: Theme.tf("Elegir entre {0} ({1})", root.items.length, root.index + 1)
            fill: Theme.textFaint
            stepSize: 1 / Math.max(1, root.items.length - 1)
            value: root.index / Math.max(1, root.items.length - 1)
            onMoved: value => root.index = Math.round(value * (root.items.length - 1))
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
