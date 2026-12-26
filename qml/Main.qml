import QtQuick
import QtQuick.Window
import QtQuick.Dialogs
import app.musicplayer

Window {
    id: win

    // Sección visible: una de `Catalog.sections` o "buscar" (resultados de búsqueda).
    property string section: "inicio"
    property string prevSection: "inicio"
    property int sectionDir: 0
    property bool historiaVisited: false
    onSectionChanged: {
        const order = Catalog.sections.map(s => s.id)
        const prevIdx = order.indexOf(prevSection)
        const nextIdx = order.indexOf(section)
        sectionDir = (prevIdx >= 0 && nextIdx >= 0 && prevIdx !== nextIdx)
                     ? (nextIdx > prevIdx ? 1 : -1)
                     : 0
        prevSection = section
        elegidas.limpia()
        eligeTodas = false
        Library.refresca(false)
        if (section === "albumes")
            Library.verNovedades()
        if (section === "megusta")
            Library.loadMegustaTodas()
        if (section === "historial") {
            historiaVisited = true
            triggerHistoriaEnter()
        }
    }
    function triggerHistoriaEnter() {
        if (Theme.reducedMotion) {
            historiaEnterAnim.stop()
            historiaLoader.opacity = 1
            historiaSlide.x = 0
            return
        }
        historiaEnterAnim.restart()
    }
    // Fuente de Explorar (ListenBrainz o YouTube Music): al cambiarla se vuelve a cargar.
    readonly property string explorarFuente: AppSettings.opcion("explorarFuente", AppSettings.revision)
    onExplorarFuenteChanged: Library.load()
    // Los filtros de audio llevan la ganancia de normalizar.
    readonly property string normalizar: AppSettings.opcion("normalizar", AppSettings.revision)
    onNormalizarChanged: Player.applyEffects()
    // Por dónde suena y qué pasa al acabar la cola: Rust ya tiene el valor, falta aplicarlo a lo que suena.
    readonly property string salida: AppSettings.opcion("salida", AppSettings.revision)
    onSalidaChanged: Player.aplicaSalida()
    readonly property string alAcabar: AppSettings.opcion("alAcabar", AppSettings.revision)
    onAlAcabarChanged: Player.aplicaAlAcabar()
    readonly property string dj: Dj.manera + ":" + Dj.cada
    onDjChanged: Player.aplicaDj()
    property bool settingsOpen: false
    property bool inspecting: false
    property bool tuAnoOpen: false
    property int tuAnoYear: 0
    readonly property bool historiaEditing: historiaLoader.item ? historiaLoader.item.editingText : false
    readonly property bool detailOpen: Catalog.detalle !== null
    // Panel de letra y cola: arranca oculto (lo pidió el propietario) y se abre con su botón de la
    // barra. Depuración: `--panel` arranca con él abierto.
    property bool lyricsOn: Qt.application.arguments.indexOf("--panel") >= 0
    // Pantalla «Sonando» (sube desde la barra de reproducción).
    property bool nowOpen: args.indexOf("--now") >= 0

    // En ventanas estrechas el panel se oculta para que quepa la navegación.
    readonly property bool cabePanel: width >= 1280
    readonly property bool showPanel: lyricsOn && cabePanel
    // El botón de la letra fuera de «Sonando»: abre el panel o, donde no cabe, «Sonando» con la letra.
    function alternaLetra() {
        if (cabePanel || nowOpen) {
            lyricsOn = !lyricsOn
            return
        }
        if (Player.title === "")
            return
        nowPlayingView.tab = "letra"
        lyricsOn = true
        nowOpen = true
    }
    readonly property real panelWidth: 344
    // Opciones › Pantallas: el panel de letra a la derecha (por defecto) o a la izquierda.
    readonly property bool panelLeft: AppSettings.opcion("panel", AppSettings.revision) === "izquierda"
    // Un solo movimiento para todo: el panel entra desde su borde y el escenario se encoge a la vez que él
    // (`panelShown`). Cada uno por su lado, el contenido saltaba de golpe y lo demás llegaba después.
    // Tapado por «Sonando» no se recoloca nada hasta que se cierra, y entonces de una vez.
    readonly property real panelRoom: panelWidth + 2 * Theme.gap
    property bool panelPuesto: false
    Binding {
        target: win
        property: "panelPuesto"
        value: win.showPanel
        when: !nowPlayingView.covering
        restoreMode: Binding.RestoreNone
    }
    property real panelShown: panelPuesto ? 1 : 0
    Behavior on panelShown {
        enabled: !Theme.reducedMotion && nowPlayingView.shown <= 0
        NumberAnimation { duration: Theme.animSheet; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeSheetCurve }
    }
    readonly property real panelX: panelLeft ? Theme.gap - (1 - panelShown) * panelRoom : width + Theme.gap - panelShown * panelRoom
    readonly property real stageX: panelLeft ? panelShown * panelRoom : 0
    readonly property real stageWidth: width - panelShown * panelRoom
    readonly property real barHeight: Theme.barHeight
    // Alto reservado abajo: la barra y su margen, o la cápsula (ADR-33). Con ella el contenido llega
    // al borde de la ventana y pasa por debajo.
    readonly property real bottomReserve: Theme.bottomReserve
    readonly property Capsula capsula: capsulaLoader.item
    // El nivel del audio lo piden Zen (respiración) y «Horizonte» (silueta): mpv solo lo manda
    // mientras lo quiera alguno.
    readonly property bool midiendo: nowPlayingView.measuring || nowPlayingView.lyricsMeasuring || panel.lyricsMeasuring || (capsula !== null && capsula.midiendo)
    onMidiendoChanged: Player.medirNivel(midiendo)

    // Avisos breves: dentro de la cápsula si caben; los errores y los largos, en la pila de siempre.
    function avisa(text, id, error) {
        if (capsula !== null && !error && text && text.length <= 64 && zenChrome > 0.5)
            capsula.avisar(text)
        else
            toastStack.show(text, id, error)
    }

    // Abrir o cerrar «Sonando»: la carátula va de la cápsula a la grande y vuelve.
    onNowOpenChanged: {
        if (!capsula || Player.thumb === "" || !capsula.cuerpo || nowPlayingView.zen)
            return
        const arriba = nowPlayingView.arte, abajo = capsula.caratula
        viaje.corta()
        nowPlayingView.asienta()
        if (nowOpen) {
            nowPlayingView.esperaArte = true
            viaje.volar(Player.thumb, abajo, arriba, abajo.height / 2, nowPlayingView.artRadius, () => { nowPlayingView.esperaArte = false })
        } else {
            nowPlayingView.esperaArte = true
            capsula.esperaCaratula = true
            viaje.volar(Player.thumb, arriba, abajo, nowPlayingView.artRadius, abajo.height / 2,
                        () => { capsula.esperaCaratula = false; nowPlayingView.esperaArte = false })
        }
    }

    // Carátula pulsada, de la que sale el viaje a la cápsula o al detalle (`Viaje`).
    property Item despegue: null
    function despega(item) {
        despegue = item
        soltarDespegue.restart()
    }
    Timer { id: soltarDespegue; interval: 400; onTriggered: win.despegue = null }
    readonly property string view: {
        return AppSettings.vista(section, AppSettings.revision)
    }

    // Depuración: `--shot ruta.png [--delay ms] [--section id] [--index n] [--search texto]
    // [--settings] [--autoplay]` prepara la ventana, guarda una captura y sale.
    readonly property var args: Qt.application.arguments
    property bool autoplayPending: args.indexOf("--autoplay") >= 0
    // `--index n` sin `--autoplay`: solo coloca la vista (para capturas).
    property bool indexPending: args.indexOf("--index") >= 0

    Connections {
        id: playIndexOnce
        target: null
        function onQueueChanged() {
            const index = parseInt(win.arg("--play-index"))
            if (Catalog.queue.length > index) {
                playIndexOnce.target = null
                Player.playIndex(index)
            }
        }
    }

    function arg(name) {
        const at = args.indexOf(name)
        return at >= 0 && at + 1 < args.length ? args[at + 1] : ""
    }

    // Elegir algo: una canción suena; un álbum, playlist o artista abre su detalle.
    function choose(item) {
        if (!item)
            return
        if (mascotLoader.item && item.kind !== "song")
            mascotLoader.item.browsed()
        // Una lista con reglas se calcula ahora.
        if (item.kind === "regla") {
            calcula(item.regla, "abrir")
            return
        }
        if (item.kind === "mezcla") {
            abreMezcla(item.mezcla)
            return
        }
        // Una categoría de Explorar se abre como detalle con sus elementos.
        if (item.kind === "zona") {
            Library.openZona(JSON.stringify(item.zona))
            return
        }
        // Desde Descargas suena toda la lista, a partir de la elegida: nada de lo que sigue pide red. Y
        // desde «Me gusta» filtrada u ordenada, lo que se ve y en ese orden.
        const lista = item.kind !== "song" || detailOpen ? null
                    : section === "descargas" ? (Catalog.descargadas[item.videoId] ? Catalog.descargasVista : Catalog.oidasVista)
                    : section === "megusta" && Catalog.megustaArreglada ? Catalog.megustaVista : null
        const at = lista ? lista.findIndex(d => d.videoId === item.videoId) : -1
        if (at >= 0) {
            if (capsula !== null && despegue) {
                viaje.corta()
                capsula.esperaCaratula = true
                viaje.volar(item.thumb, despegue, capsula.caratula, Theme.coverRadius(despegue.width), capsula.caratula.height / 2,
                            () => { capsula.esperaCaratula = false })
            }
            Player.playTracks(JSON.stringify(lista), at, false)
            return
        }
        // Una canción suena y abre la pantalla «Sonando» con su letra y su cola.
        if (item.kind === "song") {
            // Con la cápsula, la carátula viaja hasta ella y la pantalla no cambia.
            if (capsula !== null && !nowOpen) {
                if (despegue) {
                    viaje.corta()
                    capsula.esperaCaratula = true
                    viaje.volar(item.thumb, despegue, capsula.caratula, Theme.coverRadius(despegue.width), capsula.caratula.height / 2,
                                () => { capsula.esperaCaratula = false })
                }
                Player.playItem(JSON.stringify(item))
                return
            }
            Player.playItem(JSON.stringify(item))
            nowOpen = true
        }
        else {
            const sale = despegue
            Library.openDetail(JSON.stringify(item))
            vuelaAlDetalle(item, sale)
        }
    }

    // ---- Lo que se pulsa en la Historia (`Tocable`) ----
    function cancionDe(p) {
        return { kind: "song", videoId: p.videoId || "", title: p.title || "", artist: p.artist || "", subtitle: p.artist || "", album: p.album || "", thumb: p.thumb || "", duration: p.duration || 0 }
    }
    // Una canción suena; un artista o un álbum se abre. Lo importado sin `videoId` se busca por su nombre.
    function abreDeHistoria(p, que, caratula) {
        if (que === "song" && p.videoId) {
            if (caratula && p.thumb)
                despega(caratula)
            choose(cancionDe(p))
            return
        }
        if (que !== "song")
            tuAnoOpen = false
        const nombre = que === "artist" ? p.artist : que === "album" ? p.album : p.title
        avisa(Theme.tf("Buscando «{0}»…", nombre), "enlace", false)
        Library.abrirNombre(que, nombre, p.artist || "")
    }

    // «Tu historia con ella» (o con un artista): su ficha, encima de donde estés.
    function abreFicha(que, pista) {
        ficha.abre(que, pista)
    }
    function guardaMezcla(mezcla) {
        hojaPlaylist.crea({ kind: "varias", title: mezcla.titulo, pistas: mezcla.pistas.filter(p => p.videoId) }, mezcla.titulo)
    }

    function mezclaArtistas(nombre) {
        hojaMezcla.abre(nombre)
    }

    // ---- Mezclas de la Historia fijadas en Inicio, y el orden de sus filas ----
    // La mezcla que se va a abrir en cuanto lleguen: salen de la historia de ahora.
    property string mezclaPedida: ""
    function abreMezcla(id) {
        mezclaPedida = id
        Historia.loadMezclas()
    }
    Connections {
        target: Historia
        enabled: win.mezclaPedida !== ""
        function onMezclasJsonChanged() {
            const id = win.mezclaPedida
            win.mezclaPedida = ""
            const mezcla = (Catalog.lee(Historia.mezclasJson).lista || []).find(m => m.id === id)
            if (mezcla)
                Library.openLista(JSON.stringify(Catalog.detalleDeMezcla(mezcla)))
            else
                win.avisa(Theme.t("Ahora mismo no hay canciones para esa mezcla"), "historia", true)
        }
    }
    // `cual`: su sitio en `Catalog.filasInicio`.
    function hazConFila(cual, que) {
        const fila = Catalog.filasInicio[cual]
        if (!Catalog.cambiaFila(cual, que))
            avisa(Theme.t("El orden guardado de Inicio no se puede leer: no se cambia nada."), "inicio", true)
        else if (que === "oculta")
            toastStack.show(Theme.t("Fila oculta: está en Opciones › Pantallas"), "inicio", false, Theme.t("Deshacer"),
                            () => Catalog.cambiaFila(Catalog.filasInicio.findIndex(f => f.oculta && f.titulo === fila.titulo), "muestra"))
    }
    function menuDeFila(zona, donde) {
        const vistas = Catalog.filasInicio.map((f, i) => i).filter(i => !Catalog.filasInicio[i].oculta), cual = vistas[zona]
        if (cual === undefined)
            return
        const opciones = []
        if (zona > 0)
            opciones.push({ id: "sube", label: Theme.t("Subir"), icon: Theme.iconUp })
        if (zona < vistas.length - 1)
            opciones.push({ id: "baja", label: Theme.t("Bajar"), icon: Theme.iconDown })
        if (vistas.length > 1)
            opciones.push({ id: "oculta", label: Theme.t("Ocultar"), icon: Theme.iconClose })
        if (opciones.length)
            openMenu({ kind: "elige", title: Catalog.filasInicio[cual].titulo, opciones: opciones, elige: id => hazConFila(cual, id) }, donde)
    }

    // ---- Listas que se hacen solas (`Mias`, `Reglas`) ----
    // Calcula la lista `id` para abrirla, ponerla, añadirla o guardarla: sigue en `onListaHecha`.
    function calcula(id, para) {
        const lista = Catalog.listas.find(l => l.id === id)
        if (lista)
            Historia.loadLista(JSON.stringify(lista), para)
    }
    function haceConRegla(id, que) {
        const lista = Catalog.listas.find(l => l.id === id)
        if (!lista)
            return
        if (que === "editar")
            hojaReglas.abre(lista)
        else if (que === "borrar") {
            Mias.borrarLista(id)
            avisa(Theme.tf("Lista «{0}» borrada", lista.nombre), "regla", false)
        } else
            calcula(id, que)
    }
    Connections {
        target: Historia
        function onListaHecha(listaJson, pistasJson, total, para) {
            const lista = Catalog.lee(listaJson), pistas = Catalog.parse(pistasJson)
            if (para === "abrir") {
                Library.openLista(JSON.stringify({ title: lista.nombre, subtitle: Reglas.resumen(lista), thumb: pistas.length ? pistas[0].thumb : "",
                                                   kind: "regla", playlistId: "regla:" + lista.id, tracks: pistas }))
                return
            }
            if (!pistas.length) {
                win.avisa(Theme.t("Ninguna canción cumple todo eso ahora"), "regla", true)
                return
            }
            if (para === "play")
                Player.playTracks(pistasJson, 0, false)
            else if (para === "temporal")
                Player.addTracksToTemporal(pistasJson)
            else if (para === "guardar")
                win.guardaMezcla({ titulo: lista.nombre, pistas: pistas })
            else
                Player.enqueueTracks(pistasJson, para === "siguiente")
            if (para === "siguiente" || para === "cola")
                win.avisa(Theme.tf(para === "siguiente" ? "{0} canciones sonarán a continuación" : "{0} canciones añadidas a la cola", pistas.length), "regla", false)
            else if (para === "temporal")
                win.avisa(Theme.tf("{0} canciones añadidas a la lista temporal", pistas.length), "regla", false)
        }
    }

    // La carátula pulsada viaja hasta la grande del detalle y, al cerrarlo, vuelve a su sitio.
    property Item origenDetalle: null
    function vuelaAlDetalle(item, sale) {
        origenDetalle = null
        const hasta = detailView.portada
        if (!Theme.capsule || !sale || !hasta || !detailOpen || Catalog.detalle.thumb !== item.thumb)
            return
        origenDetalle = sale
        viaje.corta()
        detailView.esperaPortada = true
        viaje.volar(item.thumb, sale, hasta, Theme.coverRadius(sale.width), Theme.coverRadius(hasta.width),
                    () => { detailView.esperaPortada = false })
    }
    function vuelveDelDetalle() {
        const hasta = origenDetalle, sale = detailView.portada
        origenDetalle = null
        if (!hasta || !sale || !Catalog.detalle || nowOpen)
            return
        viaje.corta()
        detailView.esperaPortada = true
        hasta.opacity = 0
        viaje.volar(Catalog.detalle.thumb, sale, hasta, Theme.coverRadius(sale.width), Theme.coverRadius(hasta.width),
                    () => { hasta.opacity = 1; detailView.esperaPortada = false })
    }

    // Clic derecho en una canción, álbum o playlist (`point` en coordenadas de la ventana).
    function openMenu(item, point) {
        if (!item)
            return
        // Una canción de la playlist propia abierta se puede quitar de ella.
        const d = Catalog.detalle
        if (item.setVideoId && item.queueIndex === undefined && d && d.propia && d.tracks.some(t => t.setVideoId === item.setVideoId))
            item = Object.assign({ enPlaylist: { id: d.playlistId, titulo: d.title } }, item)
        contextMenu.show(item, point.x, point.y)
    }
    // Una acción de la franja sobre las canciones elegidas.
    function haceConVarias(que, varias) {
        contextMenu.haceConVarias(que, varias)
    }

    // ---- Varias canciones a la vez en «Me gusta» y Descargas ----
    Seleccion {
        id: elegidas
        porCancion: true
        lista: win.section === "megusta" ? Catalog.megustaVista : win.section === "descargas" ? Catalog.descargasVista : []
        origen: win.section === "megusta" || win.section === "descargas" ? win.section : ""
    }
    // ⌘A con «Me gusta» a medias: se eligen todas al llegar la lista entera.
    property bool eligeTodas: false
    function elegirTodas() {
        if (section === "megusta" && Catalog.megustaTodas.length === 0) {
            eligeTodas = true
            Library.loadMegustaTodas()
        } else
            elegidas.todas()
    }
    Connections {
        target: Catalog
        function onMegustaTodasChanged() {
            if (win.eligeTodas && Catalog.megustaTodas.length > 0) {
                win.eligeTodas = false
                Qt.callLater(elegidas.todas)
            }
        }
    }
    readonly property bool enLista: !detailOpen && !nowOpen && !settingsOpen && !escribiendo && (section === "megusta" || section === "descargas")
    Shortcut { sequences: [StandardKey.SelectAll]; enabled: win.enLista; onActivated: win.elegirTodas() }
    Shortcut { sequence: "Escape"; enabled: win.enLista && elegidas.hay; onActivated: elegidas.limpia() }

    // Menú del temporizador de apagado, sobre el botón de la luna.
    function openTimerMenu(boton) {
        openMenu({ kind: "temporizador", title: Theme.t("Temporizador de apagado"), haciaArriba: true }, boton.mapToItem(null, 0, -10))
    }

    // ---- Cerrar la ventana sin parar la música (ADR-35) ----
    // La app sale de verdad (⌘Q, «Salir», apagar el equipo): lo pone `window.cpp` antes de cerrar.
    property bool saliendo: false
    property bool enBandeja: false
    onClosing: close => {
        const suena = Player.playing || Player.loading
        if (saliendo || !suena || AppSettings.opcion("cerrar", AppSettings.revision) === "salir")
            return
        bandejaLoader.active = true
        // En un escritorio sin bandeja no habría cómo volver (en el Mac está además el Dock).
        const hay = bandejaLoader.item !== null && bandejaLoader.item.available
        if (!hay && Qt.platform.os !== "osx") {
            bandejaLoader.active = false
            return
        }
        close.accepted = false
        enBandeja = true
        settingsOpen = false
        hide()
    }
    // Vuelve a enseñar la ventana: desde la bandeja, el Dock o al abrir la app otra vez.
    function despierta() {
        if (miniPlayer.visible) {
            restoreFromMini()
            return
        }
        if (visibility === Window.Minimized)
            showNormal()
        else
            show()
        raise()
        requestActivate()
        enBandeja = false
        // Fuera del aviso del propio icono, que es quien suele llamar aquí.
        Qt.callLater(() => { bandejaLoader.active = win.enBandeja })
    }
    Loader {
        id: bandejaLoader
        active: false
        source: "Bandeja.qml"
        Connections {
            target: bandejaLoader.item
            function onAbrir() { win.despierta() }
            function onSalir() { Qt.quit() }
        }
    }
    Connections {
        target: Qt.application
        // Clic en el Dock: macOS activa la app, que no tiene ninguna ventana a la vista.
        function onStateChanged() {
            if (win.enBandeja && Qt.platform.os === "osx" && Qt.application.state === Qt.ApplicationActive)
                win.despierta()
        }
    }

    // ---- Enlaces de YouTube Music ----
    TextEdit { id: portapapeles; visible: false }
    function copia(texto) {
        portapapeles.text = texto
        portapapeles.selectAll()
        portapapeles.copy()
        portapapeles.text = ""
    }
    // Pegar fuera de un campo de texto abre el enlace copiado.
    function pega() {
        portapapeles.text = ""
        portapapeles.paste()
        const texto = portapapeles.text.trim()
        portapapeles.text = ""
        if (texto !== "")
            abreEnlace(texto)
    }
    function abreEnlace(texto) {
        if (Library.esEnlace(texto))
            avisa(Theme.t("Abriendo el enlace…"), "enlace", false)
        Library.openLink(texto)
    }
    Connections {
        target: Library
        function onNovedadesSinVerChanged() {
            if (win.section === "albumes" && !win.detailOpen)
                Library.verNovedades()
        }
        function onEnlaceListo(json) {
            nowOpen = false
            choose(JSON.parse(json))
        }
        function onPlaylistCambiada(mensaje, error, playlistId, que) {
            if (!error && que === "borrada" && detailOpen && Catalog.detalle.playlistId === playlistId)
                closeDetail()
        }
    }

    // Editar una playlist propia: la hoja saca sus datos del detalle, que se abre si no lo está.
    function editPlaylist(item) {
        if (!detailOpen || Catalog.detalle.playlistId !== item.playlistId)
            choose(item)
        hojaPlaylist.edita(item)
    }

    // ---- Versiones nuevas (ADR-38) ----
    function actualiza() {
        if (AppSettings.updateInstallable)
            AppSettings.instalarActualizacion(Player.playing || Player.loading)
        else
            Qt.openUrlExternally(AppSettings.updateUrl)
    }
    Connections {
        target: AppSettings
        // Ya está puesta: al cerrarse esta, se abre la nueva.
        function onActualizacionLista() { Qt.quit() }
        function onActualizacionFallida(mensaje) { win.avisa(mensaje, "actualizar", true) }
    }
    Timer {
        // Con la app ya tranquila: no compite con la primera canción.
        interval: 20000
        running: true
        onTriggered: {
            AppSettings.limpiarActualizacion()
            if (AppSettings.opcion("actualizar", AppSettings.revision) !== "no")
                AppSettings.comprobarActualizacion(true)
        }
    }
    // Al abrirse por primera vez en otra versión, lo dice.
    function saludaVersion() {
        const antes = AppSettings.opcion("versionVista", AppSettings.revision)
        if (antes === AppSettings.appVersion)
            return
        AppSettings.setOpcion("versionVista", AppSettings.appVersion)
        if (antes !== "")
            avisa(Theme.tf("Actualizada a la versión {0}", AppSettings.appVersion), "actualizar", false)
    }

    Connections {
        target: Player
        function onAviso(mensaje, mal) { win.avisa(mensaje, "calidad", mal) }
    }

    Connections {
        target: AppSettings
        // mpv lleva la ruta de yt-dlp desde que arranca: sin música, se renueva ya.
        function onYtdlpCambiado() {
            if (!Player.playing && !Player.loading)
                Player.restartEngine()
        }
    }

    // Menú de la canción que suena (clic derecho en la carátula de «Sonando»): la pista de la cola,
    // marcada con su índice para que el menú la trate como la actual.
    function openPlayingMenu(point) {
        const track = Catalog.queue[Player.index]
        if (track)
            openMenu(Object.assign({ queueIndex: Player.index }, track), point)
    }

    // Elemento que se precargará si sigue enfocado o bajo el puntero 250 ms (`prefetchTimer`).
    property var prefetchTarget: null
    function hint(item) {
        prefetchTarget = item
        if (item)
            prefetchTimer.restart()
        else
            prefetchTimer.stop()
    }
    function unhint(item) {
        if (prefetchTarget === item) {
            prefetchTimer.stop()
            prefetchTarget = null
        }
    }

    // «Ir al álbum» o «Ver artista» del menú: baja «Sonando» para que se vea el detalle.
    function openRelated(item, que) {
        nowOpen = false
        inspecting = false
        Library.openRelated(JSON.stringify(item), que)
    }

    function closeDetail() {
        inspecting = false
        vuelveDelDetalle()
        Library.closeDetail()
        sectionView.forceActiveFocus()
    }

    function inspect(item) {
        // Una lista con reglas o una mezcla no tienen caja: se abren.
        if (item && (item.kind === "regla" || item.kind === "mezcla")) {
            choose(item)
            return
        }
        // Una categoría de Explorar no es una caja que se pueda girar.
        if (item && item.kind === "zona")
            item = null
        if (item && item.kind !== "song" && item.kind !== "artist")
            Library.openDetail(JSON.stringify(item))
        if (detailOpen || item) {
            inspecting = true
            inspectView.forceActiveFocus()
        }
    }

    // Mini reproductor: la ventana grande se oculta (y libera su memoria gráfica).
    function showMini() {
        miniPlayer.x = win.x + win.width - miniPlayer.width - 24
        miniPlayer.y = win.y + 24
        miniPlayer.show()
        win.hide()
    }

    function restoreFromMini() {
        win.show()
        win.raise()
        win.requestActivate()
        miniPlayer.hide()
    }

    function closeSettings() {
        settingsOpen = false
        sectionView.forceActiveFocus()
    }

    // Lo último que se buscó, para la cabecera de los resultados.
    property string lastQuery: ""

    function search(query) {
        if (query.trim() === "")
            return
        lastQuery = query.trim()
        Library.search(query)
        if (detailOpen)
            closeDetail()
        section = "buscar"
        sectionView.forceActiveFocus()
    }

    // Pide otra vez las secciones: a mano (⌘R, F5 o la pestaña en la que ya estás) o sola, al volver a la app o
    // cambiar de sección si hace media hora que no se piden (`Library.refresca`).
    property bool refrescando: false
    function refresca() {
        if (section === "descargas" || section === "historial" || section === "buscar")
            return
        refrescando = Library.refresca(true) || refrescando
    }
    Connections {
        target: Library
        function onLoadingChanged() {
            if (Library.loading || !win.refrescando)
                return
            win.refrescando = false
            win.avisa(Library.error !== "" ? Library.error : Theme.t("Al día"), "refresco", Library.error !== "")
        }
    }
    onActiveChanged: if (active) Library.refresca(false)

    // Al volver de oculta o minimizada, recrea los iconos (ver `Theme.renderEpoch`).
    property bool wasAway: false
    onVisibilityChanged: state => {
        if (state === Window.Hidden || state === Window.Minimized)
            wasAway = true
        else if (wasAway) {
            wasAway = false
            Theme.renderEpoch++
        }
    }

    width: 1440
    height: 900
    minimumWidth: 1120
    minimumHeight: 720
    visible: true
    color: Theme.ground
    title: Theme.t("Reproductor de música")

    Component.onCompleted: {
        Library.load()
        Descargas.cargar()
        Mias.cargar()
        Plugins.start()
        Player.warmUp()
        Account.verify()
        Qt.callLater(saludaVersion)
        // Depuración: `--minimize ms` minimiza la ventana tras ese tiempo (medir memoria).
        if (arg("--minimize") !== "")
            minimizeTimer.start()
        if (arg("--section") !== "")
            section = arg("--section")
        if (arg("--historia-tab") !== "" || arg("--historia-mes") !== "" || arg("--historia-escala") !== "") {
            section = "historial"
            if (arg("--historia-tab") === "tuano") {
                tuAnoYear = 0
                tuAnoOpen = true
                Historia.loadTuAno(0)
            }
        }
        if (arg("--search") !== "")
            search(arg("--search"))
        // Depuración: `--play ID [--play-title texto] [--play-thumb url]` reproduce esa canción al arrancar.
        if (arg("--play") !== "")
            Player.playItem(JSON.stringify({ kind: "song", videoId: arg("--play"), title: arg("--play-title"), subtitle: "", thumb: arg("--play-thumb") }))
        // Depuración: `--related ID [--related-title texto] [--detail-at y]` abre «Relacionado» de
        // esa canción (como el clic derecho) y, con `--detail-at`, lo baja a los 5 s.
        if (arg("--related") !== "") {
            openRelated({ kind: "song", videoId: arg("--related"), title: arg("--related-title"), subtitle: "" }, "related")
            if (arg("--detail-at") !== "")
                detailScroll.start()
        }
        // Depuración: `--play-index N` (con `--play`) salta a la pista N en cuanto llega la cola
        // (probar que la radio trae más canciones al acercarse al final).
        if (arg("--play-index") !== "")
            playIndexOnce.target = Player
        // Depuración: `--ventana 1120x720` la abre de ese tamaño.
        const medida = arg("--ventana").split("x").map(n => parseInt(n))
        if (medida.length === 2 && medida[0] > 0 && medida[1] > 0) {
            width = medida[0]
            height = medida[1]
        }
        // Depuración: `--enlace url` lo abre como al pegarlo; `--temporizador valor` pone el de apagado
        // (minutos, con decimales, o «cancion»).
        if (arg("--enlace") !== "")
            abreEnlace(arg("--enlace"))
        // `--ritmo velocidad,tono`.
        if (arg("--ritmo") !== "")
            Player.ponRitmo(parseFloat(arg("--ritmo").split(",")[0]), parseInt(arg("--ritmo").split(",")[1]) || 0)
        if (arg("--temporizador") !== "")
            Player.ponerTemporizador(arg("--temporizador"))
        settingsOpen = args.indexOf("--settings") >= 0 || args.indexOf("--settings-end") >= 0
            || args.indexOf("--settings-at") >= 0
        if (arg("--settings-cat") !== "")
            abreOpciones(arg("--settings-cat"))
        // Con un retraso: la hoja recoloca su contenido al hacerse visible.
        if (args.indexOf("--settings-end") >= 0)
            settingsScroll.start()
        if (arg("--settings-at") !== "") {
            settingsScroll.at = parseInt(arg("--settings-at"))
            settingsScroll.start()
        }
        if (!settingsOpen && !tuAnoOpen)
            sectionView.forceActiveFocus()
    }

    Timer {
        id: minimizeTimer
        interval: parseInt(win.arg("--minimize"))
        onTriggered: {
            if (win.args.indexOf("--mini") >= 0)
                win.showMini()
            else if (win.args.indexOf("--hide") >= 0)
                win.hide()
            else
                win.showMinimized()
            if (win.arg("--restore") !== "")
                restoreTimer.start()
        }
    }

    // Depuración: `--restore ms` vuelve a la ventana grande tras minimizar u ocultar.
    Timer {
        id: restoreTimer
        interval: parseInt(win.arg("--restore"))
        onTriggered: win.args.indexOf("--mini") >= 0 ? win.restoreFromMini() : win.showNormal()
    }

    // Depuración: `--filtro texto` lo escribe a los 3 s en la franja que haya a la vista; `--cerrar ms`
    // cierra la ventana, como su botón, y `--despierta ms` la vuelve a enseñar después.
    Timer {
        interval: 3000
        running: win.arg("--filtro") !== ""
        onTriggered: win.detailOpen ? detailView.filtra(win.arg("--filtro")) : franja.escribe(win.arg("--filtro"))
    }
    Timer {
        interval: parseInt(win.arg("--cerrar")) || 0
        running: win.arg("--cerrar") !== ""
        onTriggered: {
            win.close()
            console.log("cerrada: visible", win.visible, "| bandeja", bandejaLoader.item !== null && bandejaLoader.item.available)
            if (win.arg("--despierta") !== "")
                vuelve.start()
        }
    }
    Timer {
        id: vuelve
        interval: parseInt(win.arg("--despierta")) || 0
        onTriggered: win.despierta()
    }

    // Depuración: `--set clave valor` cambia esa opción al segundo de arrancar, como en Opciones
    // (comprobar que se aplica sin reiniciar). `--set-vista vista` hace lo mismo con la vista de
    // la sección y `--set-skin id` con la skin.
    Timer {
        interval: 1000
        running: win.arg("--set") !== "" || win.arg("--set-vista") !== "" || win.arg("--set-skin") !== ""
        onTriggered: {
            const at = win.args.indexOf("--set")
            if (at >= 0 && at + 2 < win.args.length)
                AppSettings.setOpcion(win.args[at + 1], win.args[at + 2])
            if (win.arg("--set-vista") !== "")
                AppSettings.setVista(win.section, win.arg("--set-vista"))
            if (win.arg("--set-skin") !== "")
                AppSettings.elegirSkin(win.arg("--set-skin"))
        }
    }

    Timer {
        interval: win.arg("--delay") !== "" ? parseInt(win.arg("--delay")) : 1500
        running: win.arg("--shot") !== ""
        onTriggered: {
            console.log("estado:", Player.title, "|", Player.artist, "| pos", Player.position.toFixed(1),
                        "| dur", Player.duration, "| cargando", Player.loading, "| sonando", Player.playing,
                        "| error", Player.error, "| tinte", playingProbe.tint, "| letra", Catalog.lyrics.length, "| cola", Catalog.parse(Player.queue).length, "| calidad", Player.calidad,
                        "| volumen", Player.mudo ? "mudo" : Math.round(Player.volume), "| apagado", Player.temporizador || "no",
                        "| nivel", Player.nivel.toFixed(2), "| zen", nowPlayingView.zen ? (nowPlayingView.breathing ? "respira" : "quieto") : "no")
            console.log("opciones: clic", Theme.singleClick ? "uno" : "doble", "| esquinas", Theme.roundCovers ? "redondeadas" : "cuadradas",
                        "| barra", Theme.barStyle, "| vista", win.view, "| panel", win.panelLeft ? "izquierda" : "derecha",
                        "| movimiento", Theme.reducedMotion ? "reducido" : "normal",
                        "| rioFlujo", Theme.rioContinuousFlow ? "continuo" : "no")
            const target = miniPlayer.visible ? miniPlayer.contentItem : win.contentItem
            target.grabToImage(result => {
                result.saveToFile(win.arg("--shot"))
                Qt.quit()
            })
        }
    }

    // Escribiendo en el buscador: los atajos de una letra no cuentan.
    readonly property bool escribiendo: searchField.editing || paletaLoader.active || hojaPlaylist.abierta || hojaEtiquetas.abierta || hojaMezcla.abierta || hojaReglas.abierta || hojaRitmo.abierta || hojaSonido.abierta || ficha.abierta || franja.editing || detailView.filtrando
    Shortcut { sequence: "Space"; enabled: !win.settingsOpen && !ajustesAqui.abierto && !win.escribiendo && !win.historiaEditing && !win.tuAnoOpen && !(win.activeFocusItem && win.activeFocusItem.hasOwnProperty("cursorPosition")); onActivated: Player.toggle() }
    Shortcut { sequence: "M"; enabled: !win.settingsOpen && !ajustesAqui.abierto && !win.escribiendo && !win.historiaEditing && !win.tuAnoOpen; onActivated: win.showMini() }
    Shortcut { sequence: "Shift+M"; enabled: !win.settingsOpen && !ajustesAqui.abierto && !win.escribiendo && !win.historiaEditing; onActivated: Player.alternarMudo() }
    Shortcut {
        sequences: [StandardKey.Paste]
        enabled: !win.settingsOpen && !win.escribiendo && !win.historiaEditing && !win.tuAnoOpen && !(win.activeFocusItem && win.activeFocusItem.hasOwnProperty("cursorPosition"))
        onActivated: win.pega()
    }
    // El menú del clic derecho, con el teclado: el de lo elegido.
    Shortcut {
        sequences: ["Menu", "Shift+F10"]
        enabled: !win.settingsOpen && !win.escribiendo && !win.historiaEditing && !win.tuAnoOpen && !contextMenu.opened
        onActivated: {
            if (win.nowOpen)
                win.openPlayingMenu(Qt.point(win.width / 2, win.height / 3))
            else if (win.detailOpen)
                detailView.menuDeLaElegida()
            else if (win.section !== "historial" && sectionView.currentItem)
                win.openMenu(sectionView.currentItem, Qt.point(win.width / 2, win.height / 3))
        }
    }
    Shortcut { sequence: "Ctrl+Shift+F"; enabled: !win.settingsOpen && !win.nowOpen; onActivated: win.detailOpen ? detailView.edita() : cabecera.visible && cabecera.conFranja && franja.edita() }
    Shortcut { sequence: "I"; enabled: !win.settingsOpen && !win.detailOpen && !win.escribiendo && win.section !== "historial" && !win.tuAnoOpen; onActivated: win.inspect(sectionView.currentItem) }
    Shortcut { sequences: [StandardKey.Find]; enabled: !win.settingsOpen && !win.tuAnoOpen; onActivated: searchField.edit() }
    Shortcut { sequences: [StandardKey.Refresh]; enabled: !win.settingsOpen && !win.tuAnoOpen; onActivated: win.refresca() }
    Shortcut { sequences: [StandardKey.Preferences]; onActivated: win.settingsOpen = true }
    Shortcut { sequence: "Escape"; enabled: win.settingsOpen; onActivated: settingsSheet.handleEscape() }
    Shortcut { sequence: "Escape"; enabled: win.capsula !== null && win.capsula.cola && !win.settingsOpen && !ajustesAqui.abierto && !win.nowOpen; onActivated: win.capsula.cola = false }
    Shortcut { sequence: "Escape"; enabled: win.tuAnoOpen && !win.settingsOpen; onActivated: win.tuAnoOpen = false }
    // En Zen, Esc sale primero de Zen; la siguiente pulsación cierra «Sonando».
    Shortcut {
        sequence: "Escape"
        enabled: win.nowOpen && !win.settingsOpen && !win.tuAnoOpen
        onActivated: {
            if (nowPlayingView.zen)
                nowPlayingView.zen = false
            else
                win.nowOpen = false
        }
    }

    // Sondas de color para el modo ambiente; quedan tapadas por el fondo.
    TintProbe {
        id: stageProbe
        thumb: win.detailOpen ? Catalog.detalle.thumb : sectionView.focusedThumb
    }

    TintProbe {
        id: playingProbe
        thumb: Player.thumb
    }

    // Escenario: fondo ambiente y contenido de la sección. Es la capa que desenfocan los vidrios.
    // Con «Sonando» arriba del todo queda tapado entero y no se pinta (los vidrios que lo
    // desenfocan, como Opciones, lo siguen capturando aunque esté oculto). Al volver, la sección
    // recupera el foco del teclado, que pierde al ocultarse.
    Item {
        id: stage
        anchors.fill: parent
        visible: !nowPlayingView.covering && !tuAnoView.covering
        onVisibleChanged: {
            if (visible && !win.settingsOpen && !win.detailOpen && !win.inspecting && !searchField.editing)
                sectionView.forceActiveFocus()
        }

        // Fondo aislado del escenario (modo ambiente + imagen de la skin): `PlayerBar` captura solo
        // esta capa para que animar el Río Cromático u otras vistas no fuerce a recalcular el
        // desenfoque de vidrio de la barra a cada fotograma.
        Item {
            id: stageBackdrop
            anchors.fill: parent

            Ambient {
                anchors.fill: parent
                intensity: Theme.ambient
                stageTint: stageProbe.tint
                playingTint: playingProbe.tint
                // Adonde va el escenario: el foco ya llega con su propia animación.
                stageCenter: win.width / 2 + (win.panelPuesto ? (win.panelLeft ? 0.5 : -0.5) * win.panelRoom : 0)
                playingCenter: win.panelShown * (win.panelX + win.panelWidth / 2) + (1 - win.panelShown) * win.width * 0.9
                // Con «Sonando» abierta se mueve el suyo; este, tapado, se queda quieto.
                moving: Theme.ambientMotion === "siempre" && !win.nowOpen
                thumb: stageProbe.thumb
                // Detrás de las carátulas de la sección: más oscuro que en «Sonando».
                fluidDarken: 0.5
            }

            // Fondo de imagen de la skin (si lo trae), sobre el modo ambiente. Se decodifica al
            // tamaño de la ventana, no al de la imagen original, en escalones de 256 px: al
            // redimensionar la ventana no se vuelve a decodificar a cada píxel.
            Image {
                readonly property int step: 256
                anchors.fill: parent
                visible: Theme.backdrop !== ""
                source: Theme.backdrop
                sourceSize: Qt.size(Math.ceil(win.width * Screen.devicePixelRatio / step) * step,
                                    Math.ceil(win.height * Screen.devicePixelRatio / step) * step)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                opacity: Theme.backdropOpacity

                Rectangle {
                    anchors.fill: parent
                    visible: Theme.backdropVeil > 0
                    color: Theme.ground
                    opacity: Theme.backdropVeil
                }
            }
        }

        // Contenido de la sección activa: retrocede con profundidad (scale 0.985 + atenuación)
        // mientras `DetailView` emerge por delante y se oculta al llegar a `shown >= 0.999`.
        Item {
            id: stageContent
            anchors.fill: parent
            scale: Theme.reducedMotion ? 1 : 1 - 0.035 * detailView.shown
            opacity: Theme.reducedMotion ? (win.detailOpen ? 0 : 1) : 1 - 0.35 * detailView.shown

        // Decorado (Opciones › Aspecto). Cuando la sección no tiene nada que enseñar (vacía,
        // cargando al arrancar, sin sesión, sin red, búsqueda sin texto o sin resultados), entero
        // en la mitad derecha (o el lado elegido sin mascota), lejos del aviso y de la mascota.
        // Al llegar el contenido se retira: muy tenue detrás de él (zona «fondo») o fuera. Debajo
        // de las carátulas: nunca tapa nada ni recibe clics.
        Decorado {
            id: idleDecor
            readonly property bool idle: sectionView.zonas.length === 0 && !win.detailOpen && win.section !== "historial"
            readonly property string idleZone: win.section === "buscar" ? "busqueda" : "arranque"
            readonly property bool offline: Library.error !== "" && !Library.loading
            readonly property real barTop: win.height - win.bottomReserve
            readonly property string side: idle ? Theme.decorSide : (Theme.decorSide === "centro" ? "derecha" : Theme.decorSide)
            readonly property bool showing: shown > 0.001 && idle
            x: side === "derecha" ? win.stageX + win.stageWidth * 0.56 : win.stageX + Theme.margin
            width: side === "centro" ? win.stageWidth - 2 * Theme.margin : win.stageWidth * 0.44 - Theme.margin
            height: side === "centro" ? Math.max(0, barTop - (emptyState.y + emptyState.height + 24))
                  : Math.min(barTop - 84, (barTop - 84) * Theme.decorHeight * Theme.decorScale)
            y: barTop - height
            align: side === "centro" ? Qt.AlignHCenter : side === "izquierda" ? Qt.AlignLeft : Qt.AlignRight
            zona: idle ? idleZone : "fondo"
            wanted: stage.visible && Theme.decoradoActivoEn(zona)
                    && (idle || win.section !== "historial" && !win.detailOpen && !Theme.decorFondoPaused
                        && !(win.view !== "muro" && Theme.decoradoActivoEn("estanterias")))
            // S12: sin resultados, más tenue. S19: sin red, apagada y serena (nunca roja).
            base: !idle ? Theme.decorFaint
                : offline ? 0.42
                : win.section === "buscar" && win.lastQuery !== "" && !Library.searching ? 0.45 : 1
            cap: idle ? 1 : 0.22
            saturation: idle && offline ? 0.15 : 1
        }

        SectionView {
            id: sectionView
            x: win.stageX
            y: cabecera.conAlgo ? 84 + cabecera.height + 12 : categoryBar.visible ? 84 + categoryBar.height + 8 : searchHeading.visible ? 84 + searchHeading.height + 8 : 84
            width: win.stageWidth
            height: win.height - y - (Theme.capsule ? 0 : win.bottomReserve)
            bottomInset: Theme.capsule ? win.bottomReserve : 0
            section: win.section
            seleccion: elegidas
            view: win.view
            slideDir: win.sectionDir
            focus: win.section !== "historial"
            // Visible durante el retroceso de profundidad al abrir/cerrar detalle; oculta cuando
            // el detalle ya cubre la escena o en Historia.
            visible: detailView.shown < 0.999 && win.section !== "historial"

            onActivated: item => win.choose(item)
            onHinted: (item, on) => on ? win.hint(item) : win.unhint(item)
            onFilaPulsada: (zona, donde) => win.menuDeFila(zona, donde)

            onCurrentItemChanged: {
                win.hint(currentItem)
                if (mascotLoader.item)
                    mascotLoader.item.browsed()
                if ((win.autoplayPending || win.indexPending) && currentItem) {
                    const play = win.autoplayPending
                    win.autoplayPending = false
                    win.indexPending = false
                    // Fuera de este aviso: cambiar el índice dentro de él deja el título sin actualizar.
                    Qt.callLater(() => {
                        if (win.arg("--index") !== "")
                            sectionView.jump(parseInt(win.arg("--index")))
                        if (play)
                            autoplayTimer.start()
                        if (win.arg("--step") !== "")
                            stepTimer.start()
                    })
                }
            }

            // Precarga lo que el usuario deja enfocado o bajo el puntero un momento, para que al
            // elegirlo suene al instante. La espera evita una petición por cada tecla o cada
            // carátula por la que pasa el ratón; si el puntero sale antes, no se pide nada.
            Timer {
                id: prefetchTimer
                interval: 250
                onTriggered: if (win.prefetchTarget) Player.prefetchItem(JSON.stringify(win.prefetchTarget))
            }

            // Depuración: `--step n [--step-delay ms]` mueve la vista n elementos (negativo =
            // izquierda) tras ese tiempo; con `--delay` se captura en mitad del movimiento.
            Timer {
                id: stepTimer
                interval: win.arg("--step-delay") !== "" ? parseInt(win.arg("--step-delay")) : 1500
                onTriggered: sectionView.stepBy(parseInt(win.arg("--step")))
            }

            // Depuración: `--autoplay [--autoplay-delay ms] [--then-next ms]`.
            Timer {
                id: autoplayTimer
                interval: win.arg("--autoplay-delay") !== "" ? parseInt(win.arg("--autoplay-delay")) : 0
                onTriggered: {
                    // `--open` abre el detalle; `--inspect [flip|open|disc]` lo inspecciona.
                    if (win.args.indexOf("--open") >= 0) {
                        win.choose(sectionView.currentItem)
                        if (win.args.indexOf("--shuffle") >= 0)
                            shuffleTimer.start()
                        if (win.arg("--detail-at") !== "")
                            detailScroll.start()
                        return
                    }
                    if (win.args.indexOf("--inspect") >= 0) {
                        win.inspect(sectionView.currentItem)
                        const mode = win.arg("--inspect")
                        Qt.callLater(() => {
                            if (mode === "flip")
                                inspectView.turn()
                            else if (mode === "open")
                                inspectView.toggleOpen()
                            else if (mode === "disc")
                                inspectView.toggleDisc()
                        })
                        return
                    }
                    // `--temporal`: añade a la lista temporal el elemento y abre el menú sobre él.
                    if (win.args.indexOf("--temporal") >= 0) {
                        Player.addToTemporal(JSON.stringify(sectionView.currentItem))
                        win.openMenu(sectionView.currentItem, Qt.point(win.width * 0.35, win.height * 0.45))
                        return
                    }
                    Player.playItem(JSON.stringify(sectionView.currentItem))
                    if (win.arg("--then-next") !== "")
                        nextTimer.start()
                }
            }

            // Depuración: `--open --shuffle` pulsa «Aleatorio» cuando ha cargado el detalle.
            Timer {
                id: shuffleTimer
                interval: 5000
                onTriggered: detailView.play(0, true)
            }

            // Depuración: `--open --detail-at y` baja el detalle `y` píxeles cuando ha cargado.
            Timer {
                id: detailScroll
                interval: 5000
                onTriggered: detailView.scrollTo(parseInt(win.arg("--detail-at")))
            }

            Timer {
                id: nextTimer
                interval: parseInt(win.arg("--then-next"))
                onTriggered: Player.next()
            }

            Behavior on width { NumberAnimation { duration: Theme.animMove; easing.type: Easing.OutCubic } }
        }

        // Historia musical: línea temporal (Río Cromático), recopilaciones mensuales, patrones e hitos.
        ParallelAnimation {
            id: historiaEnterAnim
            NumberAnimation {
                target: historiaLoader
                property: "opacity"
                from: 0
                to: 1
                duration: Theme.animFast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.easeOutCurve
            }
            NumberAnimation {
                target: historiaSlide
                property: "x"
                from: win.sectionDir * Theme.shiftS
                to: 0
                duration: Theme.animFast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.easeOutCurve
            }
        }

        Loader {
            id: historiaLoader
            active: win.historiaVisited || win.section === "historial"
            visible: win.section === "historial" && detailView.shown < 0.999
            x: win.stageX
            y: 84
            width: win.stageWidth
            height: win.height - y - (Theme.capsule ? 0 : win.bottomReserve)
            focus: visible
            transform: Translate { id: historiaSlide; x: 0 }

            Behavior on width { NumberAnimation { duration: Theme.animMove; easing.type: Easing.OutCubic } }

            sourceComponent: HistoriaView {
                bottomInset: Theme.capsule ? win.bottomReserve : 0
                initialTab: {
                    const t = win.arg("--historia-tab")
                    if (win.arg("--historia-mes") !== "")
                        return "meses"
                    if (win.arg("--historia-escala") !== "")
                        return "linea"
                    return ["linea", "canciones", "meses", "patrones", "hitos"].indexOf(t) >= 0 ? t : "hoy"
                }
                initialMes: win.arg("--historia-mes")
                initialEscala: {
                    const e = win.arg("--historia-escala")
                    return e === "ano" || e === "mes" || e === "semana" || e === "dia" ? e : "mes"
                }
                onTuAnoRequested: anio => {
                    win.tuAnoYear = anio
                    win.tuAnoOpen = true
                    Historia.loadTuAno(anio)
                }
                onNotified: (text, id, error) => win.avisa(text, id, error)
                onOpenRelatedRequested: (item, que) => win.openRelated(item, que)
            }
        }

        // Cabecera de los resultados de búsqueda. Las secciones no llevan cabecera (la navegación
        // ya dice dónde estás); la búsqueda sí, porque ninguna pestaña está elegida (ADR-23).
        Text {
            id: searchHeading
            visible: win.section === "buscar" && win.lastQuery !== "" && !win.detailOpen
            x: win.stageX + Theme.margin
            y: 84
            width: win.stageWidth - 2 * Theme.margin
            height: visible ? 36 : 0
            verticalAlignment: Text.AlignVCenter
            text: Theme.tf("Resultados de «{0}»", win.lastQuery)
            color: Theme.text
            font.pixelSize: Theme.fontHeading
            font.weight: Font.Bold
            elide: Text.ElideRight
        }

        // Estado de la sección cuando aún no hay nada que mostrar.
        EmptyState {
            id: emptyState
            readonly property bool needsLogin: Catalog.needsAccount(win.section) && !Account.signedIn
            visible: sectionView.zonas.length === 0 && detailView.shown < 0.999 && win.section !== "historial"
            // Con el decorado al lado, el aviso se aparta un 12 % hacia el otro (S12, S30).
            x: win.stageX + (win.stageWidth - width) / 2
               + (idleDecor.showing && idleDecor.side === "derecha" ? -0.12 * win.stageWidth
                  : idleDecor.showing && idleDecor.side === "izquierda" ? 0.12 * win.stageWidth : 0)
            Behavior on x {
                enabled: !Theme.reducedMotion
                NumberAnimation { duration: Theme.animSheet; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOutCurve }
            }
            y: win.height * 0.36
            width: Math.min(480, win.stageWidth - 2 * Theme.margin)
            icon: needsLogin ? Theme.iconAccount : win.section === "descargas" ? Theme.iconDownload : win.section === "buscar" && !Library.searching ? Theme.iconSearch : ""
            text: needsLogin
                ? Theme.tf("Inicia sesión para ver {0}.", Catalog.ownLabel(win.section))
                : win.section === "playlists" && Catalog.categoria !== "" && Catalog.playlists.length > 0
                ? Theme.tf("«{0}» está vacía. En «Todas», haz clic derecho en una playlist › «Cambiar…» › «Categorías» y marca «{0}».", Catalog.categoria)
                : !Catalog.filtrando && win.section !== "descargas" && (Library.loading || Library.searching) ? Theme.t("Cargando…")
                : !Catalog.filtrando && win.section !== "descargas" && Library.error !== "" ? Library.error
                : Catalog.filtro !== "" ? Theme.tf("Ninguna canción coincide con «{0}».", Catalog.filtro)
                : Catalog.filtroEtiqueta !== "" ? Theme.tf("Ninguna canción de esta lista lleva «{0}».", Catalog.filtroEtiqueta)
                : win.section === "descargas" ? Theme.t("Aún no has descargado nada. Haz clic derecho en una canción, un álbum o una playlist y elige «Descargar».")
                : Theme.t("No hay nada que mostrar aquí.")
            action: needsLogin ? Theme.t("Iniciar sesión") : ""
            actionIcon: Theme.iconAccount
            onTriggered: {
                win.abreOpciones("cuenta")
            }
        }
        } // fin stageContent

        // Velo bajo el detalle: deja ver el modo ambiente pero lo separa del contenido. Cubre toda
        // la ventana (también tras la navegación), sin el corte recto que quedaba bajo ella.
        Rectangle {
            anchors.fill: parent
            opacity: win.detailOpen ? 1 : 0
            visible: opacity > 0.001
            color: Theme.scrim

            Behavior on opacity {
                enabled: !Theme.reducedMotion
                NumberAnimation {
                    duration: win.detailOpen ? Theme.animNormal : Theme.animExit
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.easeOutCurve
                }
            }
        }
    }

    IconButton {
        x: win.stageX + Theme.margin
        y: 20
        icon: Theme.iconSettings
        label: Theme.t("Opciones")
        solid: true
        onClicked: win.settingsOpen = true
    }

    SearchField {
        id: searchField
        x: win.stageX + Theme.margin + Theme.hit + 8
        y: 20
        width: Math.max(120, Math.min(240, nav.x - x - 16))
        boton: Theme.capsule
        onRequested: paletaLoader.active = true
        onSubmitted: query => win.search(query)
        onDismissed: sectionView.forceActiveFocus()
    }

    TopNav {
        id: nav
        x: win.stageX + (win.stageWidth - width) / 2
        y: 16
        current: win.section
        onOtraVez: if (!volviendo) win.refresca()
        // Con algo abierto encima, la pestaña vuelve a la sección: aún no se refresca.
        property bool volviendo: false
        onSelected: section => {
            volviendo = win.detailOpen || win.nowOpen
            // Desde un álbum o playlist abierto, cambiar de sección lo cierra.
            if (win.detailOpen)
                win.closeDetail()
            win.nowOpen = false
            win.section = section
            sectionView.forceActiveFocus()
        }
    }

    // Categorías de playlists (OST, Gym…), bajo la navegación y solo en Playlists.
    CategoryBar {
        id: categoryBar
        x: win.stageX + (win.stageWidth - width) / 2
        y: nav.y + nav.height + 8
        visible: win.section === "playlists" && !win.detailOpen && !win.nowOpen
        onDone: sectionView.forceActiveFocus()
        onPlaylistRequested: hojaPlaylist.crea(null)
        onRuleRequested: hojaReglas.abre(null)
    }

    // Bajo la navegación, en Descargas y «Me gusta»: lo que hay guardado y la franja de filtrar y ordenar.
    Row {
        id: cabecera
        readonly property bool enDescargas: win.section === "descargas"
        readonly property bool conBarra: enDescargas && (Catalog.descargas.length > 0 || Catalog.colaDescargas.length > 0 || Catalog.oidas.length > 0)
        readonly property bool conFranja: enDescargas ? Catalog.descargas.length + Catalog.oidas.length > 1
                                                      : win.section === "megusta" && Account.signedIn && Catalog.megusta.length > 0
        readonly property bool conAlgo: conBarra || conFranja
        x: win.stageX + (win.stageWidth - width) / 2
        y: nav.y + nav.height + 8
        spacing: 12
        visible: conAlgo && !win.detailOpen && !win.nowOpen

        DescargasBar {
            id: descargasBar
            ancho: win.stageWidth - 2 * Theme.margin - (cabecera.conFranja ? 332 : 0)
            visible: cabecera.conBarra
        }
        FranjaFiltro {
            id: franja
            visible: cabecera.conFranja
            width: Math.max(320, Math.min(460, win.stageWidth - 2 * Theme.margin - (cabecera.conBarra ? descargasBar.width + 12 : 0)))
            clave: cabecera.enDescargas || win.section === "megusta" ? win.section : ""
            deSerie: Theme.t("Más recientes")
            seleccion: elegidas
            total: cabecera.enDescargas ? Catalog.descargas.length + Catalog.oidas.length : Catalog.megustaTodas.length
            visibles: cabecera.enDescargas ? Catalog.descargasVista.length + Catalog.oidasVista.length : Catalog.megustaVista.length
            cargando: !cabecera.enDescargas && Library.megustaLoading
            onPreparar: if (win.section === "megusta") Library.loadMegustaTodas()
            onDone: sectionView.forceActiveFocus()
        }
        Binding { target: Catalog; property: "filtro"; value: cabecera.conFranja ? franja.texto.trim() : "" }
        Binding { target: Catalog; property: "filtroEtiqueta"; value: cabecera.conFranja ? franja.conEtiqueta : "" }
    }

    // Lo guardado al oírlo solo se lee con la sección a la vista: pueden ser cientos.
    readonly property bool mirandoOidas: section === "descargas"
    onMirandoOidasChanged: Descargas.mirarOidas(mirandoOidas)

    // ---- La cola: guardarla y vaciarla (`QueueList` y el menú) ----
    function guardaCola() {
        if (!Account.signedIn) {
            avisa(Theme.t("Hace falta iniciar sesión para crear una playlist."), "playlist", true)
            return
        }
        hojaPlaylist.crea({ title: Theme.tf("{0} canciones", Catalog.queue.length), pistas: Catalog.queue })
    }
    function vaciaCola() {
        Player.vaciarCola()
        toastStack.show(Theme.t("Cola vaciada"), "cola", false, Theme.t("Deshacer"), () => Player.deshacerVaciado())
    }
    Connections {
        target: AppSettings
        function onCopiaHecha(mensaje, error, cambiados, traida) {
            // Pueden haber llegado etiquetas y listas (o haberse quitado).
            Mias.cargar()
            if (cambiados)
                Player.applyEffects()
            if (cambiados && traida)
                toastStack.show(mensaje, "copia", false, Theme.t("Deshacer"), () => AppSettings.deshacerCopia())
            else
                toastStack.show(mensaje, "copia", error)
        }
    }

    // «Descargar» del menú: la carátula vuela a su pestaña.
    function descarga(item, desde) {
        const pestana = nav.boton("descargas")
        if (Theme.capsule && pestana && item.thumb && nav.visible && !nowOpen)
            viaje.volar(item.thumb, Qt.rect(desde.x - 60, desde.y - 60, 120, 120), pestana, Theme.radiusM, pestana.height / 2)
        Descargas.descargar(JSON.stringify(item))
    }
    Connections {
        target: Descargas
        function onAviso(mensaje, error) { win.avisa(mensaje, "descargas", error) }
    }

    // Cambiar la portada de una playlist: se elige una imagen, se comprueba su tamaño (YouTube
    // pide al menos 360×360) y se sube a la cuenta. El selector solo existe mientras se usa.
    property var coverTarget: null

    function changeCover(item) {
        coverTarget = item
        coverDialogLoader.active = true
        coverDialogLoader.item.open()
    }

    Loader {
        id: coverDialogLoader
        active: false
        sourceComponent: FileDialog {
            title: Theme.tf("Portada de «{0}»", win.coverTarget ? win.coverTarget.title : "")
            nameFilters: [Theme.t("Imágenes (*.jpg *.jpeg *.png)")]
            onAccepted: coverCheck.source = selectedFile
            onRejected: coverDialogLoader.active = false
        }
    }

    // Solo mide la imagen elegida (no se dibuja).
    Image {
        id: coverCheck
        visible: false
        asynchronous: true
        onStatusChanged: {
            if (status === Image.Null || status === Image.Loading)
                return
            const file = source
            const target = win.coverTarget
            const small = status === Image.Ready && Math.min(implicitWidth, implicitHeight) < 360
            source = ""
            coverDialogLoader.active = false
            if (!target)
                return
            if (status === Image.Error)
                win.avisa(Theme.t("No se pudo abrir la imagen."), "portada", true)
            else if (small)
                win.avisa(Theme.t("La imagen es pequeña: YouTube pide al menos 360 × 360 píxeles."), "portada", true)
            else {
                win.avisa(Theme.tf("Subiendo la portada de «{0}»…", target.title), "portada", false)
                win.coverFiles[target.playlistId] = file.toString()
                Library.setPlaylistCover(target.playlistId, file.toString())
            }
        }
    }
    property var coverFiles: ({})

    Connections {
        target: Library
        function onPortadaLista(playlistId, error) {
            if (error === "") {
                Catalog.setPortada(playlistId, win.coverFiles[playlistId])
                win.avisa(Theme.t("Portada cambiada en tu cuenta de YouTube Music"), "portada", false)
            } else {
                win.avisa(error, "portada", true)
            }
        }
    }

    // Cuenta: abre las opciones en «Cuenta»; relleno cuando hay sesión.
    IconButton {
        id: accountButton
        x: win.stageX + win.stageWidth - Theme.margin - width
        y: 20
        icon: Theme.iconAccount
        label: Account.signedIn ? Theme.tf("Cuenta: {0}", Account.name) : Theme.t("Iniciar sesión")
        solid: true
        active: Account.signedIn
        onClicked: win.abreOpciones("cuenta")

        Behavior on x { NumberAnimation { duration: Theme.animMove; easing.type: Easing.OutCubic } }
    }

    Connections {
        target: Plugins
        function onMediaOnChanged() { Player.applyMediaControls() }
        // Explorar muestra las recomendaciones del usuario de ListenBrainz conectado.
        function onListenbrainzUserChanged() { Library.load() }
    }

    // Al iniciar o cerrar sesión cambia todo el contenido y las cookies de yt-dlp.
    Connections {
        target: Account
        function onSignedInChanged() {
            Player.restartEngine()
            Library.load()
        }
    }

    Connections {
        target: Historia
        function onTracksReady(titulo, tracksJson) {
            Player.playTracks(tracksJson, 0, false)
            win.avisa(titulo !== "" ? Theme.tf("Reproduciendo «{0}»", titulo) : Theme.t("Reproduciendo selección de Historia"), "historia", false)
        }
        function onAviso(mensaje, esError) {
            win.avisa(mensaje, "historia", esError)
        }
    }

    NowPlayingPanel {
        id: panel
        tint: Theme.glow(playingProbe.tint)
        // Depuración: `--tab temporal` abre esa pestaña.
        tab: win.arg("--tab") !== "" ? win.arg("--tab") : "letra"
        x: win.panelX
        y: Theme.gap
        width: win.panelWidth
        height: win.height - win.bottomReserve - Theme.gap
        opacity: Math.min(1, win.panelShown * 3)
        // Tapado por «Sonando» tampoco se pinta (con su letra en marcha costaba tanto como la de
        // «Sonando»).
        visible: opacity > 0 && !nowPlayingView.covering && !tuAnoView.covering
    }

    NowPlayingView {
        id: nowPlayingView
        anchors.fill: parent
        z: 5
        open: win.nowOpen
        tint: playingProbe.tint
        side: win.lyricsOn
        sentido: win.capsula ? win.capsula.sentido : 1
        bottomInset: win.bottomReserve
        onCloseRequested: win.nowOpen = false
        // Depuración: `--zen` arranca con «Sonando» abierta en modo Zen.
        Component.onCompleted: {
            if (win.args.indexOf("--zen") >= 0) {
                win.nowOpen = true
                zen = true
            }
        }
    }

    // Modo Zen: la barra y la mascota se apagan con él (solo queda la carátula).
    readonly property real zenChrome: 1 - nowPlayingView.zenShown

    // Mascota (Opciones › Aspecto › Mascota), asomada sobre el borde izquierdo de la barra. Con las
    // opciones abiertas se pasa a la esquina inferior izquierda de su panel, bajo las
    // categorías (la misma mascota: no pierde lo que estaba haciendo). Sobre la barra, la capa
    // recorta por el borde de esta: cuando se agacha para no tapar el contenido
    // (`mascotaContenido`), lo de abajo queda «detrás» de la barra.
    Item {
        id: mascotLayer
        z: win.settingsOpen ? 11 : 6
        width: win.width
        height: win.settingsOpen || Theme.capsule ? win.height : playerBar.y
        clip: !win.settingsOpen
        opacity: win.zenChrome
        visible: opacity > 0.01

        Loader {
            id: mascotLoader
            active: Theme.mascotOn
            x: win.settingsOpen ? settingsSheet.panel.x + 28 : win.capsula ? win.capsula.cuerpo.x - width - 6 : playerBar.x + 18
            y: win.settingsOpen ? settingsSheet.panel.y + settingsSheet.panel.height - height : Theme.capsule ? win.height - height - 6 : playerBar.y - height
            sourceComponent: Mascot {
                id: mascota
                alwaysUp: win.settingsOpen
                factor: Theme.capsule && !win.settingsOpen ? 0.62 : 1
                // Con la cápsula mira hacia el ratón (solo cambia al cruzar de lado).
                mira: Theme.capsule && !win.settingsOpen && win.ratonIzquierda ? -1 : 1
                Connections {
                    target: Onda
                    enabled: Theme.capsule
                    function onVueltaChanged() { mascota.salta() }
                }
            }
        }
    }

    // La mascota cuenta por qué suena una canción que ha metido el DJ, mientras tiene su pose. No si nadie la ve ni
    // donde taparía algo que se está leyendo.
    Connections {
        target: Player
        function onPincha(json) {
            const mascota = mascotLoader.item
            if (!mascota || !win.visible || !win.active || win.settingsOpen || win.zenChrome < 1 || win.tuAnoOpen || win.inspecting)
                return
            mascota.react("dj")
            globo.texto = Dj.frase(Catalog.lee(json))
        }
    }
    GloboDj {
        id: globo
        z: mascotLayer.z
        readonly property Item mascota: mascotLoader.item
        readonly property Item barra: win.capsula ? win.capsula.cuerpo : null
        // A la izquierda de la cápsula si cabe; si no, por encima de las dos.
        readonly property real hueco: barra ? barra.x - 20 : 0
        readonly property bool alLado: hueco >= 220
        readonly property real cabeza: mascotLoader.y + (mascota ? mascota.sink : 0)
        readonly property bool estorba: (win.showPanel && win.panelLeft && !win.nowOpen) || (!alLado && win.capsula !== null && win.capsula.cola)
        maximo: alLado ? Math.min(300, hueco) : 300
        x: alLado ? Math.max(8, Math.min(mascotLoader.x, barra.x - 12 - width)) : Math.max(8, mascotLoader.x)
        y: Math.min(cabeza, alLado || !barra ? win.height : barra.y) - height - 10
        pico: mascotLoader.x + mascotLoader.width / 2 - x
        dentro: mascota !== null && mascota.flash === "dj" && texto !== "" && !estorba && !win.settingsOpen && win.zenChrome === 1
    }

    // Botones de la barra de tareas de Windows (`src/barra_tareas.rs`), con su «Me gusta» al día.
    Loader {
        active: Qt.platform.os === "windows"
        sourceComponent: MeGusta {
            id: gustarBarra
            // Todo lo que cambia un botón: con cualquiera, se dicen otra vez.
            readonly property var estado: [Player.title, Player.playing, liked, Account.signedIn, Catalog.currentVideoId, Theme.lang, win.visible]
            onEstadoChanged: Player.barraDeTareas(liked, Account.signedIn && Catalog.currentVideoId !== "")
            Component.onCompleted: Player.barraDeTareas(liked, Account.signedIn && Catalog.currentVideoId !== "")
            Connections {
                target: Player
                function onGustarPedido() { gustarBarra.like() }
            }
        }
    }

    // Mide, de una en una, el color de las carátulas que aún no lo tienen guardado.
    TintProbe {
        x: -width
        thumb: Tintes.pendiente
        onMedido: Tintes.sigue()
    }

    property bool ratonIzquierda: false
    HoverHandler {
        onHoveredChanged: if (!hovered) Camara.mira(0, 0)
        onPointChanged: {
            if (!hovered)
                return
            Camara.mira(point.position.x / win.width - 0.5, point.position.y / win.height - 0.5)
            if (!Theme.capsule || !Theme.mascotOn)
                return
            const lado = point.position.x < mascotLoader.x + mascotLoader.width / 2 - (win.ratonIzquierda ? -30 : 30)
            if (lado !== win.ratonIzquierda)
                win.ratonIzquierda = lado
        }
    }

    // Lo que pasa bajo la cápsula se apaga hacia el borde de la ventana, sin un corte.
    Rectangle {
        z: 4
        visible: Theme.capsule && !nowPlayingView.covering
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 200
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.rgba(Theme.ground.r, Theme.ground.g, Theme.ground.b, 0) }
            GradientStop { position: 0.55; color: Qt.rgba(Theme.ground.r, Theme.ground.g, Theme.ground.b, 0.66) }
            GradientStop { position: 1; color: Qt.rgba(Theme.ground.r, Theme.ground.g, Theme.ground.b, 0.92) }
        }
    }

    Loader {
        id: capsulaLoader
        z: 6
        anchors.fill: parent
        active: Theme.capsule
        opacity: win.zenChrome
        visible: opacity > 0.01
        sourceComponent: Capsula {
            tint: playingProbe.tint
            lyricsOn: win.showPanel || win.nowOpen && win.lyricsOn
            sonando: win.nowOpen
            // Depuración: `--cola` arranca con la cola abierta.
            Component.onCompleted: cola = win.args.indexOf("--cola") >= 0
            onExpandRequested: win.nowOpen = !win.nowOpen
            colaVista: win.lyricsOn && nowPlayingView.shownTab === "cola"
            onColaRequested: {
                const quitar = colaVista
                nowPlayingView.tab = "cola"
                win.lyricsOn = !quitar
            }
            onLyricsToggled: {
                // En «Sonando», de la cola se pasa a la letra; si ya está la letra, se quita.
                if (win.nowOpen && colaVista && nowPlayingView.hasLyrics) {
                    nowPlayingView.tab = "letra"
                    return
                }
                win.alternaLetra()
            }
            onMiniRequested: win.showMini()
        }
    }

    // Las carátulas que viajan, por encima de todo salvo avisos y opciones.
    Viaje {
        id: viaje
        z: 8
        anchors.fill: parent
    }

    PlayerBar {
        id: playerBar
        z: 6

        width: win.width - 2 * Theme.gap
        height: win.barHeight
        x: (win.width - width) / 2
        y: win.height - height - Theme.gap
        opacity: win.zenChrome
        visible: opacity > 0.01 && !Theme.capsule
        // Captura solo el fondo aislado (`stageBackdrop`) para que el flujo continuo del Río
        // Cromático no obligue a recalcular el desenfoque de vidrio de la barra.
        backdrop: win.nowOpen ? nowPlayingView.backdrop : stageBackdrop
        tint: playingProbe.tint
        lyricsOn: win.showPanel || win.nowOpen && win.lyricsOn
        onExpandRequested: win.nowOpen = !win.nowOpen
        onLyricsToggled: win.alternaLetra()
        onMiniRequested: win.showMini()
    }

    DetailView {
        id: detailView
        x: win.stageX
        y: 84
        width: win.stageWidth
        height: win.height - y - (Theme.capsule ? 0 : win.bottomReserve)
        bottomInset: Theme.capsule ? win.bottomReserve : 0
        open: win.detailOpen && !win.inspecting
        suppressed: nowPlayingView.covering
        focus: open && !suppressed
        onClosed: win.closeDetail()
        onInspect: win.inspect(null)
        onEditRequested: Catalog.detalle.kind === "regla" ? win.haceConRegla(Catalog.detalle.playlistId.slice(6), "editar") : win.editPlaylist({ kind: "playlist", title: Catalog.detalle.title, playlistId: Catalog.detalle.playlistId })
        onOpened: item => win.choose(item)
        tint: stageProbe.tint
    }

    InspectView {
        id: inspectView
        anchors.fill: parent
        z: 7
        visible: win.inspecting
        backdrop: stage
        onClosed: {
            win.inspecting = false
            detailView.forceActiveFocus()
        }
    }

    TuAnoView {
        id: tuAnoView
        anchors.fill: parent
        z: 8
        open: win.tuAnoOpen
        anio: win.tuAnoYear
        focus: open
        onCloseRequested: win.tuAnoOpen = false
        onPlaylistRequested: (varias, titulo) => {
            win.tuAnoOpen = false
            hojaPlaylist.crea(varias, titulo)
        }
        // Depuración: `--parada n` va a esa.
        onParadasChanged: if (win.arg("--parada") !== "" && paradas.length) { sigue = false; Qt.callLater(ve, parseInt(win.arg("--parada"))) }
    }

    MiniPlayer {
        id: miniPlayer
        visible: false
        onRestore: win.restoreFromMini()
    }

    Loader {
        id: paletaLoader
        z: 9
        anchors.fill: parent
        active: false
        // Depuración: `--paleta texto` la abre con ese texto.
        Component.onCompleted: if (win.args.indexOf("--paleta") >= 0) active = true
        function cierra() {
            active = false
            if (win.detailOpen)
                detailView.forceActiveFocus()
            else if (!win.nowOpen)
                sectionView.forceActiveFocus()
        }
        sourceComponent: Paleta {
            focus: true
            textoInicial: win.arg("--paleta")
            onDismissed: paletaLoader.cierra()
            onLinkRequested: enlace => {
                paletaLoader.cierra()
                win.abreEnlace(enlace)
            }
            onChosen: item => {
                win.nowOpen = false
                win.choose(item)
                paletaLoader.cierra()
            }
            onSubmitted: query => {
                win.nowOpen = false
                paletaLoader.cierra()
                win.search(query)
            }
        }
    }

    ContextMenu {
        id: contextMenu
        anchors.fill: parent
        // Sobre las hojas: las fichas de una frase abren el suyo.
        z: 11
        onMixRequested: nombre => hojaMezcla.abre(nombre)
        onTagsRequested: pistas => hojaEtiquetas.abre(pistas)
        onRuleRequested: (item, que) => win.haceConRegla(item.regla, que)
        backdrop: stage
        onNewCategoryRequested: playlistId => {
            win.section = "playlists"
            categoryBar.create(playlistId)
        }
        onRenameCategoryRequested: name => categoryBar.rename(name)
        onCoverRequested: item => win.changeCover(item)
        onDescargaRequested: (item, desde) => win.descarga(item, desde)
        onRelatedRequested: (item, que) => win.openRelated(item, que)
        onNewPlaylistRequested: item => hojaPlaylist.crea(item)
        onEditPlaylistRequested: item => win.editPlaylist(item)
        onCopyRequested: texto => win.copia(texto)
        onNotified: (text, id, error) => win.avisa(text, id, error)
    }

    AvisoVersion {
        z: 7
        anchors.horizontalCenter: parent.horizontalCenter
        y: win.height - win.bottomReserve - height
        cabe: win.zenChrome > 0.5 && !win.settingsOpen && !win.inspecting && !win.tuAnoOpen && !(win.capsula && win.capsula.cola)
        onActualizar: win.actualiza()
    }

    FichaHistoria {
        id: ficha
        anchors.fill: parent
        z: 9
        // Depuración: `--ficha "artista"` o `--ficha "artista|canción"`.
        Component.onCompleted: {
            const p = win.arg("--ficha").split("|")
            if (p[0] !== "")
                abre(p.length > 1 ? "song" : "artist", { artist: p[0], title: p[1] || "" })
        }
        onClosed: win.nowOpen ? nowPlayingView.forceActiveFocus() : win.detailOpen ? detailView.forceActiveFocus() : win.section === "historial" ? historiaLoader.forceActiveFocus() : sectionView.forceActiveFocus()
    }

    function dejaHoja() {
        nowOpen ? nowPlayingView.forceActiveFocus() : detailOpen ? detailView.forceActiveFocus() : section === "historial" ? historiaLoader.forceActiveFocus() : sectionView.forceActiveFocus()
    }
    HojaEtiquetas {
        id: hojaEtiquetas
        tapada: contextMenu.opened
        anchors.fill: parent
        z: 9
        onClosed: win.dejaHoja()
    }
    HojaMezcla {
        id: hojaMezcla
        tapada: contextMenu.opened
        anchors.fill: parent
        z: 9
        onClosed: win.dejaHoja()
        onLista: pistas => Player.playTracks(pistas, 0, false)
    }
    HojaReglas {
        id: hojaReglas
        tapada: contextMenu.opened
        anchors.fill: parent
        z: 9
        onClosed: win.dejaHoja()
        // Recién creada o cambiada, se abre; borrada, se cierra la que estuviera abierta.
        onGuardada: lista => {
            if (lista)
                win.calcula(lista.id, "abrir")
            else if (win.detailOpen && Catalog.detalle.kind === "regla")
                win.closeDetail()
        }
    }

    function abreRitmo() {
        hojaRitmo.abierta = true
    }
    function abreSonido() {
        hojaSonido.abre()
    }
    Hoja {
        id: hojaRitmo
        titulo: Theme.t("Velocidad y tono")
        ancho: 480
        anchors.fill: parent
        z: 9
        onAbiertaChanged: if (abierta) ritmo.enfoca()
        onClosed: win.dejaHoja()
        Ritmo { id: ritmo; width: parent.width }
    }
    HojaSonido {
        id: hojaSonido
        anchors.fill: parent
        z: 9
        onClosed: win.dejaHoja()
        // Cada paso lleva a su sitio.
        onOpcion: cual => {
            cierra()
            if (cual === "ritmo") {
                win.abreRitmo()
                return
            }
            win.abreOpciones(cual)
        }
    }

    HojaPlaylist {
        id: hojaPlaylist
        anchors.fill: parent
        z: 9
        onClosed: win.detailOpen ? detailView.forceActiveFocus() : sectionView.forceActiveFocus()
        onNotified: (text, id, error) => win.avisa(text, id, error)
    }

    // Qué hace cada botón de icono, al dejar el ratón encima.
    readonly property Rotulo rotulo: rotuloBotones
    Rotulo {
        id: rotuloBotones
        z: 20
        anchors.fill: parent
    }

    // Pila compacta de avisos breves sobre la barra de reproducción (hasta 3 a la vista).
    ToastStack {
        id: toastStack
        z: 12
        anchors.right: parent.right
        anchors.rightMargin: Theme.margin
        anchors.bottom: parent.bottom
        anchors.bottomMargin: win.bottomReserve + 12
        width: Math.min(440, win.width - 2 * Theme.margin)
    }

    // Depuración: `--settings-end` / `--settings-at y` desplazan las opciones ya abiertas.
    Timer {
        id: settingsScroll
        property real at: -1
        interval: 500
        onTriggered: at < 0 ? settingsSheet.scrollToEnd() : settingsSheet.scrollTo(at)
    }

    SettingsSheet {
        id: settingsSheet
        anchors.fill: parent
        z: 10
        open: win.settingsOpen
        focus: win.settingsOpen
        backdrop: stage
        onClosed: win.closeSettings()
    }

    // Los ajustes de «Sonando», de la letra y de Álbumes y Playlists, desde su botón.
    function ajustaAqui(que, boton, sinTapar) {
        ajustesAqui.abre(que, boton, sinTapar)
    }
    // Opciones, en una sección (`Ajustes.secciones`) o en una opción, ya desplegada.
    function abreOpciones(que) {
        settingsSheet.abre(que)
        settingsOpen = true
    }
    AjustesAqui {
        id: ajustesAqui
        anchors.fill: parent
        z: 9
        onTodas: seccion => win.abreOpciones(seccion)
        onCerrado: win.dejaHoja()
    }
    // Arriba a la derecha en Álbumes y Playlists, también con uno abierto.
    IconButton {
        id: ajustesColecciones
        readonly property string abierto: win.detailOpen && Catalog.detalle ? Catalog.detalle.kind || "" : ""
        anchors.right: parent.right
        anchors.rightMargin: win.width - win.stageX - win.stageWidth + Theme.margin
        y: nav.y + nav.height + 12
        visible: !win.nowOpen && (win.detailOpen ? abierto === "album" || abierto === "playlist" : win.section === "albumes" || win.section === "playlists")
        icon: Theme.iconSettings
        iconSize: 18
        foreground: Theme.textMuted
        label: Theme.t("Ajustes de Álbumes y Playlists")
        onClicked: win.ajustaAqui("colecciones", this)
    }
}
