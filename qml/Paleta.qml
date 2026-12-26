import QtQuick
import QtQuick.Effects
import app.musicplayer

// Buscador en paleta (ADR-33): se abre sobre lo que estabas viendo, encuentra al instante lo que ya
// está cargado (Inicio, tus listas, álbumes y «Me gusta») y, al parar de escribir, añade lo de
// YouTube Music. ↑ ↓ eligen, Intro abre o hace sonar y Esc vuelve. La última fila lleva a la
// pantalla de resultados de siempre.
FocusScope {
    id: root

    property string textoInicial: ""

    signal chosen(var item)
    signal submitted(string query)
    // Un enlace de YouTube Music pegado: se abre lo que sea.
    signal linkRequested(string enlace)
    signal dismissed()

    readonly property string query: campo.text.trim()
    readonly property bool enlace: Library.esEnlace(query)
    // Lo último que se pidió a la red.
    property string pedida: ""
    property int elegida: 0
    property real shown: 0
    Behavior on shown { NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }

    Component.onCompleted: {
        shown = 1
        campo.text = textoInicial
        campo.forceActiveFocus()
    }

    function plano(texto) {
        return (texto || "").toLowerCase().normalize("NFD").replace(/[̀-ͯ]/g, "")
    }

    // Lo tuyo, sin repetir, con su texto ya preparado para comparar.
    readonly property var biblioteca: {
        const vistos = {}, out = []
        for (const zona of [].concat(Catalog.playlists, Catalog.albumes.filter(z => z.titulo === "Tus álbumes"), Catalog.zonasMegusta, Catalog.zonasDescargas))
            for (const item of zona.items) {
                const id = item.videoId || item.playlistId || item.browseId
                if (!id || vistos[id])
                    continue
                vistos[id] = true
                out.push({ item: item, titulo: plano(item.title), resto: plano(item.subtitle) })
            }
        return out
    }
    readonly property var locales: {
        const q = plano(query)
        if (q === "")
            return biblioteca.slice(0, 6).map(b => b.item)
        const halla = []
        for (const b of biblioteca) {
            const at = b.titulo.indexOf(q)
            const nota = b.titulo === q ? -1 : at === 0 ? 0 : at > 0 && b.titulo[at - 1] === " " ? 1 : at > 0 ? 2 : b.resto.indexOf(q) >= 0 ? 3 : 9
            if (nota < 9)
                halla.push({ nota: nota, item: b.item })
        }
        halla.sort((a, b) => a.nota - b.nota)
        return halla.slice(0, 5).map(h => h.item)
    }
    readonly property bool enRed: query.length >= 2 && pedida === query && !Library.searching
    readonly property var remotos: {
        if (!enRed)
            return []
        const ya = {}
        for (const item of locales)
            ya[item.videoId || item.playlistId || item.browseId] = true
        // De todo un poco: cuatro canciones y dos de cada otra clase.
        const out = [], cuenta = {}
        const todo = Catalog.allItems(Catalog.busqueda).filter(item => !ya[item.videoId || item.playlistId || item.browseId])
        for (const clase of ["song", "artist", "album", "playlist"])
            for (const item of todo)
                if (item.kind === clase && (cuenta[clase] || 0) < (clase === "song" ? 4 : 2)) {
                    cuenta[clase] = (cuenta[clase] || 0) + 1
                    out.push(item)
                }
        // Delante, lo que se llama justo así; y las que caben, para que «Ver todos» no quede cortado.
        const q = plano(query), exacta = i => plano(i.title) === q ? 0 : 1
        return out.map((item, i) => ({ item: item, i: i })).sort((a, b) => exacta(a.item) - exacta(b.item) || a.i - b.i)
                  .map(x => x.item).slice(0, Math.max(2, Math.floor((alto - 124) / Theme.rowHeight) - locales.length))
    }
    // Lo más que puede medir la lista.
    readonly property real alto: height - 84 - 64 - 130
    readonly property var filas: {
        if (enlace)
            return [{ enlace: true }]
        const out = []
        if (locales.length)
            out.push({ rotulo: query === "" ? Theme.t("Para empezar") : Theme.t("En tu biblioteca") })
        for (const item of locales)
            out.push({ item: item })
        if (remotos.length)
            out.push({ rotulo: Theme.t("En YouTube Music") })
        for (const item of remotos)
            out.push({ item: item })
        if (query !== "")
            out.push({ todo: true })
        return out
    }
    onQueryChanged: {
        elegida = primera()
        espera.restart()
    }
    onFilasChanged: {
        if (elegida >= filas.length || !filas[elegida] || filas[elegida].rotulo)
            elegida = primera()
        Qt.callLater(marca)
    }
    onElegidaChanged: Qt.callLater(marca)
    function marca() {
        const vista = lista.itemAtIndex(elegida)
        if (vista)
            resalte.entra(vista)
    }

    function primera() {
        return Math.max(0, filas.findIndex(f => !f.rotulo))
    }
    function mueve(delta) {
        let i = elegida + delta
        while (i >= 0 && i < filas.length && filas[i].rotulo)
            i += delta
        if (i >= 0 && i < filas.length) {
            elegida = i
            lista.positionViewAtIndex(i, ListView.Contain)
        }
    }
    function abre(i) {
        const fila = filas[i]
        if (!fila || fila.rotulo)
            return
        if (fila.enlace) {
            linkRequested(query)
            return
        }
        if (fila.todo) {
            submitted(query)
            return
        }
        const vista = lista.itemAtIndex(i)
        if (vista)
            root.Window.window.despega(vista.caratula)
        chosen(fila.item)
    }

    // Una petición al parar de escribir, no una por letra.
    Timer {
        id: espera
        interval: 550
        onTriggered: if (!root.enlace && root.query.length >= 2 && root.pedida !== root.query) {
            root.pedida = root.query
            Library.search(root.query)
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.scrim
        opacity: root.shown
        TapHandler {
            acceptedButtons: Qt.AllButtons
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: root.dismissed()
        }
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            hoverEnabled: true
            onWheel: wheel => wheel.accepted = true
        }
    }

    RectangularShadow {
        anchors.fill: panel
        offset.y: 24
        radius: panel.radius
        blur: 80
        color: Theme.shadow
        opacity: root.shown
    }

    Rectangle {
        id: panel
        anchors.horizontalCenter: parent.horizontalCenter
        y: 84 - 18 * (1 - root.shown)
        width: Math.min(680, root.width - 64)
        height: 64 + (lista.count > 0 ? 1 + lista.height + 8 : 0)
        radius: Theme.radiusL
        opacity: root.shown
        scale: 0.97 + 0.03 * root.shown
        color: Qt.tint(Theme.ground, Theme.glass)
        border.width: 1
        border.color: Theme.glassBorder
        clip: true
        Behavior on height { enabled: !Theme.reducedMotion && root.shown > 0.9; NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }

        TapHandler { acceptedButtons: Qt.AllButtons; gesturePolicy: TapHandler.ReleaseWithinBounds }

        Icon {
            x: 22
            y: 22
            path: Theme.iconSearch
            size: 20
            color: Theme.textMuted
        }
        TextInput {
            id: campo
            x: 56
            width: parent.width - 56 - 60
            height: 64
            verticalAlignment: Text.AlignVCenter
            color: Theme.text
            font.pixelSize: Theme.fontHeading
            clip: true
            selectByMouse: true
            selectionColor: Theme.controlActive
            Accessible.name: Theme.t("Buscar")
            Keys.onEscapePressed: root.dismissed()
            Keys.onUpPressed: root.mueve(-1)
            Keys.onDownPressed: root.mueve(1)
            onAccepted: root.abre(root.elegida)
            Text {
                anchors.fill: parent
                visible: campo.text === ""
                text: Theme.t("Canciones, álbumes, artistas, listas o un enlace")
                color: Theme.textFaint
                font: campo.font
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
            }
        }
        IconButton {
            anchors.right: parent.right
            anchors.rightMargin: 10
            y: 10
            icon: Theme.iconClose
            iconSize: 18
            label: Theme.t("Cerrar")
            onClicked: root.dismissed()
        }
        Rectangle {
            y: 64
            width: parent.width
            height: 1
            color: Theme.glassBorder
            gradient: Theme.prismOn ? Theme.prismGradient : null
            opacity: Library.searching ? 1 : 0.5
        }

        ListView {
            id: lista
            x: 8
            y: 65
            width: parent.width - 16
            height: Math.min(contentHeight, root.alto)
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.filas
            WheelScroll { view: lista }

            Resalte {
                id: resalte
                parent: lista.contentItem
            }

            delegate: Item {
                id: fila
                required property var modelData
                required property int index
                readonly property alias caratula: mini
                readonly property bool elegible: !modelData.rotulo
                readonly property bool elegida: index === root.elegida
                width: lista.width
                height: modelData.rotulo ? 36 : modelData.todo || modelData.enlace ? 52 : Theme.rowHeight

                SectionLabel {
                    visible: !fila.elegible
                    x: 12
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 6
                    text: fila.modelData.rotulo || ""
                }
                Cover {
                    id: mini
                    readonly property int pixeles: 120
                    visible: fila.modelData.item !== undefined
                    x: 10
                    anchors.verticalCenter: parent.verticalCenter
                    width: Theme.rowCover
                    height: Theme.rowCover
                    pixels: pixeles
                    load: visible
                    thumb: fila.modelData.item ? fila.modelData.item.thumb : ""
                    radius: fila.modelData.item && fila.modelData.item.kind === "artist" ? width / 2 : Theme.radiusS
                }
                Icon {
                    visible: fila.modelData.todo === true || fila.modelData.enlace === true
                    x: 21
                    anchors.verticalCenter: parent.verticalCenter
                    path: fila.modelData.enlace ? Theme.iconLink : Theme.iconSearch
                    size: 18
                    color: Theme.textMuted
                }
                Column {
                    visible: fila.elegible
                    x: 62
                    width: parent.width - x - 16
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1
                    Text {
                        width: parent.width
                        text: fila.modelData.enlace ? Theme.t("Abrir este enlace de YouTube Music")
                            : fila.modelData.todo ? Theme.tf("Ver todos los resultados de «{0}»", root.query)
                            : fila.modelData.item ? fila.modelData.item.title : ""
                        color: Theme.text
                        font.pixelSize: Theme.fontBase
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    Text {
                        width: parent.width
                        visible: text !== ""
                        text: fila.modelData.item ? fila.modelData.item.subtitle || "" : ""
                        color: Theme.textMuted
                        font.pixelSize: Theme.fontSmall
                        elide: Text.ElideRight
                    }
                }
                Accessible.role: Accessible.Button
                Accessible.name: modelData.item ? modelData.item.title : modelData.rotulo || Theme.t("Buscar")
                HoverHandler {
                    enabled: fila.elegible
                    cursorShape: Qt.PointingHandCursor
                    onHoveredChanged: if (hovered) root.elegida = fila.index
                }
                TapHandler {
                    enabled: fila.elegible
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: root.abre(fila.index)
                }
                TapHandler {
                    enabled: fila.modelData.item !== undefined
                    acceptedButtons: Qt.RightButton
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: punto => fila.Window.window.openMenu(fila.modelData.item, punto.scenePosition)
                }
            }
        }
    }
}
