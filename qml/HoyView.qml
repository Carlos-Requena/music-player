import QtQuick
import app.musicplayer

// Historia › Hoy, la portada: el día en un anillo de 24 horas, la semana, el recuerdo de este mismo día, las
// mezclas que salen solas de la historia y lo último que ha sonado. Todo a un clic.
Item {
    id: root

    property real bottomInset: 0

    signal dayRequested(string fechaIso)
    signal sellosRequested()

    function lee(json) {
        try {
            return JSON.parse(json)
        } catch (error) {
            return ({})
        }
    }
    readonly property var datos: lee(Historia.hoyJson)
    readonly property bool listo: datos.fecha !== undefined
    readonly property var totales: datos.totales || ({})
    readonly property var recuerdos: datos.recuerdos || []
    readonly property var mezclas: lee(Historia.mezclasJson).lista || []
    property int recuerdo: 0
    onDatosChanged: recuerdo = 0

    function carga() {
        Historia.loadHoy()
        Historia.loadMezclas()
    }
    function horas(segundos) {
        const s = Math.round(segundos || 0), h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60)
        return h > 0 ? h + " h" + (m > 0 ? " " + m + " min" : "") : m + " min"
    }
    // Una mezcla suena entera, o se abre para verla (como una categoría de Explorar).
    function pon(mezcla) {
        const pistas = mezcla.pistas.filter(p => p.videoId)
        if (pistas.length)
            Player.playTracks(JSON.stringify(pistas), 0, false)
        else
            root.Window.window.avisa(Theme.t("Estas canciones no traen su enlace: ábrela y pulsa la que quieras"), "historia", true)
    }
    function abre(mezcla) {
        Library.openLista(JSON.stringify(Catalog.detalleDeMezcla(mezcla)))
    }

    Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: todo.implicitHeight + 24
        bottomMargin: root.bottomInset
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        visible: root.listo
        WheelScroll { view: flick }

        Column {
            id: todo
            x: Theme.margin
            width: flick.width - 2 * Theme.margin
            spacing: 20

            Row {
                id: arriba
                width: parent.width
                height: 300
                spacing: 16

                // ---- El día ----
                Glass {
                    width: Math.round((parent.width - 16) * 0.6)
                    height: parent.height
                    radius: Theme.radiusL
                    tint: Theme.glassStrong

                    Item {
                        id: anillo
                        x: 22
                        anchors.verticalCenter: parent.verticalCenter
                        width: 244
                        height: 244
                        Reloj24 { anchors.fill: parent; horas: root.datos.horas || []; hueco: 0.62 }
                        Column {
                            anchors.centerIn: parent
                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: root.horas(root.totales.segundos); color: Theme.text; font.pixelSize: text.length > 6 ? Theme.fontHeading : Theme.fontTitle; font.weight: Font.Bold; font.features: ({ "tnum": 1 }) }
                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: Theme.t("hoy"); color: Theme.textMuted; font.pixelSize: Theme.fontSmall }
                        }
                    }
                    Column {
                        x: 296
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - x - 24
                        spacing: 14
                        Column {
                            width: parent.width
                            spacing: 4
                            Text { width: parent.width; text: root.datos.titulo || ""; color: Theme.text; font.pixelSize: Theme.fontHeading; font.weight: Font.Bold; elide: Text.ElideRight }
                            Text {
                                width: parent.width
                                readonly property real r: root.datos.normal > 0 ? (root.totales.segundos || 0) / root.datos.normal : 0
                                text: !root.totales.escuchas ? Theme.t("Aún no ha sonado nada. El día es tuyo.")
                                    : r >= 1.15 ? Theme.tf("Más de lo normal: un día tuyo son {0}.", root.horas(root.datos.normal))
                                    : r > 0 && r < 0.85 ? Theme.tf("Un día tuyo son {0}: vas por el {1} %.", root.horas(root.datos.normal), Math.round(r * 100))
                                    : root.datos.normal > 0 ? Theme.t("Un día de los tuyos.") : Theme.tf("{0} escuchas", root.totales.escuchas)
                                color: Theme.textMuted
                                font.pixelSize: Theme.fontBase
                                wrapMode: Text.WordWrap
                            }
                        }
                        Row {
                            spacing: 8
                            readonly property var racha: root.datos.racha || ({ actual: 0, maxima: 0 })
                            visible: racha.actual > 1
                            Icon { anchors.verticalCenter: parent.verticalCenter; path: Theme.iconFlame; size: 20; color: Theme.accent }
                            Text {
                                text: Theme.tf("{0} días seguidos", parent.racha.actual) + (parent.racha.actual >= parent.racha.maxima ? " · " + Theme.t("tu mejor racha") : " · " + Theme.tf("tu récord, {0}", parent.racha.maxima))
                                color: Theme.text
                                font.pixelSize: Theme.fontBase
                                font.weight: Font.DemiBold
                                font.features: ({ "tnum": 1 })
                            }
                        }
                        // La semana: una barra por día, que lleva a él.
                        Row {
                            id: semana
                            readonly property var dias: root.datos.semana || []
                            readonly property real maximo: Math.max(1, ...dias.map(d => d.segundos))
                            width: parent.width
                            height: 118
                            spacing: 8
                            Repeater {
                                model: semana.dias
                                Item {
                                    id: undia
                                    required property var modelData
                                    required property int index
                                    readonly property bool deHoy: index === semana.dias.length - 1
                                    width: (semana.width - 6 * semana.spacing) / 7
                                    height: semana.height
                                    Accessible.role: Accessible.Button
                                    Accessible.name: modelData.dia + ", " + root.horas(modelData.segundos)
                                    Accessible.onPressAction: root.dayRequested(modelData.fecha)
                                    Rectangle {
                                        width: parent.width
                                        y: 94 - height
                                        height: Math.max(4, 90 * undia.modelData.segundos / semana.maximo)
                                        radius: Theme.radiusS
                                        color: undia.modelData.segundos === 0 ? Theme.control : undia.deHoy ? Theme.accent : sobreDia.hovered ? Theme.textMuted : Theme.controlActive
                                        Behavior on color { ColorAnimation { duration: Theme.animFast } }
                                    }
                                    Text { anchors.horizontalCenter: parent.horizontalCenter; y: 99; text: undia.modelData.dia; color: undia.deHoy ? Theme.text : Theme.textFaint; font.pixelSize: Theme.fontLabel; font.weight: undia.deHoy ? Font.Bold : Font.Normal }
                                    HoverHandler { id: sobreDia; cursorShape: Qt.PointingHandCursor }
                                    TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.dayRequested(undia.modelData.fecha) }
                                }
                            }
                        }
                    }
                }

                // ---- El recuerdo ----
                Glass {
                    id: memoria
                    readonly property var r: root.recuerdos[root.recuerdo] || null
                    // Sin un año atrás todavía, la canción de hoy.
                    readonly property var pista: r ? r.cancion : root.datos.cancionDelDia || (root.datos.recientes || [])[0] || null
                    width: parent.width - 16 - Math.round((parent.width - 16) * 0.6)
                    height: parent.height
                    radius: Theme.radiusL
                    tint: Theme.glass

                    SectionLabel { x: 22; y: 20; text: memoria.r ? Theme.t("Tal día como hoy") : Theme.t("Canción de hoy") }
                    Tabs {
                        visible: root.recuerdos.length > 1
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        y: 8
                        navigate: false
                        well: true
                        current: "" + root.recuerdo
                        tabs: root.recuerdos.slice(0, 3).map((x, i) => ({ id: "" + i, label: x.haceAnos === 1 ? Theme.t("1 año") : Theme.tf("{0} años", x.haceAnos) }))
                        onPicked: id => root.recuerdo = parseInt(id)
                    }
                    Item {
                        x: 14
                        y: 60
                        width: parent.width - 28
                        height: 152
                        visible: memoria.pista !== null
                        Tocable { pista: memoria.pista; caratula: caraRecuerdo; radio: Theme.radiusM }
                        CaraHistoria { id: caraRecuerdo; x: 10; anchors.verticalCenter: parent.verticalCenter; width: 128; height: 128; pista: memoria.pista; pixels: 544 }
                        Column {
                            x: 154
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - x - 10
                            spacing: 4
                            Text { visible: memoria.r !== null; text: memoria.r ? memoria.r.etiqueta : ""; color: Theme.accent; font.pixelSize: Theme.fontSmall; font.weight: Font.DemiBold }
                            Text { width: parent.width; text: memoria.pista ? memoria.pista.title : ""; color: Theme.text; font.pixelSize: Theme.fontHeading; font.weight: Font.Bold; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight }
                            Text { width: parent.width; text: memoria.pista ? memoria.pista.artist : ""; color: Theme.textMuted; font.pixelSize: Theme.fontBase; elide: Text.ElideRight }
                            Text { width: parent.width; visible: memoria.r !== null; text: memoria.r ? root.horas(memoria.r.segundos) + " · " + Theme.tf("{0} escuchas", memoria.r.escuchas) : ""; color: Theme.textFaint; font.pixelSize: Theme.fontSmall; elide: Text.ElideRight }
                        }
                    }
                    Row {
                        x: 22
                        y: parent.height - height - 20
                        spacing: 8
                        visible: memoria.r !== null
                        PillButton { primary: true; icon: Theme.iconPlay; text: Theme.t("Escuchar ese día"); onClicked: Historia.requestPeriodTracks("recuerdo", memoria.r.fecha) }
                        PillButton { text: Theme.t("Verlo"); onClicked: root.dayRequested(memoria.r.fecha) }
                    }
                }
            }

            // ---- Mezclas ----
            Column {
                width: parent.width
                spacing: 12
                visible: root.mezclas.length > 0
                SectionLabel { text: Theme.t("Mezclas de tu historia") }
                ListView {
                    id: hilera
                    width: parent.width
                    height: 250
                    orientation: ListView.Horizontal
                    spacing: 16
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: root.mezclas
                    // La última, por hacer: con los artistas que se elijan.
                    footer: Item {
                        id: deArtistas
                        width: 200
                        height: 250
                        activeFocusOnTab: true
                        Accessible.role: Accessible.Button
                        Accessible.name: Theme.t("Mezcla de artistas")
                        Accessible.onPressAction: abre()
                        Keys.onReturnPressed: abre()
                        Keys.onSpacePressed: abre()
                        onActiveFocusChanged: if (activeFocus) hilera.positionViewAtEnd()
                        function abre() {
                            root.Window.window.mezclaArtistas("")
                        }
                        Rectangle {
                            x: 20
                            y: 48
                            width: 132
                            height: 132
                            radius: Theme.coverRadius(132)
                            color: sobreArtistas.hovered ? Theme.controlActive : Theme.control
                            border.width: 1
                            border.color: Theme.glassBorder
                            scale: !Theme.reducedMotion && toqueArtistas.pressed ? Theme.pressScale : 1
                            Behavior on scale { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.animPress } }
                            Behavior on color { ColorAnimation { duration: Theme.animFast } }
                            Icon { anchors.centerIn: parent; path: Theme.iconShuffle; size: 32; color: Theme.textMuted }
                            FocusRing { shown: deArtistas.activeFocus; corner: parent.radius }
                        }
                        Text { x: 16; y: 192; width: 184; text: Theme.t("Mezcla de artistas"); color: Theme.text; font.pixelSize: Theme.fontBody; font.weight: Font.Bold; elide: Text.ElideRight }
                        Text { x: 16; y: 213; width: 184; text: Theme.t("De dos a cinco que elijas"); color: Theme.textMuted; font.pixelSize: Theme.fontLabel; elide: Text.ElideRight }
                        HoverHandler { id: sobreArtistas; cursorShape: Qt.PointingHandCursor }
                        TapHandler { id: toqueArtistas; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: deArtistas.abre() }
                    }
                    delegate: Item {
                        id: mezcla
                        required property var modelData
                        width: 184
                        height: 250
                        Accessible.role: Accessible.Button
                        Accessible.name: modelData.titulo
                        Accessible.onPressAction: root.abre(modelData)
                        activeFocusOnTab: true
                        Keys.onReturnPressed: root.abre(modelData)

                        Item {
                            id: mosaico
                            readonly property var cuatro: {
                                const vistas = {}, out = []
                                for (const p of mezcla.modelData.pistas) {
                                    const c = Catalog.cara(p) || p.artist + p.title
                                    if (!vistas[c]) { vistas[c] = true; out.push(p) }
                                    if (out.length === 4) break
                                }
                                return out
                            }
                            width: 184
                            height: 184
                            scale: !Theme.reducedMotion && toqueMezcla.pressed ? Theme.pressScale : 1
                            Behavior on scale { enabled: !Theme.reducedMotion; NumberAnimation { duration: Theme.animPress } }
                            // Cuatro carátulas en abanico: al pasar el ratón se abre.
                            Repeater {
                                model: mosaico.cuatro.length
                                CaraHistoria {
                                    required property int index
                                    readonly property int k: mosaico.cuatro.length - 1 - index
                                    readonly property real abre: !Theme.reducedMotion && sobreMezcla.hovered ? 1 : 0
                                    pista: mosaico.cuatro[k]
                                    pixels: 226
                                    width: 132 - k * 9
                                    height: width
                                    x: 4 + k * 20 + salto * k * 5
                                    y: 184 - height - 4 - k * 14
                                    rotation: k * 3.5 + salto * k * 3
                                    property real salto: abre
                                    Behavior on salto { enabled: !Theme.reducedMotion; SpringAnimation { spring: Theme.springStiff; damping: Theme.springDamp; epsilon: 0.004 } }
                                }
                            }
                            FocusRing { shown: mezcla.activeFocus; corner: Theme.radiusM }
                        }
                        Text { y: 192; width: parent.width; text: mezcla.modelData.titulo; color: Theme.text; font.pixelSize: Theme.fontBody; font.weight: Font.Bold; elide: Text.ElideRight }
                        Text { y: 213; width: parent.width; text: mezcla.modelData.detalle; color: Theme.textMuted; font.pixelSize: Theme.fontLabel; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight; lineHeight: 0.95 }
                        HoverHandler { id: sobreMezcla; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            acceptedButtons: Qt.RightButton
                            gesturePolicy: TapHandler.ReleaseWithinBounds
                            onTapped: punto => mezcla.Window.window.openMenu({ kind: "mezcla", mezcla: mezcla.modelData.id, title: mezcla.modelData.titulo, subtitle: mezcla.modelData.detalle,
                                                                                 thumb: Catalog.cara(mezcla.modelData.pistas[0]), pistas: mezcla.modelData.pistas }, punto.scenePosition)
                        }
                        TapHandler { id: toqueMezcla; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.abre(mezcla.modelData) }
                        Row {
                            x: 8
                            y: 132
                            spacing: 6
                            opacity: sobreMezcla.hovered || mezcla.activeFocus ? 1 : 0
                            visible: opacity > 0.01
                            Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
                            Rectangle {
                                width: Theme.hit
                                height: Theme.hit
                                radius: height / 2
                                color: Theme.text
                                Icon { anchors.centerIn: parent; path: Theme.iconPlay; filled: true; size: 18; color: Theme.ground }
                                Accessible.role: Accessible.Button
                                Accessible.name: Theme.tf("Reproducir «{0}»", mezcla.modelData.titulo)
                                TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.pon(mezcla.modelData) }
                            }
                            Rectangle {
                                visible: Account.signedIn
                                width: Theme.hit
                                height: Theme.hit
                                radius: height / 2
                                color: Qt.rgba(0, 0, 0, 0.62)
                                Icon { anchors.centerIn: parent; path: Theme.iconSaveList; size: 18; color: "white" } // fijo: sobre el velo oscuro
                                Accessible.role: Accessible.Button
                                Accessible.name: Theme.t("Guardar como playlist")
                                TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.Window.window.guardaMezcla(mezcla.modelData) }
                            }
                        }
                    }
                }
            }

            // ---- Lo último y el sello más cercano ----
            Row {
                width: parent.width
                spacing: 16
                Column {
                    id: ultimo
                    width: parent.width - 16 - sello.width
                    spacing: 10
                    SectionLabel { text: Theme.t("Lo último que ha sonado") }
                    Grid {
                        columns: 2
                        width: parent.width
                        columnSpacing: 14
                        rowSpacing: 4
                        Repeater {
                            model: root.datos.recientes || []
                            Item {
                                id: reciente
                                required property var modelData
                                width: (ultimo.width - 14) / 2
                                height: 58
                                Tocable { id: tocaReciente; pista: reciente.modelData; caratula: caraReciente; radio: Theme.radiusM }
                                CaraHistoria { id: caraReciente; x: 10; anchors.verticalCenter: parent.verticalCenter; width: 42; height: 42; pista: reciente.modelData }
                                Column {
                                    x: 64
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - x - 12
                                    spacing: 1
                                    Text { width: parent.width; text: reciente.modelData.title; color: tocaReciente.suena ? Theme.accent : Theme.text; font.pixelSize: Theme.fontBase; font.weight: Font.DemiBold; elide: Text.ElideRight }
                                    Text { width: parent.width; text: reciente.modelData.artist; color: Theme.textMuted; font.pixelSize: Theme.fontSmall; elide: Text.ElideRight }
                                }
                            }
                        }
                    }
                }
                Glass {
                    id: sello
                    readonly property var s: root.datos.sello || null
                    visible: s !== null
                    width: visible ? 268 : 0
                    height: 262
                    radius: Theme.radiusL
                    tint: sobreSello.hovered ? Theme.control : Theme.glass
                    SectionLabel { anchors.horizontalCenter: parent.horizontalCenter; y: 18; text: Theme.t("Tu próximo sello") }
                    Sello { anchors.horizontalCenter: parent.horizontalCenter; y: 48; width: 132; height: 132; sello: sello.s }
                    Text { width: parent.width; y: 194; horizontalAlignment: Text.AlignHCenter; text: sello.s ? sello.s.falta : ""; color: Theme.text; font.pixelSize: Theme.fontBody; font.weight: Font.DemiBold; font.features: ({ "tnum": 1 }) }
                    Text { width: parent.width; y: 218; horizontalAlignment: Text.AlignHCenter; text: Theme.t("Ver la colección"); color: Theme.textMuted; font.pixelSize: Theme.fontSmall }
                    HoverHandler { id: sobreSello; cursorShape: Qt.PointingHandCursor }
                    TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.sellosRequested() }
                }
            }
        }
    }
}
