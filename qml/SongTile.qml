import QtQuick
import QtQuick.Effects
import app.musicplayer

// Ficha de canción de la cuadrícula del detalle (artista, álbum, playlist): una carátula
// pequeña, como las del Muro, con el título debajo. En un álbum o playlist, según la opción
// `fichas`, la carátula lleva el número de pista en una esquina o se sustituye por el número en
// grande sobre el color del álbum (`tint`): en un álbum todas las carátulas son la misma.
// Solo dibuja, como `TrackRow`: los gestos los pone quien la usa.
Item {
    id: root

    property string title
    property string artist
    property string thumb: ""
    // Mayor que 0: el número de pista (en la esquina, o en grande con `numberOnly`).
    property int number: 0
    property bool numberOnly: false
    // Color del álbum (o del volumen en modo automático), para el fondo de las fichas con número.
    property color tint: Theme.neutralTint
    Behavior on tint {
        enabled: !Theme.reducedMotion
        ColorAnimation { duration: Theme.animColor; easing.type: Easing.OutCubic }
    }
    property real side: 110
    property bool playing: false
    // Elegida con el clic o el teclado: aro blanco, como en el Muro.
    property bool chosen: false
    // Compresión táctil mientras está pulsada (la aporta quien pone el `TapHandler`).
    property bool pressed: false
    // Solo descargan las carátulas de las filas a la vista o cerca.
    property bool load: true
    readonly property bool hovered: hover.hovered
    // Bajo el ratón, con la opción `brillo`: crece y brilla con el color de su carátula.
    readonly property bool lit: hover.hovered && Theme.hoverGlow
    readonly property real corner: Theme.coverRadius(side)
    // Lo que sobresale la carátula elegida (escala, aro y prisma) por cada lado: el título va por
    // debajo de ese hueco, así ni el aro ni el prisma lo tapan nunca.
    readonly property real reach: Theme.selectReach(side, Theme.chosenTileScale)

    width: side
    height: caption.y + caption.height
    z: chosen ? 3 : lit ? 2 : 1

    Accessible.role: Accessible.Button
    Accessible.name: title + (artist !== "" ? ", " + artist : "")

    Item {
        id: art
        width: root.side
        height: root.side
        scale: (!Theme.reducedMotion && root.pressed ? Theme.pressScale : 1) * (root.chosen ? Theme.chosenTileScale : root.lit ? Theme.litScale : 1)

        Behavior on scale {
            enabled: !Theme.reducedMotion
            NumberAnimation {
                duration: root.pressed ? Theme.animPress : Theme.animFast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.easeOutCurve
            }
        }

        // Halo y sonda de color: solo en la ficha bajo el ratón (una sonda por ficha serían
        // decenas de lienzos). Con el número en grande, el color es el del álbum.
        Loader {
            id: glowBack
            anchors.fill: parent
            property real glowOpacity: root.lit ? 0.7 : 0
            Behavior on glowOpacity {
                enabled: !Theme.reducedMotion
                NumberAnimation {
                    duration: Theme.animFast
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.easeOutCurve
                }
            }
            active: root.lit || glowOpacity > 0.001
            readonly property color glow: Theme.glow(root.numberOnly || !item ? root.tint : item.tint)
            sourceComponent: Item {
                property alias tint: probe.tint

                RectangularShadow {
                    anchors.fill: parent
                    radius: root.corner
                    blur: 28
                    spread: 2
                    color: glowBack.glow
                    opacity: glowBack.glowOpacity
                }

                TintProbe {
                    id: probe
                    anchors.centerIn: parent
                    thumb: root.numberOnly ? "" : root.thumb
                }
            }
        }

        Cover {
            anchors.fill: parent
            visible: !root.numberOnly
            radius: root.corner
            thumb: root.thumb
            pixels: 226
            load: root.load && !root.numberOnly
        }

        // Número en grande sobre el color del álbum (o del volumen), de más claro arriba a más oscuro abajo.
        Rectangle {
            anchors.fill: parent
            visible: root.numberOnly
            radius: root.corner
            border.width: 1
            border.color: Theme.glassBorder
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.lighter(root.tint, 1.35) }
                GradientStop { position: 1.0; color: Qt.darker(root.tint, 1.6) }
            }

            Text {
                anchors.centerIn: parent
                text: root.playing ? "" : root.number
                color: Theme.text
                font.pixelSize: Theme.fontDisplay
                font.weight: Font.Bold
                font.features: ({ "tnum": 1 })
            }
            Icon { anchors.centerIn: parent; visible: root.playing && !Theme.prismOn; path: Theme.iconPlay; filled: true; size: 28; color: Theme.text }
        }

        // Número de pista en la esquina de la carátula.
        Rectangle {
            visible: !root.numberOnly && root.number > 0
            x: 6
            y: 6
            width: Math.max(height, cornerNumber.implicitWidth + 10)
            height: cornerNumber.implicitHeight + 4
            radius: height / 2
            color: Theme.scrim

            Text {
                id: cornerNumber
                anchors.centerIn: parent
                text: root.number
                color: Theme.text
                font.pixelSize: Theme.fontMini
                font.weight: Font.DemiBold
            }
        }

        // Las demás, un poco apagadas, como en el Muro.
        Rectangle {
            anchors.fill: parent
            radius: root.corner
            color: "black"
            opacity: root.chosen || root.lit || root.playing ? 0 : 0.2
            Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
        }

        Rectangle {
            anchors.fill: parent
            anchors.margins: -Theme.ringGap
            radius: root.corner + Theme.ringGap
            color: "transparent"
            border.width: Theme.cursorWidth
            border.color: Theme.text
            opacity: root.chosen ? 1 : 0
            visible: opacity > 0.001

            Behavior on opacity {
                enabled: !Theme.reducedMotion
                NumberAnimation {
                    duration: Theme.animFast
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.easeOutCurve
                }
            }

            // M3: halo prismático por fuera del aro blanco.
            Prisma {
                visible: Theme.prismOn
                anchors.fill: parent
                anchors.margins: -Theme.ringGap
                radius: parent.radius + Theme.ringGap
                lineWidth: 2
                opacity: 0.9
            }
        }

        // M7: la que suena, con tres barras quietas prismáticas (abajo a la derecha de la
        // carátula, o en el centro con el número en grande).
        Rectangle {
            visible: root.playing && Theme.prismOn
            x: root.numberOnly ? (parent.width - width) / 2 : parent.width - width - 6
            y: root.numberOnly ? (parent.height - height) / 2 : parent.height - height - 6
            width: bars.width + 12
            height: bars.height + 10
            radius: height / 2
            color: Theme.scrim

            Row {
                id: bars
                anchors.centerIn: parent
                spacing: 2
                Repeater {
                    model: [0.55, 1, 0.75]
                    Rectangle {
                        required property real modelData
                        required property int index
                        anchors.bottom: parent.bottom
                        width: root.numberOnly ? 5 : 3
                        height: (root.numberOnly ? 28 : 14) * modelData
                        radius: width / 2
                        color: Theme.prismAt(index / 2)
                    }
                }
            }
        }

        // Brillo: reflejo de luz arriba y borde del color de la carátula.
        Rectangle {
            anchors.fill: parent
            radius: root.corner
            opacity: root.lit && !root.chosen ? 1 : 0
            visible: opacity > 0
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(glowBack.glow.r, glowBack.glow.g, glowBack.glow.b, 0.2) }
                GradientStop { position: 0.45; color: Qt.rgba(glowBack.glow.r, glowBack.glow.g, glowBack.glow.b, 0) }
            }
            border.width: 1.5
            border.color: Qt.rgba(glowBack.glow.r, glowBack.glow.g, glowBack.glow.b, 0.85)
            Behavior on opacity {
                enabled: !Theme.reducedMotion
                NumberAnimation {
                    duration: Theme.animFast
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.easeOutCurve
                }
            }
        }
    }

    // Título; la que suena, en acento.
    Text {
        id: caption
        y: root.side + root.reach + 4
        width: root.side
        text: root.title
        color: root.playing ? Theme.accent : Theme.text
        font.pixelSize: Theme.fontSmall
        font.weight: root.playing || root.chosen ? Font.DemiBold : Font.Normal
        elide: Text.ElideRight
    }

    HoverHandler {
        id: hover
        cursorShape: Qt.PointingHandCursor
    }
}
