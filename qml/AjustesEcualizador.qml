import QtQuick
import app.musicplayer

// Las diez bandas y sus curvas hechas. En Opciones › Sonido › Ecualizador.
Column {
    id: root
    spacing: 14
    enabled: Ecualizador.puesto
    opacity: enabled ? 1 : 0.45

    Tabs {
        width: Math.min(parent.width, 560)
        navigate: false
        fill: true
        well: true
        tabs: Ecualizador.presets.map(p => ({ id: p.id, label: Theme.t(p.label) }))
        current: Ecualizador.preset
        onPicked: id => {
            // Otra curva: la corrección y su ganancia previa ya no pintan nada.
            if (Ecualizador.correccion !== null)
                Ecualizador.guarda({ auriculares: "" })
            Ecualizador.gains = Ecualizador.presets.find(p => p.id === id).gains.slice()
            Ecualizador.commit.restart()
        }
    }

    Rectangle {
        width: parent.width
        height: 210
        radius: Theme.radiusM
        color: Theme.well

        // Línea del 0 dB.
        Rectangle {
            x: 16
            width: parent.width - 32
            y: 28 + 75
            height: 1
            color: Theme.glassBorder
        }

        Row {
            anchors.fill: parent
            anchors.leftMargin: 8
            anchors.rightMargin: 8

            Repeater {
                model: 10

                Item {
                    id: band
                    required property int index
                    readonly property real gain: Ecualizador.gains[index] || 0
                    width: parent.width / 10
                    height: parent.height

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 8
                        text: Ecualizador.label(band.gain)
                        color: band.gain === 0 ? Theme.textMuted : Theme.text
                        font.pixelSize: Theme.fontSmall
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                    }

                    // El deslizador de siempre, girado: arriba sube la banda.
                    Slider {
                        width: 150
                        height: 44
                        x: (band.width - width) / 2
                        y: 28 + 75 - height / 2
                        rotation: -90
                        label: Theme.tf("Banda de {0} Hz", Ecualizador.freqs[band.index])
                        // Con el prisma, cada banda con su color de la llama:
                        // de los graves (rosa) a los agudos.
                        fill: Theme.prismOn ? Theme.prismAt(band.index / 9) : Theme.accent
                        stepSize: 0.5 / (2 * 12)
                        value: (band.gain + 12) / 24
                        onMoved: v => Ecualizador.setGain(band.index, v * 24 - 12)
                        Keys.onUpPressed: Ecualizador.setGain(band.index, Math.min(12, band.gain + 0.5))
                        Keys.onDownPressed: Ecualizador.setGain(band.index, Math.max(-12, band.gain - 0.5))
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 10
                        text: Ecualizador.freqs[band.index]
                        color: Theme.textMuted
                        font.pixelSize: Theme.fontSmall
                    }
                }
            }
        }
    }
}
