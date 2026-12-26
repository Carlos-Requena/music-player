import QtQuick
import app.musicplayer

// Muestra una sección (Inicio, Explorar, Playlists, Álbumes) con la vista elegida para ella.
FocusScope {
    id: root

    property string section: "inicio"
    property string view: "muro"
    // Dirección del cambio de pestaña en `TopNav` (+1 derecha, -1 izquierda, 0 neutro).
    property int slideDir: 0
    // Alto que tapa la cápsula por abajo: las vistas que se desplazan llegan al borde y lo dejan como
    // margen; las demás terminan antes.
    property real bottomInset: 0

    // Varias canciones a la vez, en «Me gusta» y Descargas.
    property Seleccion seleccion: null

    readonly property var zonas: Catalog.zonas(section)
    // Las primeras canciones sueltas de la sección quedan resueltas de antemano.
    // (Solo se envían esas cuatro, no la fila entera.)
    onZonasChanged: if (zonas.length) Player.prefetchTracks(JSON.stringify(zonas[0].items.filter(item => item.kind === "song").slice(0, 4)), 4)
    readonly property var currentItem: loader.item ? loader.item.currentItem : null
    readonly property string focusedThumb: currentItem ? currentItem.thumb : ""

    signal activated(var item)
    // Muro y Lomos avisan de lo que hay bajo el puntero (ver `Main.hint`).
    signal hinted(var item, bool on)
    // Rótulo de una fila de Inicio (la que se ve en ese puesto).
    signal filaPulsada(int zona, point donde)

    // Playlists con categorías: ↑/↓ (si la vista no los usa, como Lomos) y RePág/AvPág
    // cambian de pestaña. La estantería vuelve al principio al cambiar.
    Keys.onPressed: event => {
        if (section !== "playlists" || Catalog.categorias.length === 0)
            return
        const back = event.key === Qt.Key_Up || event.key === Qt.Key_PageUp
        const forward = event.key === Qt.Key_Down || event.key === Qt.Key_PageDown
        if (back || forward) {
            Catalog.stepCategoria(back ? -1 : 1)
            event.accepted = true
        }
    }

    Connections {
        target: Catalog
        function onCategoriaChanged() {
            if (root.section === "playlists")
                root.jump(0)
        }
    }

    // Lleva la vista al elemento `n` (solo las vistas lineales tienen índice).
    function jump(n) {
        if (loader.item && loader.item.index !== undefined)
            loader.item.index = n
    }

    // Avanza o retrocede `delta` elementos, como las flechas del teclado.
    function stepBy(delta) {
        if (loader.item && loader.item.step !== undefined)
            loader.item.step(delta)
    }

    onSectionChanged: triggerFade()
    onViewChanged: triggerFade()

    function triggerFade() {
        if (Theme.reducedMotion) {
            fadeAnim.stop()
            loader.opacity = 1
            loader.scale = 1
            loaderSlide.x = 0
            return
        }
        fadeAnim.restart()
    }

    // «Calma» (ADR-33): la sección llega desde su lado, un poco más lejos, y se asienta.
    ParallelAnimation {
        id: fadeAnim
        NumberAnimation {
            target: loader
            property: "scale"
            from: 0.97
            to: 1
            duration: Theme.animSheet
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.easeOutCurve
        }
        NumberAnimation {
            target: loader
            property: "opacity"
            from: 0
            to: 1
            duration: Theme.animFast
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.easeOutCurve
        }
        NumberAnimation {
            target: loaderSlide
            property: "x"
            from: root.slideDir * 46
            to: 0
            duration: Theme.animSheet
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.easeOutCurve
        }
    }

    Loader {
        id: loader
        anchors.fill: parent
        // El Muro y Explorar pasan por debajo de la cápsula; las demás vistas terminan antes.
        anchors.bottomMargin: root.view === "muro" ? 0 : root.bottomInset
        focus: true
        transform: Translate { id: loaderSlide; x: 0 }
        // Explorar en Muro: una tarjeta por categoría en vez de todas sus carátulas.
        sourceComponent: root.view === "lomos" ? lomos
                       : root.view === "baldas" ? baldas
                       : root.view === "mesa" ? mesa
                       : root.view === "cubeta" ? cubeta
                       : root.section === "explorar" ? categorias : muro
        onLoaded: root.triggerFade()
    }

    Component {
        id: categorias
        CategoriasView {
            zonas: root.zonas
            bottomInset: root.bottomInset
            focus: true
            onActivated: item => root.activated(item)
        }
    }

    Component {
        id: muro
        MuroView {
            zonas: root.zonas
            bottomInset: root.bottomInset
            accesos: root.section === "inicio" ? Catalog.accesos : []
            ordenable: root.section === "inicio"
            onFilaPulsada: (zona, donde) => root.filaPulsada(zona, donde)
            seleccion: root.section === "megusta" || root.section === "descargas" ? root.seleccion : null
            protagonista: root.section === "inicio" && AppSettings.opcion("inicioProtagonista", AppSettings.revision) !== "no"
            focus: true
            onActivated: item => root.activated(item)
            onHinted: (item, on) => root.hinted(item, on)
        }
    }

    Component {
        id: lomos
        LomosView {
            zonas: root.zonas
            seccion: Catalog.label(root.section)
            focus: true
            onActivated: item => root.activated(item)
            onHinted: (item, on) => root.hinted(item, on)
        }
    }

    Component {
        id: baldas
        BaldasView {
            zonas: root.zonas
            seccion: Catalog.label(root.section)
            focus: true
            onActivated: item => root.activated(item)
            onHinted: (item, on) => root.hinted(item, on)
        }
    }

    Component {
        id: mesa
        MesaView {
            zonas: root.zonas
            seccion: Catalog.label(root.section)
            focus: true
            onActivated: item => root.activated(item)
            onHinted: (item, on) => root.hinted(item, on)
        }
    }

    Component {
        id: cubeta
        CubetaView {
            zonas: root.zonas
            focus: true
            onActivated: item => root.activated(item)
        }
    }
}
