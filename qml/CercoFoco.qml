import QtQuick

// Mientras una hoja está abierta, el tabulador no se sale de ella: si el foco cae en algo de detrás,
// vuelve a `primero`. No hace nada con el foco dentro de `hoja` ni con él en ningún sitio.
Connections {
    id: root

    property Item hoja
    property Item primero
    // Hoja abierta y sin nada encima que se lleve el foco (un menú).
    property bool activo: false

    enabled: activo
    target: hoja ? hoja.Window.window : null

    function onActiveFocusItemChanged() {
        let item = target ? target.activeFocusItem : null
        // Sin foco, o en la ventana entera: es lo que queda al esconderse lo que lo tenía.
        if (!item)
            return
        for (; item; item = item.parent)
            if (item === hoja)
                return
        primero.forceActiveFocus(Qt.TabFocusReason)
    }
}
