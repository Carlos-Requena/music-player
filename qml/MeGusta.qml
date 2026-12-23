import QtQuick
import app.musicplayer

// «Me gusta» de lo que suena: lo que se acaba de dar o quitar (aquí o con la mascota) manda sobre la
// sección «Me gusta», que tarda en volver a pedirse. Lo usan la cápsula y la barra.
Item {
    id: root
    visible: false

    property var likeOverride: ({ id: "", gusta: false })
    readonly property bool liked: {
        const id = Catalog.currentVideoId
        if (id === "")
            return false
        if (id === likeOverride.id)
            return likeOverride.gusta
        for (const zona of Catalog.megusta)
            for (const item of zona.items)
                if (item.videoId === id)
                    return true
        return false
    }

    // Darlo o quitarlo en la cuenta. Mientras va la petición no se aceptan más clics: dos peticiones
    // a la vez podrían llegar en desorden y dejar la cuenta al revés que el corazón.
    property string likePending: ""
    function like() {
        const id = Catalog.currentVideoId
        if (id === "" || likePending === id)
            return
        const gusta = !liked
        likePending = id
        likeOverride = { id: id, gusta: gusta }
        Library.like(id, Player.title, gusta)
    }

    // El aviso del resultado lo muestra el menú contextual; aquí se apunta el nuevo estado o, si
    // falla, se vuelve al de antes.
    Connections {
        target: Library
        function onGustado(mensaje, error, videoId, gusta) {
            if (root.likePending === videoId)
                root.likePending = ""
            if (!error)
                root.likeOverride = { id: videoId, gusta: gusta }
            else if (root.likeOverride.id === videoId && root.likeOverride.gusta === gusta)
                root.likeOverride = { id: "", gusta: false }
        }
    }
}
