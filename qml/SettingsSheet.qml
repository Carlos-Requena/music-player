import QtQuick
import app.musicplayer

// Opciones (ADR-51). Al entrar, la portada: un buscador y una tarjeta por sección, que dice cómo está todo. En
// una sección, una línea por opción (`LineaOpcion`). Cuáles hay y qué dice cada una está en `Ajustes`.
Item {
    id: root

    property bool open: false
    property Item backdrop: null
    signal closed()

    // "" es la portada; si no, una de `Ajustes.secciones` o «mias» (lo que se ha cambiado).
    property string seccion: ""
    // La línea desplegada, una cada vez.
    property string abierta: ""
    property string texto: ""
    readonly property bool buscando: texto.trim() !== ""
    readonly property bool enPortada: seccion === ""
    // Las cambiadas al entrar en «Lo tuyo»: la que se devuelve a su sitio no se va de debajo del ratón.
    property var mias: []
    readonly property var lineas: buscando ? Ajustes.busca(texto) : seccion === "mias" ? mias : enPortada ? [] : Ajustes.deSeccion(seccion)

    // El panel de la hoja (la mascota se apoya en su borde inferior izquierdo).
    readonly property Item panel: sheet

    // Quien se mueve con el teclado: el foco está en algo de la hoja, no en ella.
    function conTeclado() {
        const foco = Window.window ? Window.window.activeFocusItem : null
        return open && foco !== null && foco !== root
    }
    // La primera tarjeta o la primera línea.
    function alPrincipio() {
        if (rejilla.visible)
            tarjetas.itemAt(0).forceActiveFocus(Qt.TabFocusReason)
        else if (lineasPuestas.count > 0)
            lineasPuestas.itemAt(0).linea.enfoca()
    }
    // Va a una sección o a una opción, que queda abierta.
    function abre(que) {
        const teclado = conTeclado()
        texto = ""
        const f = Ajustes.porId[que]
        seccion = f ? f.cat : que
        if (seccion === "mias")
            mias = Ajustes.cambiadas
        // Sin sesión, a Cuenta se va a entrar.
        abierta = f ? f.id : que === "cuenta" && !Account.signedIn ? "sesion" : ""
        rollo.contentY = 0
        entrada.restart()
        if (teclado && !f)
            alPrincipio()
        else if (open)
            forceActiveFocus()
    }
    function portada() {
        const venia = seccion, teclado = conTeclado()
        abierta = ""
        texto = ""
        seccion = ""
        rollo.contentY = 0
        entrada.restart()
        const at = tarjetas.lista.findIndex(t => t.id === venia)
        if (teclado && at >= 0)
            tarjetas.itemAt(at).forceActiveFocus(Qt.TabFocusReason)
        else
            forceActiveFocus()
    }
    function handleEscape() {
        if (texto !== "")
            texto = ""
        else if (!enPortada)
            portada()
        else
            closed()
    }
    onOpenChanged: {
        if (open)
            return
        texto = ""
        abierta = ""
        seccion = ""
    }
    onTextoChanged: {
        if (buscador.text !== texto)
            buscador.text = texto
        rollo.contentY = 0
        abierta = ""
    }

    function scrollTo(y) {
        rollo.contentY = Math.max(0, Math.min(y, rollo.contentHeight - rollo.height))
    }
    function scrollToEnd() {
        scrollTo(rollo.contentHeight)
    }
    // Trae a la vista `item`, que ocupa (o va a ocupar) `alto`.
    function muestra(item, alto) {
        const y = item.mapToItem(contenido, 0, 0).y
        const falta = y + alto + 16 - rollo.contentY - rollo.height
        // Al abrirse crece a la vez que se desplaza: el tope de ahora todavía no vale.
        if (y < rollo.contentY)
            desliza.a(Math.max(0, y - 16))
        else if (falta > 0)
            desliza.a(Math.min(y - 8, rollo.contentY + falta))
    }

    property real shown: open ? 1 : 0
    CercoFoco { hoja: root; primero: cerrarHoja; activo: root.open }
    Behavior on shown {
        enabled: !Theme.reducedMotion
        NumberAnimation {
            duration: root.open ? Theme.animNormal : Theme.animExit
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.easeOutCurve
        }
    }
    visible: shown > 0.001

    Keys.onEscapePressed: root.handleEscape()
    // Escribir sin más, busca.
    Keys.onPressed: event => {
        if (event.text.length === 1 && event.text > " " && !(event.modifiers & (Qt.ControlModifier | Qt.MetaModifier | Qt.AltModifier))) {
            root.texto = event.text
            buscador.escribe()
            event.accepted = true
        }
    }
    Keys.onUpPressed: root.salta(false)
    Keys.onDownPressed: root.salta(true)
    function salta(adelante) {
        const ahora = Window.window ? Window.window.activeFocusItem : null
        if (ahora === root) {
            alPrincipio()
            return
        }
        let va = ahora ? ahora.nextItemInFocusChain(adelante) : null
        // De línea en línea: el interruptor es de la suya (se cambia con la barra espaciadora).
        if (va && va.deLinea === true)
            va = va.nextItemInFocusChain(adelante)
        if (va)
            va.forceActiveFocus(Qt.TabFocusReason)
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
        // Alto fijo: no da saltos al cambiar de sección.
        height: Math.min(760, parent.height - 48)
        radius: Theme.radiusL
        // Casi opaco: lo de detrás solo da color, no compite con lo que se lee.
        tint: Qt.tint(Qt.rgba(Theme.ground.r, Theme.ground.g, Theme.ground.b, 0.86), Theme.glass)
        backdrop: root.backdrop
        opacity: root.shown
        transform: Translate { y: Theme.reducedMotion ? 0 : (1 - root.shown) * 10 }

        // Decorado (zona «opciones»), tenue abajo a la derecha de la portada, donde no hay texto. En las secciones
        // caería debajo de los valores.
        Decorado {
            x: parent.width * 0.5
            width: parent.width * 0.5 - 8
            height: parent.height * 0.36
            y: parent.height - height - 8
            zona: "opciones"
            wanted: root.open && root.enPortada && !root.buscando
            base: Theme.decorSettings
            cap: 0.32
        }

        IconButton {
            id: atras
            x: 24
            y: 24
            visible: !root.enPortada
            icon: Theme.iconBack
            label: Theme.t("Volver")
            solid: true
            onClicked: root.handleEscape()
        }

        Text {
            id: titulo
            x: root.enPortada ? 32 : atras.x + atras.width + 14
            y: 24
            height: Theme.hit
            verticalAlignment: Text.AlignVCenter
            text: root.enPortada ? Theme.t("Opciones") : root.seccion === "mias" ? Theme.t("Lo tuyo") : Ajustes.nombreSeccion(root.seccion)
            color: Theme.text
            font.pixelSize: Theme.fontTitle
            font.weight: Font.Bold
        }

        IconButton {
            id: cerrarHoja
            anchors.right: parent.right
            anchors.rightMargin: 24
            y: 24
            icon: Theme.iconClose
            label: Theme.t("Cerrar")
            solid: true
            onClicked: root.closed()
        }

        // En la portada, a lo ancho; en una sección, en la cabecera.
        TextField {
            id: buscador
            x: root.enPortada ? 32 : Math.max(titulo.x + titulo.implicitWidth + 24, sheet.width * 0.42)
            y: root.enPortada ? 84 : 24
            width: root.enPortada ? sheet.width - 64 : cerrarHoja.x - 16 - x
            height: root.enPortada ? 52 : Theme.hit
            radius: height / 2
            sangria: root.enPortada ? 22 : 18
            placeholder: root.enPortada ? Theme.t("¿Qué quieres cambiar?") : Theme.t("Buscar opción…")
            onTextChanged: root.texto = text
            // Con el cursor detrás de lo ya escrito (`forceFocus` lo seleccionaría).
            function escribe() {
                forceFocus()
                alFinal()
            }
            Keys.onDownPressed: root.alPrincipio()

            IconButton {
                visible: root.texto !== ""
                anchors.right: parent.right
                anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                icon: Theme.iconClose
                iconSize: 14
                label: Theme.t("Limpiar búsqueda")
                onClicked: root.texto = ""
            }
        }

        Flickable {
            id: rollo
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: buscador.bottom
            anchors.topMargin: 14
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 16
            contentHeight: contenido.height + 12
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height

            WheelScroll { view: rollo }

            NumberAnimation {
                id: desliza
                target: rollo
                property: "contentY"
                duration: Theme.animNormal
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.easeOutCurve
                function a(y) {
                    if (Theme.reducedMotion) {
                        rollo.contentY = y
                        return
                    }
                    to = y
                    restart()
                }
            }

            Item {
                id: contenido
                width: rollo.width
                height: rejilla.visible ? rejilla.y + rejilla.height : filas.height

                // Al cambiar de página, entra con un paso corto.
                transform: Translate { id: paso }
                ParallelAnimation {
                    id: entrada
                    NumberAnimation { target: contenido; property: "opacity"; from: 0; to: 1; duration: Theme.reducedMotion ? 0 : Theme.animNormal }
                    NumberAnimation { target: paso; property: "y"; from: Theme.reducedMotion ? 0 : 10; to: 0; duration: Theme.animNormal; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOutCurve }
                }

                // ---- Portada ----
                Grid {
                    id: rejilla
                    visible: root.enPortada && !root.buscando
                    x: 32
                    y: 4
                    columns: 4
                    spacing: 12

                    Repeater {
                        id: tarjetas
                        readonly property var lista: Ajustes.secciones.concat([{ id: "mias", label: "Lo tuyo", icon: Theme.iconEdit }])
                        model: lista

                        Item {
                            id: tarjeta
                            required property var modelData
                            required property int index
                            width: (sheet.width - 64 - 3 * rejilla.spacing) / 4
                            height: 148
                            activeFocusOnTab: true

                            Accessible.role: Accessible.Button
                            Accessible.name: Theme.t(modelData.label)
                            Accessible.description: resumen.text
                            Accessible.onPressAction: root.abre(modelData.id)
                            Keys.onReturnPressed: root.abre(modelData.id)
                            Keys.onSpacePressed: root.abre(modelData.id)
                            Keys.onRightPressed: ve(1)
                            Keys.onLeftPressed: ve(-1)
                            Keys.onDownPressed: ve(4)
                            Keys.onUpPressed: index < 4 ? buscador.forceFocus() : ve(-4)
                            function ve(paso) {
                                const otra = tarjetas.itemAt(index + paso)
                                if (otra)
                                    otra.forceActiveFocus(Qt.TabFocusReason)
                            }

                            Rectangle {
                                anchors.fill: parent
                                radius: Theme.radiusM
                                color: sobre.hovered ? Theme.controlActive : Theme.glass
                                border.width: 1
                                border.color: Theme.glassBorder
                                Behavior on color { ColorAnimation { duration: Theme.animFast } }

                                FocusRing {
                                    shown: tarjeta.activeFocus
                                    corner: parent.radius
                                }
                            }

                            Icon {
                                id: dibujo
                                x: 18
                                y: 20
                                path: tarjeta.modelData.icon
                                size: 20
                                color: Theme.text
                            }
                            Text {
                                anchors.left: dibujo.right
                                anchors.leftMargin: 11
                                anchors.right: parent.right
                                anchors.rightMargin: 14
                                anchors.verticalCenter: dibujo.verticalCenter
                                text: Theme.t(tarjeta.modelData.label)
                                color: Theme.text
                                font.pixelSize: Theme.fontHeading
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }
                            Text {
                                id: resumen
                                x: 18
                                y: 52
                                width: parent.width - 34
                                height: parent.height - y - 14
                                text: Ajustes.resumen(tarjeta.modelData.id)
                                color: Theme.textMuted
                                font.pixelSize: Theme.fontSmall
                                lineHeight: 1.15
                                wrapMode: Text.WordWrap
                                elide: Text.ElideRight
                            }

                            HoverHandler {
                                id: sobre
                                cursorShape: Qt.PointingHandCursor
                            }
                            TapHandler {
                                id: toque
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: root.abre(tarjeta.modelData.id)
                            }
                            scale: !Theme.reducedMotion && toque.pressed ? Theme.pressScale : 1
                            Behavior on scale {
                                enabled: !Theme.reducedMotion
                                NumberAnimation { duration: Theme.animPress; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOutCurve }
                            }
                        }
                    }
                }

                // ---- Una sección, lo tuyo o lo encontrado ----
                // Centrado y no a todo lo ancho: se lee mejor, y la mascota cabe a la izquierda sin tapar nada.
                Column {
                    id: filas
                    visible: !rejilla.visible
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(700, parent.width - 64)
                    bottomPadding: 12

                    Repeater {
                        id: lineasPuestas
                        model: root.lineas

                        Column {
                            id: hueco
                            property alias linea: suya
                            required property string modelData
                            required property int index
                            readonly property string grupo: root.buscando || root.seccion === "mias" ? "" : Ajustes.fila(modelData).grupo || ""
                            readonly property bool estrena: grupo !== "" && (index === 0 || Ajustes.fila(root.lineas[index - 1]).grupo !== grupo)
                            width: filas.width

                            SectionLabel {
                                visible: hueco.estrena
                                x: 14
                                width: parent.width - 28
                                topPadding: hueco.index === 0 ? 6 : 22
                                bottomPadding: 8
                                text: Theme.t(hueco.grupo)
                            }
                            LineaOpcion {
                                id: suya
                                clave: hueco.modelData
                                hoja: root
                                conSeccion: root.buscando || root.seccion === "mias"
                            }
                        }
                    }

                    EmptyState {
                        visible: root.lineas.length === 0
                        width: parent.width
                        topPadding: 48
                        icon: root.buscando ? Theme.iconSearch : Theme.iconEdit
                        text: root.buscando ? Theme.tf("Ninguna opción coincide con «{0}».\nPrueba con ambiente, zen, letra, mesa, píldoras o yt-dlp.", root.texto.trim())
                                            : Theme.t("Todavía no has cambiado nada")
                        action: root.buscando ? Theme.t("Limpiar búsqueda") : ""
                        onTriggered: root.texto = ""
                    }
                }
            }
        }
    }
}
