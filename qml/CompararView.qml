import QtQuick
import app.musicplayer

// Comparar dos meses o dos años (Historia › Meses): sus cifras enfrentadas, las horas de cada uno, cuánto se
// parecen y quién sube y quién baja. Los cambios van en parte del tiempo de cada periodo, así un año a
// medias se puede poner al lado de uno entero.
Item {
    id: root

    property real bottomInset: 0
    // Por dónde empieza: el mes (`AAAA-MM`) o el año de hoy.
    property string hoy: ""
    property bool deAnios: false
    property string a: ""
    property string b: ""

    signal cerrada()

    readonly property var datos: {
        try {
            return JSON.parse(Historia.comparaJson)
        } catch (error) {
            return ({})
        }
    }
    readonly property bool listo: datos.a !== undefined && datos.a.clave === a && datos.b.clave === b
    // La última que llegó entera: al cambiar de periodo no parpadea.
    property var visto: null
    onDatosChanged: if (datos.a !== undefined) visto = datos
    readonly property var ladoA: visto ? visto.a : null
    readonly property var ladoB: visto ? visto.b : null
    readonly property var periodos: !visto ? [] : deAnios ? visto.anios.map(x => ({ id: x, label: x })) : visto.meses
    readonly property color tonoA: Theme.textMuted
    readonly property color tonoB: Theme.accent

    function pide() {
        if (a !== "" && b !== "")
            Historia.loadCompara(a, b)
    }
    function mesAntes(clave) {
        const y = parseInt(clave.slice(0, 4)), m = parseInt(clave.slice(5, 7))
        return m > 1 ? y + "-" + ("0" + (m - 1)).slice(-2) : (y - 1) + "-12"
    }
    function empieza(anios) {
        deAnios = anios
        b = anios ? hoy.slice(0, 4) : hoy.slice(0, 7)
        a = anios ? "" + (parseInt(b) - 1) : mesAntes(b)
        pide()
    }
    // El periodo de antes (1) o el de después (-1) entre los que tienen música.
    function mueve(clave, hacia) {
        const i = periodos.findIndex(p => p.id === clave)
        // Uno sin música no está en la lista: se entra por el más cercano.
        const cerca = i >= 0 ? i + hacia : hacia > 0 ? periodos.findIndex(p => p.id < clave) : periodos.length - 1 - periodos.slice().reverse().findIndex(p => p.id > clave)
        return cerca >= 0 && cerca < periodos.length ? periodos[cerca].id : clave
    }
    function numero(n) { return Math.round(n).toLocaleString(Qt.locale(Theme.lang), "f", 0) }

    component Elige: Row {
        id: elige
        property string clave
        property string titulo
        property color tono
        signal movido(string clave)
        spacing: 6
        IconButton { icon: Theme.iconBack; iconSize: 18; label: Theme.t("Periodo anterior"); enabled: root.mueve(elige.clave, 1) !== elige.clave; opacity: enabled ? 1 : 0.35; onClicked: elige.movido(root.mueve(elige.clave, 1)) }
        Item {
            width: 218
            height: Theme.hit
            Rectangle { width: 9; height: 9; radius: height / 2; color: elige.tono; x: (parent.width - rotulo.width) / 2 - 16; anchors.verticalCenter: parent.verticalCenter }
            Text { id: rotulo; anchors.centerIn: parent; text: elige.titulo; color: Theme.text; font.pixelSize: Theme.fontHeading; font.weight: Font.Bold }
        }
        IconButton { icon: Theme.iconForward; iconSize: 18; label: Theme.t("Periodo siguiente"); enabled: root.mueve(elige.clave, -1) !== elige.clave; opacity: enabled ? 1 : 0.35; onClicked: elige.movido(root.mueve(elige.clave, -1)) }
    }

    Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: todo.implicitHeight + 24
        bottomMargin: root.bottomInset
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        WheelScroll { view: flick }

        Column {
            id: todo
            x: Theme.margin
            width: flick.width - 2 * Theme.margin
            spacing: 18

            Item {
                width: parent.width
                height: Theme.hit + 8
                IconButton { anchors.verticalCenter: parent.verticalCenter; icon: Theme.iconBack; label: Theme.t("Volver a los meses"); solid: true; onClicked: root.cerrada() }
                Row {
                    anchors.centerIn: parent
                    spacing: 14
                    Elige { clave: root.a; titulo: root.ladoA ? root.ladoA.titulo : root.a; tono: root.tonoA; onMovido: c => { root.a = c; root.pide() } }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: Theme.t("frente a"); color: Theme.textFaint; font.pixelSize: Theme.fontSmall }
                    Elige { clave: root.b; titulo: root.ladoB ? root.ladoB.titulo : root.b; tono: root.tonoB; onMovido: c => { root.b = c; root.pide() } }
                }
                Tabs {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    navigate: false
                    well: true
                    current: root.deAnios ? "ano" : "mes"
                    tabs: [{ id: "mes", label: Theme.t("Meses") }, { id: "ano", label: Theme.t("Años") }]
                    onPicked: id => root.empieza(id === "ano")
                }
            }

            Row {
                visible: root.visto !== null
                width: parent.width
                spacing: 16
                opacity: root.listo ? 1 : 0.6
                Behavior on opacity { NumberAnimation { duration: Theme.animFast } }

                // ---- Las cifras, enfrentadas ----
                Glass {
                    id: cifras
                    width: (parent.width - 16) * 0.58
                    height: 372
                    radius: Theme.radiusL
                    tint: Theme.glassStrong
                    readonly property var filas: !root.visto ? [] : [
                        { l: Theme.t("Minutos"), a: root.ladoA.totales.minutos, b: root.ladoB.totales.minutos },
                        { l: Theme.t("Escuchas"), a: root.ladoA.totales.escuchas, b: root.ladoB.totales.escuchas },
                        { l: Theme.t("Canciones"), a: root.ladoA.totales.canciones, b: root.ladoB.totales.canciones },
                        { l: Theme.t("Artistas"), a: root.ladoA.totales.artistas, b: root.ladoB.totales.artistas },
                        { l: Theme.t("Canciones nuevas"), a: root.ladoA.nuevas, b: root.ladoB.nuevas },
                        { l: Theme.t("Días con música"), a: root.ladoA.totales.dias, b: root.ladoB.totales.dias } ]
                    Column {
                        x: 24
                        y: 20
                        width: parent.width - 48
                        spacing: 9
                        Repeater {
                            model: cifras.filas
                            Item {
                                id: cifra
                                required property var modelData
                                readonly property real maximo: Math.max(1, modelData.a, modelData.b)
                                readonly property real medio: (width - 24) / 2
                                width: cifras.width - 48
                                height: 47
                                Text { anchors.horizontalCenter: parent.horizontalCenter; y: 2; text: cifra.modelData.l; color: Theme.textMuted; font.pixelSize: Theme.fontSmall }
                                Text { y: 0; text: root.numero(cifra.modelData.a); color: cifra.modelData.a >= cifra.modelData.b ? Theme.text : Theme.textMuted; font.pixelSize: Theme.fontHeading; font.weight: Font.Bold; font.features: ({ "tnum": 1 }) }
                                Text { anchors.right: parent.right; y: 0; text: root.numero(cifra.modelData.b); color: cifra.modelData.b >= cifra.modelData.a ? Theme.text : Theme.textMuted; font.pixelSize: Theme.fontHeading; font.weight: Font.Bold; font.features: ({ "tnum": 1 }) }
                                Rectangle {
                                    height: 8
                                    y: 31
                                    radius: height / 2
                                    color: root.tonoA
                                    width: cifra.modelData.a > 0 ? Math.max(4, cifra.medio * cifra.modelData.a / cifra.maximo) : 0
                                    x: cifra.medio - width
                                    Behavior on width { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.animSheet; easing.type: Easing.OutCubic } }
                                }
                                Rectangle {
                                    height: 8
                                    y: 31
                                    radius: height / 2
                                    color: root.tonoB
                                    x: cifra.medio + 24
                                    width: cifra.modelData.b > 0 ? Math.max(4, cifra.medio * cifra.modelData.b / cifra.maximo) : 0
                                    Behavior on width { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.animSheet; easing.type: Easing.OutCubic } }
                                }
                            }
                        }
                    }
                }

                // ---- Cuánto se parecen ----
                Glass {
                    width: (parent.width - 16) * 0.42
                    height: 372
                    radius: Theme.radiusL
                    tint: Theme.glass
                    Item {
                        x: 20
                        y: 20
                        width: 208
                        height: 208
                        Reloj24 {
                            anchors.fill: parent
                            hueco: 0.58
                            // Cada periodo con su propio total: se comparan las horas, no la cantidad.
                            function partes(l) { const s = Math.max(1, l.reduce((x, y) => x + y, 0)); return l.map(v => v / s * 1000) }
                            horas: root.ladoB ? partes(root.ladoB.reloj) : []
                            detras: root.ladoA ? partes(root.ladoA.reloj) : null
                            color: root.tonoB
                            colorDetras: root.tonoA
                        }
                        Column {
                            anchors.centerIn: parent
                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: root.visto ? Math.round(root.visto.parecido * 100) + " %" : ""; color: Theme.text; font.pixelSize: Theme.fontTitle; font.weight: Font.Bold; font.features: ({ "tnum": 1 }) }
                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: Theme.t("de parecido"); color: Theme.textMuted; font.pixelSize: Theme.fontMini }
                        }
                    }
                    Column {
                        x: 244
                        y: 26
                        width: parent.width - x - 16
                        spacing: 14
                        Repeater {
                            model: root.visto ? [{ l: Theme.t("Suben"), q: root.visto.suben, s: "+" }, { l: Theme.t("Bajan"), q: root.visto.bajan, s: "−" }] : []
                            Column {
                                id: grupo
                                required property var modelData
                                visible: modelData.q.length > 0
                                width: parent.width
                                spacing: 2
                                SectionLabel { text: grupo.modelData.l }
                                Repeater {
                                    model: grupo.modelData.q
                                    Item {
                                        id: cambio
                                        required property var modelData
                                        width: grupo.width
                                        height: 30
                                        Tocable { pista: cambio.modelData; que: "artist"; anchors.leftMargin: -6 }
                                        Text { anchors.verticalCenter: parent.verticalCenter; width: parent.width - 56; text: cambio.modelData.artist; color: Theme.text; font.pixelSize: Theme.fontBase; elide: Text.ElideRight }
                                        Text { anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter; text: grupo.modelData.s + Math.max(1, Math.round(Math.abs(cambio.modelData.delta) * 100)) + " %"; color: grupo.modelData.s === "+" ? Theme.accent : Theme.textMuted; font.pixelSize: Theme.fontSmall; font.weight: Font.DemiBold; font.features: ({ "tnum": 1 }) }
                                    }
                                }
                            }
                        }
                    }
                    Text {
                        x: 24
                        y: parent.height - height - 22
                        width: parent.width - 48
                        text: !root.visto ? "" : root.visto.enComun === 0 ? Theme.t("Ni una canción en común.")
                            : Theme.tf("{0} canciones en común.", root.visto.enComun) + (root.visto.comunes.length ? " " + Theme.tf("La que más, «{0}».", root.visto.comunes[0].title) : "")
                        color: Theme.textMuted
                        font.pixelSize: Theme.fontBase
                        wrapMode: Text.WordWrap
                    }
                }
            }

            // ---- Lo más escuchado de cada uno ----
            Row {
                visible: root.visto !== null
                width: parent.width
                spacing: 16
                Repeater {
                    model: root.visto ? [root.visto.a, root.visto.b] : []
                    Glass {
                        id: tope
                        required property var modelData
                        required property int index
                        width: (todo.width - 16) / 2
                        height: 58 + 58 * Math.max(1, modelData.topCanciones.length) + 12
                        radius: Theme.radiusL
                        tint: Theme.glass
                        Rectangle { x: 22; y: 25; width: 9; height: 9; radius: height / 2; color: tope.index ? root.tonoB : root.tonoA }
                        SectionLabel { x: 40; y: 22; text: tope.modelData.titulo }
                        Column {
                            x: 12
                            y: 52
                            width: parent.width - 24
                            Repeater {
                                model: tope.modelData.topCanciones
                                Item {
                                    id: fila
                                    required property var modelData
                                    required property int index
                                    width: tope.width - 24
                                    height: 58
                                    Tocable { id: tocaFila; pista: fila.modelData; caratula: caraFila; radio: Theme.radiusM }
                                    CaraHistoria { id: caraFila; x: 10; anchors.verticalCenter: parent.verticalCenter; width: 42; height: 42; pista: fila.modelData }
                                    Column {
                                        x: 64
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width - x - 60
                                        spacing: 1
                                        Text { width: parent.width; text: fila.modelData.title; color: tocaFila.suena ? Theme.accent : Theme.text; font.pixelSize: Theme.fontBase; font.weight: Font.DemiBold; elide: Text.ElideRight }
                                        Text { width: parent.width; text: fila.modelData.artist; color: Theme.textMuted; font.pixelSize: Theme.fontSmall; elide: Text.ElideRight }
                                    }
                                    Text { anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; text: fila.modelData.escuchas; color: Theme.textMuted; font.pixelSize: Theme.fontSmall; font.features: ({ "tnum": 1 }) }
                                }
                            }
                            Text { visible: tope.modelData.topCanciones.length === 0; x: 12; text: Theme.t("Sin música en este periodo."); color: Theme.textFaint; font.pixelSize: Theme.fontBase }
                        }
                    }
                }
            }
        }
    }
}
