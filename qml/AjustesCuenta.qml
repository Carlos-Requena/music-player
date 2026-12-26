import QtQuick
import app.musicplayer

// La cuenta de YouTube Music: entrar, salir o importar la sesión del navegador. En Opciones › Cuenta.
Column {
    id: root
    spacing: 12

    // Windows: Firefox primero; Chrome, Edge y Brave cifran sus cookies de forma que
    // yt-dlp no siempre puede leerlas.
    readonly property var browsers: Qt.platform.os === "osx"
        ? [{ id: "chrome", label: "Chrome" }, { id: "safari", label: "Safari" }, { id: "firefox", label: "Firefox" },
           { id: "brave", label: "Brave" }, { id: "edge", label: "Edge" }]
        : Qt.platform.os === "windows"
        ? [{ id: "firefox", label: "Firefox" }, { id: "chrome", label: "Chrome" }, { id: "edge", label: "Edge" },
           { id: "brave", label: "Brave" }]
        : [{ id: "chrome", label: "Chrome" }, { id: "chromium", label: "Chromium" }, { id: "firefox", label: "Firefox" },
           { id: "brave", label: "Brave" }, { id: "vivaldi", label: "Vivaldi" }]

    // Ventana propia de inicio de sesión (macOS, Windows con WebView2 y Linux con
    // qt6-webengine); importar
    // del navegador queda como alternativa (en macOS exige «Acceso total al disco»).
    readonly property bool webLogin: Account.webLogin
    property bool importing: !webLogin

    Item {
        id: accountCard
        width: parent.width
        height: Theme.hit + 8 + (accountMark.active ? 48 : 0)

        readonly property bool marked: Theme.prismOn || accountMark.active

        // Filo prismático arriba de la tarjeta (S24) con el prisma activo.
        Rectangle {
            visible: Theme.prismOn
            width: parent.width
            height: 2
            radius: height / 2
            gradient: Theme.prismGradient
            opacity: 0.8
        }

        // La cara del decorado asoma desde abajo a la izquierda del botón (zona
        // «opciones»), fundida hacia arriba.
        Decorado {
            id: accountMark
            readonly property bool active: Theme.decoradoActivoEn("opciones")
            anchors.right: actionButton.left
            anchors.rightMargin: 12
            anchors.bottom: parent.bottom
            width: 150
            height: parent.height - 4
            zona: "opciones"
            recorte: "cara"
            maxHeight: 120
            base: 0.7
            edge: 0.08
            fadeTop: 0.35
            wanted: true
        }

        // Avatar con aro prismático.
        Rectangle {
            id: avatar
            visible: accountCard.marked
            anchors.verticalCenter: parent.verticalCenter
            width: 44
            height: 44
            radius: width / 2
            color: Theme.control

            Text {
                anchors.centerIn: parent
                visible: Account.signedIn && Account.name !== ""
                text: Account.name.charAt(0).toUpperCase()
                color: Theme.text
                font.pixelSize: Theme.fontHeading
                font.weight: Font.Bold
            }

            Icon {
                anchors.centerIn: parent
                visible: !Account.signedIn || Account.name === ""
                path: Theme.iconAccount
                size: 22
                color: Theme.textMuted
            }

            Prisma {
                visible: Theme.prismOn
                anchors.fill: parent
                anchors.margins: -3
                radius: width / 2
                lineWidth: 1.5
                conical: true
            }
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            x: accountCard.marked ? avatar.width + 16 : 0
            width: parent.width - x - actionButton.width - 16 - (accountMark.active ? 162 : 0)
            spacing: 2

            Text {
                width: parent.width
                text: Account.signedIn ? Account.name : Theme.t("Sin sesión")
                color: Theme.text
                font.pixelSize: Theme.fontBody
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            Text {
                width: parent.width
                text: Account.signedIn
                    ? Theme.t("Tu biblioteca, tus playlists y tus «Me gusta» de YouTube Music.")
                    : root.webLogin
                      ? Theme.t("Entra con tu cuenta de Google para ver tu biblioteca, tus playlists y tus «Me gusta».")
                      : Theme.t("Usa la sesión de YouTube Music que ya tienes abierta en tu navegador.")
                color: Theme.textMuted
                font.pixelSize: Theme.fontSmall
                wrapMode: Text.WordWrap
            }
        }

        PillButton {
            id: actionButton
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: Account.busy ? Theme.t("Conectando…") : (Account.signedIn ? Theme.t("Cerrar sesión") : Theme.t("Iniciar sesión"))
            primary: !Account.signedIn
            enabled: !Account.busy
            onClicked: {
                if (Account.signedIn)
                    Account.signOut()
                else if (root.webLogin)
                    Account.signInWeb()
                else
                    Account.signIn()
            }
        }
    }

    Item {
        visible: !Account.signedIn && root.importing
        width: parent.width
        height: Theme.hit + 8

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: Theme.t("Navegador")
            color: Theme.text
            font.pixelSize: Theme.fontBody
            font.weight: Font.DemiBold
        }

        Tabs {
            anchors.right: parent.right
            width: 480
            navigate: false
            fill: true
            well: true
            tabs: root.browsers
            current: Account.browser
            onPicked: id => Account.browser = id
        }
    }

    Text {
        visible: text !== ""
        width: parent.width
        text: Account.message !== "" ? Account.message
            : !Account.signedIn && !root.webLogin && Qt.platform.os === "windows"
              ? Theme.t("Para iniciar sesión en una ventana, vuelve a instalar el reproductor: falta musicplayer-login.exe.")
            : !Account.signedIn && !root.webLogin && Qt.platform.os !== "osx"
              ? Theme.t("Para iniciar sesión en una ventana, instala qt6-webengine y vuelve a instalar el reproductor (scripts/instalar-linux.sh).")
            : !Account.signedIn && Qt.platform.os === "windows" && root.importing && Account.browser !== "firefox"
              ? Theme.t("En Windows, Chrome, Edge y Brave suelen impedir que se lean sus cookies: si falla, usa Firefox o la ventana de inicio de sesión.")
            : !Account.signedIn && Qt.platform.os === "osx" && root.importing
              ? (Account.browser === "safari"
                 ? Theme.t("macOS exige «Acceso total al disco» para leer los datos de Safari.")
                 : Theme.t("macOS puede pedir «Acceso total al disco» y permiso para la clave del navegador."))
              : ""
        color: Account.message !== "" && !Account.busy ? Theme.error : Theme.textMuted
        font.pixelSize: Theme.fontSmall
        wrapMode: Text.WordWrap
    }

    PillButton {
        visible: Account.needsDiskAccess && Qt.platform.os === "osx"
        text: Theme.t("Abrir «Acceso total al disco»")
        onClicked: Account.openPrivacySettings()
    }

    Row {
        visible: !Account.signedIn && root.webLogin && !Account.busy
        spacing: 12

        PillButton {
            visible: !root.importing
            text: Theme.t("Importar desde el navegador")
            onClicked: root.importing = true
        }

        PillButton {
            visible: root.importing
            text: Theme.tf("Importar de {0}", (root.browsers.find(b => b.id === Account.browser) || { label: Account.browser }).label)
            onClicked: Account.signIn()
        }

        PillButton {
            visible: root.importing
            text: Theme.t("Cancelar")
            onClicked: root.importing = false
        }
    }
}
