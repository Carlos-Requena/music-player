import QtQuick
import app.musicplayer

// Detalle de un álbum, playlist o artista: carátula, datos, botones de reproducir y
// aleatorio, y la lista de canciones. Un artista ocupa todo el ancho: arriba su cabecera
// «Órbita» (`ArtistHero`) y, al bajar, sus canciones y su discografía.
FocusScope {
    id: root

    property bool open: false
    property bool suppressed: false
    // Conserva el último detalle durante la salida suave para no parpadear en vacío.
    property var lastDetail: null
    readonly property var detail: Catalog.detalle !== null ? Catalog.detalle : lastDetail
    readonly property var tracks: detail ? (detail.tracks || []) : []
    // Al llegar las canciones se resuelven las primeras: así la que elijas suena al momento,
    // también las que YouTube solo da con sesión (que tardan ~2 s en resolverse).
    onTracksChanged: if (open && tracks.length) Player.prefetchTracks(JSON.stringify(tracks.slice(0, 6)), 6)
    property real shown: open ? 1 : 0
    Behavior on shown {
        enabled: !Theme.reducedMotion
        NumberAnimation {
            duration: root.open ? Theme.animNormal : Theme.animExit
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.easeOutCurve
        }
    }
    opacity: shown
    visible: shown > 0.001 && !suppressed
    scale: Theme.reducedMotion ? 1 : 0.985 + 0.015 * root.shown
    transform: Translate { y: Theme.reducedMotion ? 0 : (1 - root.shown) * 16 }
    onOpenChanged: if (open && !suppressed) forceActiveFocus()
    onSuppressedChanged: if (open && !suppressed) forceActiveFocus()
    onShownChanged: if (shown <= 0.001 && Catalog.detalle === null) lastDetail = null
    Connections {
        target: Catalog
        function onDetalleChanged() {
            if (Catalog.detalle !== null)
                root.lastDetail = Catalog.detalle
        }
    }
    readonly property var zonas: detail ? (detail.zonas || []) : []
    readonly property bool artist: detail !== null && detail.kind === "artist"
    // «Relacionado» de una canción: sus canciones parecidas se reproducen como un álbum y debajo
    // van listas, artistas similares y más del artista.
    readonly property bool related: detail !== null && detail.kind === "related"
    // Categoría de Explorar (`Library.openZona`): canciones en la lista o elementos en cuadrícula.
    readonly property bool zona: detail !== null && detail.kind === "zona"
    readonly property real totalSeconds: tracks.reduce((sum, track) => sum + (track.duration || 0), 0)
    property int current: 0
    // Color dominante de la foto o carátula (la sonda de la ventana), con transición suave.
    property color tint: Theme.neutralTint
    Behavior on tint {
        enabled: !Theme.reducedMotion
        ColorAnimation { duration: Theme.animColor; easing.type: Easing.OutCubic }
    }
    // Hueco alrededor de la cuadrícula para el halo de la ficha bajo el ratón (`SongTile`: desenfoque
    // de 28 px) y el aro de la elegida: la lista recorta lo que sale de ella.
    readonly property real glowRoom: 36
    // Margen lateral de la cuadrícula, dentro de la lista: el hueco del halo (en un artista, al
    // menos el margen de la ventana).
    readonly property real inset: Math.max(glowRoom, artist ? Theme.margin : 0)

    // Cuadrícula de fichas pequeñas (`SongTile`): tantas columnas de ~110 px como quepan.
    readonly property real tileTarget: 110
    readonly property real tileGap: 16
    readonly property int columns: Math.max(1, Math.floor((list.width - 2 * inset + tileGap) / (tileTarget + tileGap)))
    readonly property real tileSide: Math.floor((list.width - 2 * inset - (columns - 1) * tileGap) / columns)
    // Filas de `columns` canciones, con el índice de la primera de cada una.
    readonly property var tileRows: {
        const out = []
        for (let i = 0; i < tracks.length; i += columns)
            out.push({ first: i, items: tracks.slice(i, i + columns) })
        return out
    }
    // Álbum o playlist: número de pista en la ficha, en grande sobre su color o en la esquina de
    // la carátula. Cada uno con su opción: un álbum, con el número en grande por defecto (todas sus
    // carátulas son la misma, `fichasAlbum`); una playlist, con carátula (`fichasPlaylist`). Un
    // artista, «Relacionado» o una categoría no llevan número.
    readonly property bool numbered: detail !== null && !artist && !related && !zona
    readonly property bool numberOnly: {
        if (!numbered)
            return false
        if (detail.kind === "album")
            return AppSettings.opcion("fichasAlbum", AppSettings.revision) !== "caratula"
        return AppSettings.opcion("fichasPlaylist", AppSettings.revision) === "numero"
    }

    signal closed()
    signal inspect()
    signal opened(var item)

    function play(index, shuffle) {
        if (tracks.length)
            Player.playTracks(JSON.stringify(tracks), index, shuffle)
    }

    // Baja la lista `y` píxeles desde arriba (depuración: `--detail-at`).
    function scrollTo(y) {
        list.contentY = list.originY + Math.min(y, Math.max(0, list.contentHeight - list.height))
    }

    function step(delta) {
        if (tracks.length)
            current = Math.max(0, Math.min(tracks.length - 1, current + delta))
    }

    onDetailChanged: {
        current = 0
        list.positionViewAtBeginning()
    }

    Keys.onEscapePressed: root.closed()
    Keys.onUpPressed: step(-columns)
    Keys.onDownPressed: step(columns)
    Keys.onLeftPressed: step(-1)
    Keys.onRightPressed: step(1)
    Keys.onReturnPressed: play(current, false)
    Keys.onEnterPressed: play(current, false)
    Keys.onPressed: event => {
        if (event.key === Qt.Key_S) {
            play(0, true)
            event.accepted = true
        } else if (event.key === Qt.Key_I && !root.artist && !root.related && !root.zona) {
            root.inspect()
            event.accepted = true
        }
    }

    // El velo que lo separa del escenario está en `Main.qml`: cubre toda la ventana.

    // Absorbe clics para que no lleguen a la vista de debajo.
    TapHandler { acceptedButtons: Qt.AllButtons; gesturePolicy: TapHandler.ReleaseWithinBounds }

    readonly property real coverSide: Math.min(360, height * 0.5, width * 0.32)

    // Separada de la navegación de arriba para que no parezca pegada a ella. Va encima de la
    // lista, que en un artista empieza arriba del todo.
    IconButton {
        z: 2
        x: Theme.margin
        y: 20
        icon: Theme.iconBack
        label: "Volver"
        solid: true
        onClicked: root.closed()
    }

    Column {
        id: info
        visible: !root.artist
        x: Theme.margin
        y: 84
        width: root.coverSide
        spacing: 14

        Cover {
            width: root.coverSide
            height: root.coverSide
            thumb: root.detail ? root.detail.thumb : ""
            pixels: 544
            radius: Theme.coverRadius(width)
        }

        Text {
            width: parent.width
            text: root.detail ? root.detail.title : ""
            color: Theme.text
            font.pixelSize: Theme.fontTitle
            font.weight: Font.Bold
            wrapMode: Text.WordWrap
            maximumLineCount: 3
            elide: Text.ElideRight
        }

        Text {
            width: parent.width
            text: {
                const parts = []
                if (root.detail && root.detail.subtitle)
                    parts.push(root.detail.subtitle)
                if (root.tracks.length)
                    parts.push(root.tracks.length + (root.tracks.length === 1 ? " canción" : " canciones")
                               + (root.totalSeconds > 0 ? " · " + Math.round(root.totalSeconds / 60) + " min" : ""))
                return parts.join(" · ")
            }
            color: Theme.textMuted
            font.pixelSize: Theme.fontSmall
            wrapMode: Text.WordWrap
        }

        Row {
            spacing: 10

            PillButton {
                text: "Reproducir"
                icon: Theme.iconPlay
                primary: true
                enabled: root.tracks.length > 0
                onClicked: root.play(0, false)
            }

            PillButton {
                text: "Aleatorio"
                icon: Theme.iconShuffle
                enabled: root.tracks.length > 0
                onClicked: root.play(0, true)
            }

            IconButton {
                visible: !root.artist && !root.related && !root.zona
                icon: Theme.iconInspect
                label: "Inspeccionar"
                solid: true
                onClicked: root.inspect()
            }
        }
    }

    // Categoría de Explorar sin canciones (álbumes, listas): el mismo Muro que Inicio, con el
    // nombre de la elegida abajo; abrir una la lleva a su detalle.
    readonly property bool wall: root.zona && root.tracks.length === 0 && root.zonas.length > 0

    Loader {
        id: wallLoader
        // Medio margen de más a cada lado: la elegida crece y su aro no se corta.
        x: info.x + info.width + Theme.margin / 2
        y: 84
        width: root.width - x - Theme.margin / 2
        height: root.height - y
        active: root.wall
        focus: active
        sourceComponent: MuroView {
            focus: true
            margin: Theme.margin / 2
            // Sin el nombre de la zona: ya está a la izquierda.
            zonas: root.zonas.map(zona => Object.assign({}, zona, { titulo: "" }))
            onActivated: item => root.opened(item)
        }
    }

    ListView {
        id: list
        visible: !root.wall
        // Junto a la carátula, la lista empieza antes y llega al borde: su margen interior
        // (`inset`, `glowRoom` arriba) deja las fichas donde iban y el halo no se corta.
        x: root.artist ? 0 : info.x + info.width + Theme.margin - root.glowRoom
        width: root.artist ? root.width : root.width - x
        y: root.artist ? 0 : 84 - root.glowRoom
        bottomMargin: root.glowRoom
        height: root.height - y
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        // Una fila de fichas por elemento: solo existen las filas a la vista y unas pocas más.
        model: root.tileRows
        currentIndex: Math.floor(root.current / root.columns)
        spacing: 18
        cacheBuffer: Math.max(0, Math.round(root.tileSide * 3))

        WheelScroll { view: list }

        header: Column {
            width: list.width

            // Solo existe con un artista: así un álbum no paga su anillo ni sus tarjetas.
            Loader {
                width: list.width
                height: active ? Math.max(560, list.height - 40) : 0
                active: root.artist
                sourceComponent: ArtistHero {
                    detail: root.detail
                    tracks: root.tracks
                    tint: root.tint
                    scrollY: Math.max(0, list.contentY - list.originY)
                    onPlay: (index, shuffle) => root.play(index, shuffle)
                }
            }

            SectionLabel {
                x: root.inset + 8
                visible: (root.artist || root.related) && root.tracks.length > 0
                height: visible ? 44 : 0
                text: root.related ? "También te puede interesar" : "Canciones"
            }

            Text {
                x: root.inset + 8
                visible: Library.detalleLoading && root.tracks.length === 0
                height: visible ? 48 : 0
                text: "Cargando canciones…"
                color: Theme.textMuted
                font.pixelSize: Theme.fontBase
            }
        }

        // La lista pone cada delegado en x = 0: el margen va dentro, en la `Row` (TRAMPAS).
        delegate: Item {
            id: tileRow
            required property var modelData
            required property int index

            width: list.width
            height: tiles.y + tiles.height

            Row {
                id: tiles
                x: root.inset
                // Hueco arriba en la primera fila de un álbum (sin cabecera encima): el halo y el aro.
                y: tileRow.index === 0 && !root.artist ? root.glowRoom : 0
                spacing: root.tileGap

                Repeater {
                    model: tileRow.modelData.items

                    SongTile {
                        id: tile
                        required property var modelData
                        required property int index
                        readonly property int track: tileRow.modelData.first + index

                        side: root.tileSide
                        title: modelData.title
                        artist: modelData.artist
                        thumb: modelData.thumb || ""
                        number: root.numbered ? track + 1 : 0
                        numberOnly: root.numberOnly
                        tint: root.tint
                        playing: Player.queue !== "" && Player.title === modelData.title && Player.artist === modelData.artist
                        chosen: track === root.current
                        pressed: tileTap.pressed

                        Accessible.onPressAction: root.play(track, false)

                        // Clic derecho: menú con «Añadir a la lista temporal».
                        TapHandler {
                            acceptedButtons: Qt.RightButton
                            onTapped: eventPoint => tile.Window.window.openMenu(tile.modelData, eventPoint.scenePosition)
                        }

                        // Un clic elige o hace sonar según la opción `clic`; el doble, siempre suena.
                        TapHandler {
                            id: tileTap
                            gesturePolicy: TapHandler.ReleaseWithinBounds
                            onTapped: {
                                root.current = tile.track
                                root.forceActiveFocus()
                                if (Theme.singleClick && tapCount === 1)
                                    root.play(tile.track, false)
                            }
                            onDoubleTapped: if (!Theme.singleClick) root.play(tile.track, false)
                        }
                    }
                }
            }
        }

        // Discografía de un artista: filas de carátulas bajo sus canciones. Una categoría de
        // Explorar sin canciones llena el ancho con una cuadrícula (su nombre ya está a la izquierda).
        footer: Column {
            x: root.inset
            width: list.width - 2 * root.inset
            topPadding: root.zonas.length && !root.zona ? 28 : 0
            bottomPadding: root.artist ? 40 : 0
            spacing: 22

            // S9 · Colofón: al final de las canciones de un álbum o una playlist, un pie con un
            // hilo prismático, el recuento y la llama del decorado (zona «detalle») a la derecha.
            // No sale si la columna libre (S10) ya enseña la figura.
            Item {
                readonly property bool active: !root.artist && !root.zona && !root.related && root.tracks.length > 0
                                               && !freeColumn.roomy
                width: parent.width
                height: active ? 160 : 0
                visible: active

                Rectangle {
                    x: 8
                    y: 40
                    width: Math.min(parent.width * 0.5, 320)
                    height: 1
                    color: Theme.glassBorder
                    gradient: Theme.prismOn ? Theme.prismGradient : null
                }

                Text {
                    x: 8
                    y: 56
                    width: parent.width * 0.6
                    text: (root.detail && root.detail.kind === "album" ? "Fin del álbum" : "Fin de la lista")
                          + " · " + root.tracks.length + (root.tracks.length === 1 ? " canción" : " canciones")
                          + (root.totalSeconds > 0 ? " · " + Math.round(root.totalSeconds / 60) + " min" : "")
                    color: Theme.textFaint
                    font.pixelSize: Theme.fontSmall
                    elide: Text.ElideRight
                }

                Decorado {
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    y: 8
                    width: parent.width * 0.35
                    height: parent.height - 16
                    zona: "detalle"
                    recorte: "llama"
                    maxHeight: 140
                    base: 0.55
                    edge: 0.1
                    wanted: parent.active && root.visible && list.contentY + list.height > list.contentHeight - 200
                }
            }

            Repeater {
                model: root.zonas

                Column {
                    id: zone
                    required property var modelData
                    width: parent.width
                    spacing: 10

                    SectionLabel {
                        x: 8
                        visible: !root.zona
                        text: zone.modelData.titulo
                    }

                    Flickable {
                        visible: !root.zona
                        width: parent.width
                        height: visible ? 190 : 0
                        contentWidth: strip.width
                        clip: true
                        flickableDirection: Flickable.HorizontalFlick
                        boundsBehavior: Flickable.StopAtBounds

                        Row {
                            id: strip
                            spacing: 16

                            Repeater {
                                model: root.zona ? [] : zone.modelData.items
                                ZoneCard { side: 150 }
                            }
                        }
                    }

                    // Cuadrícula de una categoría: tantas columnas de ~170 px como quepan.
                    Flow {
                        id: wall
                        visible: root.zona
                        width: parent.width
                        spacing: 18
                        readonly property int columns: Math.max(1, Math.floor((width + spacing) / (170 + spacing)))
                        readonly property real side: Math.floor((width - (columns - 1) * spacing) / columns)

                        Repeater {
                            model: root.zona ? zone.modelData.items : []
                            ZoneCard { side: wall.side }
                        }
                    }
                }
            }
        }
    }

    // S10 · Columna libre: un sencillo o EP (6 canciones o menos) deja medio escenario vacío bajo
    // las fichas. Si el hueco pasa del 40 % del alto, la figura (zona «detalle») abajo a la
    // derecha, en lugar del colofón.
    Decorado {
        id: freeColumn
        readonly property real topY: list.y + list.contentHeight + 12
        readonly property bool roomy: !root.artist && !root.zona && !root.related && root.tracks.length > 0
                                      && root.tracks.length <= 6 && root.height - topY > root.height * 0.4
        x: list.x + list.width * 0.45
        width: list.width * 0.55 - Theme.margin
        y: topY
        height: Math.max(0, root.height - topY - 16)
        zona: "detalle"
        minHeight: 160
        base: 0.4
        edge: 0.12
        wanted: roomy && root.visible && !root.wall
    }

    // S17 · Marca de categoría: al abrir una categoría de Explorar, la llama del decorado arriba a
    // la derecha, sobre el contenido (nunca encima: termina antes de él).
    Decorado {
        anchors.right: parent.right
        anchors.rightMargin: Theme.margin
        y: 14
        width: 120
        height: 64
        zona: "detalle"
        recorte: "llama"
        valign: Qt.AlignVCenter
        base: 0.8
        edge: 0.08
        wanted: root.zona && root.visible
    }

    // Tarjeta de una zona: carátula y título; clic para abrirla, clic derecho para su menú.
    component ZoneCard: Column {
        id: card
        required property var modelData
        property real side: 150
        width: side
        spacing: 6

        Accessible.role: Accessible.Button
        Accessible.name: modelData.title

        // Los artistas, siempre en círculo.
        Item {
            width: card.side
            height: card.side

            Cover {
                anchors.fill: parent
                thumb: card.modelData.thumb
                radius: card.modelData.kind === "artist" ? width / 2 : Theme.coverRadius(width)
            }

            Rectangle {
                anchors.fill: parent
                radius: card.modelData.kind === "artist" ? width / 2 : Theme.coverRadius(width)
                color: "transparent"
                border.width: 1.5
                border.color: zoneHover.hovered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.45) : "transparent"

                Behavior on border.color { ColorAnimation { duration: Theme.animFast } }
            }
        }

        Text {
            width: parent.width
            horizontalAlignment: card.modelData.kind === "artist" ? Text.AlignHCenter : Text.AlignLeft
            text: card.modelData.title
            color: Theme.text
            font.pixelSize: Theme.fontSmall
            elide: Text.ElideRight
        }

        HoverHandler {
            id: zoneHover
            cursorShape: Qt.PointingHandCursor
        }

        // Clic derecho: menú con «Añadir a la lista temporal».
        TapHandler {
            acceptedButtons: Qt.RightButton
            onTapped: eventPoint => card.Window.window.openMenu(card.modelData, eventPoint.scenePosition)
        }

        TapHandler {
            id: zoneTap
            onTapped: root.opened(card.modelData)
        }

        scale: !Theme.reducedMotion && zoneTap.pressed ? Theme.pressScale : 1
        transform: Translate {
            y: !Theme.reducedMotion && zoneHover.hovered && !zoneTap.pressed ? -3 : 0
            Behavior on y {
                enabled: !Theme.reducedMotion
                NumberAnimation {
                    duration: Theme.animFast
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.easeOutCurve
                }
            }
        }
        Behavior on scale {
            enabled: !Theme.reducedMotion
            NumberAnimation {
                duration: Theme.animPress
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.easeOutCurve
            }
        }
    }
}
