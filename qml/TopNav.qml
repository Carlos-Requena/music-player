import QtQuick
import app.musicplayer

// Navegación principal: pestañas en píldora sobre vidrio (regla de dos: la sección en la que
// estás, en blanco). Si el incógnito de Historia está activo, añade un indicador discreto pulsable.
Glass {
    id: root

    property string current: "inicio"
    signal selected(string section)

    implicitWidth: navRow.implicitWidth + 8
    implicitHeight: Theme.hit + 8
    radius: height / 2

    Row {
        id: navRow
        anchors.centerIn: parent
        spacing: 4

        Tabs {
            id: tabs
            navigate: true
            tabs: Catalog.sections.map(section => ({ id: section.id, label: Theme.t(section.label) }))
            current: root.current
            onPicked: id => root.selected(id)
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
