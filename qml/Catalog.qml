pragma Singleton
import QtQuick
import app.musicplayer

// Datos que consume la interfaz: las secciones (JSON publicado por `Library`) y la
// letra de la pista actual (JSON publicado por `Player`), ya convertidos a objetos.
QtObject {
    id: catalog

    readonly property var sections: [
        { id: "inicio", label: "Inicio" },
        { id: "explorar", label: "Explorar" },
        { id: "playlists", label: "Playlists", cuenta: true },
        { id: "albumes", label: "Álbumes" },
        { id: "megusta", label: "Me gusta", cuenta: true },
        { id: "descargas", label: "Descargas" },
        { id: "historial", label: "Historia" }
    ]

    readonly property var views: [
        { id: "lomos", label: "Lomos" },
        { id: "baldas", label: "Baldas" },
        { id: "mesa", label: "Mesa de luz" },
        { id: "cubeta", label: "Cubeta" },
        { id: "muro", label: "Muro" }
    ]

    readonly property var inicio: parse(Library.inicio)
    readonly property var explorar: parse(Library.explorar)
    readonly property var playlists: parse(Library.playlists)
    readonly property var albumes: parse(Library.albumes)
    // Lo que han sacado los artistas que sigues, delante en Álbumes (solo si hay algo).
    readonly property var novedades: parse(Library.novedades)
    readonly property var albumesVista: novedades.length ? [{ titulo: Theme.t("De tus artistas"), items: novedades }].concat(albumes) : albumes
    // «No me gusta»: no vuelven a salir en la radio.
    readonly property var rechazadas: {
        const out = {}
        for (const id of parse(Library.rechazadas))
            out[id] = true
        return out
    }
    readonly property var busqueda: parse(Library.busqueda)
    readonly property var megusta: parse(Library.megusta)
    readonly property var historial: parse(Library.historial)

    // Canciones guardadas en el equipo (la más nueva primero) y las que faltan por bajar, con su
    // `videoId` como clave en `descargadas` y `pendientes`.
    readonly property var descargas: parse(Descargas.lista)
    readonly property var colaDescargas: parse(Descargas.pendientes)
    // Lo que se ha guardado solo al oírlo, lo último primero; vacío mientras no se mira la sección.
    readonly property var oidas: parse(Descargas.oidas)
    readonly property var oidasVista: arregla(oidas, filtro, ordenDescargas, filtroEtiqueta, Mias.etiquetas)
    readonly property var descargadas: porId(descargas)
    readonly property var pendientes: porId(colaDescargas)
    // La última en llegar y cuándo.
    property string recien: ""
    property double recienHora: 0
    onDescargasChanged: {
        const primera = descargas.length ? descargas[0].videoId : ""
        // Al arrancar llega la lista entera: ninguna es nueva.
        if (primera !== recien && Descargas.activa === primera) {
            recien = primera
            recienHora = Date.now()
        }
    }
    function porId(lista) {
        const out = {}
        for (const x of lista)
            out[x.videoId] = true
        return out
    }
    readonly property var zonasDescargas: {
        const tarjeta = d => ({ kind: "song", title: d.title, subtitle: d.artist, thumb: d.thumb, videoId: d.videoId, browseId: "", playlistId: "" })
        const out = []
        if (colaDescargas.length && !filtrando)
            out.push({ titulo: Theme.t("Bajando"), items: colaDescargas.map(tarjeta) })
        if (descargasVista.length)
            out.push({ titulo: Theme.t("En este equipo"), items: descargasVista.map(tarjeta) })
        if (oidasVista.length)
            out.push({ titulo: Theme.t("Lo que vas oyendo"), items: oidasVista.map(tarjeta) })
        return out
    }

    // ---- Filtrar y ordenar (`FranjaFiltro`) ----
    // Lo escrito en la franja de la sección a la vista («Me gusta» o Descargas); lo pone `Main`.
    property string filtro: ""
    property string filtroEtiqueta: ""
    readonly property bool filtrando: filtro !== "" || filtroEtiqueta !== ""
    readonly property string ordenDescargas: AppSettings.opcion("orden:descargas", AppSettings.revision)
    readonly property string ordenMegusta: AppSettings.opcion("orden:megusta", AppSettings.revision)
    readonly property var descargasVista: arregla(descargas, filtro, ordenDescargas, filtroEtiqueta, Mias.etiquetas)

    // «Me gusta»: la sección trae las primeras; la lista entera se pide al entrar en ella y, una vez aquí, se
    // queda.
    readonly property var megustaTodas: parse(Library.megustaTodas)
    // Todas las que te gustan, por su id: el corazón mira aquí, no solo entre las primeras.
    readonly property var enMegusta: {
        const out = {}
        for (const id of Library.megustaIds.split(" "))
            out[id] = true
        for (const zona of megusta)
            for (const item of zona.items)
                out[item.videoId] = true
        return out
    }
    readonly property var megustaPistas: megustaTodas.length ? megustaTodas
        : allItems(megusta).map(i => {
            const partes = (i.subtitle || "").split(" • ")
            return { title: i.title, artist: partes[0] || "", album: partes[1] || "", thumb: i.thumb, videoId: i.videoId, duration: 0 }
        })
    readonly property bool megustaArreglada: filtrando || ordenMegusta !== ""
    readonly property var megustaVista: megustaArreglada ? arregla(megustaPistas, filtro, ordenMegusta, filtroEtiqueta, Mias.etiquetas) : megustaPistas
    readonly property var zonasMegusta: {
        if (!megustaArreglada && !megustaTodas.length)
            return megusta
        if (!megustaVista.length)
            return []
        return [{ titulo: megusta.length ? megusta[0].titulo : Theme.t("Me gusta"), items: megustaVista.map(t => ({
            kind: "song", title: t.title, subtitle: [t.artist, t.album].filter(x => x).join(" • "), thumb: t.thumb,
            videoId: t.videoId, browseId: "", playlistId: "LM"
        })) }]
    }

    // Texto para comparar: sin mayúsculas ni tildes.
    function plano(texto) {
        return (texto || "").toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "")
    }

    // Las pistas de `lista` que contienen todas las palabras de `texto` (en el título, el artista o el
    // álbum), en el orden pedido: "titulo", "artista", "album" o "duracion", con «-» delante al revés;
    // "-lista" es el de siempre al revés. Sin nada que hacer devuelve la misma lista. Cada pista lleva
    // en `n` su número en la original.
    // Con `etiqueta`, solo las que la llevan; `sello` es `Mias.etiquetas`, para que se vuelva a mirar cuando
    // cambian.
    function arregla(lista, texto, orden, etiqueta, sello) {
        const palabras = plano(texto).split(/\s+/).filter(p => p !== "")
        if (!palabras.length && !orden && !etiqueta)
            return lista
        let out = lista.map((t, i) => ({ t: t, n: i + 1 }))
        if (etiqueta && sello !== "") {
            const justas = lista.map(t => ({ title: t.title, artist: t.artist || artistaDe(t), videoId: t.videoId }))
            out = parse(Mias.conEtiqueta(JSON.stringify(justas), etiqueta)).map(i => out[i])
        }
        if (palabras.length)
            out = out.filter(x => {
                const donde = plano(x.t.title + " " + (x.t.artist || "") + " " + (x.t.album || ""))
                return palabras.every(p => donde.indexOf(p) >= 0)
            })
        if (orden) {
            const alReves = orden[0] === "-", campo = alReves ? orden.slice(1) : orden
            const clave = campo === "titulo" ? t => plano(t.title)
                        : campo === "artista" ? t => plano(t.artist)
                        : campo === "album" ? t => plano(t.album)
                        : campo === "duracion" ? t => t.duration || 0 : null
            if (clave)
                for (const x of out)
                    x.k = clave(x.t)
            const signo = alReves ? -1 : 1
            // Lo que no tiene artista o álbum va al final en los dos sentidos.
            out.sort((a, b) => {
                if (a.k !== b.k) {
                    if (a.k === "" || b.k === "")
                        return a.k === "" ? 1 : -1
                    return a.k < b.k ? -signo : signo
                }
                return clave ? a.n - b.n : signo * (a.n - b.n)
            })
        }
        return out.map(x => Object.assign({}, x.t, { n: x.n }))
    }

    readonly property var ordenes: [
        { id: "titulo", label: Theme.t("Título") },
        { id: "artista", label: Theme.t("Artista") },
        { id: "album", label: Theme.t("Álbum") },
        { id: "duracion", label: Theme.t("Duración") }
    ]
    // Nombre de un orden guardado, con su sentido.
    function nombreOrden(orden, deSerie) {
        const alReves = orden[0] === "-", campo = alReves ? orden.slice(1) : orden
        const hallado = ordenes.find(o => o.id === campo)
        return (hallado ? hallado.label : deSerie) + (alReves ? " ↓" : hallado ? " ↑" : "")
    }
    // Elegir el orden que ya está le da la vuelta.
    function eligeOrden(clave, campo) {
        const ahora = AppSettings.opcion("orden:" + clave, AppSettings.revision)
        const nuevo = campo === "lista" ? (ahora === "" ? "-lista" : "") : ahora === campo ? "-" + campo : campo
        AppSettings.setOpcion("orden:" + clave, nuevo)
    }

    // Lo que ofrece el temporizador de apagado (la cápsula, la barra y la bandeja).
    readonly property var temporizadores: {
        const out = [15, 30, 45, 60, 90].map(m => ({ id: String(m), label: Theme.tf("{0} minutos", m) }))
        out.push({ id: "cancion", label: Theme.t("Al acabar la canción") })
        out.push({ id: "", label: Theme.t("Sin temporizador") })
        return out
    }

    // ---- Inicio: lo fijado arriba y el orden de sus filas (`src/inicio.rs`) ----
    // Lo guardado tal cual, con lo que esta versión no conozca; `undefined` si no se entiende: entonces no se toca.
    readonly property var accesosGuardados: {
        const texto = AppSettings.opcion("inicioAccesos", AppSettings.revision)
        if (texto === "")
            return []
        try {
            const lista = JSON.parse(texto)
            return Array.isArray(lista) && lista.every(a => a !== null && typeof a === "object") ? lista : undefined
        } catch (error) {
            return undefined
        }
    }
    readonly property int maximoAccesos: 8
    readonly property var clasesFijables: ["song", "album", "playlist", "artist", "regla", "mezcla"]
    // Con el nombre y la carátula de ahora en lo que se conoce; una lista con reglas borrada no sale.
    readonly property var accesos: {
        const out = []
        for (const a of accesosGuardados || []) {
            if (clasesFijables.indexOf(a.kind) < 0)
                continue
            const lista = a.kind === "regla" ? listas.find(l => l.id === a.regla) : null
            if (a.kind === "regla" && !lista)
                continue
            const mia = a.kind === "playlist" ? allItems(playlists).find(p => p.playlistId === a.playlistId) : null
            out.push(lista ? tarjetaDeLista(lista) : mia ? Object.assign({}, a, { title: mia.title, thumb: mia.thumb }) : a)
        }
        return out.slice(0, maximoAccesos)
    }
    // Lo que distingue a un acceso; vacío si no se puede fijar.
    function claveAcceso(item) {
        if (!item)
            return ""
        const clase = item.kind || (item.videoId ? "song" : "")
        const id = clase === "song" ? item.videoId : clase === "regla" ? item.regla : clase === "mezcla" ? item.mezcla
                 : clase === "artist" ? item.browseId : item.playlistId || item.browseId
        return id && clasesFijables.indexOf(clase) >= 0 ? clase + ":" + id : ""
    }
    function estaFijado(item) {
        const clave = claveAcceso(item)
        return clave !== "" && (accesosGuardados || []).some(a => claveAcceso(a) === clave)
    }
    // Fija o suelta. Devuelve "" o por qué no se ha podido.
    function fija(item, si) {
        if (accesosGuardados === undefined)
            return Theme.t("Lo que tenías fijado no se puede leer: no se cambia nada.")
        const clave = claveAcceso(item)
        const quedan = accesosGuardados.filter(a => claveAcceso(a) !== clave)
        if (si) {
            if (accesos.length >= maximoAccesos)
                return Theme.t("Ya hay ocho fijadas en Inicio: quita una antes.")
            const clase = item.kind || "song"
            const nuevo = { kind: clase, title: item.title || "", subtitle: item.subtitle || item.artist || "", videoId: item.videoId || "",
                            browseId: item.browseId || "", playlistId: item.playlistId || "", thumb: item.thumb || "" }
            // Una carátula de este equipo no vale en otro.
            if (nuevo.thumb.startsWith("file:"))
                nuevo.thumb = nuevo.videoId ? "https://i.ytimg.com/vi/" + nuevo.videoId + "/hqdefault.jpg" : ""
            // Una canción suelta trae su radio, venga de donde venga.
            if (clase === "song")
                nuevo.playlistId = ""
            if (clase === "regla")
                nuevo.regla = item.regla
            if (clase === "mezcla")
                nuevo.mezcla = item.mezcla
            quedan.push(nuevo)
        }
        AppSettings.setOpcion("inicioAccesos", quedan.length ? JSON.stringify(quedan) : "")
        return ""
    }
    // Lleva un acceso al sitio de otro.
    function mueveAcceso(item, sitio) {
        const lista = (accesosGuardados || []).slice(), de = claveAcceso(item), a = claveAcceso(sitio)
        const desde = lista.findIndex(x => claveAcceso(x) === de), hasta = lista.findIndex(x => claveAcceso(x) === a)
        if (desde < 0 || hasta < 0 || desde === hasta)
            return
        lista.splice(hasta, 0, lista.splice(desde, 1)[0])
        AppSettings.setOpcion("inicioAccesos", JSON.stringify(lista))
    }

    // Las filas de Inicio en su orden, con `oculta`; y las que se ven, con sus carátulas.
    readonly property string inicioFilasJson: JSON.stringify(inicio.map(z => ({ clave: z.clave || "", titulo: z.titulo })))
    readonly property var filasInicio: {
        const guardado = AppSettings.opcion("inicioFilas", AppSettings.revision)
        const orden = parse(Library.ordenaFilas(inicioFilasJson, guardado)), usadas = {}
        return orden.map(f => {
            // La misma fila puede venir dos veces.
            const cual = inicio.findIndex((z, i) => !usadas[i] && (z.clave || "") === f.clave && z.titulo === f.titulo)
            usadas[cual] = true
            return { titulo: f.titulo, oculta: f.oculta === true, zona: inicio[cual] }
        })
    }
    readonly property bool filasTocadas: AppSettings.opcion("inicioFilas", AppSettings.revision) !== ""
    readonly property var inicioVista: {
        if (!filasTocadas)
            return inicio
        return filasInicio.filter(f => !f.oculta).map(f => f.zona)
    }
    // La zona que se acaba de mover o devolver, para que el Muro la deje a la vista.
    property var filaMovida: null
    // `que`: `sube`, `baja`, `oculta` o `muestra`, con la de sitio `cual` en `filasInicio`.
    function cambiaFila(cual, que) {
        const nuevo = Library.cambiaFilas(inicioFilasJson, AppSettings.opcion("inicioFilas", AppSettings.revision), cual, que)
        if (nuevo !== "") {
            filaMovida = que === "oculta" ? null : filasInicio[cual].zona
            AppSettings.setOpcion("inicioFilas", nuevo)
            filaMovida = null
        }
        return nuevo !== ""
    }

    // Velocidad y tono, si no son los normales: «1,5× · +2». Vacío, si lo son.
    readonly property string ritmo: (Player.velocidad !== 1 ? Theme.breve(Player.velocidad) + "×" : "")
                                    + (Player.velocidad !== 1 && Player.tono !== 0 ? " · " : "") + (Player.tono !== 0 ? tonoTexto(Player.tono) : "")
    function tonoTexto(t) {
        return (t > 0 ? "+" + t : t < 0 ? "−" + -t : "0")
    }

    // Etiquetas del propietario (`[{ nombre, cuantas }]`) y sus listas con reglas.
    readonly property var etiquetas: parse(Mias.etiquetas)
    readonly property var listas: parse(Mias.listas)
    function tarjetaDeLista(l) {
        return { kind: "regla", title: l.nombre, subtitle: Theme.t("Se hace sola"), thumb: l.thumb || "", videoId: "", playlistId: "", browseId: "regla:" + l.id, regla: l.id }
    }
    // Una mezcla de la Historia, como lista abierta.
    function detalleDeMezcla(mezcla) {
        // Con unas cuantas que suenen basta: las demás impedirían reproducir la lista.
        const suenan = mezcla.pistas.filter(p => p.videoId), lista = suenan.length >= 5 ? suenan : mezcla.pistas
        return { title: mezcla.titulo, subtitle: mezcla.detalle, kind: "zona", thumb: cara(lista[0]),
                 tracks: lista.map(p => Object.assign({}, p, { thumb: cara(p) })) }
    }
    // El artista de una tarjeta de canción, que lo lleva en el subtítulo.
    function artistaDe(item) {
        return (item.subtitle || "").split(" • ").find(p => ["Canción", "Vídeo", "Video", "Song", "Episodio"].indexOf(p) < 0) || ""
    }
    function lee(json) {
        try {
            return JSON.parse(json) || ({})
        } catch (error) {
            return ({})
        }
    }

    // Salidas de audio, para Opciones, el menú de lo que suena y la bandeja: `{ id, nombre, elegida,
    // activa, falta }`; la primera (`id` vacío), la del sistema.
    readonly property var salidas: parse(Player.salidas).map(s => Object.assign({}, s, { nombre: s.id === "" ? Theme.t("La del sistema") : s.nombre }))
    readonly property var salidaElegida: salidas.find(s => s.elegida) || ({ id: "", nombre: "", falta: false })
    readonly property var salidaActiva: salidas.find(s => s.activa) || salidaElegida
    function nombreSalida(s) {
        return s.falta ? Theme.tf("{0} · no disponible", s.nombre) : s.nombre
    }
    function eligeSalida(id) {
        const salida = salidas.find(s => s.id === id)
        AppSettings.setOpcion("salidaNombre", id === "" || !salida ? "" : salida.nombre)
        AppSettings.setOpcion("salida", id)
    }

    // Detalle abierto (álbum, playlist o artista) o `null`.
    readonly property var detalle: Library.detalle === "" ? null : parse(Library.detalle)

    // Cola de reproducción: pistas `{ title, artist, thumb, videoId, duration }`.
    readonly property var queue: parse(Player.queue)

    // Pista que suena (de la cola) y su retraso de letra, en segundos, guardado por canción en
    // las opciones (`retraso:<videoId>`). Positivo: la letra va más tarde.
    readonly property string currentVideoId: Player.index >= 0 && Player.index < queue.length ? queue[Player.index].videoId : ""
    // La que lleva su «Me gusta».
    readonly property string currentLikeId: currentVideoId !== "" ? idMeGusta(queue[Player.index]) : ""
    readonly property real lyricsDelay: {
        const stored = currentVideoId !== "" ? AppSettings.opcion("retraso:" + currentVideoId, AppSettings.revision) : ""
        return stored !== "" ? parseFloat(stored) : 0
    }
    // Momento de la letra: la posición de la canción corregida con el retraso.
    readonly property real lyricsTime: Player.position - lyricsDelay

    function setLyricsDelay(seconds) {
        if (currentVideoId === "")
            return
        const rounded = Math.round(seconds * 10) / 10
        AppSettings.setOpcion("retraso:" + currentVideoId, Math.abs(rounded) < 0.05 ? "" : rounded.toFixed(1))
    }

    // Lista temporal: pistas con el mismo formato que la cola.
    readonly property var temporal: parse(Player.temporal)

    // Letras de la pista que suena, una por fuente y de mejor a peor:
    // `[{ id, label, words, lines }]` (`words`: trae el tiempo de cada palabra).
    readonly property var lyricsSources: parse(Player.lyrics)
    // Fuente que se muestra: la elegida para esta canción (`origen:<videoId>`, pulsando el pie
    // de la letra), si no la preferida en Opciones (`letraOrigen`) y, si no, la mejor.
    //
    // Se guarda y solo se sustituye si cambia la fuente: cada fuente que llega vuelve a publicar
    // todas, y cada opción que cambia (el retraso de la letra, por ejemplo) sube
    // `AppSettings.revision`; con un enlace, cada vez salía un objeto nuevo y la letra se
    // reconstruía entera aunque fuera la misma.
    property var lyricsChosen: null
    function chooseLyrics() {
        const sources = lyricsSources
        let best = sources.length ? sources[0] : null
        const wanted = [currentVideoId !== "" ? AppSettings.opcion("origen:" + currentVideoId, AppSettings.revision) : "",
                        AppSettings.opcion("letraOrigen", AppSettings.revision)]
        search: for (const id of wanted)
            for (const source of sources)
                if (id !== "" && source.id === id) {
                    best = source
                    break search
                }
        if (best === null || lyricsChosen === null || best.id !== lyricsChosen.id)
            lyricsChosen = best
    }
    onLyricsSourcesChanged: chooseLyrics()
    onCurrentVideoIdChanged: chooseLyrics()
    readonly property Connections settingsWatch: Connections {
        target: AppSettings
        function onRevisionChanged() { catalog.chooseLyrics() }
    }
    // Líneas `{ t, text, w }` de la letra que se muestra; vacío si no hay letra sincronizada. Una línea
    // sin texto es un silencio (ver `withSilences`).
    readonly property var lyrics: lyricsChosen ? withSilences(lyricsChosen.lines) : []

    // Las fuentes marcan las pausas cada una a su manera, o no las marcan. Aquí se rehacen: una línea
    // sin texto donde empieza cada silencio de `minSilence` segundos o más, y ninguna en los cortos,
    // en los que el verso se queda encendido. Tras el último verso va siempre una.
    //
    // El final de la voz es exacto si la letra trae el tiempo de cada palabra o marca la pausa con una
    // línea vacía. Si no, se calcula por lo alto: apagar un verso mientras se canta es peor que dejar
    // pasar un silencio.
    readonly property real minSilence: 5
    function withSilences(lines) {
        const out = []
        let quiet = 0
        for (let i = 0; i < lines.length; ++i) {
            const line = lines[i]
            if (line.text === "")
                continue
            if (line.t - quiet >= minSilence)
                out.push({ t: quiet, text: "" })
            out.push(line)
            quiet = Math.max(quiet, voiceEnd(lines, i))
        }
        if (out.length > 0)
            out.push({ t: quiet, text: "" })
        return out
    }
    function voiceEnd(lines, i) {
        const line = lines[i]
        const next = i + 1 < lines.length ? lines[i + 1] : null
        const words = line.w || []
        const last = words.length ? words[words.length - 1] : null
        const sung = last && last.d > 0 ? last.t + last.d : 0
        if (next && next.text === "")
            return Math.max(next.t, sung)
        if (sung > 0)
            return sung
        // Una sílaba larga por carácter japonés o chino, y algo menos de media por letra latina.
        let seconds = 0
        for (const c of line.text)
            seconds += c.charCodeAt(0) > 0x2e80 ? 0.4 : 0.16
        return line.t + Math.max(6, seconds)
    }

    // Pasa a la siguiente fuente que tenga letra de esta canción y lo recuerda para ella.
    function nextLyricsSource() {
        if (lyricsSources.length < 2 || currentVideoId === "" || !lyricsChosen)
            return
        const at = lyricsSources.findIndex(source => source.id === lyricsChosen.id)
        const next = lyricsSources[(at + 1) % lyricsSources.length]
        AppSettings.setOpcion("origen:" + currentVideoId, next.id)
    }

    function parse(json) {
        if (json === "")
            return []
        try {
            return JSON.parse(json)
        } catch (error) {
            return []
        }
    }

    // Categorías de playlists (OST, Gym…): `[{ nombre, ids: [playlistId…] }]`. YouTube Music
    // no tiene carpetas, así que viven en las opciones locales (`categorias`). `categoria` es
    // la pestaña elegida; vacía = «Todas».
    //
    // Se analiza desde el texto guardado (`categoriasJson`) y no desde `AppSettings.revision`:
    // una propiedad de texto solo avisa si cambia, y cualquier otra opción (el retraso de la letra,
    // por ejemplo) ya no reconstruye la sección de Playlists.
    readonly property string categoriasJson: AppSettings.opcion("categorias", AppSettings.revision)
    readonly property var categorias: {
        const list = parse(categoriasJson)
        return Array.isArray(list) ? list : []
    }
    readonly property string categoria: {
        const name = AppSettings.opcion("categoria", AppSettings.revision)
        return categorias.some(c => c.nombre === name) ? name : ""
    }

    // Portadas cambiadas en esta sesión (`playlistId` → imagen local), hasta que YouTube
    // Music devuelva la nueva.
    property var portadas: ({})
    // Cambios recientes de «Me gusta» (`videoId` → bool) y álbumes guardados (`playlistId` → bool)
    // hasta que llegue la sección actualizada desde la red.
    property var likedOverrides: ({})
    property var savedAlbumOverrides: ({})

    onMegustaChanged: likedOverrides = ({})
    onAlbumesChanged: savedAlbumOverrides = ({})

    readonly property Connections libraryWatch: Connections {
        target: Library
        function onGustado(mensaje, error, videoId, gusta) {
            if (!error && videoId !== "") {
                const copy = Object.assign({}, catalog.likedOverrides)
                copy[videoId] = gusta
                catalog.likedOverrides = copy
            }
        }
        function onAlbumGuardado(mensaje, error, playlistId, guardado) {
            if (!error && playlistId !== "") {
                const copy = Object.assign({}, catalog.savedAlbumOverrides)
                copy[playlistId] = guardado
                catalog.savedAlbumOverrides = copy
            }
        }
    }

    // Si suena la edición de aquí de una canción de otro país (`edicionDe`) y la que gusta es la elegida, el
    // corazón es el de esa.
    function idMeGusta(pista) {
        const elegida = pista.edicionDe || ""
        return elegida !== "" && enMegusta[elegida] === true ? elegida : pista.videoId
    }
    function isLiked(videoId) {
        if (!videoId)
            return false
        if (likedOverrides[videoId] !== undefined)
            return likedOverrides[videoId]
        return enMegusta[videoId] === true
    }

    function isSavedAlbum(item) {
        if (!item || item.kind !== "album" || !item.playlistId)
            return false
        if (savedAlbumOverrides[item.playlistId] !== undefined)
            return savedAlbumOverrides[item.playlistId]
        return albumes.some(zona => zona.titulo === "Tus álbumes"
                                    && zona.items.some(i => i.playlistId === item.playlistId))
    }

    function setPortada(playlistId, source) {
        const copy = Object.assign({}, portadas)
        copy[playlistId] = source
        portadas = copy
    }

    // Playlists de la sección con la categoría elegida y las portadas nuevas aplicadas.
    readonly property var playlistsVista: {
        const covers = portadas
        const withCover = item => covers[item.playlistId] ? Object.assign({}, item, { thumb: covers[item.playlistId] }) : item
        const all = playlists.map(zona => ({ titulo: zona.titulo, items: zona.items.map(withCover) }))
        if (categoria === "")
            return listas.length ? [{ titulo: Theme.t("Se hacen solas"), items: listas.map(tarjetaDeLista) }].concat(all) : all
        const cat = categorias.find(c => c.nombre === categoria)
        const byId = {}
        for (const zona of all)
            for (const item of zona.items)
                byId[item.playlistId] = item
        return [{ titulo: categoria, items: cat.ids.filter(id => byId[id]).map(id => byId[id]) }]
    }

    // Playlist de la biblioteca de la cuenta (solo esas se pueden categorizar).
    function isOwnPlaylist(item) {
        if (!item || item.kind !== "playlist" || !item.playlistId)
            return false
        return playlists.some(zona => zona.items.some(i => i.playlistId === item.playlistId))
    }

    // Playlists en las que se puede guardar música: las de la biblioteca menos «Me gusta»
    // (va por otro camino) y, si se sabe el nombre de la cuenta, solo las suyas: las guardadas
    // de otras personas no se pueden editar.
    readonly property var editablePlaylists: {
        const all = []
        for (const zona of playlists)
            for (const item of zona.items)
                if (item.playlistId && item.playlistId !== "LM" && !all.some(i => i.playlistId === item.playlistId))
                    all.push(item)
        const owner = Account.name
        const mine = owner !== "" ? all.filter(i => i.subtitle.startsWith(owner + " •")) : []
        return mine.length ? mine : all
    }

    // Las mismas para «Guardar en…»: delante, las últimas en las que has guardado algo.
    readonly property var listasParaGuardar: {
        const usadas = AppSettings.opcion("listasUsadas", AppSettings.revision).split(",")
        const sitio = l => { const at = usadas.indexOf(l.playlistId); return at < 0 ? 99 : at }
        return editablePlaylists.map((l, i) => ({ l: l, i: i })).sort((a, b) => sitio(a.l) - sitio(b.l) || a.i - b.i).map(x => x.l)
    }
    function usaLista(id) {
        const usadas = AppSettings.opcion("listasUsadas", AppSettings.revision).split(",").filter(x => x !== "" && x !== id)
        AppSettings.setOpcion("listasUsadas", [id].concat(usadas).slice(0, 5).join(","))
    }

    // El subtítulo de un disco o una lista, con el mismo punto en toda la app y, si ya se dice al lado cuántas
    // canciones son (`dicho`), sin repetirlo.
    function sinCuenta(texto, dicho) {
        return (texto || "").split(/\s*[•·]\s*/).filter(p => p !== "" && !(dicho && /^[\d.,\s]+\s*(pistas?|canci[oó]n(es)?|songs?|tracks?|曲)$/i.test(p))).join(" · ")
    }

    function saveCategorias(list) {
        AppSettings.setOpcion("categorias", list.length ? JSON.stringify(list) : "")
    }

    function chooseCategoria(name) {
        AppSettings.setOpcion("categoria", name)
    }

    // Pasa a la pestaña vecina (`delta` = ±1), con «Todas» como la primera.
    function stepCategoria(delta) {
        const names = [""].concat(categorias.map(c => c.nombre))
        const at = names.indexOf(categoria)
        chooseCategoria(names[(at + delta + names.length) % names.length])
    }

    // Crea la categoría `name` (con `playlistId` dentro, si se da). Devuelve el nombre final
    // o "" si no vale (vacío o repetido).
    function createCategoria(name, playlistId) {
        name = name.trim()
        if (name === "" || categorias.some(c => c.nombre.toLowerCase() === name.toLowerCase()))
            return ""
        saveCategorias(categorias.concat([{ nombre: name, ids: playlistId ? [playlistId] : [] }]))
        return name
    }

    function renameCategoria(oldName, newName) {
        newName = newName.trim()
        if (newName === "" || newName === oldName
                || categorias.some(c => c.nombre !== oldName && c.nombre.toLowerCase() === newName.toLowerCase()))
            return false
        const wasCurrent = categoria === oldName
        saveCategorias(categorias.map(c => c.nombre === oldName ? { nombre: newName, ids: c.ids } : c))
        if (wasCurrent)
            chooseCategoria(newName)
        return true
    }

    function removeCategoria(name) {
        saveCategorias(categorias.filter(c => c.nombre !== name))
    }

    function inCategoria(name, playlistId) {
        const cat = categorias.find(c => c.nombre === name)
        return cat !== undefined && cat.ids.indexOf(playlistId) >= 0
    }

    // Mete o saca `playlistId` de la categoría `name`.
    function toggleInCategoria(name, playlistId) {
        saveCategorias(categorias.map(c => {
            if (c.nombre !== name)
                return c
            const ids = c.ids.indexOf(playlistId) >= 0 ? c.ids.filter(id => id !== playlistId) : c.ids.concat([playlistId])
            return { nombre: c.nombre, ids: ids }
        }))
    }

    // ---- Carátulas de la Historia ----
    // La demostración (`--demo-historia`) no las trae: toma prestadas las de Álbumes.
    readonly property var prestadas: Qt.application.arguments.indexOf("--demo-historia") >= 0 ? allItems(albumes) : []
    function semilla(texto) {
        let n = 0
        for (let i = 0; i < texto.length; ++i)
            n = ((n << 5) - n + texto.charCodeAt(i)) | 0
        return Math.abs(n)
    }
    function cara(pista) {
        if (!pista)
            return ""
        if (pista.thumb || !prestadas.length)
            return pista.thumb || ""
        return prestadas[semilla((pista.title || "") + (pista.artist || "")) % prestadas.length].thumb
    }
    // Un color para lo que no tiene carátula (o aún no se ha medido): siempre el mismo para el mismo nombre.
    function colorDe(pista) {
        const medido = Tintes.de(cara(pista))
        if (medido !== "")
            return Qt.color(medido)
        return Qt.hsla(semilla(pista ? (pista.artist || "") + (pista.title || "") : "") % 360 / 360, Theme.isGrafito ? 0.14 : 0.42, 0.46, 1)
    }

    // Los elementos de todas las zonas, seguidos (las vistas de uno en uno: Lomos y Cubeta).
    function allItems(zonas) {
        return [].concat(...zonas.map(zona => zona.items))
    }

    function zonas(section) {
        switch (section) {
        case "explorar": return explorar
        case "playlists": return playlistsVista
        case "albumes": return albumesVista
        case "buscar": return busqueda
        case "megusta": return zonasMegusta
        case "descargas": return zonasDescargas
        case "historial": return historial
        default: return inicioVista
        }
    }

    // Secciones que solo tienen contenido con sesión iniciada.
    function needsAccount(section) {
        for (const s of sections)
            if (s.id === section)
                return s.cuenta === true
        return false
    }

    // Nombre de una sección personal dentro de una frase («tus playlists»).
    function ownLabel(section) {
        switch (section) {
        case "playlists": return Theme.t("tus playlists")
        case "megusta": return Theme.t("tus «Me gusta»")
        case "historial": return Theme.t("tu historial de escucha")
        default: return Theme.t("tu biblioteca")
        }
    }

    function label(section) {
        if (section === "buscar")
            return Theme.t("Búsqueda")
        if (section === "playlists" && categoria !== "")
            return categoria
        for (const s of sections)
            if (s.id === section)
                return Theme.t(s.label)
        return ""
    }

    // Índice de la línea que suena en `position` (segundos); -1 si no hay letra.
    function lineAt(position) {
        let current = -1
        for (let i = 0; i < lyrics.length && lyrics[i].t <= position; ++i)
            current = i
        return lyrics.length ? Math.max(0, current) : -1
    }
}
