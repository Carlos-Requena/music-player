import QtQuick
import app.musicplayer

// Aro de la tarjeta elegida (o con el foco), separado de ella por un hueco: skins, mascotas y decorados.
Rectangle {
    property Item target
    x: target.x - 5
    y: target.y - 5
    width: target.width + 10
    height: target.height + 10
    radius: (target.radius || Theme.radiusM) + 5
    color: "transparent"
    border.width: 2
    border.color: Theme.text
}
