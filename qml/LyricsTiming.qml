import QtQuick
import app.musicplayer

// Ajuste del retraso de la letra de la canción que suena (se guarda por canción), como un pie
// discreto centrado bajo la letra (diseño B elegido por el propietario): solo texto tenue, sin
// cápsula ni bordes, «−  letra en hora  +». Con retraso, el texto se ilumina y dice cuánto
// («Letra +0,5 s»); pulsarlo la vuelve a poner en hora. «−» la adelanta y «+» la atrasa medio
// segundo. Los botones mantienen sus 44 px de área aunque el signo sea pequeño.
//
// Detrás va la fuente de la letra («· Kugou ↻», diseño A elegido por el propietario): pulsarla
// pasa a la siguiente fuente que tenga letra de esta canción y lo recuerda para ella
// (`Catalog.nextLyricsSource`). Con una sola fuente, solo informa.
Row {
    id: root

    readonly property real delay: Catalog.lyricsDelay
    readonly property color tone: delay === 0 ? Theme.textFaint : Theme.text

    spacing: 0

    readonly property var chosen: Catalog.lyricsChosen
    readonly property bool canSwitch: Catalog.lyricsSources.length > 1

    function change(seconds) {
        Catalog.setLyricsDelay(Math.round((delay + seconds) * 10) / 10)
    }

    // El mismo hueco que los ajustes, al otro lado: el retraso sigue en el centro.
    // En el panel estrecho no cabe: los ajustes quedarían fuera de su margen.
    Item { visible: root.parent !== null && root.parent.width > 400; width: Theme.hit; height: Theme.hit }

    IconButton {
        icon: "M6 12h12"
        iconSize: 14
        foreground: root.tone
        label: Theme.t("Adelantar la letra medio segundo")
        onClicked: root.change(-0.5)
    }

    Item {
        id: reset
        width: label.implicitWidth + 16
        height: Theme.hit
        activeFocusOnTab: root.delay !== 0
        scale: !Theme.reducedMotion && resetTap.pressed ? Theme.pressScale : 1

        Behavior on scale {
            enabled: !Theme.reducedMotion
            NumberAnimation {
                duration: Theme.animPress
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.easeOutCurve
            }
        }

        Accessible.role: Accessible.Button
        Accessible.name: root.delay === 0 ? Theme.t("Letra en hora") : Theme.tf("{0}. Poner en hora", label.text)
        Accessible.onPressAction: Catalog.setLyricsDelay(0)
        Keys.onReturnPressed: Catalog.setLyricsDelay(0)
        Keys.onSpacePressed: Catalog.setLyricsDelay(0)

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: "transparent"
            border.width: reset.activeFocus ? 2 : 0
            border.color: Theme.text
        }

        Text {
            id: label
            anchors.centerIn: parent
            text: root.delay === 0 ? Theme.t("letra en hora")
                : Theme.tf("Letra {0} s", (root.delay > 0 ? "+" : "−") + Math.abs(root.delay).toFixed(1).replace(".", Theme.lang === "es" ? "," : "."))
            color: root.tone
            font.pixelSize: Theme.fontSmall
            font.features: { "tnum": 1 }
        }

        HoverHandler {
            enabled: root.delay !== 0
            cursorShape: Qt.PointingHandCursor
        }
        TapHandler {
            id: resetTap
            enabled: root.delay !== 0
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: Catalog.setLyricsDelay(0)
        }
    }

    IconButton {
        icon: Theme.iconPlus
        iconSize: 14
        foreground: root.tone
        label: Theme.t("Atrasar la letra medio segundo")
        onClicked: root.change(0.5)
    }

    Item {
        id: source
        visible: root.chosen !== null
        width: sourceLabel.implicitWidth + (root.canSwitch ? 18 : 0) + 8
        height: Theme.hit
        activeFocusOnTab: root.canSwitch
        scale: !Theme.reducedMotion && sourceTap.pressed ? Theme.pressScale : 1

        Behavior on scale {
            enabled: !Theme.reducedMotion
            NumberAnimation {
                duration: Theme.animPress
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.easeOutCurve
            }
        }

        readonly property string nextLabel: {
            const all = Catalog.lyricsSources
            if (!root.chosen || all.length < 2)
                return ""
            const at = all.findIndex(s => s.id === root.chosen.id)
            return all[(at + 1) % all.length].label
        }

        Accessible.role: root.canSwitch ? Accessible.Button : Accessible.StaticText
        Accessible.name: root.chosen ? Theme.tf("Letra de {0}", root.chosen.label)
            + (root.chosen.words ? Theme.t(", palabra a palabra") : Theme.t(", por líneas"))
            + (root.canSwitch ? Theme.tf(". Cambiar a {0}", nextLabel) : "") : ""
        Accessible.onPressAction: Catalog.nextLyricsSource()
        Keys.onReturnPressed: Catalog.nextLyricsSource()
        Keys.onSpacePressed: Catalog.nextLyricsSource()

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: "transparent"
            border.width: source.activeFocus ? 2 : 0
            border.color: Theme.text
        }

        Text {
            id: sourceLabel
            x: 4
            anchors.verticalCenter: parent.verticalCenter
            text: root.chosen ? "· " + root.chosen.label : ""
            color: Theme.textFaint
            font.pixelSize: Theme.fontSmall
        }
        Icon {
            visible: root.canSwitch
            x: sourceLabel.x + sourceLabel.width + 5
            anchors.verticalCenter: parent.verticalCenter
            path: Theme.iconReload
            size: 13
            color: Theme.textFaint
        }

        HoverHandler {
            enabled: root.canSwitch
            cursorShape: Qt.PointingHandCursor
        }
        TapHandler {
            id: sourceTap
            enabled: root.canSwitch
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: Catalog.nextLyricsSource()
        }
    }

    IconButton {
        icon: Theme.iconSettings
        iconSize: 14
        foreground: Theme.textFaint
        label: Theme.t("Ajustes de la letra")
        onClicked: Window.window.ajustaAqui("letra", this, root.parent)
    }
}
