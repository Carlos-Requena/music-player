pragma Singleton
import QtQuick
import app.musicplayer

// Ecualizador, corrección para auriculares y amplificador: filtros de mpv (`audio::effects_chain`), en su propio
// proceso. Se guardan en `ecualizador`, `ecualizadorBandas`, `amplificador` y `auriculares` o, si la salida que
// suena tiene el suyo, con las mismas claves dentro de `ecualizadorSalida:<id>`. `Player.applyEffects` los pone
// en el audio que suena. Los enseñan `AjustesEcualizador`, `AjustesAuriculares` y `LineaOpcion`.
QtObject {
    id: root

    readonly property var freqs: ["31", "62", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"]
    readonly property var presets: [
        { id: "plano", label: "Plano", gains: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0] },
        { id: "graves", label: "Graves", gains: [6, 5, 4, 2, 0, 0, 0, 0, 0, 0] },
        { id: "voz", label: "Voz", gains: [-2, -1, 0, 2, 4, 4, 3, 1, 0, -1] },
        { id: "agudos", label: "Agudos", gains: [0, 0, 0, 0, 0, 1, 2, 4, 5, 6] },
        { id: "electronica", label: "Electrónica", gains: [5, 4, 1, 0, -2, 1, 0, 2, 4, 5] }
    ]
    readonly property string salida: Catalog.salidaActiva.id || "auto"
    readonly property string clave: "ecualizadorSalida:" + salida
    readonly property var suyo: leeJson(AppSettings.opcion("ecualizadorSalida:" + salida, AppSettings.revision))
    readonly property bool conSuyo: suyo !== null && suyo.usa === true
    readonly property var perfil: conSuyo ? suyo : ({
        ecualizador: AppSettings.opcion("ecualizador", AppSettings.revision),
        ecualizadorBandas: AppSettings.opcion("ecualizadorBandas", AppSettings.revision),
        amplificador: AppSettings.opcion("amplificador", AppSettings.revision),
        auriculares: AppSettings.opcion("auriculares", AppSettings.revision)
    })
    readonly property bool puesto: perfil.ecualizador === "si"
    // Corrección de unos auriculares: `{ modelo, fuente, ruta, bandas, previo, antes }`.
    readonly property var correccion: leeJson(perfil.auriculares || "")
    readonly property bool retocada: correccion !== null && !igual(correccion.bandas, gains)
    // La que se está bajando.
    property var pedida: null

    function leeJson(texto) {
        try {
            return texto === "" ? null : JSON.parse(texto)
        } catch (error) {
            return null
        }
    }
    function igual(unas, otras) {
        return unas !== undefined && unas.every((g, i) => Math.abs(g - otras[i]) < 0.05)
    }
    // Guarda en el de esta salida o en el general, y lo pone en lo que suena.
    function guarda(cambios) {
        if (conSuyo)
            AppSettings.setOpcion(clave, JSON.stringify(Object.assign({}, suyo, cambios)))
        else
            for (const que in cambios)
                AppSettings.setOpcion(que, cambios[que])
        Player.applyEffects()
    }
    // Lo suyo se conserva al volver al general, por si se vuelve a activar.
    function usaSuyo(on) {
        AppSettings.setOpcion(clave, JSON.stringify(Object.assign({}, suyo !== null ? suyo : perfil, { usa: on })))
        Player.applyEffects()
    }
    function corrige(modelo, medicion) {
        pedida = { clave: clave, modelo: modelo, fuente: medicion.fuente, ruta: medicion.ruta }
        AppSettings.bajarCorreccion(medicion.ruta)
    }
    function quitaCorreccion() {
        const antes = correccion.antes || {}
        guarda({ auriculares: "", ecualizador: antes.ecualizador || "", ecualizadorBandas: antes.ecualizadorBandas || "" })
    }
    readonly property Connections oye: Connections {
        target: AppSettings
        function onCorreccionLista(ruta, texto) {
            const p = root.pedida, nueva = root.leeJson(texto)
            // Si mientras tanto ha cambiado la salida, no es para esta.
            if (p === null || nueva === null || p.ruta !== ruta || p.clave !== root.clave)
                return
            root.pedida = null
            const antes = root.correccion !== null ? root.correccion.antes
                : { ecualizador: root.perfil.ecualizador || "", ecualizadorBandas: root.perfil.ecualizadorBandas || "" }
            commit.stop()
            root.guarda({
                ecualizador: "si", ecualizadorBandas: nueva.bandas.join(","),
                auriculares: JSON.stringify({ modelo: p.modelo, fuente: p.fuente, ruta: ruta, bandas: nueva.bandas, previo: nueva.previo, antes: antes })
            })
        }
    }

    // Ganancias guardadas (dB); se editan en `gains` y se guardan sin prisa.
    readonly property var stored: {
        const raw = perfil.ecualizadorBandas || ""
        const out = raw === "" ? [] : raw.split(",").map(v => Number(v) || 0)
        while (out.length < 10)
            out.push(0)
        return out
    }
    readonly property real storedBoost: Number(perfil.amplificador) || 0
    // Lo guardado cambia también al pasar a otra salida o al quitar una corrección.
    onStoredChanged: if (!commit.running) gains = stored
    onStoredBoostChanged: if (!commit.running) boost = storedBoost
    onClaveChanged: {
        commit.stop()
        gains = stored
        boost = storedBoost
    }
    property var gains: stored
    property real boost: storedBoost
    readonly property string preset: {
        const found = presets.find(p => p.gains.every((g, i) => Math.abs(g - gains[i]) < 0.05))
        return found ? found.id : ""
    }

    function setGain(band, value) {
        const next = gains.slice()
        next[band] = Math.round(value * 2) / 2
        gains = next
        commit.restart()
    }
    function setBoost(value) {
        boost = Math.round(value * 2) / 2
        commit.restart()
    }
    function label(db) {
        return (db > 0 ? "+" : db < 0 ? "−" : "") + Theme.numero(Math.abs(db), Math.abs(db) % 1 ? 1 : 0)
    }

    // Guarda y aplica al soltar o tras una pausa: cambiar `af` corta el audio un
    // instante, así que no se hace a cada píxel del arrastre.
    readonly property Timer commit: Timer {
        interval: 250
        onTriggered: {
            const allZero = root.gains.every(g => g === 0)
            root.guarda({
                ecualizadorBandas: allZero ? "" : root.gains.join(","),
                amplificador: root.boost === 0 ? "" : String(root.boost)
            })
        }
    }
}
