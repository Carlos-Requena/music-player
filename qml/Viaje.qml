import QtQuick
import app.musicplayer

// La carátula que viaja de un sitio a otro (de la rejilla a la cápsula, de la cápsula a «Sonando», de
// la Mesa al álbum…). Persigue a su destino en cada fotograma: si este se mueve o cambia de tamaño
// mientras tanto, llega igual. Un viaje nuevo sale de donde estuviera el anterior.
Item {
    id: root

    property Item destino: null
    readonly property bool activo: motor.running
    property var desde: Qt.rect(0, 0, 0, 0)
    property real p: 0
    property real v: 0
    property real r0: 0
    property real r1: 0
    property var alLlegar: null

    function marco(item) {
        const a = item.mapToItem(root, 0, 0), b = item.mapToItem(root, item.width, item.height)
        return Qt.rect(a.x, a.y, b.x - a.x, b.y - a.y)
    }

    // `thumb` va de `origen` (un `Item` o un rectángulo) a `hasta`; `al` se llama al llegar.
    function volar(thumb, origen, hasta, radio0, radio1, al) {
        if (Theme.reducedMotion || !hasta || !origen || !thumb) {
            if (al) al()
            return
        }
        const sale = activo ? Qt.rect(hoja.x, hoja.y, hoja.width, hoja.height)
                            : origen.mapToItem ? marco(origen) : origen
        corta()
        desde = sale
        r0 = radio0
        r1 = radio1
        destino = hasta
        alLlegar = al || null
        // La misma resolución que ya tiene cargada quien despega: así no sale en blanco.
        hoja.pixels = origen.pixeles || 226
        hoja.thumb = thumb
        p = 0
        v = 0
        coloca()
        motor.restart()
    }

    // Da por llegado el viaje en marcha (quien prepara otro lo llama antes de esconder nada); el
    // nuevo sale de donde estaba este.
    function corta() {
        const al = alLlegar
        alLlegar = null
        if (al) al()
    }

    function coloca() {
        const b = marco(destino), lado = b.height
        hoja.x = desde.x + (b.x - desde.x) * p
        hoja.y = desde.y + (b.y - desde.y) * p
        hoja.width = desde.width + (lado - desde.width) * p
        hoja.height = desde.height + (lado - desde.height) * p
        hoja.radius = Math.max(0, r0 + (r1 - r0) * p)
    }

    function termina() {
        motor.stop()
        destino = null
        corta()
    }

    FrameAnimation {
        id: motor
        onTriggered: {
            const dt = Math.min(0.034, frameTime)
            if (!root.destino) {
                root.termina()
                return
            }
            root.v += ((1 - root.p) * 165 - root.v * 24.5) * dt
            root.p += root.v * dt
            root.coloca()
            if (root.p > 0.997 && Math.abs(root.v) < 0.03)
                root.termina()
        }
    }

    Cover {
        id: hoja
        visible: motor.running
        pixels: 226
        // Al crecer (hacia «Sonando»), encima llega la nítida sin que se vea un hueco.
        Cover {
            anchors.fill: parent
            visible: load
            load: hoja.visible && hoja.pixels < 400 && root.destino !== null && root.destino.height > 260
            thumb: hoja.thumb
            pixels: 544
            radius: hoja.radius
            placeholder: false
        }
    }
}
