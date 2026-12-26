import QtQuick
import app.musicplayer

// Panel derecho del estilo "Vidrio": carátula y título de lo que suena, con su letra o la cola.
Glass {
    id: root

    // Color de la carátula, para la cuenta atrás de la letra.
    property color tint: Theme.text
    // La onda del final sin letra necesita el nivel de la música (`LyricsView.measuring`).
    readonly property bool lyricsMeasuring: lyricsLoader.item !== null && lyricsLoader.item.measuring

    property string tab: "letra"
    readonly property real pad: 16

    Cover {
        id: cover
        x: root.pad
        y: root.pad
        width: root.width - 2 * root.pad
        height: width
        thumb: Player.thumb
        pixels: 544
        radius: Theme.coverRadius(width)
    }

    Column {
        id: heading
        anchors.top: cover.bottom
        anchors.topMargin: 14
        x: root.pad
        width: root.width - 2 * root.pad
        spacing: 2

        Text {
            width: parent.width
            text: Player.title !== "" ? Player.title : Theme.t("Elige algo para escuchar")
            color: Theme.text
            font.pixelSize: Theme.fontHeading
            font.weight: Font.Bold
            elide: Text.ElideRight
        }

        Text {
            width: parent.width
            text: Player.artist
            color: Theme.textMuted
            font.pixelSize: Theme.fontBase
            elide: Text.ElideRight
        }

        // Formato real del audio, informado por mpv, y la velocidad y el tono si no son los normales. Al pulsarlo,
        // el camino del sonido (`HojaSonido`).
        Item {
            id: calidad
            visible: Player.calidad !== "" || Catalog.ritmo !== ""
            width: Math.min(parent.width, etiqueta.implicitWidth)
            height: etiqueta.implicitHeight
            activeFocusOnTab: visible
            Accessible.role: Accessible.Button
            Accessible.name: Theme.tf("Ver qué le pasa al sonido: {0}", etiqueta.text)
            Accessible.onPressAction: abre()
            Keys.onReturnPressed: abre()
            Keys.onSpacePressed: abre()
            function abre() {
                root.Window.window.abreSonido()
            }
            SectionLabel {
                id: etiqueta
                width: parent.width
                topPadding: 4
                text: [Player.calidad, Catalog.ritmo].filter(x => x !== "").join(" · ")
                color: sobreCalidad.hovered || calidad.activeFocus ? Theme.text : Catalog.ritmo !== "" ? Theme.accent : Theme.textFaint
                Behavior on color { ColorAnimation { duration: Theme.animFast } }
            }
            // Con sitio de sobra para acertar.
            Item {
                anchors.centerIn: parent
                width: parent.width + 24
                height: Theme.hit - 12
                HoverHandler { id: sobreCalidad; cursorShape: Qt.PointingHandCursor }
                TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: calidad.abre() }
            }
            FocusRing { shown: calidad.activeFocus; corner: Theme.radiusS }
        }
    }

    // Pestañas de navegación (regla de dos: lo elegido, en blanco).
    Tabs {
        id: tabs
        anchors.top: heading.bottom
        anchors.topMargin: 14
        x: root.pad
        width: root.width - 2 * root.pad
        visible: Player.title !== "" || Catalog.temporal.length > 0
        navigate: true
        fill: true
        well: true
        current: root.tab
        tabs: [
            { id: "letra", label: Theme.t("Letra") },
            { id: "cola", label: Theme.t("Cola") },
            { id: "temporal", label: Theme.t("Temporal") + (Catalog.temporal.length ? " · " + Catalog.temporal.length : "") }
        ]
        onPicked: id => root.tab = id
    }

    // Con su pie discreto de retraso (`LyricsTiming`), como en «Sonando». Solo existe mientras se
    // ve, y un rato más por si se vuelve a abrir (`reciente`): crearla cada vez alargaba el primer
    // fotograma. Se crea poco a poco (`asynchronous`).
    property bool reciente: false
    onVisibleChanged: {
        reciente = !visible && lyricsLoader.item !== null
        if (reciente)
            olvida.restart()
    }
    Timer { id: olvida; interval: 20000; onTriggered: root.reciente = false }
    Loader {
        id: lyricsLoader
        active: (root.visible || root.reciente) && root.tab === "letra"
        asynchronous: true
        anchors.top: tabs.bottom
        anchors.topMargin: 12
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 6
        x: root.pad
        width: root.width - 2 * root.pad
        sourceComponent: LyricsView { tint: root.tint }
    }

    // S13: con la cola corta (menos de media lista), el decorado (zona «panel») asoma desde el
    // borde inferior del panel, fundido hacia arriba, siempre bajo la última fila.
    Decorado {
        readonly property real free: queue.height - queue.contentHeight - 16
        x: root.pad
        width: root.width - 2 * root.pad
        height: Math.max(0, Math.min(free, 210 * Theme.decorScale))
        y: queue.y + queue.height - height
        zona: "panel"
        recorte: "cara"
        align: Qt.AlignHCenter
        maxHeight: 210
        minHeight: 110
        base: 0.55
        edge: 0.1
        fadeTop: 0.4
        wanted: root.visible && root.tab === "cola" && queue.count > 0 && queue.contentHeight < queue.height / 2
    }

    QueueList {
        id: queue
        visible: root.tab === "cola"
        anchors.top: tabs.bottom
        anchors.topMargin: 12
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.pad
        x: root.pad
        width: root.width - 2 * root.pad
    }

    // Lista temporal: canciones sueltas reunidas con el clic derecho, para oírlas en bucle.
    Item {
        id: temporal
        visible: root.tab === "temporal"
        anchors.top: tabs.bottom
        anchors.topMargin: 12
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.pad
        x: root.pad
        width: root.width - 2 * root.pad

        EmptyState {
            visible: Catalog.temporal.length === 0
            width: parent.width
            topPadding: 18
            icon: Theme.iconTemporal
            text: Theme.t("Haz clic derecho en una canción, un álbum o una playlist y elige «Guardar en…» › «Añadir a la lista temporal» para escucharlas juntas en bucle.")
        }

        Row {
            id: temporalActions
            visible: Catalog.temporal.length > 0
            spacing: 8

            PillButton {
                text: Theme.t("Reproducir en bucle")
                icon: Theme.iconRepeat
                primary: true
                onClicked: Player.playTemporal(0)
            }

            PillButton {
                text: Theme.t("Vaciar")
                onClicked: Player.clearTemporal()
            }
        }

        ListView {
            id: temporalList
            visible: Catalog.temporal.length > 0
            anchors.top: temporalActions.bottom
            anchors.topMargin: 10
            anchors.bottom: parent.bottom
            width: parent.width
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: Catalog.temporal

            WheelScroll { view: temporalList }

            // Elegida con un clic (opción `clic` en «doble»).
            property int chosen: -1

            delegate: TrackRow {
                id: entry
                required property var modelData
                required property int index

                width: temporalList.width
                title: modelData.title
                artist: modelData.artist
                thumb: modelData.thumb
                playing: Player.queue !== "" && Player.title === modelData.title && Player.artist === modelData.artist
                chosen: temporalList.chosen === index
                rightInset: Theme.hit - 6

                Accessible.onPressAction: Player.playTemporal(index)

                // Un clic hace sonar o elige según la opción `clic`; el doble, siempre suena.
                TapHandler {
                    onTapped: {
                        if (!Theme.singleClick)
                            temporalList.chosen = entry.index
                        else if (tapCount === 1)
                            Player.playTemporal(entry.index)
                    }
                    onDoubleTapped: if (!Theme.singleClick) Player.playTemporal(entry.index)
                }

                IconButton {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    icon: Theme.iconClose
                    iconSize: 16
                    label: Theme.tf("Quitar «{0}» de la lista temporal", entry.modelData.title)
                    onClicked: Player.removeFromTemporal(entry.index)
                }
            }
        }
    }
}
