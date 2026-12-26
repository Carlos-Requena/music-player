pragma Singleton
import QtQuick
import app.musicplayer

// Tokens visuales. Los colores, el radio y la intensidad del modo ambiente salen de la skin
// activa (`AppSettings.skinData`, JSON); lo que falte toma el valor de la skin Vidrio.
QtObject {
    id: theme

    readonly property var skin: {
        try {
            return AppSettings.skinData === "" ? {} : JSON.parse(AppSettings.skinData)
        } catch (error) {
            return {}
        }
    }
    readonly property var colors: skin.colores || {}

    function pick(key, fallback) {
        return colors[key] !== undefined ? colors[key] : fallback
    }

    readonly property color ground: pick("fondo", "#0A0C11")
    // Detecta automáticamente si la skin activa es clara a partir de la luminosidad de su fondo.
    readonly property bool isLight: ground.hslLightness > 0.55
    readonly property color text: pick("texto", "#FFFFFF")
    readonly property color textMuted: pick("textoSecundario", "#BDFFFFFF")
    readonly property color textFaint: pick("textoTenue", "#80FFFFFF")
    readonly property color glass: pick("vidrio", "#12FFFFFF")
    readonly property color glassStrong: pick("vidrioDenso", "#94121419")
    readonly property color glassBorder: pick("bordeVidrio", "#1FFFFFFF")
    readonly property color control: pick("control", "#1AFFFFFF")
    readonly property color controlActive: pick("controlActivo", "#2EFFFFFF")
    readonly property color accent: pick("acento", "#FFB070")
    // Errores (reproducción, cuenta). El acento queda para «activado» y «suena».
    readonly property color error: pick("error", "#FF6B6B")

    // Idioma de la interfaz (opción `idioma`, ADR-31): «es» (por defecto), «en» o «ja».
    readonly property string lang: {
        const value = AppSettings.opcion("idioma", AppSettings.revision)
        return value === "en" || value === "ja" ? value : "es"
    }
    readonly property var translations: {
        if (lang === "es")
            return ({})
        try {
            const raw = AppSettings.traducciones(lang)
            return raw === "" ? ({}) : JSON.parse(raw)
        } catch (error) {
            return ({})
        }
    }
    function t(text) {
        if (lang === "es" || !text)
            return text || ""
        const hit = translations[text]
        return hit !== undefined ? hit : text
    }
    function tf(text) {
        let out = t(text)
        for (let i = 1; i < arguments.length; i++)
            out = out.split("{" + (i - 1) + "}").join(String(arguments[i]))
        return out
    }

    // Un número con decimales, con la coma o el punto del idioma.
    function numero(valor, decimales) {
        const texto = valor.toFixed(decimales)
        return lang === "es" ? texto.replace(".", ",") : texto
    }
    // «1,25», «1,5», «2»: sin ceros de sobra.
    function breve(valor) {
        return numero(Number(valor.toFixed(2)), 2).replace(/[.,]?0+$/, "")
    }
    // Cuánto ocupa algo, en MB o GB.
    function tamano(bytes) {
        const megas = bytes / 1048576
        return megas >= 1000 ? numero(megas / 1024, 1) + " GB" : Math.round(megas) + " MB"
    }
    readonly property var locale: Qt.locale(lang === "en" ? "en_GB" : lang === "ja" ? "ja_JP" : "es_ES")
    // «noviembre de 2024», de `2024-11`.
    function mes(clave) {
        const p = clave.split("-"), fecha = new Date(Number(p[0]), Number(p[1]) - 1, 1)
        return fecha.toLocaleDateString(locale, lang === "ja" ? "yyyy年M月" : lang === "en" ? "MMMM yyyy" : "MMMM 'de' yyyy")
    }
    // «6 h 12 min», «45 min».
    function dura(segundos) {
        const s = Math.max(0, Math.round(Number(segundos) || 0)), h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60)
        return h > 0 && m > 0 ? tf("{0} h {1} min", h, m) : h > 0 ? tf("{0} h", h) : s > 0 && m === 0 ? "< " + tf("{0} min", 1) : tf("{0} min", m)
    }
    // «nov», «Nov», «11月», a partir de su número (de 1 a 12).
    function mesCorto(n) {
        return n >= 1 && n <= 12 ? lang === "ja" ? n + "月" : locale.standaloneMonthName(n - 1, Locale.ShortFormat).replace(".", "").slice(0, 3) : ""
    }
    // «4 dic», «Dec 4», «12月4日», a partir de «AAAA-MM-DD»; con `ano`, también el año.
    function diaCorto(iso, ano) {
        if (!iso || iso.length < 10)
            return iso || ""
        const y = iso.slice(0, 4), m = parseInt(iso.slice(5, 7)), d = parseInt(iso.slice(8, 10))
        if (lang === "ja")
            return (ano ? y + "年" : "") + m + "月" + d + "日"
        return lang === "en" ? mesCorto(m) + " " + d + (ano ? ", " + y : "") : d + " " + mesCorto(m) + (ano ? " " + y : "")
    }
    // Inicial del día de la semana, de 0 (lunes) a 6 (domingo).
    function diaInicial(n) {
        return (lang === "ja" ? "月火水木金土日" : lang === "en" ? "MTWTFSS" : "LMXJVSD")[n]
    }
    // La etiqueta de un tramo de la cola (`ytm::Track::seccion`): un mes o la semana que empieza un día.
    function tramo(clave) {
        if (clave.length <= 7)
            return mes(clave)
        const p = clave.split("-"), fecha = new Date(Number(p[0]), Number(p[1]) - 1, Number(p[2]))
        return tf("Semana del {0}", fecha.toLocaleDateString(locale, lang === "ja" ? "M月d日" : lang === "en" ? "d MMMM" : "d 'de' MMMM"))
    }
    // Hace cuánto de `segundos` (desde 1970), en corto.
    function hace(segundos) {
        const minutos = Math.max(0, Math.round((Date.now() / 1000 - segundos) / 60))
        return minutos < 1 ? t("ahora mismo") : minutos < 60 ? tf("hace {0} min", minutos)
             : minutos < 48 * 60 ? tf("hace {0} h", Math.round(minutos / 60)) : tf("hace {0} días", Math.round(minutos / 1440))
    }

    // Opciones de disposición que afectan al aspecto (Opciones › Aspecto).
    readonly property bool blur: AppSettings.opcion("desenfoque", AppSettings.revision) !== "no"
    // Letra: tamaño (factor), familia y grosor, de Opciones › Letra.
    readonly property real lyricsScale: {
        const size = AppSettings.opcion("letraTamano", AppSettings.revision)
        return size === "pequena" ? 0.8 : size === "grande" ? 1.25 : size === "enorme" ? 1.5 : 1
    }
    readonly property string lyricsFamily: {
        const family = AppSettings.opcion("letraFuente", AppSettings.revision)
        if (family === "serif")
            return Qt.platform.os === "osx" || Qt.platform.os === "windows" ? "Georgia" : "serif"
        if (family === "mono")
            return Qt.platform.os === "osx" ? "Menlo" : Qt.platform.os === "windows" ? "Consolas" : "monospace"
        return Qt.application.font.family
    }
    readonly property int lyricsWeight: AppSettings.opcion("letraPeso", AppSettings.revision) === "normal" ? Font.Medium : Font.Bold

    // Estilo de la barra de reproducción (Opciones › Aspecto): «islas» (tres piezas
    // sueltas), «clasica» (una barra, la posición bajo los botones) o «compacta» (más baja, la
    // posición como una línea arriba). La usan `PlayerBar` y el alto que reserva `Main`.
    readonly property string barStyle: {
        const style = AppSettings.opcion("barra", AppSettings.revision)
        return style === "clasica" || style === "compacta" ? style : "islas"
    }

    // Reproductor (opción `reproductor`, ADR-33): la cápsula de «Vuelo» con el progreso como una
    // línea de luz en el borde de la ventana («horizonte», por defecto) o llenándola («liquida»),
    // o la barra de siempre («barra», en el estilo de `barra`).
    readonly property string player: {
        const kind = AppSettings.opcion("reproductor", AppSettings.revision)
        return kind === "liquida" || kind === "barra" ? kind : "horizonte"
    }
    readonly property bool capsule: player !== "barra"
    readonly property bool liquid: player === "liquida"
    readonly property int capsuleHeight: 68
    // Distancia de la cápsula al borde de abajo: con «Horizonte» deja sitio a la línea de luz.
    readonly property int capsuleBottom: liquid ? 20 : 30
    readonly property int barHeight: capsule ? capsuleHeight : barStyle === "clasica" ? 84 : 64
    // Lo que se reserva abajo para que nada importante quede detrás del reproductor.
    readonly property int bottomReserve: capsule ? capsuleHeight + capsuleBottom + 14 : barHeight + 2 * gap

    // Brillo al pasar el ratón por el Muro y las tarjetas de Explorar (opción `brillo`).
    readonly property bool hoverGlow: AppSettings.opcion("brillo", AppSettings.revision) !== "no"
    // Color del brillo: el de la carátula (`TintProbe.tint`), aclarado sobre oscuro o
    // contrastado sobre claro; neutro si la carátula es gris.
    function glow(tint) {
        if (isLight) {
            return tint.hslHue < 0 ? Qt.hsla(0, 0, 0.35, 1)
                                   : Qt.hsla(tint.hslHue, Math.max(0.45, tint.hslSaturation), Math.min(0.46, Math.max(0.32, tint.hslLightness)), 1)
        }
        return tint.hslHue < 0 ? Qt.hsla(0, 0, 0.9, 1)
                               : Qt.hsla(tint.hslHue, Math.max(0.5, tint.hslSaturation), Math.max(0.62, tint.hslLightness), 1)
    }

    readonly property string ambientMode: AppSettings.opcion("ambiente", AppSettings.revision) || "si"
    readonly property bool ambientOn: ambientMode !== "no"
    // «Suave»: un solo color (el del elemento enfocado) y menos intensidad. Se ve mejor en
    // pantallas que muestran con escalones los degradados de varios colores.
    // «Tenue»: igual que «Suave» pero apenas un velo de color.
    readonly property bool ambientSingle: ambientMode === "suave" || ambientMode === "tenue"
    // «Plano»: todo el fondo de un solo color sólido (el del elemento enfocado), sin ningún
    // degradado. Para pantallas antiguas, donde hasta un solo foco sale con escalones.
    readonly property bool ambientFlat: ambientMode === "plano"
    // «Fluido»: la carátula muy desenfocada y deformada como fondo, al estilo Better Lyrics
    // Shaders (`Ambient.qml`, `shaders/fluido.frag`).
    readonly property bool ambientFluid: ambientMode === "fluido"
    // Movimiento del ambiente (opción `ambienteMovimiento`): «no» (por defecto), «sonando» (solo
    // en la pantalla «Sonando») o «siempre». Ver `Ambient.drifting`.
    readonly property string ambientMotion: AppSettings.opcion("ambienteMovimiento", AppSettings.revision) || "no"
    readonly property real ambient: ambientOn
        ? (skin.ambiente !== undefined ? skin.ambiente : 1) * (ambientMode === "tenue" ? 0.3 : ambientSingle ? 0.7 : 1)
        : 0

    // Skins en carpeta (`<config>/musicplayer/skins/<id>/skin.json`): sus imágenes van con
    // ruta relativa a la carpeta, que Rust añade como `carpeta`.
    function skinImage(name) {
        return name && skin.carpeta ? skin.carpeta + name : ""
    }
    // Imagen de fondo del escenario, su opacidad y un velo del color de fondo encima (0–1)
    // para que el texto se lea sobre imágenes claras.
    readonly property string backdrop: skinImage(skin.fondo)
    readonly property real backdropOpacity: skin.fondoOpacidad !== undefined ? skin.fondoOpacidad : 1
    readonly property real backdropVeil: skin.fondoVelo !== undefined ? skin.fondoVelo : 0
    // Mascota elegida en Opciones › Aspecto › Mascota, independiente de la skin
    // (`<config>/musicplayer/mascotas/<id>/mascota.json`); `null` si no hay ninguna.
    readonly property var mascot: {
        try {
            const data = AppSettings.mascotaData === "" ? null : JSON.parse(AppSettings.mascotaData)
            return data && data.poses ? data : null
        } catch (error) {
            return null
        }
    }
    readonly property bool mascotOn: mascot !== null
    function mascotImage(name) {
        return name && mascot && mascot.carpeta ? mascot.carpeta + name : ""
    }

    // Decorado elegido en Opciones › Aspecto (`<config>/musicplayer/decorados/<id>/decorado.json`):
    // una ilustración quieta, aparte de skin y mascota, que se ve en los vacíos y en Opciones
    // (`qml/Decorado.qml`). `null` si es «Ninguno».
    readonly property var decor: {
        try {
            const data = AppSettings.decoradoData === "" ? null : JSON.parse(AppSettings.decoradoData)
            return data && typeof data.imagen === "string" && data.imagen !== "" ? data : null
        } catch (error) {
            return null
        }
    }
    readonly property bool decorOn: decor !== null
    readonly property string decorImage: decorOn && decor.carpeta ? decor.carpeta + decor.imagen : ""
    // Mezcla «luz» (por defecto): el negro de la imagen se vuelve transparente; «normal»: se
    // respeta el alfa de un PNG transparente.
    readonly property bool decorLight: !decorOn || decor.mezcla !== "normal"
    // Luminosidad bajo la que el negro desaparece (0–0,5) y alto en los vacíos (fracción del alto
    // disponible, 0,2–1).
    readonly property real decorThreshold: decorOn && typeof decor.umbral === "number"
        ? Math.max(0, Math.min(0.5, decor.umbral)) : 0.05
    readonly property real decorHeight: decorOn && typeof decor.alto === "number"
        ? Math.max(0.2, Math.min(1, decor.alto)) : 0.62
    // ── Decorado por zonas ──────────────────────────────────────────────────────────────
    // Cada sitio donde puede salir el decorado pertenece a una zona. El perfil
    // (`decoradoSitios`) dice qué zonas se encienden con el decorado principal, y cada zona se
    // puede cambiar aparte (`decoradoZona:<zona>`): vacío = el principal (si el perfil la
    // enciende), «ninguno» = sin imagen en esa zona, o el id de otro decorado de la carpeta. El
    // diseño de la zona y los micro-acentos prismáticos no dependen de esto (van con `prisma`).
    readonly property var decorZones: [
        { id: "arranque", label: "Arranque y vacíos", hint: "Telón al arrancar, secciones vacías, sin red, «Sonando» sin música y letra vacía." },
        { id: "busqueda", label: "Búsqueda", hint: "Búsqueda sin texto y sin resultados." },
        { id: "sonando", label: "Sonando", hint: "Margen libre de «Sonando» y revelado al arrastrar." },
        { id: "tranquila", label: "Escucha tranquila", hint: "Aparece en «Sonando» tras un rato sin tocar nada." },
        { id: "inspeccionar", label: "Inspeccionar", hint: "Librillo interior de la caja del CD." },
        { id: "estanterias", label: "Lomos y Cubeta", hint: "Telón lateral de Lomos y cartel de la Cubeta." },
        { id: "detalle", label: "Detalle y fin de álbum", hint: "Fin del álbum, columna libre de un EP, Órbita y categorías." },
        { id: "muro", label: "Fin del Muro", hint: "Al llegar al final de una sección en Muro." },
        { id: "panel", label: "Panel de cola y letra", hint: "Cola corta y «Radio sin fin»." },
        { id: "mini", label: "Mini reproductor", hint: "En pausa, a la derecha de los botones." },
        { id: "historia", label: "Historia e Hitos", hint: "Tu año, resumen mensual, día sin escuchas e Hitos." },
        { id: "opciones", label: "Opciones y plugins", hint: "Esta hoja, el ecualizador y la cuenta." },
        { id: "guardar", label: "Guardar en playlist", hint: "Menú de guardar y su aviso." },
        { id: "fondo", label: "Detrás del contenido", hint: "Muy tenue detrás de las carátulas de la sección." }
    ]
    // Zonas que enciende cada perfil (Personalizado: todas, salvo las puestas en «Ninguno»).
    readonly property var decorProfiles: ({
        discreto: ["arranque", "busqueda", "muro", "historia"],
        equilibrado: ["arranque", "busqueda", "sonando", "tranquila", "inspeccionar", "detalle", "muro",
                      "panel", "historia", "opciones", "guardar"],
        todo: decorZones.map(zone => zone.id),
        personal: decorZones.map(zone => zone.id)
    })
    // Perfil (opción `decoradoSitios`). Los valores de la primera versión siguen valiendo:
    // «reposo» = Discreto, «opciones» = Equilibrado, «siempre» = En toda la app.
    readonly property string decorProfile: {
        const sites = AppSettings.opcion("decoradoSitios", AppSettings.revision)
        return sites === "reposo" ? "discreto" : sites === "siempre" ? "todo" : sites === "opciones" ? "equilibrado"
             : decorProfiles[sites] !== undefined ? sites : "equilibrado"
    }
    // Todos los decorados de la carpeta (`AppSettings.decorados`), con sus imágenes ya resueltas.
    readonly property var decorList: {
        try {
            const list = AppSettings.decorados === "" ? [] : JSON.parse(AppSettings.decorados)
            return Array.isArray(list) ? list : []
        } catch (error) {
            return []
        }
    }
    function decorEntry(item, zone) {
        if (!item || typeof item.imagen !== "string" || item.imagen === "")
            return null
        const own = item.imagenes && typeof item.imagenes[zone] === "string" ? item.imagenes[zone] : ""
        return {
            id: item.id,
            source: own !== "" ? own : item.imagen,
            light: item.mezcla !== "normal",
            threshold: typeof item.umbral === "number" ? Math.max(0, Math.min(0.5, item.umbral)) : 0.05,
            crops: item.recortes && typeof item.recortes === "object" ? item.recortes : ({})
        }
    }
    // Lo que pinta cada zona: `{ id, source, light, threshold, crops }` o `null` (sin imagen).
    readonly property var decorZoneMap: {
        const rev = AppSettings.revision
        const lit = decorProfiles[decorProfile]
        const main = decorList.find(item => item.id === AppSettings.decorado) || null
        const map = {}
        for (const zone of decorZones) {
            const pick = AppSettings.opcion("decoradoZona:" + zone.id, rev)
            let item = null
            if (pick === "ninguno")
                item = null
            else if (pick !== "")
                item = decorList.find(other => other.id === pick) || (lit.indexOf(zone.id) >= 0 ? main : null)
            else if (lit.indexOf(zone.id) >= 0)
                item = main
            map[zone.id] = decorEntry(item, zone.id)
        }
        return map
    }
    function decoradoFor(zone) {
        return decorZoneMap[zone] || null
    }
    function decoradoActivoEn(zone) {
        return decorZoneMap[zone] ? true : false
    }
    // Valor de `decoradoZona:<zona>` para el selector de Opciones ("" = principal).
    function decoradoZonaElegida(zone) {
        return AppSettings.opcion("decoradoZona:" + zone, AppSettings.revision)
    }

    // Presencia (`decoradoPresencia`): multiplica la opacidad de cada sitio. Por la noche
    // (`decoradoNocturno`), un escalón más.
    readonly property string decorPresence: {
        const presence = AppSettings.opcion("decoradoPresencia", AppSettings.revision)
        return presence === "sutil" || presence === "destacada" ? presence : "normal"
    }
    readonly property real decorPresenceFactor: {
        const steps = ["sutil", "normal", "destacada"]
        const at = Math.min(2, steps.indexOf(decorPresence) + (decorNight ? 1 : 0))
        return [0.65, 1, 1.3][at]
    }
    // Opacidad de un sitio: su valor base con la presencia, y con tope (1 si no se da).
    function decoradoOpacidad(zone, base, cap) {
        return Math.min(cap === undefined ? 1 : cap, base * decorPresenceFactor)
    }
    // Tamaño (`decoradoTamano`): multiplica el alto máximo de cada sitio, sin pasar del hueco.
    readonly property real decorScale: {
        const size = AppSettings.opcion("decoradoTamano", AppSettings.revision)
        return size === "compacto" ? 0.8 : size === "amplio" ? 1.2 : 1
    }
    function decoradoEscala() {
        return decorScale
    }
    // Lado (`decoradoLado`) cuando no hay mascota; con mascota, siempre a la derecha (ella va a
    // la izquierda). «Centro» solo en los vacíos: los demás sitios lo toman como derecha.
    readonly property string decorSide: {
        const side = AppSettings.opcion("decoradoLado", AppSettings.revision)
        return mascotOn ? "derecha" : side === "centro" || side === "izquierda" ? side : "derecha"
    }
    readonly property int decorAlign: decorSide === "izquierda" ? Qt.AlignLeft : Qt.AlignRight
    readonly property int decorAlignIdle: decorSide === "izquierda" ? Qt.AlignLeft
                                        : decorSide === "centro" ? Qt.AlignHCenter : Qt.AlignRight
    // Escucha tranquila (`decoradoTranquila`): ms sin tocar nada en «Sonando» antes de que
    // aparezca (0 = nunca).
    readonly property int decorCalmMs: {
        const calm = AppSettings.opcion("decoradoTranquila", AppSettings.revision)
        return calm === "no" ? 0 : calm === "30" ? 30000 : calm === "120" ? 120000 : 45000
    }
    // Modo nocturno (`decoradoNocturno`): de 22:00 a 07:00 la presencia sube un escalón. Un
    // temporizador de un disparo hasta el siguiente cambio de franja: dos despertares al día.
    readonly property bool decorNightOn: AppSettings.opcion("decoradoNocturno", AppSettings.revision) === "si"
    property bool decorNight: false
    function updateNight() {
        const now = new Date()
        const hour = now.getHours()
        decorNight = decorNightOn && (hour >= 22 || hour < 7)
        if (!decorNightOn) {
            nightTimer.stop()
            return
        }
        const next = new Date(now)
        next.setMinutes(0, 5, 0)
        next.setHours(hour >= 22 ? 24 + 7 : hour < 7 ? 7 : 22)
        nightTimer.interval = Math.max(60000, next - now)
        nightTimer.restart()
    }
    onDecorNightOnChanged: updateNight()
    Component.onCompleted: updateNight()
    property Timer nightTimer: Timer {
        running: false
        repeat: false
        onTriggered: theme.updateNight()
    }
    // La zona «fondo» cede cuando otro sitio ya enseña la figura entera en el mismo sitio (el
    // fin del Muro la pone a verdadero mientras se ve): nunca dos figuras superpuestas.
    property bool decorFondoPaused: false
    // Opacidad tenue detrás del contenido (zona «fondo») y en Opciones.
    readonly property real decorFaint: 0.16
    readonly property real decorSettings: 0.2

    // Detalles prismáticos (opción `prisma`): la barra de progreso y «Me gusta» con un degradado
    // iridiscente pastel, quieto. «decorado» (por defecto): solo si el decorado elegido trae su
    // lista `prisma`; «siempre»: con cualquier decorado o sin él; «no»: nunca.
    readonly property string prismMode: {
        const mode = AppSettings.opcion("prisma", AppSettings.revision)
        return mode === "no" || mode === "siempre" ? mode : "decorado"
    }
    function validPrism(list) {
        return Array.isArray(list) && list.length >= 2 && list.every(c => typeof c === "string" && /^#[0-9A-Fa-f]{6,8}$/.test(c))
    }
    readonly property bool decorPrism: decorOn && validPrism(decor.prisma)
    readonly property bool prismOn: prismMode === "siempre" || (prismMode === "decorado" && decorPrism)
    // Colores de la llama: los del decorado, los de la skin (`prisma`) o estos.
    readonly property var prismColors: (decorPrism ? decor.prisma
        : validPrism(skin.prisma) ? skin.prisma
        : ["#FFB3D9", "#FFF3C4", "#9EF0FF", "#C9B3FF", "#B8FFD9"]).map(c => {
            const color = Qt.lighter(c, 1)
            // Sobre una skin clara, los pasteles no se ven: los mismos tonos, más llenos.
            return isLight ? Qt.hsla(Math.max(0, color.hslHue), 0.7, 0.5, color.a) : color
        })
    // Color del degradado en `t` (0–1), interpolado entre los de la lista.
    function prismAt(t) {
        const list = prismColors
        const at = Math.max(0, Math.min(1, t)) * (list.length - 1)
        const i = Math.min(list.length - 2, Math.floor(at))
        const f = at - i
        const a = list[i], b = list[i + 1]
        return Qt.rgba(a.r + (b.r - a.r) * f, a.g + (b.g - a.g) * f, a.b + (b.b - a.b) * f, a.a + (b.a - a.a) * f)
    }
    // «Me gusta» con el prisma: el primer color (el rosa de la llama).
    readonly property color prismHeart: prismColors[0]
    // Degradado horizontal para rellenos (`Slider`, progreso de `PlayerBar`): cinco paradas
    // repartidas por la lista, sea cual sea su largo.
    readonly property Gradient prismGradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0; color: theme.prismAt(0) }
        GradientStop { position: 0.25; color: theme.prismAt(0.25) }
        GradientStop { position: 0.5; color: theme.prismAt(0.5) }
        GradientStop { position: 0.75; color: theme.prismAt(0.75) }
        GradientStop { position: 1; color: theme.prismAt(1) }
    }

    readonly property int radius: skin.radio !== undefined ? skin.radio : 20
    // Borde de los paneles de vidrio pegados a la ventana (barra de reproducción, panel lateral).
    readonly property int gap: 12
    readonly property int hit: 44

    // ── Movimiento e interacción (ADR-26) ────────────────────────────────────────────────
    // Opción `movimiento` (Opciones › Aspecto): «normal» (por defecto) o «reducido».
    readonly property bool reducedMotion: AppSettings.opcion("movimiento", AppSettings.revision) === "reducido"
    // Flujo continuo del Río Cromático (opción `rioFlujo`, Opciones › Pantallas): «continuo»
    // (por defecto) o «no» (solo al interactuar, 0 % CPU en reposo). Con movimiento reducido se
    // apaga siempre.
    readonly property bool rioContinuousFlow: !reducedMotion && AppSettings.opcion("rioFlujo", AppSettings.revision) !== "no"
    // Duraciones (ms): pasan a 0 con movimiento reducido.
    readonly property int animPress: reducedMotion ? 0 : 110
    readonly property int animFast: reducedMotion ? 0 : 160
    readonly property int animNormal: reducedMotion ? 0 : 220
    readonly property int animExit: reducedMotion ? 0 : 150
    readonly property int animMove: reducedMotion ? 0 : 320
    readonly property int animSheet: reducedMotion ? 0 : 420
    readonly property int animColor: reducedMotion ? 0 : 420
    // Desplazamiento direccional corto al cambiar de sección o pestaña.
    readonly property real shiftS: reducedMotion ? 0 : 14
    // Curvas `Easing.BezierSpline`: salida rápida y asentamiento suave.
    readonly property var easeOutCurve: [0.23, 1.0, 0.32, 1.0, 1.0, 1.0]
    readonly property var easeInOutCurve: [0.77, 0.0, 0.175, 1.0, 1.0, 1.0]
    readonly property var easeSheetCurve: [0.32, 0.72, 0.0, 1.0, 1.0, 1.0]
    // Muelles (`SpringAnimation`): lo que cambia de sitio o de tamaño se asienta en vez de frenar.
    readonly property real springStiff: 4.2
    readonly property real springDamp: 0.36
    // Vista doblada de «Vuelo» (opción `inclinacion`): cuánto se inclinan con el ratón la Mesa, el
    // río de Historia y las carátulas. «Muy suave» por defecto; 0 con movimiento reducido.
    readonly property real bend: {
        const b = AppSettings.opcion("inclinacion", AppSettings.revision)
        return reducedMotion || b === "no" ? 0 : b === "suave" ? 0.55 : b === "marcada" ? 1 : 0.32
    }

    // Matriz que pone un plano de `w`×`h` en perspectiva, girado `rx` y `ry` grados alrededor de su
    // centro (positivo: se aleja el borde de arriba, se aleja el derecho), acercado `tz` px y con
    // la cámara a `d` px. Los clics y el «hover» de Qt siguen la matriz.
    function plane(w, h, rx, ry, tz, d) {
        const a = rx * Math.PI / 180, b = ry * Math.PI / 180
        const ax = Math.cos(b), ay = Math.sin(a) * Math.sin(b), az = -Math.sin(b) * Math.cos(a)
        const by = Math.cos(a), bz = Math.sin(a)
        const cx = w / 2, cy = h / 2
        const wx = -az / d, wy = -bz / d, wc = 1 - tz / d + (az * cx + bz * cy) / d
        return Qt.matrix4x4(ax + cx * wx, cx * wy, 0, -ax * cx + cx * wc,
                            ay + cy * wx, by + cy * wy, 0, -ay * cx - by * cy + cy * wc,
                            // Un 1 en z, no 0: con determinante 0 el texto de dentro sale borroso.
                            0, 0, 1, 0,
                            wx, wy, 0, wc)
    }

    // Efecto de una canción que se descarga (opción `descargaEfecto`): «tinta», «surco» o «revelado».
    readonly property string descargaEfecto: AppSettings.opcion("descargaEfecto", AppSettings.revision) || "tinta"

    // Escalas táctiles y de entrada (nunca 0).
    readonly property real pressScale: 0.97
    readonly property real enterScale: 0.96

    // Perfiles cromáticos derivados de la skin activa (para los sombreadores de Órbita y Río).
    readonly property bool isGrafito: ambient <= 0.35 && radius <= 8
    readonly property bool isNeon: ambient >= 1.2
    readonly property bool isMedianoche: !isGrafito && !isNeon && ground.b > ground.r * 1.4 && accent.b > 0.85

    // Armoniza un color de pista/artista al carácter visual de la skin activa.
    function harmonizeRiverColor(sourceColor, intensity) {
        const c = Qt.color(sourceColor || accent)
        const inten = Math.max(0, Math.min(1, Number(intensity) || 0))
        const h = c.hslHue < 0 ? 0.6 : c.hslHue
        const s = c.hslSaturation
        const l = c.hslLightness
        if (isGrafito)
            return Qt.hsla(h, Math.min(0.18, s * 0.32), 0.34 + inten * 0.24, 1)
        if (isNeon)
            return Qt.hsla(h, Math.min(1.0, Math.max(0.68, s * 1.35)), Math.max(0.46, Math.min(0.64, l + 0.05)), 1)
        if (isMedianoche) {
            const shiftedH = h + (0.62 - h) * (0.18 * (1 - inten))
            return Qt.hsla((shiftedH + 1) % 1, Math.min(0.95, Math.max(0.48, s * 1.12)), Math.max(0.42, Math.min(0.62, l + inten * 0.06)), 1)
        }
        return Qt.hsla(h, Math.min(0.92, Math.max(0.50, s * 1.15)), Math.max(0.44, Math.min(0.60, l + 0.02)), 1)
    }

    // ── Medidas comunes (ADR-23) ─────────────────────────────────────────────────────────
    // Ningún componente escribe a mano un tamaño de letra, un radio ni un color: los toma de
    // aquí (lo comprueba `docs.py check`).

    // Tipografía en ocho niveles. La letra de las canciones tiene su propia escala (`lyricsScale`).
    readonly property int fontHero: 74      // titulares de «Tu año», a pantalla completa
    readonly property int fontDisplay: 40   // nombre de lo enfocado (Muro, Lomos, Cubeta), artista
    readonly property int fontTitle: 28     // título de una pantalla: detalle, Opciones, Sonando
    readonly property int fontHeading: 20   // título del panel, tarjetas de Explorar
    readonly property int fontBody: 15      // título de una fila, nombre de una opción
    readonly property int fontBase: 14      // botones, pestañas, menú, campos
    readonly property int fontSmall: 13     // artista, duración, descripciones
    readonly property int fontLabel: 12     // etiquetas de sección, en mayúsculas
    readonly property int fontMini: 11      // calidad del audio, atajos de teclado
    readonly property real labelSpacing: 1.8
    readonly property real displaySpacing: -0.5

    // Borde del contenido y de los botones sueltos, igual en todas las pantallas.
    readonly property int margin: 32

    // Esquinas, sacadas del `radio` de la skin: así Grafito (6) y Neón (26) se notan en toda la
    // app. S: filas, entradas del menú, miniaturas. M: tarjetas, menú, segmentos, campos.
    // L: paneles de vidrio. Los botones y la navegación son píldoras (`height / 2`).
    readonly property int radiusS: Math.round(radius * 0.4)
    readonly property int radiusM: Math.round(radius * 0.7)
    readonly property int radiusL: radius

    // Carátulas (opción `esquinas`): «redondeadas» (por defecto) o «cuadradas». Las pequeñas
    // (filas, barra, mini) toman S y las grandes, M. Los artistas van siempre en círculo y los
    // objetos físicos (cajas de Lomos y Cubeta, Inspeccionar) siempre cuadrados.
    readonly property bool roundCovers: AppSettings.opcion("esquinas", AppSettings.revision) !== "cuadradas"
    function coverRadius(side) {
        return roundCovers ? (side >= 120 ? radiusM : radiusS) : 0
    }

    // Clic en una fila de canción (opción `clic`): «doble» (por defecto: un clic la elige y el
    // doble la hace sonar) o «uno» (un clic la hace sonar). Detalle, cola y temporal.
    readonly property bool singleClick: AppSettings.opcion("clic", AppSettings.revision) === "uno"

    // Velo de lo que tapa el escenario (detalle, Opciones, Inspeccionar), pozo de pestañas y
    // campos, relleno de carátulas en carga y sombra de paneles flotantes; se adaptan a skins claras
    // y aceptan claves opcionales en el JSON (`velo`, `pozo`, `relleno`, `sombra`).
    readonly property color scrim: pick("velo", Qt.rgba(ground.r, ground.g, ground.b, isLight ? 0.74 : 0.62))
    readonly property color well: pick("pozo", isLight ? Qt.rgba(0, 0, 0, 0.06) : Qt.rgba(0, 0, 0, 0.3))
    // Fondo de una carátula mientras carga, sombra de menús/avisos y tinte neutro.
    readonly property color placeholder: pick("relleno", isLight ? Qt.tint(ground, Qt.rgba(0, 0, 0, 0.06))
                                                                 : Qt.tint(ground, Qt.rgba(1, 1, 1, 0.07)))
    readonly property color shadow: pick("sombra", isLight ? Qt.rgba(0, 0, 0, 0.16) : Qt.rgba(0, 0, 0, 0.45))
    readonly property color neutralTint: isLight ? "#C7CCD6" : "#3A3F4B"

    // Fila de canción (`TrackRow`): alto y lado de su miniatura.
    readonly property int rowHeight: 56
    readonly property int rowCover: 40
    // Aro del elemento elegido en una rejilla (Muro): más grueso que el de foco de un control.
    readonly property int cursorWidth: 3
    // Elegida en una rejilla (Muro, fichas del detalle): crece (`chosenScale` en el Muro,
    // `chosenTileScale` en las fichas), lleva el aro blanco a `ringGap` px por fuera y, con el
    // prisma, el halo prismático otros `ringGap` más allá. Bajo el ratón crece `litScale`.
    readonly property int ringGap: 4
    readonly property real chosenScale: 1.12
    readonly property real chosenTileScale: 1.06
    readonly property real litScale: 1.045
    // Lo que sobresale por cada lado una carátula de lado `side` elegida a escala `scale`, con su
    // aro (y su prisma): el hueco que deben dejarle vecinas, etiquetas y títulos.
    function selectReach(side, scale) {
        return Math.ceil(side * (scale - 1) / 2 + (prismOn ? 2 : 1) * ringGap * scale)
    }
    // Lo que sobresale por cada lado una carátula bajo el ratón (`litScale`).
    function litReach(side) {
        return Math.ceil(side * (litScale - 1) / 2)
    }

    // Sube cada vez que una ventana vuelve tras ocultarse o minimizarse. Al ocultarla se
    // liberan sus gráficos (window.cpp) y las `Shape` con CurveRenderer no se vuelven a
    // dibujar solas: los iconos se recrean al cambiar este número.
    property int renderEpoch: 0

    // Trazos SVG (caja 24×24) de los iconos de la interfaz.
    readonly property string iconSearch: "M18 11a7 7 0 1 1-14 0a7 7 0 0 1 14 0z M20 20l-3.5-3.5"
    readonly property string iconSettings: "M4 7h10 M18 7h2 M4 17h2 M10 17h10 M18 7a2 2 0 1 1-4 0a2 2 0 0 1 4 0z M10 17a2 2 0 1 1-4 0a2 2 0 0 1 4 0z"
    readonly property string iconPlay: "M8 5v14l11-7z"
    readonly property string iconPause: "M7 5h3.5v14H7z M13.5 5H17v14h-3.5z"
    readonly property string iconNext: "M5 5.5v13L15 12z M17 5h2v14h-2z"
    readonly property string iconPrevious: "M19 5.5v13L9 12z M5 5h2v14H5z"
    readonly property string iconHeart: "M12 20s-7-4.4-7-10a4 4 0 0 1 7-2.6A4 4 0 0 1 19 10c0 5.6-7 10-7 10z"
    // El corazón, tachado.
    readonly property string iconDislike: iconHeart + " M4 4l16 16"
    readonly property string iconLyrics: "M4 5h16v11H9l-5 4z M8 9h8 M8 12h5"
    readonly property string iconVolume: "M4 9.5h3l5-4v13l-5-4H4z M16 9a4 4 0 0 1 0 6"
    readonly property string iconMute: "M4 9.5h3l5-4v13l-5-4H4z M16 9.5l5 5 M21 9.5l-5 5"
    readonly property string iconMoon: "M19.5 14.5A8 8 0 1 1 9.5 4.5a6.5 6.5 0 0 0 10 10z"
    readonly property string iconLink: "M10 14a4 4 0 0 0 5.7 0l3-3a4 4 0 0 0-5.7-5.7l-1 1 M14 10a4 4 0 0 0-5.7 0l-3 3a4 4 0 0 0 5.7 5.7l1-1"
    readonly property string iconSort: "M8 5v14 M4.5 15.5L8 19l3.5-3.5 M16 19V5 M12.5 8.5L16 5l3.5 3.5"
    readonly property string iconQueue: "M4 7h16 M4 12h16 M4 17h10"
    readonly property string iconAccount: "M16 8a4 4 0 1 1-8 0a4 4 0 0 1 8 0z M4 21c0-4 3.6-6.5 8-6.5s8 2.5 8 6.5"
    readonly property string iconBack: "M15 5l-7 7 7 7"
    readonly property string iconShuffle: "M3 7h3.5c2 0 3.2 1 4.3 2.6l2.4 4.8c1.1 1.6 2.3 2.6 4.3 2.6H21 M3 17h3.5c1.3 0 2.3-.4 3.1-1.2 M21 7h-3.5c-1.3 0-2.3.4-3.1 1.2 M18 4l3 3-3 3 M18 14l3 3-3 3"
    readonly property string iconInspect: "M4 5h11v14H4z M15 7l4 1v8l-4 1 M7 9h5 M7 12h5"
    readonly property string iconMini: "M3 5h18v14H3z M12 12h7v5h-7z"
    readonly property string iconExpand: "M14 4h6v6 M10 20H4v-6 M20 4l-7 7 M4 20l7-7"
    readonly property string iconClose: "M6 6l12 12 M18 6L6 18"
    readonly property string iconDown: "M6 9l6 6 6-6"
    readonly property string iconUp: "M6 15l6-6 6 6"
    readonly property string iconMore: "M5.6 12a.6 .6 0 1 1-1.2 0a.6 .6 0 0 1 1.2 0z M12.6 12a.6 .6 0 1 1-1.2 0a.6 .6 0 0 1 1.2 0z M19.6 12a.6 .6 0 1 1-1.2 0a.6 .6 0 0 1 1.2 0z"
    readonly property string iconRepeat: "M17 3l3 3-3 3 M4 12V10a4 4 0 0 1 4-4h12 M7 21l-3-3 3-3 M20 12v2a4 4 0 0 1-4 4H4"
    // Repetir una: el mismo bucle con un «1» en medio.
    readonly property string iconRepeatOne: iconRepeat + " M11 10.5l1.5-1v5"
    readonly property string iconCheck: "M5 12.5l4.5 4.5L19 7"
    readonly property string iconImage: "M4 5h16v14H4z M4 16l5-5 4 4 2-2 5 5 M15.5 9a1 1 0 1 1-2 0a1 1 0 0 1 2 0z"
    readonly property string iconEdit: "M4 20h4L19 9l-4-4L4 16z M13.5 6.5l4 4"
    readonly property string iconTrash: "M5 7h14 M10 7V4h4v3 M7 7l1 13h8l1-13"
    readonly property string iconPlus: "M12 5v14 M5 12h14"
    readonly property string iconTemporal: "M4 7h11 M4 12h11 M4 17h7 M18 14v6 M15 17h6"
    // Menú contextual: poner a continuación, añadir al final de la cola, guardar en una
    // playlist (marcapáginas con «+»), entrar en una subpágina y categorías.
    readonly property string iconPlayNext: "M4 4.5v6l5-3z M12 7.5h8 M4 13h16 M4 18h16"
    readonly property string iconAddQueue: "M4 6h16 M4 11h16 M4 16h9 M18 12v9 M15 18l3 3 3-3"
    readonly property string iconSaveList: "M5 4h14v16l-7-4-7 4z M12 8v6 M9 11h6"
    readonly property string iconForward: "M9 5l7 7-7 7"
    // Recargar: una vuelta casi entera con la punta arriba a la derecha.
    readonly property string iconReload: "M19.5 12a7.5 7.5 0 1 1-2.2-5.3 M18 3v4h-4"
    readonly property string iconFolder: "M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"
    readonly property string iconPlug: "M9 3v5 M15 3v5 M6 8h12v3a6 6 0 0 1-12 0z M12 17v4"
    readonly property string iconLomos: "M4 5v14 M8 5v14 M11 5h9v14h-9z"
    readonly property string iconMesa: "M8 4h8v8H8z M3 19l3-5h12l3 5H3z"
    readonly property string iconCubeta: "M4 9h16v11H4z M6 6h12 M8 3h8"
    readonly property string iconMuro: "M4 4h7v7H4z M13 4h7v7h-7z M4 13h7v7H4z M13 13h7v7h-7z"
    readonly property string iconAlbum: "M21 12a9 9 0 1 1-18 0a9 9 0 0 1 18 0z M14 12a2 2 0 1 1-4 0a2 2 0 0 1 4 0z"
    // Ondas desde un punto: «Relacionado» (lo que se parece a esta canción).
    readonly property string iconRelated: "M13.5 12a1.5 1.5 0 1 1-3 0a1.5 1.5 0 0 1 3 0z M8.5 15.5a5 5 0 0 1 0-7 M15.5 8.5a5 5 0 0 1 0 7 M5.6 18.4a9 9 0 0 1 0-12.8 M18.4 5.6a9 9 0 0 1 0 12.8"
    readonly property string iconArtist: "M12 3a3 3 0 0 1 3 3v5a3 3 0 0 1-6 0V6a3 3 0 0 1 3-3z M6 11a6 6 0 0 0 12 0 M12 17v4"
    // Catálogo extendido de iconos vectoriales (cero emojis en toda la interfaz, ADR-26).
    readonly property string iconLaptop: "M4 6a1.5 1.5 0 0 1 1.5-1.5h13A1.5 1.5 0 0 1 20 6v9.5H4z M2 19h20"
    readonly property string iconPhone: "M7 4.5A1.5 1.5 0 0 1 8.5 3h7A1.5 1.5 0 0 1 17 4.5v15a1.5 1.5 0 0 1-1.5 1.5h-7A1.5 1.5 0 0 1 7 19.5z M11 17.5h2"
    readonly property string iconFlame: "M12 2.8c2.8 3.2 6 6.4 6 10.7a6 6 0 1 1-12 0c0-2.6 1.3-4.8 2.8-6.7.2 1.8 1.2 2.8 2.2 2.8-.6-2.2-.2-4.6 1-6.8z"
    readonly property string iconStar: "M12 3.5l2.5 5.2 5.7.8-4.1 4 1 5.7-5.1-2.7-5.1 2.7 1-5.7-4.1-4 5.7-.8z"
    readonly property string iconClock: "M20.5 12a8.5 8.5 0 1 1-17 0a8.5 8.5 0 0 1 17 0z M12 7.5v4.5l3 2"
    readonly property string iconCalendar: "M4 6.5A1.5 1.5 0 0 1 5.5 5h13A1.5 1.5 0 0 1 20 6.5v12a1.5 1.5 0 0 1-1.5 1.5h-13A1.5 1.5 0 0 1 4 18.5z M8 3v4 M16 3v4 M4 10h16"
    readonly property string iconImport: "M12 4v11 M8 11l4 4 4-4 M4 16v2.5A1.5 1.5 0 0 0 5.5 20h13a1.5 1.5 0 0 0 1.5-1.5V16"
    readonly property string iconDownload: "M12 4v11 M7.5 10.5L12 15l4.5-4.5 M6 19.5h12"
    readonly property string iconExport: "M12 15V4 M8 8l4-4 4 4 M4 16v2.5A1.5 1.5 0 0 0 5.5 20h13a1.5 1.5 0 0 0 1.5-1.5V16"
    readonly property string iconIncognito: "M3 11h18 M6 11l1.5-5.5a1 1 0 0 1 1-.7h7a1 1 0 0 1 1 .7L18 11 M10.5 16.5a2.5 2.5 0 1 1-5 0a2.5 2.5 0 0 1 5 0z M18.5 16.5a2.5 2.5 0 1 1-5 0a2.5 2.5 0 0 1 5 0z M10.5 16.5h3"
    readonly property string iconRitmo: "M4.5 17a8.5 8.5 0 1 1 15 0 M12 14l4-5 M12 14h.01"
    readonly property string iconDj: "M4 15v-3a8 8 0 0 1 16 0v3 M4 14h3v6H5.5A1.5 1.5 0 0 1 4 18.5z M20 14h-3v6h1.5a1.5 1.5 0 0 0 1.5-1.5z"
    readonly property string iconPin: "M9 4h6 M10 4v6l-3 4h10l-3-4V4 M12 14v6"
    readonly property string iconTag: "M4 4h8l8 8-8 8-8-8z M8.4 8.4h.01"
    readonly property string iconSparkle: "M12 3l1.8 6.2L20 11l-6.2 1.8L12 19l-1.8-6.2L4 11l6.2-1.8z M18.5 4v3 M17 5.5h3"
    readonly property string iconRefresh: "M19.5 12a7.5 7.5 0 0 0-12.8-5.3 M6.7 3.5v3.2h3.2 M4.5 12a7.5 7.5 0 0 0 12.8 5.3 M17.3 20.5v-3.2h-3.2"
    readonly property string iconFilter: "M4 5h16l-6.5 7.5V19l-3-1.5v-5z"
    readonly property string iconTrophy: "M7 4h10v6a5 5 0 0 1-10 0z M7 6H4.5a2 2 0 0 0 0 4H7 M17 6h2.5a2 2 0 0 1 0 4H17 M12 15v5 M8.5 20h7"
    readonly property string iconWaveform: "M4 10v4 M8 6v12 M12 3.5v17 M16 7v10 M20 10v4"

    function mmss(seconds) {
        const total = Math.max(0, Math.floor(seconds))
        const s = total % 60
        return Math.floor(total / 60) + ":" + (s < 10 ? "0" + s : s)
    }
}
