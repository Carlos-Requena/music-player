import QtQuick
import QtQuick.Effects
import app.musicplayer

// Qué hace un botón de icono, al dejar el ratón un momento encima. Uno para toda la ventana (`Main.rotulo`):
// `IconButton` le dice cuándo entra y sale con su `label`. Sale encima del botón o, si no cabe, debajo.
Item {
    id: root

    property Item sobre: null
    property string texto: ""
    property bool visto: false
    // Yendo de un botón a otro ya no se espera.
    property real quitado: 0

    function entra(boton, nombre) {
        sobre = boton
        texto = nombre
        if (Date.now() - quitado < 400)
            muestra()
        else
            espera.restart()
    }
    function sale(boton) {
        if (sobre !== boton)
            return
        espera.stop()
        if (visto)
            quitado = Date.now()
        visto = false
        sobre = null
    }
    // El nombre puede cambiar con el ratón encima («Me gusta» ↔ «Quitar «Me gusta»»).
    function cambia(boton, nombre) {
        if (sobre === boton)
            texto = nombre
    }
    function muestra() {
        if (!sobre)
            return
        const p = sobre.mapToItem(root, sobre.width / 2, 0), arriba = p.y - caja.height - 6
        caja.x = Math.round(Math.max(8, Math.min(root.width - caja.width - 8, p.x - caja.width / 2)))
        caja.y = Math.round(arriba >= 8 ? arriba : p.y + sobre.height + 6)
        visto = true
    }

    enabled: false

    Timer { id: espera; interval: 450; onTriggered: root.muestra() }

    RectangularShadow {
        anchors.fill: caja
        visible: caja.visible
        opacity: caja.opacity
        offset.y: 4
        radius: caja.radius
        blur: 16
        color: Theme.shadow
    }
    Rectangle {
        id: caja
        width: Math.min(320, nombre.implicitWidth + 20)
        height: nombre.implicitHeight + 12
        radius: Theme.radiusS
        color: Qt.tint(Theme.ground, Theme.controlActive)
        border.width: 1
        border.color: Theme.glassBorder
        opacity: root.visto ? 1 : 0
        visible: opacity > 0.01
        onWidthChanged: if (root.visto) root.muestra()
        Behavior on opacity { NumberAnimation { duration: Theme.animPress } }
        Text {
            id: nombre
            anchors.centerIn: parent
            width: Math.min(implicitWidth, 300)
            text: root.texto
            color: Theme.text
            font.pixelSize: Theme.fontSmall
            elide: Text.ElideRight
        }
    }
}
