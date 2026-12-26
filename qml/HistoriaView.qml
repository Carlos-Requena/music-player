import QtQuick
import QtQuick.Dialogs
import app.musicplayer

// Sección «Historia»: línea temporal (Río Cromático), recopilaciones mensuales, patrones e hitos.
// Carga cada pestaña bajo demanda y mantiene 0 % CPU en reposo.
FocusScope {
    id: root

    // Alto que tapa la cápsula por abajo: las listas llegan al borde y lo dejan como margen.
    property real bottomInset: 0

    property string initialTab: "hoy"
    property string initialMes: ""
    property string initialEscala: "mes"
    property bool editingText: false

    signal tuAnoRequested(int anio)
    signal notified(string text, string id, bool error)
    signal openRelatedRequested(var item, string que)

    property string tab: initialTab
    property int tabDir: 0
    property string escala: initialEscala
    property string rangoPatrones: "ano"

    property bool loadedHoy: false
    property bool loadedLinea: false
    property bool loadedCanciones: false
    property bool loadedMeses: false
    property bool loadedPatrones: false
    property bool loadedHitos: false

    function parseObj(json) {
        if (!json || json === "" || json === "{}")
            return ({})
        try {
            return JSON.parse(json)
        } catch (error) {
            return ({})
        }
    }

    function formatNumber(n) {
        const value = Math.round(Number(n) || 0)
        return value.toString().replace(/\B(?=(\d{3})+(?!\d))/g, "\u202F")
    }

    readonly property var estado: parseObj(Historia.estadoJson)
    readonly property var lineaData: parseObj(Historia.lineaJson)
    readonly property var mesesData: parseObj(Historia.mesesJson)
    readonly property bool estadoListo: Historia.estadoJson !== "" && Historia.estadoJson !== "{}"
    readonly property int totalEscuchas: estado.escuchas !== undefined ? estado.escuchas : 0
    readonly property bool isEmpty: estadoListo && totalEscuchas === 0 && !estado.error
    readonly property var carpetaCompartida: estado.carpetaCompartida || null
    readonly property bool carpetaConfigurada: carpetaCompartida !== null && carpetaCompartida.carpeta !== undefined && carpetaCompartida.carpeta !== ""
    readonly property bool carpetaOffline: carpetaConfigurada && carpetaCompartida.disponible === false
    property int lastEscuchas: -1

    // Año de referencia para el botón «Tu año» (en demo es 2026; en real, el año actual de la historia).
    readonly property int currentYear: {
        if (lineaData && lineaData.hoy && lineaData.hoy.length >= 4)
            return parseInt(lineaData.hoy.slice(0, 4))
        if (mesesData && mesesData.anio > 0)
            return mesesData.anio
        if (estado && estado.desde && estado.desde.length >= 4)
            return Math.max(parseInt(estado.desde.slice(0, 4)), new Date().getFullYear())
        return new Date().getFullYear()
    }

    readonly property string statusSummary: {
        if (estado.tarea && estado.tarea.texto)
            return estado.tarea.texto
        if (estado.error)
            return Theme.t("Historia no disponible")
        const base = Theme.tf("{0} escuchas", formatNumber(totalEscuchas))
        if (estado.demo)
            return "Demo · " + base
        if (carpetaConfigurada) {
            if (carpetaOffline)
                return base + " · " + Theme.t("Carpeta sin conexión")
            const n = carpetaCompartida.equipos ? carpetaCompartida.equipos.length : 0
            return n > 1 ? base + " · " + Theme.tf("{0} equipos", n) : base + " · " + Theme.t("Carpeta compartida")
        }
        return base
    }

    function ensureTabLoaded(targetTab) {
        if (targetTab === "hoy" && !loadedHoy) {
            loadedHoy = true
            hoyView.carga()
        } else if (targetTab === "linea" && !loadedLinea) {
            loadedLinea = true
            Historia.loadLinea(escala, "", "")
        } else if (targetTab === "canciones" && !loadedCanciones) {
            loadedCanciones = true
            cancionesView.carga()
        } else if (targetTab === "meses" && !loadedMeses) {
            loadedMeses = true
            const y = initialMes !== "" && initialMes.length >= 4 ? parseInt(initialMes.slice(0, 4)) : 0
            Historia.loadMeses(y)
            if (initialMes !== "")
                Historia.loadResumenMes(initialMes)
        } else if (targetTab === "patrones" && !loadedPatrones) {
            loadedPatrones = true
            loadPatronesActual()
        } else if (targetTab === "hitos" && !loadedHitos) {
            loadedHitos = true
            Historia.loadSellos()
            Historia.loadHitos()
        }
    }

    function loadPatronesActual() {
        const arg = rangoPatrones === "ano" ? ("ano:" + currentYear)
                  : rangoPatrones === "90d" ? "90d"
                  : "todo"
        Historia.loadPatrones(arg)
        // La carrera es de un año entero, da igual el rango.
        if (patronesView.anioCarrera !== currentYear) {
            patronesView.anioCarrera = currentYear
            Historia.loadCarrera(currentYear)
        }
    }

    function selectTab(nextTab) {
        if (tab === nextTab)
            return
        const order = ["hoy", "linea", "canciones", "meses", "patrones", "hitos"]
        const prevIdx = order.indexOf(tab)
        const nextIdx = order.indexOf(nextTab)
        tabDir = (prevIdx >= 0 && nextIdx >= 0) ? (nextIdx > prevIdx ? 1 : -1) : 0
        tab = nextTab
        ensureTabLoaded(nextTab)
        triggerTabFade()
    }

    function setEscala(nextEscala) {
        if (escala === nextEscala)
            return
        escala = nextEscala
        loadedLinea = true
        const fecha = rioView.currentAnchorDate || ""
        Historia.loadLinea(escala, fecha, "")
    }

    function setRangoPatrones(nextRango) {
        if (rangoPatrones === nextRango)
            return
        rangoPatrones = nextRango
        loadedPatrones = true
        loadPatronesActual()
    }

    function jumpToDateInLinea(fechaIso) {
        tabDir = tab === "linea" ? 0 : -1
        escala = "mes"
        tab = "linea"
        loadedLinea = true
        rioView.pendingFocusDate = fechaIso
        Historia.loadLinea("mes", fechaIso, "")
        Historia.loadDia(fechaIso)
        triggerTabFade()
    }

    function triggerTabFade() {
        if (Theme.reducedMotion) {
            tabFade.stop()
            contentArea.opacity = 1
            contentSlide.x = 0
            return
        }
        tabFade.restart()
    }

    function openImportDialog() {
        importDialogLoader.active = true
        importDialogLoader.item.open()
    }

    function openExportDialog() {
        exportDialogLoader.active = true
        exportDialogLoader.item.open()
    }

    Component.onCompleted: {
        // Siempre pedimos al menos la pestaña inicial al abrir Historia.
        ensureTabLoaded(tab)
    }

    onVisibleChanged: {
        // Al volver a Historia tras visitar otra sección, comprueba la carpeta compartida en disco.
        if (visible && loadedLinea)
            Historia.syncFolderNow()
        // La portada habla de hoy: al volver, al día.
        if (visible && loadedHoy)
            hoyView.carga()
    }

    // Los textos llegan escritos de Rust: en otro idioma, se piden otra vez.
    Connections {
        target: Theme
        function onLangChanged() {
            root.loadedHoy = root.loadedLinea = root.loadedCanciones = root.loadedMeses = root.loadedPatrones = root.loadedHitos = false
            patronesView.anioCarrera = 0
            Qt.callLater(() => root.ensureTabLoaded(root.tab))
        }
    }

    Connections {
        target: Historia
        function onEstadoJsonChanged() {
            // Al terminar una importación o sincronización con cambios, refresca la vista activa.
            const st = root.parseObj(Historia.estadoJson)
            const n = st.escuchas !== undefined ? st.escuchas : 0
            const cambio = root.lastEscuchas >= 0 && n !== root.lastEscuchas
            root.lastEscuchas = n
            if (n > 0 && !root.editingText && (cambio || (root.tab === "linea" && (!root.lineaData || !root.lineaData.puntos)) || (root.tab === "hoy" && !hoyView.listo))) {
                // Lo demás se rehace al volver a su pestaña.
                root.loadedHoy = root.loadedCanciones = root.loadedMeses = root.loadedPatrones = root.loadedHitos = false
                patronesView.anioCarrera = 0
                if (root.tab === "hoy") {
                    root.loadedHoy = true
                    hoyView.carga()
                } else if (root.tab === "linea") {
                    root.loadedLinea = true
                    Historia.loadLinea(root.escala, rioView.currentAnchorDate || "", "")
                } else if (root.tab === "canciones") {
                    root.loadedCanciones = true
                    cancionesView.carga()
                } else if (root.tab === "meses") {
                    root.loadedMeses = true
                    Historia.loadMeses(root.currentYear)
                } else if (root.tab === "patrones") {
                    root.loadedPatrones = true
                    root.loadPatronesActual()
                } else if (root.tab === "hitos") {
                    root.loadedHitos = true
                    Historia.loadSellos()
                    Historia.loadHitos()
                }
            }
        }
    }

    ParallelAnimation {
        id: tabFade
        NumberAnimation {
            target: contentArea
            property: "opacity"
            from: 0
            to: 1
            duration: Theme.animFast
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.easeOutCurve
        }
        NumberAnimation {
            target: contentSlide
            property: "x"
            from: root.tabDir * Theme.shiftS
            to: 0
            duration: Theme.animFast
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.easeOutCurve
        }
    }

    // ── Franja superior de Historia (HistoriaBar) ───────────────────────────────────────────
    Item {
        id: historiaBar
        x: Theme.margin
        y: 0
        width: parent.width - 2 * Theme.margin
        height: Theme.hit + 8

        // Izquierda: navegación de pestañas (regla de dos: píldora blanca).
        Tabs {
            id: sectionTabs
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            navigate: true
            well: true
            current: root.tab
            tabs: [
                { id: "hoy", label: Theme.t("Hoy") },
                { id: "linea", label: Theme.t("Línea") },
                { id: "canciones", label: Theme.t("Canciones") },
                { id: "meses", label: Theme.t("Meses") },
                { id: "patrones", label: Theme.t("Patrones") },
                { id: "hitos", label: Theme.t("Hitos") }
            ]
            onPicked: id => root.selectTab(id)
        }

        // Derecha: selector de escala/rango, «Tu año», estado discreto y acciones.
        Row {
            id: rightControls
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            // Selector de escala en Línea (regla de dos: vidrio claro).
            Tabs {
                visible: root.tab === "linea" && !root.isEmpty
                anchors.verticalCenter: parent.verticalCenter
                navigate: false
                well: true
                current: root.escala === "semana" ? "mes" : root.escala
                tabs: [
                    { id: "ano", label: Theme.t("Año") },
                    { id: "mes", label: Theme.t("Mes") },
                    { id: "dia", label: Theme.t("Día") }
                ]
                onPicked: id => root.setEscala(id)
            }

            // Selector de rango en Patrones (regla de dos: vidrio claro).
            Tabs {
                visible: root.tab === "patrones" && !root.isEmpty
                anchors.verticalCenter: parent.verticalCenter
                navigate: false
                well: true
                current: root.rangoPatrones
                tabs: [
                    { id: "ano", label: Theme.t("Año") },
                    { id: "90d", label: Theme.t("90 días") },
                    { id: "todo", label: Theme.t("Todo") }
                ]
                onPicked: id => root.setRangoPatrones(id)
            }

            // Botón destacado «Tu año <anio>».
            Item {
                id: tuAnoButton
                visible: !root.isEmpty
                anchors.verticalCenter: parent.verticalCenter
                width: tuAnoRow.implicitWidth + 28
                height: Theme.hit
                activeFocusOnTab: true
                scale: !Theme.reducedMotion && tuAnoTap.pressed ? Theme.pressScale : 1

                Behavior on scale {
                    enabled: !Theme.reducedMotion
                    NumberAnimation {
                        duration: Theme.animPress
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.easeOutCurve
                    }
                }

                Accessible.role: Accessible.Button
                Accessible.name: Theme.tf("Abrir Tu año {0}", root.currentYear)
                Accessible.onPressAction: root.tuAnoRequested(root.currentYear)
                Keys.onReturnPressed: root.tuAnoRequested(root.currentYear)

                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: tuAnoHover.hovered
                           ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.28)
                           : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)
                    border.width: 1
                    border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.65)

                    Behavior on color { ColorAnimation { duration: Theme.animFast } }
                }

                FocusRing {
                    shown: tuAnoButton.activeFocus
                    corner: height / 2
                }

                Row {
                    id: tuAnoRow
                    anchors.centerIn: parent
                    spacing: 6

                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        path: Theme.iconSparkle
                        size: 16
                        color: Theme.accent
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Theme.tf("Tu año {0}", root.currentYear)
                        color: Theme.text
                        font.pixelSize: Theme.fontSmall
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                    }
                }

                HoverHandler {
                    id: tuAnoHover
                    cursorShape: Qt.PointingHandCursor
                }

                TapHandler {
                    id: tuAnoTap
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: root.tuAnoRequested(root.currentYear)
                }
            }

            // Pastilla discreta de estado y total de escuchas.
            Rectangle {
                visible: root.estadoListo && historiaBar.width >= 1200
                anchors.verticalCenter: parent.verticalCenter
                width: statusRow.implicitWidth + 20
                height: 32
                radius: height / 2
                color: Theme.well
                border.width: 1
                border.color: Theme.glassBorder

                Row {
                    id: statusRow
                    anchors.centerIn: parent
                    spacing: 6

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 6
                        height: 6
                        radius: width / 2
                        color: root.estado.error ? Theme.error
                             : root.carpetaOffline ? Theme.textFaint
                             : Historia.incognito ? Theme.accent
                             : root.estado.activa === false ? Theme.textFaint
                             : Theme.accent
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.statusSummary
                        color: Theme.textMuted
                        font.pixelSize: Theme.fontMini
                        font.features: ({ "tnum": 1 })
                    }
                }
            }

            IconButton {
                anchors.verticalCenter: parent.verticalCenter
                icon: Theme.iconRefresh
                label: Theme.t("Sincronizar fuentes de Historia")
                solid: true
                onClicked: Historia.syncNow()
            }

            IconButton {
                anchors.verticalCenter: parent.verticalCenter
                icon: Theme.iconImport
                label: Theme.t("Importar historial desde archivo")
                solid: true
                onClicked: root.openImportDialog()
            }

            IconButton {
                anchors.verticalCenter: parent.verticalCenter
                icon: Theme.iconExport
                label: Theme.t("Exportar historia musical")
                solid: true
                onClicked: root.openExportDialog()
            }

            IconButton {
                anchors.verticalCenter: parent.verticalCenter
                icon: Theme.iconIncognito
                label: Historia.incognito ? Theme.t("Desactivar modo incógnito") : Theme.t("Activar modo incógnito")
                solid: true
                active: Historia.incognito
                onClicked: Historia.setIncognito(!Historia.incognito)
            }
        }
    }

    // ── Área de contenido principal ─────────────────────────────────────────────────────────
    Item {
        id: contentArea
        x: 0
        y: historiaBar.height + 12
        width: parent.width
        height: parent.height - y
        transform: Translate { id: contentSlide; x: 0 }

        // Estado vacío cuando no hay ninguna escucha guardada todavía.
        Item {
            anchors.fill: parent
            visible: root.isEmpty

            // S15d: sin escuchas, la figura del decorado (zona «historia») a la derecha, como en
            // los vacíos; el aviso se aparta a la izquierda.
            Decorado {
                id: emptyHistoryArt
                x: parent.width * 0.56
                width: parent.width * 0.44 - Theme.margin
                height: parent.height * 0.62 * Theme.decorScale
                y: parent.height - root.bottomInset - height - 16
                zona: "historia"
                base: 0.55
                wanted: root.isEmpty && root.visible
            }

            Column {
                anchors.centerIn: parent
                anchors.horizontalCenterOffset: emptyHistoryArt.shown > 0.001 ? -parent.width * 0.12 : 0
                width: Math.min(500, parent.width - 2 * Theme.margin)
                spacing: 18

                EmptyState {
                    width: parent.width
                    icon: Theme.iconWaveform
                    text: Theme.t("Tu historia musical aún está vacía. Escucha canciones en el reproductor, sincroniza tus cuentas conectadas o importa tu historial de Google Takeout, Last.fm o ListenBrainz.")
                    action: Theme.t("Importar archivo")
                    actionIcon: Theme.iconImport
                    onTriggered: root.openImportDialog()
                }

                PillButton {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Theme.t("Sincronizar ahora")
                    icon: Theme.iconRefresh
                    onClicked: Historia.syncNow()
                }
            }
        }

        // La portada.
        HoyView {
            id: hoyView
            bottomInset: root.bottomInset
            anchors.fill: parent
            visible: !root.isEmpty && root.tab === "hoy"
            onDayRequested: fechaIso => root.jumpToDateInLinea(fechaIso)
            onSellosRequested: root.selectTab("hitos")
        }

        // 1. Línea temporal — Estilo 3: Río Cromático
        RioCromatico {
            id: rioView
            bottomInset: root.bottomInset
            anchors.fill: parent
            visible: !root.isEmpty && root.tab === "linea"
            escala: root.escala
            onImportRequested: root.openImportDialog()
            onOpenRelatedRequested: (item, que) => root.openRelatedRequested(item, que)
            onEscalaChangeRequested: nextEscala => root.setEscala(nextEscala)
        }

        // Todas las canciones, para encontrarlas y ponerlas.
        CancionesView {
            id: cancionesView
            bottomInset: root.bottomInset
            anchors.fill: parent
            visible: !root.isEmpty && root.tab === "canciones"
            onEscribiendoChanged: root.editingText = escribiendo
        }

        // 2. Recopilación Mensual
        ResumenMesView {
            id: resumenView
            bottomInset: root.bottomInset
            anchors.fill: parent
            visible: !root.isEmpty && root.tab === "meses"
            initialMes: root.initialMes
            onEditingChanged: editing => root.editingText = editing
            onDayRequested: fechaIso => root.jumpToDateInLinea(fechaIso)
            onNotified: (text, id, error) => root.notified(text, id, error)
        }

        // 3. Patrones
        PatronesHitosView {
            id: patronesView
            bottomInset: root.bottomInset
            anchors.fill: parent
            visible: !root.isEmpty && root.tab === "patrones"
            mode: "patrones"
            onDayRequested: fechaIso => root.jumpToDateInLinea(fechaIso)
        }

        // 4. Hitos y Memoria
        PatronesHitosView {
            id: hitosView
            bottomInset: root.bottomInset
            anchors.fill: parent
            visible: !root.isEmpty && root.tab === "hitos"
            mode: "hitos"
            onDayRequested: fechaIso => root.jumpToDateInLinea(fechaIso)
        }
    }

    // ── Diálogos de archivo (solo existen mientras están abiertos) ──────────────────────────
    Loader {
        id: importDialogLoader
        active: false
        sourceComponent: FileDialog {
            title: Theme.t("Importar historial (Takeout, Last.fm, ListenBrainz o JSON)")
            fileMode: FileDialog.OpenFile
            nameFilters: [
                Theme.t("Historial musical (*.json *.zip *.csv *.jsonl)"),
                Theme.t("Todos los archivos (*)")
            ]
            onAccepted: {
                const path = selectedFile.toString()
                importDialogLoader.active = false
                if (path !== "")
                    Historia.importFile(path)
            }
            onRejected: importDialogLoader.active = false
        }
    }

    Loader {
        id: exportDialogLoader
        active: false
        sourceComponent: FileDialog {
            title: Theme.t("Exportar historia musical (JSON o CSV)")
            fileMode: FileDialog.SaveFile
            nameFilters: [
                "JSON (*.json)",
                "CSV (*.csv)"
            ]
            onAccepted: {
                const path = selectedFile.toString()
                exportDialogLoader.active = false
                if (path !== "") {
                    const fmt = path.toLowerCase().endsWith(".csv") ? "csv" : "json"
                    Historia.exportHistory(path, fmt)
                }
            }
            onRejected: exportDialogLoader.active = false
        }
    }
}
