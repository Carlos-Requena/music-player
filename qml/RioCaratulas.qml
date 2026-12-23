import QtQuick
import QtQuick.Effects
import app.musicplayer

// Las carátulas del Río (ADR-33): lo más escuchado de cada cresta, posado sobre ella, y el abanico
// con las canciones del día que se señala. Solo dibuja y responde qué hay en un punto (`enPunto`);
// el ratón lo lleva el `MouseArea` del río. En reposo no se mueve.
Item {
    id: root

    property var serie: []
    // Día señalado (-1: ninguno) y el elegido.
    property int senalado: -1
    property int elegido: -1
    property real padX: 24
    property real plotW: 100
    // Altura del borde de arriba del río en el punto `u` (0…1): `borde(u, intensidad)`.
    property var borde: (u, i) => 0
    // Cambia cuando se mueve ese borde (obliga a recalcularlo).
    property real marea: 0
    property var colorDe: (p) => Theme.neutralTint
    property var siglasDe: (texto) => ""

    // Carátula del abanico bajo el ratón: `{ obra, punto }` o null.
    property var sobre: null

    readonly property real lado: 58

    function obras(p) {
        return p ? (p.obras && p.obras.length ? p.obras : p.obra ? [{ titulo: p.obra, artista: p.artista, thumb: p.thumb, color: p.color, videoId: "" }] : []) : []
    }
    function xDe(i) {
        return padX + (serie.length > 1 ? i / (serie.length - 1) : 0.5) * plotW
    }
    // `marea` va como argumento: leída sin usarla, el QML compilado la descarta (TRAMPAS).
    function yDe(i, marea) {
        return borde(serie.length > 1 ? i / (serie.length - 1) : 0.5, Number(serie[i].intensidad) || 0)
    }

    // Días con la carátula a la vista en reposo: las crestas que destacan, bien separadas.
    readonly property var crestas: {
        const n = serie.length, out = []
        const cabe = Math.max(1, Math.round(56 / Math.max(1, plotW / Math.max(1, n - 1))))
        const orden = serie.map((p, i) => ({ i: i, v: Number(p.intensidad) || 0 }))
            // Solo crestas de verdad: más altas que sus vecinas (o iguales).
            .filter(o => o.v >= 0.25 && obras(serie[o.i]).length
                    && o.v >= (o.i > 0 ? Number(serie[o.i - 1].intensidad) || 0 : 0)
                    && o.v >= (o.i < n - 1 ? Number(serie[o.i + 1].intensidad) || 0 : 0))
            .sort((a, b) => b.v - a.v)
        for (const o of orden)
            if (out.every(j => Math.abs(j - o.i) >= cabe) && out.length < 14)
                out.push(o.i)
        return out
    }

    // Qué hay en el punto: la carátula del abanico, el abanico entero (que retiene su día) o nada.
    function enPunto(px, py) {
        const f = abanicos.itemAt(turno)
        sobre = null
        if (!f || !f.abierto || f.dia < 0)
            return false
        for (let k = 0; k < f.lista.length; ++k) {
            const c = f.centro(k)
            if (Math.hypot(px - c.x, py - c.y) < lado / 2 + 2) {
                sobre = { obra: f.lista[k], k: k, x: c.x, y: c.y }
                return true
            }
        }
        const medio = f.lista.length * lado / 2
        return Math.abs(px - f.cx) < medio && py > f.cima - lado - 24 && py < f.cima
    }

    // Dos abanicos por turnos: mientras se abre el del día nuevo, se recoge el del anterior.
    property int turno: 0
    onSenaladoChanged: {
        sobre = null
        cerrar(turno)
        if (senalado >= 0 && obras(serie[senalado]).length)
            abre.restart()
        else
            abre.stop()
    }
    onSerieChanged: { sobre = null; cerrar(0); cerrar(1) }
    function cerrar(k) {
        const f = abanicos.itemAt(k)
        if (f)
            f.abierto = false
    }
    // Un respiro: al cruzar el río deprisa no se abre un abanico por cada día.
    Timer {
        id: abre
        interval: 60
        onTriggered: {
            if (root.senalado < 0 || root.senalado >= root.serie.length)
                return
            root.turno = 1 - root.turno
            const f = abanicos.itemAt(root.turno)
            f.apertura = 0
            f.dia = root.senalado
            f.abierto = true
        }
    }

    component Redonda: Item {
        id: redonda
        property var obra: null
        property color borde: Qt.rgba(1, 1, 1, 0.45)
        property real grueso: 1.5
        RectangularShadow {
            anchors.fill: parent
            offset.y: 6
            radius: width / 2
            blur: 16
            color: Theme.shadow
        }
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            visible: !redonda.obra || !redonda.obra.thumb
            color: redonda.obra ? root.colorDe(redonda.obra) : Theme.placeholder
            Text {
                anchors.centerIn: parent
                text: redonda.obra ? root.siglasDe(redonda.obra.artista) : ""
                color: Theme.text
                font.pixelSize: Theme.fontMini
                font.weight: Font.Bold
            }
        }
        Cover {
            readonly property int pixeles: 120
            anchors.fill: parent
            visible: load
            load: redonda.obra !== null && !!redonda.obra.thumb
            thumb: load ? redonda.obra.thumb : ""
            pixels: pixeles
            radius: width / 2
        }
        Rectangle {
            anchors.fill: parent
            anchors.margins: -redonda.grueso
            radius: width / 2
            color: "transparent"
            border.width: redonda.grueso
            border.color: redonda.borde
        }
    }

    Repeater {
        model: root.crestas
        Redonda {
            id: posada
            required property int modelData
            readonly property var punto: modelData < root.serie.length ? root.serie[modelData] : null
            readonly property bool elegida: modelData === root.elegido
            // Deja su sitio al abanico abierto: el de su día y el de los de al lado, si lo pisa.
            readonly property Item abierto: abanicos.count > root.turno ? abanicos.itemAt(root.turno) : null
            readonly property bool oculta: abierto !== null && abierto.abierto
                && Math.abs(root.xDe(modelData) - abierto.cx) < abierto.lista.length * root.lado / 2 + 18
            property real r: oculta ? 0 : elegida ? 25 : 20
            Behavior on r { enabled: !Theme.reducedMotion; SpringAnimation { spring: Theme.springStiff; damping: Theme.springDamp; epsilon: 0.1 } }
            readonly property real cima: punto ? root.yDe(modelData, root.marea) : 0
            obra: punto ? root.obras(punto)[0] || null : null
            visible: r > 1
            width: 2 * r
            height: width
            x: root.xDe(modelData) - r
            y: Math.max(2, cima - 9 - 2 * r)
            borde: punto && punto.pico ? Theme.accent : elegida ? Theme.text : Qt.rgba(1, 1, 1, 0.45)
            grueso: elegida || (punto && punto.pico) ? 2.5 : 1.5
        }
    }

    Repeater {
        id: abanicos
        model: 2
        Item {
            id: abanico
            property int dia: -1
            property bool abierto: false
            property real apertura: 0
            readonly property var punto: dia >= 0 && dia < root.serie.length ? root.serie[dia] : null
            readonly property var lista: root.obras(punto).slice(0, 5)
            readonly property real cx: Math.max(lista.length * root.lado / 2 + 6, Math.min(root.width - lista.length * root.lado / 2 - 6, dia >= 0 ? root.xDe(dia) : 0))
            readonly property real cima: punto ? root.yDe(dia, root.marea) : 0
            states: State {
                when: abanico.abierto
                PropertyChanges { abanico.apertura: 1 }
            }
            transitions: Transition {
                NumberAnimation { property: "apertura"; duration: Theme.animSheet; easing.type: Easing.OutBack; easing.overshoot: 1.1 }
            }
            visible: apertura > 0.02 && dia >= 0
            opacity: Math.min(1, apertura * 1.6)

            function centro(k) {
                const o = k - (lista.length - 1) / 2, x0 = dia >= 0 ? root.xDe(dia) : 0
                return Qt.point(x0 + (cx + o * root.lado - x0) * apertura,
                                Math.max(root.lado / 2 + 2, cima - 12 - root.lado / 2 - (6 - Math.abs(o) * 5) * apertura))
            }

            Repeater {
                model: abanico.lista
                Redonda {
                    required property var modelData
                    required property int index
                    readonly property bool bajo: root.sobre !== null && abanico.abierto && root.sobre.k === index
                    readonly property point c: abanico.centro(index)
                    property real r: (bajo ? 32 : 26) * Math.max(0.3, Math.min(1.1, abanico.apertura))
                    Behavior on r { enabled: !Theme.reducedMotion && abanico.apertura > 0.95; SpringAnimation { spring: Theme.springStiff; damping: Theme.springDamp; epsilon: 0.1 } }
                    obra: modelData
                    z: bajo ? 9 : -index
                    width: 2 * r
                    height: width
                    x: c.x - r
                    y: c.y - r
                    rotation: (index - (abanico.lista.length - 1) / 2) * 6 * abanico.apertura
                    borde: Theme.text
                    grueso: bajo ? 3 : 2
                }
            }
        }
    }

    // El nombre de la que se señala, debajo de ella.
    Rectangle {
        visible: root.sobre !== null
        x: root.sobre ? Math.max(4, Math.min(root.width - width - 4, root.sobre.x - width / 2)) : 0
        y: root.sobre ? root.sobre.y + 36 : 0
        width: nombre.width + 24
        height: nombre.implicitHeight + 12
        radius: height / 2
        color: Theme.text
        Text {
            id: nombre
            anchors.centerIn: parent
            width: Math.min(implicitWidth, 320)
            text: root.sobre ? root.sobre.obra.titulo : ""
            color: Theme.ground
            font.pixelSize: Theme.fontSmall
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
    }
}
