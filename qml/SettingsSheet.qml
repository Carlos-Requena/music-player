import QtQuick
import QtQuick.Dialogs
import QtQuick.Shapes
import app.musicplayer

// Opciones, agrupadas por categorías (barra lateral): cuenta, reproducción, apariencia, vistas
// y plugins.
Item {
    id: root

    property bool open: false
    property Item backdrop: null
    signal closed()
    // Instalar la versión nueva (o abrir su página, si esta copia no se instala sola).
    signal updateRequested()

    property real shown: open ? 1 : 0
    Behavior on shown {
        enabled: !Theme.reducedMotion
        NumberAnimation {
            duration: root.open ? Theme.animNormal : Theme.animExit
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.easeOutCurve
        }
    }
    visible: shown > 0.001

    // El panel de la hoja (la mascota se apoya en su borde inferior izquierdo).
    readonly property Item panel: sheet

    // Categoría que se ve (se recuerda mientras la app sigue abierta).
    property string category: "cuenta"
    // Búsqueda instantánea sobre todas las opciones (esenciales y avanzadas).
    property string searchQuery: ""
    readonly property bool searchActive: searchQuery.trim() !== ""
    // Acordeones «Avanzado» abiertos por categoría (y ajustes finos del decorado).
    property var advancedOpen: ({})
    property bool decorDetailsOpen: false
    readonly property var categories: [
        { id: "cuenta", label: "Cuenta", icon: Theme.iconAccount },
        { id: "reproduccion", label: "Reproducción", icon: Theme.iconPlay },
        { id: "apariencia", label: "Apariencia", icon: Theme.iconImage },
        { id: "vistas", label: "Vistas", icon: Theme.iconMuro },
        { id: "letra", label: "Letra", icon: Theme.iconLyrics },
        { id: "plugins", label: "Plugins", icon: Theme.iconPlug }
    ]
    readonly property var categoryLabels: ({
        reproduccion: "Reproducción",
        apariencia: "Apariencia",
        decorado: "Decorado",
        vistas: "Vistas",
        letra: "Letra"
    })
    onCategoryChanged: {
        settingsFlick.contentY = 0
        if (searchActive)
            clearSearch()
    }
    onOpenChanged: if (!open) clearSearch()

    function clearSearch() {
        searchQuery = ""
        if (searchInput.text !== "")
            searchInput.text = ""
    }

    function handleEscape() {
        if (searchActive)
            clearSearch()
        else
            root.closed()
    }

    function isAdvancedOpen(cat) {
        return advancedOpen[cat] === true
    }

    function toggleAdvanced(cat) {
        const copy = Object.assign({}, advancedOpen)
        copy[cat] = !copy[cat]
        advancedOpen = copy
    }

    function normalizeSearch(text) {
        return (text || "").toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "")
    }

    function matchesSearch(row, needle) {
        if (needle === "")
            return false
        if (normalizeSearch(row.label).indexOf(needle) >= 0 || normalizeSearch(Theme.t(row.label)).indexOf(needle) >= 0)
            return true
        if (normalizeSearch(row.hint || "").indexOf(needle) >= 0 || normalizeSearch(Theme.t(row.hint || "")).indexOf(needle) >= 0)
            return true
        if (normalizeSearch(row.key).indexOf(needle) >= 0)
            return true
        const catText = categoryLabels[row.cat] || row.cat
        if (normalizeSearch(catText).indexOf(needle) >= 0 || normalizeSearch(Theme.t(catText)).indexOf(needle) >= 0)
            return true
        if (row.options) {
            for (const opt of row.options)
                if (normalizeSearch(opt.label).indexOf(needle) >= 0 || normalizeSearch(Theme.t(opt.label)).indexOf(needle) >= 0)
                    return true
        }
        return false
    }

    readonly property var searchMatches: {
        const needle = normalizeSearch(searchQuery.trim())
        if (needle === "")
            return []
        return optionRows.filter(row => matchesSearch(row, needle))
    }

    function hasModifiedAdvanced(rows, revision) {
        for (const row of rows) {
            const val = AppSettings.opcion(row.key, revision)
            if (val !== "" && val !== row.fallback)
                return true
        }
        return false
    }

    function stepCategory(delta) {
        const at = categories.findIndex(c => c.id === category)
        category = categories[Math.max(0, Math.min(categories.length - 1, at + delta))].id
    }

    // Opciones sueltas (`AppSettings.opcion`), cada una en su categoría. Las marcadas `advanced: true`
    // se agrupan en el bloque plegable «Avanzado» de su categoría (siempre accesibles al buscar).
    readonly property var optionRows: [
        { cat: "reproduccion", key: "calidad", label: "Calidad del audio", hint: "Premium (256 kbps) necesita sesión y suscripción.", fallback: "alta",
          options: [{ id: "alta", label: "Alta · 160 kbps" }, { id: "premium", label: "Premium · 256 kbps" }] },
        { cat: "reproduccion", key: "clic", label: "Clic en una canción",
          hint: "En el Muro, el detalle, la cola y la temporal. Doble clic: un clic elige y el doble abre o hace sonar. Un clic: abre o suena al momento, y el nombre de lo que está bajo el ratón sale abajo.",
          fallback: "doble", options: [{ id: "doble", label: "Doble clic" }, { id: "uno", label: "Un clic" }] },
        { cat: "reproduccion", key: "normalizar", label: "Igualar el volumen",
          hint: "Todas las canciones suenan igual de fuertes, con la medida que da YouTube: baja las fuertes y sube un poco las flojas, sin aplastar la música.",
          fallback: "si", options: [{ id: "si", label: "Activado" }, { id: "no", label: "Desactivado" }] },
        { cat: "reproduccion", key: "fundido", label: "Fundido entre canciones",
          hint: "La que acaba se va apagando mientras entra la siguiente. Según la canción: escucha cada final, casi pegadas si acaba de golpe y solapadas si se apaga. Dentro de un mismo disco no se funde. Mientras dura usa unos 75 MB más.",
          fallback: "no", options: [{ id: "no", label: "No" }, { id: "cancion", label: "Según la canción" }, { id: "3", label: "3 s" }, { id: "6", label: "6 s" }, { id: "10", label: "10 s" }] },
        { cat: "reproduccion", key: "alAcabar", label: "Al acabar la cola",
          hint: "Cuando se termina un disco, una lista o tus descargas, sigue con música parecida a la última canción, sin repetir ninguna. En la cola se ve dónde empieza.",
          fallback: "seguir", options: [{ id: "seguir", label: "Seguir con algo parecido" }, { id: "parar", label: "Parar" }] },
        { cat: "reproduccion", key: "guardarOido", label: "Guardar lo que vas oyendo",
          hint: "Lo que escuchas se queda en este equipo y la próxima vez suena al momento y sin conexión. Al llegar al tope se borra solo lo que lleva más sin sonar. No toca tus descargas.",
          fallback: "2", options: [{ id: "no", label: "No" }, { id: "1", label: "1 GB" }, { id: "2", label: "2 GB" }, { id: "5", label: "5 GB" }, { id: "10", label: "10 GB" }] },
        { cat: "reproduccion", kind: "salida", key: "salida", label: "Salida de audio",
          hint: "Si la que eliges se desconecta, la música sigue por la del sistema y vuelve a ella cuando reaparece. También está en el clic derecho de la cápsula y en la bandeja.",
          fallback: "", options: [] },
        { cat: "reproduccion", key: "avisoCancion", label: "Avisar al cambiar de canción",
          hint: "Un aviso del sistema con el título, solo mientras la ventana está cerrada. El sistema puede pedirte permiso la primera vez.",
          fallback: "no", options: [{ id: "si", label: "Activado" }, { id: "no", label: "Desactivado" }], advanced: true },
        { cat: "reproduccion", key: "reanudar", label: "Al abrir la app",
          hint: "Tu cola y la canción donde la dejaste, en pausa o sonando. El volumen se recuerda siempre.",
          fallback: "pausa", options: [{ id: "pausa", label: "En pausa" }, { id: "sonando", label: "Sonando" }, { id: "no", label: "Vacía" }] },
        { cat: "reproduccion", key: "cerrar", label: "Al cerrar la ventana",
          hint: "Si hay música, sigue sonando y la app queda en la bandeja del sistema (la barra de menús en el Mac). Sin música, cerrar sale siempre.",
          fallback: "seguir", options: [{ id: "seguir", label: "Seguir sonando" }, { id: "salir", label: "Salir" }] },
        { cat: "reproduccion", kind: "ytdlp", key: "", label: "Actualizar yt-dlp",
          hint: "Es lo que consigue el audio cuando la vía rápida no basta. YouTube cambia a menudo: si las canciones dejan de sonar, actualízalo.",
          fallback: "", options: [] },
        { cat: "reproduccion", key: "actualizar", label: "Avisar de versiones nuevas",
          hint: "Pregunta a GitHub una vez al día. No se descarga nada hasta que pulsas «Actualizar»; entonces la app se cambia sola y vuelve a abrirse donde estabas.",
          fallback: "si", options: [{ id: "si", label: "Activado" }, { id: "no", label: "Desactivado" }], advanced: true },
        { cat: "reproduccion", key: "historial", label: "Registrar en YouTube Music",
          hint: "Con sesión, lo que escuchas cuenta como reproducción: entra en tu historial y tus recomendaciones, y suma para el artista. No retrasa el arranque. YouTube puede pausar otro dispositivo que suene a la vez con tu cuenta.",
          fallback: "si", options: [{ id: "si", label: "Activado" }, { id: "no", label: "Desactivado" }] },
        { cat: "reproduccion", key: "historia", label: "Guardar historia local",
          hint: "Guarda en este equipo cada escucha con su duración real, contexto y dispositivo para construir tu línea temporal, recopilaciones y patrones.",
          fallback: "", options: [{ id: "", label: "Sí" }, { id: "no", label: "No" }] },
        { cat: "reproduccion", key: "historiaCarpeta", label: "Carpeta compartida de historia",
          hint: "Carpeta de Google Drive, iCloud, OneDrive o Syncthing donde compartir los diarios entre tus equipos. El índice SQLite se queda siempre en local.",
          kind: "folder", fallback: "", options: [], advanced: true },
        { cat: "reproduccion", key: "ytdlp", label: "yt-dlp residente", hint: "Suena ~1 s antes; ocupa ~120 MB mientras navegas.", fallback: "si",
          options: [{ id: "si", label: "Activado" }, { id: "no", label: "Desactivado" }], advanced: true },

        { cat: "apariencia", key: "idioma", label: "Idioma",
          hint: "Idioma de la interfaz. La traducción y el romaji de la letra solo se muestran en español.",
          fallback: "es", options: [{ id: "es", label: "Español" }, { id: "en", label: "English" }, { id: "ja", label: "日本語" }] },
        { cat: "apariencia", key: "ambiente", label: "Modo ambiente",
          hint: "Suave y Tenue: un solo color; Tenue, apenas un velo. Plano: un color sólido, sin degradados (para pantallas antiguas). Fluido: la carátula desenfocada como fondo.",
          fallback: "si",
          options: [{ id: "si", label: "Vivo" }, { id: "suave", label: "Suave" }, { id: "tenue", label: "Tenue" }, { id: "plano", label: "Plano" }, { id: "fluido", label: "Fluido" }, { id: "no", label: "No" }] },
        { cat: "apariencia", key: "reproductor", label: "Reproductor",
          hint: "Horizonte: una cápsula que se abre al acercar el ratón y el progreso en una línea de luz en el borde de la ventana. Líquida: el progreso llena la cápsula. Barra: la barra fija de siempre.",
          fallback: "horizonte", options: [{ id: "horizonte", label: "Horizonte" }, { id: "liquida", label: "Líquida" }, { id: "barra", label: "Barra" }] },
        { cat: "apariencia", key: "inclinacion", label: "Vista inclinada",
          hint: "Cuánto se doblan hacia el ratón las carátulas, la Mesa de luz y el río de Historia. Con el ratón quieto no se mueve nada.",
          fallback: "muysuave", options: [{ id: "muysuave", label: "Muy suave" }, { id: "suave", label: "Suave" }, { id: "marcada", label: "Marcada" }, { id: "no", label: "No" }] },
        { cat: "apariencia", key: "barra", label: "Barra de reproducción",
          hint: "Solo con el reproductor «Barra». Clásica: la posición bajo los botones. Compacta: más baja, la posición arriba.",
          fallback: "islas", options: [{ id: "islas", label: "Islas" }, { id: "clasica", label: "Clásica" }, { id: "compacta", label: "Compacta" }], advanced: true },
        { cat: "apariencia", key: "esquinas", label: "Esquinas de las carátulas",
          hint: "Redondeadas: con el radio de la skin. Los artistas van siempre en círculo.",
          fallback: "redondeadas", options: [{ id: "redondeadas", label: "Redondeadas" }, { id: "cuadradas", label: "Cuadradas" }] },
        { cat: "apariencia", key: "desenfoque", label: "Desenfoque", hint: "Desactivarlo ahorra memoria y batería.", fallback: "si",
          options: [{ id: "si", label: "Activado" }, { id: "no", label: "Desactivado" }] },
        { cat: "apariencia", key: "ambienteMovimiento", label: "Movimiento del ambiente",
          hint: "Los focos pasean despacio mientras suena. Gasta ~5 % de CPU y unos 100 MB más de memoria; en Plano no se mueve.",
          fallback: "no", options: [{ id: "no", label: "No" }, { id: "sonando", label: "En Sonando" }, { id: "siempre", label: "Siempre" }], advanced: true },
        { cat: "apariencia", key: "movimiento", label: "Movimiento",
          hint: "Reducido desactiva escalas, desplazamientos y cascadas en toda la interfaz.",
          fallback: "normal", options: [{ id: "normal", label: "Normal" }, { id: "reducido", label: "Reducido" }], advanced: true },
        { cat: "apariencia", key: "rioFlujo", label: "Flujo del Río Cromático",
          hint: "Continuo: la corriente fluye despacio mientras miras la línea temporal de Historia (aislado del vidrio de la barra). Solo al interactuar: 0 % de CPU en reposo; se detiene al soltar.",
          fallback: "continuo", options: [{ id: "continuo", label: "Continuo" }, { id: "no", label: "Solo al interactuar" }], advanced: true },
        { cat: "apariencia", key: "mascotaContenido", label: "Mascota sobre el contenido",
          hint: "Se aparta: al acercar el ratón se agacha tras la barra y solo asoma la cabeza, que se puede seguir pinchando. Asomada: siempre así. De pie: siempre entera (tapa la esquina inferior izquierda).",
          fallback: "aparta", options: [{ id: "aparta", label: "Se aparta" }, { id: "asomada", label: "Asomada" }, { id: "pie", label: "De pie" }], advanced: true },

        { cat: "decorado", key: "decoradoSitios", label: "Dónde se ve",
          hint: "Discreto: vacíos, arranque, búsqueda, fin del Muro e Historia. Equilibrado: además «Sonando», escucha tranquila, panel, detalle, Inspeccionar, guardar y esta hoja. En toda la app: también Lomos, Cubeta, el mini y tenue detrás del contenido. Personalizado: cada zona a mano. Quieto: no gasta CPU.",
          fallback: "equilibrado", options: [{ id: "discreto", label: "Discreto" }, { id: "equilibrado", label: "Equilibrado" }, { id: "todo", label: "En toda la app" }, { id: "personal", label: "Personalizado" }] },
        { cat: "decorado", key: "decoradoPresencia", label: "Presencia",
          hint: "Lo visible que es en cada sitio. Nunca tapa texto ni controles.",
          fallback: "normal", options: [{ id: "sutil", label: "Sutil" }, { id: "normal", label: "Normal" }, { id: "destacada", label: "Destacada" }] },
        { cat: "decorado", key: "decoradoTamano", label: "Tamaño",
          hint: "Alto máximo en cada sitio; nunca más grande que el hueco ni que la imagen.",
          fallback: "medio", options: [{ id: "compacto", label: "Compacto" }, { id: "medio", label: "Medio" }, { id: "amplio", label: "Amplio" }] },
        { cat: "decorado", key: "decoradoLado", label: "Lado sin mascota",
          hint: "Con mascota va siempre a la derecha (ella, a la izquierda). Centro: solo en los vacíos.",
          fallback: "derecha", options: [{ id: "derecha", label: "Derecha" }, { id: "centro", label: "Centro" }, { id: "izquierda", label: "Izquierda" }] },
        { cat: "decorado", key: "decoradoNocturno", label: "Modo nocturno",
          hint: "De 22:00 a 07:00, un escalón más de presencia.",
          fallback: "no", options: [{ id: "no", label: "No" }, { id: "si", label: "Sí" }] },
        { cat: "decorado", key: "decoradoTranquila", label: "Escucha tranquila",
          hint: "En «Sonando», aparece en el margen libre tras ese tiempo sin mover el ratón ni pulsar teclas.",
          fallback: "45", options: [{ id: "no", label: "No" }, { id: "30", label: "30 s" }, { id: "45", label: "45 s" }, { id: "120", label: "2 min" }] },
        { cat: "decorado", key: "prisma", label: "Detalles prismáticos",
          hint: "Barra de progreso, «Me gusta», foco, pestañas, avisos, tirador y más con el degradado iridiscente de la llama, quieto. Con decorado: solo si el elegido trae sus colores «prisma».",
          fallback: "decorado", options: [{ id: "no", label: "No" }, { id: "decorado", label: "Con decorado" }, { id: "siempre", label: "Siempre" }] },

        { cat: "vistas", key: "vistaColecciones", label: "Vista de Álbumes y Playlists",
          hint: "Mesa de luz: fotos en perspectiva con regleta (por defecto). Baldas: pared de hasta tres baldas de lomos con atril a la izquierda. Lomos: estantería 3D clásica.",
          fallback: "mesa", options: [{ id: "mesa", label: "Mesa de luz" }, { id: "baldas", label: "Baldas" }, { id: "lomos", label: "Lomos" }] },
        { cat: "vistas", key: "cancionesDetalle", label: "Canciones de un álbum o una playlist",
          hint: "Lista: filas en dos columnas; en una playlist, la carátula grande cambia con la canción que señalas. Fichas: carátulas pequeñas en cuadrícula, con el estilo de «Fichas de un álbum» y «Fichas de una playlist».",
          fallback: "lista", options: [{ id: "lista", label: "Lista" }, { id: "fichas", label: "Fichas" }] },
        { cat: "vistas", key: "inicioProtagonista", label: "Protagonista en Inicio",
          hint: "La primera recomendación ocupa el sitio de cuatro y las demás la rodean.",
          fallback: "si", options: [{ id: "si", label: "Sí" }, { id: "no", label: "No" }], advanced: true },
        { cat: "vistas", key: "descargaEfecto", label: "Efecto al descargar",
          hint: "Cómo vuelve la carátula a la vida mientras baja la canción. Tinta: el color sube como un líquido. Surco: una aguja la graba en espiral. Revelado: aparece por cuadros.",
          fallback: "tinta", options: [{ id: "tinta", label: "Tinta" }, { id: "surco", label: "Surco" }, { id: "revelado", label: "Revelado" }] },
        { cat: "vistas", key: "detalleAlbum", label: "Detalle de un álbum",
          hint: "Clásica: carátula a la izquierda y canciones a la derecha. Escenario focal: pista elegida al centro con anillo radial y tarjetas vecinas.",
          fallback: "clasica", options: [{ id: "clasica", label: "Clásica" }, { id: "focal", label: "Escenario focal" }] },
        { cat: "vistas", key: "fichasAlbum", label: "Fichas de un álbum",
          hint: "Solo con «Fichas». Número: el número en grande sobre el color de la carátula. Carátula: con su número en una esquina. Píldoras: rejilla compacta estilo focal sin carrusel.",
          fallback: "numero", options: [{ id: "numero", label: "Número" }, { id: "caratula", label: "Carátula" }, { id: "pildoras", label: "Píldoras" }], advanced: true },
        { cat: "vistas", key: "fichasPlaylist", label: "Fichas de una playlist",
          hint: "Solo con «Fichas». Automático: si varias pistas seguidas comparten carátula, solo la primera la enseña. Carátula: todas con imagen. Número: el número en grande. Píldoras: rejilla compacta estilo focal.",
          fallback: "auto", options: [{ id: "auto", label: "Automático" }, { id: "caratula", label: "Carátula" }, { id: "numero", label: "Número" }, { id: "pildoras", label: "Píldoras" }], advanced: true },
        { cat: "vistas", key: "panel", label: "Panel de letra y cola", fallback: "derecha",
          options: [{ id: "izquierda", label: "Izquierda" }, { id: "derecha", label: "Derecha" }] },
        { cat: "vistas", key: "caratulas", label: "Carátulas del Muro", fallback: "medianas",
          options: [{ id: "pequenas", label: "Pequeñas" }, { id: "medianas", label: "Medianas" }, { id: "grandes", label: "Grandes" }], advanced: true },
        { cat: "vistas", key: "brillo", label: "Brillo al pasar el ratón",
          hint: "Las carátulas del Muro y las tarjetas de Explorar crecen y brillan con el color de su carátula. Con el teclado, la elegida sigue marcada.",
          fallback: "si", options: [{ id: "si", label: "Activado" }, { id: "no", label: "Desactivado" }], advanced: true },
        { cat: "vistas", key: "explorarFuente", label: "Fuente de Explorar",
          hint: "ListenBrainz: tus listas semanales y recomendaciones (conecta tu cuenta en Plugins). YouTube Music: novedades, listas de éxitos y ánimos.",
          fallback: "listenbrainz", options: [{ id: "listenbrainz", label: "ListenBrainz" }, { id: "youtube", label: "YouTube Music" }], advanced: true },
        { cat: "vistas", key: "sonando", label: "Pantalla Sonando", hint: "Grande: carátula sola y letra estrecha. Clásica: con el título y letra ancha.", fallback: "grande",
          options: [{ id: "grande", label: "Grande" }, { id: "clasica", label: "Clásica" }], advanced: true },
        { cat: "vistas", key: "sonandoTitulo", label: "Título en Sonando", hint: "Título y artista bajo la carátula. Automático: solo en la Clásica.", fallback: "auto",
          options: [{ id: "auto", label: "Automático" }, { id: "si", label: "Siempre" }, { id: "no", label: "Nunca" }], advanced: true },
        { cat: "vistas", key: "caratulaCalidad", label: "Carátula de «Sonando»",
          hint: "Máxima: al tamaño que ocupa en pantalla (hasta 2400 px); tarda hasta un segundo más la primera vez y usa más memoria. Alta: 1200 px.",
          fallback: "maxima", options: [{ id: "maxima", label: "Máxima" }, { id: "alta", label: "Alta" }], advanced: true },
        { cat: "vistas", key: "caratulaAnimada", label: "Carátula animada",
          hint: "En «Sonando», el vídeo de la carátula de Apple Music si el álbum lo tiene (se busca en Apple y se guarda, unos 6 MB por álbum). Necesita ffmpeg; con el vídeo a la vista, unos 10–15 MB y ~17 % de CPU más.",
          fallback: "no", options: [{ id: "no", label: "No" }, { id: "si", label: "Sí" }], advanced: true },
        { cat: "vistas", key: "zenRespiracion", label: "Respiración en Zen",
          hint: "Cuánto respira la carátula en el modo Zen. Suave es leve y ambiental; Marcada se nota más; No la deja quieta.",
          fallback: "suave", options: [{ id: "suave", label: "Suave" }, { id: "marcada", label: "Marcada" }, { id: "no", label: "No" }], advanced: true },
        { cat: "vistas", key: "zenRitmo", label: "Ritmo de la respiración",
          hint: "Con la música: más amplia y algo más rápida en los pasajes fuertes (mpv mide el nivel solo mientras respira). Pausado: siempre igual, lenta.",
          fallback: "musica", options: [{ id: "musica", label: "Con la música" }, { id: "pausado", label: "Pausado" }], advanced: true },

        { cat: "letra", key: "letraOrigen", label: "Origen de la letra",
          hint: "Automática elige la que trae el tiempo de cada palabra y la duración de la canción. NetEase y Kugou tienen mucho anime. En cada canción se cambia pulsando su nombre, bajo la letra.",
          fallback: "auto", options: [{ id: "auto", label: "Automática" }, { id: "lrclib", label: "LRCLIB" }, { id: "netease", label: "NetEase" }, { id: "kugou", label: "Kugou" }] },
        { cat: "letra", key: "letraTraduccion", label: "Traducción y romaji",
          hint: "Muestra el romaji y la traducción de NetEase y Kugou bajo cada línea (solo cuando el idioma de la app es español).",
          fallback: "si", options: [{ id: "si", label: "Todo" }, { id: "romaji", label: "Romaji" }, { id: "traduccion", label: "Traducción" }, { id: "no", label: "No" }] },
        { cat: "letra", key: "letraTamano", label: "Tamaño de la letra", hint: "El retraso se ajusta en cada canción, bajo su letra.", fallback: "mediana",
          options: [{ id: "pequena", label: "Pequeña" }, { id: "mediana", label: "Mediana" }, { id: "grande", label: "Grande" }, { id: "enorme", label: "Enorme" }] },
        { cat: "letra", key: "letraAlineacion", label: "Alineación de la letra", fallback: "centro",
          options: [{ id: "centro", label: "Centrada" }, { id: "izquierda", label: "A la izquierda" }] },
        { cat: "letra", key: "letraCalidad", label: "Calidad de la letra",
          hint: "CPU con la letra a la vista: Calidad y Equilibrado ~11 %, Bajo ~6 %. Con el fondo en movimiento, algo más.",
          fallback: "equilibrado", options: [{ id: "calidad", label: "Calidad" }, { id: "equilibrado", label: "Equilibrado" }, { id: "bajo", label: "Bajo" }], advanced: true },
        { cat: "letra", key: "letraSinTiempos", label: "Letra sin tiempo por palabra",
          hint: "Cuando la fuente solo da el tiempo de cada línea: iluminarla entera, o estimar el barrido (puede no encajar con la voz).",
          fallback: "linea", options: [{ id: "linea", label: "Línea entera" }, { id: "estimado", label: "Estimado" }], advanced: true },
        { cat: "letra", key: "letraFuente", label: "Fuente de la letra", fallback: "sistema",
          options: [{ id: "sistema", label: "Sistema" }, { id: "serif", label: "Serif" }, { id: "mono", label: "Mono" }], advanced: true },
        { cat: "letra", key: "letraPeso", label: "Grosor de la letra", fallback: "negrita",
          options: [{ id: "negrita", label: "Negrita" }, { id: "normal", label: "Normal" }], advanced: true }
    ]

    Keys.onEscapePressed: root.handleEscape()

    // Modo compacto (`Theme.compactSettings`): las descripciones no ocupan sitio en las filas; la
    // de la fila bajo el ratón sale en el pie de la hoja, sin mover nada.
    readonly property bool compact: Theme.compactSettings
    property string hint: ""
    function showHint(text, on) {
        if (on)
            hint = text || ""
        else if (hint === text)
            hint = ""
    }

    function scrollTo(y) {
        settingsFlick.contentY = Math.max(0, Math.min(y, settingsFlick.contentHeight - settingsFlick.height))
    }

    function scrollToEnd() {
        settingsFlick.contentY = Math.max(0, settingsFlick.contentHeight - settingsFlick.height)
    }

    readonly property var historiaEstado: {
        try {
            return Historia.estadoJson && Historia.estadoJson !== "{}" ? JSON.parse(Historia.estadoJson) : ({})
        } catch (error) {
            return ({})
        }
    }

    function shortPath(path) {
        if (!path || path === "")
            return Theme.t("Solo en este equipo")
        const sep = path.indexOf("\\") >= 0 ? "\\" : "/"
        const parts = path.split(/[\\/]/).filter(p => p.length > 0)
        if (parts.length <= 3)
            return path
        return "…" + sep + parts.slice(-3).join(sep)
    }

    // Selector de carpeta para sincronizar los diarios de Historia (solo existe mientras está abierto).
    Loader {
        id: historiaFolderDialogLoader
        active: false
        function openPicker() {
            active = true
            item.open()
        }
        sourceComponent: FolderDialog {
            title: Theme.t("Elegir carpeta compartida para los diarios de Historia")
            onAccepted: {
                const folder = selectedFolder.toString()
                historiaFolderDialogLoader.active = false
                if (folder !== "")
                    AppSettings.setOpcion("historiaCarpeta", folder)
            }
            onRejected: historiaFolderDialogLoader.active = false
        }
    }

    // Segmentos de un valor (regla de dos: lo elegido, en vidrio claro).
    component Segmented: Tabs {
        property var options: []
        property string value

        width: 380
        tabs: options
        current: value
        navigate: false
        fill: true
        well: true
    }

    component Heading: SectionLabel {}

    // Fila de una opción suelta (`optionRows`): nombre, descripción y segmentos (o selector de
    // carpeta). Con `showCategory`, enseña la sección a la que pertenece (resultados de búsqueda).
    component OptionRow: Item {
        id: optionRow
        required property var modelData
        property bool showCategory: false
        readonly property bool isFolder: modelData.kind === "folder"
        // Fila de «Actualizar yt-dlp»: la versión en uso y un botón.
        readonly property bool isYtdlp: modelData.kind === "ytdlp"
        // Fila de la salida de audio: la elegida y un botón que despliega las que hay.
        readonly property bool isSalida: modelData.kind === "salida"
        property bool desplegada: false
        readonly property bool isPlain: !isFolder && !isYtdlp && !isSalida
        Component.onCompleted: if (isYtdlp && AppSettings.ytdlpVersion === "") AppSettings.mirarYtdlp()
        readonly property string rawValue: isYtdlp ? "" : AppSettings.opcion(modelData.key, AppSettings.revision)
        readonly property string value: rawValue !== "" ? rawValue : modelData.fallback
        readonly property var carpetaEstado: isFolder && root.historiaEstado.carpetaCompartida ? root.historiaEstado.carpetaCompartida : null
        readonly property bool carpetaSinConexion: isFolder && rawValue !== "" && carpetaEstado !== null && carpetaEstado.carpeta === rawValue && carpetaEstado.disponible === false
        readonly property int carpetaEquipos: isFolder && carpetaEstado !== null && carpetaEstado.disponible && carpetaEstado.equipos ? carpetaEstado.equipos.length : 0

        readonly property var translatedOptions: !isPlain ? []
            : modelData.options.map(o => ({ id: o.id, label: modelData.key === "idioma" ? o.label : Theme.t(o.label) }))
        readonly property string translatedHint: modelData.hint !== undefined ? Theme.t(modelData.hint) : ""

        width: parent ? parent.width : 0
        readonly property real alto: Math.max(root.compact ? Theme.hit + 4 : Theme.hit + 8, optionLabels.implicitHeight)
        height: alto + (desplegada ? salidasLista.height + 8 : 0)

        HoverHandler {
            onHoveredChanged: root.showHint(optionRow.translatedHint, hovered)
        }

        Column {
            id: optionLabels
            y: (optionRow.alto - height) / 2
            width: Math.max(120, parent.width - (optionRow.isFolder ? optionFolderControls.width : optionRow.isYtdlp ? ytdlpButton.width
                                                 : optionRow.isSalida ? salidaButton.width : optionSegments.width) - 20)
            spacing: 2

            Row {
                width: parent.width
                spacing: 8

                Text {
                    width: Math.min(implicitWidth, parent.width - (categoryBadge.visible ? categoryBadge.width + 8 : 0))
                    text: Theme.t(optionRow.modelData.label)
                    color: Theme.text
                    font.pixelSize: Theme.fontBody
                    font.weight: Font.DemiBold
                    wrapMode: Text.WordWrap
                }

                Text {
                    id: categoryBadge
                    visible: optionRow.showCategory
                    anchors.verticalCenter: parent.verticalCenter
                    text: Theme.t(root.categoryLabels[optionRow.modelData.cat] || "")
                    color: Theme.textFaint
                    font.pixelSize: Theme.fontMini
                    font.weight: Font.Medium
                }
            }

            Text {
                width: parent.width
                visible: optionRow.isYtdlp && text !== ""
                text: AppSettings.ytdlpEstado !== "" ? AppSettings.ytdlpEstado
                    : AppSettings.ytdlpVersion === "" ? ""
                    : AppSettings.ytdlpPropio ? Theme.tf("Versión {0}, puesta al día por la app", AppSettings.ytdlpVersion)
                    : Theme.tf("Versión {0}, la instalada en el equipo", AppSettings.ytdlpVersion)
                color: Theme.accent
                font.pixelSize: Theme.fontSmall
                font.weight: Font.Medium
                wrapMode: Text.WordWrap
            }

            Text {
                width: parent.width
                visible: optionRow.isSalida
                text: Catalog.nombreSalida(Catalog.salidaElegida)
                color: Catalog.salidaElegida.falta ? Theme.error : Theme.accent
                font.pixelSize: Theme.fontSmall
                font.weight: Font.Medium
                elide: Text.ElideRight
            }

            Text {
                width: parent.width
                visible: optionRow.isFolder
                text: {
                    const base = root.shortPath(optionRow.rawValue)
                    if (optionRow.rawValue === "")
                        return base
                    if (optionRow.carpetaSinConexion)
                        return base + " · " + Theme.t("Sin conexión")
                    if (optionRow.carpetaEquipos > 1)
                        return base + " · " + Theme.tf("{0} equipos", optionRow.carpetaEquipos)
                    return base
                }
                color: optionRow.rawValue === "" ? Theme.textFaint
                     : optionRow.carpetaSinConexion ? Theme.error
                     : Theme.accent
                font.pixelSize: Theme.fontSmall
                font.weight: optionRow.rawValue !== "" ? Font.Medium : Font.Normal
                elide: Text.ElideMiddle
            }

            Text {
                width: parent.width
                visible: optionRow.modelData.hint !== undefined && !root.compact
                text: optionRow.translatedHint
                color: Theme.textMuted
                font.pixelSize: Theme.fontSmall
                wrapMode: Text.WordWrap
            }
        }

        Segmented {
            id: optionSegments
            visible: optionRow.isPlain
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            // Muchas y con una mucho más larga («Según la canción»): cada una con su ancho.
            fill: !(optionRow.translatedOptions.length > 4 && optionRow.translatedOptions.some(o => o.label.length > 12))
            width: !fill ? implicitWidth : Math.min(440, optionRow.width * 0.64, optionRow.translatedOptions.length
                            * (optionRow.translatedOptions.some(o => o.label.length > 20) ? 220 : optionRow.translatedOptions.some(o => o.label.length > 10) ? 165 : 112))
            options: optionRow.translatedOptions
            value: optionRow.value
            onPicked: id => AppSettings.setOpcion(optionRow.modelData.key, id)
        }

        PillButton {
            id: salidaButton
            visible: optionRow.isSalida
            anchors.right: parent.right
            y: (optionRow.alto - height) / 2
            text: optionRow.desplegada ? Theme.t("Ocultar") : Theme.t("Cambiar…")
            onClicked: optionRow.desplegada = !optionRow.desplegada
        }

        Column {
            id: salidasLista
            visible: optionRow.desplegada
            y: optionRow.alto + 8
            width: parent.width

            Repeater {
                model: optionRow.desplegada ? Catalog.salidas : []
                ChoiceRow {
                    required property var modelData
                    text: Catalog.nombreSalida(modelData)
                    chosen: modelData.elegida
                    onPicked: Catalog.eligeSalida(modelData.id)
                }
            }
        }

        PillButton {
            id: ytdlpButton
            visible: optionRow.isYtdlp
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            enabled: !AppSettings.ytdlpOcupado
            icon: Theme.iconRefresh
            text: AppSettings.ytdlpOcupado ? Theme.t("Actualizando…") : Theme.t("Actualizar")
            onClicked: AppSettings.actualizarYtdlp()
        }

        Row {
            id: optionFolderControls
            visible: optionRow.isFolder
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            PillButton {
                text: Theme.t("Elegir…")
                icon: Theme.iconFolder
                onClicked: historiaFolderDialogLoader.openPicker()
            }

            PillButton {
                visible: optionRow.rawValue !== ""
                text: Theme.t("Quitar")
                onClicked: AppSettings.setOpcion(optionRow.modelData.key, "")
            }
        }
    }

    // Una de varias en columna, con su marca: las salidas de audio y los modelos de auriculares.
    component ChoiceRow: Item {
        id: choice
        property string text
        property string detail
        property bool chosen: false
        property real indent: 0
        signal picked()

        width: parent ? parent.width : 0
        height: Theme.hit
        activeFocusOnTab: true

        Accessible.role: Accessible.RadioButton
        Accessible.name: detail === "" ? text : text + ", " + detail
        Accessible.checked: chosen
        Accessible.onPressAction: picked()
        Keys.onReturnPressed: picked()
        Keys.onSpacePressed: picked()

        Rectangle {
            anchors.fill: parent
            radius: Theme.radiusS
            color: choiceHover.hovered ? Theme.control : "transparent"
            Behavior on color { ColorAnimation { duration: Theme.animFast } }

            FocusRing {
                shown: choice.activeFocus
                corner: parent.radius
            }
        }

        Icon {
            x: 12 + choice.indent
            anchors.verticalCenter: parent.verticalCenter
            visible: choice.chosen
            path: Theme.iconCheck
            size: 16
            color: Theme.accent
        }

        Text {
            id: choiceText
            x: 40 + choice.indent
            width: Math.min(implicitWidth, parent.width - x - 12)
            anchors.verticalCenter: parent.verticalCenter
            text: choice.text
            color: Theme.text
            font.pixelSize: Theme.fontBase
            elide: Text.ElideRight
        }

        Text {
            anchors.left: choiceText.right
            anchors.leftMargin: 12
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignRight
            text: choice.detail
            color: Theme.textMuted
            font.pixelSize: Theme.fontSmall
            elide: Text.ElideRight
        }

        HoverHandler {
            id: choiceHover
            cursorShape: Qt.PointingHandCursor
        }

        TapHandler {
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: choice.picked()
        }
    }

    // Cabecera plegable para bloques avanzados o detallados (`Avanzado · N`, `Ajustes del decorado`).
    component DisclosureHeader: Item {
        id: disclosure
        property string title
        property int count: 0
        property bool expanded: false
        property bool modified: false
        signal toggled()

        width: parent ? parent.width : 0
        height: Theme.hit
        activeFocusOnTab: true

        Accessible.role: Accessible.Button
        Accessible.name: expanded ? Theme.tf("Plegar {0}", title) : Theme.tf("Desplegar {0}", title)
        Accessible.onPressAction: toggled()
        Keys.onReturnPressed: toggled()
        Keys.onSpacePressed: toggled()

        Rectangle {
            anchors.fill: parent
            radius: Theme.radiusM
            color: discHover.hovered ? Theme.control : Theme.glass
            border.width: 1
            border.color: discHover.hovered ? Theme.textFaint : Theme.glassBorder
            Behavior on color { ColorAnimation { duration: Theme.animFast } }
            Behavior on border.color { ColorAnimation { duration: Theme.animFast } }

            FocusRing {
                shown: disclosure.activeFocus
                corner: parent.radius
            }
        }

        Icon {
            id: discChevron
            x: 12
            anchors.verticalCenter: parent.verticalCenter
            path: Theme.iconDown
            size: 16
            color: Theme.textMuted
            rotation: disclosure.expanded ? 0 : -90
            Behavior on rotation {
                enabled: !Theme.reducedMotion
                NumberAnimation { duration: Theme.animFast; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOutCurve }
            }
        }

        Text {
            id: discLabel
            anchors.left: discChevron.right
            anchors.leftMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            text: disclosure.count > 0 ? disclosure.title + " · " + disclosure.count : disclosure.title
            color: Theme.text
            font.pixelSize: Theme.fontBase
            font.weight: Font.DemiBold
        }

        // Punto sutil cuando alguna opción plegada tiene un valor distinto al de fábrica.
        Rectangle {
            visible: disclosure.modified && !disclosure.expanded
            anchors.left: discLabel.right
            anchors.leftMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            width: 6
            height: 6
            radius: height / 2
            color: Theme.accent
        }

        Text {
            anchors.right: parent.right
            anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            text: disclosure.expanded ? Theme.t("Ocultar") : Theme.t("Mostrar")
            color: Theme.textFaint
            font.pixelSize: Theme.fontSmall
        }

        HoverHandler {
            id: discHover
            cursorShape: Qt.PointingHandCursor
        }

        TapHandler {
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: disclosure.toggled()
        }
    }

    // Encabezado con dos botones a la derecha: abrir la carpeta del usuario y recargar.
    component FolderHeading: Item {
        id: folderHeading
        property string text
        property string what
        signal openFolder()

        width: parent ? parent.width : 0
        height: Theme.hit

        Heading {
            anchors.verticalCenter: parent.verticalCenter
            text: folderHeading.text
        }

        Row {
            anchors.right: parent.right
            spacing: 8

            IconButton {
                icon: Theme.iconFolder
                label: Theme.tf("Abrir la carpeta de {0}", folderHeading.what)
                solid: true
                onClicked: folderHeading.openFolder()
            }

            IconButton {
                icon: Theme.iconReload
                label: Theme.tf("Recargar {0}", folderHeading.what)
                solid: true
                onClicked: AppSettings.recargarSkins()
            }
        }
    }

    // Aro de la tarjeta elegida (o con el foco), separado de ella por un hueco.
    component ChosenRing: Rectangle {
        property Item target
        x: target.x - 5
        y: target.y - 5
        width: target.width + 10
        height: target.height + 10
        radius: (target.radius || Theme.radiusM) + 5
        color: "transparent"
        border.width: 2
        border.color: Theme.text
    }

    // Miniatura de una skin con sus propios colores: barra de arriba, cuatro carátulas (la
    // primera, enfocada) y la barra de reproducción con su acento. Las de carpeta con fondo
    // lo muestran detrás.
    component SkinPreview: Rectangle {
        id: preview
        property var skin: ({})
        property bool hovered: false

        readonly property var colors: skin.colores || {}
        // Lo que falte en la skin, como en `Theme.pick`: el valor de Vidrio.
        readonly property color ink: colors.textoSecundario || "#BDFFFFFF" // fijo: valor de Vidrio
        readonly property real unit: width / 225
        readonly property real round: (skin.radio !== undefined ? skin.radio : 20) * unit
        function tone(alpha) {
            return Qt.tint(color, Qt.rgba(ink.r, ink.g, ink.b, alpha))
        }

        radius: Theme.radiusM
        color: colors.fondo || "#0A0C11" // fijo: valor de Vidrio
        border.width: 1
        border.color: hovered ? Theme.textFaint : (colors.bordeVidrio || Theme.glassBorder)
        clip: true
        transform: Translate {
            y: !Theme.reducedMotion && preview.hovered ? -2 : 0
            Behavior on y {
                enabled: !Theme.reducedMotion
                NumberAnimation {
                    duration: Theme.animPress
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.easeOutCurve
                }
            }
        }
        Behavior on border.color { ColorAnimation { duration: Theme.animFast } }

        Image {
            anchors.fill: parent
            anchors.margins: 1
            visible: source !== ""
            source: preview.skin.imagen || ""
            sourceSize.width: 2 * width
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            opacity: 0.6
        }

        Rectangle {
            x: parent.width * 0.07
            y: parent.height * 0.1
            width: parent.width * 0.37
            height: parent.height * 0.09
            radius: Math.min(height / 2, preview.round * 0.45)
            color: preview.tone(0.25)
        }

        Row {
            x: parent.width * 0.07
            y: parent.height * 0.34
            spacing: parent.width * 0.035

            Repeater {
                model: 4

                Rectangle {
                    required property int index
                    width: preview.height * 0.27
                    height: width
                    radius: preview.round * 0.3
                    color: preview.tone(index === 0 ? 0.36 : 0.2)
                }
            }
        }

        Rectangle {
            x: parent.width * 0.07
            y: parent.height * 0.76
            width: parent.width * 0.86
            height: parent.height * 0.14
            radius: Math.min(height / 2, preview.round * 0.45)
            color: preview.tone(0.14)

            Rectangle {
                x: parent.width * 0.03
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width * 0.33
                height: Math.max(2, parent.height * 0.17)
                radius: height / 2
                color: preview.colors.acento || Theme.accent
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.scrim
        opacity: root.shown
    }

    // La rueda no llega al escenario: la lista de opciones la usa si puede desplazarse y, si no
    // (al llegar al final, o fuera de ella), se queda aquí. Sin esto se desplazaba la sección de
    // debajo.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        onWheel: wheel => wheel.accepted = true
    }

    // Con Opciones abierta, el ratón no llega a lo de debajo: sin esto el Muro seguía brillando y
    // cambiando el nombre de abajo, y la navegación iluminaba sus pestañas a través del velo. Lo de
    // la hoja va encima y sigue reaccionando.
    HoverHandler {
        blocking: true
        cursorShape: Qt.ArrowCursor
    }

    // Un toque fuera de la hoja la cierra. Con agarre exclusivo (`ReleaseWithinBounds`) y todos
    // los botones: con el agarre pasivo de un `TapHandler` normal, el clic seguía hasta las
    // tarjetas de debajo (TRAMPAS, «Clics que atraviesan»). Lo de la hoja va antes con sus
    // propios gestores.
    TapHandler {
        acceptedButtons: Qt.AllButtons
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: (eventPoint, button) => {
            if (button !== Qt.LeftButton)
                return
            const local = sheet.mapFromItem(root, eventPoint.position.x, eventPoint.position.y)
            if (!sheet.contains(local))
                root.closed()
        }
    }

    // Sin escalar el vidrio con `backdrop` activo (ADR-26): solo opacidad y desplazamiento suave.
    Glass {
        id: sheet
        anchors.centerIn: parent
        width: Math.min(980, parent.width - 80)
        // Alto fijo: no da saltos al cambiar de categoría.
        height: Math.min(760, parent.height - 48)
        radius: Theme.radiusL
        tint: Theme.glassStrong
        backdrop: root.backdrop
        opacity: root.shown
        transform: Translate { y: Theme.reducedMotion ? 0 : (1 - root.shown) * 10 }

        // Decorado (zona «opciones»), tenue abajo a la derecha, debajo de todo lo de la hoja: la
        // mascota va abajo a la izquierda y nada de esto recibe clics. En Cuenta y Plugins tiene
        // su sitio propio (tarjeta de la cuenta, pie del ecualizador).
        Decorado {
            x: parent.width * 0.5
            width: parent.width * 0.5 - 8
            height: parent.height * 0.55
            y: parent.height - height - 8
            zona: "opciones"
            wanted: root.open && root.category !== "cuenta" && root.category !== "plugins"
            base: Theme.decorSettings
            cap: 0.32
        }

        Item {
            id: header
            x: 32
            y: 24
            width: parent.width - 64
            height: Theme.hit

            Text {
                id: titleText
                anchors.verticalCenter: parent.verticalCenter
                text: Theme.t("Opciones")
                color: Theme.text
                font.pixelSize: Theme.fontTitle
                font.weight: Font.Bold
            }

            // Buscador instantáneo sobre todas las categorías (esenciales y avanzadas).
            Item {
                id: searchBox
                anchors.left: titleText.right
                anchors.leftMargin: 24
                anchors.right: headerControls.left
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                height: Theme.hit

                TextField {
                    id: searchInput
                    anchors.fill: parent
                    placeholder: Theme.t("Buscar opción…")
                    onTextChanged: {
                        root.searchQuery = text
                        settingsFlick.contentY = 0
                    }
                }

                IconButton {
                    visible: root.searchActive
                    anchors.right: parent.right
                    anchors.rightMargin: 2
                    anchors.verticalCenter: parent.verticalCenter
                    icon: Theme.iconClose
                    iconSize: 14
                    label: Theme.t("Limpiar búsqueda")
                    onClicked: root.clearSearch()
                }
            }

            Row {
                id: headerControls
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 12

                // Hoja compacta: sin descripciones a la vista (salen en el pie al pasar el ratón).
                Segmented {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 220
                    options: [{ id: "no", label: Theme.t("Normal") }, { id: "si", label: Theme.t("Compacta") }]
                    value: root.compact ? "si" : "no"
                    onPicked: id => AppSettings.setOpcion("compacto", id)
                }

                IconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: Theme.iconClose
                    label: Theme.t("Cerrar")
                    solid: true
                    onClicked: root.closed()
                }
            }
        }

        // Categorías, como en los ajustes del sistema. ↑/↓ cambian de una a otra.
        Column {
            id: sidebar
            x: 20
            anchors.top: header.bottom
            anchors.topMargin: 22
            width: 196
            spacing: 4

            Keys.onUpPressed: root.stepCategory(-1)
            Keys.onDownPressed: root.stepCategory(1)

            Tabs {
                width: parent.width
                vertical: true
                navigate: true
                fontSize: Theme.fontBody
                tabs: root.categories.map(c => ({ id: c.id, label: Theme.t(c.label), icon: c.icon }))
                current: root.category
                onPicked: id => root.category = id
            }
        }

        Rectangle {
            x: sidebar.x + sidebar.width + 16
            anchors.top: sidebar.top
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 24
            width: 1
            color: Theme.glassBorder
        }

        Flickable {
            id: settingsFlick
            // Margen de 6 px a cada lado: el aro de la tarjeta elegida asoma de ella sin cortarse.
            x: sidebar.x + sidebar.width + 34
            anchors.top: sidebar.top
            anchors.bottom: parent.bottom
            anchors.bottomMargin: root.compact ? 24 + hintBar.height : 24
            width: parent.width - x - 26
            contentWidth: width
            contentHeight: content.implicitHeight + 12
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            WheelScroll { view: settingsFlick }

        Column {
            id: content
            x: 6
            y: 6
            width: settingsFlick.width - 12
            spacing: root.compact ? 18 : 26

            // Resultados de búsqueda instantánea en todas las categorías.
            Column {
                id: searchResultsSection
                visible: root.searchActive
                width: parent.width
                spacing: root.compact ? 6 : 12

                Heading {
                    text: root.searchMatches.length > 0
                        ? Theme.t("Resultados") + " · " + root.searchMatches.length
                        : Theme.t("Sin resultados")
                }

                Repeater {
                    model: root.searchActive ? root.searchMatches : []
                    OptionRow { showCategory: true }
                }

                EmptyState {
                    visible: root.searchActive && root.searchMatches.length === 0
                    width: parent.width
                    topPadding: 36
                    icon: Theme.iconSearch
                    text: Theme.tf("Ninguna opción coincide con «{0}».\nPrueba con ambiente, zen, letra, mesa, píldoras o yt-dlp.", root.searchQuery.trim())
                    action: Theme.t("Limpiar búsqueda")
                    onTriggered: root.clearSearch()
                }
            }

            Column {
                visible: !root.searchActive && root.category === "cuenta"
                id: accountSection
                width: parent.width
                spacing: 12

                // Windows: Firefox primero; Chrome, Edge y Brave cifran sus cookies de forma que
                // yt-dlp no siempre puede leerlas.
                readonly property var browsers: Qt.platform.os === "osx"
                    ? [{ id: "chrome", label: "Chrome" }, { id: "safari", label: "Safari" }, { id: "firefox", label: "Firefox" },
                       { id: "brave", label: "Brave" }, { id: "edge", label: "Edge" }]
                    : Qt.platform.os === "windows"
                    ? [{ id: "firefox", label: "Firefox" }, { id: "chrome", label: "Chrome" }, { id: "edge", label: "Edge" },
                       { id: "brave", label: "Brave" }]
                    : [{ id: "chrome", label: "Chrome" }, { id: "chromium", label: "Chromium" }, { id: "firefox", label: "Firefox" },
                       { id: "brave", label: "Brave" }, { id: "vivaldi", label: "Vivaldi" }]

                // Ventana propia de inicio de sesión (macOS, Windows con WebView2 y Linux con
                // qt6-webengine); importar
                // del navegador queda como alternativa (en macOS exige «Acceso total al disco»).
                readonly property bool webLogin: Account.webLogin
                property bool importing: !webLogin

                Heading { text: Theme.t("Cuenta") }

                Item {
                    id: accountCard
                    width: parent.width
                    height: Theme.hit + 8 + (accountMark.active ? 48 : 0)

                    readonly property bool marked: Theme.prismOn || accountMark.active

                    // Filo prismático arriba de la tarjeta (S24) con el prisma activo.
                    Rectangle {
                        visible: Theme.prismOn
                        width: parent.width
                        height: 2
                        radius: height / 2
                        gradient: Theme.prismGradient
                        opacity: 0.8
                    }

                    // La cara del decorado asoma desde abajo a la izquierda del botón (zona
                    // «opciones»), fundida hacia arriba.
                    Decorado {
                        id: accountMark
                        readonly property bool active: Theme.decoradoActivoEn("opciones")
                        anchors.right: actionButton.left
                        anchors.rightMargin: 12
                        anchors.bottom: parent.bottom
                        width: 150
                        height: parent.height - 4
                        zona: "opciones"
                        recorte: "cara"
                        maxHeight: 120
                        base: 0.7
                        edge: 0.08
                        fadeTop: 0.35
                        wanted: root.open && root.category === "cuenta"
                    }

                    // Avatar con aro prismático.
                    Rectangle {
                        id: avatar
                        visible: accountCard.marked
                        anchors.verticalCenter: parent.verticalCenter
                        width: 44
                        height: 44
                        radius: width / 2
                        color: Theme.control

                        Text {
                            anchors.centerIn: parent
                            visible: Account.signedIn && Account.name !== ""
                            text: Account.name.charAt(0).toUpperCase()
                            color: Theme.text
                            font.pixelSize: Theme.fontHeading
                            font.weight: Font.Bold
                        }

                        Icon {
                            anchors.centerIn: parent
                            visible: !Account.signedIn || Account.name === ""
                            path: Theme.iconAccount
                            size: 22
                            color: Theme.textMuted
                        }

                        Prisma {
                            visible: Theme.prismOn
                            anchors.fill: parent
                            anchors.margins: -3
                            radius: width / 2
                            lineWidth: 1.5
                            conical: true
                        }
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        x: accountCard.marked ? avatar.width + 16 : 0
                        width: parent.width - x - actionButton.width - 16 - (accountMark.active ? 162 : 0)
                        spacing: 2

                        Text {
                            width: parent.width
                            text: Account.signedIn ? Account.name : Theme.t("Sin sesión")
                            color: Theme.text
                            font.pixelSize: Theme.fontBody
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }

                        Text {
                            width: parent.width
                            text: Account.signedIn
                                ? Theme.t("Tu biblioteca, tus playlists y tus «Me gusta» de YouTube Music.")
                                : accountSection.webLogin
                                  ? Theme.t("Entra con tu cuenta de Google para ver tu biblioteca, tus playlists y tus «Me gusta».")
                                  : Theme.t("Usa la sesión de YouTube Music que ya tienes abierta en tu navegador.")
                            color: Theme.textMuted
                            font.pixelSize: Theme.fontSmall
                            wrapMode: Text.WordWrap
                        }
                    }

                    PillButton {
                        id: actionButton
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: Account.busy ? Theme.t("Conectando…") : (Account.signedIn ? Theme.t("Cerrar sesión") : Theme.t("Iniciar sesión"))
                        primary: !Account.signedIn
                        enabled: !Account.busy
                        onClicked: {
                            if (Account.signedIn)
                                Account.signOut()
                            else if (accountSection.webLogin)
                                Account.signInWeb()
                            else
                                Account.signIn()
                        }
                    }
                }

                Item {
                    visible: !Account.signedIn && accountSection.importing
                    width: parent.width
                    height: Theme.hit + 8

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Theme.t("Navegador")
                        color: Theme.text
                        font.pixelSize: Theme.fontBody
                        font.weight: Font.DemiBold
                    }

                    Segmented {
                        anchors.right: parent.right
                        width: 480
                        options: accountSection.browsers
                        value: Account.browser
                        onPicked: id => Account.browser = id
                    }
                }

                Text {
                    visible: text !== ""
                    width: parent.width
                    text: Account.message !== "" ? Account.message
                        : !Account.signedIn && !accountSection.webLogin && Qt.platform.os === "windows"
                          ? Theme.t("Para iniciar sesión en una ventana, vuelve a instalar el reproductor: falta musicplayer-login.exe.")
                        : !Account.signedIn && !accountSection.webLogin && Qt.platform.os !== "osx"
                          ? Theme.t("Para iniciar sesión en una ventana, instala qt6-webengine y vuelve a instalar el reproductor (scripts/instalar-linux.sh).")
                        : !Account.signedIn && Qt.platform.os === "windows" && accountSection.importing && Account.browser !== "firefox"
                          ? Theme.t("En Windows, Chrome, Edge y Brave suelen impedir que se lean sus cookies: si falla, usa Firefox o la ventana de inicio de sesión.")
                        : !Account.signedIn && Qt.platform.os === "osx" && accountSection.importing
                          ? (Account.browser === "safari"
                             ? Theme.t("macOS exige «Acceso total al disco» para leer los datos de Safari.")
                             : Theme.t("macOS puede pedir «Acceso total al disco» y permiso para la clave del navegador."))
                          : ""
                    color: Account.message !== "" && !Account.busy ? Theme.error : Theme.textMuted
                    font.pixelSize: Theme.fontSmall
                    wrapMode: Text.WordWrap
                }

                PillButton {
                    visible: Account.needsDiskAccess && Qt.platform.os === "osx"
                    text: Theme.t("Abrir «Acceso total al disco»")
                    onClicked: Account.openPrivacySettings()
                }

                Row {
                    visible: !Account.signedIn && accountSection.webLogin && !Account.busy
                    spacing: 12

                    PillButton {
                        visible: !accountSection.importing
                        text: Theme.t("Importar desde el navegador")
                        onClicked: accountSection.importing = true
                    }

                    PillButton {
                        visible: accountSection.importing
                        text: Theme.tf("Importar de {0}", (accountSection.browsers.find(b => b.id === Account.browser) || { label: Account.browser }).label)
                        onClicked: Account.signIn()
                    }

                    PillButton {
                        visible: accountSection.importing
                        text: Theme.t("Cancelar")
                        onClicked: accountSection.importing = false
                    }
                }

                // ── Llevarse los ajustes a otro equipo ──────────────────────────────────────
                Item { width: 1; height: 12 }

                Rectangle {
                    width: parent.width
                    height: 1
                    color: Theme.glassBorder
                }

                Item { width: 1; height: 6 }

                Heading { text: Theme.t("Tus ajustes en otro equipo") }

                Column {
                    id: copiaBlock
                    width: parent.width
                    spacing: 10

                    readonly property bool conCarpeta: AppSettings.opcion("historiaCarpeta", AppSettings.revision) !== ""
                    readonly property var copias: Catalog.parse(AppSettings.copias)
                    // Se busca al enseñarlo: otro equipo puede haber dejado una hace un momento.
                    readonly property bool mira: root.open && accountSection.visible
                    onMiraChanged: if (mira) AppSettings.mirarCopias()

                    Text {
                        width: parent.width
                        text: copiaBlock.conCarpeta
                            ? Theme.t("La copia va a tu carpeta compartida, la de la Historia. Lleva las opciones y tus skins, mascotas y decorados.")
                            : Theme.t("Guarda un archivo y tráelo en el otro equipo, o elige una carpeta compartida en Reproducción › Avanzado. Lleva las opciones y tus skins, mascotas y decorados.")
                        color: Theme.textMuted
                        font.pixelSize: Theme.fontSmall
                        wrapMode: Text.WordWrap
                    }

                    Text {
                        width: parent.width
                        text: Theme.t("Nunca salen de aquí tu cuenta, las claves de los plugins, la salida de audio ni las carpetas de este equipo.")
                        color: Theme.textMuted
                        font.pixelSize: Theme.fontSmall
                        wrapMode: Text.WordWrap
                    }

                    Row {
                        spacing: 10

                        PillButton {
                            text: Theme.t("Guardar una copia")
                            icon: Theme.iconExport
                            enabled: !AppSettings.copiaOcupada
                            onClicked: copiaBlock.conCarpeta ? AppSettings.guardarCopia("") : copiaDialogo.abre(true)
                        }

                        PillButton {
                            text: copiaBlock.conCarpeta ? Theme.t("Traer de un archivo…") : Theme.t("Traer…")
                            icon: Theme.iconImport
                            enabled: !AppSettings.copiaOcupada
                            onClicked: copiaDialogo.abre(false)
                        }

                        PillButton {
                            visible: AppSettings.copiaDeshacer
                            text: Theme.t("Deshacer lo traído")
                            enabled: !AppSettings.copiaOcupada
                            onClicked: AppSettings.deshacerCopia()
                        }
                    }

                    Column {
                        visible: copiaBlock.copias.length > 0
                        width: parent.width

                        Repeater {
                            model: copiaBlock.copias
                            ChoiceRow {
                                required property var modelData
                                text: Theme.tf("Traer los de {0}", modelData.equipo)
                                detail: Theme.hace(modelData.fecha)
                                onPicked: AppSettings.traerCopia(modelData.ruta)
                            }
                        }
                    }

                    // El selector de archivos solo existe mientras se usa.
                    Loader {
                        id: copiaDialogo
                        property bool guarda: false
                        active: false
                        function abre(guardar) {
                            guarda = guardar
                            active = true
                            item.open()
                        }
                        sourceComponent: FileDialog {
                            title: copiaDialogo.guarda ? Theme.t("Guardar una copia de los ajustes") : Theme.t("Traer una copia de los ajustes")
                            fileMode: copiaDialogo.guarda ? FileDialog.SaveFile : FileDialog.OpenFile
                            defaultSuffix: "zip"
                            nameFilters: [Theme.t("Copia de los ajustes (*.zip)")]
                            onAccepted: {
                                const elegido = selectedFile.toString(), guarda = copiaDialogo.guarda
                                copiaDialogo.active = false
                                if (guarda)
                                    AppSettings.guardarCopia(elegido)
                                else
                                    AppSettings.traerCopia(elegido)
                            }
                            onRejected: copiaDialogo.active = false
                        }
                    }
                }

                // ── Acerca de y diagnóstico ────────────────────────────────────────────────
                Item { width: 1; height: 12 }

                Rectangle {
                    width: parent.width
                    height: 1
                    color: Theme.glassBorder
                }

                Item { width: 1; height: 6 }

                Heading { text: Theme.t("Acerca de") }

                Column {
                    id: aboutBlock
                    width: parent.width
                    spacing: 10
                    property string diagStatus: ""

                    // Auxiliar oculto para copiar el diagnóstico al portapapeles sin dependencias extra.
                    TextEdit {
                        id: clipboardHelper
                        visible: false
                    }

                    Text {
                        width: parent.width
                        text: Theme.t("Reproductor de música") + "  v" + AppSettings.appVersion
                        color: Theme.text
                        font.pixelSize: Theme.fontBody
                        font.weight: Font.DemiBold
                    }

                    Text {
                        width: parent.width
                        text: Theme.t("Cliente ligero de escritorio para YouTube Music (Qt 6 / QML + Rust). Sin telemetría: solo pregunta a GitHub, una vez al día, si hay una versión nueva.")
                        color: Theme.textMuted
                        font.pixelSize: Theme.fontSmall
                        wrapMode: Text.WordWrap
                    }

                    Row {
                        spacing: 10

                        PillButton {
                            text: Theme.t("Buscar actualizaciones")
                            icon: Theme.iconRefresh
                            enabled: !AppSettings.updateBusy
                            onClicked: AppSettings.comprobarActualizacion(false)
                        }

                        PillButton {
                            visible: AppSettings.updateUrl !== ""
                            primary: true
                            enabled: !AppSettings.updateBusy
                            text: AppSettings.updateBusy ? Math.round(AppSettings.updateProgress * 100) + " %"
                                : AppSettings.updateInstallable ? Theme.tf("Actualizar a la {0}", AppSettings.updateVersion) : Theme.t("Abrir descarga")
                            onClicked: root.updateRequested()
                        }

                        PillButton {
                            text: Theme.t("Copiar diagnóstico")
                            onClicked: {
                                clipboardHelper.text = AppSettings.diagnostico()
                                clipboardHelper.selectAll()
                                clipboardHelper.copy()
                                aboutBlock.diagStatus = Theme.t("Diagnóstico copiado al portapapeles.")
                            }
                        }
                    }

                    Text {
                        visible: AppSettings.updateStatus !== "" || aboutBlock.diagStatus !== ""
                        width: parent.width
                        text: [AppSettings.updateStatus, aboutBlock.diagStatus].filter(s => s !== "").join("\n")
                        color: AppSettings.updateUrl !== "" ? Theme.accent : Theme.textMuted
                        font.pixelSize: Theme.fontSmall
                        wrapMode: Text.WordWrap
                    }
                }
            }

            Column {
                visible: !root.searchActive && root.category === "apariencia"
                id: skinSection
                width: parent.width
                spacing: 16

                readonly property var skins: Catalog.parse(AppSettings.skins)
                readonly property var chosenSkin: skins.find(skin => skin.id === AppSettings.skin) || skins[0] || null

                FolderHeading {
                    text: Theme.t("Skin")
                    what: Theme.t("skins")
                    onOpenFolder: Qt.openUrlExternally("file://" + encodeURI(AppSettings.carpetaSkins()))
                }

                Grid {
                    id: skinGrid
                    width: parent.width
                    // 5 por fila en modo normal (las cinco skins integradas en una fila), 6 en compacta.
                    columns: root.compact ? 6 : 5
                    columnSpacing: 16
                    rowSpacing: 20

                    Repeater {
                        model: skinSection.skins

                        Item {
                            id: skinCard
                            required property var modelData
                            readonly property bool chosen: AppSettings.skin === modelData.id

                            width: (skinSection.width - (skinGrid.columns - 1) * 16) / skinGrid.columns
                            height: preview.height + 10 + skinName.implicitHeight
                            activeFocusOnTab: true

                            Accessible.role: Accessible.RadioButton
                            Accessible.name: "Skin " + modelData.nombre
                            Accessible.checked: chosen
                            Accessible.onPressAction: AppSettings.elegirSkin(modelData.id)
                            Keys.onReturnPressed: AppSettings.elegirSkin(modelData.id)
                            Keys.onSpacePressed: AppSettings.elegirSkin(modelData.id)

                            SkinPreview {
                                id: preview
                                width: parent.width
                                height: Math.round(width * 0.57)
                                skin: skinCard.modelData
                                hovered: skinHover.hovered
                            }

                            ChosenRing {
                                target: preview
                                visible: skinCard.chosen || skinCard.activeFocus
                            }

                            Text {
                                id: skinName
                                anchors.top: preview.bottom
                                anchors.topMargin: 10
                                x: 4
                                width: parent.width - 4
                                text: skinCard.modelData.nombre
                                color: Theme.text
                                font.pixelSize: Theme.fontBody
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }

                            HoverHandler {
                                id: skinHover
                                cursorShape: Qt.PointingHandCursor
                            }

                            TapHandler {
                                id: skinTap
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: AppSettings.elegirSkin(skinCard.modelData.id)
                            }

                            scale: !Theme.reducedMotion && skinTap.pressed ? Theme.pressScale : 1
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
                }

                // Descripción de la elegida: «Vidrio: paneles translúcidos…».
                Text {
                    width: parent.width
                    visible: text !== "" && !root.compact
                    text: {
                        const skin = skinSection.chosenSkin
                        if (!skin || !skin.descripcion)
                            return ""
                        const desc = Theme.t(skin.descripcion)
                        return skin.nombre + ": " + (Theme.lang === "ja" ? desc : desc.charAt(0).toLowerCase() + desc.slice(1))
                    }
                    color: Theme.textMuted
                    font.pixelSize: Theme.fontSmall
                    wrapMode: Text.WordWrap
                }
            }

            // Mascotas: aparte de las skins, para combinarlas como se quiera. Cada una se ve con
            // su pose de reposo; «Añadir…» abre su carpeta.
            Column {
                visible: !root.searchActive && root.category === "apariencia"
                id: mascotSection
                width: parent.width
                spacing: 16

                readonly property var mascots: [{ id: "", nombre: Theme.t("Ninguna"), imagen: "" }]
                    .concat(Catalog.parse(AppSettings.mascotas))
                readonly property real tileWidth: root.compact ? 80 : 104
                readonly property real tileHeight: root.compact ? 60 : 78

                function openFolder() {
                    Qt.openUrlExternally("file://" + encodeURI(AppSettings.carpetaMascotas()))
                }

                FolderHeading {
                    text: Theme.t("Mascota")
                    what: Theme.t("mascotas")
                    onOpenFolder: mascotSection.openFolder()
                }

                Flow {
                    width: parent.width
                    spacing: 16

                    Repeater {
                        model: mascotSection.mascots

                        Item {
                            id: mascotCard
                            required property var modelData
                            readonly property bool chosen: AppSettings.mascota === modelData.id

                            width: mascotSection.tileWidth
                            height: tile.height + 10 + mascotName.implicitHeight
                            activeFocusOnTab: true

                            Accessible.role: Accessible.RadioButton
                            Accessible.name: "Mascota " + modelData.nombre
                            Accessible.description: modelData.descripcion || ""
                            Accessible.checked: chosen
                            Accessible.onPressAction: AppSettings.elegirMascota(modelData.id)
                            Keys.onReturnPressed: AppSettings.elegirMascota(modelData.id)
                            Keys.onSpacePressed: AppSettings.elegirMascota(modelData.id)

                            Rectangle {
                                id: tile
                                width: parent.width
                                height: mascotSection.tileHeight
                                radius: Theme.radiusM
                                color: mascotHover.hovered ? Theme.controlActive : Theme.control
                                border.width: 1
                                border.color: Theme.glassBorder

                                // Pose de reposo, reducida al recuadro (se decodifica a ese tamaño).
                                Image {
                                    anchors.fill: parent
                                    anchors.margins: 6
                                    visible: source !== ""
                                    source: mascotCard.modelData.imagen || ""
                                    sourceSize.height: 2 * height
                                    fillMode: Image.PreserveAspectFit
                                    asynchronous: true
                                    smooth: true
                                    mipmap: true
                                }
                            }

                            ChosenRing {
                                target: tile
                                visible: mascotCard.chosen || mascotCard.activeFocus
                            }

                            Text {
                                id: mascotName
                                anchors.top: tile.bottom
                                anchors.topMargin: 10
                                x: 4
                                width: parent.width - 4
                                text: mascotCard.modelData.nombre
                                color: Theme.text
                                font.pixelSize: Theme.fontBody
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }

                            HoverHandler {
                                id: mascotHover
                                cursorShape: Qt.PointingHandCursor
                            }

                            TapHandler {
                                id: mascotTap
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: AppSettings.elegirMascota(mascotCard.modelData.id)
                            }

                            scale: !Theme.reducedMotion && mascotTap.pressed ? Theme.pressScale : 1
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

                    // Añadir una: abre la carpeta de mascotas (una carpeta con mascota.json y
                    // sus PNG; el formato está en el README).
                    Item {
                        id: addMascot
                        width: mascotSection.tileWidth
                        height: addTile.height + 10 + addName.implicitHeight
                        activeFocusOnTab: true

                        Accessible.role: Accessible.Button
                        Accessible.name: "Añadir una mascota: abre la carpeta de mascotas"
                        Accessible.onPressAction: mascotSection.openFolder()
                        Keys.onReturnPressed: mascotSection.openFolder()
                        Keys.onSpacePressed: mascotSection.openFolder()

                        Item {
                            id: addTile
                            width: parent.width
                            height: mascotSection.tileHeight

                            Rectangle {
                                anchors.fill: parent
                                radius: Theme.radiusM
                                color: addHover.hovered ? Theme.control : "transparent"

                                FocusRing {
                                    shown: addMascot.activeFocus
                                    corner: parent.radius
                                }
                            }

                            Shape {
                                anchors.fill: parent

                                ShapePath {
                                    strokeColor: Theme.textFaint
                                    strokeWidth: 1.5
                                    strokeStyle: ShapePath.DashLine
                                    dashPattern: [3, 3]
                                    fillColor: "transparent"
                                    PathRectangle {
                                        x: 1
                                        y: 1
                                        width: addTile.width - 2
                                        height: addTile.height - 2
                                        radius: Theme.radiusM - 1
                                    }
                                }
                            }

                            Icon {
                                anchors.centerIn: parent
                                path: Theme.iconPlus
                                size: 22
                                color: Theme.textMuted
                            }
                        }

                        Text {
                            id: addName
                            anchors.top: addTile.bottom
                            anchors.topMargin: 10
                            x: 4
                            text: Theme.t("Añadir…")
                            color: Theme.textMuted
                            font.pixelSize: Theme.fontBody
                        }

                        HoverHandler {
                            id: addHover
                            cursorShape: Qt.PointingHandCursor
                        }

                        TapHandler {
                            gesturePolicy: TapHandler.ReleaseWithinBounds
                            onTapped: mascotSection.openFolder()
                        }
                    }
                }
            }

            // Decorados: una ilustración quieta para los vacíos y Opciones, aparte de la skin y
            // la mascota (`qml/Decorado.qml`). Cada miniatura se recorta como el decorado;
            // «Añadir…» abre su carpeta.
            Column {
                visible: !root.searchActive && root.category === "apariencia"
                id: decorSection
                width: parent.width
                spacing: 16

                readonly property var decors: [{ id: "", nombre: Theme.t("Ninguno"), imagen: "" }]
                    .concat(Catalog.parse(AppSettings.decorados))
                readonly property var chosenDecor: decors.find(decor => decor.id === AppSettings.decorado) || null
                readonly property real tileWidth: root.compact ? 80 : 104
                readonly property real tileHeight: root.compact ? 60 : 78

                function openFolder() {
                    Qt.openUrlExternally("file://" + encodeURI(AppSettings.carpetaDecorados()))
                }

                FolderHeading {
                    text: Theme.t("Decorado")
                    what: Theme.t("decorados")
                    onOpenFolder: decorSection.openFolder()
                }

                Flow {
                    width: parent.width
                    spacing: 16

                    Repeater {
                        model: decorSection.decors

                        Item {
                            id: decorCard
                            required property var modelData
                            readonly property bool chosen: AppSettings.decorado === modelData.id

                            width: decorSection.tileWidth
                            height: decorTile.height + 10 + decorName.implicitHeight
                            activeFocusOnTab: true

                            Accessible.role: Accessible.RadioButton
                            Accessible.name: "Decorado " + modelData.nombre
                            Accessible.description: modelData.autor ? "Arte de " + modelData.autor : ""
                            Accessible.checked: chosen
                            Accessible.onPressAction: AppSettings.elegirDecorado(modelData.id)
                            Keys.onReturnPressed: AppSettings.elegirDecorado(modelData.id)
                            Keys.onSpacePressed: AppSettings.elegirDecorado(modelData.id)

                            Rectangle {
                                id: decorTile
                                width: parent.width
                                height: decorSection.tileHeight
                                radius: Theme.radiusM
                                color: decorHover.hovered ? Theme.controlActive : Theme.control
                                border.width: 1
                                border.color: Theme.glassBorder
                                clip: true

                                // La imagen, recortada por luz como en la app (solo con la
                                // hoja abierta en Apariencia).
                                Decorado {
                                    anchors.fill: parent
                                    anchors.margins: 4
                                    align: Qt.AlignHCenter
                                    edge: 0.04
                                    source: decorCard.modelData.imagen || ""
                                    light: decorCard.modelData.mezcla !== "normal"
                                    threshold: typeof decorCard.modelData.umbral === "number"
                                        ? Math.max(0, Math.min(0.5, decorCard.modelData.umbral)) : 0.05
                                    wanted: root.open && root.category === "apariencia"
                                }

                                // «Ninguno»: el recuadro tachado.
                                Icon {
                                    anchors.centerIn: parent
                                    visible: decorCard.modelData.id === ""
                                    path: Theme.iconClose
                                    size: 22
                                    color: Theme.textFaint
                                }
                            }

                            ChosenRing {
                                target: decorTile
                                visible: decorCard.chosen || decorCard.activeFocus
                            }

                            Text {
                                id: decorName
                                anchors.top: decorTile.bottom
                                anchors.topMargin: 10
                                x: 4
                                width: parent.width - 4
                                text: decorCard.modelData.nombre
                                color: Theme.text
                                font.pixelSize: Theme.fontBody
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }

                            HoverHandler {
                                id: decorHover
                                cursorShape: Qt.PointingHandCursor
                            }

                            TapHandler {
                                id: decorTap
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: AppSettings.elegirDecorado(decorCard.modelData.id)
                            }

                            scale: !Theme.reducedMotion && decorTap.pressed ? Theme.pressScale : 1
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

                    // Añadir uno: abre la carpeta de decorados (una carpeta con decorado.json y
                    // su imagen; el formato está en el README).
                    Item {
                        id: addDecor
                        width: decorSection.tileWidth
                        height: addDecorTile.height + 10 + addDecorName.implicitHeight
                        activeFocusOnTab: true

                        Accessible.role: Accessible.Button
                        Accessible.name: "Añadir un decorado: abre la carpeta de decorados"
                        Accessible.onPressAction: decorSection.openFolder()
                        Keys.onReturnPressed: decorSection.openFolder()
                        Keys.onSpacePressed: decorSection.openFolder()

                        Item {
                            id: addDecorTile
                            width: parent.width
                            height: decorSection.tileHeight

                            Rectangle {
                                anchors.fill: parent
                                radius: Theme.radiusM
                                color: addDecorHover.hovered ? Theme.control : "transparent"

                                FocusRing {
                                    shown: addDecor.activeFocus
                                    corner: parent.radius
                                }
                            }

                            Shape {
                                anchors.fill: parent

                                ShapePath {
                                    strokeColor: Theme.textFaint
                                    strokeWidth: 1.5
                                    strokeStyle: ShapePath.DashLine
                                    dashPattern: [3, 3]
                                    fillColor: "transparent"
                                    PathRectangle {
                                        x: 1
                                        y: 1
                                        width: addDecorTile.width - 2
                                        height: addDecorTile.height - 2
                                        radius: Theme.radiusM - 1
                                    }
                                }
                            }

                            Icon {
                                anchors.centerIn: parent
                                path: Theme.iconPlus
                                size: 22
                                color: Theme.textMuted
                            }
                        }

                        Text {
                            id: addDecorName
                            anchors.top: addDecorTile.bottom
                            anchors.topMargin: 10
                            x: 4
                            text: Theme.t("Añadir…")
                            color: Theme.textMuted
                            font.pixelSize: Theme.fontBody
                        }

                        HoverHandler {
                            id: addDecorHover
                            cursorShape: Qt.PointingHandCursor
                        }

                        TapHandler {
                            gesturePolicy: TapHandler.ReleaseWithinBounds
                            onTapped: decorSection.openFolder()
                        }
                    }
                }

                // El elegido y su autor: «Ralsei, llama de mago · arte de …».
                Text {
                    width: parent.width
                    visible: text !== "" && !root.compact
                    text: {
                        const decor = decorSection.chosenDecor
                        if (!decor || decor.id === "")
                            return ""
                        return decor.nombre + (decor.autor ? " · " + Theme.tf("arte de {0}", decor.autor) : "")
                    }
                    color: Theme.textMuted
                    font.pixelSize: Theme.fontSmall
                    wrapMode: Text.WordWrap
                }
            }

            // Opciones del decorado (`cat: "decorado"` de `optionRows`), plegadas bajo «Ajustes
            // del decorado» para no recargar Apariencia, y dentro «Personalizar cada zona».
            Column {
                id: decorOptions
                visible: !root.searchActive && root.category === "apariencia"
                width: parent.width
                spacing: root.compact ? 6 : 12

                readonly property var decorRows: root.optionRows.filter(row => row.cat === "decorado")
                property bool zonesOpen: Theme.decorProfile === "personal"
                Connections {
                    target: Theme
                    function onDecorProfileChanged() {
                        if (Theme.decorProfile === "personal")
                            decorOptions.zonesOpen = true
                    }
                }
                // Selector de cada zona: «Principal», «Ninguno» y los demás decorados.
                readonly property var zonePicks: [{ id: "", label: Theme.t("Principal") }, { id: "ninguno", label: Theme.t("Ninguno") }]
                    .concat(Theme.decorList.filter(item => item.id !== AppSettings.decorado)
                            .map(item => ({ id: item.id, label: item.nombre })))

                DisclosureHeader {
                    title: Theme.t("Ajustes del decorado")
                    count: decorOptions.decorRows.length
                    expanded: root.decorDetailsOpen
                    modified: root.hasModifiedAdvanced(decorOptions.decorRows, AppSettings.revision)
                    onToggled: root.decorDetailsOpen = !root.decorDetailsOpen
                }

                Column {
                    visible: root.decorDetailsOpen
                    width: parent.width
                    spacing: root.compact ? 4 : 12

                    Repeater {
                        model: root.decorDetailsOpen ? decorOptions.decorRows : []
                        OptionRow {}
                    }

                    // Cabecera plegable de zonas.
                    Item {
                        id: zonesHeader
                    width: parent.width
                    height: Theme.hit
                    activeFocusOnTab: true

                    Accessible.role: Accessible.Button
                    Accessible.name: (decorOptions.zonesOpen ? "Plegar" : "Desplegar") + " «Personalizar cada zona»"
                    Accessible.onPressAction: decorOptions.zonesOpen = !decorOptions.zonesOpen
                    Keys.onReturnPressed: decorOptions.zonesOpen = !decorOptions.zonesOpen
                    Keys.onSpacePressed: decorOptions.zonesOpen = !decorOptions.zonesOpen

                    Rectangle {
                        anchors.fill: parent
                        radius: Theme.radiusM
                        color: zonesHover.hovered ? Theme.control : "transparent"

                        FocusRing {
                            shown: zonesHeader.activeFocus
                            corner: parent.radius
                        }
                    }

                    Icon {
                        id: zonesChevron
                        x: 8
                        anchors.verticalCenter: parent.verticalCenter
                        path: Theme.iconDown
                        size: 18
                        color: Theme.textMuted
                        rotation: decorOptions.zonesOpen ? 0 : -90
                        Behavior on rotation {
                            enabled: !Theme.reducedMotion
                            NumberAnimation { duration: Theme.animFast; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOutCurve }
                        }
                    }

                    Text {
                        anchors.left: zonesChevron.right
                        anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: Theme.t("Personalizar cada zona")
                        color: Theme.text
                        font.pixelSize: Theme.fontBody
                        font.weight: Font.DemiBold
                    }

                    Text {
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: {
                            const changed = Theme.decorZones.filter(zone => Theme.decoradoZonaElegida(zone.id) !== "").length
                            return changed === 0 ? Theme.t("Todas con el principal")
                                 : changed === 1 ? Theme.t("1 zona cambiada")
                                 : Theme.tf("{0} zonas cambiadas", changed)
                        }
                        color: Theme.textMuted
                        font.pixelSize: Theme.fontSmall
                    }

                    HoverHandler {
                        id: zonesHover
                        cursorShape: Qt.PointingHandCursor
                    }

                    TapHandler {
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: decorOptions.zonesOpen = !decorOptions.zonesOpen
                    }
                }

                Repeater {
                    model: decorOptions.zonesOpen ? Theme.decorZones : []

                    Item {
                        id: zoneRow
                        required property var modelData
                        readonly property string pick: Theme.decoradoZonaElegida(modelData.id)
                        readonly property bool lit: Theme.decoradoActivoEn(modelData.id)

                        width: parent.width
                        height: root.compact ? 48 : 56

                        HoverHandler {
                            onHoveredChanged: root.showHint(Theme.t(zoneRow.modelData.hint), hovered)
                        }

                        // Lo que se ve en esa zona, recortado como en la app.
                        Rectangle {
                            id: zoneThumb
                            x: 8
                            anchors.verticalCenter: parent.verticalCenter
                            width: 44
                            height: 44
                            radius: Theme.radiusS
                            color: Theme.well
                            border.width: 1
                            border.color: Theme.glassBorder
                            clip: true

                            Decorado {
                                anchors.fill: parent
                                anchors.margins: 3
                                zona: zoneRow.modelData.id
                                align: Qt.AlignHCenter
                                edge: 0.04
                                strength: 1
                                wanted: root.open && root.category === "apariencia"
                            }

                            Icon {
                                anchors.centerIn: parent
                                visible: !zoneRow.lit
                                path: Theme.iconClose
                                size: 16
                                color: Theme.textFaint
                            }
                        }

                        Column {
                            anchors.left: zoneThumb.right
                            anchors.leftMargin: 14
                            anchors.right: zoneSegments.left
                            anchors.rightMargin: 14
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2

                            Text {
                                width: parent.width
                                text: Theme.t(zoneRow.modelData.label)
                                color: Theme.text
                                font.pixelSize: Theme.fontBase
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }

                            Text {
                                width: parent.width
                                visible: !root.compact
                                text: zoneRow.pick === "" && !zoneRow.lit && AppSettings.decorado !== ""
                                    ? Theme.t("No entra en el perfil elegido") : Theme.t(zoneRow.modelData.hint)
                                color: Theme.textMuted
                                font.pixelSize: Theme.fontSmall
                                elide: Text.ElideRight
                            }
                        }

                        Segmented {
                            id: zoneSegments
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(zoneRow.width * 0.5, decorOptions.zonePicks.length * 104)
                            options: decorOptions.zonePicks
                            value: decorOptions.zonePicks.some(option => option.id === zoneRow.pick) ? zoneRow.pick : ""
                            onPicked: id => AppSettings.setOpcion("decoradoZona:" + zoneRow.modelData.id, id)
                        }
                    }
                }
                }
            }

            // Filas de opciones sueltas de la categoría elegida (ver `optionRows`):
            // esenciales a primera vista y bloque plegable «Avanzado» para el ajuste fino.
            Column {
                readonly property var rows: root.optionRows.filter(row => row.cat === root.category)
                readonly property var essentialRows: rows.filter(row => !row.advanced)
                readonly property var advancedRows: rows.filter(row => row.advanced === true)
                readonly property var headings: ({ reproduccion: "Reproducción", apariencia: "Aspecto", vistas: "Vistas y detalle", letra: "Letra" })
                readonly property var advancedTitles: ({
                    reproduccion: "Avanzado · Historia compartida y motor",
                    apariencia: "Avanzado · Movimiento y mascota",
                    vistas: "Avanzado · Muro, Explorar, Sonando y Zen",
                    letra: "Avanzado · Calidad y tipografía"
                })
                readonly property bool showAdvanced: root.isAdvancedOpen(root.category)

                id: optionSection
                visible: !root.searchActive && rows.length > 0
                width: parent.width
                spacing: root.compact ? 6 : 12

                Heading { text: Theme.t(optionSection.headings[root.category] || "") }

                Repeater {
                    model: optionSection.essentialRows
                    OptionRow {}
                }

                DisclosureHeader {
                    visible: optionSection.advancedRows.length > 0
                    title: Theme.t(optionSection.advancedTitles[root.category] || "Avanzado")
                    count: optionSection.advancedRows.length
                    expanded: optionSection.showAdvanced
                    modified: root.hasModifiedAdvanced(optionSection.advancedRows, AppSettings.revision)
                    onToggled: root.toggleAdvanced(root.category)
                }

                Column {
                    visible: optionSection.showAdvanced && optionSection.advancedRows.length > 0
                    width: parent.width
                    spacing: root.compact ? 4 : 12

                    Repeater {
                        model: optionSection.showAdvanced ? optionSection.advancedRows : []
                        OptionRow {}
                    }
                }
            }

            Column {
                visible: !root.searchActive && root.category === "plugins"
                id: pluginSection
                width: parent.width
                spacing: 12

                Heading { text: Theme.t("Plugins") }

                component Status: Text {
                    width: pluginSection.width
                    visible: text !== ""
                    color: Theme.textMuted
                    font.pixelSize: Theme.fontSmall
                    wrapMode: Text.WordWrap
                }

                component Toggle: Item {
                    id: toggle
                    property string label
                    property string hint
                    property bool on
                    signal changed(bool on)

                    width: pluginSection.width
                    height: root.compact ? Theme.hit + 4 : Theme.hit + 8

                    HoverHandler {
                        onHoveredChanged: root.showHint(toggle.hint, hovered)
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 400
                        spacing: 2

                        Text {
                            width: parent.width
                            elide: Text.ElideRight
                            text: toggle.label
                            color: Theme.text
                            font.pixelSize: Theme.fontBody
                            font.weight: Font.DemiBold
                        }

                        Text {
                            width: parent.width
                            visible: toggle.hint !== "" && !root.compact
                            text: toggle.hint
                            color: Theme.textMuted
                            font.pixelSize: Theme.fontSmall
                            elide: Text.ElideRight
                        }
                    }

                    Segmented {
                        anchors.right: parent.right
                        options: [{ id: "si", label: Theme.t("Activado") }, { id: "no", label: Theme.t("Desactivado") }]
                        value: toggle.on ? "si" : "no"
                        onPicked: id => toggle.changed(id === "si")
                    }
                }

                Toggle {
                    label: Theme.t("Controles del sistema")
                    hint: Qt.platform.os === "osx" ? Theme.t("Teclas multimedia y Centro de control.")
                        : Qt.platform.os === "windows" ? Theme.t("Teclas multimedia y el control multimedia de Windows.")
                        : Theme.t("Teclas multimedia y MPRIS (panel del escritorio).")
                    on: Plugins.mediaOn
                    onChanged: on => Plugins.setMedia(on)
                }

                Toggle {
                    label: "Discord"
                    hint: Theme.t("Muestra «Escuchando…» en tu perfil.")
                    on: Plugins.discordOn
                    onChanged: on => Plugins.setDiscord(on, discordId.text)
                }

                Column {
                    visible: Plugins.discordOn
                    width: parent.width
                    spacing: 8

                    TextField {
                        id: discordId
                        width: parent.width
                        text: Plugins.discordId
                        placeholder: Plugins.discordBuiltin ? Theme.t("Opcional: Application ID de otra aplicación de Discord")
                                                            : Theme.t("Application ID de tu aplicación de Discord")
                        onCommitted: text => {
                            if (text !== Plugins.discordId)
                                Plugins.setDiscord(true, text)
                        }
                    }

                    Status {
                        text: Plugins.discordStatus !== "" ? Plugins.discordStatus
                            : Plugins.discordBuiltin ? Theme.t("Automático: se conecta solo en cuanto abres Discord.")
                            : Theme.t("Esta compilación no trae ID de Discord: crea una aplicación gratis en discord.com/developers/applications y pega su «Application ID».")
                    }
                }

                Toggle {
                    label: "Last.fm"
                    hint: Plugins.lastfmUser !== "" ? Theme.tf("Conectado como {0}.", Plugins.lastfmUser) : Theme.t("Registra lo que escuchas (scrobbling).")
                    on: Plugins.lastfmOn
                    onChanged: on => {
                        if (on && Plugins.lastfmUser === "")
                            lastfmSetup.visible = true
                        else
                            Plugins.setLastfm(on)
                    }
                }

                Column {
                    id: lastfmSetup
                    visible: Plugins.lastfmUser === "" && (Plugins.lastfmOn || Plugins.lastfmPending)
                    width: parent.width
                    spacing: 8

                    Status {
                        text: Theme.t("Crea una clave de API gratis en last.fm/api/account/create y pega aquí la clave y el secreto.")
                    }

                    Row {
                        width: parent.width
                        spacing: 8

                        TextField {
                            id: lastfmKey
                            width: (parent.width - 8) / 2
                            text: Plugins.lastfmKey
                            placeholder: Theme.t("Clave de API")
                        }

                        TextField {
                            id: lastfmSecret
                            width: (parent.width - 8) / 2
                            secret: true
                            placeholder: Theme.t("Secreto compartido")
                        }
                    }

                    Row {
                        spacing: 8

                        PillButton {
                            text: Theme.t("Conectar con Last.fm")
                            primary: !Plugins.lastfmPending
                            onClicked: {
                                Plugins.setLastfmKeys(lastfmKey.text, lastfmSecret.text)
                                Plugins.lastfmConnect()
                            }
                        }

                        PillButton {
                            visible: Plugins.lastfmPending
                            primary: true
                            text: Theme.t("Ya lo he autorizado")
                            onClicked: Plugins.lastfmFinish()
                        }
                    }
                }

                Status { text: Plugins.lastfmStatus }

                PillButton {
                    visible: Plugins.lastfmUser !== ""
                    text: Theme.t("Desconectar Last.fm")
                    onClicked: Plugins.lastfmDisconnect()
                }

                Toggle {
                    label: "ListenBrainz"
                    hint: Plugins.listenbrainzUser !== "" ? Theme.tf("Conectado como {0}.", Plugins.listenbrainzUser)
                                                          : Theme.t("Tus escuchas dan forma a Explorar.")
                    on: Plugins.listenbrainzOn
                    onChanged: on => {
                        if (on && Plugins.listenbrainzUser === "")
                            listenbrainzSetup.visible = true
                        else
                            Plugins.setListenbrainz(on)
                    }
                }

                Column {
                    id: listenbrainzSetup
                    visible: false
                    width: parent.width
                    spacing: 8

                    Status {
                        text: Theme.t("Crea una cuenta gratis en listenbrainz.org, copia tu token de listenbrainz.org/settings y pégalo aquí. Tu historial de Last.fm se puede importar desde su web.")
                    }

                    Row {
                        width: parent.width
                        spacing: 8

                        TextField {
                            id: listenbrainzToken
                            width: parent.width - listenbrainzConnect.width - 8
                            secret: true
                            placeholder: Theme.t("Token de ListenBrainz")
                            onCommitted: text => Plugins.listenbrainzConnect(text)
                        }

                        PillButton {
                            id: listenbrainzConnect
                            text: Theme.t("Conectar")
                            primary: true
                            onClicked: Plugins.listenbrainzConnect(listenbrainzToken.text)
                        }
                    }

                    Connections {
                        target: Plugins
                        function onListenbrainzUserChanged() {
                            if (Plugins.listenbrainzUser !== "") {
                                listenbrainzSetup.visible = false
                                listenbrainzToken.text = ""
                            }
                        }
                    }
                }

                Status { text: Plugins.listenbrainzStatus }

                PillButton {
                    visible: Plugins.listenbrainzUser !== ""
                    text: Theme.t("Desconectar ListenBrainz")
                    onClicked: Plugins.listenbrainzDisconnect()
                }

                // Ecualizador y amplificador: filtros de mpv (`audio::effects_chain`), en su
                // propio proceso. Se guardan en `ecualizador`, `ecualizadorBandas`, `amplificador` y
                // `auriculares` o, si la salida que suena tiene el suyo, con las mismas claves dentro de
                // `ecualizadorSalida:<id>`. `Player.applyEffects` los pone en el audio que suena.
                Item {
                    id: effects
                    width: parent.width
                    height: 1

                    readonly property var freqs: ["31", "62", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"]
                    readonly property var presets: [
                        { id: "plano", label: "Plano", gains: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0] },
                        { id: "graves", label: "Graves", gains: [6, 5, 4, 2, 0, 0, 0, 0, 0, 0] },
                        { id: "voz", label: "Voz", gains: [-2, -1, 0, 2, 4, 4, 3, 1, 0, -1] },
                        { id: "agudos", label: "Agudos", gains: [0, 0, 0, 0, 0, 1, 2, 4, 5, 6] },
                        { id: "electronica", label: "Electrónica", gains: [5, 4, 1, 0, -2, 1, 0, 2, 4, 5] }
                    ]
                    readonly property string salida: Catalog.salidaActiva.id || "auto"
                    readonly property string clave: "ecualizadorSalida:" + salida
                    readonly property var suyo: leeJson(AppSettings.opcion("ecualizadorSalida:" + salida, AppSettings.revision))
                    readonly property bool conSuyo: suyo !== null && suyo.usa === true
                    readonly property var perfil: conSuyo ? suyo : ({
                        ecualizador: AppSettings.opcion("ecualizador", AppSettings.revision),
                        ecualizadorBandas: AppSettings.opcion("ecualizadorBandas", AppSettings.revision),
                        amplificador: AppSettings.opcion("amplificador", AppSettings.revision),
                        auriculares: AppSettings.opcion("auriculares", AppSettings.revision)
                    })
                    readonly property bool eqOn: perfil.ecualizador === "si"
                    // Corrección de unos auriculares: `{ modelo, fuente, ruta, bandas, previo, antes }`.
                    readonly property var correccion: leeJson(perfil.auriculares || "")
                    readonly property bool retocada: correccion !== null && !igual(correccion.bandas, gains)
                    // La que se está bajando.
                    property var pedida: null

                    function leeJson(texto) {
                        try {
                            return texto === "" ? null : JSON.parse(texto)
                        } catch (error) {
                            return null
                        }
                    }
                    function igual(unas, otras) {
                        return unas.every((g, i) => Math.abs(g - otras[i]) < 0.05)
                    }
                    // Guarda en el de esta salida o en el general, y lo pone en lo que suena.
                    function guarda(cambios) {
                        if (conSuyo)
                            AppSettings.setOpcion(clave, JSON.stringify(Object.assign({}, suyo, cambios)))
                        else
                            for (const que in cambios)
                                AppSettings.setOpcion(que, cambios[que])
                        Player.applyEffects()
                    }
                    // Lo suyo se conserva al volver al general, por si se vuelve a activar.
                    function usaSuyo(on) {
                        AppSettings.setOpcion(clave, JSON.stringify(Object.assign({}, suyo !== null ? suyo : perfil, { usa: on })))
                        Player.applyEffects()
                    }
                    function corrige(modelo, medicion) {
                        pedida = { clave: clave, modelo: modelo, fuente: medicion.fuente, ruta: medicion.ruta }
                        AppSettings.bajarCorreccion(medicion.ruta)
                    }
                    function quitaCorreccion() {
                        const antes = correccion.antes || {}
                        guarda({ auriculares: "", ecualizador: antes.ecualizador || "", ecualizadorBandas: antes.ecualizadorBandas || "" })
                    }
                    Connections {
                        target: AppSettings
                        function onCorreccionLista(ruta, texto) {
                            const p = effects.pedida, nueva = effects.leeJson(texto)
                            // Si mientras tanto ha cambiado la salida, no es para esta.
                            if (p === null || nueva === null || p.ruta !== ruta || p.clave !== effects.clave)
                                return
                            effects.pedida = null
                            const antes = effects.correccion !== null ? effects.correccion.antes
                                : { ecualizador: effects.perfil.ecualizador || "", ecualizadorBandas: effects.perfil.ecualizadorBandas || "" }
                            commit.stop()
                            effects.guarda({
                                ecualizador: "si", ecualizadorBandas: nueva.bandas.join(","),
                                auriculares: JSON.stringify({ modelo: p.modelo, fuente: p.fuente, ruta: ruta, bandas: nueva.bandas, previo: nueva.previo, antes: antes })
                            })
                        }
                    }

                    // Ganancias guardadas (dB); se editan en `gains` y se guardan sin prisa.
                    readonly property var stored: {
                        const raw = perfil.ecualizadorBandas || ""
                        const out = raw === "" ? [] : raw.split(",").map(v => Number(v) || 0)
                        while (out.length < 10)
                            out.push(0)
                        return out
                    }
                    readonly property real storedBoost: Number(perfil.amplificador) || 0
                    // Lo guardado cambia también al pasar a otra salida o al quitar una corrección.
                    onStoredChanged: if (!commit.running) gains = stored
                    onStoredBoostChanged: if (!commit.running) boost = storedBoost
                    onClaveChanged: {
                        commit.stop()
                        gains = stored
                        boost = storedBoost
                    }
                    property var gains: stored
                    property real boost: storedBoost
                    readonly property string preset: {
                        const found = presets.find(p => p.gains.every((g, i) => Math.abs(g - gains[i]) < 0.05))
                        return found ? found.id : ""
                    }

                    function setGain(band, value) {
                        const next = gains.slice()
                        next[band] = Math.round(value * 2) / 2
                        gains = next
                        commit.restart()
                    }
                    function setBoost(value) {
                        boost = Math.round(value * 2) / 2
                        commit.restart()
                    }
                    function label(db) {
                        return (db > 0 ? "+" : db < 0 ? "−" : "") + Theme.numero(Math.abs(db), Math.abs(db) % 1 ? 1 : 0)
                    }

                    // Guarda y aplica al soltar o tras una pausa: cambiar `af` corta el audio un
                    // instante, así que no se hace a cada píxel del arrastre.
                    Timer {
                        id: commit
                        interval: 250
                        onTriggered: {
                            const allZero = effects.gains.every(g => g === 0)
                            effects.guarda({
                                ecualizadorBandas: allZero ? "" : effects.gains.join(","),
                                amplificador: effects.boost === 0 ? "" : String(effects.boost)
                            })
                        }
                    }
                }

                Toggle {
                    label: Theme.t("Ecualizador")
                    hint: Theme.t("Diez bandas, de 31 Hz a 16 kHz.")
                    on: effects.eqOn
                    onChanged: on => effects.guarda({ ecualizador: on ? "si" : "" })
                }

                Toggle {
                    visible: effects.eqOn || effects.conSuyo
                    label: Catalog.salidaActiva.id === "" ? Theme.t("Solo para la salida del sistema") : Theme.tf("Solo para {0}", Catalog.salidaActiva.nombre)
                    hint: effects.conSuyo ? Theme.t("Ecualizador y corrección propios.")
                                          : Theme.t("Ahora usa el general.")
                    on: effects.conSuyo
                    onChanged: on => effects.usaSuyo(on)
                }

                Column {
                    visible: effects.eqOn
                    width: parent.width
                    spacing: 14

                    Segmented {
                        width: Math.min(parent.width, 560)
                        options: effects.presets.map(p => ({ id: p.id, label: Theme.t(p.label) }))
                        value: effects.preset
                        onPicked: id => {
                            // Otra curva: la corrección y su ganancia previa ya no pintan nada.
                            if (effects.correccion !== null)
                                effects.guarda({ auriculares: "" })
                            effects.gains = effects.presets.find(p => p.id === id).gains.slice()
                            commit.restart()
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: 210
                        radius: Theme.radiusM
                        color: Theme.well

                        // Línea del 0 dB.
                        Rectangle {
                            x: 16
                            width: parent.width - 32
                            y: 28 + 75
                            height: 1
                            color: Theme.glassBorder
                        }

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8

                            Repeater {
                                model: 10

                                Item {
                                    id: band
                                    required property int index
                                    readonly property real gain: effects.gains[index] || 0
                                    width: parent.width / 10
                                    height: parent.height

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        y: 8
                                        text: effects.label(band.gain)
                                        color: band.gain === 0 ? Theme.textMuted : Theme.text
                                        font.pixelSize: Theme.fontSmall
                                        font.weight: Font.DemiBold
                                        font.features: ({ "tnum": 1 })
                                    }

                                    // El deslizador de siempre, girado: arriba sube la banda.
                                    Slider {
                                        width: 150
                                        height: 44
                                        x: (band.width - width) / 2
                                        y: 28 + 75 - height / 2
                                        rotation: -90
                                        label: "Banda de " + effects.freqs[band.index] + " Hz"
                                        // Con el prisma, cada banda con su color de la llama:
                                        // de los graves (rosa) a los agudos.
                                        fill: Theme.prismOn ? Theme.prismAt(band.index / 9) : Theme.accent
                                        stepSize: 0.5 / (2 * 12)
                                        value: (band.gain + 12) / 24
                                        onMoved: v => effects.setGain(band.index, v * 24 - 12)
                                        Keys.onUpPressed: effects.setGain(band.index, Math.min(12, band.gain + 0.5))
                                        Keys.onDownPressed: effects.setGain(band.index, Math.max(-12, band.gain - 0.5))
                                    }

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        anchors.bottom: parent.bottom
                                        anchors.bottomMargin: 10
                                        text: effects.freqs[band.index]
                                        color: Theme.textMuted
                                        font.pixelSize: Theme.fontSmall
                                    }
                                }
                            }
                        }
                    }

                    // Corrección de AutoEq (`src/autoeq.rs`) para el modelo de auriculares que se busque.
                    Item {
                        id: cascos
                        width: parent.width
                        height: Math.max(Theme.hit + 8, cascosTexto.implicitHeight)
                        readonly property string hint: Theme.t("Busca tu modelo y carga la curva que lo deja plano, medida por AutoEq.")

                        HoverHandler { onHoveredChanged: root.showHint(cascos.hint, hovered) }

                        Column {
                            id: cascosTexto
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - cascosBusca.width - (cascosQuita.visible ? cascosQuita.width + 8 : 0) - 20
                            spacing: 2

                            Text {
                                width: parent.width
                                text: Theme.t("Corrección para auriculares")
                                color: Theme.text
                                font.pixelSize: Theme.fontBody
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }

                            Text {
                                width: parent.width
                                visible: effects.correccion !== null
                                text: effects.correccion === null ? ""
                                    : effects.retocada ? Theme.tf("A partir de {0}, con tus cambios", effects.correccion.modelo)
                                    : Theme.tf("Corrección: {0} · AutoEq", effects.correccion.modelo)
                                color: effects.retocada ? Theme.textMuted : Theme.accent
                                font.pixelSize: Theme.fontSmall
                                font.weight: Font.Medium
                                wrapMode: Text.WordWrap
                            }

                            Text {
                                width: parent.width
                                visible: effects.correccion !== null || !root.compact
                                text: effects.correccion === null ? cascos.hint
                                    : Theme.tf("Medida de {0}; baja {1} dB antes para no saturar", effects.correccion.fuente, Theme.numero(Math.abs(effects.correccion.previo), 1))
                                color: Theme.textMuted
                                font.pixelSize: Theme.fontSmall
                                wrapMode: Text.WordWrap
                            }
                        }

                        PillButton {
                            id: cascosQuita
                            visible: effects.correccion !== null
                            anchors.right: cascosBusca.left
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            text: Theme.t("Quitar")
                            onClicked: effects.quitaCorreccion()
                        }

                        TextField {
                            id: cascosBusca
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width: 260
                            placeholder: Theme.t("Tu modelo de auriculares")
                            onTextChanged: cascosEspera.restart()

                            Timer {
                                id: cascosEspera
                                interval: 350
                                onTriggered: AppSettings.buscarAuriculares(cascosBusca.text)
                            }
                        }
                    }

                    Status {
                        text: AppSettings.auricularesEstado !== "" ? AppSettings.auricularesEstado
                            : AppSettings.auricularesOcupado && !cascosLista.visible ? Theme.t("Buscando en AutoEq…")
                            : cascosLista.hallados !== null && cascosLista.hallados.length === 0 ? Theme.t("AutoEq no tiene ese modelo.") : ""
                    }

                    // Los modelos hallados; el elegido enseña debajo sus otras mediciones.
                    Column {
                        id: cascosLista
                        readonly property var hallados: effects.leeJson(AppSettings.auricularesHallados)
                        visible: hallados !== null && hallados.length > 0
                        width: parent.width

                        Repeater {
                            model: cascosLista.hallados || []

                            Column {
                                id: modelo
                                required property var modelData
                                readonly property bool elegido: effects.correccion !== null && effects.correccion.modelo === modelData.modelo
                                width: cascosLista.width

                                ChoiceRow {
                                    text: modelo.modelData.modelo
                                    detail: modelo.modelData.mediciones.length > 1
                                        ? Theme.tf("{0} y {1} más", modelo.modelData.mediciones[0].fuente, modelo.modelData.mediciones.length - 1)
                                        : modelo.modelData.mediciones[0].fuente
                                    chosen: modelo.elegido
                                    onPicked: effects.corrige(modelo.modelData.modelo, modelo.modelData.mediciones[0])
                                }

                                Repeater {
                                    model: modelo.elegido && modelo.modelData.mediciones.length > 1 ? modelo.modelData.mediciones : []
                                    ChoiceRow {
                                        required property var modelData
                                        indent: 28
                                        text: modelData.fuente
                                        chosen: effects.correccion !== null && effects.correccion.ruta === modelData.ruta
                                        onPicked: effects.corrige(modelo.modelData.modelo, modelData)
                                    }
                                }
                            }
                        }
                    }
                }

                Item {
                    id: boostRow
                    width: parent.width
                    height: root.compact ? Theme.hit + 4 : Theme.hit + 8

                    readonly property string hint: Theme.t("Sube el volumen por encima del 100 % para pistas flojas (hasta +12 dB).")

                    HoverHandler {
                        onHoveredChanged: root.showHint(boostRow.hint, hovered)
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 400
                        spacing: 2

                        Text {
                            text: Theme.t("Amplificador de volumen")
                            color: Theme.text
                            font.pixelSize: Theme.fontBody
                            font.weight: Font.DemiBold
                        }

                        Text {
                            width: parent.width
                            visible: !root.compact
                            text: boostRow.hint
                            color: Theme.textMuted
                            font.pixelSize: Theme.fontSmall
                            wrapMode: Text.WordWrap
                        }
                    }

                    Slider {
                        anchors.right: boostLabel.left
                        anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        width: 300
                        height: 44
                        label: Theme.t("Amplificador de volumen")
                        prism: Theme.prismOn
                        stepSize: 0.5 / 12
                        value: effects.boost / 12
                        onMoved: v => effects.setBoost(v * 12)
                    }

                    Text {
                        id: boostLabel
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: 64
                        horizontalAlignment: Text.AlignRight
                        text: effects.boost === 0 ? Theme.t("No") : "+" + effects.label(effects.boost).replace("+", "") + " dB"
                        color: effects.boost === 0 ? Theme.textMuted : Theme.text
                        font.pixelSize: Theme.fontBase
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                    }
                }

                // Pie del ecualizador (zona «opciones»): la figura entera a la derecha, junto al
                // amplificador. Solo con Plugins a la vista y el ecualizador encendido.
                Item {
                    width: parent.width
                    height: effects.eqOn && Theme.decoradoActivoEn("opciones") ? Math.round(150 * Theme.decorScale) : 0
                    visible: height > 0

                    Decorado {
                        id: eqFoot
                        anchors.fill: parent
                        zona: "opciones"
                        maxHeight: 150
                        minHeight: 60
                        base: 0.85
                        edge: 0.06
                        wanted: root.open && root.category === "plugins" && effects.eqOn
                    }
                }
            }
        }
        }

        // Pie de la hoja compacta: la descripción de la opción bajo el ratón, con fundido suave.
        Text {
            id: hintBar
            visible: root.compact
            x: settingsFlick.x + 6
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 18
            width: settingsFlick.width - 12
            height: root.compact ? 36 : 0
            verticalAlignment: Text.AlignVCenter
            text: root.hint !== "" ? root.hint : Theme.t("Pasa el ratón por una opción para ver qué hace.")
            color: root.hint !== "" ? Theme.textMuted : Theme.textFaint
            font.pixelSize: Theme.fontSmall
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            elide: Text.ElideRight

            Behavior on color { ColorAnimation { duration: Theme.animFast } }

            onTextChanged: if (!Theme.reducedMotion && root.compact) hintFade.restart()

            NumberAnimation {
                id: hintFade
                target: hintBar
                property: "opacity"
                from: 0.45
                to: 1
                duration: Theme.animFast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.easeOutCurve
            }
        }
    }
}
