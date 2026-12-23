import QtQuick
import app.musicplayer

// Descarga de una canción sobre su carátula (ADR-34): mientras espera o baja, la carátula se apaga y
// recupera el color según llega (`descarga.frag`, tres estilos en la opción `descargaEfecto`); al
// acabar la cruza un destello y queda una marca pequeña en la esquina. Va encima de un `Cover` y usa su
// misma imagen. Sin nada que enseñar no crea nada.
Item {
    id: root

    property Cover cover: null
    property string videoId: ""
    // Para un álbum o una playlist: la parte ya guardada (0–1), o -1 si no toca.
    property real conjunto: -1
    property bool conMarca: true
    // En una lista, las que esperan no se apagan: solo la que baja.
    property bool soloActiva: false
    property real lado: Math.max(18, Math.min(26, width * 0.14))

    readonly property bool guardada: conjunto < 0 ? videoId !== "" && Catalog.descargadas[videoId] === true : conjunto >= 1
    readonly property bool espera: conjunto < 0 ? videoId !== "" && Catalog.pendientes[videoId] === true : conjunto < 1
    readonly property bool activa: conjunto >= 0 ? espera : espera && Descargas.activa === videoId
    readonly property real parte: conjunto >= 0 ? conjunto : guardada ? 1 : activa ? Descargas.progreso : 0

    // A la vista desde que se pide hasta que termina el destello.
    property bool viva: false
    property real fin: 0
    // Lo que se ve va por detrás de lo bajado: una canción llega en menos de un segundo y así se ve
    // llenarse.
    property real nivel: 0
    readonly property bool toca: soloActiva ? activa : espera
    onTocaChanged: empieza()
    Component.onCompleted: {
        // En la sección Descargas la tarjeta se rehace al pasar de «Bajando» a «En este equipo»: la
        // nueva termina el efecto de la anterior.
        if (!Theme.reducedMotion && videoId !== "" && Catalog.recien === videoId && Date.now() - Catalog.recienHora < 1500) {
            nivel = 0.45
            viva = true
        }
        empieza()
    }
    function empieza() {
        if (!toca)
            return
        destello.stop()
        fin = 0
        if (!viva)
            nivel = 0
        viva = true
    }
    onVideoIdChanged: {
        destello.stop()
        viva = false
        nivel = 0
        empieza()
    }
    onGuardadaChanged: {
        if (!guardada)
            nivel = 0
        else if (viva && Theme.reducedMotion)
            viva = false
    }

    FrameAnimation {
        running: root.viva && root.visible && !Theme.reducedMotion && (root.activa || root.guardada) && !destello.running
        onTriggered: {
            const dt = Math.min(0.05, frameTime)
            // Como mucho, entera en algo más de un segundo.
            root.nivel = Math.min(root.parte, root.nivel + Math.max(0.12, (root.parte - root.nivel) * 2.4) * dt * (root.guardada ? 2.2 : 1.4))
            if (dibujo.item)
                dibujo.item.tiempo += dt
            if (root.guardada && root.nivel >= 1)
                destello.restart()
            else if (!root.guardada && !root.espera)
                root.viva = false
        }
    }
    Binding { target: root; property: "nivel"; value: root.parte; when: Theme.reducedMotion && root.viva }
    SequentialAnimation {
        id: destello
        NumberAnimation { target: root; property: "fin"; from: 0; to: 1; duration: Theme.animSheet * 1.7; easing.type: Easing.OutQuad }
        ScriptAction { script: { root.viva = false; root.fin = 0 } }
    }
    // Quitada de la espera sin bajar: se apaga.
    readonly property bool abandonada: viva && !espera && !guardada
    onAbandonadaChanged: if (abandonada) viva = false

    Loader {
        id: dibujo
        anchors.fill: parent
        active: root.viva && root.cover !== null
        sourceComponent: ShaderEffect {
            readonly property Image imagen: root.cover.picture
            readonly property real proporcion: imagen.implicitHeight > 0 ? imagen.implicitWidth / imagen.implicitHeight : 1
            readonly property real caja: height > 0 ? width / height : 1
            visible: imagen.status === Image.Ready
            property variant source: imagen
            property size size: Qt.size(width, height)
            property real radius: Math.min(root.cover.radius, width / 2, height / 2)
            property size crop: proporcion > caja ? Qt.size(caja / proporcion, 1) : Qt.size(1, proporcion / caja)
            property real nivel: root.nivel
            property real tiempo: 0
            property real fin: root.fin
            property real modo: Theme.descargaEfecto === "surco" ? 1 : Theme.descargaEfecto === "revelado" ? 2 : 0
            property color tinte: {
                const t = Tintes.de(root.cover.thumb)
                return t !== "" ? Theme.glow(Qt.color(t)) : Theme.accent
            }
            fragmentShader: "qrc:/qt/qml/app/musicplayer/shaders/descarga.frag.qsb"
        }
    }

    // Marca de guardada: cae en la esquina con un rebote.
    Rectangle {
        visible: root.conMarca && scale > 0.01
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Math.max(4, root.lado * 0.32)
        width: root.lado
        height: width
        radius: height / 2
        color: Qt.rgba(Theme.ground.r, Theme.ground.g, Theme.ground.b, 0.82)
        scale: root.guardada && !(root.viva && root.fin < 0.35) ? 1 : 0
        Behavior on scale { enabled: !Theme.reducedMotion; SpringAnimation { spring: Theme.springStiff; damping: 0.22; epsilon: 0.005 } }
        Icon {
            anchors.centerIn: parent
            path: Theme.iconDownload
            size: root.lado * 0.62
            color: Theme.text
        }
    }
}
