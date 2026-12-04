import QtQuick
import app.musicplayer

// Decorado: la ilustración que el usuario elige en Opciones › Apariencia
// (`<config>/musicplayer/decorados/<id>/`), pintada con `shaders/arte.frag`: en la mezcla «luz» su
// fondo negro se vuelve transparente y la figura queda sobre la skin, sin rectángulo.
//
// - Por zonas: cada sitio dice su `zona` y `Theme.decoradoFor(zona)` resuelve qué imagen pinta
//   (la principal, la de otro decorado elegido para esa zona, la propia de la zona en
//   `decorado.json` o ninguna). Sin `zona` (miniaturas de Opciones) se usan `source`, `light` y
//   `threshold` tal cual.
// - Quieta: no anima nada mientras se ve (0 % de CPU en reposo); solo se funde al entrar y salir,
//   con los tiempos de `Theme` (al instante con movimiento reducido).
// - Solo existe mientras se quiere ver: el `Loader` se activa con `wanted` y se desactiva al
//   terminar el fundido de salida; la imagen va sin caché, así que la textura se suelta (0 MB con
//   «Ninguno» o fuera de su sitio).
// - Es escenario: `enabled: false`, sin gestores de ratón; nunca roba un clic ni el foco.
//
// La imagen se ajusta al recuadro sin deformarse ni ampliarse más que su tamaño real, pegada abajo
// (`valign`) y a un lado (`align`), con un alto máximo opcional (`maxHeight` × `Theme.decorScale`).
Item {
    id: root

    // Zona del sitio («sonando», «muro»…; ver `Theme.decorZones`). Vacía = sin resolver.
    property string zona: ""
    // Trozo de la imagen: «completo» o un recorte que trae el `decorado.json` (`recortes:
    // { "llama": [x, y, ancho, alto] }`, en fracciones). Si no lo trae, la figura entera.
    property string recorte: "completo"
    // Si se quiere ver ahora (cada sitio pone su condición: vacío, Opciones abierta…).
    property bool wanted: true
    // Opacidad base del sitio; con zona, pasa por la presencia (`Theme.decoradoOpacidad`).
    property real base: 1
    property real cap: 1
    property real strength: zona !== "" ? Theme.decoradoOpacidad(zona, base, cap) : base
    readonly property var entry: zona !== "" ? Theme.decoradoFor(zona) : null
    // Imagen y recorte: los de la zona, o los dados (miniaturas de Opciones).
    property string source: zona !== "" ? (entry ? entry.source : "") : Theme.decorImage
    property bool light: entry ? entry.light : Theme.decorLight
    property real threshold: entry ? entry.threshold : Theme.decorThreshold
    // Fracción de cada lado que se funde hacia el borde (la figura cortada por el marco).
    property real edge: 0.15
    // Fundido extra arriba (la figura que asoma desde abajo).
    property real fadeTop: 0
    // 1 = su color; menos, apagada hacia el gris (sin red).
    property real saturation: 1
    // Alto máximo en px lógicos (0 = el del recuadro), multiplicado por el tamaño elegido; si el
    // recuadro no da para `minHeight`, no aparece.
    property real maxHeight: 0
    property real minHeight: 0
    // Posición dentro del recuadro: `Qt.AlignRight` (por defecto, lejos de la mascota),
    // `Qt.AlignHCenter` o `Qt.AlignLeft`; en vertical, abajo, centrado o arriba.
    property int align: Theme.decorAlign
    property int valign: Qt.AlignBottom

    readonly property var cropRect: {
        const crop = entry && recorte !== "completo" ? entry.crops[recorte] : null
        return Array.isArray(crop) && crop.length === 4 && crop.every(v => typeof v === "number" && v >= 0 && v <= 1)
            && crop[2] > 0 && crop[3] > 0 ? crop : [0, 0, 1, 1]
    }
    readonly property real boxHeight: maxHeight > 0 ? Math.min(height, maxHeight * Theme.decorScale) : height
    readonly property bool fits: boxHeight >= minHeight && width > 0

    enabled: false
    activeFocusOnTab: false

    // Imagen que se pinta: la de `source`, que se conserva mientras se funde al salir (si la zona
    // se apaga, `source` queda vacío antes de terminar el fundido).
    property string painting: ""
    onSourceChanged: if (source !== "") painting = source
    Component.onCompleted: painting = source
    onShownChanged: if (shown <= 0.001 && source === "") painting = ""

    property real shown: wanted && fits && source !== "" ? 1 : 0
    Behavior on shown {
        enabled: !Theme.reducedMotion
        NumberAnimation {
            duration: root.wanted ? Theme.animSheet : Theme.animExit
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.easeOutCurve
        }
    }
    // Falso si `strength` sigue a un gesto (revelado al arrastrar «Sonando»): sin fundido.
    property bool smoothLevel: true
    property real level: strength
    Behavior on level {
        enabled: !Theme.reducedMotion && root.smoothLevel
        NumberAnimation { duration: Theme.animSheet; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOutCurve }
    }

    Loader {
        id: loader
        anchors.fill: parent
        active: root.painting !== "" && (root.wanted && root.fits && root.source !== "" || root.shown > 0.001)
        asynchronous: true

        sourceComponent: Item {
            id: painted

            readonly property var crop: root.cropRect
            readonly property real aspect: art.implicitHeight > 0
                ? (art.implicitWidth * crop[2]) / (art.implicitHeight * crop[3]) : 1
            readonly property real boxHeight: root.boxHeight
            readonly property real fitWidth: Math.min(width, boxHeight * aspect)
            readonly property real fitHeight: aspect > 0 ? fitWidth / aspect : 0

            // Se decodifica al alto con que se pinta (dividido por el trozo que se usa), en
            // escalones de 128 px físicos para no volver a decodificar a cada píxel, con tope.
            Image {
                id: art
                visible: false
                source: root.painting
                asynchronous: true
                cache: false
                smooth: true
                sourceSize.height: Math.min(2048, Math.max(128,
                    Math.ceil(painted.boxHeight / painted.crop[3] * Screen.devicePixelRatio / 128) * 128))
            }

            ShaderEffect {
                width: painted.fitWidth
                height: painted.fitHeight
                x: root.align === Qt.AlignLeft ? 0
                   : root.align === Qt.AlignHCenter ? (painted.width - width) / 2
                   : painted.width - width
                y: root.valign === Qt.AlignTop ? 0
                   : root.valign === Qt.AlignVCenter ? (painted.height - height) / 2
                   : painted.height - height
                visible: art.status === Image.Ready && opacity > 0.001
                opacity: root.shown * root.level

                property variant source: art
                property real luz: root.light ? 1 : 0
                property real umbral: root.threshold
                property real suavidad: 0.1
                property real borde: root.edge
                property real fundidoArriba: root.fadeTop
                property real saturacion: root.saturation
                property vector4d recorte: Qt.vector4d(painted.crop[0], painted.crop[1], painted.crop[2], painted.crop[3])
                fragmentShader: "qrc:/qt/qml/app/musicplayer/shaders/arte.frag.qsb"
            }
        }
    }
}
