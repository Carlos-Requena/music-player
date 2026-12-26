import QtQuick
import app.musicplayer

// Navegación principal: pestañas en píldora sobre vidrio (regla de dos: la sección en la que
// estás, en blanco). Si el incógnito de Historia está activo, añade un indicador discreto pulsable.
Glass {
    id: root

    property string current: "inicio"
    signal selected(string section)
    // Pulsada la sección en la que ya estás: se pone al día.
    signal otraVez()

    function boton(id) { return tabs.boton(id) }

    implicitWidth: navRow.implicitWidth + 8
    implicitHeight: Theme.hit + 8
    radius: height / 2

    // Lo que baja, como un hilo bajo la pestaña Descargas.
    Rectangle {
        readonly property Item pestana: Descargas.activa !== "" ? root.boton("descargas") : null
        visible: pestana !== null
        x: pestana ? pestana.mapToItem(root, 14, 0).x : 0
        y: parent.height - 7
        width: pestana ? (pestana.width - 28) * Descargas.progreso : 0
        height: 2
        radius: height / 2
        color: Theme.accent
        z: 2
    }

    // Discos nuevos de tus artistas, sin ver aún.
    Rectangle {
        readonly property Item pestana: Library.novedadesSinVer && root.current !== "albumes" && tabs.width > 0 ? root.boton("albumes") : null
        visible: pestana !== null
        x: pestana ? pestana.mapToItem(root, pestana.width - 12, 0).x : 0
        y: 12
        width: 7
        height: 7
        radius: height / 2
        color: Theme.accent
        z: 2
    }

    Row {
        id: navRow
        anchors.centerIn: parent
        spacing: 4

        Tabs {
            id: tabs
            navigate: true
            tabs: Catalog.sections.map(section => ({ id: section.id, label: Theme.t(section.label) }))
            current: root.current
            onPicked: id => {
                const aqui = id === root.current
                root.selected(id)
                if (aqui)
                    root.otraVez()
            }
        }

        // Indicador discreto de modo incógnito (pulsable para desactivarlo).
        Item {
            id: incognitoBadge
            visible: Historia.incognito
            width: visible ? Theme.hit : 0
            height: Theme.hit
            activeFocusOnTab: visible
            scale: !Theme.reducedMotion && incognitoTap.pressed ? Theme.pressScale : 1

            Behavior on scale {
                enabled: !Theme.reducedMotion
                NumberAnimation {
                    duration: Theme.animPress
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.easeOutCurve
                }
            }

            Accessible.role: Accessible.Button
            Accessible.name: Theme.t("Modo incógnito activo, pulsar para desactivar")
            Accessible.onPressAction: Historia.setIncognito(false)
            Keys.onReturnPressed: Historia.setIncognito(false)
            Keys.onSpacePressed: Historia.setIncognito(false)

            Rectangle {
                anchors.fill: parent
                anchors.margins: 4
                radius: height / 2
                color: incognitoHover.hovered ? Theme.controlActive : Theme.control
                border.width: 1
                border.color: Theme.accent

                Behavior on color { ColorAnimation { duration: Theme.animFast } }
            }

            FocusRing {
                shown: incognitoBadge.activeFocus
                corner: height / 2
            }

            Icon {
                anchors.centerIn: parent
                path: Theme.iconIncognito
                size: 18
                color: Theme.accent
            }

            HoverHandler {
                id: incognitoHover
                cursorShape: Qt.PointingHandCursor
            }

            TapHandler {
                id: incognitoTap
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: Historia.setIncognito(false)
            }
        }
    }
}
