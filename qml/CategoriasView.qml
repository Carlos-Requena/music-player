import QtQuick
import QtQuick.Effects
import app.musicplayer

// Explorar en Muro: una tarjeta por categoría (cada zona: «Recomendados», «Álbumes y singles
// nuevos»…) con un mosaico de sus carátulas y el nombre encima, sobre un degradado. Todas juntas
// llenan la ventana (ADR-33): la primera, el doble de ancha y de alta, y las demás la rodean; si no
// caben, se desplaza. Al pasar el ratón la tarjeta se levanta, se inclina apenas y brilla con el
// color de su carátula; la del teclado lleva el aro blanco, como en el Muro (ADR-23). Al pulsarla se
// abre como un detalle.
FocusScope {
    id: root

    property var zonas: []
    // Tarjeta elegida con el teclado (y la que abre Intro). `index` para `--index` y `jump`.
    property int index: 0
    // Tarjeta bajo el ratón, o -1: solo brilla esa. Sin el brillo al pasar el ratón (opción
    // `brillo`), no cuenta.
    property int hovered: -1
    readonly property int pointed: Theme.hoverGlow ? hovered : -1

    // Una tarjeta por zona con algo dentro; el elemento lleva la zona entera para abrirla.
    readonly property var cards: zonas.filter(zona => zona.items.length > 0).map(zona => ({
        kind: "zona",
        title: zona.titulo,
        subtitle: count(zona.items),
        thumb: zona.items[0].thumb,
        zona: zona
    }))
    readonly property var currentItem: cards.length ? cards[Math.min(index, cards.length - 1)] : null

    // Alto que tapa la cápsula por abajo.
    property real bottomInset: 0
    // Opciones › Pantallas › Carátulas del Muro.
    readonly property int cols: {
        const size = AppSettings.opcion("caratulas", AppSettings.revision)
        return size === "pequenas" ? 5 : size === "grandes" ? 3 : 4
    }
    readonly property real margin: Theme.margin
    readonly property real gap: 20
    readonly property real tile: (width - 2 * margin - (cols - 1) * gap) / cols
    // Sitio de cada tarjeta en el mosaico (columna, fila, ancho y alto en casillas): la primera ocupa
    // 2 × 2, las siguientes se reparten las dos filas de su derecha y el resto va por filas debajo.
    // Cada fila se estira hasta el borde: nunca queda un hueco.
    readonly property var sitios: {
        const n = cards.length, out = []
        if (n === 0)
            return out
        const reparte = (cuantas, c0, f, h) => {
            const w = (cols - c0) / cuantas
            for (let i = 0; i < cuantas; ++i)
                out.push({ c: c0 + i * w, f: f, w: w, h: h })
        }
        if (n < 3) {
            reparte(n, 0, 0, 2)
            return out
        }
        out.push({ c: 0, f: 0, w: 2, h: 2 })
        const lado = Math.min(n - 1, 2 * (cols - 2)), abajo = Math.floor(lado / 2)
        reparte(lado - abajo, 2, 0, 1)
        reparte(abajo, 2, 1, 1)
        let quedan = n - 1 - lado
        for (let f = 2; quedan > 0; ++f) {
            const toca = Math.min(cols, quedan)
            reparte(toca, 0, f, 1)
            quedan -= toca
        }
        return out
    }
    readonly property int filas: sitios.reduce((m, s) => Math.max(m, s.f + s.h), 0)
    // Alto de casilla: el que llena la ventana, sin aplastar ni estirar demasiado las tarjetas.
    readonly property real alto: filas === 0 ? 0 : Math.max(tile * 0.62, Math.min(tile * 1.05,
        (height - bottomInset - flick.topMargin - 12 - (filas - 1) * gap) / filas))

    signal activated(var item)

    onCardsChanged: index = Math.min(index, Math.max(0, cards.length - 1))
    onIndexChanged: reveal()

    // «20 canciones», «24 álbumes»; si mezcla tipos, «12 elementos».
    function count(items) {
        const names = { song: ["canción", "canciones"], album: ["álbum", "álbumes"],
                        playlist: ["lista", "listas"], artist: ["artista", "artistas"] }
        const kind = items.every(item => item.kind === items[0].kind) ? items[0].kind : ""
        const name = names[kind] || ["elemento", "elementos"]
        return items.length + " " + name[items.length === 1 ? 0 : 1]
    }

    function step(delta) {
        if (cards.length)
            index = Math.max(0, Math.min(cards.length - 1, index + delta))
    }

    // Lleva la fila de la tarjeta elegida a la vista.
    function reveal() {
        const sitio = sitios[index]
        if (!sitio)
            return
        const top = sitio.f * (alto + gap) - flick.topMargin
        const bottom = top + sitio.h * (alto + gap) + flick.topMargin + bottomInset
        if (top < flick.contentY)
            flick.contentY = Math.max(-flick.topMargin, top)
        else if (bottom > flick.contentY + flick.height)
            flick.contentY = bottom - flick.height
    }

    Keys.onLeftPressed: step(-1)
    Keys.onRightPressed: step(1)
    Keys.onUpPressed: vecina(-1)
    Keys.onDownPressed: vecina(1)
    Keys.onReturnPressed: if (currentItem) activated(currentItem)
    Keys.onEnterPressed: if (currentItem) activated(currentItem)

    // La tarjeta de encima o de debajo de la elegida, la que caiga más cerca en horizontal.
    function vecina(delta) {
        const s = sitios[index]
        if (!s)
            return
        const fila = delta > 0 ? s.f + s.h : s.f - 1
        let mejor = -1, cerca = 1e9
        sitios.forEach((o, i) => {
            const d = Math.abs(o.c - s.c)
            if (i !== index && o.f <= fila && fila < o.f + o.h && d < cerca) { cerca = d; mejor = i }
        })
        if (mejor >= 0)
            index = mejor
    }

    Flickable {
        id: flick
        anchors.fill: parent
        // Hueco arriba y abajo para que el brillo y el aumento no se corten.
        topMargin: 28
        bottomMargin: Math.max(24, root.bottomInset + 12)
        contentWidth: width
        contentHeight: grid.height
        transform: Matrix4x4 {
            matrix: Theme.plane(flick.width, flick.height, -Camara.y * 6 * Theme.bend, Camara.x * 7 * Theme.bend, 0, 1700)
        }
        clip: true

        WheelScroll { view: flick; behaviorAnimates: true }
        boundsBehavior: Flickable.StopAtBounds

        Behavior on contentY {
            enabled: !Theme.reducedMotion
            NumberAnimation {
                duration: Theme.animMove
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.easeOutCurve
            }
        }

        Item {
            id: grid
            x: root.margin
            width: root.width - 2 * root.margin
            height: root.filas * (root.alto + root.gap) - root.gap

            Repeater {
                model: root.cards

                Item {
                    id: card
                    required property var modelData
                    required property int index

                    readonly property bool lit: root.pointed === index
                    // La del teclado.
                    readonly property bool focused: root.activeFocus && root.index === index
                    readonly property color glow: Theme.glow(probe.tint)
                    // Opción `esquinas`.
                    readonly property real corner: Theme.coverRadius(root.tile)
                    readonly property var sitio: root.sitios[index] || { c: 0, f: 0, w: 1, h: 1 }
                    // Hacia el ratón, muy poco: las tarjetas son grandes.
                    property real mx: cardHover.hovered && Theme.bend > 0 ? Math.max(-0.5, Math.min(0.5, cardHover.point.position.x / width - 0.5)) : 0
                    property real my: cardHover.hovered && Theme.bend > 0 ? Math.max(-0.5, Math.min(0.5, cardHover.point.position.y / height - 0.5)) : 0
                    Behavior on mx { SmoothedAnimation { velocity: -1; duration: 240 } }
                    Behavior on my { SmoothedAnimation { velocity: -1; duration: 240 } }
                    readonly property real giro: Theme.bend > 0 ? 4 + 6 * Theme.bend : 0

                    x: sitio.c * (root.tile + root.gap)
                    y: sitio.f * (root.alto + root.gap)
                    width: sitio.w * (root.tile + root.gap) - root.gap
                    height: sitio.h * (root.alto + root.gap) - root.gap
                    z: lit || focused ? 2 : 1
                    scale: (!Theme.reducedMotion && cardTap.pressed ? Theme.pressScale : 1) * (lit || focused ? 1.02 : 1)
                    transform: Matrix4x4 {
                        matrix: Theme.plane(card.width, card.height, -card.my * card.giro, card.mx * card.giro, rebote.valor * 110, 1200)
                    }
                    Rebote { id: rebote }

                    Accessible.role: Accessible.Button
                    Accessible.name: modelData.title + ", " + modelData.subtitle
                    Accessible.onPressAction: root.activated(modelData)

                    Behavior on scale { enabled: !Theme.reducedMotion; SpringAnimation { spring: Theme.springStiff; damping: Theme.springDamp; epsilon: 0.001 } }

                    // Debajo de la carátula: debe pintarse para dar el color, aunque no se vea. En el
                    // centro, porque por las esquinas redondeadas asomaba.
                    TintProbe {
                        id: probe
                        anchors.centerIn: parent
                        thumb: card.modelData.thumb
                    }

                    RectangularShadow {
                        anchors.fill: parent
                        radius: card.corner
                        blur: 44
                        spread: 4
                        color: card.glow
                        opacity: card.lit ? 0.75 : 0
                        Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
                    }

                    // Mosaico: tantas carátulas de la categoría como quepan casi cuadradas; al pasar
                    // el ratón se acercan un poco, cada una dentro de su sitio.
                    Item {
                        id: mosaico
                        anchors.fill: parent
                        readonly property int n: card.modelData.zona.items.length
                        readonly property int cc: n < 4 ? 1 : Math.max(2, Math.min(4, Math.round(width / 230)))
                        readonly property int ff: Math.max(1, Math.min(Math.floor(n / cc), Math.round(height / Math.max(1, width / cc))))
                        property real zoom: card.lit ? 1.08 : 1
                        Behavior on zoom { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.animSheet * 2; easing.type: Easing.OutCubic } }
                        Repeater {
                            model: mosaico.cc * mosaico.ff
                            Cover {
                                required property int index
                                readonly property int c: index % mosaico.cc
                                readonly property int f: Math.floor(index / mosaico.cc)
                                readonly property bool der: c === mosaico.cc - 1
                                readonly property bool aba: f === mosaico.ff - 1
                                x: c * width
                                y: f * height
                                width: mosaico.width / mosaico.cc
                                height: mosaico.height / mosaico.ff
                                radius: card.corner
                                corners: Qt.vector4d(c === 0 && f === 0 ? 1 : 0, der && f === 0 ? 1 : 0, der && aba ? 1 : 0, c === 0 && aba ? 1 : 0)
                                zoom: mosaico.zoom
                                thumb: card.modelData.zona.items[index] ? card.modelData.zona.items[index].thumb : ""
                                pixels: mosaico.cc === 1 ? 544 : 320
                            }
                        }
                    }

                    // Degradado del fondo de la skin para que el nombre se lea sobre cualquier carátula.
                    Rectangle {
                        anchors.fill: parent
                        radius: card.corner
                        gradient: Gradient {
                            GradientStop { position: 0.3; color: Qt.rgba(Theme.ground.r, Theme.ground.g, Theme.ground.b, 0) }
                            GradientStop { position: 0.68; color: Qt.rgba(Theme.ground.r, Theme.ground.g, Theme.ground.b, 0.76) }
                            GradientStop { position: 1.0; color: Qt.rgba(Theme.ground.r, Theme.ground.g, Theme.ground.b, 0.94) }
                        }
                    }

                    // Brillo: un reflejo de luz arriba y el borde del color de la carátula.
                    Rectangle {
                        anchors.fill: parent
                        radius: card.corner
                        opacity: card.lit ? 1 : 0
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: Qt.rgba(card.glow.r, card.glow.g, card.glow.b, 0.22) }
                            GradientStop { position: 0.45; color: Qt.rgba(card.glow.r, card.glow.g, card.glow.b, 0) }
                        }
                        border.width: 1.5
                        border.color: Qt.rgba(card.glow.r, card.glow.g, card.glow.b, 0.85)
                        Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
                    }

                    // S17: «Recomendados» (la primera, la personal) lleva un filo prismático
                    // arriba; el brillo al pasar el ratón sigue siendo del color de su carátula.
                    Rectangle {
                        visible: Theme.prismOn && card.modelData.title === "Recomendados"
                        x: card.corner
                        y: 0
                        width: parent.width - 2 * card.corner
                        height: 2
                        radius: height / 2
                        gradient: Theme.prismGradient
                    }

                    // Aro de la tarjeta del teclado, como el del Muro.
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: -4
                        radius: card.corner + 4
                        color: "transparent"
                        border.width: Theme.cursorWidth
                        border.color: Theme.text
                        opacity: card.focused ? 1 : 0
                        visible: opacity > 0.001

                        Behavior on opacity {
                            enabled: !Theme.reducedMotion
                            NumberAnimation {
                                duration: Theme.animFast
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Theme.easeOutCurve
                            }
                        }
                    }

                    Column {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: Math.round(root.tile * 0.07)
                        spacing: 4

                        Text {
                            width: parent.width
                            text: card.modelData.title
                            color: Theme.text
                            font.pixelSize: card.sitio.w * card.sitio.h >= 4 ? Theme.fontTitle : Theme.fontHeading
                            font.weight: Font.Bold
                            wrapMode: Text.WordWrap
                            maximumLineCount: 3
                            elide: Text.ElideRight
                            lineHeight: 1.05
                        }

                        Text {
                            width: parent.width
                            text: card.modelData.subtitle
                            color: Theme.textMuted
                            font.pixelSize: Theme.fontSmall
                            elide: Text.ElideRight
                        }
                    }

                    HoverHandler {
                        id: cardHover
                        cursorShape: Qt.PointingHandCursor
                        onHoveredChanged: {
                            if (hovered)
                                root.hovered = card.index
                            else if (root.hovered === card.index)
                                root.hovered = -1
                        }
                    }

                    TapHandler {
                        id: cardTap
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: {
                            Onda.lanzar(card)
                            root.index = card.index
                            root.forceActiveFocus()
                            root.activated(card.modelData)
                        }
                    }
                }
            }
        }
    }
}
