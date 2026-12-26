import QtQuick
import app.musicplayer

// Una lista con reglas escrita como una frase (`Reglas.frase`): las palabras corren como un texto y las
// fichas, en el color de acento, se pulsan para cambiarlas. Los números se escriben encima.
Flow {
    id: root

    property var lista: ({ reglas: [], orden: "oidas", tope: 50 })
    signal cambia(var lista)

    // Las palabras y las fichas, una a una para que el renglón se parta donde toca. La puntuación va
    // pegada a la ficha de delante, y `hueco` es el espacio que sigue.
    readonly property var piezas: {
        const out = []
        for (const parte of Reglas.frase(lista, true)) {
            if (parte.texto === undefined) {
                out.push(Object.assign({ cola: "", hueco: false }, parte))
                continue
            }
            // En japonés no hay espacios: cada carácter puede acabar renglón.
            const trozos = Theme.lang === "ja" ? parte.texto.split("") : parte.texto.split(/(\s+)/)
            for (const trozo of trozos) {
                if (trozo === "")
                    continue
                const ultima = out[out.length - 1]
                if (/^\s+$/.test(trozo)) {
                    if (ultima)
                        ultima.hueco = true
                } else if (ultima && !ultima.hueco && /^[,.:、。]/.test(trozo))
                    ultima.cola += trozo
                else
                    out.push({ palabra: trozo, cola: "", hueco: false })
            }
        }
        return out
    }
    readonly property int espacio: 7

    function pon(regla, campo, valor) {
        const nueva = Object.assign({}, lista, { reglas: lista.reglas.map(r => Object.assign({}, r)) })
        if (regla < 0)
            nueva[campo] = campo === "tope" ? Number(valor) : valor
        else {
            const r = nueva.reglas[regla]
            r[campo] = campo === "n" ? Math.max(1, Math.min(999, Number(valor) || 1)) : valor
            // «Solo una vez» no lleva número; al volver a «más de», uno.
            if (r.que === "veces" && !r.n)
                r.n = 10
        }
        cambia(nueva)
    }
    function quita(regla) {
        cambia(Object.assign({}, lista, { reglas: lista.reglas.filter((r, i) => i !== regla) }))
    }
    function menu(pieza, sitio) {
        const suya = pieza.regla >= 0 ? lista.reglas[pieza.regla] : lista
        const ahora = String(suya[pieza.ficha.campo])
        const opciones = Reglas.opciones(pieza.ficha, suya).map(o => ({ id: "v:" + o.id, label: o.label, checked: o.id === ahora }))
        if (pieza.regla >= 0)
            opciones.push({ id: "quita", label: Theme.t("Quitar esta regla"), icon: Theme.iconTrash })
        abre(Theme.t("Cambiar"), opciones, sitio, id => id === "quita" ? quita(pieza.regla) : pon(pieza.regla, pieza.ficha.campo, id.slice(2)))
    }
    function abre(titulo, opciones, sitio, elige) {
        root.Window.window.openMenu({ kind: "elige", title: titulo, opciones: opciones, elige: elige }, sitio.mapToItem(null, 0, sitio.height + 4))
    }

    // Al cambiar una ficha la frase se rehace: el foco vuelve a la que tenía el mismo sitio o, al añadir una
    // regla, va a la suya.
    property int enfocada: -1
    property int nueva: -1
    onPiezasChanged: {
        const donde = enfocada, regla = nueva
        nueva = -1
        if (donde < 0)
            return
        Qt.callLater(() => {
            const sirve = i => {
                const pieza = fichas.itemAt(i)
                return pieza !== null && pieza.pulsable
            }
            let va = regla >= 0 ? piezas.findIndex(p => p.regla === regla) : -1
            for (let k = 0; va < 0 && k < fichas.count; ++k)
                va = sirve(donde - k) ? donde - k : sirve(donde + k) ? donde + k : -1
            if (va >= 0)
                fichas.itemAt(va).enfoca()
        })
    }

    spacing: 0

    Repeater {
        id: fichas
        // Por número: teclear una cifra no rehace el campo en el que se está.
        model: root.piezas.length

        Item {
            id: pieza
            required property int index
            readonly property var modelData: root.piezas[index] || ({ palabra: "", cola: "", hueco: false })
            readonly property bool mas: modelData.mas === true
            readonly property bool pulsable: mas || modelData.ficha !== undefined
            readonly property bool numero: modelData.ficha !== undefined && modelData.ficha.numero === true
            function enfoca() {
                if (numero)
                    cifra.forceActiveFocus()
                else
                    caja.forceActiveFocus()
            }

            height: 50
            width: fila.width + (modelData.hueco ? root.espacio : pulsable && !modelData.cola ? 3 : 0)

            Row {
                id: fila
                height: parent.height

                Text {
                    visible: !pieza.pulsable
                    height: parent.height
                    verticalAlignment: Text.AlignVCenter
                    text: pieza.modelData.palabra || ""
                    color: Theme.text
                    font.pixelSize: Theme.fontHeading
                    font.weight: Font.DemiBold
                }

                Rectangle {
                    id: caja
                    visible: pieza.pulsable
                    anchors.verticalCenter: parent.verticalCenter
                    width: pieza.numero ? Math.max(Theme.hit, cifra.implicitWidth + 24) : Math.min(rotulo.implicitWidth + 24, root.width - root.espacio)
                    height: Theme.hit
                    radius: Theme.radiusM
                    color: sobre.hovered || cifra.activeFocus ? Theme.control : "transparent"
                    border.width: 1
                    border.color: pieza.mas ? Theme.glassBorder : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45)
                    Behavior on color { ColorAnimation { duration: Theme.animFast } }

                    activeFocusOnTab: pieza.pulsable && !pieza.numero
                    onActiveFocusChanged: if (activeFocus) root.enfocada = pieza.index
                    Accessible.role: Accessible.Button
                    Accessible.name: rotulo.text
                    Accessible.onPressAction: pulsa()
                    Keys.onReturnPressed: pulsa()
                    Keys.onSpacePressed: pulsa()
                    // Quitarla sin abrir el menú.
                    Keys.onDeletePressed: if (!pieza.mas && pieza.modelData.regla >= 0) root.quita(pieza.modelData.regla)
                    function pulsa() {
                        root.enfocada = pieza.index
                        if (!pieza.mas) {
                            root.menu(pieza.modelData, caja)
                            return
                        }
                        const libres = Reglas.libres(root.lista.reglas)
                        root.abre(Theme.t("Añadir una regla"), libres.map(t => ({ id: t.id, label: t.label })), caja, id => {
                            const regla = Object.assign({}, libres.find(t => t.id === id).regla)
                            root.nueva = root.lista.reglas.length
                            root.cambia(Object.assign({}, root.lista, { reglas: root.lista.reglas.concat([regla]) }))
                        })
                    }

                    Text {
                        id: rotulo
                        visible: !pieza.numero
                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, parent.width - 24)
                        text: pieza.mas ? (root.lista.reglas.length ? Theme.t("+ otra regla") : Theme.t("+ una regla"))
                                        : pieza.modelData.ficha !== undefined ? pieza.modelData.ficha.label : ""
                        color: pieza.mas ? Theme.text : Theme.accent
                        font.pixelSize: pieza.mas ? Theme.fontBody : Theme.fontHeading
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }

                    TextInput {
                        id: cifra
                        visible: pieza.numero
                        enabled: pieza.numero
                        anchors.fill: parent
                        horizontalAlignment: TextInput.AlignHCenter
                        verticalAlignment: TextInput.AlignVCenter
                        readonly property string valor: pieza.numero ? pieza.modelData.ficha.label : ""
                        onValorChanged: if (Number(text) !== Number(valor)) text = valor
                        Component.onCompleted: text = valor
                        validator: RegularExpressionValidator { regularExpression: /[0-9]{0,3}/ }
                        inputMethodHints: Qt.ImhDigitsOnly
                        color: Theme.accent
                        selectionColor: Theme.controlActive
                        font.pixelSize: Theme.fontHeading
                        font.weight: Font.DemiBold
                        activeFocusOnTab: pieza.numero
                        selectByMouse: true
                        Accessible.name: Theme.t("Número")
                        function pone(n) {
                            root.pon(pieza.modelData.regla, "n", n)
                        }
                        onTextEdited: if (Number(text) > 0) pone(Number(text))
                        onActiveFocusChanged: {
                            if (activeFocus) {
                                root.enfocada = -1
                                selectAll()
                            } else if (pieza.numero)
                                text = valor
                        }
                        Keys.onUpPressed: { pone(Math.min(999, Number(valor) + 1)); text = valor }
                        Keys.onDownPressed: { pone(Math.max(1, Number(valor) - 1)); text = valor }
                    }

                    FocusRing {
                        shown: caja.activeFocus || cifra.activeFocus
                        corner: parent.radius
                    }

                    HoverHandler { id: sobre; cursorShape: pieza.numero ? Qt.IBeamCursor : Qt.PointingHandCursor }
                    TapHandler {
                        enabled: !pieza.numero
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: { caja.forceActiveFocus(); caja.pulsa() }
                    }
                }

                Text {
                    visible: text !== ""
                    height: parent.height
                    verticalAlignment: Text.AlignVCenter
                    text: pieza.modelData.cola || ""
                    color: Theme.text
                    font.pixelSize: Theme.fontHeading
                    font.weight: Font.DemiBold
                }
            }
        }
    }
}
