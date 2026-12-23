import QtQuick
import app.musicplayer

// Reproducir / pausa: el triángulo se parte en las dos barras (ADR-33). Un `Canvas` pequeño que solo
// se repinta mientras cambia de forma.
Item {
    id: root

    property bool sonando: Player.playing
    // 0 = triángulo, 1 = barras.
    property real forma: sonando ? 1 : 0
    readonly property alias hovered: hover.hovered
    signal clicked()

    implicitWidth: 52
    implicitHeight: 52
    activeFocusOnTab: true
    scale: Theme.reducedMotion ? 1 : tap.pressed ? 0.88 : hover.hovered ? 1.05 : 1

    Accessible.role: Accessible.Button
    Accessible.name: sonando ? Theme.t("Pausa") : Theme.t("Reproducir")
    Accessible.onPressAction: root.clicked()
    Keys.onReturnPressed: root.clicked()
    Keys.onEnterPressed: root.clicked()

    Behavior on scale { enabled: !Theme.reducedMotion; SpringAnimation { spring: Theme.springStiff; damping: Theme.springDamp; epsilon: 0.002 } }
    Behavior on forma {
        enabled: !Theme.reducedMotion
        NumberAnimation { duration: Theme.animMove; easing.type: Easing.OutBack }
    }
    onFormaChanged: dibujo.requestPaint()

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: Theme.text
    }

    FocusRing {
        shown: root.activeFocus
        corner: height / 2
    }

    Canvas {
        id: dibujo
        anchors.centerIn: parent
        width: 24
        height: 24
        readonly property color tinta: Theme.ground
        readonly property int epoca: Theme.renderEpoch
        onTintaChanged: requestPaint()
        onEpocaChanged: requestPaint()

        // Los cuatro vértices de cada mitad, del triángulo a la barra.
        readonly property var izquierda: [[8, 4, 5.8, 4.3], [14, 8, 10.3, 4.3], [14, 16, 10.3, 19.7], [8, 20, 5.8, 19.7]]
        readonly property var derecha: [[13.7, 7.8, 13.7, 4.3], [20.2, 12, 18.2, 4.3], [20.2, 12, 18.2, 19.7], [13.7, 16.2, 13.7, 19.7]]

        onPaint: {
            const c = getContext("2d")
            c.reset()
            c.fillStyle = tinta.toString()
            for (const lado of [izquierda, derecha]) {
                c.beginPath()
                lado.forEach((v, i) => {
                    const x = v[0] + (v[2] - v[0]) * root.forma, y = v[1] + (v[3] - v[1]) * root.forma
                    if (i) c.lineTo(x, y)
                    else c.moveTo(x, y)
                })
                c.closePath()
                c.fill()
            }
        }
    }

    // Late mientras la pista se está resolviendo.
    SequentialAnimation on opacity {
        running: Player.loading && !Theme.reducedMotion
        loops: Animation.Infinite
        alwaysRunToEnd: true
        NumberAnimation { to: 0.45; duration: 500; easing.type: Easing.InOutSine }
        NumberAnimation { to: 1; duration: 500; easing.type: Easing.InOutSine }
    }

    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    TapHandler {
        id: tap
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: root.clicked()
    }
}
