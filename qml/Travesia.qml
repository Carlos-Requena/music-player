import QtQuick
import QtQuick.Window
import app.musicplayer

// El río del año visto de cerca, para «Tu año» (elegida por el propietario entre tres): los meses a lo
// largo de un cauce que se ensancha con lo que sonó, del color de sus carátulas, y una cámara que viaja
// por él (`meta*`) y se vence hacia el ratón. Las carátulas flotan a distintas distancias.
// Solo dibuja: qué hay en un punto lo dice `enPunto`, y el ratón lo lleva quien la usa (un gestor por
// carátula en movimiento obligaría a repasar la escena en cada fotograma, TRAMPAS).
Item {
    id: root

    // Los doce meses (`tuAnoJson.cauce`).
    property var cauce: []
    // Dónde va la cámara: el mes (0 a 11), el aumento y lo que baja la mirada.
    property real metaMes: 0
    property real metaZoom: 1
    property real metaY: 0
    property bool activa: visible
    // Ratón respecto al centro (-0,5 a 0,5).
    property real ratonX: 0
    property real ratonY: 0
    // Lo que ocupan las letras (parte del ancho, arriba) y si abajo hay algo encima: ahí se apagan las carátulas.
    property real letras: 0.62
    property bool abajoOcupado: false
    // Mientras se ve el año entero, los meses se pueden pulsar.
    property bool mesesVivos: false

    readonly property real paso: 420
    readonly property real origen: -0.5 * paso
    readonly property real largo: 12 * paso
    readonly property real bajo: 14
    readonly property real alto: 132
    readonly property real horizonte: 0.57
    // Lo mismo se ve en una ventana pequeña: el mundo se escala con su alto.
    readonly property real escala: Math.max(0.6, height / 860)

    property real camX: 0
    property real camZ: 0.7
    property real camY: 0
    property real t: 0
    readonly property real viaje: Math.abs(metaMes * paso - camX)
    // Con la mirada y el paralaje ya aplicados: es lo que leen el sombreador y las carátulas.
    readonly property real zoom: camZ * escala
    readonly property real miraX: camX + ratonX * 90 / zoom
    readonly property real miraY: camY + ratonY * 60 / zoom

    // De golpe al sitio (al abrir, o con movimiento reducido).
    function coloca() {
        camX = metaMes * paso
        camZ = metaZoom
        camY = metaY
    }

    readonly property bool ventanaVista: Window.visibility !== Window.Hidden && Window.visibility !== Window.Minimized
    readonly property bool corre: activa && ventanaVista && !Theme.reducedMotion
    readonly property bool viajando: viaje > 1.5 || Math.abs(metaZoom - camZ) > 0.003 || Math.abs(metaY - camY) > 0.5
                                     || Math.abs(ratonX - ratonAntes.x) + Math.abs(ratonY - ratonAntes.y) > 0.002
    property point ratonAntes: Qt.point(0, 0)
    function avanza(dt) {
        const k = 1 - Math.exp(-dt * 2.5)
        camX += (metaMes * paso - camX) * k
        camZ += (metaZoom - camZ) * k
        camY += (metaY - camY) * k
        t += dt
        ratonAntes = Qt.point(ratonX, ratonY)
    }
    // Mientras la cámara viaja, con los fotogramas de la pantalla (60 por segundo como mucho).
    FrameAnimation {
        property real pendiente: 0
        running: root.corre && root.viajando
        onRunningChanged: pendiente = 0
        onTriggered: {
            pendiente += Math.min(0.1, frameTime)
            if (pendiente < 1 / 60 - 0.002)
                return
            root.avanza(pendiente)
            pendiente = 0
        }
    }
    // Ya parada, la deriva va a ~20 Hz con un `Timer`: un `FrameAnimation` en marcha redibuja la ventana a
    // la frecuencia de la pantalla aunque no cambie nada.
    Timer {
        interval: 50
        repeat: true
        running: root.corre && !root.viajando
        onTriggered: root.avanza(0.05)
    }
    onMetaMesChanged: if (Theme.reducedMotion) coloca()
    onMetaZoomChanged: if (Theme.reducedMotion) coloca()

    // ---- El cauce ----
    function fiel(color) {
        const c = Qt.color(color), h = c.hslHue < 0 ? 0.6 : c.hslHue
        return Qt.hsla(h, Math.min(Theme.isGrafito ? 0.16 : 0.78, c.hslSaturation * 1.05), Math.max(0.42, Math.min(0.62, c.hslLightness)), 1)
    }
    readonly property var muestras: {
        const n = cauce.length
        if (!n)
            return []
        const maximo = Math.max(1, ...cauce.map(m => m.segundos)), v = cauce.map(m => Math.pow(m.segundos / maximo, 0.8))
        const rev = Tintes.revision
        const col = cauce.map(m => {
            const o = m.obras.find(x => Tintes.de(Catalog.cara(x)) !== "")
            return o && rev >= 0 ? fiel(Tintes.de(Catalog.cara(o))) : m.segundos > 0 ? fiel(Catalog.colorDe(m.obras[0])) : null
        })
        const base = fiel(Theme.neutralTint), out = []
        for (let s = 0; s < 256; ++s) {
            const p = Math.max(0, Math.min(n - 1, s / 255 * n - 0.5)), i = Math.min(n - 2, Math.floor(p)), f = p - i, e = f * f * (3 - 2 * f)
            let r = 0, g = 0, b = 0, w = 0
            for (let k = 0; k < n; ++k) {
                if (!col[k])
                    continue
                const d = k - p, q = Math.exp(-d * d / 0.5) + 0.004 / (1 + d * d)
                r += col[k].r * col[k].r * q
                g += col[k].g * col[k].g * q
                b += col[k].b * col[k].b * q
                w += q
            }
            out.push({ a: v[i] * (1 - e) + v[i + 1] * e, c: w > 0 ? Qt.rgba(Math.sqrt(r / w), Math.sqrt(g / w), Math.sqrt(b / w), 1) : base })
        }
        return out
    }
    onMuestrasChanged: pinta.restart()
    onCauceChanged: {
        for (const m of cauce)
            if (m.obras.length)
                Tintes.pide(Catalog.cara(m.obras[0]))
    }

    function eje(x) {
        return Math.sin(x / 390) * 62 + Math.sin(x / 171) * 22
    }
    function ancho(x) {
        const m = muestras[Math.max(0, Math.min(255, Math.round((x - origen) / largo * 255)))]
        return bajo + alto * (m ? m.a : 0)
    }
    function aPantallaX(x) { return (x - miraX) * zoom + width / 2 }
    function aPantallaY(y) { return (y - miraY) * zoom + height * horizonte }

    Canvas {
        id: lienzo
        width: 256
        height: 2
        canvasSize: Qt.size(256, 2)
        renderStrategy: Canvas.Cooperative
        onAvailableChanged: if (available) pinta.restart()
        onPaint: {
            const ctx = getContext("2d"), m = root.muestras
            for (let i = 0; i < 256; ++i) {
                const a = m.length ? Math.round(m[i].a * 255) : 0
                ctx.fillStyle = "rgb(" + a + "," + a + "," + a + ")"
                ctx.fillRect(i, 0, 1, 1)
                ctx.fillStyle = (m.length ? m[i].c : Theme.neutralTint).toString()
                ctx.fillRect(i, 1, 1, 1)
            }
        }
    }
    Timer {
        id: pinta
        interval: 0
        onTriggered: {
            lienzo.markDirty(Qt.rect(0, 0, 256, 2))
            lienzo.requestPaint()
        }
    }
    ShaderEffectSource {
        id: textura
        width: 256
        height: 2
        visible: false
        sourceItem: lienzo
        hideSource: true
        smooth: true
        textureSize: Qt.size(256, 2)
        wrapMode: ShaderEffectSource.ClampToEdge
    }
    ShaderEffect {
        anchors.fill: parent
        property real viewW: width
        property real viewH: height
        property real camX: root.miraX
        property real camY: root.miraY
        property real camZ: root.zoom
        property real t: root.t
        property real largo: root.largo
        property real origen: root.origen
        property real bajo: root.bajo
        property real alto: root.alto
        property real horizonte: root.horizonte
        property real plano: Theme.ambientFlat ? 1 : 0
        property real sobrio: Theme.isGrafito ? 1 : 0
        property color fondo: Theme.ground
        property var datos: textura
        fragmentShader: "qrc:/qt/qml/app/musicplayer/shaders/travesia.frag.qsb"
    }

    // ---- Carátulas a la deriva ----
    // Lo más escuchado de cada mes, sin repetir la misma canción en meses vecinos.
    readonly property var flotan: {
        const out = [], vistas = []
        cauce.forEach((mes, m) => {
            const nuevas = mes.obras.filter(o => vistas.slice(-7).indexOf(o.title + o.artist) < 0)
            const elegidas = (nuevas.length >= 2 ? nuevas : mes.obras).slice(0, 4)
            elegidas.forEach((o, k) => {
                vistas.push(o.title + o.artist)
                const i = out.length, azar = n => { const v = Math.sin(i * 12.9898 + n * 78.233) * 43758.5453; return v - Math.floor(v) }
                out.push({ pista: o, x: (m + (k + 0.5) / elegidas.length - 0.5) * paso + (azar(1) - 0.5) * 50, lado: i % 2 ? -1 : 1,
                           lejos: 0.62 + azar(2) * 0.55, aire: 74 + azar(3) * 74, tamano: 66 + azar(4) * 58, giro: (azar(5) - 0.5) * 12 })
            })
        })
        return out
    }
    function enPunto(px, py) {
        for (let i = caras.count - 1; i >= 0; --i) {
            const c = caras.itemAt(i)
            if (c && c.opacity > 0.5 && Math.abs(px - c.cx) < c.width / 2 && Math.abs(py - c.cy) < c.width / 2)
                return c
        }
        return null
    }
    // El mes cuyo nombre está ahí (-1: ninguno), con el año entero a la vista.
    function mesEn(px) {
        const m = Math.round(((px - width / 2) / zoom + miraX) / paso)
        return m >= 0 && m < cauce.length && cauce[m].escuchas > 0 ? m : -1
    }

    Repeater {
        id: caras
        model: root.flotan

        Item {
            id: flota
            required property var modelData
            required property int index
            readonly property var pista: modelData.pista
            // Las cercanas pasan más deprisa que el río y las lejanas, más despacio.
            readonly property real base: root.aPantallaX(modelData.x)
            readonly property real cx: base + (base - root.width / 2) * (modelData.lejos - 0.85) * 0.8
            readonly property bool cerca: cx > -140 * root.zoom && cx < root.width + 140 * root.zoom
            // Las que no se ven no siguen al reloj ni a la cámara: solo su `x`, para saber cuándo vuelven.
            readonly property real reloj: cerca ? root.t : 0
            readonly property real cy: !cerca ? 0 : root.aPantallaY(mundoY) + Math.sin(reloj * 0.7 + index) * 7
            readonly property real mundoY: root.eje(modelData.x) + modelData.lado * (root.ancho(modelData.x) + modelData.aire)
            // Bajo el título se apagan: mandan las letras.
            readonly property bool trasTexto: !root.mesesVivos && (cy < root.height * 0.52 && cx < root.width * root.letras || root.abajoOcupado && cy > root.height * 0.52)
            property real presencia: trasTexto ? 0.1 : 1
            Behavior on presencia { NumberAnimation { duration: Theme.animMove } }
            width: !cerca ? 20 : Math.max(18, modelData.tamano * root.zoom * modelData.lejos * 1.2)
            height: width
            x: cx - width / 2
            y: cy - width / 2
            z: modelData.lejos
            visible: cerca
            opacity: presencia * Math.min(1, modelData.lejos + 0.15)
            rotation: modelData.giro + Math.sin(reloj * 0.45 + index * 2) * 3

            CaraHistoria {
                anchors.fill: parent
                pista: flota.pista
                pixels: 226
                load: flota.cerca
            }
        }
    }

    // ---- Los meses, sobre el cauce ----
    Repeater {
        model: root.cauce.length

        Text {
            required property int index
            readonly property real mundo: index * root.paso
            z: 3
            x: root.aPantallaX(mundo) - width / 2
            y: root.aPantallaY(root.eje(mundo)) - height / 2 + (root.mesesVivos ? 92 * root.escala : 0)
            visible: x > -width && x < root.width
            text: root.cauce[index].nombre
            color: Theme.text
            opacity: root.cauce[index].escuchas > 0 ? 0.82 : 0.35
            font.pixelSize: root.mesesVivos ? Theme.fontBody : Theme.fontHeading
            font.weight: Font.Bold
        }
    }
}
