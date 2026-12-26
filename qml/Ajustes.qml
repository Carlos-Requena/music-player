pragma Singleton
import QtQuick
import app.musicplayer

// Las opciones de la app: cuáles hay, en qué sección van, cómo están ahora y qué se dice de ellas. Las pintan
// `SettingsSheet` (la hoja) y `AjustesAqui` (las de una pantalla) con `LineaOpcion` (ADR-51).
//
// Una opción suelta (`AppSettings.opcion`) lleva `key`, `options` y `fallback`, y con eso basta. Las demás
// llevan `kind`, y aquí se dice qué valor enseñan (`valor`), si son un interruptor (`encendida`, `pon`) y cómo
// se vuelve a lo de fábrica; lo que enseñan al abrirse está en `LineaOpcion`.
QtObject {
    id: root

    readonly property var secciones: [
        { id: "sonido", label: "Sonido", icon: Theme.iconVolume },
        { id: "escuchar", label: "Escuchar", icon: Theme.iconPlay },
        { id: "aspecto", label: "Aspecto", icon: Theme.iconImage },
        { id: "pantallas", label: "Pantallas", icon: Theme.iconMuro },
        { id: "letra", label: "Letra", icon: Theme.iconLyrics },
        { id: "app", label: "La app", icon: Theme.iconMini },
        { id: "cuenta", label: "Cuenta", icon: Theme.iconAccount }
    ]
    // Las que se ajustan desde su pantalla (`AjustesAqui`), y la sección donde están todas.
    readonly property var pantallas: ({
        sonando: { titulo: "Sonando", seccion: "pantallas", claves: ["sonando", "sonandoTitulo", "panel", "caratulaCalidad", "caratulaAnimada", "ambiente", "ambienteMovimiento", "zenRespiracion", "zenRitmo"] },
        letra: { titulo: "Letra", seccion: "letra", claves: ["letraTamano", "letraAlineacion", "letraFuente", "letraPeso", "letraTraduccion", "letraOrigen", "letraSinTiempos", "letraCalidad"] },
        colecciones: { titulo: "Álbumes y playlists", seccion: "pantallas", claves: ["vistaColecciones", "esquinas", "cancionesDetalle", "detalleAlbum", "fichasAlbum", "fichasPlaylist", "descargaEfecto"] }
    })

    // En su orden. El `id` es la `key`, o el `kind` si no se dice otro. `grupo`: el rótulo sobre la primera que lo lleva. `otras`: palabras con las que también se
    // encuentra. `crudo`: el nombre no se traduce.
    readonly property var lista: [
        { cat: "sonido", key: "calidad", label: "Calidad del audio",
          hint: "Premium (256 kbps) necesita sesión y suscripción.",
          fallback: "alta", options: [{ id: "alta", label: "Alta · 160 kbps" }, { id: "premium", label: "Premium · 256 kbps" }] },
        { cat: "sonido", key: "salida", label: "Salida de audio", kind: "salida",
          hint: "Si la que eliges se desconecta, la música sigue por la del sistema y vuelve a ella cuando reaparece. También está en el clic derecho de la cápsula y en la bandeja." },
        { cat: "sonido", key: "normalizar", label: "Igualar el volumen",
          hint: "Todas las canciones suenan igual de fuertes, con la medida que da YouTube: baja las fuertes y sube un poco las flojas, sin aplastar la música.",
          fallback: "si", options: [{ id: "si", label: "Activado" }, { id: "no", label: "Desactivado" }] },
        { cat: "sonido", key: "fundido", label: "Fundido entre canciones",
          hint: "La que acaba se va apagando mientras entra la siguiente. Según la canción: escucha cada final, casi pegadas si acaba de golpe y solapadas si se apaga. Dentro de un mismo disco no se funde. Mientras dura usa unos 75 MB más.",
          fallback: "no", options: [{ id: "no", label: "No" }, { id: "cancion", label: "Según la canción" }, { id: "3", label: "3 s" }, { id: "6", label: "6 s" }, { id: "10", label: "10 s" }] },
        { cat: "sonido", kind: "ecualizador", label: "Ecualizador", grupo: "Ajuste fino",
          hint: "Diez bandas, de 31 Hz a 16 kHz." },
        { cat: "sonido", kind: "suyo", label: "Solo para {0}", grupo: "Ajuste fino",
          hint: "Ecualizador y corrección propios." },
        { cat: "sonido", kind: "auriculares", label: "Corrección para auriculares", grupo: "Ajuste fino", otras: "cascos autoeq",
          hint: "Busca tu modelo y carga la curva que lo deja plano, medida por AutoEq." },
        { cat: "sonido", kind: "amplificador", label: "Amplificador de volumen", grupo: "Ajuste fino",
          hint: "Sube el volumen por encima del 100 % para pistas flojas (hasta +12 dB)." },
        { cat: "sonido", kind: "ritmo", label: "Velocidad y tono", grupo: "Ajuste fino", otras: "rapido lento semitonos" },
        { cat: "escuchar", key: "clic", label: "Clic en una canción",
          hint: "En el Muro, el detalle, la cola y la temporal. Doble clic: un clic elige y el doble abre o hace sonar. Un clic: abre o suena al momento, y el nombre de lo que está bajo el ratón sale abajo.",
          fallback: "doble", options: [{ id: "doble", label: "Doble clic" }, { id: "uno", label: "Un clic" }] },
        { cat: "escuchar", key: "alAcabar", label: "Al acabar la cola",
          hint: "Cuando se termina un disco, una lista o tus descargas, sigue con música parecida a la última canción, sin repetir ninguna. En la cola se ve dónde empieza.",
          fallback: "seguir", options: [{ id: "seguir", label: "Seguir con algo parecido" }, { id: "parar", label: "Parar" }] },
        { cat: "escuchar", key: "guardarOido", label: "Guardar lo que vas oyendo",
          hint: "Lo que escuchas se queda en este equipo y la próxima vez suena al momento y sin conexión. Al llegar al tope se borra solo lo que lleva más sin sonar. No toca tus descargas.",
          fallback: "2", options: [{ id: "no", label: "No" }, { id: "1", label: "1 GB" }, { id: "2", label: "2 GB" }, { id: "5", label: "5 GB" }, { id: "10", label: "10 GB" }] },
        { cat: "escuchar", key: "dj", label: "DJ invitado", grupo: "DJ invitado",
          hint: "Mete canciones suyas entre las tuyas, marcadas en la cola, y tu mascota dice por qué. Gemela: se parece a la que acaba de sonar. Del mismo: otra del mismo artista. De tu historia: una que oías mucho y hace meses que no.",
          fallback: "no", options: [{ id: "no", label: "No" }, { id: "gemela", label: "Gemela" }, { id: "mismo", label: "Del mismo" }, { id: "historia", label: "Tu historia" }] },
        { cat: "escuchar", key: "djCada", label: "Una del DJ cada…", grupo: "DJ invitado",
          hint: "Cuántas canciones tuyas suenan entre una suya y la siguiente.",
          fallback: "3", options: [{ id: "1", label: "1 tuya" }, { id: "2", label: "2 tuyas" }, { id: "3", label: "3 tuyas" }, { id: "5", label: "5 tuyas" }] },
        { cat: "aspecto", kind: "skin", label: "Skin", otras: "tema colores claro oscuro" },
        { cat: "aspecto", key: "reproductor", label: "Reproductor",
          hint: "Horizonte: una cápsula que se abre al acercar el ratón y el progreso en una línea de luz en el borde de la ventana. Líquida: el progreso llena la cápsula. Barra: la barra fija de siempre.",
          fallback: "horizonte", options: [{ id: "horizonte", label: "Horizonte" }, { id: "liquida", label: "Líquida" }, { id: "barra", label: "Barra" }] },
        { cat: "aspecto", key: "barra", label: "Barra de reproducción",
          hint: "Solo con el reproductor «Barra». Clásica: la posición bajo los botones. Compacta: más baja, la posición arriba.",
          fallback: "islas", options: [{ id: "islas", label: "Islas" }, { id: "clasica", label: "Clásica" }, { id: "compacta", label: "Compacta" }] },
        { cat: "aspecto", key: "esquinas", label: "Esquinas de las carátulas",
          hint: "Redondeadas: con el radio de la skin. Los artistas van siempre en círculo.",
          fallback: "redondeadas", options: [{ id: "redondeadas", label: "Redondeadas" }, { id: "cuadradas", label: "Cuadradas" }] },
        { cat: "aspecto", key: "ambiente", label: "Modo ambiente", grupo: "Fondo y movimiento",
          hint: "Suave y Tenue: un solo color; Tenue, apenas un velo. Plano: un color sólido, sin degradados (para pantallas antiguas). Fluido: la carátula desenfocada como fondo.",
          fallback: "si", options: [{ id: "si", label: "Vivo" }, { id: "suave", label: "Suave" }, { id: "tenue", label: "Tenue" }, { id: "plano", label: "Plano" }, { id: "fluido", label: "Fluido" }, { id: "no", label: "No" }] },
        { cat: "aspecto", key: "ambienteMovimiento", label: "Movimiento del ambiente", grupo: "Fondo y movimiento",
          hint: "Los focos pasean despacio mientras suena. Gasta ~5 % de CPU y unos 100 MB más de memoria; en Plano no se mueve.",
          fallback: "no", options: [{ id: "no", label: "No" }, { id: "sonando", label: "En Sonando" }, { id: "siempre", label: "Siempre" }] },
        { cat: "aspecto", key: "desenfoque", label: "Desenfoque", grupo: "Fondo y movimiento",
          hint: "Desactivarlo ahorra memoria y batería.",
          fallback: "si", options: [{ id: "si", label: "Activado" }, { id: "no", label: "Desactivado" }] },
        { cat: "aspecto", key: "inclinacion", label: "Vista inclinada", grupo: "Fondo y movimiento",
          hint: "Cuánto se doblan hacia el ratón las carátulas, la Mesa de luz y el río de Historia. Con el ratón quieto no se mueve nada.",
          fallback: "muysuave", options: [{ id: "muysuave", label: "Muy suave" }, { id: "suave", label: "Suave" }, { id: "marcada", label: "Marcada" }, { id: "no", label: "No" }] },
        { cat: "aspecto", key: "brillo", label: "Brillo al pasar el ratón", grupo: "Fondo y movimiento",
          hint: "Las carátulas del Muro y las tarjetas de Explorar crecen y brillan con el color de su carátula. Con el teclado, la elegida sigue marcada.",
          fallback: "si", options: [{ id: "si", label: "Activado" }, { id: "no", label: "Desactivado" }] },
        { cat: "aspecto", key: "movimiento", label: "Movimiento", grupo: "Fondo y movimiento",
          hint: "Reducido desactiva escalas, desplazamientos y cascadas en toda la interfaz.",
          fallback: "normal", options: [{ id: "normal", label: "Normal" }, { id: "reducido", label: "Reducido" }] },
        { cat: "aspecto", kind: "mascota", label: "Mascota", grupo: "Mascota y decorado" },
        { cat: "aspecto", key: "mascotaContenido", label: "Mascota sobre el contenido", grupo: "Mascota y decorado",
          hint: "Se aparta: al acercar el ratón se agacha tras la barra y solo asoma la cabeza, que se puede seguir pinchando. Asomada: siempre así. De pie: siempre entera (tapa la esquina inferior izquierda).",
          fallback: "aparta", options: [{ id: "aparta", label: "Se aparta" }, { id: "asomada", label: "Asomada" }, { id: "pie", label: "De pie" }] },
        { cat: "aspecto", kind: "decorado", label: "Decorado", grupo: "Mascota y decorado", otras: "ilustracion fondo" },
        { cat: "aspecto", key: "decoradoSitios", label: "Dónde se ve", grupo: "Mascota y decorado",
          hint: "Discreto: vacíos, arranque, búsqueda, fin del Muro e Historia. Equilibrado: además «Sonando», escucha tranquila, panel, detalle, Inspeccionar, guardar y esta hoja. En toda la app: también Lomos, Cubeta, el mini y tenue detrás del contenido. Personalizado: cada zona a mano. Quieto: no gasta CPU.",
          fallback: "equilibrado", options: [{ id: "discreto", label: "Discreto" }, { id: "equilibrado", label: "Equilibrado" }, { id: "todo", label: "En toda la app" }, { id: "personal", label: "Personalizado" }] },
        { cat: "aspecto", key: "decoradoPresencia", label: "Presencia", grupo: "Mascota y decorado",
          hint: "Lo visible que es en cada sitio. Nunca tapa texto ni controles.",
          fallback: "normal", options: [{ id: "sutil", label: "Sutil" }, { id: "normal", label: "Normal" }, { id: "destacada", label: "Destacada" }] },
        { cat: "aspecto", key: "decoradoTamano", label: "Tamaño", grupo: "Mascota y decorado",
          hint: "Alto máximo en cada sitio; nunca más grande que el hueco ni que la imagen.",
          fallback: "medio", options: [{ id: "compacto", label: "Compacto" }, { id: "medio", label: "Medio" }, { id: "amplio", label: "Amplio" }] },
        { cat: "aspecto", key: "decoradoLado", label: "Lado sin mascota", grupo: "Mascota y decorado",
          hint: "Con mascota va siempre a la derecha (ella, a la izquierda). Centro: solo en los vacíos.",
          fallback: "derecha", options: [{ id: "derecha", label: "Derecha" }, { id: "centro", label: "Centro" }, { id: "izquierda", label: "Izquierda" }] },
        { cat: "aspecto", key: "decoradoNocturno", label: "Modo nocturno", grupo: "Mascota y decorado",
          hint: "De 22:00 a 07:00, un escalón más de presencia.",
          fallback: "no", options: [{ id: "no", label: "No" }, { id: "si", label: "Sí" }] },
        { cat: "aspecto", key: "decoradoTranquila", label: "Escucha tranquila", grupo: "Mascota y decorado",
          hint: "En «Sonando», aparece en el margen libre tras ese tiempo sin mover el ratón ni pulsar teclas.",
          fallback: "45", options: [{ id: "no", label: "No" }, { id: "30", label: "30 s" }, { id: "45", label: "45 s" }, { id: "120", label: "2 min" }] },
        { cat: "aspecto", kind: "zonas", label: "Personalizar cada zona", grupo: "Mascota y decorado" },
        { cat: "aspecto", key: "prisma", label: "Detalles prismáticos", grupo: "Mascota y decorado",
          hint: "Barra de progreso, «Me gusta», foco, pestañas, avisos, tirador y más con el degradado iridiscente de la llama, quieto. Con decorado: solo si el elegido trae sus colores «prisma».",
          fallback: "decorado", options: [{ id: "no", label: "No" }, { id: "decorado", label: "Con decorado" }, { id: "siempre", label: "Siempre" }] },
        { cat: "pantallas", key: "inicioProtagonista", label: "Protagonista en Inicio", grupo: "Inicio y Explorar",
          hint: "La primera recomendación ocupa el sitio de cuatro y las demás la rodean.",
          fallback: "si", options: [{ id: "si", label: "Sí" }, { id: "no", label: "No" }] },
        { cat: "pantallas", kind: "filas", label: "Filas de Inicio", grupo: "Inicio y Explorar",
          hint: "El orden en que salen. YouTube las cambia: las nuevas aparecen donde él las ponga. Y con clic derecho › «Guardar en…» › «Fijar en Inicio» pones lo tuyo encima de todas." },
        { cat: "pantallas", key: "caratulas", label: "Carátulas del Muro", grupo: "Inicio y Explorar",
          fallback: "medianas", options: [{ id: "pequenas", label: "Pequeñas" }, { id: "medianas", label: "Medianas" }, { id: "grandes", label: "Grandes" }] },
        { cat: "pantallas", key: "explorarFuente", label: "Fuente de Explorar", grupo: "Inicio y Explorar",
          hint: "ListenBrainz: tus listas semanales y recomendaciones (conéctalo en Opciones › Cuenta). YouTube Music: novedades, listas de éxitos y ánimos.",
          fallback: "listenbrainz", options: [{ id: "listenbrainz", label: "ListenBrainz" }, { id: "youtube", label: "YouTube Music" }] },
        { cat: "pantallas", key: "vistaColecciones", label: "Vista de Álbumes y Playlists", grupo: "Álbumes y playlists",
          hint: "Mesa de luz: fotos en perspectiva con regleta (por defecto). Baldas: pared de hasta tres baldas de lomos con atril a la izquierda. Lomos: estantería 3D clásica.",
          fallback: "mesa", options: [{ id: "mesa", label: "Mesa de luz" }, { id: "baldas", label: "Baldas" }, { id: "lomos", label: "Lomos" }] },
        { cat: "pantallas", key: "cancionesDetalle", label: "Canciones de un álbum o una playlist", grupo: "Álbumes y playlists",
          hint: "Lista: filas en dos columnas; en una playlist, la carátula grande cambia con la canción que señalas. Fichas: carátulas pequeñas en cuadrícula, con el estilo de «Fichas de un álbum» y «Fichas de una playlist».",
          fallback: "lista", options: [{ id: "lista", label: "Lista" }, { id: "fichas", label: "Fichas" }] },
        { cat: "pantallas", key: "detalleAlbum", label: "Detalle de un álbum", grupo: "Álbumes y playlists",
          hint: "Clásica: carátula a la izquierda y canciones a la derecha. Escenario focal: pista elegida al centro con anillo radial y tarjetas vecinas.",
          fallback: "clasica", options: [{ id: "clasica", label: "Clásica" }, { id: "focal", label: "Escenario focal" }] },
        { cat: "pantallas", key: "fichasAlbum", label: "Fichas de un álbum", grupo: "Álbumes y playlists",
          hint: "Solo con «Fichas». Número: el número en grande sobre el color de la carátula. Carátula: con su número en una esquina. Píldoras: rejilla compacta estilo focal sin carrusel.",
          fallback: "numero", options: [{ id: "numero", label: "Número" }, { id: "caratula", label: "Carátula" }, { id: "pildoras", label: "Píldoras" }] },
        { cat: "pantallas", key: "fichasPlaylist", label: "Fichas de una playlist", grupo: "Álbumes y playlists",
          hint: "Solo con «Fichas». Automático: si varias pistas seguidas comparten carátula, solo la primera la enseña. Carátula: todas con imagen. Número: el número en grande. Píldoras: rejilla compacta estilo focal.",
          fallback: "auto", options: [{ id: "auto", label: "Automático" }, { id: "caratula", label: "Carátula" }, { id: "numero", label: "Número" }, { id: "pildoras", label: "Píldoras" }] },
        { cat: "pantallas", key: "descargaEfecto", label: "Efecto al descargar", grupo: "Álbumes y playlists",
          hint: "Cómo vuelve la carátula a la vida mientras baja la canción. Tinta: el color sube como un líquido. Surco: una aguja la graba en espiral. Revelado: aparece por cuadros.",
          fallback: "tinta", options: [{ id: "tinta", label: "Tinta" }, { id: "surco", label: "Surco" }, { id: "revelado", label: "Revelado" }] },
        { cat: "pantallas", key: "sonando", label: "Pantalla Sonando", grupo: "Sonando",
          hint: "Grande: carátula sola y letra estrecha. Clásica: con el título y letra ancha.",
          fallback: "grande", options: [{ id: "grande", label: "Grande" }, { id: "clasica", label: "Clásica" }] },
        { cat: "pantallas", key: "sonandoTitulo", label: "Título en Sonando", grupo: "Sonando",
          hint: "Título y artista bajo la carátula. Automático: solo en la Clásica.",
          fallback: "auto", options: [{ id: "auto", label: "Automático" }, { id: "si", label: "Siempre" }, { id: "no", label: "Nunca" }] },
        { cat: "pantallas", key: "caratulaCalidad", label: "Carátula de «Sonando»", grupo: "Sonando",
          hint: "Máxima: al tamaño que ocupa en pantalla (hasta 2400 px); tarda hasta un segundo más la primera vez y usa más memoria. Alta: 1200 px.",
          fallback: "maxima", options: [{ id: "maxima", label: "Máxima" }, { id: "alta", label: "Alta" }] },
        { cat: "pantallas", key: "caratulaAnimada", label: "Carátula animada", grupo: "Sonando",
          hint: "En «Sonando», el vídeo de la carátula de Apple Music si el álbum lo tiene (se busca en Apple y se guarda, unos 6 MB por álbum). Necesita ffmpeg; con el vídeo a la vista, unos 10–15 MB y ~17 % de CPU más.",
          fallback: "no", options: [{ id: "no", label: "No" }, { id: "si", label: "Sí" }] },
        { cat: "pantallas", key: "panel", label: "Panel de letra y cola", grupo: "Sonando",
          fallback: "derecha", options: [{ id: "izquierda", label: "Izquierda" }, { id: "derecha", label: "Derecha" }] },
        { cat: "pantallas", key: "zenRespiracion", label: "Respiración en Zen", grupo: "Zen e Historia",
          hint: "Cuánto respira la carátula en el modo Zen. Suave es leve y ambiental; Marcada se nota más; No la deja quieta.",
          fallback: "suave", options: [{ id: "suave", label: "Suave" }, { id: "marcada", label: "Marcada" }, { id: "no", label: "No" }] },
        { cat: "pantallas", key: "zenRitmo", label: "Ritmo de la respiración", grupo: "Zen e Historia",
          hint: "Con la música: más amplia y algo más rápida en los pasajes fuertes (mpv mide el nivel solo mientras respira). Pausado: siempre igual, lenta.",
          fallback: "musica", options: [{ id: "musica", label: "Con la música" }, { id: "pausado", label: "Pausado" }] },
        { cat: "pantallas", key: "rioFlujo", label: "Flujo del Río Cromático", grupo: "Zen e Historia",
          hint: "Continuo: la corriente fluye despacio mientras miras la línea temporal de Historia (aislado del vidrio de la barra). Solo al interactuar: 0 % de CPU en reposo; se detiene al soltar.",
          fallback: "continuo", options: [{ id: "continuo", label: "Continuo" }, { id: "no", label: "Solo al interactuar" }] },
        { cat: "letra", key: "letraOrigen", label: "Origen de la letra",
          hint: "Automática elige la que trae el tiempo de cada palabra y la duración de la canción. NetEase y Kugou tienen mucho anime. En cada canción se cambia pulsando su nombre, bajo la letra.",
          fallback: "auto", options: [{ id: "auto", label: "Automática" }, { id: "lrclib", label: "LRCLIB" }, { id: "netease", label: "NetEase" }, { id: "kugou", label: "Kugou" }] },
        { cat: "letra", key: "letraTraduccion", label: "Traducción y romaji",
          hint: "Muestra el romaji y la traducción de NetEase y Kugou bajo cada línea (solo cuando el idioma de la app es español).",
          fallback: "si", options: [{ id: "si", label: "Todo" }, { id: "romaji", label: "Romaji" }, { id: "traduccion", label: "Traducción" }, { id: "no", label: "No" }] },
        { cat: "letra", key: "letraSinTiempos", label: "Letra sin tiempo por palabra",
          hint: "Cuando la fuente solo da el tiempo de cada línea: iluminarla entera, o estimar el barrido (puede no encajar con la voz).",
          fallback: "linea", options: [{ id: "linea", label: "Línea entera" }, { id: "estimado", label: "Estimado" }] },
        { cat: "letra", key: "letraTamano", label: "Tamaño de la letra", grupo: "Cómo se ve",
          hint: "El retraso se ajusta en cada canción, bajo su letra.",
          fallback: "mediana", options: [{ id: "pequena", label: "Pequeña" }, { id: "mediana", label: "Mediana" }, { id: "grande", label: "Grande" }, { id: "enorme", label: "Enorme" }] },
        { cat: "letra", key: "letraAlineacion", label: "Alineación de la letra", grupo: "Cómo se ve",
          fallback: "centro", options: [{ id: "centro", label: "Centrada" }, { id: "izquierda", label: "A la izquierda" }] },
        { cat: "letra", key: "letraFuente", label: "Fuente de la letra", grupo: "Cómo se ve",
          fallback: "sistema", options: [{ id: "sistema", label: "Sistema" }, { id: "serif", label: "Serif" }, { id: "mono", label: "Mono" }] },
        { cat: "letra", key: "letraPeso", label: "Grosor de la letra", grupo: "Cómo se ve",
          fallback: "negrita", options: [{ id: "negrita", label: "Negrita" }, { id: "normal", label: "Normal" }] },
        { cat: "letra", key: "letraCalidad", label: "Calidad de la letra", grupo: "Cómo se ve",
          hint: "CPU con la letra a la vista: Calidad y Equilibrado ~11 %, Bajo ~6 %. Con el fondo en movimiento, algo más.",
          fallback: "equilibrado", options: [{ id: "calidad", label: "Calidad" }, { id: "equilibrado", label: "Equilibrado" }, { id: "bajo", label: "Bajo" }] },
        { cat: "app", key: "idioma", label: "Idioma",
          hint: "Idioma de la interfaz. La traducción y el romaji de la letra solo se muestran en español.",
          fallback: "es", options: [{ id: "es", label: "Español" }, { id: "en", label: "English" }, { id: "ja", label: "日本語" }] },
        { cat: "app", key: "reanudar", label: "Al abrir la app",
          hint: "Tu cola y la canción donde la dejaste, en pausa o sonando. El volumen se recuerda siempre.",
          fallback: "pausa", options: [{ id: "pausa", label: "En pausa" }, { id: "sonando", label: "Sonando" }, { id: "no", label: "Vacía" }] },
        { cat: "app", key: "cerrar", label: "Al cerrar la ventana",
          hint: "Si hay música, sigue sonando y la app queda en la bandeja del sistema (la barra de menús en el Mac). Sin música, cerrar sale siempre.",
          fallback: "seguir", options: [{ id: "seguir", label: "Seguir sonando" }, { id: "salir", label: "Salir" }] },
        { cat: "app", key: "avisoCancion", label: "Avisar al cambiar de canción",
          hint: "Un aviso del sistema con el título, solo mientras la ventana está cerrada. El sistema puede pedirte permiso la primera vez.",
          fallback: "no", options: [{ id: "si", label: "Activado" }, { id: "no", label: "Desactivado" }] },
        { cat: "app", kind: "copia", label: "Tus ajustes en otro equipo", otras: "copia de seguridad exportar importar traer" },
        { cat: "app", kind: "acerca", label: "Versión", grupo: "Actualizaciones", otras: "acerca de actualizar diagnostico" },
        { cat: "app", key: "actualizar", label: "Avisar de versiones nuevas", grupo: "Actualizaciones",
          hint: "Pregunta a GitHub una vez al día. No se descarga nada hasta que pulsas «Actualizar»; entonces la app se cambia sola y vuelve a abrirse donde estabas.",
          fallback: "si", options: [{ id: "si", label: "Activado" }, { id: "no", label: "Desactivado" }] },
        { cat: "app", label: "Actualizar yt-dlp", kind: "actualizaYtdlp", grupo: "Actualizaciones",
          hint: "Es lo que consigue el audio cuando la vía rápida no basta. YouTube cambia a menudo: si las canciones dejan de sonar, actualízalo." },
        { cat: "app", key: "ytdlp", label: "yt-dlp residente", grupo: "Actualizaciones",
          hint: "Suena ~1 s antes; ocupa ~120 MB mientras navegas.",
          fallback: "si", options: [{ id: "si", label: "Activado" }, { id: "no", label: "Desactivado" }] },
        { cat: "cuenta", kind: "cuenta", id: "sesion", label: "YouTube Music", otras: "cuenta sesion iniciar cerrar google navegador cookies" },
        { cat: "cuenta", key: "historial", label: "Registrar en YouTube Music",
          hint: "Con sesión, lo que escuchas cuenta como reproducción: entra en tu historial y tus recomendaciones, y suma para el artista. No retrasa el arranque. YouTube puede pausar otro dispositivo que suene a la vez con tu cuenta.",
          fallback: "si", options: [{ id: "si", label: "Activado" }, { id: "no", label: "Desactivado" }] },
        { cat: "cuenta", kind: "sistema", label: "Controles del sistema", grupo: "Conexiones" },
        { cat: "cuenta", kind: "discord", label: "Discord", grupo: "Conexiones", crudo: true,
          hint: "Muestra «Escuchando…» en tu perfil." },
        { cat: "cuenta", kind: "lastfm", label: "Last.fm", grupo: "Conexiones", crudo: true, otras: "scrobbling" },
        { cat: "cuenta", kind: "listenbrainz", label: "ListenBrainz", grupo: "Conexiones", crudo: true, otras: "scrobbling" },
        { cat: "cuenta", key: "historia", label: "Guardar historia local", grupo: "Tu historia",
          hint: "Guarda en este equipo cada escucha con su duración real, contexto y dispositivo para construir tu línea temporal, recopilaciones y patrones.",
          fallback: "", options: [{ id: "", label: "Sí" }, { id: "no", label: "No" }] },
        { cat: "cuenta", key: "historiaCarpeta", label: "Carpeta compartida de historia", kind: "carpeta", grupo: "Tu historia",
          hint: "Carpeta de Google Drive, iCloud, OneDrive o Syncthing donde compartir los diarios entre tus equipos. El índice SQLite se queda siempre en local." }
    ]
    readonly property var filas: lista.map(f => Object.assign({ id: f.key || f.kind }, f))
    readonly property var porId: {
        const out = {}
        for (const f of filas)
            out[f.id] = f
        return out
    }

    function fila(id) {
        return porId[id] || ({ id: "", label: "" })
    }
    function deSeccion(id) {
        return filas.filter(f => f.cat === id).map(f => f.id)
    }
    function nombreSeccion(id) {
        const suya = secciones.find(s => s.id === id)
        return suya ? Theme.t(suya.label) : ""
    }

    // ---- Qué se ve ----

    function opcion(f) {
        const v = AppSettings.opcion(f.key, AppSettings.revision)
        return v !== "" ? v : f.fallback
    }
    function vale(clave) {
        return opcion(porId[clave])
    }
    // Lo que ahora mismo no hace nada, porque depende de otra, no se enseña.
    function sale(f) {
        switch (f.id) {
        case "djCada": return vale("dj") !== "no"
        case "barra": return vale("reproductor") === "barra"
        case "fichasAlbum": case "fichasPlaylist": return vale("cancionesDetalle") === "fichas"
        case "zenRitmo": return vale("zenRespiracion") !== "no"
        case "ambienteMovimiento": return vale("ambiente") !== "no" && vale("ambiente") !== "plano"
        case "mascotaContenido": return AppSettings.mascota !== ""
        case "decoradoSitios": case "decoradoPresencia": case "decoradoTamano": case "decoradoLado":
        case "decoradoNocturno": case "decoradoTranquila": case "zonas": return AppSettings.decorado !== ""
        case "suyo": return Ecualizador.puesto || Ecualizador.conSuyo
        case "filas": return Catalog.filasInicio.length > 0
        }
        return true
    }

    // ---- Interruptores ----

    readonly property var positivas: ["Activado", "Sí"]
    readonly property var negativas: ["Desactivado", "No"]
    function esInterruptor(f) {
        if (f.kind)
            return ["ecualizador", "suyo", "sistema", "discord", "lastfm", "listenbrainz"].indexOf(f.kind) >= 0
        return f.options !== undefined && f.options.length === 2 && f.options.every(o => positivas.concat(negativas).indexOf(o.label) >= 0)
    }
    function encendida(f) {
        switch (f.kind) {
        case "ecualizador": return Ecualizador.puesto
        case "suyo": return Ecualizador.conSuyo
        case "sistema": return Plugins.mediaOn
        case "discord": return Plugins.discordOn
        case "lastfm": return Plugins.lastfmOn
        case "listenbrainz": return Plugins.listenbrainzOn
        }
        const elegida = f.options.find(o => o.id === opcion(f))
        return elegida !== undefined && positivas.indexOf(elegida.label) >= 0
    }
    // Devuelve `false` si antes hay que rellenar algo (conectar una cuenta): se abre su línea.
    function pon(f, on) {
        switch (f.kind) {
        case "ecualizador": Ecualizador.guarda({ ecualizador: on ? "si" : "" }); return true
        case "suyo": Ecualizador.usaSuyo(on); return true
        case "sistema": Plugins.setMedia(on); return true
        case "discord": Plugins.setDiscord(on, Plugins.discordId); return true
        case "lastfm":
            if (on && Plugins.lastfmUser === "")
                return false
            Plugins.setLastfm(on)
            return true
        case "listenbrainz":
            if (on && Plugins.listenbrainzUser === "")
                return false
            Plugins.setListenbrainz(on)
            return true
        }
        AppSettings.setOpcion(f.key, f.options.find(o => (on ? positivas : negativas).indexOf(o.label) >= 0).id)
        return true
    }

    // ---- Cómo está cada una ----

    function rotulo(f, o) {
        return f.id === "idioma" ? o.label : Theme.t(o.label)
    }
    function titulo(f) {
        if (f.kind === "suyo")
            return Catalog.salidaActiva.id === "" ? Theme.t("Solo para la salida del sistema") : Theme.tf("Solo para {0}", Catalog.salidaActiva.nombre)
        return f.crudo ? f.label : Theme.t(f.label)
    }
    function nombreDe(json, id) {
        const suyo = id === "" ? undefined : Catalog.parse(json).find(x => x.id === id)
        return suyo ? suyo.nombre : ""
    }
    function valor(f) {
        switch (f.kind) {
        case "skin": return nombreDe(AppSettings.skins, AppSettings.skin)
        case "mascota": return nombreDe(AppSettings.mascotas, AppSettings.mascota) || Theme.t("Ninguna")
        case "decorado": return nombreDe(AppSettings.decorados, AppSettings.decorado) || Theme.t("Ninguno")
        case "zonas": {
            const cambiadas = Theme.decorZones.filter(zona => Theme.decoradoZonaElegida(zona.id) !== "").length
            return cambiadas === 0 ? Theme.t("Todas con el principal") : cambiadas === 1 ? Theme.t("1 zona cambiada") : Theme.tf("{0} zonas cambiadas", cambiadas)
        }
        case "salida": return Catalog.nombreSalida(Catalog.salidaElegida)
        case "carpeta": return carpeta(AppSettings.opcion(f.key, AppSettings.revision))
        case "actualizaYtdlp": return AppSettings.ytdlpVersion
        case "auriculares": return Ecualizador.correccion !== null ? Ecualizador.correccion.modelo : Theme.t("Ninguna")
        case "amplificador": return Ecualizador.boost === 0 ? Theme.t("No") : "+" + Theme.numero(Ecualizador.boost, Ecualizador.boost % 1 ? 1 : 0) + " dB"
        case "ritmo": return Catalog.ritmo !== "" ? Catalog.ritmo : Theme.t("Normal")
        case "cuenta": return Account.signedIn ? Account.name : Theme.t("Sin sesión")
        case "acerca": return AppSettings.updateUrl !== "" ? Theme.tf("{0} · hay una nueva", AppSettings.appVersion) : AppSettings.appVersion
        }
        if (!f.options || f.options.length === 0)
            return ""
        const elegida = f.options.find(o => o.id === opcion(f))
        return elegida ? rotulo(f, elegida) : ""
    }
    // La explicación, que sale al abrir la línea.
    function ayuda(f) {
        if (f.kind === "sistema")
            return Qt.platform.os === "osx" ? Theme.t("Teclas multimedia y Centro de control.")
                 : Qt.platform.os === "windows" ? Theme.t("Teclas multimedia y el control multimedia de Windows.")
                 : Theme.t("Teclas multimedia y MPRIS (panel del escritorio).")
        if (f.kind === "suyo")
            return Ecualizador.conSuyo ? Theme.t("Ecualizador y corrección propios.") : Theme.t("Ahora usa el general.")
        if (f.kind === "lastfm")
            return Plugins.lastfmUser !== "" ? Theme.tf("Conectado como {0}.", Plugins.lastfmUser) : Theme.t("Registra lo que escuchas (scrobbling).")
        if (f.kind === "listenbrainz")
            return Plugins.listenbrainzUser !== "" ? Theme.tf("Conectado como {0}.", Plugins.listenbrainzUser) : Theme.t("Tus escuchas dan forma a Explorar.")
        return f.hint ? Theme.t(f.hint) : ""
    }
    function carpeta(ruta) {
        if (!ruta)
            return Theme.t("Solo en este equipo")
        const partes = ruta.split(/[\\/]/).filter(p => p !== "")
        return partes.length <= 1 ? ruta : "…/" + partes[partes.length - 1]
    }

    // ---- Lo de fábrica ----

    function cambiada(f) {
        switch (f.kind) {
        case "skin": return AppSettings.skin !== "vidrio" && AppSettings.skin !== ""
        case "mascota": return AppSettings.mascota !== ""
        case "decorado": return AppSettings.decorado !== ""
        case "zonas": return Theme.decorZones.some(zona => Theme.decoradoZonaElegida(zona.id) !== "")
        case "ecualizador": return Ecualizador.puesto
        case "suyo": return Ecualizador.conSuyo
        case "auriculares": return Ecualizador.correccion !== null
        case "amplificador": return Ecualizador.boost !== 0
        case "ritmo": return Catalog.ritmo !== ""
        case "salida": return AppSettings.opcion("salida", AppSettings.revision) !== ""
        case "carpeta": return AppSettings.opcion(f.key, AppSettings.revision) !== ""
        }
        return f.options !== undefined && opcion(f) !== f.fallback
    }
    // Lo que dice el botón para volver; vacío si no lo hay (lo suyo está en su contenido).
    function fabrica(f) {
        if (!cambiada(f))
            return ""
        if (f.kind === "skin")
            return nombreDe(AppSettings.skins, "vidrio")
        if (f.kind === "zonas")
            return Theme.t("Todas con el principal")
        if (f.kind || esInterruptor(f))
            return ""
        return rotulo(f, f.options.find(o => o.id === f.fallback))
    }
    function vuelve(f) {
        if (f.kind === "skin")
            AppSettings.elegirSkin("vidrio")
        else if (f.kind === "zonas")
            Theme.decorZones.forEach(zona => AppSettings.setOpcion("decoradoZona:" + zona.id, ""))
        else
            AppSettings.setOpcion(f.key, "")
    }
    readonly property var cambiadas: filas.filter(f => cambiada(f) && sale(f)).map(f => f.id)

    // ---- Buscar ----

    function llano(texto) {
        return (texto || "").toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "")
    }
    // Las que se nombran así, en español o en el idioma de la app. Primero, por su nombre.
    function busca(texto) {
        const que = llano(texto.trim())
        if (que === "")
            return []
        const dice = trozos => trozos.some(t => llano(t).indexOf(que) >= 0 || llano(Theme.t(t || "")).indexOf(que) >= 0)
        const suyas = filas.filter(sale), porNombre = suyas.filter(f => dice([f.label, f.key]))
        const porLoDemas = suyas.filter(f => porNombre.indexOf(f) < 0
            && dice([f.hint, f.otras, f.grupo, secciones.find(s => s.id === f.cat).label].concat((f.options || []).map(o => o.label))))
        return porNombre.concat(porLoDemas).map(f => f.id)
    }

    // ---- Lo que dice cada tarjeta de la portada ----

    function bajo(texto) {
        return Theme.lang === "ja" ? texto : texto.charAt(0).toLowerCase() + texto.slice(1)
    }
    function de(clave) {
        return valor(porId[clave])
    }
    function resumen(id) {
        const partes = {
            sonido: () => [de("calidad").replace(" · ", ", "), de("salida"),
                           vale("fundido") === "no" ? Theme.t("sin fundido") : Theme.tf("fundido: {0}", bajo(de("fundido"))),
                           Ecualizador.puesto ? Theme.t("con ecualizador") : ""],
            escuchar: () => [de("clic"), vale("alAcabar") === "seguir" ? Theme.t("sigue con algo parecido") : Theme.t("para al acabar"),
                             vale("dj") === "no" ? Theme.t("sin DJ") : Theme.tf("DJ: {0}", bajo(de("dj")))],
            aspecto: () => [de("skin"), vale("ambiente") === "no" ? Theme.t("sin fondo de color") : Theme.tf("fondo {0}", bajo(de("ambiente"))), de("reproductor"),
                            AppSettings.mascota !== "" ? de("mascota") : "", AppSettings.decorado !== "" ? de("decorado") : ""],
            pantallas: () => [de("vistaColecciones"), vale("cancionesDetalle") === "lista" ? Theme.t("canciones en lista") : Theme.t("canciones en fichas"),
                              Theme.tf("Explorar de {0}", de("explorarFuente")), vale("caratulaAnimada") === "si" ? Theme.t("carátula animada") : ""],
            letra: () => [de("letraTamano"), bajo(de("letraAlineacion")),
                          { si: Theme.t("con romaji y traducción"), romaji: Theme.t("con romaji"), traduccion: Theme.t("con traducción"), no: Theme.t("sin traducción") }[vale("letraTraduccion")]],
            app: () => [de("idioma"), { pausa: Theme.t("abre en pausa"), sonando: Theme.t("abre sonando"), no: Theme.t("abre vacía") }[vale("reanudar")],
                        vale("cerrar") === "seguir" ? Theme.t("al cerrar, sigue sonando") : Theme.t("al cerrar, se apaga")],
            cuenta: () => [de("sesion"), Plugins.discordOn ? "Discord" : "", Plugins.lastfmOn ? "Last.fm" : "", Plugins.listenbrainzOn ? "ListenBrainz" : "",
                           AppSettings.opcion("historiaCarpeta", AppSettings.revision) !== "" ? Theme.t("historia compartida") : ""],
            mias: () => [cambiadas.length === 0 ? Theme.t("Todavía no has cambiado nada")
                         : cambiadas.length === 1 ? Theme.t("La opción que has cambiado, con la de fábrica a un clic")
                         : Theme.tf("Las {0} opciones que has cambiado, con la de fábrica a un clic", cambiadas.length)]
        }[id]
        return partes().filter(p => p !== "").join(" · ")
    }
}
