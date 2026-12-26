import QtQuick
import app.musicplayer

// Lo de cada conexión: el ID de Discord y las claves de Last.fm y ListenBrainz. En Opciones › Cuenta.
Column {
    id: root
    spacing: 10

    // «discord», «lastfm» o «listenbrainz».
    property string que

    component Aviso: Text {
        width: parent.width
        visible: text !== ""
        color: Theme.textMuted
        font.pixelSize: Theme.fontSmall
        wrapMode: Text.WordWrap
    }

    Column {
        visible: root.que === "discord"
        width: parent.width
        spacing: 8

        TextField {
            id: discordId
            width: parent.width
            text: Plugins.discordId
            placeholder: Plugins.discordBuiltin ? Theme.t("Opcional: Application ID de otra aplicación de Discord")
                                                : Theme.t("Application ID de tu aplicación de Discord")
            onCommitted: text => {
                if (text !== Plugins.discordId)
                    Plugins.setDiscord(true, text)
            }
        }

        Aviso {
            text: Plugins.discordStatus !== "" ? Plugins.discordStatus
                : Plugins.discordBuiltin ? Theme.t("Automático: se conecta solo en cuanto abres Discord.")
                : Theme.t("Esta compilación no trae ID de Discord: crea una aplicación gratis en discord.com/developers/applications y pega su «Application ID».")
        }
    }

    Column {
        visible: root.que === "lastfm" && Plugins.lastfmUser === ""
        width: parent.width
        spacing: 8

        Aviso {
            text: Theme.t("Crea una clave de API gratis en last.fm/api/account/create y pega aquí la clave y el secreto.")
        }

        Row {
            width: parent.width
            spacing: 8

            TextField {
                id: lastfmKey
                width: (parent.width - 8) / 2
                text: Plugins.lastfmKey
                placeholder: Theme.t("Clave de API")
            }

            TextField {
                id: lastfmSecret
                width: (parent.width - 8) / 2
                secret: true
                placeholder: Theme.t("Secreto compartido")
            }
        }

        Row {
            spacing: 8

            PillButton {
                text: Theme.t("Conectar con Last.fm")
                primary: !Plugins.lastfmPending
                onClicked: {
                    Plugins.setLastfmKeys(lastfmKey.text, lastfmSecret.text)
                    Plugins.lastfmConnect()
                }
            }

            PillButton {
                visible: Plugins.lastfmPending
                primary: true
                text: Theme.t("Ya lo he autorizado")
                onClicked: Plugins.lastfmFinish()
            }
        }
    }
    Aviso { visible: root.que === "lastfm" && text !== ""; text: Plugins.lastfmStatus }
    PillButton {
        visible: root.que === "lastfm" && Plugins.lastfmUser !== ""
        text: Theme.t("Desconectar Last.fm")
        onClicked: Plugins.lastfmDisconnect()
    }

    Column {
        visible: root.que === "listenbrainz" && Plugins.listenbrainzUser === ""
        width: parent.width
        spacing: 8

        Aviso {
            text: Theme.t("Crea una cuenta gratis en listenbrainz.org, copia tu token de listenbrainz.org/settings y pégalo aquí. Tu historial de Last.fm se puede importar desde su web.")
        }

        Row {
            width: parent.width
            spacing: 8

            TextField {
                id: listenbrainzToken
                width: parent.width - listenbrainzConnect.width - 8
                secret: true
                placeholder: Theme.t("Token de ListenBrainz")
                onCommitted: text => Plugins.listenbrainzConnect(text)
            }

            PillButton {
                id: listenbrainzConnect
                text: Theme.t("Conectar")
                primary: true
                onClicked: Plugins.listenbrainzConnect(listenbrainzToken.text)
            }
        }
    }
    Aviso { visible: root.que === "listenbrainz" && text !== ""; text: Plugins.listenbrainzStatus }
    PillButton {
        visible: root.que === "listenbrainz" && Plugins.listenbrainzUser !== ""
        text: Theme.t("Desconectar ListenBrainz")
        onClicked: Plugins.listenbrainzDisconnect()
    }
}
