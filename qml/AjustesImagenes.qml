import QtQuick
import QtQuick.Shapes
import app.musicplayer

// Las mascotas o los decorados del usuario, cada uno con su dibujo, y «Añadir…», que abre su carpeta (el
// formato está en el README). En Opciones › Aspecto.
Column {
    id: root
    spacing: 14

    // «mascota» o «decorado».
    property string que: "mascota"
    readonly property bool deMascotas: que === "mascota"
    readonly property var fichas: [{ id: "", nombre: deMascotas ? Theme.t("Ninguna") : Theme.t("Ninguno"), imagen: "" }]
        .concat(Catalog.parse(deMascotas ? AppSettings.mascotas : AppSettings.decorados))
    readonly property string elegida: deMascotas ? AppSettings.mascota : AppSettings.decorado
    readonly property real ancho: 104
    readonly property real alto: 78
    signal carpeta()

    function elige(id) {
        deMascotas ? AppSettings.elegirMascota(id) : AppSettings.elegirDecorado(id)
    }

    Flow {
        width: parent.width
        spacing: 16

        Repeater {
            model: root.fichas

            Item {
                id: ficha
                required property var modelData
                readonly property bool chosen: root.elegida === modelData.id

                width: root.ancho
                height: cuadro.height + 10 + nombre.implicitHeight
                activeFocusOnTab: true

                Accessible.role: Accessible.RadioButton
                Accessible.name: (root.deMascotas ? Theme.t("Mascota") : Theme.t("Decorado")) + " " + modelData.nombre
                Accessible.description: modelData.autor ? Theme.tf("arte de {0}", modelData.autor) : modelData.descripcion || ""
                Accessible.checked: chosen
                Accessible.onPressAction: root.elige(modelData.id)
                Keys.onReturnPressed: root.elige(modelData.id)
                Keys.onSpacePressed: root.elige(modelData.id)

                Rectangle {
                    id: cuadro
                    width: parent.width
                    height: root.alto
                    radius: Theme.radiusM
                    color: hover.hovered ? Theme.controlActive : Theme.control
                    border.width: 1
                    border.color: Theme.glassBorder
                    clip: true

                    // Pose de reposo, reducida al recuadro (se decodifica a ese tamaño).
                    Image {
                        anchors.fill: parent
                        anchors.margins: 6
                        visible: root.deMascotas && source !== ""
                        source: root.deMascotas ? ficha.modelData.imagen || "" : ""
                        sourceSize.height: 2 * height
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        smooth: true
                        mipmap: true
                    }

                    // El decorado, recortado por luz como en la app.
                    Loader {
                        anchors.fill: parent
                        anchors.margins: 4
                        active: !root.deMascotas && ficha.modelData.id !== ""
                        sourceComponent: Decorado {
                            align: Qt.AlignHCenter
                            edge: 0.04
                            source: ficha.modelData.imagen || ""
                            light: ficha.modelData.mezcla !== "normal"
                            threshold: typeof ficha.modelData.umbral === "number" ? Math.max(0, Math.min(0.5, ficha.modelData.umbral)) : 0.05
                            wanted: true
                        }
                    }

                    // Ninguno: el recuadro tachado.
                    Icon {
                        anchors.centerIn: parent
                        visible: ficha.modelData.id === ""
                        path: Theme.iconClose
                        size: 22
                        color: Theme.textFaint
                    }
                }

                AroElegida {
                    target: cuadro
                    visible: ficha.chosen || ficha.activeFocus
                }

                Text {
                    id: nombre
                    anchors.top: cuadro.bottom
                    anchors.topMargin: 10
                    x: 4
                    width: parent.width - 4
                    text: ficha.modelData.nombre
                    color: Theme.text
                    font.pixelSize: Theme.fontBase
                    elide: Text.ElideRight
                }

                HoverHandler {
                    id: hover
                    cursorShape: Qt.PointingHandCursor
                }
                TapHandler {
                    id: tap
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: root.elige(ficha.modelData.id)
                }

                scale: !Theme.reducedMotion && tap.pressed ? Theme.pressScale : 1
                Behavior on scale {
                    enabled: !Theme.reducedMotion
                    NumberAnimation { duration: Theme.animPress; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easeOutCurve }
                }
            }
        }

        Item {
            id: nueva
            width: root.ancho
            height: hueco.height + 10 + anade.implicitHeight
            activeFocusOnTab: true

            Accessible.role: Accessible.Button
            Accessible.name: root.deMascotas ? Theme.t("Añadir una mascota: abre su carpeta") : Theme.t("Añadir un decorado: abre su carpeta")
            Accessible.onPressAction: root.carpeta()
            Keys.onReturnPressed: root.carpeta()
            Keys.onSpacePressed: root.carpeta()

            Item {
                id: hueco
                width: parent.width
                height: root.alto

                Rectangle {
                    anchors.fill: parent
                    radius: Theme.radiusM
                    color: huecoHover.hovered ? Theme.control : "transparent"

                    FocusRing {
                        shown: nueva.activeFocus
                        corner: parent.radius
                    }
                }

                Shape {
                    anchors.fill: parent

                    ShapePath {
                        strokeColor: Theme.textFaint
                        strokeWidth: 1.5
                        strokeStyle: ShapePath.DashLine
                        dashPattern: [3, 3]
                        fillColor: "transparent"
                        PathRectangle {
                            x: 1
                            y: 1
                            width: hueco.width - 2
                            height: hueco.height - 2
                            radius: Theme.radiusM - 1
                        }
                    }
                }

                Icon {
                    anchors.centerIn: parent
                    path: Theme.iconPlus
                    size: 22
                    color: Theme.textMuted
                }
            }

            Text {
                id: anade
                anchors.top: hueco.bottom
                anchors.topMargin: 10
                x: 4
                text: Theme.t("Añadir…")
                color: Theme.textMuted
                font.pixelSize: Theme.fontBase
            }

            HoverHandler {
                id: huecoHover
                cursorShape: Qt.PointingHandCursor
            }
            TapHandler {
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: root.carpeta()
            }
        }
    }

    // El decorado elegido y su autor: «Ralsei, llama de mago · arte de …».
    Text {
        readonly property var suyo: root.deMascotas ? null : root.fichas.find(f => f.id !== "" && f.id === root.elegida) || null
        width: parent.width
        visible: text !== ""
        text: suyo ? suyo.nombre + (suyo.autor ? " · " + Theme.tf("arte de {0}", suyo.autor) : "") : ""
        color: Theme.textMuted
        font.pixelSize: Theme.fontSmall
        wrapMode: Text.WordWrap
    }
}
