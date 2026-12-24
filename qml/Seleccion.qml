import QtQuick
import app.musicplayer

// Varias canciones elegidas a la vez en una lista: ⌘ o Ctrl con el clic pone y quita una, Mayús suma
// hasta ahí y ⌘A las elige todas. Quien la usa le da las pistas a la vista (`lista`) y pinta las
// marcadas; `FranjaFiltro` y el menú de clic derecho actúan sobre `pistas`.
QtObject {
    id: root

    property var lista: []
    // Qué se puede hacer además de lo común: "playlist" (quitar de ella), "megusta" o "descargas".
    property string origen: ""
    // De qué playlist se quitan: `{ id, titulo }`.
    property var enPlaylist: null

    property var marcas: ({})
    readonly property var pistas: lista.filter(t => marcas[clave(t)] === true)
    readonly property int cuantas: pistas.length
    readonly property bool hay: cuantas > 0
    // Desde dónde cuenta Mayús.
    property int ancla: 0

    // Donde cada canción sale una vez y se pinta por su carátula («Me gusta», Descargas).
    property bool porCancion: false
    // La fila de una playlist propia es única (la misma canción puede estar dos veces).
    function clave(pista) {
        return pista ? !porCancion && pista.setVideoId || pista.videoId || "" : ""
    }
    // `marcas` se pasa para que los enlaces de QML dependan de ella.
    function marcada(pista, marcas) {
        return marcas[clave(pista)] === true
    }

    // Clic en la fila `i` con las teclas `mods`. `false` si es un clic normal, que sigue su curso.
    function toca(i, mods) {
        if (i < 0 || i >= lista.length)
            return false
        if (mods & Qt.ShiftModifier) {
            const nuevas = Object.assign({}, marcas)
            for (let k = Math.min(ancla, i); k <= Math.max(ancla, i) && k < lista.length; ++k)
                nuevas[clave(lista[k])] = true
            marcas = nuevas
            return true
        }
        ancla = i
        if (mods & Qt.ControlModifier) {
            const nuevas = Object.assign({}, marcas)
            if (nuevas[clave(lista[i])])
                delete nuevas[clave(lista[i])]
            else
                nuevas[clave(lista[i])] = true
            marcas = nuevas
            return true
        }
        limpia()
        return false
    }

    function todas() {
        const nuevas = {}
        for (const pista of lista)
            nuevas[clave(pista)] = true
        marcas = nuevas
    }
    function limpia() {
        if (hay || Object.keys(marcas).length > 0)
            marcas = ({})
    }

    // Lo que se le pasa al menú para actuar sobre todas.
    function paraMenu(pagina) {
        return { kind: "varias", title: Theme.tf("{0} canciones", cuantas), pistas: pistas, origen: origen, enPlaylist: enPlaylist, pagina: pagina || "", seleccion: root }
    }
}
