import QtQuick
import app.musicplayer

// Letra al estilo de Better Lyrics (la extensión para YouTube Music):
//
// - La línea que suena va entera y brillante; las demás, al 30 % de opacidad y al 95 % de tamaño.
//   Pinchar una línea salta a ese momento.
// - Al cambiar de línea, todas se desplazan con un muelle sin rebote; las de abajo son más
//   perezosas (efecto cascada). El desplazamiento empieza medio segundo antes de que se cante la
//   línea, para que llegue a su sitio a tiempo.
// - La luz recorre cada renglón siguiendo el tiempo real de cada palabra o sílaba (NetEase y Kugou
//   lo dan casi siempre), con un borde suave, y eleva un poco las letras al pasar. Si la letra solo
//   trae el tiempo de la línea, se ilumina entera; con `letraSinTiempos: estimado`, el barrido se
//   estima repartiendo la línea (ver `timing`).
// - La rueda recorre la letra sin tocar la canción, y vuelve sola a la voz (ver `lee`).
// - En un silencio (una intro larga, un solo) el verso que viene espera en su sitio y encima un punto
//   respira; en los tres últimos segundos se abre en tres y cuenta atrás hasta la voz (ver `count`).
// - Tras el último verso, si la canción sigue, una onda que se mueve con la música (ver `wave`).
//
// Cómo se mueve sin tirones (cada pieza, explicada donde está):
//
//   reloj      `clock` avanza de forma continua y persigue la posición de mpv sin saltar ni volver
//              atrás; las líneas cambian en su momento exacto y no en el siguiente aviso de mpv.
//   muelle     al cambiar de destino, cada línea conserva la velocidad que llevaba. Una animación
//              con curva vuelve a arrancar desde parada: en una canción rápida, un frenazo por línea.
//   cuadrilla  solo existen las líneas que caben en pantalla (`ranuras`), que se reciclan, y su sitio
//              se calcula con cuentas (`coloca`): al volver, la letra aparece ya colocada.
//
// Tres modos (Opciones › Letra › Calidad de la letra), porque cada fotograma redibuja la
// ventana entera con su vidrio desenfocado y eso es lo que cuesta CPU:
//
//   calidad      el barrido, a la frecuencia de la pantalla.
//   equilibrado  el barrido, a 30 Hz; mientras las líneas se desplazan, a la de la pantalla (esos
//                fotogramas ya se dibujan). (Por defecto.)
//   bajo         el barrido, a los diez pasos por segundo de mpv; todas las líneas se desplazan a la
//                vez y sin brillo, elevación ni encoger las otras.
//
// En todos, el texto en reposo se dibuja directamente y en píxeles enteros, para que no se vea
// borroso.
Item {
    id: root

    // Tamaño base; Opciones › Apariencia lo escala.
    property real baseSize: 24
    readonly property real fontSize: Math.round(baseSize * Theme.lyricsScale)
    // Traducción y romaji (NetEase y Kugou): por instrucción del propietario (ADR-31), solo se
    // muestran cuando el idioma de la aplicación es español.
    readonly property string translationMode: Theme.lang === "es"
        ? (AppSettings.opcion("letraTraduccion", AppSettings.revision) || "si")
        : "no"
    readonly property bool showRoma: translationMode === "si" || translationMode === "romaji"
    readonly property bool showTranslation: translationMode === "si" || translationMode === "traduccion"
    // Mide las palabras a tamaño completo, para repartirlas en renglones. `fontEpoch` avisa de que
    // las medidas han cambiado (después de cambiar, no a la vez).
    property int fontEpoch: 0
    FontMetrics {
        id: metrics
        onFontChanged: root.fontEpoch += 1
        font.pixelSize: root.fontSize
        font.family: Theme.lyricsFamily
        font.weight: Theme.lyricsWeight
        font.letterSpacing: 0
    }
    // Momento de la letra: la posición corregida con el retraso de esta canción.
    property real position: Catalog.lyricsTime
    // Muestra abajo el ajuste de retraso (adelantar/atrasar la letra de esta canción).
    property bool showTiming: true
    // Cada renglón centrado en la zona de la letra (opción `letraAlineacion`, por defecto) o
    // pegado a la izquierda.
    readonly property bool centered: AppSettings.opcion("letraAlineacion", AppSettings.revision) !== "izquierda"
    // Altura (0 arriba, 1 abajo) donde queda la línea que suena: centrada también en vertical
    // (lo pidió el propietario) o, a la izquierda, al 37 % como Better Lyrics.
    property real anchorRatio: centered ? 0.5 : 0.37

    // La letra que se ve. No es un enlace a `Catalog.lyrics`: una letra nueva entra con un fundido
    // (ver `recibe`).
    property var lines: []
    property var starts: []

    // Líneas sin tiempo por palabra: entera de golpe (por defecto) o barrido estimado.
    readonly property bool estimate: AppSettings.opcion("letraSinTiempos", AppSettings.revision) === "estimado"
    // Japonés, chino y coreano: no separan las palabras con espacios y se puede partir el
    // renglón entre dos caracteres cualesquiera.
    readonly property var cjk: /[\u3040-\u30ff\u3400-\u4dbf\u4e00-\u9fff\uf900-\ufaff\uac00-\ud7af\uff66-\uff9f]/

    // Palabras de la línea `i` con su comienzo y su final en segundos, y `join` si van pegadas
    // a la siguiente (sílabas de una palabra, o japonés y chino).
    function timing(i) {
        const line = lines[i]
        if (!line || line.text === "")
            return []
        const next = i + 1 < lines.length ? lines[i + 1].t : line.t + 6
        const timed = line.w || []
        if (timed.length > 0)
            return timed.map((w, k) => {
                const after = k + 1 < timed.length ? timed[k + 1].t : Infinity
                const end = w.d > 0 ? w.t + w.d : k + 1 < timed.length ? after : Math.min(next, w.t + 1.5)
                return { text: w.text, join: !!w.join, start: w.t, end: Math.max(w.t, Math.min(end, after)) }
            })

        // Sin tiempos: palabras separadas por espacios y, en japonés y chino, cada carácter
        // (pegado al siguiente). `units` pesa lo que se tarda en cantarlo: un carácter de
        // japonés o chino es una sílaba o más; uno latino, mucho menos.
        const parts = []
        for (const piece of line.text.split(/\s+/)) {
            if (piece === "")
                continue
            let run = ""
            for (const c of piece) {
                if (!cjk.test(c)) {
                    run += c
                    continue
                }
                if (run !== "")
                    parts.push({ text: run, join: true, units: run.length })
                run = ""
                parts.push({ text: c, join: true, units: 3 })
            }
            if (run !== "")
                parts.push({ text: run, join: true, units: run.length + 1 })
            parts[parts.length - 1].join = false
        }
        // Entera de golpe: todas empiezan y acaban con la línea.
        if (!estimate)
            return parts.map(p => ({ text: p.text, join: p.join, start: line.t, end: line.t }))
        // Estimado: repartido por toda la línea, hasta la siguiente (sin pasar de 0,2 s por
        // unidad, por si detrás viene un solo instrumental sin pausa marcada).
        const units = parts.reduce((sum, p) => sum + p.units, 0)
        const total = Math.min(0.92 * (next - line.t), Math.max(1.0, units * 0.2))
        let at = line.t
        return parts.map(p => {
            const length = total * p.units / units
            const word = { text: p.text, join: p.join, start: at, end: at + length }
            at += length
            return word
        })
    }
    // Modo de la letra (ver arriba). La opción vieja «letraAnimada: ligera» equivale a «bajo».
    readonly property string mode: {
        const chosen = AppSettings.opcion("letraCalidad", AppSettings.revision)
        if (chosen === "calidad" || chosen === "bajo")
            return chosen
        return chosen === "" && AppSettings.opcion("letraAnimada", AppSettings.revision) === "ligera" ? "bajo" : "equilibrado"
    }
    readonly property bool quality: mode === "calidad"
    readonly property bool low: mode === "bajo"
    // ── Reloj ────────────────────────────────────────────────────────────────────────────────

    // Línea iluminada (con una pizca de adelanto, como Better Lyrics) y línea a la que se
    // desplaza la vista (medio segundo antes, para que llegue cuando empieza). Las pone `mira`.
    property int current: -1
    property int scrollLine: -1
    // La letra va en segundos de canción y lo que se mueve en pantalla, en los del reloj: `ritmo` pasa de unos a
    // otros cuando la canción va a otra velocidad.
    readonly property real ritmo: Player.velocidad
    readonly property real leadLight: 0.1 * ritmo
    readonly property real leadScroll: 0.5 * ritmo

    // mpv da la posición diez veces por segundo. `ahora` calcula la de este instante a partir del
    // último aviso, y `clock` la persigue: avanza con el tiempo real y corrige la diferencia poco a
    // poco, así que nunca se para, ni salta, ni vuelve atrás (salvo al saltar a otro momento).
    property real clock: 0
    property real heard: 0
    property double heardAt: 0
    function ahora() {
        // Sin avisos (cargando, sin red) no se adelanta más de 0,4 s.
        return Player.playing ? heard + Math.min(0.4, (Date.now() - heardAt) / 1000) * ritmo : heard
    }
    function escucha() {
        heard = position
        heardAt = Date.now()
    }
    // Lo que ha corrido hasta el cambio ha sido al ritmo de antes.
    onRitmoChanged: {
        escucha()
        programa()
    }
    onPositionChanged: {
        escucha()
        if (visible && !stepping)
            setClock(position)
    }
    function setClock(time) {
        clock = time
        mira()
    }
    // El primer paso tras un rato parado va directo a donde está la canción, no al último aviso.
    property bool fresh: false
    function advance(seconds) {
        const now = ahora()
        const error = now - clock
        if (Math.abs(error) > 0.4 * Math.max(1, ritmo))
            setClock(now)
        else if (fresh)
            setClock(Math.max(clock, now))
        else
            setClock(clock + Math.max(0, seconds * ritmo + error * Math.min(1, 6 * seconds)))
        fresh = false
        if (outro)
            hear(seconds)
    }
    Connections {
        target: Player
        function onPlayingChanged() {
            root.escucha()
            root.programa()
            root.waitToReturn()
        }
    }

    function indexAt(time, from) {
        let i = Math.max(0, Math.min(from, starts.length - 1))
        while (i + 1 < starts.length && starts[i + 1] <= time)
            ++i
        while (i > 0 && starts[i] > time)
            --i
        return i
    }
    // Pone la línea que suena y la de la vista según el reloj, y mueve la letra si hace falta.
    function mira() {
        if (starts.length === 0)
            return
        current = indexAt(clock + leadLight, current)
        const next = viewLine()
        const steps = next - scrollLine
        if (steps !== 0) {
            scrollLine = next
            // Unas pocas líneas, deslizando; un salto en la canción, con un fundido corto. Leyendo con
            // la rueda, la vista se queda donde está.
            if (!reading)
                coloca(Math.abs(steps) <= 4 ? "desliza" : steps > 0 ? "salta" : "vuelve")
        }
        programa()
    }
    // Línea a la que va la vista. En un silencio, el verso que viene: espera ya en su sitio, así que al
    // entrar la voz no se mueve nada. Tras el último, se queda en él.
    function viewLine() {
        const next = indexAt(clock + leadScroll, scrollLine)
        if (lines[next].text !== "")
            return next
        const begun = next === 0 || clock + leadLight >= starts[next]
        return begun && next + 1 < starts.length ? next + 1 : Math.max(0, next - 1)
    }
    // ── Silencios ──
    // Nadie canta y queda un verso por venir. `remaining`: segundos hasta que se enciende.
    readonly property bool resting: current >= 0 && current + 1 < lines.length && lines[current].text === ""
    readonly property real remaining: resting ? (starts[current + 1] - leadLight - clock) / ritmo : 0
    // La cuenta atrás: 0 esperando y 1, 2 y 3 en los tres últimos segundos.
    readonly property int counting: !resting || remaining > 3 ? 0 : remaining > 2 ? 1 : remaining > 1 ? 2 : 3
    // Un punto que se enciende (1) o la voz que entra (algo más). Solo si la canción pasa por ahí, no al
    // saltar a ese momento.
    signal counted(real strength)
    onCountingChanged: {
        if (counting > 0 && Player.playing && visible && Math.abs(remaining - (4 - counting)) < 0.25)
            counted(1)
    }
    onCurrentChanged: {
        if (current > 0 && lines[current - 1].text === "" && Player.playing && visible
                && Math.abs(starts[current] - leadLight - clock) < 0.25)
            counted(1.6)
    }
    // ── El final sin letra ──
    // Ha pasado el último verso y la canción sigue un buen rato (`minOutro`): la letra se funde y en su
    // sitio queda una onda (`wave`). `sinceVoice` y `toEnd`, en segundos: lo que hace que calló la voz y
    // lo que le queda a la canción.
    readonly property real minOutro: 6
    readonly property bool ended: lines.length > 1 && current === lines.length - 1 && lines[current].text === ""
    readonly property real songEnd: Player.duration - Catalog.lyricsDelay
    readonly property real sinceVoice: ended ? (clock - starts[current]) / ritmo : 0
    readonly property real toEnd: ended ? Math.max(0, songEnd - clock) / ritmo : 0
    // Leyendo con la rueda vuelve la letra.
    readonly property bool outro: ended && (songEnd - starts[current]) / ritmo >= minOutro && sinceVoice > 0.5 && !reading
    property real veil: outro ? 1 : 0
    Behavior on veil { NumberAnimation { duration: root.outro ? Theme.animSheet * 3 : Theme.animNormal; easing.type: Easing.OutQuad } }
    // Fuerza de la música: el nivel que mide mpv (`Player.nivel`, que se lo pide la ventana mientras
    // `measuring`), más lo que sobresalen los golpes de lo que venía sonando.
    readonly property bool measuring: outro && visible && Player.playing && !low && !Theme.reducedMotion
    property real loud: 0
    property real usual: 0
    function hear(seconds) {
        loud += (Player.nivel - loud) * Math.min(1, seconds * (Player.nivel > loud ? 14 : 5))
        usual += (Player.nivel - usual) * Math.min(1, seconds * 0.8)
    }
    readonly property real strength: measuring || !Player.playing ? Math.min(1, 0.55 * loud + 2.2 * Math.max(0, loud - usual)) : 0.3
    // Entre 0 y 1, suave, según `x` va de `a` a `b`.
    function ramp(a, b, x) {
        const t = Math.max(0, Math.min(1, (x - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }
    // Color de la carátula, para la cuenta atrás y la entrada del verso que la sigue.
    property color tint: Theme.text

    // Sin reloj en marcha (una pausa, una línea ya iluminada), despierta justo al empezar la
    // siguiente en vez de esperar al próximo aviso de mpv, que llegaría hasta 0,1 s tarde.
    function programa() {
        wake.stop()
        if (!visible || stepping || !Player.playing || starts.length === 0)
            return
        let left = Infinity
        if (scrollLine + 1 < starts.length)
            left = starts[scrollLine + 1] - leadScroll - ahora()
        if (current + 1 < starts.length)
            left = Math.min(left, starts[current + 1] - leadLight - ahora())
        left /= ritmo
        if (left > 0 && left < 0.3) {
            wake.interval = Math.ceil(left * 1000) + 1
            wake.start()
        }
    }
    Timer {
        id: wake
        onTriggered: if (!root.stepping) root.setClock(Math.max(root.clock, root.ahora()))
    }

    // Hasta cuándo cambia algo en la línea activa: el barrido (con la línea entera de golpe,
    // nada) y su brillo.
    readonly property real fillEnd: {
        const line = current >= 0 ? lines[current] : undefined
        if (!line || !(estimate || (line.w && line.w.length)))
            return -1
        return timing(current).reduce((last, w) => Math.max(last, w.end), -1) + 0.3
    }
    readonly property real glowSeconds: 1.6
    readonly property bool glowing: !low && Theme.blur
    readonly property real glowEnd: glowing && current >= 0 && lines[current] && lines[current].text !== ""
        ? lines[current].t + glowSeconds : -1
    // Se está cantando (o dura el brillo) y se ve: el reloj avanza por su cuenta. Si no, va a los
    // diez pasos por segundo de mpv.
    // En un silencio también: para que el punto respire (a 30 Hz) y la cuenta atrás sea exacta.
    readonly property bool ticking: !low && visible && Player.playing && lines.length > 0
        && (resting || outro || clock < Math.max(fillEnd, glowEnd))
    readonly property bool calm: resting && remaining > 4.3
    readonly property bool stepping: ticking || moving && !low && Player.playing
    onSteppingChanged: {
        fresh = stepping
        if (!stepping)
            programa()
    }
    FrameAnimation {
        // Los fotogramas se ven a intervalos iguales aunque el aviso llegue a destiempo: se avanza
        // con el ritmo medio. Uno que tarda mucho frena el movimiento en vez de hacerlo saltar.
        property real pace: 0
        running: root.visible && (root.moving || root.ticking && root.quality && !root.calm)
        onRunningChanged: pace = 0
        onTriggered: {
            const step = Math.min(frameTime, 0.05)
            pace = pace > 0 ? pace + (step - pace) * 0.15 : step
            if (root.moving)
                root.mueve(pace)
            if (root.stepping)
                root.advance(pace)
        }
    }
    // «Equilibrado», y la espera de un silencio: a 30 Hz. (`FrameAnimation` redibuja la ventana a la frecuencia de la pantalla
    // aunque se salten fotogramas.)
    Timer {
        property double last: 0
        interval: 33
        repeat: true
        running: root.ticking && (!root.quality || root.calm) && !root.moving
        onRunningChanged: last = Date.now()
        onTriggered: {
            const now = Date.now()
            root.advance((now - last) / 1000)
            last = now
        }
    }

    // ── Entrada y cambio de letra ────────────────────────────────────────────────────────────

    // Opacidad de toda la letra: aparece ya colocada, y al cambiar de letra se funde.
    property real entry: 0
    NumberAnimation {
        id: enter
        target: root
        property: "entry"
        to: 1
        duration: Theme.animNormal
        easing.type: Easing.OutCubic
    }
    SequentialAnimation {
        id: swap
        NumberAnimation { target: root; property: "entry"; to: 0; duration: Theme.animPress; easing.type: Easing.OutQuad }
        ScriptAction { script: root.muestra() }
    }
    // Cada fuente publica su letra según llega (`Player.lyrics`). La primera espera un suspiro por
    // si detrás viene otra mejor; las siguientes sustituyen a la que se ve con un fundido.
    Timer {
        id: settle
        interval: 160
        onTriggered: root.muestra()
    }
    Connections {
        target: Catalog
        function onLyricsChanged() {
            if (root.lines.length === 0)
                settle.restart()
            else if (!swap.running)
                swap.start()
        }
    }
    property bool waiting: false
    function muestra() {
        // Recién creada aún no tiene tamaño ni todas sus líneas (el `Loader` es asíncrono y las
        // reparte en varios fotogramas): `ajusta` vuelve a llamar cuando las tenga.
        waiting = !complete()
        if (waiting)
            return
        enter.stop()
        entry = 0
        const next = Catalog.lyrics
        starts = next.map(line => line.t)
        lines = next
        if (next.length === 0) {
            current = scrollLine = -1
            return
        }
        emptySettled = false
        retoma()
    }
    // Pone la letra donde va la canción, sin recorrido: al crearse, al cambiar de letra y al volver
    // a verse.
    function retoma() {
        if (lines.length === 0)
            return
        reading = false
        escucha()
        clock = position
        current = indexAt(clock + leadLight, 0)
        scrollLine = viewLine()
        coloca("quieta")
        programa()
        enter.restart()
    }
    Component.onCompleted: Qt.callLater(muestra)
    onVisibleChanged: {
        if (visible)
            retoma()
        else
            entry = 0
    }

    clip: lines.length === 0

    // Letra vacía (nada suena, o la canción no tiene letra): el decorado, tenue y abajo. Sonando,
    // el decorado y el aviso esperan un momento antes de salir: mientras llega la letra de la
    // canción nueva no parpadean.
    property bool emptySettled: false
    Timer {
        interval: 1500
        running: root.lines.length === 0 && Player.title !== "" && !root.emptySettled
        onTriggered: root.emptySettled = true
    }
    Connections {
        target: Player
        function onTitleChanged() { root.emptySettled = false }
    }

    Decorado {
        width: parent.width
        height: Math.min(parent.height * 0.62, 380)
        y: parent.height - height - root.timingHeight
        zona: "arranque"
        align: Qt.AlignHCenter
        wanted: root.lines.length === 0 && (Player.title === "" || root.emptySettled)
        base: 0.6
    }

    Text {
        visible: root.lines.length === 0 && Player.title !== "" && root.emptySettled
        width: parent.width
        horizontalAlignment: root.centered ? Text.AlignHCenter : Text.AlignLeft
        text: Theme.t("Sin letra sincronizada para esta canción.")
        color: Theme.textFaint
        font.pixelSize: Theme.fontBody
        wrapMode: Text.WordWrap
    }

    // Deja sitio abajo para el ajuste de retraso.
    readonly property real timingHeight: showTiming && lines.length ? Theme.hit + 8 : 0

    // ── Renglones ────────────────────────────────────────────────────────────────────────────

    // Alto de un renglón: fijo, para saber dónde va cada línea sin esperar a que Qt la mida (las
    // letras japonesas salen de otra fuente, algo más alta).
    readonly property int rowHeight: Math.round(fontSize * 1.2)

    function measure(text) {
        return metrics.advanceWidth(text) - 0.3 * text.length
    }
    // Reparte la línea `i` en renglones según su ancho. Las sílabas de una palabra no se separan; en
    // japonés y chino, que no usan espacios, se parte entre dos caracteres cualesquiera. Una palabra
    // más ancha que la línea va sola y se encoge (`fit`). Cada renglón lleva su texto y `knots`: por
    // dónde va la voz en cada momento, `[segundos, píxeles, segundos, píxeles…]` (vacío si se
    // ilumina entero). `epoch` no se usa: está para que el enlace se rehaga al cambiar la fuente.
    function layout(i, room, guess, epoch) {
        const words = timing(i)
        const timed = guess || (lines[i].w || []).length > 0
        const chunks = []
        for (let k = 0; k < words.length; ++k) {
            const prev = k > 0 ? words[k - 1] : null
            const together = prev && prev.join && !cjk.test(prev.text.slice(-1)) && !cjk.test(words[k].text.charAt(0))
            if (!together)
                chunks.push({ words: [], text: "", spaced: prev !== null && !prev.join })
            const chunk = chunks[chunks.length - 1]
            chunk.words.push({ at: chunk.text.length, end: chunk.text.length + words[k].text.length, word: words[k] })
            chunk.text += words[k].text
        }
        const rows = []
        let row = null
        for (const chunk of chunks) {
            const joined = row ? row.text + (chunk.spaced ? " " : "") + chunk.text : ""
            if (!row || measure(joined) > room) {
                row = { text: chunk.text, words: [] }
                rows.push(row)
            } else {
                row.text = joined
            }
            const offset = row.text.length - chunk.text.length
            for (const w of chunk.words)
                row.words.push({ at: offset + w.at, end: offset + w.end, word: w.word })
        }
        return rows.map(r => {
            const width = measure(r.text)
            const knots = []
            if (timed)
                for (const w of r.words)
                    knots.push(w.word.start, measure(r.text.slice(0, w.at)), w.word.end, measure(r.text.slice(0, w.end)))
            return { text: r.text, width: width, fit: Math.min(1, room / width), knots: knots }
        })
    }
    // Hasta dónde llega la luz en un renglón (píxeles) en el momento `time`. El centro del borde
    // suave va con la voz: en la primera sílaba entra desde fuera y tras la última termina de salir.
    readonly property real softEdge: fontSize * 0.9
    function lightEdge(knots, time) {
        const n = knots.length
        if (n === 0)
            return 1e5
        const half = softEdge / 2
        if (time <= knots[0])
            return half * Math.max(0, 1 - (knots[0] - time) / 0.12)
        const last = knots[n - 2]
        if (time >= last)
            return time >= last + 0.2 ? 1e5 : knots[n - 1] + half * (1 + (time - last) / 0.2)
        let k = 0
        while (knots[k + 2] <= time)
            k += 2
        const span = knots[k + 2] - knots[k]
        return half + knots[k + 1] + (span > 0 ? (knots[k + 3] - knots[k + 1]) * (time - knots[k]) / span : 0)
    }

    // ── Movimiento ───────────────────────────────────────────────────────────────────────────

    // La cuadrilla: tantas líneas como caben (más un margen), que se reciclan. La línea `i` la
    // lleva siempre el hueco `i % slots`, así que al avanzar solo cambia de contenido el que sale por
    // arriba. `first` es la primera línea que tiene hueco.
    readonly property real minHeight: fontSize * 1.8
    readonly property int above: Math.ceil(height * anchorRatio / minHeight) + 2
    readonly property int slots: Math.max(8, 4 * Math.ceil((above + height * (1 - anchorRatio) / minHeight + 4) / 4))
    property int first: 0
    function complete() {
        if (width <= 0 || height <= 0 || repeater.count !== slots)
            return false
        for (let k = 0; k < slots; ++k)
            if (!repeater.itemAt(k))
                return false
        return true
    }
    function lineItem(i) {
        const item = repeater.itemAt(i % slots)
        return item && item.at === i ? item : null
    }

    // Borde de arriba de la primera línea de la canción (muy lejos si ya no tiene hueco).
    property real songTop: 0

    // Calcula el sitio de cada línea con la de `scrollLine` a su altura (o la que se está leyendo). Nunca deja hueco arriba: al
    // empezar la canción la letra llena la zona desde arriba y la línea que suena baja hasta su
    // altura; desde ahí se queda fija y la letra sube. Cómo llega cada una (`how`):
    //   quieta   ya está en su sitio, sin recorrido
    //   ajusta   cambia el sitio (tamaño de la ventana, fuente…), sin tocar lo que se esté moviendo
    //   desliza  desde donde está, con su muelle
    //   salta, vuelve   aparece con un fundido, desde un poco más abajo o más arriba
    onAnchorRatioChanged: Qt.callLater(ajusta)
    property bool moving: false
    property double movedAt: 0
    function coloca(how) {
        if (lines.length === 0 || scrollLine < 0 || repeater.count === 0)
            return
        // Los fotogramas se paran con la ventana tapada, y lo que quedara por recorrer se iría
        // sumando: al volver, la letra venía volando desde lejos.
        const stalled = moving && Date.now() - movedAt > 250
        if (how === "desliza" && (stalled || Theme.reducedMotion))
            how = "quieta"
        else if (how !== "ajusta" && Theme.reducedMotion)
            how = "quieta"
        const anchor = reading ? Math.min(readLine, lines.length - 1) : scrollLine
        const forward = anchor >= anchored
        anchored = anchor

        first = Math.max(0, anchor - above)
        const last = Math.min(lines.length, first + slots) - 1
        const items = []
        for (let i = first; i <= last; ++i) {
            const item = lineItem(i)
            if (!item)
                return
            items.push(item)
        }
        const mid = anchor - first
        let y = Math.round(viewport.height * anchorRatio - items[mid].height / 2 + (reading ? readShift : 0))
        for (let k = 0; k < mid; ++k)
            y -= items[k].height
        if (first === 0 && y > 0) {
            // Leyendo, el tope no se acumula: al girar hacia el otro lado se mueve enseguida.
            readShift -= y
            y = 0
        }
        songTop = first === 0 ? y : -1e6

        const shift = how === "salta" ? fontSize : how === "vuelve" ? -fontSize : 0
        let known = null
        for (const item of items) {
            if (item.placed === item.at && (how === "desliza" || how === "ajusta")) {
                if (how === "desliza")
                    item.slide += item.rest - y
                known = known || item
            } else {
                item.slide = shift
                item.speed = 0
            }
            item.rest = y
            y += item.height
        }
        for (let k = 0; k < items.length; ++k) {
            const item = items[k]
            // Las que acaban de entrar en la cuadrilla acompañan a su vecina.
            if (item.placed !== item.at) {
                const beside = how === "desliza" || how === "ajusta" ? (known && k < items.indexOf(known) ? known : items[k - 1]) : null
                if (beside) {
                    item.slide = beside.slide
                    item.speed = beside.speed
                }
                item.placed = item.at
            }
            // Las que van detrás son más perezosas: la letra se estira al arrancar y se recoge al llegar.
            const lag = Math.max(0, forward ? k - mid : mid - k)
            item.pull = low ? 14 : 10.5 / (1 + 0.07 * Math.min(lag, 8))
        }
        if (shift !== 0) {
            enter.stop()
            entry = 0
            enter.start()
        }
        if (!moving && items.some(item => item.slide !== 0)) {
            movedAt = Date.now()
            moving = true
        }
    }
    property int anchored: 0
    // Un paso del muelle (amortiguamiento crítico: llega sin pasarse), con la solución exacta: da lo
    // mismo a 60 que a 120 Hz.
    function mueve(seconds) {
        let alive = false
        for (let k = 0; k < repeater.count; ++k) {
            const item = repeater.itemAt(k)
            if (!item || (item.slide === 0 && item.speed === 0))
                continue
            const drag = Math.exp(-item.pull * seconds)
            const push = (item.speed + item.pull * item.slide) * seconds
            const slide = (item.slide + push) * drag
            const speed = (item.speed - item.pull * push) * drag
            const done = Math.abs(slide) < 0.15 && Math.abs(speed) < 4
            item.slide = done ? 0 : slide
            item.speed = done ? 0 : speed
            alive = alive || !done
        }
        movedAt = Date.now()
        moving = alive
    }
    // Ha cambiado el sitio de las líneas por otra cosa que el paso de la canción.
    function ajusta() {
        if (waiting)
            muestra()
        else
            coloca("ajusta")
    }

    // ── Leer con la rueda ────────────────────────────────────────────────────────────────────

    // La rueda recorre la letra entera sin tocar la canción; tres segundos después de la última
    // vuelta, vuelve sola a la voz. En pausa se queda: no hay voz a la que volver. `readLine` es la
    // línea que queda a la altura de la que suena y `readShift`, lo que le falta en píxeles.
    property bool reading: false
    property int readLine: 0
    property real readShift: 0
    function lee(pixels, glides) {
        if (lines.length === 0)
            return
        if (!reading) {
            reading = true
            readLine = scrollLine
            readShift = 0
        }
        readShift += pixels
        for (;;) {
            const here = lineItem(readLine)
            const beside = lineItem(readLine + (readShift < 0 ? 1 : -1))
            if (!here || !beside)
                break
            const gap = (here.height + beside.height) / 2
            if (Math.abs(readShift) < gap)
                break
            readLine = beside.at
            readShift += readShift < 0 ? gap : -gap
        }
        // Tope de abajo: la última línea. (El de arriba lo pone `coloca`.)
        if (readLine === lines.length - 1)
            readShift = Math.max(0, readShift)
        coloca(glides ? "desliza" : "ajusta")
        waitToReturn()
    }
    function waitToReturn() {
        returnTimer.stop()
        if (reading && Player.playing)
            returnTimer.start()
    }
    Timer {
        id: returnTimer
        interval: 3000
        onTriggered: {
            root.reading = false
            const steps = root.scrollLine - root.readLine
            root.coloca(Math.abs(steps) <= 6 ? "desliza" : steps > 0 ? "salta" : "vuelve")
        }
    }
    WheelHandler {
        target: null
        orientation: Qt.Vertical
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            // El trackpad ya trae el desplazamiento fino y su inercia; una muesca de ratón baja lo
            // mismo que en el resto de la app (`WheelScroll`) y se desliza.
            if (event.pixelDelta.y !== 0)
                root.lee(event.pixelDelta.y, false)
            else if (event.angleDelta.y !== 0)
                root.lee(event.angleDelta.y, true)
            event.accepted = true
        }
    }

    // Ratón: un solo gestor de clic para toda la letra, que averigua la línea pinchada, y sin
    // seguir el puntero (nada de HoverHandler): mientras la letra se mueve bajo el puntero, Qt
    // repasa la escena en cada fotograma para el «hover» y la letra pasaba de ~5 % a ~25 % de
    // CPU.
    function lineUnder(point) {
        for (let k = 0; k < repeater.count; ++k) {
            const item = repeater.itemAt(k)
            if (item && item.at >= 0 && !item.gap && item.opacity > 0.05 && point.y >= item.y && point.y < item.y + item.height)
                return item.at
        }
        return -1
    }
    // Pinchar una línea salta a ese momento de la canción.
    TapHandler {
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: eventPoint => {
            const at = root.lineUnder(eventPoint.position)
            if (at < 0)
                return
            // La línea pinchada está a la vista: va a su sitio deslizándose, sin esperar a mpv.
            root.reading = false
            root.clock = root.starts[at]
            root.current = at
            root.scrollLine = at
            root.coloca("desliza")
            Player.seek(root.lines[at].t + Catalog.lyricsDelay)
        }
    }

    // Lo que se ve de una línea según lo cerca que esté de un borde: se funde entera antes de llegar
    // a él, así que ninguna sale cortada. (Por línea y no con una máscara: el texto sigue nítido y no
    // hay otra capa que copiar en cada paso del barrido.) Arriba solo si la letra ya ha subido: al
    // empezar la canción, la primera línea va pegada al borde.
    readonly property real difuminado: Math.min(84, viewport.height * 0.18)
    function asomo(y, alto, activa) {
        if (activa)
            return 1
        const arriba = Math.min(difuminado, -songTop)
        const a = arriba < 1 ? 1 : Math.max(0, Math.min(1, y / arriba))
        const b = Math.max(0, Math.min(1, (viewport.height - y - alto) / difuminado))
        const t = Math.min(a, b)
        return t * t * (3 - 2 * t)
    }

    // Lo que se ve de una línea apagada, y de lo que aún no se ha cantado de la que suena. Más al leer
    // con la rueda, y algo menos en un silencio: destaca el verso que viene (`poise`).
    property real dimmed: reading ? 0.6 : resting ? 0.22 : 0.3
    Behavior on dimmed { NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutQuad } }

    // Lo que el brillo sobresale del texto.
    readonly property int halo: 20

    // La letra termina encima del pie de retraso: sin este recorte, las líneas de abajo se
    // dibujaban sobre él. Por los otros lados deja sitio al brillo.
    Item {
        x: -root.halo
        y: -root.halo
        width: root.width + 2 * root.halo
        height: root.height - root.timingHeight + root.halo
        clip: root.timingHeight > 0

        Item {
            id: viewport
            x: root.halo
            y: root.halo
            width: root.width
            height: root.height - root.timingHeight
            opacity: root.entry
            onHeightChanged: Qt.callLater(root.ajusta)
            onWidthChanged: Qt.callLater(root.ajusta)

            Repeater {
                id: repeater
                model: root.slots
                onItemAdded: Qt.callLater(root.ajusta)

                Item {
                    id: line
                    required property int index
                    // Línea de la letra que lleva este hueco (-1: ninguna).
                    readonly property int at: {
                        const i = root.first + (((index - root.first) % root.slots) + root.slots) % root.slots
                        return i < root.lines.length ? i : -1
                    }
                    readonly property var lyric: at >= 0 ? root.lines[at] : null
                    readonly property bool gap: lyric !== null && lyric.text === ""
                    readonly property real start: lyric !== null ? lyric.t : 0
                    readonly property real end: at >= 0 && at + 1 < root.lines.length ? root.lines[at + 1].t : start + 6
                    readonly property bool active: at >= 0 && at === root.current
                    // El silencio tras el último verso no espera a nadie: no ocupa sitio.
                    readonly property bool gapShown: gap && at + 1 < root.lines.length
                    // Verso que sigue a un silencio: espera más claro que los demás, y entra con el color
                    // de la cuenta atrás.
                    readonly property bool awaited: !gap && at > 0 && root.lines[at - 1].text === ""
                    property real poise: awaited && (active || root.current === at - 1) ? 1 : 0
                    Behavior on poise { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.animSheet; easing.type: Easing.OutQuad } }
                    readonly property real base: Math.max(root.dimmed, root.dimmed + (0.55 - root.dimmed) * poise)
                    readonly property real warmth: awaited && active ? Math.min(1, Math.exp(-1.8 * (root.clock - start))) : 0
                    readonly property var rows: lyric !== null && !gap && width > 0
                        ? root.layout(at, width * 0.98, root.estimate, root.fontEpoch) : []
                    readonly property string romaText: lyric !== null && !gap && root.showRoma ? (lyric.roma || "") : ""
                    readonly property string trText: lyric !== null && !gap && root.showTranslation ? (lyric.tr || "") : ""
                    readonly property bool hasSubLines: romaText !== "" || trText !== ""

                    // Su sitio (`rest`) y lo que le falta para llegar (`slide`, a velocidad `speed` y con
                    // el tirón `pull`): los llevan `coloca` y `mueve`. `placed`: la línea que ya colocó.
                    property int placed: -1
                    property real rest: 0
                    property real slide: 0
                    property real speed: 0
                    property real pull: 10
                    y: rest + slide
                    width: viewport.width
                    height: lyric === null ? 0
                        : gap ? (gapShown ? Math.round(root.fontSize * 1.5) : 0)
                        : body.height + (hasSubLines ? Math.ceil(subLines.implicitHeight) + 6 : 0) + Math.round(root.fontSize * 0.6)
                    onHeightChanged: Qt.callLater(root.ajusta)

                    // 0 = apagada, 1 = la que suena.
                    property real light: active ? 1 : 0
                    Behavior on light { enabled: !Theme.reducedMotion; NumberAnimation { duration: 250; easing.type: Easing.OutQuad } }
                    // Se dibuja con luz (`letra.frag`): la que suena, la que se apaga y la siguiente, que
                    // se prepara mientras llega a su sitio.
                    readonly property bool lit: lyric !== null && !gap && (active || light > 0.004 || at === root.scrollLine)

                    visible: lyric !== null && (!gap || gapShown)
                    opacity: visible ? root.asomo(y, height - root.fontSize * 0.6, active) * (1 - root.veil) : 0

                    Accessible.role: Accessible.Button
                    Accessible.name: lyric === null || gap ? "" : lyric.text
                    Accessible.ignored: lyric === null || gap
                    Accessible.onPressAction: Player.seek(line.start + Catalog.lyricsDelay)

                    // Intensidad del brillo: de 0,9 a 0 en `glowSeconds` desde que empieza la línea. Sale
                    // del reloj de la letra y no de una animación propia, que añadiría fotogramas.
                    readonly property real glow: {
                        if (!active || !root.glowing)
                            return 0
                        const t = (root.clock - start) / root.glowSeconds
                        return t < 0 || t >= 1 ? 0 : 0.9 * (1 - t) * (1 - t)
                    }

                    // ---- Línea con texto ----
                    Item {
                        id: body
                        visible: !line.gap
                        width: parent.width
                        height: line.rows.length * root.rowHeight

                        // Las inactivas, algo más pequeñas (desde donde se alinea el texto). En «bajo» o
                        // movimiento reducido, no: el texto escalado queda algo menos nítido.
                        transform: Scale {
                            origin.x: root.centered ? body.width / 2 : 0
                            origin.y: body.height / 2
                            xScale: root.low || Theme.reducedMotion ? 1 : 0.95 + 0.05 * Math.max(line.light, line.poise)
                            yScale: xScale
                        }

                        Repeater {
                            model: line.rows

                            Item {
                                id: row
                                required property var modelData
                                required property int index
                                y: index * root.rowHeight
                                width: line.width
                                height: root.rowHeight

                                Text {
                                    id: label
                                    x: root.centered ? Math.round((row.width - implicitWidth) / 2) : 0
                                    y: Math.round((row.height - implicitHeight) / 2)
                                    text: row.modelData.text
                                    color: Theme.text
                                    opacity: line.base
                                    font.pixelSize: Math.max(8, Math.floor(root.fontSize * row.modelData.fit))
                                    font.family: Theme.lyricsFamily
                                    font.weight: Theme.lyricsWeight
                                    font.letterSpacing: -0.3
                                }

                                // Con luz: el mismo texto, guardado en una textura que no cambia, y
                                // `letra.frag`, que lo ilumina hasta `frente`. En cada paso solo cambia ese
                                // número. (Una `Text` recortada encima de cada palabra creaba y destruía
                                // objetos varias veces por segundo y cortaba la letra con un borde duro.)
                                Loader {
                                    active: line.lit
                                    x: label.x - root.halo
                                    y: label.y - root.halo
                                    width: label.width + 2 * root.halo
                                    height: label.height + 2 * root.halo

                                    sourceComponent: ShaderEffect {
                                        id: shine
                                        readonly property rect area: Qt.rect(-margen, -margen, width, height)
                                        // El ancho medido y el dibujado pueden diferir en un píxel.
                                        readonly property real ratio: row.modelData.width > 0 ? label.implicitWidth / row.modelData.width : 1

                                        property real margen: root.halo
                                        property size caja: Qt.size(width, height)
                                        property real suave: root.softEdge
                                        property real frente: root.lightEdge(row.modelData.knots, root.clock) * ratio
                                        property real viveza: line.light
                                        property real tenue: line.base
                                        // Tras un silencio: el color, que se aclara, y el destello de los
                                        // puntos en la primera letra.
                                        property color tinte: root.tint
                                        property real calor: line.warmth
                                        property real chispa: row.index === 0 && root.glowing ? line.warmth * line.warmth : 0
                                        property real em: root.fontSize
                                        property real brillo: line.glow
                                        // La elevación que queda, en píxeles enteros de la pantalla: a medio
                                        // píxel el texto se ve borroso.
                                        readonly property bool lifts: !root.low && !Theme.reducedMotion && row.modelData.knots.length > 0
                                        readonly property real dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1
                                        property real pico: lifts ? 0.05 * root.fontSize : 0
                                        property real poso: lifts ? Math.round(0.02 * root.fontSize * dpr) / dpr : 0
                                        property var nitida: ShaderEffectSource {
                                            sourceItem: label
                                            sourceRect: shine.area
                                            hideSource: true
                                            width: shine.width
                                            height: shine.height
                                            visible: false
                                        }
                                        property var borrosa: ShaderEffectSource {
                                            sourceItem: root.glowing ? label : null
                                            sourceRect: shine.area
                                            textureSize: Qt.size(Math.max(1, Math.ceil(shine.width / 5)), Math.max(1, Math.ceil(shine.height / 5)))
                                            smooth: true
                                            width: shine.width
                                            height: shine.height
                                            visible: false
                                        }
                                        fragmentShader: "qrc:/qt/qml/app/musicplayer/shaders/letra.frag.qsb"
                                    }
                                }
                            }
                        }
                    }

                    // Romaji y traducción debajo de la línea principal (solo en español, ADR-31).
                    Column {
                        id: subLines
                        visible: line.hasSubLines
                        anchors.top: body.bottom
                        anchors.topMargin: 4
                        width: parent.width
                        spacing: 2
                        opacity: line.base + (1 - line.base) * line.light

                        Text {
                            visible: line.romaText !== ""
                            width: parent.width
                            horizontalAlignment: root.centered ? Text.AlignHCenter : Text.AlignLeft
                            text: line.romaText
                            color: Theme.textMuted
                            opacity: 0.6 + 0.22 * line.light
                            font.family: Theme.lyricsFamily
                            font.pixelSize: Math.max(Theme.fontSmall, Math.round(root.fontSize * 0.52))
                            font.italic: true
                            wrapMode: Text.WordWrap
                        }

                        Text {
                            visible: line.trText !== ""
                            width: parent.width
                            horizontalAlignment: root.centered ? Text.AlignHCenter : Text.AlignLeft
                            text: line.trText
                            color: Theme.textMuted
                            opacity: 0.68 + 0.24 * line.light
                            font.family: Theme.lyricsFamily
                            font.pixelSize: Math.max(Theme.fontSmall, Math.round(root.fontSize * 0.56))
                            wrapMode: Text.WordWrap
                        }
                    }
                }
            }

            // ---- El final sin letra ----
            // Un punto se abre en una onda que se mueve con la música, se calma en los últimos segundos
            // y vuelve a ser un punto que se apaga con la canción. Todo sale de la posición. En «bajo» o
            // con movimiento reducido, la onda está quieta.
            ShaderEffect {
                id: wave
                readonly property real open: root.ramp(0.5, 2.2, root.sinceVoice) * root.ramp(0.3, 3, root.toEnd)
                visible: root.veil > 0.01 && root.ended
                opacity: root.veil * root.ramp(0, 0.4, root.toEnd)
                anchors.centerIn: parent
                width: Math.min(viewport.width, 560)
                height: Math.min(viewport.height, 260)
                property real fase: root.low || Theme.reducedMotion ? 0 : root.clock
                property real largo: 2 + (width - 2 * root.fontSize) * open
                property real alto: height * 0.36 * root.strength * open * root.ramp(0, 5, root.toEnd)
                property real grueso: 2.4 + root.fontSize * 0.26 * (1 - open)
                property size caja: Qt.size(width, height)
                property color tinte: root.tint
                property color nucleo: Qt.tint(Theme.text, Qt.rgba(root.tint.r, root.tint.g, root.tint.b, 0.25))
                fragmentShader: "qrc:/qt/qml/app/musicplayer/shaders/onda.frag.qsb"
            }

            // ---- Cuenta atrás de un silencio ----
            // Va en el hueco de encima del verso que viene. Mientras falta mucho, un punto que respira;
            // en los últimos segundos se abre en tres, que se encienden uno a uno, y al llegar la voz
            // caen en la primera letra y la encienden (`calor` y `chispa` de `letra.frag`). Todo sale de
            // lo que falta (`remaining`): saltar, pausar o corregir el retraso no la descoloca. En «bajo» o
            // con movimiento reducido no respira ni cae.
            Item {
                id: count
                readonly property Item hole: root.resting && repeater.count > 0 ? root.lineItem(root.current) : null
                readonly property Item verse: root.resting && repeater.count > 0 ? root.lineItem(root.current + 1) : null
                readonly property bool still: root.low || Theme.reducedMotion
                readonly property real open: still ? (root.remaining < 4 ? 1 : 0) : 1 - root.ramp(3.3, 4.1, root.remaining)
                readonly property real fall: still ? 0 : Math.pow(Math.max(0, Math.min(1, 1 - root.remaining / 0.42)), 2)
                readonly property real breath: still ? 0.5 : 0.5 + 0.5 * Math.sin(2.2 * root.clock)
                readonly property real dot: root.fontSize * 0.32
                readonly property real homeX: root.centered ? viewport.width / 2 : root.fontSize * 1.05
                readonly property real homeY: hole ? hole.y + hole.height / 2 : 0
                // Centro de la primera letra del verso.
                readonly property var firstRow: verse && verse.rows.length > 0 ? verse.rows[0] : null
                readonly property real letterX: firstRow
                    ? (root.centered ? (viewport.width - firstRow.width * firstRow.fit) / 2 : 0) + root.measure(firstRow.text.charAt(0)) / 2
                    : homeX
                readonly property real letterY: verse ? verse.y + root.rowHeight / 2 : homeY
                visible: hole !== null && verse !== null
                opacity: hole ? hole.opacity * root.ramp(0, 0.4, root.clock - hole.start + (root.current === 0 ? 1 : 0)) : 0

                Repeater {
                    model: 3

                    Rectangle {
                        required property int index
                        // Encendido: el primero a falta de 3 segundos, el segundo de 2 y el tercero de 1.
                        readonly property real on: root.ramp(0, 0.15, 3 - index - root.remaining)
                        readonly property real pop: count.still ? 0 : on * Math.exp(-5 * Math.max(0, 3 - index - root.remaining))
                        readonly property real fromX: count.homeX + (index - 1) * root.fontSize * 0.72 * count.open
                        // Grande y reducido: a tamaño real, Qt lo dibuja con pocos lados y se nota al crecer.
                        width: 3 * count.dot
                        height: width
                        radius: width / 2
                        x: fromX + (count.letterX - fromX) * count.fall - width / 2
                        y: count.homeY + (count.letterY - count.homeY) * count.fall
                           - root.fontSize * 0.36 * (1 - 0.25 * index) * Math.sin(Math.PI * count.fall) - height / 2
                        color: root.tint
                        scale: 1 / 3 * (1 + (1 - count.open) * (0.15 + 0.4 * count.breath) + 0.4 * pop * count.open) * (1 - 0.35 * count.fall)
                        // Cerrados se ve uno solo.
                        opacity: (index === 1 ? 0.55 + 0.3 * count.breath : 0) * (1 - count.open) + (0.3 + 0.7 * on) * count.open
                    }
                }
            }
        }
    }

    // Ajuste de retraso de la letra de esta canción.
    LyricsTiming {
        visible: root.timingHeight > 0
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
    }
}
