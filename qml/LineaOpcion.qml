import QtQuick
import app.musicplayer

// Una opción en una línea: su nombre y cómo está (o un interruptor). Al pulsarla se abre ahí mismo, con sus
// valores, la explicación y volver a lo de fábrica (ADR-51). Qué opción es, qué vale y qué se dice de ella lo
// sabe `Ajustes`; aquí está qué enseña por dentro la que no es solo elegir un valor (`partes`).
//
// `hoja` es quien la enseña (`SettingsSheet`, `AjustesAqui`): su `abierta` es el id de la que está desplegada,
// una cada vez, y su `muestra(item, alto)` la trae a la vista.
Item {
    id: root

    required property string clave
    required property var hoja
    // Debajo del nombre, su sección (en los resultados de una búsqueda y en «Lo tuyo»).
    property bool conSeccion: false

    readonly property var dato: Ajustes.fila(clave)
    readonly property bool interruptor: Ajustes.esInterruptor(dato)
    readonly property bool cambiada: Ajustes.cambiada(dato)
    readonly property string titulo: Ajustes.titulo(dato)
    readonly property string valor: interruptor ? "" : Ajustes.valor(dato)
    readonly property string ayuda: Ajustes.ayuda(dato)
    readonly property string fabrica: Ajustes.fabrica(dato)
    // Las skins, mascotas y decorados propios van en su carpeta.
    readonly property bool conCarpeta: ["skin", "mascota", "decorado"].indexOf(dato.kind) >= 0
    readonly property bool seAbre: !interruptor || ayuda !== "" || partes[dato.kind] !== undefined
    readonly property bool abierta: seAbre && hoja.abierta === clave

    // Lo que se ve al abrirla, además de la explicación.
    readonly property var partes: ({
        salida: parteSalidas, carpeta: parteCarpeta, actualizaYtdlp: parteYtdlp, ecualizador: parteEcualizador, auriculares: parteAuriculares,
        amplificador: parteAmplificador, ritmo: parteRitmo, skin: parteSkin, mascota: parteImagenes, decorado: parteImagenes, zonas: parteZonas,
        filas: parteFilas, cuenta: parteCuenta, copia: parteCopia, acerca: parteAcerca, discord: parteConexion, lastfm: parteConexion,
        listenbrainz: parteConexion
    })

    function enfoca() {
        cabeza.forceActiveFocus(Qt.TabFocusReason)
    }
    function alterna() {
        if (seAbre)
            hoja.abierta = abierta ? "" : clave
        else
            cambia(!Ajustes.encendida(dato))
    }
    function cambia(on) {
        // Le falta algo por rellenar (conectar una cuenta): está dentro.
        if (!Ajustes.pon(dato, on))
            hoja.abierta = clave
    }

    visible: Ajustes.sale(dato)
    width: parent ? parent.width : 0
    height: cabeza.height + abre * altoDentro
    readonly property real altoDentro: cuerpo.item ? cuerpo.item.implicitHeight + 18 : 0
    clip: abre > 0 && abre < 1

    property real abre: abierta ? 1 : 0
    Behavior on abre {
        enabled: !Theme.reducedMotion
        NumberAnimation { duration: Theme.animNormal; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOutCurve }
    }
    onAbiertaChanged: if (abierta) asoma.start()
    // Cuando ya se sabe dónde está y cuánto va a ocupar.
    Timer {
        id: asoma
        interval: 50
        onTriggered: if (root.abierta) root.hoja.muestra(root, cabeza.height + root.altoDentro)
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.radiusM
        color: Theme.glass
        opacity: root.abre
        visible: opacity > 0.01
    }

    Item {
        id: cabeza
        width: parent.width
        height: root.conSeccion ? 58 : 48
        activeFocusOnTab: true

        Accessible.role: Accessible.Button
        Accessible.name: root.valor !== "" ? root.titulo + ": " + root.valor : root.titulo
        Accessible.onPressAction: root.alterna()
        Keys.onReturnPressed: root.alterna()
        Keys.onSpacePressed: root.interruptor ? root.cambia(!Ajustes.encendida(root.dato)) : root.alterna()
        onActiveFocusChanged: if (activeFocus) root.hoja.muestra(root, height)

        Rectangle {
            anchors.fill: parent
            radius: Theme.radiusM
            color: sobre.hovered && !root.abierta ? Theme.control : "transparent"
            Behavior on color { ColorAnimation { duration: Theme.animFast } }
        }
        FocusRing {
            shown: cabeza.activeFocus
            anchors.margins: 0
            corner: Theme.radiusM - 3
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            x: 14
            width: parent.width - x - (root.interruptor ? llave.width + 12 : Math.min(estado.implicitWidth, parent.width * 0.55) + 58)
            spacing: 1

            Text {
                width: parent.width
                text: root.titulo
                color: Theme.text
                font.pixelSize: Theme.fontBody
                elide: Text.ElideRight
            }
            Text {
                visible: root.conSeccion
                text: Ajustes.nombreSeccion(root.dato.cat)
                color: Theme.textFaint
                font.pixelSize: Theme.fontSmall
            }
        }

        Text {
            id: estado
            visible: !root.interruptor
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: flecha.left
            anchors.rightMargin: 12
            width: Math.min(implicitWidth, parent.width * 0.55)
            horizontalAlignment: Text.AlignRight
            text: root.valor
            color: root.cambiada ? Theme.accent : Theme.textMuted
            font.pixelSize: Theme.fontBase
            elide: Text.ElideRight
        }
        Icon {
            id: flecha
            visible: !root.interruptor
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
            anchors.rightMargin: 14
            path: Theme.iconForward
            size: 14
            color: Theme.textMuted
            rotation: 90 * root.abre
        }

        HoverHandler {
            id: sobre
            cursorShape: Qt.PointingHandCursor
        }
        TapHandler {
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: root.alterna()
        }

        Interruptor {
            id: llave
            readonly property bool deLinea: true
            visible: root.interruptor
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
            anchors.rightMargin: 8
            label: root.titulo
            on: root.interruptor && Ajustes.encendida(root.dato)
            marcado: root.cambiada
            onCambia: on => root.cambia(on)
        }
    }

    // Lo de dentro solo existe con la línea abierta.
    Loader {
        id: cuerpo
        active: root.abre > 0
        x: 14
        y: cabeza.height + 4
        width: parent.width - 28
        sourceComponent: dentro
    }

    Component {
        id: dentro

        Column {
            spacing: 12

            // Los valores, uno al lado de otro; si no caben, en más filas.
            Rectangle {
                visible: root.dato.options !== undefined && !root.interruptor
                width: valores.childrenRect.width + 8
                height: valores.height + 8
                radius: Theme.radiusM
                color: Theme.well

                Flow {
                    id: valores
                    x: 4
                    y: 4
                    width: cuerpo.width - 8
                    spacing: 4

                    Repeater {
                        model: root.interruptor || !root.dato.options ? [] : root.dato.options
                        TabButton {
                            required property var modelData
                            navigate: false
                            text: Ajustes.rotulo(root.dato, modelData)
                            chosen: Ajustes.opcion(root.dato) === modelData.id
                            onClicked: AppSettings.setOpcion(root.dato.key, modelData.id)
                        }
                    }
                }
            }

            Loader {
                visible: item !== null
                width: parent.width
                sourceComponent: root.partes[root.dato.kind] || null
            }

            Text {
                visible: root.ayuda !== ""
                width: Math.min(parent.width, 620)
                text: root.ayuda
                color: Theme.textMuted
                font.pixelSize: Theme.fontSmall
                lineHeight: 1.15
                wrapMode: Text.WordWrap
            }

            Row {
                visible: root.fabrica !== "" || root.conCarpeta
                spacing: 8

                PillButton {
                    visible: root.fabrica !== ""
                    text: Theme.tf("Volver a «{0}»", root.fabrica)
                    onClicked: Ajustes.vuelve(root.dato)
                }
                // Skins, mascotas y decorados propios.
                PillButton {
                    visible: root.conCarpeta
                    icon: Theme.iconFolder
                    text: Theme.t("Abrir su carpeta")
                    onClicked: root.abreCarpeta()
                }
                PillButton {
                    visible: root.conCarpeta
                    icon: Theme.iconReload
                    text: Theme.t("Recargar")
                    onClicked: AppSettings.recargarSkins()
                }
            }
        }
    }

    function abreCarpeta() {
        const donde = dato.kind === "skin" ? AppSettings.carpetaSkins() : dato.kind === "mascota" ? AppSettings.carpetaMascotas() : AppSettings.carpetaDecorados()
        Qt.openUrlExternally("file://" + encodeURI(donde))
    }

    Component { id: parteSkin; AjustesSkin {} }
    Component { id: parteImagenes; AjustesImagenes { que: root.dato.kind; onCarpeta: root.abreCarpeta() } }
    Component { id: parteZonas; AjustesZonas {} }
    Component { id: parteEcualizador; AjustesEcualizador {} }
    Component { id: parteAuriculares; AjustesAuriculares {} }
    Component { id: parteRitmo; Ritmo {} }
    Component { id: parteFilas; FilasInicio {} }
    Component { id: parteCuenta; AjustesCuenta {} }
    Component { id: parteCopia; AjustesCopia {} }
    Component { id: parteAcerca; AjustesAcerca {} }
    Component { id: parteConexion; AjustesConexion { que: root.dato.kind } }

    Component {
        id: parteAmplificador
        Slider {
            height: Theme.hit
            label: root.titulo
            prism: Theme.prismOn
            stepSize: 0.5 / 12
            value: Ecualizador.boost / 12
            onMoved: v => Ecualizador.setBoost(v * 12)
        }
    }
    Component {
        id: parteSalidas
        Column {
            Repeater {
                model: Catalog.salidas
                ChoiceRow {
                    required property var modelData
                    text: Catalog.nombreSalida(modelData)
                    chosen: modelData.elegida
                    onPicked: Catalog.eligeSalida(modelData.id)
                }
            }
        }
    }
    Component {
        id: parteCarpeta
        CarpetaCompartida { clave: root.dato.key }
    }
    Component {
        id: parteYtdlp
        Row {
            spacing: 12
            Component.onCompleted: if (AppSettings.ytdlpVersion === "") AppSettings.mirarYtdlp()
            PillButton {
                id: actualiza
                enabled: !AppSettings.ytdlpOcupado
                icon: Theme.iconRefresh
                text: AppSettings.ytdlpOcupado ? Theme.t("Actualizando…") : Theme.t("Actualizar")
                onClicked: AppSettings.actualizarYtdlp()
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - actualiza.width - 12
                text: AppSettings.ytdlpEstado !== "" ? AppSettings.ytdlpEstado
                    : AppSettings.ytdlpVersion === "" ? ""
                    : AppSettings.ytdlpPropio ? Theme.tf("Versión {0}, puesta al día por la app", AppSettings.ytdlpVersion)
                    : Theme.tf("Versión {0}, la instalada en el equipo", AppSettings.ytdlpVersion)
                color: Theme.textMuted
                font.pixelSize: Theme.fontSmall
                wrapMode: Text.WordWrap
            }
        }
    }
}
