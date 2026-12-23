pragma Singleton
import QtQuick
import app.musicplayer

// Colores de carátula ya medidos (`AppSettings.tintes`, `src/tintes.rs`): con ellos `Cover` pinta el
// hueco del color de la imagen antes de que llegue («color antes que imagen», ADR-33). Los que
// faltan se piden aquí y los mide de uno en uno la sonda de `Main`.
QtObject {
    id: root

    property var mapa: carga()
    property var cola: []
    // Sube con cada color nuevo: quien pinta con ellos (el río) se repinta.
    property int revision: 0
    // La carátula que toca medir ("" = ninguna).
    property string pendiente: ""

    function carga() {
        try {
            return JSON.parse(AppSettings.tintes()) || {}
        } catch (error) {
            return {}
        }
    }

    function clave(thumb) {
        return (thumb || "").replace(/=w\d+-h\d+[^\/=]*$/, "")
    }

    // Color conocido, o "" si aún no se ha medido.
    function de(thumb) {
        return thumb ? mapa[clave(thumb)] || "" : ""
    }

    function guarda(thumb, color) {
        const k = clave(thumb)
        if (k === "" || mapa[k])
            return
        const c = Qt.hsla(color.hslHue, color.hslSaturation, Math.max(0.3, Math.min(0.6, color.hslLightness)), 1)
        mapa[k] = c.toString()
        AppSettings.guardarTinte(k, mapa[k])
        revision++
    }

    function pide(thumb) {
        if (!thumb || de(thumb) !== "" || pendiente === thumb || cola.indexOf(thumb) >= 0 || cola.length > 160)
            return
        cola.push(thumb)
        if (pendiente === "" && !respiro.running)
            respiro.start()
    }

    function sigue() {
        pendiente = ""
        respiro.restart()
    }

    // De una en una y con calma: primero llega lo que se ve.
    readonly property Timer respiro: Timer {
        interval: 350
        onTriggered: {
            let t = root.cola.shift()
            while (t && root.de(t) !== "")
                t = root.cola.shift()
            root.pendiente = t || ""
        }
    }

    // Una carátula que no llega no para a las demás.
    readonly property Timer tope: Timer {
        interval: 3000
        running: root.pendiente !== ""
        onTriggered: root.sigue()
    }
}
