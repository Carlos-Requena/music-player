pragma Singleton
import QtQuick
import app.musicplayer

// El DJ invitado, en palabras: qué maneras hay, la marca de cada canción suya en la cola y lo que dice de ella
// la mascota. Quién entra y dónde lo decide `src/dj.rs`; los motivos son los de `dj::Invitada`.
QtObject {
    id: root

    readonly property string manera: AppSettings.opcion("dj", AppSettings.revision)
    readonly property string cada: AppSettings.opcion("djCada", AppSettings.revision) || "3"
    readonly property bool puesto: manera !== "" && manera !== "no"

    readonly property var maneras: [
        { id: "no", label: Theme.t("Sin DJ") },
        { id: "gemela", label: Theme.t("Gemela de la que suena") },
        { id: "mismo", label: Theme.t("Otra del mismo artista") },
        { id: "historia", label: Theme.t("De tu historia") }
    ]
    function cadaTexto(n) {
        return n === "1" ? Theme.t("Una tras cada canción tuya") : Theme.tf("Una cada {0} tuyas", n)
    }

    // El menú del botón de la cola.
    function menu() {
        const opciones = maneras.map(m => ({ id: "dj:" + m.id, label: m.label, checked: m.id === (puesto ? manera : "no") }))
        return {
            kind: "elige", title: Theme.t("DJ invitado"),
            opciones: puesto ? opciones.concat(["1", "2", "3", "5"].map(n => ({ id: "djCada:" + n, label: cadaTexto(n), checked: n === cada }))) : opciones,
            elige: id => {
                const [clave, valor] = id.split(":")
                const nuevo = valor === "no" || (clave === "djCada" && valor === "3") ? "" : valor
                // Pulsar la que ya está puesta pide otra: sin cambio en la opción, `Main` no se entera.
                if (nuevo === AppSettings.opcion(clave, AppSettings.revision))
                    Player.aplicaDj()
                else
                    AppSettings.setOpcion(clave, nuevo)
            }
        }
    }

    // Lo que se lee al lado de una canción suya.
    function marca(invitada) {
        if (!invitada)
            return ""
        return invitada.motivo === "gemela" ? Theme.t("gemela")
             : invitada.motivo === "relacionada" || invitada.motivo === "olvidada" ? Theme.t("de tu historia") : Theme.t("del mismo artista")
    }

    // Por qué la ha metido: varias maneras de decirlo por motivo, siempre la misma para la misma canción.
    function frase(pista) {
        const i = pista.invitada, mes = i.mes ? Theme.mes(i.mes) : ""
        let dichos = []
        if (i.motivo === "gemela")
            dichos = [Theme.tf("La he metido yo: suena como «{0}».", i.de), Theme.tf("Si te gusta «{0}», prueba con esta.", i.de),
                      Theme.tf("Esta es mía. Va en la línea de «{0}».", i.de)]
        else if (i.motivo === "artista")
            dichos = [Theme.tf("Otra de {0}. Esta la he puesto yo.", i.nombre), Theme.tf("Un poco más de {0}, cosa mía.", i.nombre)]
        else if (i.motivo === "disco" && mes)
            dichos = [Theme.tf("Del mismo disco. La oías en {0}.", mes), Theme.tf("Otra de «{0}», que sonó mucho en {1}.", i.nombre, mes)]
        else if (i.motivo === "suya" && mes)
            dichos = [Theme.tf("También de {0}. La oías en {1}.", i.nombre, mes), Theme.tf("Otra de {0}, de las que ponías en {1}.", i.nombre, mes)]
        else if (i.motivo === "relacionada" && mes)
            dichos = [Theme.tf("Pega con «{0}», y la oías mucho en {1}.", i.de, mes), Theme.tf("De tu historia, y va bien tras «{0}».", i.de)]
        else if (i.motivo === "olvidada" && mes)
            dichos = [Theme.tf("¿Te acuerdas? Sonaba mucho en {0}.", mes), Theme.tf("La he rescatado: la ponías mucho en {0}.", mes)]
        if ((i.motivo === "olvidada" || i.motivo === "relacionada") && i.meses > 1)
            dichos.push(Theme.tf("Hacía {0} meses que no la oías.", i.meses))
        if (!dichos.length)
            return Theme.t("Esta la he metido yo.")
        const n = Array.from(pista.videoId || pista.title || "").reduce((suma, c) => suma + c.charCodeAt(0), 0)
        return dichos[n % dichos.length]
    }
}
