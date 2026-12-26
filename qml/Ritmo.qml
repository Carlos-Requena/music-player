import QtQuick
import app.musicplayer

// Velocidad y tono de lo que suena, cada uno por su lado: lo normal, en el centro. En su hoja (menú de la canción
// que suena) y en Opciones › Plugins, junto al ecualizador. No se guardan: al abrir la app, normal.
Column {
    id: root
    spacing: 14

    readonly property bool normal: Player.velocidad === 1 && Player.tono === 0
    function enfoca() {
        velocidad.forceActiveFocus()
    }

    component Fila: Column {
        property string nombre
        property string valor
        property bool enSuSitio: true
        property alias mando: sitio.data
        width: root.width
        spacing: 4
        Item {
            width: parent.width
            height: rotulo.height
            Text {
                id: rotulo
                text: parent.parent.nombre
                color: Theme.text
                font.pixelSize: Theme.fontBody
                font.weight: Font.DemiBold
            }
            Text {
                anchors.right: parent.right
                text: parent.parent.valor
                color: parent.parent.enSuSitio ? Theme.textMuted : Theme.accent
                font.pixelSize: Theme.fontBody
                font.weight: Font.DemiBold
                font.features: ({ "tnum": 1 })
            }
        }
        Item {
            id: sitio
            width: parent.width
            height: Theme.hit
            // El punto de reposo.
            Rectangle {
                anchors.centerIn: parent
                width: 2
                height: 16
                radius: width / 2
                color: Theme.textFaint
            }
        }
    }

    Fila {
        nombre: Theme.t("Velocidad")
        valor: Theme.breve(Player.velocidad) + "×"
        enSuSitio: Player.velocidad === 1
        mando: Slider {
            id: velocidad
            anchors.fill: parent
            label: Theme.tf("Velocidad: {0}×", Theme.breve(Player.velocidad))
            // De la mitad al doble, con lo normal en medio; de 0,05 en 0,05.
            value: (Math.log2(Player.velocidad) + 1) / 2
            stepSize: 0.052 / (Player.velocidad * 2 * Math.LN2)
            onMoved: v => {
                const nueva = Math.abs(v - 0.5) < 0.02 ? 1 : Math.round(Math.pow(2, 2 * v - 1) * 20) / 20
                Player.ponRitmo(Math.max(0.5, Math.min(2, nueva)), Player.tono)
            }
        }
    }
    Fila {
        nombre: Theme.t("Tono")
        valor: Player.tono === 0 ? Theme.t("El suyo") : Math.abs(Player.tono) === 1 ? Theme.tf("{0} semitono", Catalog.tonoTexto(Player.tono))
                                                                                   : Theme.tf("{0} semitonos", Catalog.tonoTexto(Player.tono))
        enSuSitio: Player.tono === 0
        mando: Slider {
            anchors.fill: parent
            label: Theme.tf("Tono: {0} semitonos", Catalog.tonoTexto(Player.tono))
            value: (Player.tono + 6) / 12
            stepSize: 1 / 12
            onMoved: v => Player.ponRitmo(Player.velocidad, Math.round(v * 12) - 6)
        }
    }
    Item {
        width: parent.width
        height: Theme.hit
        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - volver.width - 16
            text: Theme.t("Cada una por su lado: la velocidad no cambia el tono, ni al revés. Al abrir la app, normal.")
            color: Theme.textMuted
            font.pixelSize: Theme.fontSmall
            wrapMode: Text.WordWrap
        }
        PillButton {
            id: volver
            anchors.right: parent.right
            enabled: !root.normal
            text: Theme.t("Volver a lo normal")
            onClicked: Player.ponRitmo(1, 0)
        }
    }
}
