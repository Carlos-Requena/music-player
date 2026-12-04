import QtQuick
import QtQuick.Shapes
import app.musicplayer

// Filo prismático: un aro de `lineWidth` px con el degradado quieto de la llama
// (`Theme.prismAt`), lineal de izquierda a derecha o cónico (`conical`, para círculos: disco,
// avatar, tirador, latido). Sin textura ni animación propia: 0 MB y 0 % de CPU en reposo. Es
// adorno: `enabled: false`, nunca recibe clics. Quien lo usa decide cuándo se ve (`visible` u
// `opacity`) con `Theme.prismOn`.
Shape {
    id: root

    property real lineWidth: 1
    property real radius: 0
    property bool conical: false
    // Giro del degradado cónico (grados).
    property real angle: -90

    enabled: false
    preferredRendererType: Shape.CurveRenderer

    readonly property ShapeGradient linear: LinearGradient {
        x1: 0
        y1: 0
        x2: root.width
        y2: root.height * 0.2
        GradientStop { position: 0; color: Theme.prismAt(0) }
        GradientStop { position: 0.25; color: Theme.prismAt(0.25) }
        GradientStop { position: 0.5; color: Theme.prismAt(0.5) }
        GradientStop { position: 0.75; color: Theme.prismAt(0.75) }
        GradientStop { position: 1; color: Theme.prismAt(1) }
    }
    readonly property ShapeGradient cone: ConicalGradient {
        centerX: root.width / 2
        centerY: root.height / 2
        angle: root.angle
        GradientStop { position: 0; color: Theme.prismAt(0) }
        GradientStop { position: 0.25; color: Theme.prismAt(0.25) }
        GradientStop { position: 0.5; color: Theme.prismAt(0.5) }
        GradientStop { position: 0.75; color: Theme.prismAt(0.75) }
        GradientStop { position: 1; color: Theme.prismAt(0) }
    }

    ShapePath {
        strokeWidth: -1
        strokeColor: "transparent"
        fillRule: ShapePath.OddEvenFill
        fillGradient: root.conical ? root.cone : root.linear

        PathRectangle {
            x: 0
            y: 0
            width: root.width
            height: root.height
            radius: Math.min(root.radius, root.width / 2, root.height / 2)
        }
        PathRectangle {
            x: root.lineWidth
            y: root.lineWidth
            width: Math.max(0, root.width - 2 * root.lineWidth)
            height: Math.max(0, root.height - 2 * root.lineWidth)
            radius: Math.max(0, Math.min(root.radius - root.lineWidth, root.width / 2 - root.lineWidth, root.height / 2 - root.lineWidth))
        }
    }
}
