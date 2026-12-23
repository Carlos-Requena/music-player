pragma Singleton
import QtQuick
import app.musicplayer

// Onda del rebote (ADR-33): al pulsar una carátula o una fila, sus vecinas se hunden un poco y
// vuelven, antes y más cuanto más cerca. `lanzar` la empieza en un punto de la ventana; cada
// elemento que quiera seguirla lleva un `Rebote`. Una sola animación mueve a todos y, terminada, no
// queda nada en marcha.
QtObject {
    id: root

    property real fase: 0
    readonly property bool activa: motor.running
    property real x: 0
    property real y: 0
    property real fuerza: 1
    // Sube con cada onda: los `Rebote` vuelven a medir dónde están.
    property int vuelta: 0

    function lanzar(item, power) {
        if (Theme.reducedMotion || !item)
            return
        const p = item.mapToItem(null, item.width / 2, item.height / 2)
        x = p.x
        y = p.y
        fuerza = power === undefined ? 1 : power
        fase = 0
        vuelta++
        motor.restart()
    }

    // Desplazamiento (-1 hundida … 1 levantada) de algo a `d` px, en el momento actual.
    function en(d) {
        const t = fase * 1.1 - d * 0.00034
        if (t <= 0)
            return 0
        return -Math.sin(t * 13) * Math.exp(-t * 6.2) * Math.exp(-d / 340) * 1.9 * fuerza
    }

    readonly property NumberAnimation motor: NumberAnimation {
        target: root
        property: "fase"
        from: 0
        to: 1
        duration: 1100
    }
}
