import QtQuick
import app.musicplayer

// Lo que el propietario ha fijado en Inicio (`Catalog.accesos`): hasta ocho fichas bajas sobre las
// recomendaciones. Van en la cabecera del Muro, que les pasa el teclado; se ordenan arrastrando o con
// Alt+← →. Abrir una hace lo mismo que su carátula en cualquier otro sitio (opción `clic`).
Item {
    id: root

    property var accesos: []
    // La elegida con el teclado o con un clic; -1, ninguna.
    property int elegida: -1
    property bool conFoco: false
    readonly property int columnas: 4
    readonly property int filas: Math.ceil(accesos.length / columnas)
    readonly property real hueco: 10
    readonly property real ancho: (width - (columnas - 1) * hueco) / columnas
    readonly property int alto: 56

    signal activated(var item, Item cara)
    signal elegido(int cual)
    signal hinted(var item, bool on)

    implicitHeight: filas > 0 ? filas * alto + (filas - 1) * hueco : 0

    // Arrastre: cuál, hacia dónde caería y cuánto se ha movido.
    property int lleva: -1
    property int destino: -1
    property point corrida
    property bool soltando: false

    function sitioX(i) { return (i % columnas) * (ancho + hueco) }
    function sitioY(i) { return Math.floor(i / columnas) * (alto + hueco) }
    // Dónde se ve la ficha `i` mientras se arrastra otra.
    function visto(i) {
        return lleva < 0 || i === lleva ? i : lleva < destino && i > lleva && i <= destino ? i - 1 : lleva > destino && i >= destino && i < lleva ? i + 1 : i
    }
    function suelta() {
        const de = lleva, a = destino
        soltando = true
        lleva = -1
        destino = -1
        if (de >= 0 && a >= 0 && a !== de) {
            Catalog.mueveAcceso(accesos[de], accesos[a])
            elegido(a)
        }
        Qt.callLater(() => { root.soltando = false })
    }

    Repeater {
        // Por número: al ordenarlas, las fichas se quedan y cambia lo que enseñan.
        model: root.accesos.length

        Item {
            id: ficha
            required property int index
            readonly property var suyo: root.accesos[index] || ({ title: "", thumb: "", kind: "" })
            readonly property bool llevada: root.lleva === index
            readonly property bool es: root.elegida === index
            x: llevada ? root.sitioX(index) + root.corrida.x : root.sitioX(root.visto(index))
            y: llevada ? root.sitioY(index) + root.corrida.y : root.sitioY(root.visto(index))
            z: llevada ? 2 : 1
            width: root.ancho
            height: root.alto
            Behavior on x { enabled: root.lleva >= 0 && !ficha.llevada && !root.soltando && !Theme.reducedMotion; NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }
            Behavior on y { enabled: root.lleva >= 0 && !ficha.llevada && !root.soltando && !Theme.reducedMotion; NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }

            Accessible.role: Accessible.Button
            Accessible.name: suyo.title
            Accessible.onPressAction: root.activated(suyo, cara)

            Rectangle {
                anchors.fill: parent
                radius: Theme.radiusM
                color: ficha.llevada || ficha.es ? Theme.controlActive : Theme.control
                opacity: ficha.llevada ? 0.92 : 1
                border.width: 1
                border.color: raton.containsMouse || ficha.es ? Theme.textMuted : Theme.glassBorder
                scale: !Theme.reducedMotion && raton.pressed && !raton.movida ? Theme.pressScale : 1
                Behavior on scale { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.animPress } }

                CaraHistoria {
                    id: cara
                    x: 6
                    anchors.verticalCenter: parent.verticalCenter
                    width: 44
                    height: 44
                    pixels: 120
                    redonda: ficha.suyo.kind === "artist"
                    pista: ({ title: ficha.suyo.title, artist: ficha.suyo.title, thumb: ficha.suyo.thumb })
                }
                Text {
                    anchors.left: cara.right
                    anchors.leftMargin: 12
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: ficha.suyo.title
                    color: Theme.text
                    font.pixelSize: Theme.fontBase
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                FocusRing { shown: ficha.es && root.conFoco; corner: parent.radius }
            }

            // Un `MouseArea` y no gestores: con `preventStealing` la lista no se queda el arrastre.
            MouseArea {
                id: raton
                property bool movida: false
                property point desde
                anchors.fill: parent
                hoverEnabled: true
                preventStealing: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: movida ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                onContainsMouseChanged: root.hinted(ficha.suyo, containsMouse)
                onPressed: event => {
                    movida = false
                    desde = mapToItem(root, event.x, event.y)
                }
                onPositionChanged: event => {
                    if (!(event.buttons & Qt.LeftButton))
                        return
                    const p = mapToItem(root, event.x, event.y)
                    if (!movida) {
                        if (Math.abs(p.x - desde.x) + Math.abs(p.y - desde.y) < 8)
                            return
                        movida = true
                        root.lleva = ficha.index
                    }
                    root.corrida = Qt.point(p.x - desde.x, p.y - desde.y)
                    const c = Math.max(0, Math.min(root.columnas - 1, Math.floor(p.x / (root.ancho + root.hueco))))
                    const f = Math.max(0, Math.min(root.filas - 1, Math.floor(p.y / (root.alto + root.hueco))))
                    root.destino = Math.min(root.accesos.length - 1, f * root.columnas + c)
                }
                onReleased: if (movida) root.suelta()
                onCanceled: if (movida) { root.lleva = -1; root.destino = -1 }
                onClicked: event => {
                    if (movida)
                        return
                    if (event.button === Qt.RightButton) {
                        ficha.Window.window.openMenu(ficha.suyo, mapToItem(null, event.x, event.y))
                        return
                    }
                    root.elegido(ficha.index)
                    if (Theme.singleClick)
                        root.activated(ficha.suyo, cara)
                }
                onDoubleClicked: event => {
                    if (!movida && event.button === Qt.LeftButton && !Theme.singleClick)
                        root.activated(ficha.suyo, cara)
                }
            }
        }
    }
}
