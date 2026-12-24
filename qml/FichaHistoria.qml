import QtQuick
import app.musicplayer

// Tu historia con una canción o con un artista: desde cuándo, cuántas veces, qué días, a qué horas y su
// récord. Una hoja centrada que se abre desde el clic derecho en cualquier canción («Tu historia con
// ella»), desde la página de un artista y desde la propia Historia.
FocusScope {
    id: root

    // Lo que se pide: `{ que, videoId, artist, title, thumb }`. La anterior se guarda para volver.
    property var pedido: null
    property var antes: []
    readonly property bool abierta: pedido !== null

    signal closed()

    readonly property var datos: {
        try {
            return JSON.parse(Historia.fichaJson)
        } catch (error) {
            return ({})
        }
    }
    readonly property bool deArtista: pedido !== null && pedido.que === "artist"
    readonly property bool llego: abierta && datos.que === pedido.que && (deArtista ? datos.artist === pedido.artist : datos.videoId === pedido.videoId || datos.title === pedido.title)
    readonly property bool nunca: llego && !(datos.escuchas > 0)
    readonly property var f: llego && datos.escuchas > 0 ? datos : ({})
    readonly property var cara: ({ title: deArtista ? "" : pedido ? pedido.title : "", artist: pedido ? pedido.artist : "", thumb: f.thumb || (pedido ? pedido.thumb || "" : "") })
    readonly property color tono: Catalog.colorDe(cara)

    function abre(que, pista) {
        antes = []
        pide({ que: que, videoId: pista.videoId || "", artist: pista.artist || pista.subtitle || "", title: pista.title || "", thumb: pista.thumb || "" })
        forceActiveFocus()
    }
    function pide(p) {
        pedido = p
        Tintes.pide(p.thumb)
        flick.contentY = 0
        Historia.loadFicha(p.que, p.videoId, p.artist, p.title)
    }
    function vuelve() {
        if (antes.length) {
            const lista = antes.slice(), p = lista.pop()
            antes = lista
            pide(p)
        } else
            cierra()
    }
    function cierra() {
        if (!abierta)
            return
        pedido = null
        closed()
    }

    property real shown: abierta ? 1 : 0
    Behavior on shown {
        enabled: !Theme.reducedMotion
        NumberAnimation { duration: root.abierta ? Theme.animNormal : Theme.animExit; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOutCurve }
    }
    visible: shown > 0.001
    opacity: shown
    Keys.onEscapePressed: vuelve()

    Rectangle { anchors.fill: parent; color: Theme.scrim }
    TapHandler { acceptedButtons: Qt.AllButtons; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.cierra() }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.NoButton; onWheel: wheel => wheel.accepted = true }

    Rectangle {
        id: panel
        anchors.centerIn: parent
        width: Math.min(860, parent.width - 2 * Theme.margin)
        height: Math.min(contenido.implicitHeight + 96, parent.height - 2 * Theme.margin)
        scale: Theme.reducedMotion ? 1 : Theme.enterScale + (1 - Theme.enterScale) * root.shown
        radius: Theme.radiusL
        color: Qt.tint(Theme.ground, Qt.rgba(root.tono.r, root.tono.g, root.tono.b, Theme.isGrafito ? 0.05 : 0.14))
        border.width: 1
        border.color: Theme.glassBorder
        Behavior on height { enabled: !Theme.reducedMotion && root.shown > 0.9; NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }

        // Los clics de dentro no cierran.
        TapHandler { acceptedButtons: Qt.AllButtons; gesturePolicy: TapHandler.ReleaseWithinBounds }

        IconButton {
            z: 2
            x: 16
            y: 16
            icon: root.antes.length ? Theme.iconBack : Theme.iconClose
            iconSize: 18
            label: root.antes.length ? Theme.t("Volver") : Theme.t("Cerrar")
            solid: true
            onClicked: root.vuelve()
        }

        Flickable {
            id: flick
            y: 72
            width: parent.width
            height: parent.height - y - 8
            contentWidth: width
            contentHeight: contenido.implicitHeight + 16
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            WheelScroll { view: flick }

            Column {
                id: contenido
                x: 32
                width: flick.width - 64
                spacing: 24

                // ---- Quién ----
                Item {
                    width: parent.width
                    height: 148
                    Item {
                        id: grande
                        width: 148
                        height: 148
                        CaraHistoria { anchors.fill: parent; pista: root.cara; pixels: 544; redonda: root.deArtista }
                    }
                    Column {
                        x: 176
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - x
                        spacing: 6
                        Text { width: parent.width; text: root.pedido ? (root.deArtista ? root.pedido.artist : root.pedido.title) : ""; color: Theme.text; font.pixelSize: Theme.fontTitle; font.weight: Font.Bold; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight }
                        Text {
                            visible: !root.deArtista && text !== ""
                            text: root.pedido ? root.pedido.artist : ""
                            color: sobreArtista.hovered ? Theme.text : Theme.textMuted
                            font.pixelSize: Theme.fontBody
                            font.underline: sobreArtista.hovered
                            HoverHandler { id: sobreArtista; cursorShape: Qt.PointingHandCursor }
                            TapHandler {
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: {
                                    root.antes = root.antes.concat([root.pedido])
                                    root.pide({ que: "artist", videoId: "", artist: root.f.artist || root.pedido.artist, title: "", thumb: "" })
                                }
                            }
                        }
                        Text {
                            width: parent.width
                            text: root.nunca ? Theme.t("Todavía no ha sonado en tu historia.")
                                : root.f.primeraTexto ? (root.deArtista ? Theme.tf("Llegó el {0}", root.f.primeraTexto) : Theme.tf("La descubriste el {0}", root.f.primeraTexto))
                                  + (root.f.estreno ? " " + Theme.tf("con «{0}»", root.f.estreno.title) : "") : ""
                            color: Theme.text
                            font.pixelSize: Theme.fontBase
                            wrapMode: Text.WordWrap
                        }
                        Row {
                            topPadding: 6
                            spacing: 8
                            PillButton {
                                visible: !root.deArtista
                                primary: true
                                icon: Theme.iconPlay
                                text: Theme.t("Reproducir")
                                onClicked: { const p = Object.assign({}, root.pedido, { videoId: root.pedido.videoId || root.f.videoId || "", thumb: root.cara.thumb }); root.Window.window.abreDeHistoria(p, "song", grande) }
                            }
                            PillButton {
                                visible: root.deArtista
                                primary: true
                                icon: Theme.iconArtist
                                text: Theme.t("Ir a su página")
                                onClicked: { const p = root.pedido; root.cierra(); root.Window.window.abreDeHistoria(p, "artist", null) }
                            }
                        }
                    }
                }

                // ---- Las cifras ----
                Row {
                    visible: root.f.escuchas > 0
                    width: parent.width
                    Repeater {
                        model: root.f.escuchas > 0 ? [
                            { n: root.f.escuchas, l: root.f.escuchas === 1 ? Theme.t("escucha") : Theme.t("escuchas") }, { n: root.f.horasTexto, l: Theme.t("en total") },
                            root.deArtista ? { n: root.f.canciones, l: Theme.t("canciones suyas") } : { n: Math.round(root.f.escuchas / Math.max(1, root.f.delArtista) * 100) + " %", l: Theme.t("de lo que oyes suyo") },
                            { n: root.f.puesto + ".º", l: root.deArtista ? Theme.t("de tus artistas") : Theme.t("de tus canciones") } ] : []
                        Column {
                            required property var modelData
                            width: contenido.width / 4
                            spacing: 1
                            Text { width: parent.width; text: modelData.n; color: Theme.text; font.pixelSize: Theme.fontTitle; font.weight: Font.Bold; font.features: ({ "tnum": 1 }); elide: Text.ElideRight }
                            Text { width: parent.width; text: modelData.l; color: Theme.textMuted; font.pixelSize: Theme.fontSmall; elide: Text.ElideRight }
                        }
                    }
                }

                // ---- El último año, día a día ----
                Column {
                    visible: root.f.escuchas > 0
                    width: parent.width
                    spacing: 8
                    SectionLabel { text: Theme.t("El último año, día a día") }
                    Canvas {
                        id: calendario
                        readonly property int columnas: 53
                        readonly property real hueco: 3
                        readonly property real celda: (width - (columnas - 1) * hueco) / columnas
                        width: parent.width
                        height: 7 * celda + 6 * hueco + 18
                        property var dias: root.f.calendario || []
                        property color tono: root.tono
                        onDiasChanged: requestPaint()
                        onTonoChanged: requestPaint()
                        onWidthChanged: requestPaint()
                        onPaint: {
                            const ctx = getContext("2d")
                            ctx.reset()
                            if (!root.f.hoy)
                                return
                            const veces = {}, n = s => new Date(parseInt(s.slice(0, 4)), parseInt(s.slice(5, 7)) - 1, parseInt(s.slice(8, 10)))
                            let maximo = 1
                            for (const d of dias) { veces[d[0]] = d[1]; maximo = Math.max(maximo, d[1]) }
                            const hoy = n(root.f.hoy), semana = (hoy.getDay() + 6) % 7
                            const claro = Qt.hsla(tono.hslHue < 0 ? 0.6 : tono.hslHue, Math.max(Theme.isGrafito ? 0 : 0.4, tono.hslSaturation), Theme.isLight ? 0.42 : 0.64, 1)
                            let mesAntes = -1
                            for (let c = 0; c < columnas; ++c)
                                for (let r = 0; r < 7; ++r) {
                                    const atras = (columnas - 1 - c) * 7 + semana - r
                                    if (atras < 0)
                                        continue
                                    const d = new Date(hoy.getFullYear(), hoy.getMonth(), hoy.getDate() - atras)
                                    const iso = d.getFullYear() + "-" + ("0" + (d.getMonth() + 1)).slice(-2) + "-" + ("0" + d.getDate()).slice(-2), v = veces[iso] || 0
                                    ctx.globalAlpha = v > 0 ? 0.35 + 0.65 * Math.sqrt(v / maximo) : 0.09
                                    ctx.fillStyle = (v > 0 ? claro : Theme.text).toString()
                                    const x = c * (celda + hueco), y = r * (celda + hueco)
                                    ctx.beginPath()
                                    ctx.roundedRect(x, y, celda, celda, 2.5, 2.5)
                                    ctx.fill()
                                    if (r === 0 && d.getMonth() !== mesAntes) {
                                        if (mesAntes >= 0 && c < columnas - 2) {
                                            ctx.globalAlpha = 0.6
                                            ctx.fillStyle = Theme.text.toString()
                                            ctx.font = Theme.fontMini + "px sans-serif"
                                            ctx.fillText(d.toLocaleDateString(Qt.locale(Theme.lang), "MMM"), x, height - 2)
                                        }
                                        mesAntes = d.getMonth()
                                    }
                                }
                        }
                    }
                }

                // ---- A qué horas, y lo que se nota ----
                Item {
                    visible: root.f.escuchas > 0
                    width: parent.width
                    height: Math.max(176, frases.implicitHeight)
                    Reloj24 { id: reloj; width: 176; height: 176; horas: root.f.horas || []; color: Qt.lighter(root.tono, 1.25) }
                    Column {
                        id: frases
                        x: 212
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - x
                        spacing: 9
                        Repeater {
                            model: root.f.frases || []
                            Text { required property string modelData; width: frases.width; text: modelData; color: Theme.text; font.pixelSize: Theme.fontBody; wrapMode: Text.WordWrap }
                        }
                        // Mes a mes desde que se conocen.
                        Row {
                            id: meses
                            readonly property var lista: root.f.meses || []
                            readonly property real maximo: Math.max(1, ...lista.map(m => m.escuchas))
                            visible: lista.length > 1
                            topPadding: 6
                            width: parent.width
                            height: 64
                            spacing: 3
                            Repeater {
                                model: meses.lista
                                Rectangle {
                                    required property var modelData
                                    width: Math.min(26, (meses.width - (meses.lista.length - 1) * 3) / meses.lista.length)
                                    height: Math.max(3, 56 * modelData.escuchas / meses.maximo)
                                    y: 64 - height
                                    radius: Math.min(width, height) / 2 > 3 ? 3 : 1 // fijo: barras muy finas
                                    color: modelData.escuchas > 0 ? Qt.lighter(root.tono, 1.25) : Theme.control
                                }
                            }
                        }
                    }
                }

                // ---- Sus canciones ----
                Column {
                    visible: root.deArtista && (root.f.topCanciones || []).length > 0
                    width: parent.width
                    spacing: 8
                    SectionLabel { text: Theme.t("Lo que más le has escuchado") }
                    Grid {
                        columns: 2
                        columnSpacing: 12
                        rowSpacing: 4
                        Repeater {
                            model: root.deArtista ? root.f.topCanciones || [] : []
                            Item {
                                id: suya
                                required property var modelData
                                width: (contenido.width - 12) / 2
                                height: 54
                                Tocable { id: tocaSuya; pista: suya.modelData; caratula: caraSuya; radio: Theme.radiusM }
                                CaraHistoria { id: caraSuya; x: 8; anchors.verticalCenter: parent.verticalCenter; width: 40; height: 40; pista: suya.modelData }
                                Text { x: 60; anchors.verticalCenter: parent.verticalCenter; width: parent.width - x - 60; text: suya.modelData.title; color: tocaSuya.suena ? Theme.accent : Theme.text; font.pixelSize: Theme.fontBase; font.weight: Font.DemiBold; elide: Text.ElideRight }
                                Text { anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; text: suya.modelData.escuchas; color: Theme.textMuted; font.pixelSize: Theme.fontSmall; font.features: ({ "tnum": 1 }) }
                            }
                        }
                    }
                }
            }
        }
    }
}
