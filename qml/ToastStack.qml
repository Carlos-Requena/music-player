import QtQuick
import QtQuick.Effects
import app.musicplayer

// Pila compacta de avisos breves estilo Sonner (hasta 3 a la vista), en vidrio denso sin
// desenfoque de fondo. `show(text, id, error)` actualiza en su sitio si coincide `id`; pasar el
// ratón pausa el cierre automático y arrastrar hacia abajo lo descarta. Sin avisos no hay ningún
// temporizador activo.
Item {
    id: root

    property int maxVisible: 3
    property int defaultDuration: 2600
    property int seq: 0

    implicitWidth: Math.min(440, parent ? parent.width - 2 * Theme.margin : 440)
    implicitHeight: stack.implicitHeight
    visible: toastModel.count > 0

    // Qué hace el botón de cada aviso que lo tiene, por su `toastId`.
    property var acciones: ({})

    // `accion` y `hacer`: un botón con ese texto («Deshacer»); el aviso dura más.
    function show(text, id, error, accion, hacer) {
        if (!text || text === "")
            return
        const key = id || ""
        const isError = !!error
        if (accion)
            acciones[key] = hacer
        if (key !== "") {
            for (let i = 0; i < toastModel.count; ++i) {
                const entry = toastModel.get(i)
                if (entry.toastId === key && !entry.closing) {
                    toastModel.setProperty(i, "text", text)
                    toastModel.setProperty(i, "error", isError)
                    toastModel.setProperty(i, "accion", accion || "")
                    toastModel.setProperty(i, "rev", entry.rev + 1)
                    return
                }
            }
        }
        toastModel.append({
            toastId: key !== "" ? key : ("toast-" + (++seq)),
            text: text,
            error: isError,
            accion: accion || "",
            closing: false,
            rev: 1
        })
        while (toastModel.count > maxVisible)
            toastModel.remove(0)
    }

    function removeById(toastId) {
        for (let i = 0; i < toastModel.count; ++i) {
            if (toastModel.get(i).toastId === toastId) {
                toastModel.remove(i)
                return
            }
        }
    }

    function beginClose(toastId) {
        if (Theme.reducedMotion) {
            removeById(toastId)
            return
        }
        for (let i = 0; i < toastModel.count; ++i) {
            if (toastModel.get(i).toastId === toastId) {
                toastModel.setProperty(i, "closing", true)
                return
            }
        }
    }

    ListModel { id: toastModel }

    Column {
        id: stack
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        spacing: 8

        move: Transition {
            enabled: !Theme.reducedMotion
            NumberAnimation {
                properties: "y"
                duration: Theme.animNormal
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.easeOutCurve
            }
        }

        Repeater {
            model: toastModel

            Item {
                id: card

                required property string toastId
                required property string text
                required property bool error
                required property string accion
                required property bool closing
                required property int rev

                property real enter: Theme.reducedMotion ? 1 : 0
                property real dragY: 0
                property bool dragging: false

                anchors.right: parent ? parent.right : undefined
                width: Math.min(root.width, pill.implicitWidth)
                height: pill.implicitHeight

                opacity: enter * Math.max(0, 1 - dragY / 64)
                transform: Translate {
                    y: (Theme.reducedMotion ? 0 : (1 - card.enter) * 14) + card.dragY
                }

                Component.onCompleted: {
                    if (!Theme.reducedMotion)
                        enterAnim.start()
                }

                onRevChanged: {
                    if (!closing)
                        autoHide.restart()
                }

                onClosingChanged: {
                    if (closing) {
                        enterAnim.stop()
                        exitAnim.start()
                    }
                }

                NumberAnimation {
                    id: enterAnim
                    target: card
                    property: "enter"
                    to: 1
                    duration: Theme.animNormal
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.easeOutCurve
                }

                NumberAnimation {
                    id: exitAnim
                    target: card
                    property: "enter"
                    to: 0
                    duration: Theme.animExit
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.easeOutCurve
                    onFinished: root.removeById(card.toastId)
                }

                NumberAnimation {
                    id: snapBack
                    target: card
                    property: "dragY"
                    to: 0
                    duration: Theme.animPress
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.easeOutCurve
                }

                // Solo corre mientras este aviso está en pantalla; el ratón o el arrastre lo pausan.
                Timer {
                    id: autoHide
                    interval: card.accion !== "" ? 3 * root.defaultDuration : root.defaultDuration
                    running: !card.closing && !itemHover.hovered && !card.dragging
                    onTriggered: root.beginClose(card.toastId)
                }

                RectangularShadow {
                    anchors.fill: pill
                    anchors.topMargin: 4
                    radius: Theme.radiusM
                    blur: 20
                    color: Theme.shadow
                }

                // Base casi opaca del fondo de la skin bajo `Theme.glassStrong`: evita que el
                // texto de detrás se transparente sin pagar `Glass.backdrop`.
                Rectangle {
                    anchors.fill: pill
                    radius: Theme.radiusM
                    color: Qt.rgba(Theme.ground.r, Theme.ground.g, Theme.ground.b, 0.92)
                }

                Rectangle {
                    id: pill
                    anchors.fill: parent
                    implicitWidth: content.implicitWidth + 32
                    implicitHeight: Math.max(40, content.implicitHeight + 16)
                    radius: Theme.radiusM
                    color: Theme.glassStrong
                    border.width: 1
                    border.color: card.error ? Theme.error : Theme.glassBorder

                    // S25 y M5: guardar en una playlist y «Me gusta» llevan el sello del decorado
                    // (zona «guardar»: la figura al guardar, la llama al dar «Me gusta») y una
                    // franja prismática a la izquierda.
                    readonly property bool sealed: !card.error && (card.toastId === "playlist" || card.toastId === "megusta")

                    Rectangle {
                        visible: pill.sealed && Theme.prismOn
                        x: 1
                        y: 8
                        width: 3
                        height: parent.height - 16
                        radius: height / 2
                        gradient: Gradient {
                            GradientStop { position: 0; color: Theme.prismAt(0) }
                            GradientStop { position: 0.5; color: Theme.prismAt(0.5) }
                            GradientStop { position: 1; color: Theme.prismAt(1) }
                        }
                    }

                    // M10: los avisos informativos, con una línea prismática de 2 px abajo; los de
                    // error siguen con su color.
                    Rectangle {
                        visible: !card.error && Theme.prismOn
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 1
                        x: Theme.radiusM
                        width: parent.width - 2 * Theme.radiusM
                        height: 2
                        radius: height / 2
                        gradient: Theme.prismGradient
                    }

                    Row {
                        id: content
                        anchors.centerIn: parent
                        spacing: 10

                        Item {
                            visible: toastSeal.active
                            anchors.verticalCenter: parent.verticalCenter
                            width: 30
                            height: 34

                            Decorado {
                                id: toastSeal
                                readonly property bool active: pill.sealed && Theme.decoradoActivoEn("guardar")
                                anchors.fill: parent
                                zona: "guardar"
                                recorte: card.toastId === "megusta" ? "llama" : "completo"
                                align: Qt.AlignHCenter
                                valign: Qt.AlignVCenter
                                edge: 0.06
                                wanted: active
                            }
                        }

                        Rectangle {
                            visible: card.error
                            anchors.verticalCenter: parent.verticalCenter
                            width: 7
                            height: 7
                            radius: width / 2
                            color: Theme.error
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(implicitWidth, root.width - (card.error ? 52 : toastSeal.active ? 74 : 34) - (boton.visible ? boton.width + 10 : 0))
                            text: card.text
                            color: Theme.text
                            font.pixelSize: Theme.fontBase
                            elide: Text.ElideRight
                        }

                        PillButton {
                            id: boton
                            visible: card.accion !== ""
                            anchors.verticalCenter: parent.verticalCenter
                            text: card.accion
                            onClicked: {
                                const hacer = root.acciones[card.toastId]
                                root.beginClose(card.toastId)
                                hacer()
                            }
                        }
                    }
                }

                HoverHandler {
                    id: itemHover
                    cursorShape: Qt.PointingHandCursor
                }

                // Arrastre 1:1 hacia abajo para descartar; al soltar decide por distancia o impulso.
                // Por debajo, para que el botón del aviso reciba su clic.
                MouseArea {
                    id: dragArea
                    z: -1
                    anchors.fill: parent
                    preventStealing: true

                    property real startY: 0
                    property real lastY: 0
                    property double lastTime: 0
                    property real velocity: 0

                    onPressed: mouse => {
                        snapBack.stop()
                        card.dragging = true
                        startY = mouse.y
                        lastY = mouse.y
                        lastTime = Date.now()
                        velocity = 0
                    }

                    onPositionChanged: mouse => {
                        if (!pressed)
                            return
                        const now = Date.now()
                        const dt = Math.max(1, now - lastTime)
                        velocity = (mouse.y - lastY) / dt
                        lastY = mouse.y
                        lastTime = now
                        card.dragY = Math.max(0, mouse.y - startY)
                    }

                    onReleased: {
                        card.dragging = false
                        if (card.dragY > 22 || velocity > 0.35)
                            root.beginClose(card.toastId)
                        else if (card.dragY > 0)
                            snapBack.start()
                    }

                    onCanceled: {
                        card.dragging = false
                        if (card.dragY > 0)
                            snapBack.start()
                    }
                }
            }
        }
    }
}
