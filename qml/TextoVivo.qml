import QtQuick
import app.musicplayer

// Una línea de texto que, al cambiar, se va por un lado y entra por el otro (`sentido`: 1 avanza,
// -1 retrocede). Lo que no cabe se difumina con puntos suspensivos.
Item {
    id: root

    property string text
    property color color: Theme.text
    property int pixelSize: Theme.fontBase
    property int weight: Font.Normal
    property int sentido: 1
    property int align: Text.AlignLeft
    // Si no cabe, se recorre entero una vez (y vuelve al dejar de pedirlo).
    property bool recorre: false
    readonly property real sobra: Math.max(0, visto.implicitWidth - width)
    readonly property bool recorriendo: recorre && sobra > 1 && !Theme.reducedMotion && !cambio.running
    onRecorriendoChanged: recorriendo ? paseo.restart() : paseo.stop()

    implicitWidth: visto.implicitWidth
    implicitHeight: visto.implicitHeight
    clip: cambio.running || recorriendo || vuelta.running

    onTextChanged: {
        if (visto.text === "" || Theme.reducedMotion || !visible) {
            cambio.stop()
            vuelta.stop()
            visto.text = text
            visto.opacity = 1
            visto.x = 0
            return
        }
        cambio.restart()
    }

    Text {
        id: visto
        width: root.recorriendo || vuelta.running ? implicitWidth : root.width
        color: root.color
        font.pixelSize: root.pixelSize
        font.weight: root.weight
        elide: Text.ElideRight
        horizontalAlignment: root.align
        // En japonés, chino o coreano, con curvas: un texto que cambia a menudo (el verso) iba
        // llenando la caché de glifos y costaba ~70 MB; con curvas, ~14.
        renderType: /[\u3040-\u9fff\uac00-\ud7af]/.test(text) ? Text.CurveRendering : Text.QtRendering
    }

    SequentialAnimation {
        id: paseo
        PauseAnimation { duration: Theme.animSheet }
        NumberAnimation { target: visto; property: "x"; to: -root.sobra; duration: root.sobra * 22; easing.type: Easing.InOutSine }
        onStopped: if (!root.recorriendo) vuelta.restart()
    }
    NumberAnimation { id: vuelta; target: visto; property: "x"; to: 0; duration: Theme.animNormal; easing.type: Easing.OutCubic }

    SequentialAnimation {
        id: cambio
        ParallelAnimation {
            NumberAnimation { target: visto; property: "opacity"; to: 0; duration: Theme.animPress; easing.type: Easing.OutCubic }
            NumberAnimation { target: visto; property: "x"; to: -22 * root.sentido; duration: Theme.animPress; easing.type: Easing.OutCubic }
        }
        ScriptAction { script: { visto.text = root.text; visto.x = 26 * root.sentido } }
        ParallelAnimation {
            NumberAnimation { target: visto; property: "opacity"; to: 1; duration: Theme.animMove; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOutCurve }
            NumberAnimation { target: visto; property: "x"; to: 0; duration: Theme.animMove; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOutCurve }
        }
    }
}
