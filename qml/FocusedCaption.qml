import QtQuick
import app.musicplayer

// Nombre y subtítulo del elemento enfocado, iguales en el Muro, Lomos y Cubeta (ADR-23).
// Aplica una micro-transición vertical suave al cambiar de título (omitida con movimiento reducido).
Column {
    id: root

    property var item: null
    property int alignment: Text.AlignHCenter
    // Líneas del nombre (Cubeta lo deja partirse en tres).
    property int lines: 1

    readonly property string currentTitle: item ? (item.title || "") : ""
    onCurrentTitleChanged: {
        if (Theme.reducedMotion || currentTitle === "") {
            swapAnim.stop()
            root.opacity = 1
            swapShift.y = 0
            return
        }
        swapAnim.restart()
    }

    spacing: 6
    transform: Translate { id: swapShift; y: 0 }

    ParallelAnimation {
        id: swapAnim
        NumberAnimation {
            target: root
            property: "opacity"
            from: 0.35
            to: 1
            duration: Theme.animPress
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.easeOutCurve
        }
        NumberAnimation {
            target: swapShift
            property: "y"
            from: 6
            to: 0
            duration: Theme.animPress
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.easeOutCurve
        }
    }

    Text {
        width: parent.width
        horizontalAlignment: root.alignment
        text: root.currentTitle
        color: Theme.text
        font.pixelSize: Theme.fontDisplay
        font.weight: Font.Bold
        font.letterSpacing: Theme.displaySpacing
        wrapMode: root.lines > 1 ? Text.WordWrap : Text.NoWrap
        maximumLineCount: root.lines
        elide: Text.ElideRight
    }

    Text {
        width: parent.width
        horizontalAlignment: root.alignment
        text: root.item ? root.item.subtitle : ""
        color: Theme.textMuted
        font.pixelSize: Theme.fontBody
        elide: Text.ElideRight
    }
}
