import QtQuick
import app.musicplayer

// Detalle de un álbum, playlist o artista: carátula, datos, botones de reproducir y
// aleatorio, y la lista de canciones. Un artista ocupa todo el ancho: arriba su cabecera
// «Órbita» (`ArtistHero`) y, al bajar, sus canciones y su discografía.
FocusScope {
    id: root

    property bool open: false
    property bool suppressed: false
    // Alto que tapa la cápsula por abajo (la lista llega al borde y pasa por debajo).
    property real bottomInset: 0
    // Conserva el último detalle durante la salida suave para no parpadear en vacío.
    property var lastDetail: null
    readonly property var detail: Catalog.detalle !== null ? Catalog.detalle : lastDetail
    // Todas las canciones y las que se ven: en una playlist, las que deja la franja, en su orden. Es lo
    // que suena al pulsar «Reproducir».
    readonly property var todas: detail ? (detail.tracks || []) : []
    readonly property var tracks: conFranja ? Catalog.arregla(todas, franja.texto, franja.orden, franja.conEtiqueta, Mias.etiquetas) : todas
    readonly property bool conFranja: detail !== null && !fullWidth && todas.length > 1 && !wall
    readonly property bool filtrando: franja.editing
    // Al llegar las canciones se resuelven las primeras: así la que elijas suena al momento,
    // también las que YouTube solo da con sesión (que tardan ~2 s en resolverse).
    onTodasChanged: if (open && tracks.length) Player.prefetchTracks(JSON.stringify(tracks.slice(0, 6)), 6)
    // Al filtrar u ordenar, la elegida y la señalada ya no son las mismas.
    onTracksChanged: {
        current = sigue >= 0 && sigue < tracks.length ? sigue : 0
        sigue = -1
        senalada = -1
    }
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
    readonly property bool album: detail !== null && detail.kind === "album"
    // Disposición del detalle de álbum (opción `detalleAlbum`): «clasica» (por defecto) o «focal»
    // («Escenario focal», con anillo polar y satélites como «Órbita»).
    readonly property bool focalAlbum: album && AppSettings.opcion("detalleAlbum", AppSettings.revision) === "focal"
    readonly property bool fullWidth: artist || focalAlbum
    // «Relacionado» de una canción: sus canciones parecidas se reproducen como un álbum y debajo
    // van listas, artistas similares y más del artista.
    readonly property bool related: detail !== null && detail.kind === "related"
    // Categoría de Explorar (`Library.openZona`): canciones en la lista o elementos en cuadrícula.
    readonly property bool zona: detail !== null && detail.kind === "zona"
    readonly property real totalSeconds: todas.reduce((sum, track) => sum + (track.duration || 0), 0)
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
    // Hueco sobre la primera fila. Con la franja de filtrar encima, la lista empieza justo debajo de
    // ella (nada pasa por detrás) y basta con lo que crece una fila o el aro de una ficha.
    readonly property real huecoArriba: !conFranja ? glowRoom : listTracks || pillTracks ? 10 : tileReach + 8
    // Margen lateral de la cuadrícula, dentro de la lista: el hueco del halo (en vistas a todo el
    // ancho, al menos el margen de la ventana).
    readonly property real inset: Math.max(glowRoom, fullWidth ? Theme.margin : 0)

    // Cuadrícula de fichas pequeñas (`SongTile`): tantas columnas de ~110 px como quepan.
    readonly property real tileTarget: artist ? 142 : 110
    // Lo que sobresale la ficha elegida (escala, aro blanco y prisma) en la más grande posible, y
    // lo que crece la de al lado bajo el ratón: el hueco entre fichas y entre filas no deja que se
    // toquen nunca.
    readonly property real tileReach: Theme.selectReach(tileTarget * 1.25, Theme.chosenTileScale)
    readonly property real tileGap: Math.max(16, tileReach + Theme.litReach(tileTarget * 1.25) + 4)
    readonly property int columns: Math.max(1, Math.floor((list.width - 2 * inset + tileGap) / (tileTarget + tileGap)))
    readonly property real tileSide: Math.floor((list.width - 2 * inset - (columns - 1) * tileGap) / columns)
    // Disposición «Lista» (opción `cancionesDetalle`, por defecto; ADR-33): filas en dos columnas, con
    // su carátula en una playlist y el número en un álbum. «Fichas» deja las de siempre
    // (`fichasAlbum`, `fichasPlaylist`).
    readonly property bool listTracks: !fullWidth && AppSettings.opcion("cancionesDetalle", AppSettings.revision) !== "fichas"
    readonly property real rowGap: 14
    readonly property int rowColumns: list.width - 2 * inset >= 640 ? 2 : 1
    readonly property real rowWidth: Math.floor((list.width - 2 * inset - (rowColumns - 1) * rowGap) / rowColumns)
    // Fila bajo el ratón (-1: ninguna).
    property int senalada: -1
    onSenaladaChanged: {
        portadaTimer.restart()
        apunta(senalada)
    }
    onCurrentChanged: apunta(current)
    // La señalada o la elegida con el teclado se va resolviendo si te quedas en ella: al pulsarla ya
    // está lista.
    function apunta(k) {
        if (open && activeFocus && k >= 0 && k < tracks.length)
            root.Window.window.hint(tracks[k])
    }
    // Con doble clic, el primero ya la pide.
    function elige(k) {
        current = k
        forceActiveFocus()
        if (k >= 0 && k < tracks.length)
            Player.prefetchItem(JSON.stringify(tracks[k]))
    }
    // En «Escenario focal» o estilo «Píldoras», rejilla compacta de píldoras de pista.
    readonly property real focalGap: 10
    readonly property int focalColumns: fullWidth
        ? Math.max(2, Math.min(4, Math.floor((list.width - 2 * inset + focalGap) / (260 + focalGap))))
        : Math.max(1, Math.min(3, Math.floor((list.width - 2 * inset + focalGap) / (250 + focalGap))))
    readonly property real focalPillWidth: Math.floor((list.width - 2 * inset - (focalColumns - 1) * focalGap) / focalColumns)
    readonly property int activeColumns: listTracks ? rowColumns : pillTracks ? focalColumns : columns
    // Filas de `activeColumns` canciones, con el índice de la primera de cada una.
    readonly property var tileRows: {
        const out = []
        for (let i = 0; i < tracks.length; i += activeColumns)
            out.push({ first: i, items: tracks.slice(i, i + activeColumns) })
        return out
    }
    // Álbum o playlist: número de pista en la ficha, en grande sobre su color, en la esquina de la
    // carátula o en píldoras compactas (estilo visual del modo focal sin el carrusel móvil). Un
    // álbum usa «Número» por defecto (`fichasAlbum`); una playlist usa «Automático»
    // (`fichasPlaylist`). Un artista, «Relacionado» o una categoría no llevan número.
    readonly property bool numbered: detail !== null && !artist && !related && !zona
    // Lista que se hace sola: se cambia en la frase, y no hay caja que inspeccionar.
    readonly property bool regla: detail !== null && detail.kind === "regla"
    readonly property string fichasMode: {
        if (!numbered)
            return "caratula"
        if (detail.kind === "album") {
            const opt = AppSettings.opcion("fichasAlbum", AppSettings.revision)
            return opt === "caratula" || opt === "pildoras" ? opt : "numero"
        }
        const opt = AppSettings.opcion("fichasPlaylist", AppSettings.revision)
        return opt === "caratula" || opt === "numero" || opt === "pildoras" ? opt : "auto"
    }
    readonly property bool pillTracks: !listTracks && (focalAlbum || fichasMode === "pildoras")
    readonly property bool numberOnly: fichasMode === "numero"
    readonly property bool autoTiles: !listTracks && fichasMode === "auto"

    function coverKey(thumb) {
        if (!thumb)
            return ""
        return thumb.replace(/=[ws]\d+.*$/, "")
    }

    // Por cada pista: si va como ficha numérica y la clave de su carátula (para teñir bloques
    // repetidos con su propio color en modo automático).
    readonly property var trackMeta: {
        const out = []
        const auto = autoTiles
        const forced = numberOnly
        let prevKey = ""
        for (let i = 0; i < tracks.length; ++i) {
            const key = coverKey(tracks[i].thumb)
            const repeated = auto && key !== "" && key === prevKey
            out.push({ numberOnly: forced || repeated, key: key, repeated: repeated })
            prevKey = key
        }
        return out
    }

    // Carátulas únicas que tienen fichas numéricas en modo automático: una sola sonda (`runTintProber`)
    // extrae su color una a una con miniaturas de 60 px y las suelta al instante.
    readonly property var runThumbs: {
        if (!autoTiles)
            return []
        const seen = {}
        const out = []
        for (let i = 0; i < tracks.length; ++i) {
            const m = trackMeta[i]
            if (m && m.repeated && m.key !== "" && !seen[m.key]) {
                seen[m.key] = true
                out.push({ key: m.key, thumb: tracks[i].thumb || "" })
            }
        }
        return out
    }

    property var runTintCache: ({})
    property int runTintRevision: 0

    function runTintOf(key, revision) {
        const t = key !== "" ? runTintCache[key] : undefined
        if (!t)
            return root.tint
        if (!Theme.isGrafito)
            return t
        return Qt.hsla(t.hslHue < 0 ? 0.6 : t.hslHue, Math.min(0.18, t.hslSaturation * 0.35),
                       Math.max(0.32, Math.min(0.56, t.hslLightness)), 1)
    }

    onRunThumbsChanged: {
        if (visible && open && runThumbs.length > 0)
            runTintProber.next()
        else
            runTintProber.stop()
    }
    onVisibleChanged: {
        if (visible && open && runThumbs.length > 0)
            runTintProber.next()
        else
            runTintProber.stop()
    }

    signal closed()
    signal inspect()
    signal opened(var item)
    // «Editar» de una playlist propia.
    signal editRequested()

    function play(index, shuffle) {
        if (tracks.length)
            Player.playTracks(JSON.stringify(tracks), index, shuffle)
    }

    // ---- Descargas ----
    readonly property int enEquipo: todas.filter(t => Catalog.descargadas[t.videoId] === true).length
    readonly property int enCola: todas.filter(t => Catalog.pendientes[t.videoId] === true).length
    readonly property bool bajando: enCola > 0
    readonly property bool descargadoTodo: todas.length > 0 && enEquipo === todas.length
    function descarga() {
        // Las de un álbum no traen carátula ni álbum propios.
        const pistas = todas.map(t => Object.assign({}, t, { thumb: t.thumb || detail.thumb, album: t.album || (album ? detail.title : "") }))
        Descargas.descargarPistas(JSON.stringify(pistas))
    }

    // Baja la lista `y` píxeles desde arriba (depuración: `--detail-at`).
    function scrollTo(y) {
        list.contentY = list.originY + Math.min(y, Math.max(0, list.contentHeight - list.height))
    }

    function step(delta) {
        if (tracks.length)
            current = Math.max(0, Math.min(tracks.length - 1, current + delta))
    }

    property string idAnterior: ""
    onDetailChanged: {
        if (detail === null || detail.playlistId !== idAnterior)
            elegidas.limpia()
        senalada = -1
        runTintProber.stop()
        runTintCache = ({})
        runTintRevision++
        // Al quitar una canción o editarla es la misma lista: se queda donde estabas.
        const id = detail ? detail.playlistId || "" : "", y = list.contentY
        if (id !== "" && id === idAnterior)
            Qt.callLater(() => { list.contentY = Math.max(list.originY, Math.min(y, list.originY + list.contentHeight - list.height)) })
        else
            list.positionViewAtBeginning()
        idAnterior = id
        if (visible && open && runThumbs.length > 0)
            runTintProber.next()
    }

    // Sonda secuencial de 8×8 px para el color de cada volumen repetido en playlists (`fichasPlaylist`
    // = «auto»). Muestrea solo las carátulas únicas que se repiten y descarga cada miniatura al momento.
    Canvas {
        id: runTintProber
        x: -width
        width: 8
        height: 8

        property string key: ""
        property string url: ""
        property bool busy: false

        function stop() {
            probePause.stop()
            probeTimeout.stop()
            probeRepaint.stop()
            if (url !== "")
                unloadImage(url)
            url = ""
            key = ""
            busy = false
        }

        function store(color) {
            if (key !== "")
                root.runTintCache[key] = color
            if (url !== "")
                unloadImage(url)
            url = ""
            key = ""
            busy = false
            root.runTintRevision++
            probePause.restart()
        }

        function next() {
            if (busy || !root.visible || !root.open)
                return
            for (const entry of root.runThumbs) {
                if (root.runTintCache[entry.key] !== undefined)
                    continue
                key = entry.key
                busy = true
                if (!entry.thumb) {
                    store(null)
                    return
                }
                url = entry.thumb.indexOf("=w") > 0
                    ? entry.thumb.replace(/=w\d+-h\d+/, "=w60-h60")
                    : entry.thumb
                loadImage(url)
                probeTimeout.restart()
                if (isImageLoaded(url))
                    probeRepaint.restart()
                return
            }
        }

        onImageLoaded: probeRepaint.restart()
        onAvailableChanged: if (available) probeRepaint.restart()

        Timer {
            id: probeRepaint
            interval: 0
            onTriggered: {
                runTintProber.markDirty(Qt.rect(0, 0, runTintProber.width, runTintProber.height))
                runTintProber.requestPaint()
            }
        }
        Timer {
            id: probeTimeout
            interval: 2500
            onTriggered: if (runTintProber.busy) runTintProber.store(null)
        }
        Timer {
            id: probePause
            interval: 30
            onTriggered: runTintProber.next()
        }

        onPaint: {
            if (!busy || url === "" || !isImageLoaded(url))
                return
            probeTimeout.stop()
            const ctx = getContext("2d")
            ctx.drawImage(url, 0, 0, width, height)
            const data = ctx.getImageData(0, 0, width, height).data
            let r = 0, g = 0, b = 0, total = 0
            for (let i = 0; i < data.length; i += 4) {
                const weight = Math.max(data[i], data[i + 1], data[i + 2]) - Math.min(data[i], data[i + 1], data[i + 2]) + 12
                r += data[i] * weight
                g += data[i + 1] * weight
                b += data[i + 2] * weight
                total += weight
            }
            if (total === 0) {
                store(null)
                return
            }
            const mean = Qt.rgba(r / total / 255, g / total / 255, b / total / 255, 1)
            store(Qt.hsla(mean.hslHue, Math.min(1, mean.hslSaturation * 1.2),
                          Math.max(0.28, Math.min(0.56, mean.hslLightness)), 1))
        }
    }

    Keys.onEscapePressed: elegidas.hay ? elegidas.limpia() : root.closed()
    // Alt con ↑ o ↓ cambia de sitio la canción elegida (como arrastrarla).
    Keys.onUpPressed: event => event.modifiers & Qt.AltModifier ? empuja(-1) : step(-activeColumns)
    Keys.onDownPressed: event => event.modifiers & Qt.AltModifier ? empuja(1) : step(activeColumns)
    function empuja(hacia) {
        const pista = tracks[current], sitio = current + hacia
        if (!ordenable || !pista || sitio < 0 || sitio >= tracks.length)
            return
        mueve([pista.setVideoId], hacia > 0 ? sitio + 1 : sitio)
        sigue = sitio
    }
    // La elegida tras mover una fila con el teclado (la lista vuelve a llegar entera).
    property int sigue: -1
    Keys.onLeftPressed: step(-1)
    Keys.onRightPressed: step(1)
    Keys.onReturnPressed: play(current, false)
    Keys.onEnterPressed: play(current, false)
    Keys.onPressed: event => {
        if (event.matches(StandardKey.SelectAll)) {
            elegidas.todas()
            event.accepted = true
        } else if (event.key === Qt.Key_S && event.modifiers === Qt.NoModifier) {
            play(0, true)
            event.accepted = true
        } else if (event.key === Qt.Key_I && !root.artist && !root.related && !root.zona && !root.regla) {
            root.inspect()
            event.accepted = true
        }
    }

    // El velo que lo separa del escenario está en `Main.qml`: cubre toda la ventana.

    // Absorbe clics para que no lleguen a la vista de debajo.
    TapHandler { acceptedButtons: Qt.AllButtons; gesturePolicy: TapHandler.ReleaseWithinBounds }

    readonly property real coverSide: Math.min(384, (height - bottomInset) * 0.54, width * 0.3)
    // En una ventana baja, la carátula deja sitio a los botones: que no queden tras la cápsula.
    readonly property real portadaSide: Math.min(coverSide, height - bottomInset - 84 - (coverSide < 376 ? 238 : 210))
    // La carátula grande, a la que llega volando la que se pulsó (`Main`), y si aún no ha llegado.
    readonly property Item portada: fullWidth ? null : portadaCara
    property bool esperaPortada: false
    // En una playlist, la carátula grande pasa a ser la de la canción señalada (tras un momento: al
    // cruzar la lista con el ratón no cambia por cada fila).
    readonly property bool conDisco: album && !fullWidth
    property string portadaThumb: detail ? detail.thumb : ""
    // Solo se da la vuelta al señalar una canción, no al llegar los datos del detalle.
    property bool girar: false
    onDetailThumbChanged: { portadaTimer.stop(); girar = false; portadaThumb = detailThumb }
    readonly property string detailThumb: detail ? detail.thumb : ""
    Timer {
        id: portadaTimer
        interval: 110
        onTriggered: {
            const t = root.listTracks && !root.album && root.senalada >= 0 ? root.tracks[root.senalada] : null
            root.girar = true
            root.portadaThumb = t && t.thumb ? t.thumb : root.detailThumb
        }
    }

    // Separada de la navegación de arriba para que no parezca pegada a ella. Va encima de la
    // lista, que en un artista o en «Escenario focal» empieza arriba del todo.
    IconButton {
        z: 2
        x: Theme.margin
        y: 20
        icon: Theme.iconBack
        label: Theme.t("Volver")
        solid: true
        // Con la lista por debajo (un artista, el Escenario focal), un fondo que la tape.
        background: root.fullWidth && list.contentY > list.originY + 60 ? Qt.tint(Theme.ground, Theme.controlActive) : Theme.control
        onClicked: root.closed()
    }

    Column {
        id: info
        visible: !root.fullWidth
        x: Theme.margin
        y: 84
        width: root.coverSide
        spacing: 14

        Item {
            width: root.portadaSide
            height: root.portadaSide
            opacity: root.esperaPortada ? 0 : 1

            // En un álbum, el disco asoma por detrás; con el ratón encima sale más y gira.
            Vinilo {
                property real sale: root.shown > 0.95 && root.conDisco && !root.esperaPortada ? (sobrePortada.hovered ? 0.3 : 0.23) : 0
                Behavior on sale { enabled: !Theme.reducedMotion; SpringAnimation { spring: Theme.springStiff; damping: Theme.springDamp; epsilon: 0.002 } }
                visible: sale > 0.01
                anchors.verticalCenter: parent.verticalCenter
                x: root.portadaSide * (0.025 + sale)
                width: root.portadaSide * 0.95
                height: width
                tint: root.tint
                gira: sobrePortada.hovered
            }

            Item {
                id: portadaCara
                readonly property int pixeles: 544
                anchors.fill: parent
                property real mx: sobrePortada.hovered && Theme.bend > 0 ? Math.max(-0.5, Math.min(0.5, sobrePortada.point.position.x / width - 0.5)) : 0
                property real my: sobrePortada.hovered && Theme.bend > 0 ? Math.max(-0.5, Math.min(0.5, sobrePortada.point.position.y / height - 0.5)) : 0
                Behavior on mx { SmoothedAnimation { velocity: -1; duration: 260 } }
                Behavior on my { SmoothedAnimation { velocity: -1; duration: 260 } }
                readonly property real giro: 6 + 14 * Theme.bend
                transform: Matrix4x4 {
                    matrix: Theme.plane(portadaCara.width, portadaCara.height, -portadaCara.my * portadaCara.giro, portadaCara.mx * portadaCara.giro, 0, 1100)
                }
                CaratulaGiro {
                    id: portadaGiro
                    anchors.fill: parent
                    pixels: 544
                    radius: Theme.coverRadius(root.coverSide)
                    thumb: root.portadaThumb
                    quieta: !root.girar
                }
                // La carátula grande lleva la cuenta de todo el álbum o la lista.
                Descarga {
                    anchors.fill: parent
                    cover: portadaGiro.cover
                    conjunto: root.descargadoTodo ? 1
                            : root.bajando ? (root.enEquipo + (Descargas.activa !== "" ? Descargas.progreso : 0)) / Math.max(1, root.enEquipo + root.enCola) : -1
                    lado: 34
                }
            }
            HoverHandler { id: sobrePortada }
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

        // Qué es y de quién; debajo, cuánto dura.
        Column {
            width: parent.width
            spacing: 2
            Text {
                width: parent.width
                visible: text !== ""
                text: Catalog.sinCuenta(root.detail ? root.detail.subtitle : "", root.todas.length > 0)
                color: Theme.textMuted
                font.pixelSize: Theme.fontSmall
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }
            Text {
                width: parent.width
                visible: root.todas.length > 0
                text: (root.todas.length === 1 ? Theme.tf("{0} canción", root.todas.length) : Theme.tf("{0} canciones", root.todas.length))
                      + (root.totalSeconds > 0 ? " · " + Theme.dura(root.totalSeconds) : "")
                color: Theme.textMuted
                font.pixelSize: Theme.fontSmall
                elide: Text.ElideRight
            }
        }

        Flow {
            width: parent.width
            spacing: 8

            PillButton {
                text: Theme.t("Reproducir")
                icon: Theme.iconPlay
                primary: true
                // Una categoría de discos o listas no suena: se abre uno.
                visible: !root.wall
                enabled: root.tracks.length > 0
                onClicked: root.play(0, false)
            }

            PillButton {
                text: Theme.t("Aleatorio")
                icon: Theme.iconShuffle
                visible: !root.wall
                enabled: root.tracks.length > 0
                onClicked: root.play(0, true)
            }

            IconButton {
                visible: root.todas.length > 0
                icon: root.descargadoTodo ? Theme.iconCheck : Theme.iconDownload
                label: root.descargadoTodo ? Theme.t("Todo está descargado") : Theme.t("Descargar todo")
                solid: true
                opacity: root.bajando ? 0.5 : 1
                onClicked: if (!root.descargadoTodo && !root.bajando) root.descarga()
            }

            IconButton {
                visible: !root.artist && !root.related && !root.zona && !root.regla
                icon: Theme.iconInspect
                label: Theme.t("Inspeccionar")
                solid: true
                onClicked: root.inspect()
            }

            IconButton {
                visible: root.detail !== null && (root.detail.propia === true || root.regla)
                icon: Theme.iconEdit
                iconSize: 18
                label: root.regla ? Theme.t("Cambiar las reglas") : Theme.t("Editar playlist")
                solid: true
                onClicked: root.editRequested()
            }

            IconButton {
                visible: root.regla && Account.signedIn && root.todas.length > 0
                icon: Theme.iconSaveList
                iconSize: 18
                label: Theme.t("Guardar como playlist")
                solid: true
                onClicked: root.Window.window.guardaMezcla({ titulo: root.detail.title, pistas: root.todas })
            }
        }
    }

    // ---- Varias canciones a la vez ----
    Seleccion {
        id: elegidas
        lista: root.fullWidth ? [] : root.tracks
        origen: root.detail !== null && root.detail.propia === true ? "playlist" : ""
        enPlaylist: root.detail ? { id: root.detail.playlistId, titulo: root.detail.title } : null
    }
    function menuDe(pista, marcada, donde) {
        root.Window.window.openMenu(marcada ? elegidas.paraMenu() : pista, donde)
    }

    // ---- Ordenar una playlist propia arrastrando ----
    // Solo en su orden y entera: con un filtro u otro orden no se sabría dónde cae.
    readonly property bool ordenable: listTracks && detail !== null && detail.propia === true && todas.length > 1
                                      && franja.texto.trim() === "" && franja.orden === "" && franja.conEtiqueta === ""
    // Lo que se arrastra (sus `setVideoId`), delante de qué fila caería y dónde está el puntero.
    property var llevadas: []
    property int destino: -1
    readonly property bool arrastrando: llevadas.length > 0

    // Sitio de la lista bajo el punto (`x`, `y`) de esta vista: entre qué canciones caería.
    function sitioEn(x, y) {
        const dentroY = y - list.y + list.contentY
        let fila = list.indexAt(10, dentroY)
        if (fila < 0)
            return dentroY < list.originY + list.headerItem.height + huecoArriba ? 0 : tracks.length
        const columna = Math.max(0, Math.min(rowColumns - 1, Math.floor((x - list.x - inset) / (rowWidth + rowGap))))
        const enCelda = rowColumns > 1 ? (x - list.x - inset - columna * (rowWidth + rowGap)) / rowWidth
                                       : (dentroY - list.itemAtIndex(fila).y - (fila === 0 ? huecoArriba : 0)) / 58
        return Math.min(tracks.length, fila * rowColumns + columna + (enCelda > 0.5 ? 1 : 0))
    }
    function mueve(filas, sitio) {
        // La primera que se queda a partir de ahí; si no hay, van al final.
        const resto = tracks.slice(sitio).find(t => filas.indexOf(t.setVideoId) < 0)
        const antes = tracks.map(t => t.setVideoId).join()
        const quedan = tracks.filter(t => filas.indexOf(t.setVideoId) < 0)
        const at = resto ? quedan.indexOf(resto) : quedan.length
        const despues = quedan.map(t => t.setVideoId)
        despues.splice(at, 0, ...filas)
        if (despues.join() !== antes)
            Library.moveInPlaylist(detail.playlistId, JSON.stringify(filas), resto ? resto.setVideoId : "")
    }
    DragHandler {
        id: arrastre
        enabled: root.ordenable
        target: null
        acceptedButtons: Qt.LeftButton
        dragThreshold: 8
        onActiveChanged: {
            if (active) {
                const p = centroid.pressPosition
                if (p.x < list.x + root.inset || p.y < list.y + 20 || p.y > root.height - root.bottomInset)
                    return
                const fila = list.indexAt(10, p.y - list.y + list.contentY)
                const columna = Math.max(0, Math.min(root.rowColumns - 1, Math.floor((p.x - list.x - root.inset) / (root.rowWidth + root.rowGap))))
                const pista = root.tracks[fila * root.rowColumns + columna]
                if (fila < 0 || !pista || !pista.setVideoId)
                    return
                root.llevadas = elegidas.marcada(pista, elegidas.marcas) ? elegidas.pistas.map(t => t.setVideoId) : [pista.setVideoId]
            } else if (root.arrastrando) {
                const filas = root.llevadas, sitio = root.destino
                root.llevadas = []
                root.destino = -1
                if (sitio >= 0)
                    root.mueve(filas, sitio)
            }
        }
        onCentroidChanged: if (root.arrastrando && active) root.destino = root.sitioEn(centroid.position.x, centroid.position.y)
        onCanceled: { root.llevadas = []; root.destino = -1 }
    }
    // Cerca de un borde, la lista se desplaza sola.
    Timer {
        readonly property real y: arrastre.centroid.position.y
        readonly property real suelo: root.height - root.bottomInset
        running: root.arrastrando && (y < list.y + root.glowRoom + 40 || y > suelo - 40)
        interval: 16
        repeat: true
        onTriggered: {
            list.contentY = Math.max(list.originY, Math.min(list.originY + list.contentHeight + list.bottomMargin - list.height, list.contentY + (y > suelo - 40 ? 9 : -9)))
            root.destino = root.sitioEn(arrastre.centroid.position.x, y)
        }
    }
    // Dónde caerá.
    Rectangle {
        id: marcaDestino
        readonly property int n: root.destino
        readonly property bool alFinal: n >= root.tracks.length
        readonly property int celda: alFinal ? root.tracks.length - 1 : n
        readonly property int fila: Math.floor(celda / root.rowColumns)
        readonly property int columna: celda % root.rowColumns
        // `contentY` se lee para seguir a la lista cuando se desplaza.
        readonly property Item pieza: root.arrastrando && n >= 0 && list.contentY > -Infinity ? list.itemAtIndex(fila) : null
        readonly property real arriba: pieza ? list.y + pieza.y - list.contentY + (fila === 0 ? root.huecoArriba : 0) : 0
        visible: pieza !== null
        z: 4
        x: list.x + root.inset + columna * (root.rowWidth + root.rowGap) + (root.rowColumns > 1 ? (alFinal ? root.rowWidth + 4 : -8) : 0)
        y: root.rowColumns > 1 ? arriba + 4 : arriba + (alFinal ? 60 : -4)
        width: root.rowColumns > 1 ? 4 : root.rowWidth
        height: root.rowColumns > 1 ? 50 : 4
        radius: 2 // fijo: la mitad de su grosor
        color: Theme.accent
    }
    // Lo que se lleva, junto al puntero.
    Rectangle {
        visible: root.arrastrando
        z: 5
        x: arrastre.centroid.position.x + 14
        y: arrastre.centroid.position.y + 10
        width: Math.min(280, textoLlevadas.implicitWidth + 28)
        height: 36
        radius: height / 2
        color: Theme.text
        Text {
            id: textoLlevadas
            anchors.centerIn: parent
            width: Math.min(implicitWidth, 252)
            text: {
                if (root.llevadas.length !== 1)
                    return Theme.tf("{0} canciones", root.llevadas.length)
                const pista = root.tracks.find(t => t.setVideoId === root.llevadas[0])
                return pista ? pista.title : ""
            }
            color: Theme.ground
            font.pixelSize: Theme.fontSmall
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
    }

    // Filtrar y ordenar una lista, sobre sus canciones.
    FranjaFiltro {
        id: franja
        z: 2
        visible: root.conFranja
        x: list.x + root.inset
        y: 84
        width: Math.min(560, list.width - 2 * root.inset)
        clave: root.detail && (root.detail.kind === "playlist" || root.detail.kind === "album" || root.regla) ? root.detail.playlistId || "" : ""
        deSerie: root.album ? Theme.t("Orden del disco") : Theme.t("Orden de la lista")
        seleccion: elegidas
        total: root.todas.length
        visibles: root.tracks.length
        onDone: root.forceActiveFocus()
    }
    // Depuración: `--filtro texto`.
    function filtra(texto) { franja.escribe(texto) }
    // El menú de la canción elegida (o de las marcadas), con el teclado.
    function menuDeLaElegida() {
        const pista = tracks[current]
        if (elegidas.hay)
            root.Window.window.openMenu(elegidas.paraMenu(), Qt.point(list.x + 120, list.y + 60))
        else if (pista)
            root.Window.window.openMenu(Object.assign({ kind: "song" }, pista), Qt.point(list.x + 120, list.y + 60))
    }
    function edita() {
        if (conFranja)
            franja.edita()
    }

    EmptyState {
        readonly property bool sinNada: root.regla && root.todas.length === 0
        visible: (root.conFranja && root.tracks.length === 0 || sinNada) && !Library.detalleLoading
        x: list.x + (list.width - width) / 2
        y: 220
        width: Math.min(420, list.width - 2 * Theme.margin)
        icon: sinNada ? "" : Theme.iconFilter
        text: sinNada ? Theme.t("Ninguna canción cumple todo eso ahora") : franja.texto.trim() !== "" ? Theme.tf("Ninguna canción coincide con «{0}».", franja.texto.trim())
            : Theme.tf("Ninguna canción de esta lista lleva «{0}».", franja.conEtiqueta)
        action: sinNada ? Theme.t("Cambiar las reglas") : Theme.t("Quitar el filtro")
        onTriggered: sinNada ? root.editRequested() : franja.limpia()
    }

    // Categoría de Explorar sin canciones (álbumes, listas): el mismo Muro que Inicio, con el
    // nombre de la elegida abajo; abrir una la lleva a su detalle.
    readonly property bool wall: root.zona && root.todas.length === 0 && root.zonas.length > 0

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
            bottomInset: root.bottomInset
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
        x: root.fullWidth ? 0 : info.x + info.width + (root.conDisco ? root.coverSide * 0.23 : 0) + Theme.margin - root.glowRoom
        width: root.fullWidth ? root.width : root.width - x
        y: root.fullWidth ? 0 : root.conFranja ? franja.y + franja.height + 4 : 84 - root.glowRoom
        bottomMargin: root.glowRoom + root.bottomInset
        height: root.height - y
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        // Donde se puede ordenar, arrastrar mueve la canción y no la lista (la rueda, igual que siempre).
        acceptedButtons: root.ordenable ? Qt.NoButton : Qt.LeftButton
        // Una fila de fichas por elemento: solo existen las filas a la vista y unas pocas más.
        model: root.tileRows
        currentIndex: Math.floor(root.current / root.activeColumns)
        spacing: root.listTracks ? 6 : root.pillTracks ? root.focalGap : root.tileGap
        cacheBuffer: Math.max(0, Math.round(root.tileSide * 3))
        WheelScroll { view: list }

        Resalte {
            id: resalte
            parent: list.contentItem
            border.width: 1
            border.color: Theme.glassBorder
        }

        header: Column {
            width: list.width
            // Crece al llegar las canciones (su etiqueta): si aún no se ha bajado, que siga a la vista.
            onHeightChanged: if (!list.moving && list.contentY - list.originY <= height + 1) Qt.callLater(list.positionViewAtBeginning)

            // Solo existe con un artista: así un álbum no paga su anillo ni sus tarjetas.
            Loader {
                width: list.width
                // Los botones, por encima del velo y con las canciones asomando debajo.
                height: active ? Math.max(480, list.height - root.bottomInset - 84) : 0
                active: root.artist
                sourceComponent: ArtistHero {
                    detail: root.detail
                    tracks: root.tracks
                    tint: root.tint
                    scrollY: Math.max(0, list.contentY - list.originY)
                    onPlay: (index, shuffle) => root.play(index, shuffle)
                }
            }

            // Solo existe en un álbum con «Escenario focal» activado.
            Loader {
                width: list.width
                height: active ? Math.max(430, Math.min(490, list.height * 0.64)) : 0
                active: root.focalAlbum
                sourceComponent: AlbumFocalHero {
                    detail: root.detail
                    tracks: root.tracks
                    current: root.current
                    tint: root.tint
                    totalSeconds: root.totalSeconds
                    scrollY: Math.max(0, list.contentY - list.originY)
                    onSelected: index => {
                        root.current = index
                        root.forceActiveFocus()
                    }
                    onPlay: (index, shuffle) => root.play(index, shuffle)
                    onInspect: root.inspect()
                    descargada: root.descargadoTodo
                    bajando: root.bajando
                    onDescarga: root.descarga()
                }
            }

            SectionLabel {
                x: root.inset + 8
                visible: (root.artist || root.related || root.focalAlbum) && root.tracks.length > 0
                height: visible ? (root.related ? 56 : 44) : 0
                topPadding: root.related ? 16 : 0
                text: root.related ? Theme.t("También te puede interesar") : root.focalAlbum ? Theme.t("Todas las pistas") : Theme.t("Canciones")
            }

            Text {
                x: root.inset + 8
                visible: Library.detalleLoading && root.tracks.length === 0
                height: visible ? 48 : 0
                text: Theme.t("Cargando canciones…")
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
            // La fila que se va por arriba se funde antes de cortarse bajo la franja.
            opacity: root.conFranja ? Math.max(0, Math.min(1, (y + height - list.contentY) / Math.max(1, height - huecoPropio))) : 1
            readonly property real huecoPropio: index === 0 ? root.huecoArriba : 0
            height: root.listTracks ? filas.y + filas.height : root.pillTracks ? (focalTiles.y + focalTiles.height) : (tiles.y + tiles.height)

            // Disposición «Lista».
            Row {
                id: filas
                visible: root.listTracks
                x: root.inset
                // Con etiqueta encima («Relacionado») no hace falta más hueco.
                y: tileRow.index === 0 && !root.related ? root.huecoArriba : 0
                spacing: root.rowGap

                Repeater {
                    model: root.listTracks ? tileRow.modelData.items : []

                    PistaFila {
                        id: fila
                        required property var modelData
                        required property int index
                        readonly property int trackIndex: tileRow.modelData.first + index

                        width: root.rowWidth
                        track: modelData
                        number: modelData.n || trackIndex + 1
                        conCaratula: !root.album
                        // En un álbum, el artista solo si no es el del álbum (colaboraciones).
                        conArtista: !root.album || !root.detail || (root.detail.subtitle || "").indexOf(modelData.artist || "") < 0
                        chosen: trackIndex === root.current && root.activeFocus && !encima
                        playing: Player.queue !== "" && Player.title === modelData.title && Player.artist === modelData.artist
                        marcada: elegidas.marcada(modelData, elegidas.marcas)
                        levantada: root.arrastrando && root.llevadas.indexOf(modelData.setVideoId) >= 0
                        conTeclas: teclas => elegidas.toca(trackIndex, teclas)
                        onMenuRequested: donde => root.menuDe(modelData, marcada, donde)
                        onSelected: root.elige(trackIndex)
                        onActivated: root.play(trackIndex, false)
                        onEntered: on => {
                            if (on) {
                                resalte.entra(fila)
                                root.senalada = trackIndex
                            } else {
                                resalte.sale(fila)
                                if (root.senalada === trackIndex)
                                    root.senalada = -1
                            }
                        }
                    }
                }
            }

            Row {
                id: tiles
                visible: !root.pillTracks && !root.listTracks
                x: root.inset
                // Hueco arriba en la primera fila: en un álbum (sin cabecera encima), el halo y el
                // aro; en un artista, el aro de la elegida bajo la etiqueta «Canciones».
                y: tileRow.index === 0 ? (root.artist ? root.tileReach : root.huecoArriba) : 0
                spacing: root.tileGap

                Repeater {
                    model: root.pillTracks || root.listTracks ? [] : tileRow.modelData.items

                    SongTile {
                        id: tile
                        required property var modelData
                        required property int index
                        readonly property int track: tileRow.modelData.first + index
                        readonly property var meta: track < root.trackMeta.length ? root.trackMeta[track] : null

                        side: root.tileSide
                        title: modelData.title
                        artist: modelData.artist
                        thumb: modelData.thumb || ""
                        number: root.numbered ? modelData.n || track + 1 : 0
                        numberOnly: meta ? meta.numberOnly : root.numberOnly
                        tint: meta && meta.repeated ? root.runTintOf(meta.key, root.runTintRevision) : root.tint
                        playing: Player.queue !== "" && Player.title === modelData.title && Player.artist === modelData.artist
                        chosen: track === root.current
                        pressed: tileTap.pressed

                        Accessible.onPressAction: root.play(track, false)

                        // Clic derecho: menú con «Añadir a la lista temporal».
                        TapHandler {
                            acceptedButtons: Qt.RightButton
                            onTapped: eventPoint => root.menuDe(tile.modelData, tile.marcada, eventPoint.scenePosition)
                        }

                        readonly property bool marcada: elegidas.marcada(modelData, elegidas.marcas)
                        Rectangle {
                            visible: tile.marcada
                            width: tile.side
                            height: tile.side
                            radius: Theme.coverRadius(tile.side)
                            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.28)
                            border.width: 3
                            border.color: Theme.accent
                            Icon { anchors.centerIn: parent; path: Theme.iconCheck; size: 28; color: Theme.text }
                        }

                        // Un clic elige o hace sonar según la opción `clic`; el doble, siempre suena.
                        TapHandler {
                            id: tileTap
                            gesturePolicy: TapHandler.ReleaseWithinBounds
                            onTapped: {
                                root.elige(tile.track)
                                if (elegidas.toca(tile.track, tileTap.point.modifiers))
                                    return
                                if (Theme.singleClick && tapCount === 1)
                                    root.play(tile.track, false)
                            }
                            onDoubleTapped: if (!Theme.singleClick) root.play(tile.track, false)
                        }
                    }
                }
            }

            // Rejilla compacta de píldoras de pista («Escenario focal» o estilo «Píldoras»).
            Row {
                id: focalTiles
                visible: root.pillTracks
                x: root.inset
                y: tileRow.index === 0 ? (root.focalAlbum ? 4 : root.huecoArriba) : 0
                spacing: root.focalGap

                Repeater {
                    model: root.pillTracks ? tileRow.modelData.items : []

                    FocalTrackPill {
                        required property var modelData
                        required property int index
                        readonly property int trackIndex: tileRow.modelData.first + index

                        width: root.focalPillWidth
                        track: modelData
                        number: modelData.n || trackIndex + 1
                        showArtist: !root.album
                        chosen: trackIndex === root.current
                        marcada: elegidas.marcada(modelData, elegidas.marcas)
                        conTeclas: teclas => elegidas.toca(trackIndex, teclas)
                        playing: Player.queue !== "" && Player.title === modelData.title && Player.artist === modelData.artist
                        onSelected: root.elige(trackIndex)
                        onActivated: root.play(trackIndex, false)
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

            // Solo en una playlist propia y entera: con un filtro, el final no es el suyo.
            Loader {
                active: root.detail !== null && root.detail.propia === true && root.tracks.length > 0 && root.tracks.length === root.todas.length
                width: parent.width
                visible: active
                sourceComponent: Sugerencias {
                    detail: root.detail
                    onEnfocado: item => {
                        const y = item.mapToItem(list, 0, 0).y, abajo = list.height - root.bottomInset - Theme.rowHeight
                        if (y > abajo || y < 0)
                            list.contentY += y > abajo ? y - abajo : y
                    }
                    // Abajo del todo y habiéndola desplazado: al abrir una lista corta no se pide nada.
                    alFinal: root.open && list.contentY > list.originY + 40
                             && list.contentY + list.height > list.originY + list.contentHeight - 260
                }
            }

            // S9 · Colofón: al final de las canciones de un álbum o una playlist, un pie con un
            // hilo prismático, el recuento y la llama del decorado (zona «detalle») a la derecha.
            // No sale si la columna libre (S10) ya enseña la figura.
            Item {
                readonly property bool active: !root.artist && !root.zona && !root.related && root.tracks.length > 0
                                               && !freeColumn.roomy && root.detail.propia !== true && root.tracks.length === root.todas.length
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
                    text: (root.detail && root.detail.kind === "album" ? Theme.t("Fin del álbum") : Theme.t("Fin de la lista"))
                          + " · " + (root.tracks.length === 1 ? Theme.tf("{0} canción", root.tracks.length) : Theme.tf("{0} canciones", root.tracks.length))
                          + (root.totalSeconds > 0 ? " · " + Theme.dura(root.totalSeconds) : "")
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

    Recorrido {
        view: list
        visible: larga && !root.wall
        anchors.right: parent.right
        y: list.y
        height: list.height
        arriba: 12
        abajo: root.bottomInset + 12
    }

    // S10 · Columna libre: un sencillo o EP (6 canciones o menos) deja medio escenario vacío bajo
    // las fichas. Si el hueco pasa del 40 % del alto, la figura (zona «detalle») abajo a la
    // derecha, en lugar del colofón.
    Decorado {
        id: freeColumn
        readonly property real topY: list.y + list.contentHeight + 12
        readonly property bool roomy: !root.fullWidth && !root.zona && !root.related && root.tracks.length > 0
                                      && root.tracks.length <= 6 && root.height - root.bottomInset - topY > root.height * 0.3
        x: list.x + list.width * 0.45
        width: list.width * 0.55 - Theme.margin
        y: topY
        height: Math.max(0, root.height - root.bottomInset - topY - 16)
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

    // Píldora compacta de pista para la rejilla inferior de «Escenario focal» y el estilo
    // «Píldoras» en álbumes y playlists.
    component FocalTrackPill: Rectangle {
        id: pill
        property var track: null
        property int number: 0
        property bool showArtist: false
        property bool chosen: false
        property bool playing: false
        property bool marcada: false
        property var conTeclas: null

        signal selected()
        signal activated()

        readonly property bool hasSub: showArtist && track !== null && (track.artist || "") !== ""
        height: hasSub ? Theme.hit + 12 : Theme.hit + 4
        radius: Theme.radiusS
        color: playing ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)
             : chosen || marcada ? Theme.controlActive
             : pillHover.hovered ? Theme.control : Theme.glass
        border.width: chosen ? 1.5 : 1
        border.color: marcada ? Theme.accent : chosen ? Theme.text
                    : playing ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.55)
                    : pillHover.hovered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.25)
                    : Theme.glassBorder
        scale: !Theme.reducedMotion && pillTap.pressed ? Theme.pressScale : 1

        Behavior on color { ColorAnimation { duration: Theme.animFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.animFast } }
        Behavior on scale {
            enabled: !Theme.reducedMotion
            NumberAnimation {
                duration: Theme.animPress
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.easeOutCurve
            }
        }

        Accessible.role: Accessible.Button
        Accessible.name: (track ? track.title : "") + ", pista " + number
        Accessible.onPressAction: pill.activated()

        Prisma {
            visible: pill.chosen && Theme.prismOn
            anchors.fill: parent
            anchors.margins: -2
            radius: pill.radius + 2
            lineWidth: 1.5
            opacity: 0.78
        }

        Item {
            id: idxSlot
            x: 10
            anchors.verticalCenter: parent.verticalCenter
            width: 24
            height: 20

            Text {
                anchors.centerIn: parent
                visible: !(pill.playing && Theme.prismOn)
                text: pill.playing ? "" : pill.number
                color: pill.playing ? Theme.accent : pill.chosen ? Theme.text : Theme.textFaint
                font.pixelSize: Theme.fontSmall
                font.weight: pill.playing || pill.chosen ? Font.Bold : Font.DemiBold
                font.features: ({ "tnum": 1 })
            }

            Icon { anchors.centerIn: parent; visible: pill.playing && !Theme.prismOn; path: Theme.iconPlay; filled: true; size: 12; color: Theme.accent }

            Row {
                anchors.centerIn: parent
                visible: pill.playing && Theme.prismOn
                spacing: 2
                Repeater {
                    model: [0.55, 1, 0.75]
                    Rectangle {
                        required property real modelData
                        required property int index
                        anchors.bottom: parent.bottom
                        width: 2.5
                        height: 12 * modelData
                        radius: width / 2
                        color: Theme.prismAt(index / 2)
                    }
                }
            }
        }

        Column {
            x: idxSlot.x + idxSlot.width + 6
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, durText.x - x - 8)
            spacing: 1

            Text {
                width: parent.width
                text: pill.track ? pill.track.title : ""
                color: pill.playing ? Theme.accent : Theme.text
                font.pixelSize: Theme.fontSmall
                font.weight: pill.playing || pill.chosen ? Font.DemiBold : Font.Normal
                elide: Text.ElideRight
            }

            Text {
                width: parent.width
                visible: pill.hasSub
                text: pill.track ? (pill.track.artist || "") : ""
                color: Theme.textMuted
                font.pixelSize: Theme.fontMini
                elide: Text.ElideRight
            }
        }

        Text {
            id: durText
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            text: pill.track && pill.track.duration > 0 ? Theme.mmss(pill.track.duration) : ""
            color: Theme.textFaint
            font.pixelSize: Theme.fontMini
            font.features: ({ "tnum": 1 })
        }

        HoverHandler {
            id: pillHover
            cursorShape: Qt.PointingHandCursor
        }

        TapHandler {
            acceptedButtons: Qt.RightButton
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: eventPoint => {
                if (pill.track)
                    root.menuDe(pill.track, pill.marcada, eventPoint.scenePosition)
            }
        }

        TapHandler {
            id: pillTap
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: {
                pill.selected()
                if (pill.conTeclas && pill.conTeclas(pillTap.point.modifiers))
                    return
                if (Theme.singleClick && tapCount === 1)
                    pill.activated()
            }
            onDoubleTapped: if (!Theme.singleClick) pill.activated()
        }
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
