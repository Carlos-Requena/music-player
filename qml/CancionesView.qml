import QtQuick
import app.musicplayer

// Historia › Canciones: todo lo que ha sonado alguna vez, una fila por canción, para encontrarlo
// escribiendo y ponerlo con un clic (`Tocable`). La lista la calcula `Historia.loadCanciones`.
FocusScope {
    id: root

    property real bottomInset: 0
    property string orden: "recientes"
    readonly property bool escribiendo: campo.activeFocus

    readonly property var datos: {
        try {
            return JSON.parse(Historia.cancionesJson)
        } catch (error) {
            return ({})
        }
    }
    readonly property var canciones: datos.canciones || []
    readonly property int maximo: canciones.reduce((m, c) => Math.max(m, c.escuchas), 1)

    function carga() {
        Historia.loadCanciones(campo.text.trim(), orden)
    }
    onOrdenChanged: { carga(); lista.positionViewAtBeginning() }

    function dia(iso) {
        if (!iso || iso.length < 10)
            return ""
        return new Date(parseInt(iso.slice(0, 4)), parseInt(iso.slice(5, 7)) - 1, parseInt(iso.slice(8, 10)))
            .toLocaleDateString(Qt.locale(Theme.lang), iso.slice(0, 4) === String(new Date().getFullYear()) ? "d MMM" : "d MMM yyyy")
    }

    Item {
        id: cabecera
        x: Theme.margin
        width: root.width - 2 * Theme.margin
        height: Theme.hit + 8

        Glass {
            width: Math.min(460, parent.width - ordenes.width - cuenta.width - 32)
            height: parent.height
            radius: height / 2

            Icon {
                x: 18
                anchors.verticalCenter: parent.verticalCenter
                path: Theme.iconSearch
                size: 18
                color: campo.text !== "" ? Theme.text : Theme.textMuted
            }
            TextInput {
                id: campo
                anchors.fill: parent
                anchors.leftMargin: 46
                anchors.rightMargin: borra.visible ? borra.width + 4 : 20
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.text
                font.pixelSize: Theme.fontBase
                clip: true
                selectByMouse: true
                selectionColor: Theme.controlActive
                activeFocusOnTab: true
                Accessible.name: Theme.t("Buscar en lo que has escuchado")
                onTextChanged: espera.restart()
                Keys.onEscapePressed: {
                    if (text !== "")
                        text = ""
                    else
                        focus = false
                }
                // Intro: la primera suena.
                onAccepted: if (root.canciones.length) root.Window.window.abreDeHistoria(root.canciones[0], "song", null)

                Text {
                    anchors.fill: parent
                    visible: campo.text === ""
                    text: Theme.t("Buscar en lo que has escuchado")
                    color: Theme.textMuted
                    font: campo.font
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                }
            }
            IconButton {
                id: borra
                visible: campo.text !== ""
                anchors.right: parent.right
                anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                icon: Theme.iconClose
                iconSize: 14
                label: Theme.t("Quitar el filtro")
                onClicked: { campo.text = ""; campo.forceActiveFocus() }
            }
        }
        Timer { id: espera; interval: 140; onTriggered: { root.carga(); lista.positionViewAtBeginning() } }

        Text {
            id: cuenta
            anchors.right: ordenes.left
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            text: root.datos.total === undefined ? "" : root.datos.total === 1 ? Theme.tf("{0} canción", 1) : Theme.tf("{0} canciones", root.datos.total)
            color: Theme.textMuted
            font.pixelSize: Theme.fontSmall
            font.features: ({ "tnum": 1 })
        }
        Tabs {
            id: ordenes
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            navigate: false
            well: true
            current: root.orden
            tabs: [
                { id: "recientes", label: Theme.t("Recientes") },
                { id: "escuchas", label: Theme.t("Más escuchadas") },
                { id: "primeras", label: Theme.t("Las primeras") }
            ]
            onPicked: id => root.orden = id
        }
    }

    EmptyState {
        visible: root.datos.total === 0
        anchors.horizontalCenter: parent.horizontalCenter
        y: 140
        width: Math.min(420, root.width - 2 * Theme.margin)
        icon: Theme.iconSearch
        text: Theme.tf("No has escuchado nada que se llame «{0}».", campo.text.trim())
        action: Theme.t("Quitar el filtro")
        onTriggered: campo.text = ""
    }

    ListView {
        id: lista
        x: Theme.margin
        y: cabecera.height + 10
        width: root.width - 2 * Theme.margin
        height: root.height - y
        bottomMargin: root.bottomInset + 12
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        spacing: 2
        cacheBuffer: 240
        model: root.canciones
        // Más de las que caben de una vez: para llegar a ellas, se busca.
        footer: Text {
            visible: (root.datos.total || 0) > root.canciones.length
            width: lista.width
            height: visible ? 56 : 0
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: Theme.tf("Y {0} más: escribe para encontrarlas.", (root.datos.total || 0) - root.canciones.length)
            color: Theme.textFaint
            font.pixelSize: Theme.fontSmall
        }
        WheelScroll { view: lista }

        delegate: Item {
            id: fila
            required property var modelData
            required property int index
            width: ListView.view.width
            height: 58

            Tocable {
                id: tocable
                pista: fila.modelData
                radio: Theme.radiusM
                caratula: cara
            }
            CaraHistoria {
                id: cara
                x: 10
                anchors.verticalCenter: parent.verticalCenter
                width: 42
                height: 42
                pista: fila.modelData
            }
            Column {
                x: 66
                anchors.verticalCenter: parent.verticalCenter
                width: (album.visible ? album.x : barra.x) - x - 24
                spacing: 2
                Text {
                    width: parent.width
                    text: fila.modelData.title
                    color: tocable.suena ? Theme.accent : Theme.text
                    font.pixelSize: Theme.fontBody
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                Text {
                    width: parent.width
                    text: fila.modelData.artist
                    color: Theme.textMuted
                    font.pixelSize: Theme.fontSmall
                    elide: Text.ElideRight
                }
            }
            Text {
                id: album
                visible: text !== "" && fila.width > 900
                x: fila.width * 0.46
                width: barra.x - x - 24
                anchors.verticalCenter: parent.verticalCenter
                text: fila.modelData.album
                color: Theme.textMuted
                font.pixelSize: Theme.fontSmall
                elide: Text.ElideRight
            }
            // Cuánto ha sonado, frente a la que más de las que se ven.
            Rectangle {
                id: barra
                anchors.right: veces.left
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(150, fila.width * 0.13)
                height: 4
                radius: height / 2
                color: Theme.well
                Rectangle {
                    width: parent.width * Math.max(0.03, fila.modelData.escuchas / root.maximo)
                    height: parent.height
                    radius: height / 2
                    color: Theme.accent
                }
            }
            Text {
                id: veces
                anchors.right: cuando.left
                anchors.verticalCenter: parent.verticalCenter
                width: 96
                text: fila.modelData.escuchas === 1 ? Theme.t("1 escucha") : Theme.tf("{0} escuchas", fila.modelData.escuchas)
                color: Theme.text
                font.pixelSize: Theme.fontSmall
                font.features: ({ "tnum": 1 })
            }
            Text {
                id: cuando
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                width: 96
                horizontalAlignment: Text.AlignRight
                text: root.dia(root.orden === "primeras" ? fila.modelData.primera : fila.modelData.ultima)
                color: Theme.textMuted
                font.pixelSize: Theme.fontSmall
                font.features: ({ "tnum": 1 })
            }
        }
    }
}
