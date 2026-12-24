import QtQuick
import app.musicplayer

// «Tu año», la Travesía (elegida por el propietario entre tres): la cámara recorre el río del año
// (`Travesia`), para en lo que importó y al final se aleja para verlo entero. Avanza sola; también con las
// flechas, la rueda o un clic a los lados. Todo lo que tiene nombre se pulsa y suena. Sube desde abajo y se
// cierra con Esc, la flecha o arrastrándola.
FocusScope {
    id: root

    property bool open: false
    property int anio: 0

    signal closeRequested()
    // «Guardar como playlist»: con las canciones del año dentro.
    signal playlistRequested(var varias, string titulo)

    property real shown: 0
    readonly property bool covering: shown >= 1

    readonly property var datos: {
        try {
            return JSON.parse(Historia.tuAnoJson) || {}
        } catch (error) {
            return {}
        }
    }
    // También mientras baja: se va entera, no se vacía de golpe.
    readonly property bool listo: (open || shown > 0.001) && datos.anio !== undefined && (anio <= 0 || datos.anio === anio)
    readonly property bool vacio: listo && datos.vacio === true
    readonly property var paradas: listo ? datos.paradas || [] : []
    readonly property var cauce: listo ? datos.cauce || [] : []
    readonly property int year: datos.anio || anio

    // ---- Paradas ----
    property int indice: 0
    // La que se ve: cambia cuando la anterior ya se ha ido.
    property int vista: 0
    readonly property var parada: paradas[Math.min(vista, paradas.length - 1)] || ({})
    // En el año entero, el mes al que se ha bajado (-1: arriba).
    property int mesLibre: -1
    readonly property bool arriba: paradas.length > 0 && indice === paradas.length - 1
    property bool sigue: true

    function ve(n) {
        const a = Math.max(0, Math.min(paradas.length - 1, n))
        mesLibre = -1
        if (a === indice)
            return
        indice = a
        cambia.restart()
        ponMusica()
    }
    SequentialAnimation {
        id: cambia
        NumberAnimation { target: texto; property: "opacity"; to: 0; duration: Theme.animExit }
        ScriptAction {
            script: {
                escena.active = false
                root.vista = root.indice
                escena.active = true
                texto.opacity = 1
            }
        }
    }
    onParadasChanged: {
        escena.active = false
        indice = 0
        vista = 0
        mesLibre = -1
        if (!paradas.length)
            return
        rio.coloca()
        // Entra desde un poco antes y más lejos.
        if (!Theme.reducedMotion) {
            rio.camX -= 700
            rio.camZ = 0.75
        }
        texto.opacity = 1
        escena.active = true
        // Aplazado: `bandaSonora` se rehace justo después de este aviso.
        Qt.callLater(empiezaMusica)
    }
    // Lo que falta para la siguiente (0 a 1).
    property real avance: 0
    // A pasos de 50 ms: una animación iría a la frecuencia de la pantalla y redibujaría la ventana entera.
    Timer {
        id: reloj
        interval: 50
        repeat: true
        running: root.corre
        onTriggered: {
            root.avance = Math.min(1, root.avance + interval / 8500)
            if (root.avance >= 1)
                root.ve(root.indice + 1)
        }
    }
    readonly property bool corre: covering && sigue && !arriba && paradas.length > 1 && !Theme.reducedMotion
    onIndiceChanged: avance = 0

    // ---- Con su música ----
    // Cada parada suena con su canción. No se mete en medio: si al abrir ya sonaba algo, espera a que se
    // pida. Son muestras: no cuentan como escuchas (`Historia.setMuestra`).
    readonly property string opcionMusica: AppSettings.opcion("tuAnoMusica", AppSettings.revision)
    property bool musica: false
    readonly property var bandaSonora: {
        const out = []
        for (const p of paradas)
            if (p.cancion && p.cancion.videoId && !out.some(o => o.videoId === p.cancion.videoId))
                out.push(p.cancion)
        return out
    }
    function empiezaMusica() {
        if (!open || opcionMusica === "no" || Player.playing || Player.loading || !bandaSonora.length)
            return
        musica = true
        Historia.setMuestra(true)
        Player.playTracks(JSON.stringify(bandaSonora), 0, false)
    }
    function ponMusica() {
        const c = paradas[indice] ? paradas[indice].cancion : null
        const i = musica && c ? bandaSonora.findIndex(o => o.videoId === c.videoId) : -1
        if (i >= 0 && Player.index !== i)
            Player.playIndex(i)
    }
    // Se ha elegido otra cosa: manda ella.
    function suelta() {
        musica = false
        Historia.setMuestra(false)
    }
    function alternaMusica() {
        if (musica) {
            suelta()
            AppSettings.setOpcion("tuAnoMusica", "no")
            if (Player.playing)
                Player.toggle()
            return
        }
        AppSettings.setOpcion("tuAnoMusica", "")
        if (!bandaSonora.length)
            return
        musica = true
        Historia.setMuestra(true)
        const c = paradas[indice].cancion
        Player.playTracks(JSON.stringify(bandaSonora), Math.max(0, bandaSonora.findIndex(o => c && o.videoId === c.videoId)), false)
    }

    // ---- Subir y bajar ----
    Component.onCompleted: shown = open ? 1 : 0
    onOpenChanged: {
        if (open) {
            sigue = true
            // El teclado es suyo, lo tuviera quien lo tuviera.
            Qt.callLater(() => root.forceActiveFocus())
            if (paradas.length)
                paradasChanged()
        } else
            suelta()
        anima(open ? 1 : 0)
    }
    function anima(hasta) {
        sube.stop()
        if (Theme.reducedMotion) {
            shown = hasta
            return
        }
        sube.to = hasta
        sube.duration = hasta > shown ? Theme.animSheet : 340
        sube.start()
    }
    NumberAnimation {
        id: sube
        target: root
        property: "shown"
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Theme.easeSheetCurve
    }

    visible: shown > 0.001
    clip: true

    Keys.onEscapePressed: mesLibre >= 0 ? mesLibre = -1 : closeRequested()
    Keys.onDownPressed: closeRequested()
    Keys.onRightPressed: ve(indice + 1)
    Keys.onLeftPressed: ve(indice - 1)
    Keys.onSpacePressed: sigue = !sigue

    // Una canción con su carátula, para pulsarla.
    component Cancion: Item {
        id: cancion
        property var pista: null
        property string dice: ""
        visible: pista !== null && pista !== undefined
        width: Math.min(440, fila.width + 34)
        height: 68
        Rectangle {
            anchors.fill: parent
            radius: Theme.radiusM
            color: Qt.rgba(Theme.ground.r, Theme.ground.g, Theme.ground.b, 0.5)
        }
        Tocable {
            pista: cancion.pista || null
            radio: Theme.radiusM
            caratula: cara
            onAbierto: root.suelta()
        }
        Row {
            id: fila
            x: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 13
            CaraHistoria { id: cara; width: 48; height: 48; pista: cancion.pista }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1
                Text {
                    visible: text !== ""
                    text: cancion.dice
                    color: Theme.textMuted
                    font.pixelSize: Theme.fontMini
                }
                Text {
                    width: Math.min(implicitWidth, 330)
                    text: cancion.pista ? cancion.pista.title || "" : ""
                    color: Theme.text
                    font.pixelSize: Theme.fontBody
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                Text {
                    width: Math.min(implicitWidth, 330)
                    text: cancion.pista ? cancion.pista.artist || "" : ""
                    color: Theme.textMuted
                    font.pixelSize: Theme.fontSmall
                    elide: Text.ElideRight
                }
            }
        }
    }
    // Un número que sube hasta su valor.
    component Cuenta: Text {
        id: cuenta
        property real hasta: 0
        property real va: Theme.reducedMotion ? hasta : 0
        text: Math.round(va).toLocaleString(Qt.locale(Theme.lang), "f", 0)
        color: Theme.text
        font.weight: Font.Bold
        font.features: ({ "tnum": 1 })
        NumberAnimation on va { running: !Theme.reducedMotion; from: 0; to: cuenta.hasta; duration: 1500; easing.type: Easing.OutQuart }
    }
    // Lo de debajo del titular entra un poco después.
    component Luego: Column {
        id: luego
        property int espera: 380
        spacing: 16
        opacity: Theme.reducedMotion ? 1 : 0
        transform: Translate { id: baja; y: Theme.reducedMotion ? 0 : 22 }
        SequentialAnimation {
            running: !Theme.reducedMotion
            PauseAnimation { duration: luego.espera }
            ParallelAnimation {
                NumberAnimation { target: luego; property: "opacity"; to: 1; duration: Theme.animSheet }
                NumberAnimation { target: baja; property: "y"; to: 0; duration: Theme.animSheet * 1.4; easing.type: Easing.OutCubic }
            }
        }
    }
    component Frase: Text {
        width: parent ? parent.width : 0
        color: Theme.text
        opacity: 0.86
        font.pixelSize: Theme.fontHeading
        wrapMode: Text.WordWrap
        lineHeight: 1.18
    }

    Item {
        id: hoja
        width: root.width
        height: root.height
        y: (1 - root.shown) * root.height

        Rectangle { anchors.fill: parent; color: Theme.ground }

        // ---- El río ----
        Travesia {
            id: rio
            anchors.fill: parent
            visible: root.paradas.length > 0
            activa: root.shown > 0.02
            cauce: root.cauce
            readonly property var destino: root.paradas[root.indice] || ({ mes: 0, tipo: "" })
            readonly property var planos: ({ portada: 1.15, mes: 1.6, obsesion: 1.35, descubrimiento: 1.2, artista: 1.35, horario: 1.15, racha: 1.0, mapa: 1.3, canciones: 1.1 })
            mesesVivos: root.arriba && root.mesLibre < 0
            metaMes: root.arriba ? (root.mesLibre >= 0 ? root.mesLibre : 5.5) : destino.mes
            metaZoom: root.arriba ? (root.mesLibre >= 0 ? 1.45 : root.width / (largo + 260) / escala) : planos[destino.tipo] || 1.2
            // Con las cinco canciones abajo, el río sube.
            metaY: destino.tipo === "canciones" ? 90 : 0
            letras: destino.tipo === "horario" ? 1.1 : 0.62
            abajoOcupado: destino.tipo === "canciones"
            ratonX: miraX0
            ratonY: miraY0
            property real miraX0: Theme.reducedMotion || !raton.containsMouse ? 0 : raton.mouseX / width - 0.5
            property real miraY0: Theme.reducedMotion || !raton.containsMouse ? 0 : raton.mouseY / height - 0.5
            Behavior on miraX0 { SmoothedAnimation { velocity: -1; duration: 700 } }
            Behavior on miraY0 { SmoothedAnimation { velocity: -1; duration: 700 } }
        }

        // Oscurece un poco donde van las letras.
        Rectangle {
            anchors.fill: parent
            visible: rio.visible && !Theme.ambientFlat
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.rgba(Theme.ground.r, Theme.ground.g, Theme.ground.b, 0.72) }
                GradientStop { position: 0.42; color: Qt.rgba(Theme.ground.r, Theme.ground.g, Theme.ground.b, 0) }
                GradientStop { position: 0.8; color: Qt.rgba(Theme.ground.r, Theme.ground.g, Theme.ground.b, 0) }
                GradientStop { position: 1; color: Qt.rgba(Theme.ground.r, Theme.ground.g, Theme.ground.b, 0.6) }
            }
        }

        // Nada pasa a lo de debajo.
        TapHandler { acceptedButtons: Qt.AllButtons; gesturePolicy: TapHandler.ReleaseWithinBounds }

        // Un solo ratón para toda la pantalla: una carátula suena, un mes se abre y los lados avanzan o
        // vuelven. Arrastrar hacia abajo cierra; la rueda va de parada en parada.
        MouseArea {
            id: raton
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            property bool baja: false
            property real desdeX: 0
            property real desdeY: 0
            property real rueda: 0
            onPressed: mouse => {
                baja = false
                desdeX = mouse.x
                desdeY = mapToItem(root, mouse.x, mouse.y).y
            }
            onPositionChanged: mouse => {
                if (!pressed)
                    return
                const dy = mapToItem(root, mouse.x, mouse.y).y - desdeY
                if (!baja && dy > 12 && dy > Math.abs(mouse.x - desdeX)) {
                    baja = true
                    sube.stop()
                }
                if (baja)
                    root.shown = Math.max(0, Math.min(1, 1 - dy / root.height))
            }
            onReleased: mouse => {
                if (baja) {
                    baja = false
                    if (root.shown < 0.78)
                        root.closeRequested()
                    else
                        root.anima(1)
                    return
                }
                const cara = rio.enPunto(mouse.x, mouse.y)
                if (cara) {
                    root.suelta()
                    root.Window.window.abreDeHistoria(cara.pista, "song", cara)
                    return
                }
                const enElRio = Math.abs(mouse.y - height * rio.horizonte) < 150
                if (rio.mesesVivos && enElRio) {
                    root.mesLibre = rio.mesEn(mouse.x)
                    return
                }
                if (root.mesLibre >= 0)
                    root.mesLibre = -1
                else
                    root.ve(root.indice + (mouse.x < width * 0.3 ? -1 : 1))
            }
            onCanceled: if (baja) { baja = false; root.anima(1) }
            onWheel: wheel => {
                rueda += wheel.angleDelta.y + wheel.angleDelta.x
                if (Math.abs(rueda) >= 120 && !pausaRueda.running) {
                    root.ve(root.indice + (rueda < 0 ? 1 : -1))
                    pausaRueda.restart()
                    rueda = 0
                }
            }
            // La inercia del trackpad no se salta paradas.
            Timer { id: pausaRueda; interval: 520; onTriggered: raton.rueda = 0 }
        }

        // La figura del decorado (zona «historia»), en la portada, a la derecha y fuera del texto.
        Decorado {
            x: parent.width * 0.68
            width: Math.max(0, parent.width - x - Theme.margin)
            y: 100
            height: parent.height * 0.42
            zona: "historia"
            align: Qt.AlignHCenter
            minHeight: 200
            base: 0.7
            edge: 0.1
            wanted: root.visible && root.parada.tipo === "portada"
        }

        // ---- Lo que cuenta cada parada ----
        Item {
            id: texto
            anchors.fill: parent
            visible: root.mesLibre < 0

            Loader {
                id: escena
                x: Theme.margin * 2
                y: Math.max(104, parent.height * 0.14)
                width: parent.width - 4 * Theme.margin
                height: parent.height - y - 40
                active: false
                sourceComponent: ({ portada: portada, mes: mes, obsesion: obsesion, descubrimiento: descubrimiento, artista: artista,
                                    horario: horario, racha: racha, mapa: mapa, canciones: canciones, cierre: cierre })[root.parada.tipo] || null
            }
        }


        Component {
            id: portada
            Column {
                readonly property var p: root.parada
                spacing: 20
                Palabras { width: parent.width * 0.6; text: Theme.tf("Tu {0} fue un río", p.anio) }
                Luego {
                    width: Math.min(560, parent.width)
                    Frase { text: Theme.tf("{0} canciones y {1} artistas.", p.canciones, p.artistas) + " " + p.texto + "." }
                    Cancion { pista: p.cancion; dice: Theme.tf("Empezó el {0} con", p.fechaTexto) }
                }
            }
        }
        Component {
            id: mes
            Column {
                readonly property var p: root.parada
                spacing: 20
                Palabras { width: parent.width * 0.62; text: Theme.tf("{0} se desbordó", p.nombre) }
                Luego {
                    width: Math.min(560, parent.width)
                    Cuenta { hasta: p.minutos; font.pixelSize: Theme.fontDisplay }
                    Frase { text: p.texto }
                    Cancion { pista: p.cancion; dice: Theme.t("Sonó mucho") }
                }
            }
        }
        Component {
            id: obsesion
            Column {
                readonly property var p: root.parada
                spacing: 16
                SectionLabel { text: Theme.t("No podías parar de ponerla") }
                Palabras { width: parent.width * 0.66; text: p.title }
                Luego {
                    width: Math.min(560, parent.width)
                    Frase { text: p.texto + (p.record.escuchas > 1 ? ". " + Theme.tf("El {0}, {1} veces.", p.fechaTexto, p.record.escuchas) : ".") }
                    Cancion { pista: p.cancion }
                }
            }
        }
        Component {
            id: descubrimiento
            Column {
                readonly property var p: root.parada
                spacing: 16
                SectionLabel { text: p.fechaTexto }
                Palabras { width: parent.width * 0.66; text: Theme.tf("Y llegó {0}", p.nombre) }
                Luego {
                    width: Math.min(560, parent.width)
                    Frase { text: Theme.tf("Primera vez que sonaba en tu historia. Desde entonces, {0} escuchas.", p.escuchas) }
                    Cancion { pista: p.cancion }
                }
            }
        }
        Component {
            id: artista
            Column {
                readonly property var p: root.parada
                spacing: 16
                SectionLabel { text: Theme.t("Quien más te acompañó") }
                Palabras { width: parent.width * 0.66; text: p.artist }
                Luego {
                    width: Math.min(620, parent.width)
                    Frase { text: Theme.tf("{0} en {1} días distintos: {2} escuchas.", p.horasTexto, p.dias, p.escuchas) }
                    Cancion { pista: p.cancion; dice: Theme.t("Con canciones como") }
                    Flow {
                        width: parent.width
                        spacing: 8
                        Repeater {
                            model: p.otros
                            Item {
                                required property var modelData
                                width: otro.width + 22
                                height: Theme.hit
                                Rectangle { anchors.fill: parent; radius: height / 2; color: Qt.rgba(Theme.ground.r, Theme.ground.g, Theme.ground.b, 0.5) }
                                Tocable { pista: parent.modelData; que: "artist"; radio: height / 2 }
                                Row {
                                    id: otro
                                    x: 6
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 9
                                    CaraHistoria { width: 32; height: 32; redonda: true; pista: modelData }
                                    Text { anchors.verticalCenter: parent.verticalCenter; text: modelData.artist; color: Theme.text; font.pixelSize: Theme.fontSmall; font.weight: Font.DemiBold }
                                }
                            }
                        }
                    }
                }
            }
        }
        Component {
            id: horario
            Item {
                readonly property var p: root.parada
                Column {
                    width: parent.width * 0.55
                    spacing: 20
                    Palabras { width: parent.width; text: p.hora === 1 ? Theme.t("Tu hora es la 1") : Theme.tf("Tu hora, las {0}", p.hora) }
                    Luego {
                        width: Math.min(520, parent.width)
                        Frase { text: Theme.tf("Es cuando más música pones. Tu momento del día: {0}.", p.etiqueta.toLowerCase()) }
                        Cancion { pista: p.cancion; dice: Theme.t("A esa hora suena") }
                    }
                }
                Luego {
                    x: parent.width - width
                    width: Math.min(360, parent.height * 0.5)
                    espera: 200
                    Reloj24 { width: parent.width; height: width; horas: p.reloj; marcada: p.hora; color: Theme.accent }
                }
            }
        }
        Component {
            id: racha
            Column {
                readonly property var p: root.parada
                spacing: 20
                Palabras { width: parent.width * 0.62; text: Theme.tf("{0} días sin parar", p.dias) }
                Luego {
                    width: Math.min(560, parent.width)
                    Frase { text: p.texto + "." + (p.artista && p.artista.dias > 2 ? " " + Theme.tf("Con {0} encadenaste {1}.", p.artista.artist, p.artista.dias) : "") }
                    Cancion { pista: p.cancion; dice: Theme.t("Esos días sonaba") }
                }
            }
        }
        Component {
            id: mapa
            Column {
                readonly property var p: root.parada
                spacing: 24
                Palabras { width: parent.width * 0.62; text: Theme.t("Dónde y en qué idioma") }
                Luego {
                    width: Math.min(720, parent.width)
                    Row {
                        width: parent.width
                        spacing: 48
                        Repeater {
                            model: [p.idiomas, p.dispositivos]
                            Column {
                                id: barras
                                required property var modelData
                                width: (parent.width - 48) / 2
                                spacing: 14
                                Repeater {
                                    model: barras.modelData.filter(x => x.porcentaje >= 0.01).slice(0, 4)
                                    Column {
                                        id: barra
                                        required property var modelData
                                        width: barras.width
                                        spacing: 6
                                        Item {
                                            width: parent.width
                                            height: nombre.implicitHeight
                                            Text { id: nombre; text: barra.modelData.etiqueta; color: Theme.text; font.pixelSize: Theme.fontBody; font.weight: Font.DemiBold }
                                            Text { anchors.right: parent.right; text: Math.round(barra.modelData.porcentaje * 100) + " %"; color: Theme.text; font.pixelSize: Theme.fontBody; font.features: ({ "tnum": 1 }) }
                                        }
                                        Rectangle {
                                            width: parent.width
                                            height: 6
                                            radius: height / 2
                                            color: Qt.rgba(Theme.ground.r, Theme.ground.g, Theme.ground.b, 0.6)
                                            Rectangle {
                                                height: parent.height
                                                radius: height / 2
                                                color: Theme.text
                                                width: parent.width * barra.modelData.porcentaje
                                                NumberAnimation on width { running: !Theme.reducedMotion; from: 0; duration: 1100; easing.type: Easing.OutQuart }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        Component {
            id: canciones
            Item {
                id: cinco
                readonly property var p: root.parada
                Palabras { width: parent.width * 0.62; text: Theme.t("Lo que más flotó") }
                Row {
                    id: hilera
                    readonly property real lado: Math.min(196, (parent.width - 4 * 20) / 5, parent.height * 0.36)
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: parent.height - height - 34
                    spacing: 20
                    Repeater {
                        model: cinco.p.lista
                        Luego {
                            id: una
                            required property var modelData
                            required property int index
                            espera: 250 + index * 110
                            width: hilera.lado
                            spacing: 9
                            Item {
                                width: hilera.lado
                                height: width
                                CaraHistoria { id: suCara; anchors.fill: parent; pista: una.modelData; pixels: 544 }
                                Tocable { pista: una.modelData; caratula: suCara; fondo: false; radio: Theme.coverRadius(height); onAbierto: root.suelta() }
                            }
                            Text { width: parent.width; text: (una.index + 1) + ". " + una.modelData.title; color: Theme.text; font.pixelSize: Theme.fontBody; font.weight: Font.Bold; elide: Text.ElideRight }
                            Text { width: parent.width; text: Theme.tf("{0} escuchas", una.modelData.escuchas) + " · " + una.modelData.artist; color: Theme.textMuted; font.pixelSize: Theme.fontSmall; elide: Text.ElideRight }
                        }
                    }
                }
            }
        }
        Component {
            id: cierre
            Item {
                readonly property var p: root.parada
                Column {
                    width: parent.width
                    spacing: 18
                    Palabras { width: parent.width * 0.8; text: Theme.t("Y esto fue tu año") }
                    Luego {
                        width: parent.width
                        Row {
                            spacing: 44
                            Repeater {
                                model: [{ n: p.minutos, l: Theme.t("minutos") }, { n: p.escuchas, l: Theme.t("escuchas") }, { n: p.canciones, l: Theme.t("canciones") },
                                        { n: p.artistas, l: Theme.t("artistas") }, { n: p.dias, l: Theme.t("días con música") }]
                                Column {
                                    required property var modelData
                                    Cuenta { hasta: modelData.n; font.pixelSize: Theme.fontDisplay }
                                    Text { text: modelData.l; color: Theme.textMuted; font.pixelSize: Theme.fontSmall }
                                }
                            }
                        }
                        Frase { visible: p.comparacion !== ""; text: p.comparacion + "." }
                    }
                }
                Luego {
                    espera: 900
                    y: parent.height - height - 30
                    width: parent.width
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Theme.t("Pulsa un mes para volver a él")
                        color: Theme.textMuted
                        font.pixelSize: Theme.fontBase
                    }
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 10
                        PillButton {
                            primary: true
                            icon: Theme.iconPlay
                            text: Theme.t("Reproducir tu año")
                            onClicked: { root.suelta(); Historia.requestPeriodTracks("ano", "" + root.year) }
                        }
                        PillButton {
                            visible: Account.signedIn && (root.datos.pistas || []).length > 0
                            icon: Theme.iconSaveList
                            text: Theme.t("Guardar como playlist")
                            onClicked: root.playlistRequested({ kind: "varias", title: Theme.tf("Mi {0}", root.year), pistas: root.datos.pistas }, Theme.tf("Mi {0}", root.year))
                        }
                        PillButton {
                            text: Theme.t("Volver a verlo")
                            icon: Theme.iconReload
                            onClicked: { root.sigue = true; root.ve(0) }
                        }
                    }
                }
            }
        }

        // ---- Un mes, al que se ha bajado desde arriba ----
        Loader {
            anchors.fill: parent
            active: root.mesLibre >= 0
            sourceComponent: Item {
                readonly property var m: root.cauce[root.mesLibre]
                Column {
                    x: Theme.margin * 2
                    y: Math.max(104, parent.height * 0.14)
                    width: parent.width - 4 * Theme.margin
                    spacing: 18
                    Palabras { width: parent.width * 0.62; text: m.titulo }
                    Luego {
                        width: parent.width
                        espera: 200
                        Frase { text: m.horasTexto + " · " + Theme.tf("{0} escuchas", m.escuchas) }
                        Grid {
                            columns: 2
                            spacing: 10
                            Repeater {
                                model: m.obras
                                Cancion { required property var modelData; pista: modelData; dice: Theme.tf("{0} escuchas", modelData.escuchas) }
                            }
                        }
                        PillButton { text: Theme.t("Ver el año entero"); icon: Theme.iconBack; onClicked: root.mesLibre = -1 }
                    }
                }
            }
        }

        EmptyState {
            anchors.centerIn: parent
            width: Math.min(460, parent.width - 2 * Theme.margin)
            visible: root.vacio
            icon: Theme.iconSparkle
            text: Theme.tf("Aún no hay escuchas en {0} para contar tu año.", root.year)
        }

        // ---- Arriba: tramos, cerrar, pausa y música ----
        Row {
            id: tramos
            x: Theme.margin
            y: 14
            width: parent.width - 2 * Theme.margin
            spacing: 6
            Repeater {
                model: root.paradas.length
                Item {
                    id: tramo
                    required property int index
                    width: (tramos.width - tramos.spacing * (root.paradas.length - 1)) / root.paradas.length
                    height: 18
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: 4
                        radius: height / 2
                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.24)
                        Rectangle {
                            height: parent.height
                            radius: height / 2
                            width: parent.width * (tramo.index < root.indice ? 1 : tramo.index > root.indice ? 0 : root.corre ? root.avance : 1)
                            color: Theme.prismOn ? Theme.prismAt(tramo.index / Math.max(1, root.paradas.length - 1)) : Theme.text
                        }
                    }
                    TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.ve(tramo.index) }
                }
            }
        }
        IconButton {
            x: Theme.margin
            y: 40
            icon: Theme.iconDown
            label: Theme.t("Cerrar Tu año")
            solid: true
            onClicked: root.closeRequested()
        }
        Row {
            anchors.right: parent.right
            anchors.rightMargin: Theme.margin
            y: 40
            spacing: 8
            visible: root.paradas.length > 0
            IconButton {
                visible: root.bandaSonora.length > 0
                icon: root.musica ? Theme.iconVolume : Theme.iconMute
                label: root.musica ? Theme.t("Quitar la música de cada parada") : Theme.t("Con la música de cada parada")
                solid: true
                active: root.musica
                onClicked: root.alternaMusica()
            }
            IconButton {
                visible: !root.arriba && !Theme.reducedMotion
                icon: root.sigue ? Theme.iconPause : Theme.iconPlay
                filled: true
                label: root.sigue ? Theme.t("Parar aquí") : Theme.t("Seguir")
                solid: true
                onClicked: root.sigue = !root.sigue
            }
        }
    }
}
