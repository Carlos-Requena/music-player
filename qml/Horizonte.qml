import QtQuick
import QtQuick.Effects
import app.musicplayer

// Progreso «Horizonte» (opción `reproductor`): una línea de luz en el borde de abajo de la ventana.
// Al acercar el ratón se levanta la silueta de lo que ya ha sonado (el nivel que mpv ha ido midiendo:
// lo que falta sale plano, porque aún no se sabe); pulsar o arrastrar salta ahí. Quieta mientras no
// avanza un píxel.
Item {
    id: root

    property color tint: Theme.neutralTint
    // Lo que ocupa la cápsula sobre el borde (y la mascota a su izquierda).
    property real evitaDesde: 0
    property real evitaHasta: 0
    property real evitaAlto: 0
    // La ventana mide el nivel del audio mientras esta línea lo esté apuntando.
    readonly property bool midiendo: visible && Player.playing
    readonly property bool hovered: zona.containsMouse || zona.pressed
    property real alza: hovered && !Theme.reducedMotion ? 1 : 0
    Behavior on alza { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }

    readonly property int tramos: 240
    property var niveles: new Array(tramos).fill(0)
    property real suave: 0
    // De dos en dos píxeles: cada paso repinta la ventana y en una línea tan larga no se nota.
    readonly property real hecho: Player.duration > 0 ? Math.round(Math.min(1, Player.position / Player.duration) * width / 2) * 2 : 0

    height: 120

    function borra() {
        niveles = new Array(tramos).fill(0)
        suave = 0
    }
    Connections {
        target: Player
        function onTitleChanged() { root.borra() }
        function onIndexChanged() { root.borra() }
    }
    Timer {
        interval: 200
        repeat: true
        running: root.midiendo && Player.duration > 0
        onTriggered: {
            root.suave += (Player.nivel - root.suave) * 0.6
            const i = Math.max(0, Math.min(root.tramos - 1, Math.floor(Player.position / Player.duration * root.tramos)))
            root.niveles[i] = Math.max(root.niveles[i], root.suave)
        }
    }

    // Amanecer del color de la canción en el punto por el que va.
    RectangularShadow {
        x: root.hecho - width / 2
        y: root.height - 4
        width: 190
        height: 8
        radius: height / 2
        blur: 110
        spread: 6
        color: Qt.rgba(root.tint.r, root.tint.g, root.tint.b, Theme.ambientFlat ? 0 : 0.75)
        visible: Player.duration > 0
    }

    Rectangle {
        y: root.height - height - 3
        width: root.width
        height: 3
        color: Theme.controlActive
        Rectangle {
            width: root.hecho
            height: parent.height
            color: Theme.text
            gradient: Theme.prismOn ? Theme.prismGradient : null
        }
    }

    // Silueta bajo el puntero: solo existe con el ratón cerca.
    Repeater {
        model: root.alza > 0.01 ? 53 : 0
        Rectangle {
            required property int index
            readonly property real cx: Math.round(zona.mouseX / 7) * 7 + (index - 26) * 7
            readonly property real nivel: root.niveles[Math.max(0, Math.min(root.tramos - 1, Math.floor(cx / Math.max(1, root.width) * root.tramos)))]
            readonly property bool sonado: cx <= root.hecho
            visible: cx > 0 && cx < root.width
            x: cx - 2
            width: 4
            height: Math.max(0, root.alza * Math.exp(-Math.pow((cx - zona.mouseX) / 105, 2)) * (sonado ? 8 + nivel * 54 : 7))
            y: root.height - 6 - height
            radius: width / 2
            color: sonado ? Theme.text : Theme.controlActive
        }
    }

    Rectangle {
        x: root.hecho - width / 2
        y: root.height - 4.5 - height / 2
        width: root.hovered ? 13 : 9
        height: width
        radius: height / 2
        color: Theme.text
        visible: Player.duration > 0
        Behavior on width { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.animPress } }
    }

    MouseArea {
        id: zona
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: Theme.capsuleBottom - 2
        enabled: Player.duration > 0
        hoverEnabled: true
        preventStealing: true
        cursorShape: Qt.PointingHandCursor
        readonly property real u: Math.max(0, Math.min(0.999, mouseX / Math.max(1, width)))
        onPressed: Player.seek(u * Player.duration)
        onPositionChanged: if (pressed) Player.seek(u * Player.duration)

        Accessible.role: Accessible.Slider
        Accessible.name: Theme.t("Posición")
        activeFocusOnTab: true
        Keys.onLeftPressed: Player.seek(Math.max(0, Player.position - 5))
        Keys.onRightPressed: Player.seek(Math.min(Player.duration, Player.position + 5))
    }

    BurbujaTiempo {
        visto: root.hovered
        segundos: zona.u * Player.duration
        centro: zona.mouseX
        // Sobre la silueta o, si la cápsula está encima de ese punto, sobre ella.
        base: root.height - (centro > root.evitaDesde - 60 && centro < root.evitaHasta + 30 ? root.evitaAlto + 8 : 76)
    }
}
