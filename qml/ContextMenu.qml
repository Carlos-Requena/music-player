import QtQuick
import QtQuick.Effects
import app.musicplayer

// Menú contextual (clic derecho) de una canción, álbum o playlist.
// Se abre con `show(item, x, y)`; `item` es una tarjeta del catálogo, una pista de la cola
// (lleva `queueIndex`) o una pestaña de categoría. Arriba, una fila de iconos con lo que más se
// usa (`boton`; su nombre sale en el título al pasar por él) y debajo tres o cuatro líneas: lo demás va
// detrás de una «puerta» («Guardar en…», «Ir a…», «Sonido»), que abre su página. Los avisos breves los
// emite por `notified` hacia `ToastStack` en `Main.qml`.
Item {
    id: root

    property var item: null
    property bool opened: false
    property Item backdrop: null
    // Páginas abiertas, de fuera adentro («Sonido» › «Salida de audio»): «Volver» y Esc cierran la última.
    property var pages: []
    // "" el menú principal, "guardar", "ir", "cambiar", "sonido"…
    readonly property string page: pages.length > 0 ? pages[pages.length - 1] : ""
    // Punto donde se pidió el menú: al cambiar su alto (las entradas se crean después de
    // abrirlo) se vuelve a colocar desde aquí para que no se salga por abajo.
    property point anchorPoint
    // Progreso de entrada/salida (salida más rápida que la entrada).
    property real shown: opened ? 1 : 0
    Behavior on shown {
        enabled: !Theme.reducedMotion
        NumberAnimation {
            duration: root.opened ? Theme.animFast : 100
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.easeOutCurve
        }
    }
    // Origen de transformación en la esquina más cercana al clic.
    readonly property int originCorner: {
        const right = anchorPoint.x > menu.x + menu.width * 0.5
        const bottom = anchorPoint.y > menu.y + menu.height * 0.5
        if (right && bottom)
            return Item.BottomRight
        if (right)
            return Item.TopRight
        if (bottom)
            return Item.BottomLeft
        return Item.TopLeft
    }

    // Lo que el menú pide a la ventana (necesita el selector de archivos o la barra de
    // categorías, que viven allí).
    signal newCategoryRequested(string playlistId)
    signal renameCategoryRequested(string name)
    signal coverRequested(var item)
    // «Ir al álbum», «Ver artista» o «Relacionado» (`que`: "album", "artist" o "related"): la
    // ventana abre el detalle.
    signal relatedRequested(var item, string que)
    // «Descargar»: la carátula vuela a la pestaña Descargas y empieza a bajar.
    signal descargaRequested(var item, point desde)
    // Crear una playlist (con la canción o el álbum del menú dentro) o editar una propia.
    signal newPlaylistRequested(var item)
    signal editPlaylistRequested(var item)
    // «Mezclar con…» de un artista, «Etiquetas…» de unas canciones y lo que se hace con una lista con reglas.
    signal mixRequested(string nombre)
    signal tagsRequested(var pistas)
    signal ruleRequested(var item, string que)
    // «Copiar enlace».
    signal copyRequested(string text)
    // Aviso breve para la pila `ToastStack` de la ventana.
    signal notified(string text, string id, bool error)

    readonly property bool isSong: item !== null && isSongItem(item)
    readonly property bool inQueue: item !== null && item.queueIndex !== undefined
    readonly property bool canSave: Account.signedIn
    // Playlist de la cuenta que se puede cambiar (no «Me gusta» ni las de otras personas).
    readonly property bool ownList: item !== null && item.kind === "playlist" && Catalog.editablePlaylists.some(l => l.playlistId === item.playlistId)

    // «Fijar en Inicio», donde se pueda.
    readonly property var fijar: {
        if (item === null || Catalog.claveAcceso(item) === "")
            return []
        const si = Catalog.estaFijado(item)
        return [{ id: "fijar", label: si ? Theme.t("Quitar de Inicio") : Theme.t("Fijar en Inicio"), icon: Theme.iconPin, checked: si }]
    }

    readonly property var volver: ({ id: "volver", label: Theme.t("Volver"), icon: Theme.iconBack })

    // Una entrada de la fila de iconos.
    function boton(entrada) {
        return Object.assign({ boton: true }, entrada)
    }
    // Una línea que abre la página `id`, con lo que hay `dentro`. Una sola cosa no merece una página.
    function puerta(id, label, icon, dentro, checked) {
        return dentro.length > 1 ? [{ id: "page:" + id, label: label, icon: icon, more: true, checked: checked === true }] : dentro
    }
    // Las playlists donde guardar, detrás de `antes`.
    function donde(antes) {
        const listas = canSave ? [{ id: "nuevaLista", label: Theme.t("Nueva playlist…"), icon: Theme.iconSaveList, linea: antes.length > 0 }] : []
        if (canSave)
            for (const list of Catalog.listasParaGuardar)
                if (list.playlistId !== item.playlistId || isSong || item.kind === "varias")
                    listas.push({ id: "lista:" + list.playlistId, label: list.title, icon: Theme.iconPlus, thumb: list.thumb || "" })
        return antes.concat(listas)
    }

    readonly property var entries: {
        if (item === null)
            return []
        // Pestaña de categoría (clic derecho en la barra de Playlists).
        if (item.kind === "categoria")
            return [
                { id: "renombrar", label: Theme.t("Renombrar"), icon: Theme.iconEdit },
                { id: "borrar", label: Theme.t("Borrar la categoría"), icon: Theme.iconTrash }
            ]
        // Elegir un valor (`opciones`; `elige(id)` avisa): el filtro por etiqueta y las fichas de una frase.
        if (item.kind === "elige")
            return item.opciones.map(o => ({ id: "elige:" + o.id, label: o.label, checked: o.checked === true, icon: o.icon || (o.checked ? Theme.iconCheck : "") }))
        if (item.kind === "artist") {
            const out = [{ id: "abrir", label: Theme.t("Ver artista"), icon: Theme.iconArtist }, { id: "mezclar", label: Theme.t("Mezclar con…"), icon: Theme.iconShuffle },
                         { id: "historiaDe", label: Theme.t("Tu historia con este artista"), icon: Theme.iconWaveform }]
            return (item.abierto ? out.slice(1) : out).concat(fijar, item.browseId ? [{ id: "enlace", label: Theme.t("Copiar enlace"), icon: Theme.iconLink }] : [])
        }
        if (item.kind === "mezcla")
            return [{ id: "abrir", label: Theme.t("Abrir"), icon: Theme.iconAlbum }].concat(item.pistas ? [{ id: "playMezcla", label: Theme.t("Reproducir"), icon: Theme.iconPlay }] : [], fijar)
        if (item.kind === "regla") {
            if (page === "borrarRegla")
                return [volver, { id: "regla:borrar", label: Theme.t("Borrar la lista"), icon: Theme.iconTrash }]
            const guardar = (canSave ? [{ id: "regla:guardar", label: Theme.t("Guardar como playlist…"), icon: Theme.iconSaveList }] : [])
                .concat({ id: "regla:temporal", label: Theme.t("Añadir a la lista temporal"), icon: Theme.iconTemporal }, fijar)
            if (page === "guardar")
                return [volver].concat(guardar)
            return [
                boton({ id: "regla:play", label: Theme.t("Reproducir"), icon: Theme.iconPlay }),
                boton({ id: "regla:siguiente", label: Theme.t("Reproducir a continuación"), icon: Theme.iconPlayNext }),
                boton({ id: "regla:cola", label: Theme.t("Añadir a la cola"), icon: Theme.iconAddQueue }),
                { id: "regla:editar", label: Theme.t("Cambiar las reglas…"), icon: Theme.iconEdit }
            ].concat(puerta("guardar", Theme.t("Guardar en…"), Theme.iconSaveList, guardar),
                     { id: "page:borrarRegla", label: Theme.t("Borrar la lista"), icon: Theme.iconTrash, more: true })
        }
        // Varias canciones elegidas (`Seleccion`).
        if (item.kind === "varias" && page === "confirmarVarias")
            return [{ id: "quitarVarias", icon: Theme.iconTrash,
                      label: item.origen === "playlist" ? Theme.t("Quitar de esta playlist") : item.origen === "megusta" ? Theme.t("Quitar «Me gusta»")
                                                                                             : Theme.t("Borrarlas de este equipo") }]
        if (item.kind === "varias" && page === "") {
            const out = [
                { id: "play", label: Theme.t("Reproducir"), icon: Theme.iconPlay },
                { id: "siguiente", label: Theme.t("Reproducir a continuación"), icon: Theme.iconPlayNext },
                { id: "cola", label: Theme.t("Añadir a la cola"), icon: Theme.iconAddQueue },
                { id: "temporal", label: Theme.t("Añadir a la lista temporal"), icon: Theme.iconTemporal }
            ]
            out.push({ id: "etiquetas", label: Theme.t("Etiquetas…"), icon: Theme.iconTag })
            if (item.origen !== "descargas")
                out.push({ id: "descargar", label: Theme.t("Descargar"), icon: Theme.iconDownload })
            if (canSave)
                out.push({ id: "page:listas", label: Theme.t("Guardar en una playlist"), icon: Theme.iconSaveList, more: true })
            if (item.origen !== "")
                out.push({ id: "page:confirmarVarias", label: item.origen === "descargas" ? Theme.t("Quitar la descarga") : item.origen === "megusta" ? Theme.t("Quitar «Me gusta»") : Theme.t("Quitar de esta playlist"), icon: Theme.iconTrash, more: true })
            return out
        }
        // Menús de un botón: el orden de una lista (`FranjaFiltro`) y el temporizador de apagado.
        if (item.kind === "orden") {
            const ahora = AppSettings.opcion("orden:" + item.clave, AppSettings.revision)
            const campo = ahora[0] === "-" ? ahora.slice(1) : ahora || "lista"
            return [{ id: "lista", label: item.deSerie }].concat(Catalog.ordenes).map(o => ({
                id: "orden:" + o.id, icon: o.id === campo ? Theme.iconCheck : "", checked: o.id === campo,
                label: o.id === campo && ahora !== "" ? Catalog.nombreOrden(ahora, item.deSerie) : o.label
            }))
        }
        if (item.kind === "temporizador")
            return Catalog.temporizadores.filter(t => t.id !== "" || Player.temporizador !== "").map(t => ({
                id: "apagar:" + t.id, label: t.label, checked: t.id !== "" && t.id === Player.temporizador,
                icon: t.id === "" ? Theme.iconClose : t.id === Player.temporizador ? Theme.iconCheck : ""
            }))
        if (page === "listas")
            return [volver].concat(donde([]))
        // Lo del sonido, junto: solo en la que suena (la cápsula y «Sonando»).
        if (page === "sonido")
            return [volver, { id: "page:salidas", label: Theme.t("Salida de audio"), icon: Theme.iconVolume, more: true },
                    { id: "ritmo", label: Theme.t("Velocidad y tono…"), icon: Theme.iconRitmo, checked: Catalog.ritmo !== "" },
                    { id: "sonido", label: Theme.t("Qué le pasa al sonido…"), icon: Theme.iconWaveform }]
        if (page === "salidas")
            return [volver].concat(Catalog.salidas.map(s => ({
                id: "salida:" + s.id, label: Catalog.nombreSalida(s), checked: s.elegida, icon: s.elegida ? Theme.iconCheck : ""
            })))
        if (page === "quitarDescarga")
            return [volver, { id: "borrarDescarga", label: Theme.t("Borrarla de este equipo"), icon: Theme.iconTrash }]
        if (page === "borrarLista")
            return [volver, { id: "borrarLista", label: Theme.t("Borrarla de tu cuenta"), icon: Theme.iconTrash }]
        if (page === "categorias") {
            const out = [volver]
            for (const cat of Catalog.categorias) {
                const inside = cat.ids.indexOf(item.playlistId) >= 0
                out.push({ id: "cat:" + cat.nombre, label: cat.nombre,
                           icon: inside ? Theme.iconCheck : Theme.iconPlus, checked: inside })
            }
            out.push({ id: "nueva", label: Theme.t("Nueva categoría…"), icon: Theme.iconFolder })
            return out
        }

        const suena = inQueue && item.queueIndex === Player.index
        const enlace = item.videoId || item.playlistId || item.browseId ? [{ id: "enlace", label: Theme.t("Copiar enlace"), icon: Theme.iconLink }] : []
        const botones = suena ? [] : [boton({ id: "play", label: Theme.t("Reproducir"), icon: Theme.iconPlay })]
        if (!inQueue) {
            botones.push(boton({ id: "siguiente", label: Theme.t("Reproducir a continuación"), icon: Theme.iconPlayNext }),
                         boton({ id: "cola", label: Theme.t("Añadir a la cola"), icon: Theme.iconAddQueue }))
        } else if (!suena) {
            // Pista de la cola: se reordena o se quita (la que suena se queda).
            if (item.queueIndex !== Player.index + 1)
                botones.push(boton({ id: "subir", label: Theme.t("Reproducir a continuación"), icon: Theme.iconPlayNext }))
            botones.push(boton({ id: "quitar", label: Theme.t("Quitar de la cola"), icon: Theme.iconClose }))
        }

        // Álbum o playlist.
        if (!isSong) {
            const guardar = donde([{ id: "temporal", label: Theme.t("Añadir todo a la lista temporal"), icon: Theme.iconTemporal }].concat(fijar))
            const cambiar = ownList ? [{ id: "editarLista", label: Theme.t("Editar playlist…"), icon: Theme.iconEdit }] : []
            if (Catalog.isOwnPlaylist(item)) {
                const count = Catalog.categorias.filter(c => c.ids.indexOf(item.playlistId) >= 0).length
                cambiar.push({ id: "portada", label: Theme.t("Cambiar portada…"), icon: Theme.iconImage },
                             { id: "page:categorias", label: count ? Theme.t("Categorías") + " · " + count : Theme.t("Categorías"), icon: Theme.iconFolder, more: true })
            }
            if (ownList)
                cambiar.push({ id: "page:borrarLista", label: Theme.t("Borrar la playlist"), icon: Theme.iconTrash, more: true })
            if (page === "guardar")
                return [volver].concat(guardar)
            if (page === "cambiar")
                return [volver].concat(cambiar)
            if (canSave && item.kind === "album" && item.playlistId) {
                const saved = Catalog.isSavedAlbum(item)
                botones.push(boton({ id: "guardarAlbum", label: saved ? Theme.t("Quitar de tu biblioteca") : Theme.t("Guardar álbum en biblioteca"),
                                     icon: saved ? Theme.iconCheck : Theme.iconPlus, checked: saved }))
            }
            if (item.playlistId)
                botones.push(boton({ id: "descargar", label: Theme.t("Descargar todo"), icon: Theme.iconDownload }))
            // «Ver artista» se busca al elegirlo (`Library.openRelated`).
            return botones.concat(puerta("guardar", Theme.t("Guardar en…"), Theme.iconSaveList, guardar),
                                  puerta("cambiar", Theme.t("Cambiar…"), Theme.iconEdit, cambiar),
                                  item.kind === "album" && item.browseId ? [{ id: "artista", label: Theme.t("Ver artista"), icon: Theme.iconArtist }] : [], enlace)
        }

        const guardar = donde([{ id: "temporal", label: Theme.t("Añadir a la lista temporal"), icon: Theme.iconTemporal }]
            .concat(item.videoId ? [{ id: "etiquetas", label: Theme.t("Etiquetas…"), icon: Theme.iconTag }] : [], fijar))
        // Lo que rodea a la canción; «Relacionado» es la pestaña de YouTube Music.
        const ir = (item.videoId ? [{ id: "album", label: Theme.t("Ir al álbum"), icon: Theme.iconAlbum },
                                    { id: "artista", label: Theme.t("Ver artista"), icon: Theme.iconArtist },
                                    { id: "relacionado", label: Theme.t("Relacionado"), icon: Theme.iconRelated }] : [])
            .concat(item.title ? [{ id: "historia", label: Theme.t("Tu historia con ella"), icon: Theme.iconWaveform }] : [])
        if (page === "guardar")
            return [volver].concat(guardar)
        if (page === "ir")
            return [volver].concat(ir)
        const lineas = []
        if (item.videoId) {
            if (canSave) {
                const liked = Catalog.isLiked(Catalog.idMeGusta(item))
                botones.push(boton({ id: "megusta", label: liked ? Theme.t("Quitar «Me gusta»") : Theme.t("Me gusta"), icon: Theme.iconHeart, checked: liked }))
            }
            const rechazada = Catalog.rechazadas[item.videoId] === true
            const nomegusta = { id: "nomegusta", label: rechazada ? Theme.t("Quitar «No me gusta»") : Theme.t("No me gusta"), icon: Theme.iconDislike, checked: rechazada }
            suena ? botones.push(boton(nomegusta)) : lineas.push(nomegusta)
            botones.push(boton(Catalog.descargadas[item.videoId] ? { id: "page:quitarDescarga", label: Theme.t("Quitar la descarga"), icon: Theme.iconDownload, checked: true }
                             : Catalog.pendientes[item.videoId] ? { id: "borrarDescarga", label: Theme.t("Dejar de descargar"), icon: Theme.iconClose }
                             : { id: "descargar", label: Theme.t("Descargar"), icon: Theme.iconDownload }))
        }
        if (item.enPlaylist)
            lineas.push({ id: "quitarDeLista", label: Theme.t("Quitar de esta playlist"), icon: Theme.iconTrash })
        return botones.concat(suena ? enlace.map(boton).concat({ id: "page:sonido", label: Theme.t("Sonido"), icon: Theme.iconVolume, more: true, checked: Catalog.ritmo !== "" }) : [],
                              puerta("guardar", Theme.t("Guardar en…"), Theme.iconSaveList, guardar),
                              puerta("ir", Theme.t("Ir a…"), Theme.iconAlbum, ir), lineas, suena ? [] : enlace)
    }

    // Lo que dice el título mientras se pasa por un botón de la fila.
    property string nombreBoton: ""

    // Quien tenía el foco lo recupera al cerrar un menú de elegir un valor.
    property Item antes: null

    function show(target, px, py) {
        antes = target.kind === "elige" ? root.Window.activeFocusItem : null
        haciaArriba = target.haciaArriba === true
        item = target
        pages = target.pagina ? [target.pagina] : []
        nombreBoton = ""
        opened = true
        anchorPoint = Qt.point(px, py)
        place(px, py)
        menu.forceActiveFocus()
    }

    // El punto es el borde de abajo del menú (los de la cápsula, que está al pie de la ventana).
    property bool haciaArriba: false

    // Coloca el menú junto al punto, sin salirse de la ventana.
    function place(px, py) {
        menu.x = Math.max(8, Math.min(px, width - menu.width - 8))
        menu.y = Math.max(8, Math.min(haciaArriba ? py - menu.height : py, height - menu.height - 8))
    }

    function close() {
        opened = false
        if (antes)
            antes.forceActiveFocus()
        antes = null
    }

    // Con las flechas, de una entrada a otra: `↑ ↓` entre la fila de iconos y las líneas, `← →` por la fila.
    function mueve(dx, dy) {
        const de = repetidor => Array.from({ length: repetidor.count }, (x, i) => repetidor.itemAt(i)).filter(f => f)
        const arriba = de(botonera), abajo = de(filas)
        const enBoton = arriba.findIndex(f => f.activeFocus), enFila = abajo.findIndex(f => f.activeFocus)
        let va = null
        if (enBoton >= 0)
            va = dy > 0 ? abajo[0] : dy < 0 ? null : arriba[Math.max(0, Math.min(arriba.length - 1, enBoton + dx))]
        else if (enFila >= 0)
            va = dy === 0 ? null : enFila + dy < 0 ? arriba[0] : abajo[Math.min(abajo.length - 1, enFila + dy)]
        else
            va = dy < 0 ? abajo[abajo.length - 1] : arriba[0] || abajo[0]
        if (va)
            va.forceActiveFocus()
    }

    function notify(text, id, error) {
        root.notified(text, id || "", !!error)
    }

    function run(action) {
        const target = item
        if (!target)
            return
        // Cambiar de página no cierra el menú.
        if (action.startsWith("page:") || action === "volver") {
            pages = action === "volver" ? pages.slice(0, -1) : pages.concat(action.slice(5))
            nombreBoton = ""
            scroller.contentY = 0
            // La subpágina puede ser más alta: se recoloca para que quepa.
            Qt.callLater(() => root.place(anchorPoint.x, anchorPoint.y))
            menu.forceActiveFocus()
            return
        }
        close()
        if (action.startsWith("elige:")) {
            target.elige(action.slice(6))
            return
        }
        if (action === "ritmo") {
            root.Window.window.abreRitmo()
            return
        }
        if (action === "sonido") {
            root.Window.window.abreSonido()
            return
        }
        if (action === "fijar") {
            const si = !Catalog.estaFijado(target), error = Catalog.fija(target, si)
            notify(error !== "" ? error : si ? Theme.tf("«{0}» fijada en Inicio", target.title) : Theme.tf("«{0}» quitada de Inicio", target.title), "inicio", error !== "")
            return
        }
        if (action === "playMezcla") {
            Player.playTracks(JSON.stringify(target.pistas.filter(p => p.videoId)), 0, false)
            return
        }
        if (action === "etiquetas") {
            root.tagsRequested(target.pistas || [target])
            return
        }
        if (action.startsWith("regla:")) {
            root.ruleRequested(target, action.slice(6))
            return
        }
        if (target.kind === "varias") {
            haceConVarias(action, target)
            return
        }
        if (action.startsWith("orden:")) {
            Catalog.eligeOrden(target.clave, action.slice(6))
        } else if (action === "mezclar") {
            root.mixRequested(target.title)
        } else if (action === "abrir") {
            root.Window.window.choose(target)
        } else if (action === "historiaDe") {
            root.Window.window.abreFicha("artist", { artist: target.title, title: "" })
        } else if (action.startsWith("salida:")) {
            Catalog.eligeSalida(action.slice(7))
            notify(Theme.tf("Suena por: {0}", Catalog.salidaActiva.nombre), "salida")
        } else if (action.startsWith("apagar:")) {
            const valor = action.slice(7)
            Player.ponerTemporizador(valor)
            notify(valor === "" ? Theme.t("Temporizador quitado")
                 : valor === "cancion" ? Theme.t("Se parará al acabar esta canción") : Theme.tf("Se parará en {0} minutos", valor), "temporizador")
        } else if (action === "enlace") {
            const enlace = Library.enlaceDe(JSON.stringify(target))
            if (enlace !== "") {
                root.copyRequested(enlace)
                notify(Theme.t("Enlace copiado"), "enlace")
            }
        } else if (action === "nuevaLista") {
            root.newPlaylistRequested(target)
        } else if (action === "editarLista") {
            root.editPlaylistRequested(target)
        } else if (action === "borrarLista") {
            Library.deletePlaylist(target.playlistId, target.title)
        } else if (action === "quitarDeLista") {
            Library.removeFromPlaylist(target.enPlaylist.id, target.enPlaylist.titulo, JSON.stringify([target]))
        } else if (action === "renombrar") {
            root.renameCategoryRequested(target.title)
        } else if (action === "borrar") {
            Catalog.removeCategoria(target.title)
            notify(Theme.tf("Categoría «{0}» borrada", target.title))
        } else if (action.startsWith("cat:")) {
            const name = action.slice(4)
            const inside = Catalog.inCategoria(name, target.playlistId)
            Catalog.toggleInCategoria(name, target.playlistId)
            notify(inside ? Theme.tf("«{0}» fuera de «{1}»", target.title, name) : Theme.tf("«{0}» añadida a «{1}»", target.title, name))
        } else if (action.startsWith("lista:")) {
            const id = action.slice(6)
            const list = Catalog.editablePlaylists.find(l => l.playlistId === id)
            Catalog.usaLista(id)
            Library.addToPlaylist(id, list ? list.title : "", JSON.stringify(target))
        } else if (action === "nueva") {
            root.newCategoryRequested(target.playlistId)
        } else if (action === "portada") {
            root.coverRequested(target)
        } else if (action === "play") {
            if (inQueueItem(target))
                Player.playIndex(target.queueIndex)
            else if (target.artist !== undefined)
                Player.playTracks(JSON.stringify([target]), 0, false)
            else if (target.kind === "song" || target.playlistId)
                Player.playItem(JSON.stringify(target))
        } else if (action === "siguiente" || action === "cola") {
            const next = action === "siguiente"
            const nothing = Catalog.queue.length === 0
            Player.enqueue(JSON.stringify(target), next)
            if (nothing)
                notify(Theme.tf("Reproduciendo «{0}»", target.title))
            else if (isSongItem(target))
                notify(next ? Theme.tf("«{0}» sonará a continuación", target.title) : Theme.tf("«{0}» añadida a la cola", target.title))
            else
                notify(next ? Theme.tf("«{0}» sonará a continuación", target.title) : Theme.tf("Añadiendo «{0}» a la cola", target.title))
        } else if (action === "subir") {
            const to = target.queueIndex < Player.index ? Player.index : Player.index + 1
            Player.moveInQueue(target.queueIndex, to)
            notify(Theme.tf("«{0}» sonará a continuación", target.title))
        } else if (action === "quitar") {
            Player.removeFromQueue(target.queueIndex)
            notify(Theme.tf("«{0}» quitada de la cola", target.title))
        } else if (action === "album" || action === "artista" || action === "relacionado") {
            root.relatedRequested(target, action === "album" ? "album" : action === "artista" ? "artist" : "related")
        } else if (action === "historia") {
            root.Window.window.abreFicha("song", target)
        } else if (action === "megusta") {
            const id = Catalog.idMeGusta(target)
            Library.like(id, target.title, !Catalog.isLiked(id))
        } else if (action === "nomegusta") {
            const rechazar = Catalog.rechazadas[target.videoId] !== true
            if (rechazar)
                Player.descarta(target.videoId)
            Library.rechazar(target.videoId, target.title, rechazar)
        } else if (action === "guardarAlbum") {
            Library.saveAlbum(target.playlistId, target.title, !Catalog.isSavedAlbum(target))
        } else if (action === "descargar") {
            root.descargaRequested(target, anchorPoint)
        } else if (action === "borrarDescarga") {
            Descargas.quitar(target.videoId)
        } else if (action === "temporal") {
            Player.addToTemporal(JSON.stringify(target))
            notify(isSongItem(target) ? Theme.tf("«{0}» añadida a la lista temporal", target.title)
                                      : Theme.tf("Añadiendo las canciones de «{0}» a la lista temporal", target.title))
        }
    }

    // Lo mismo que con una, sobre todas las elegidas (`target`, de `Seleccion.paraMenu`).
    function haceConVarias(action, target) {
        const pistas = JSON.stringify(target.pistas), cuantas = target.pistas.length
        if (action === "play") {
            Player.playTracks(pistas, 0, false)
        } else if (action === "siguiente" || action === "cola") {
            Player.enqueueTracks(pistas, action === "siguiente")
            notify(action === "siguiente" ? Theme.tf("{0} canciones sonarán a continuación", cuantas) : Theme.tf("{0} canciones añadidas a la cola", cuantas))
        } else if (action === "temporal") {
            Player.addTracksToTemporal(pistas)
            notify(Theme.tf("{0} canciones añadidas a la lista temporal", cuantas))
        } else if (action === "descargar") {
            Descargas.descargarPistas(pistas)
        } else if (action === "nuevaLista") {
            root.newPlaylistRequested({ title: target.title, pistas: target.pistas })
        } else if (action.startsWith("lista:")) {
            const id = action.slice(6), lista = Catalog.editablePlaylists.find(l => l.playlistId === id)
            Catalog.usaLista(id)
            Library.addTracksToPlaylist(id, lista ? lista.title : "", pistas)
        } else if (action === "quitarVarias") {
            if (target.origen === "playlist")
                Library.removeFromPlaylist(target.enPlaylist.id, target.enPlaylist.titulo, pistas)
            else if (target.origen === "megusta")
                Library.removeLikes(pistas)
            else
                for (const pista of target.pistas)
                    Descargas.quitar(pista.videoId)
        }
        target.seleccion.limpia()
    }

    function isSongItem(target) {
        return target.artist !== undefined || target.kind === "song"
    }

    function inQueueItem(target) {
        return target.queueIndex !== undefined
    }

    // Resultado de «Guardar en una playlist» y del «Me gusta» de la mascota (van por la red).
    Connections {
        target: Library
        function onGuardado(mensaje, error) {
            root.notify(mensaje, "playlist", error)
        }
        function onGustado(mensaje, error) {
            root.notify(mensaje, "megusta", error)
        }
        function onAlbumGuardado(mensaje, error) {
            root.notify(mensaje, "album", error)
        }
        function onPlaylistCambiada(mensaje, error) {
            root.notify(mensaje, "playlist", error)
        }
        function onAviso(mensaje) {
            root.notify(mensaje, "", false)
        }
    }

    // Un clic fuera cierra el menú, y ni el clic ni la rueda llegan a lo de debajo. Se cierra al
    // soltar: si se ocultara al pulsar, el resto del clic llegaría a lo que hay debajo. Un
    // `MouseArea` solo no basta: los `TapHandler` de las tarjetas de debajo seguían recibiendo
    // el clic; el agarre exclusivo (`ReleaseWithinBounds`) lo corta (TRAMPAS, «Clics que atraviesan»).
    Item {
        anchors.fill: parent
        visible: root.opened

        TapHandler {
            acceptedButtons: Qt.AllButtons
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: root.close()
            onLongPressed: root.close()
        }
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            onWheel: wheel => wheel.accepted = true
        }
    }

    // Sombra suave bajo el menú.
    RectangularShadow {
        visible: root.shown > 0.001
        opacity: root.shown
        transformOrigin: root.originCorner
        scale: menu.scale
        x: menu.x
        y: menu.y + 6
        width: menu.width
        height: menu.height
        radius: Theme.radiusM
        blur: 28
        color: Theme.shadow
    }

    // Sin desenfoque de fondo: en un panel tan pequeño el desenfoque asomaba por fuera del
    // borde como un rectángulo borroso. Fondo casi opaco del color de la skin.
    Glass {
        id: menu
        visible: root.shown > 0.001
        opacity: root.shown
        transformOrigin: root.originCorner
        scale: Theme.reducedMotion ? 1 : Theme.enterScale + (1 - Theme.enterScale) * root.shown
        width: 300
        // Las listas largas (muchas playlists) se desplazan dentro del menú.
        // Unas ocho a la vista: con muchas, el menú tapaba la ventana de arriba abajo.
        readonly property real tope: root.page === "guardar" || root.page === "listas" ? 460 : root.height - 16
        height: Math.min(list.height + 12, tope, root.height - 16)
        radius: Theme.radiusM
        tint: Qt.rgba(Theme.ground.r, Theme.ground.g, Theme.ground.b, 0.94)
        onHeightChanged: if (root.opened) root.place(root.anchorPoint.x, root.anchorPoint.y)

        Keys.onDownPressed: root.mueve(0, 1)
        Keys.onUpPressed: root.mueve(0, -1)
        Keys.onLeftPressed: root.mueve(-1, 0)
        Keys.onRightPressed: root.mueve(1, 0)
        Keys.onEscapePressed: {
            if (root.page !== "")
                root.run("volver")
            else
                root.close()
        }

        // Los clics en el menú (el título, los huecos, el botón derecho sobre una entrada) y la
        // rueda no atraviesan a la vista de debajo; las entradas van antes con su propio gestor.
        TapHandler {
            acceptedButtons: Qt.AllButtons
            gesturePolicy: TapHandler.ReleaseWithinBounds
        }
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            onWheel: wheel => wheel.accepted = true
        }

        Flickable {
            id: scroller
            anchors.fill: parent
            anchors.margins: 6
            contentHeight: list.height
            clip: contentHeight > height
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds
            WheelScroll { view: scroller }

            Resalte {
                id: resalte
                radius: Theme.radiusS
            }

            Column {
                id: list
                width: scroller.width

                Text {
                    width: parent.width
                    leftPadding: 10
                    rightPadding: 10
                    topPadding: 6
                    bottomPadding: 6
                    text: !root.item ? ""
                        : root.nombreBoton !== "" ? root.nombreBoton
                        : root.page === "listas" || root.page === "guardar" ? Theme.tf("Guardar «{0}» en…", root.item.title)
                        : root.page === "quitarDescarga" ? Theme.tf("¿Borrar «{0}» de este equipo?", root.item.title)
                        : root.page === "confirmarVarias" ? (root.item.origen === "descargas" ? Theme.tf("¿Borrar {0} canciones de este equipo?", root.item.pistas.length)
                                                                                              : Theme.tf("¿Quitar {0} canciones?", root.item.pistas.length))
                        : root.page === "ir" ? Theme.t("Ir a…")
                        : root.page === "sonido" ? Theme.t("Sonido")
                        : root.page === "salidas" ? Theme.t("Salida de audio")
                        : root.page === "borrarRegla" ? Theme.tf("¿Borrar «{0}»? No se puede deshacer.", root.item.title)
                        : root.page === "borrarLista" ? Theme.tf("¿Borrar «{0}»? No se puede deshacer.", root.item.title)
                        : root.page === "categorias" ? Theme.tf("Categorías de «{0}»", root.item.title)
                        : root.item.title
                    color: root.nombreBoton !== "" ? Theme.text : Theme.textMuted
                    font.pixelSize: Theme.fontSmall
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                // Lo que más se usa, en iconos.
                Row {
                    id: iconos
                    width: parent.width
                    height: visible ? 50 : 0
                    visible: botonera.count > 0

                    Repeater {
                        id: botonera
                        model: root.entries.filter(e => e.boton === true)

                        Item {
                            id: icono
                            required property var modelData
                            readonly property bool senalado: iconoHover.hovered || activeFocus
                            width: iconos.width / botonera.count
                            height: 48
                            activeFocusOnTab: true
                            onSenaladoChanged: {
                                if (senalado)
                                    root.nombreBoton = modelData.label
                                else if (root.nombreBoton === modelData.label)
                                    root.nombreBoton = ""
                            }

                            Accessible.role: Accessible.MenuItem
                            Accessible.name: modelData.label
                            Accessible.onPressAction: root.run(modelData.id)
                            Keys.onReturnPressed: root.run(modelData.id)

                            Rectangle {
                                anchors.fill: parent
                                radius: Theme.radiusS
                                color: icono.activeFocus ? Theme.control : "transparent"
                                Behavior on color { ColorAnimation { duration: Theme.animFast } }
                            }
                            Icon {
                                anchors.centerIn: parent
                                path: icono.modelData.icon
                                size: 20
                                filled: icono.modelData.icon === Theme.iconPlay || (icono.modelData.id === "megusta" && icono.modelData.checked === true)
                                color: icono.modelData.checked ? Theme.accent : Theme.text
                            }
                            HoverHandler {
                                id: iconoHover
                                cursorShape: Qt.PointingHandCursor
                                onHoveredChanged: hovered ? resalte.entra(icono) : resalte.sale(icono)
                            }
                            TapHandler {
                                id: iconoTap
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: root.run(icono.modelData.id)
                            }
                            scale: !Theme.reducedMotion && iconoTap.pressed ? Theme.pressScale : 1
                            Behavior on scale {
                                enabled: !Theme.reducedMotion
                                NumberAnimation { duration: Theme.animPress; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOutCurve }
                            }
                        }
                    }
                }
                Rectangle {
                    visible: iconos.visible
                    width: parent.width
                    height: 1
                    color: Theme.control
                }
                Item {
                    visible: iconos.visible
                    width: 1
                    height: 5
                }

                Repeater {
                    id: filas
                    model: root.entries.filter(e => e.boton !== true)

                    Item {
                        id: entry
                        required property var modelData
                        width: list.width
                        height: Theme.hit
                        activeFocusOnTab: true

                        Accessible.role: Accessible.MenuItem
                        Accessible.name: modelData.label
                        Accessible.onPressAction: root.run(modelData.id)
                        Keys.onReturnPressed: root.run(modelData.id)
                        onActiveFocusChanged: if (activeFocus) scroller.contentY = Math.max(0, Math.min(y - 40, scroller.contentHeight - scroller.height))

                        Rectangle {
                            anchors.fill: parent
                            radius: Theme.radiusS
                            color: entry.activeFocus ? Theme.control : "transparent"

                            Behavior on color { ColorAnimation { duration: Theme.animFast } }
                        }

                        // Separa las playlists de lo demás donde guardar.
                        Rectangle {
                            visible: entry.modelData.linea === true
                            width: parent.width
                            height: 1
                            color: Theme.control
                        }

                        Cover {
                            readonly property int pixeles: 60
                            x: 8
                            visible: entry.modelData.thumb !== undefined
                            load: visible
                            anchors.verticalCenter: parent.verticalCenter
                            width: 28
                            height: 28
                            pixels: pixeles
                            radius: Theme.coverRadius(28)
                            thumb: entry.modelData.thumb || ""
                        }
                        Icon {
                            x: 12
                            visible: entry.modelData.icon !== "" && entry.modelData.thumb === undefined
                            anchors.verticalCenter: parent.verticalCenter
                            path: entry.modelData.icon
                            size: 18
                            filled: entry.modelData.icon === Theme.iconPlay || (entry.modelData.id === "megusta" && entry.modelData.checked === true)
                            color: entry.modelData.checked ? Theme.accent : Theme.text
                        }

                        Text {
                            x: 42
                            width: parent.width - 52 - (entry.modelData.more ? 20 : 0)
                            anchors.verticalCenter: parent.verticalCenter
                            text: entry.modelData.label
                            color: Theme.text
                            font.pixelSize: Theme.fontBase
                            elide: Text.ElideRight
                        }

                        // Flecha de las entradas que abren una subpágina.
                        Icon {
                            visible: entry.modelData.more === true
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            path: Theme.iconForward
                            size: 14
                            color: Theme.textMuted
                        }

                        HoverHandler {
                            id: entryHover
                            cursorShape: Qt.PointingHandCursor
                            onHoveredChanged: hovered ? resalte.entra(entry) : resalte.sale(entry)
                        }

                        // Agarre exclusivo al pulsar: el clic no llega a la carátula de debajo.
                        TapHandler {
                            id: entryTap
                            gesturePolicy: TapHandler.ReleaseWithinBounds
                            onTapped: root.run(entry.modelData.id)
                        }

                        scale: !Theme.reducedMotion && entryTap.pressed ? Theme.pressScale : 1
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

                // S25: bajo las playlists donde guardar, la figura entera del decorado (zona
                // «guardar»), fundida con el fondo del menú. Solo en esa página.
                Item {
                    readonly property bool active: (root.page === "listas" || root.page === "guardar") && root.opened && Theme.decoradoActivoEn("guardar")
                    width: parent.width
                    height: active ? Math.round(150 * Theme.decorScale) : 0
                    visible: active

                    Decorado {
                        anchors.fill: parent
                        anchors.topMargin: 6
                        zona: "guardar"
                        align: Qt.AlignHCenter
                        maxHeight: 150
                        minHeight: 80
                        base: 0.85
                        edge: 0.1
                        wanted: parent.active
                    }
                }
            }
        }

        // Hay más por debajo.
        Rectangle {
            visible: scroller.interactive && !scroller.atYEnd
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 1
            height: 40
            bottomLeftRadius: menu.radius
            bottomRightRadius: menu.radius
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.rgba(Theme.ground.r, Theme.ground.g, Theme.ground.b, 0) }
                GradientStop { position: 1; color: Theme.ground }
            }
        }

        // M4: filo prismático de 1 px en el borde superior del menú.
        Rectangle {
            visible: Theme.prismOn
            x: menu.radius
            width: parent.width - 2 * menu.radius
            height: 1
            gradient: Theme.prismGradient
        }
    }
}
