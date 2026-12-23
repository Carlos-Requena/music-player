import QtQuick
import app.musicplayer

// Carátula a partir de la URL de su miniatura, con un fondo neutro mientras carga. Con
// `radius` sale con las esquinas redondeadas (o en círculo): un sombreador (`caratula.frag`) lee
// la textura de la imagen y recorta el borde, sin capa ni máscara aparte.
Item {
    id: root

    property string thumb: ""
    // Lado en píxeles que se pide al servidor y se guarda en memoria.
    property int pixels: 320
    // Permite no descargar las carátulas que aún no se ven.
    property bool load: true
    property real radius: 0
    // Qué esquinas se redondean (arriba izquierda, arriba derecha, abajo derecha, abajo izquierda):
    // las de un mosaico, solo por fuera. Y cuánto se acerca la imagen dentro de su recuadro.
    property vector4d corners: Qt.vector4d(1, 1, 1, 1)
    property real zoom: 1
    // Fondo neutro mientras carga. Sin él, se ve lo que haya debajo (otra carátula más pequeña
    // que ya está en memoria, como en «Sonando»).
    property bool placeholder: true

    readonly property string url: load ? thumb.replace("w544-h544", "w" + pixels + "-h" + pixels) : ""
    // Cargada y ya a la vista del todo (terminado el fundido de entrada).
    readonly property bool ready: image.status === Image.Ready && image.opacity >= 1
    // La imagen, para usar su textura en un sombreador (el reflejo de Lomos) sin cargarla dos veces.
    readonly property Image picture: image

    Rectangle {
        anchors.fill: parent
        visible: root.placeholder
        topLeftRadius: root.radius * root.corners.x
        topRightRadius: root.radius * root.corners.y
        bottomRightRadius: root.radius * root.corners.z
        bottomLeftRadius: root.radius * root.corners.w
        // Del color de la carátula, si ya se conoce («color antes que imagen», ADR-33).
        color: root.placeholder && Tintes.de(root.thumb) || Theme.placeholder
    }

    Image {
        id: image
        anchors.fill: parent
        visible: root.radius <= 0
        source: root.url
        sourceSize: Qt.size(root.pixels, root.pixels)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        opacity: status === Image.Ready ? 1 : 0

        Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
    }

    // Redondeada: la textura de `image` (oculta) con las esquinas recortadas. Una `Shape` por
    // carátula costaba unos 24 MB más en un Muro lleno (ADR-23). `crop` hace lo que
    // `PreserveAspectCrop`: muestra la parte central que cubre el recuadro.
    ShaderEffect {
        anchors.fill: parent
        visible: root.radius > 0 && image.status === Image.Ready
        opacity: image.opacity

        readonly property real imageAspect: image.implicitHeight > 0 ? image.implicitWidth / image.implicitHeight : 1
        readonly property real boxAspect: root.height > 0 ? root.width / root.height : 1

        property variant source: image
        property size size: Qt.size(width, height)
        property real radius: Math.min(root.radius, width / 2, height / 2)
        property size crop: imageAspect > boxAspect ? Qt.size(boxAspect / imageAspect / root.zoom, 1 / root.zoom)
                                                    : Qt.size(1 / root.zoom, imageAspect / boxAspect / root.zoom)
        property vector4d corners: root.corners
        fragmentShader: "qrc:/qt/qml/app/musicplayer/shaders/caratula.frag.qsb"
    }
}
