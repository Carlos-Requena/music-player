import QtQuick
import app.musicplayer

// Las skins, cada una con su miniatura. En Opciones › Aspecto › Skin.
Column {
    id: root
    spacing: 14

    readonly property var skins: Catalog.parse(AppSettings.skins)
    readonly property var elegida: skins.find(skin => skin.id === AppSettings.skin) || skins[0] || null

    // Miniatura de una skin con sus propios colores: barra de arriba, cuatro carátulas (la
    // primera, enfocada) y la barra de reproducción con su acento. Las de carpeta con fondo
    // lo muestran detrás.
    component SkinPreview: Rectangle {
        id: preview
        property var skin: ({})
        property bool hovered: false

        readonly property var colors: skin.colores || {}
        // Lo que falte en la skin, como en `Theme.pick`: el valor de Vidrio.
        readonly property color ink: colors.textoSecundario || "#BDFFFFFF" // fijo: valor de Vidrio
        readonly property real unit: width / 225
        readonly property real round: (skin.radio !== undefined ? skin.radio : 20) * unit
        function tone(alpha) {
            return Qt.tint(color, Qt.rgba(ink.r, ink.g, ink.b, alpha))
        }

        radius: Theme.radiusM
        color: colors.fondo || "#0A0C11" // fijo: valor de Vidrio
        border.width: 1
        border.color: hovered ? Theme.textFaint : (colors.bordeVidrio || Theme.glassBorder)
        clip: true
        transform: Translate {
            y: !Theme.reducedMotion && preview.hovered ? -2 : 0
            Behavior on y {
                enabled: !Theme.reducedMotion
                NumberAnimation {
                    duration: Theme.animPress
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.easeOutCurve
                }
            }
        }
        Behavior on border.color { ColorAnimation { duration: Theme.animFast } }

        Image {
            anchors.fill: parent
            anchors.margins: 1
            visible: source !== ""
            source: preview.skin.imagen || ""
            sourceSize.width: 2 * width
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            opacity: 0.6
        }

        Rectangle {
            x: parent.width * 0.07
            y: parent.height * 0.1
            width: parent.width * 0.37
            height: parent.height * 0.09
            radius: Math.min(height / 2, preview.round * 0.45)
            color: preview.tone(0.25)
        }

        Row {
            x: parent.width * 0.07
            y: parent.height * 0.34
            spacing: parent.width * 0.035

            Repeater {
                model: 4

                Rectangle {
                    required property int index
                    width: preview.height * 0.27
                    height: width
                    radius: preview.round * 0.3
                    color: preview.tone(index === 0 ? 0.36 : 0.2)
                }
            }
        }

        Rectangle {
            x: parent.width * 0.07
            y: parent.height * 0.76
            width: parent.width * 0.86
            height: parent.height * 0.14
            radius: Math.min(height / 2, preview.round * 0.45)
            color: preview.tone(0.14)

            Rectangle {
                x: parent.width * 0.03
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width * 0.33
                height: Math.max(2, parent.height * 0.17)
                radius: height / 2
                color: preview.colors.acento || Theme.accent
            }
        }
    }

    Grid {
        id: skinGrid
        width: parent.width
        // Las cinco incluidas, en una fila.
        columns: 5
        columnSpacing: 16
        rowSpacing: 20

        Repeater {
            model: root.skins

            Item {
                id: skinCard
                required property var modelData
                readonly property bool chosen: AppSettings.skin === modelData.id

                width: (root.width - (skinGrid.columns - 1) * 16) / skinGrid.columns
                height: preview.height + 10 + skinName.implicitHeight
                activeFocusOnTab: true

                Accessible.role: Accessible.RadioButton
                Accessible.name: "Skin " + modelData.nombre
                Accessible.checked: chosen
                Accessible.onPressAction: AppSettings.elegirSkin(modelData.id)
                Keys.onReturnPressed: AppSettings.elegirSkin(modelData.id)
                Keys.onSpacePressed: AppSettings.elegirSkin(modelData.id)

                SkinPreview {
                    id: preview
                    width: parent.width
                    height: Math.round(width * 0.57)
                    skin: skinCard.modelData
                    hovered: skinHover.hovered
                }

                AroElegida {
                    target: preview
                    visible: skinCard.chosen || skinCard.activeFocus
                }

                Text {
                    id: skinName
                    anchors.top: preview.bottom
                    anchors.topMargin: 10
                    x: 4
                    width: parent.width - 4
                    text: skinCard.modelData.nombre
                    color: Theme.text
                    font.pixelSize: Theme.fontBody
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                HoverHandler {
                    id: skinHover
                    cursorShape: Qt.PointingHandCursor
                }

                TapHandler {
                    id: skinTap
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: AppSettings.elegirSkin(skinCard.modelData.id)
                }

                scale: !Theme.reducedMotion && skinTap.pressed ? Theme.pressScale : 1
                Behavior on scale {
                    enabled: !Theme.reducedMotion
                    NumberAnimation {
                        duration: Theme.animPress
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.easeOutCurve
                    }
                }
            }
        }
    }

    // Descripción de la elegida: «Vidrio: paneles translúcidos…».
    Text {
        width: parent.width
        visible: text !== ""
        text: {
            const skin = root.elegida
            if (!skin || !skin.descripcion)
                return ""
            const desc = Theme.t(skin.descripcion)
            return skin.nombre + ": " + (Theme.lang === "ja" ? desc : desc.charAt(0).toLowerCase() + desc.slice(1))
        }
        color: Theme.textMuted
        font.pixelSize: Theme.fontSmall
        wrapMode: Text.WordWrap
    }
}
