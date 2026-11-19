import QtQuick
import qs.motion
import qs.theme
import qs.ui
import qs.services as Services

// El modo cafeína (Services.Cafeina) en la pastilla, solo mientras está
// prendido (Ferox 2026-11-19): la taza en el acento y lo que falta ("47 min",
// "1 h 20", "∞"), en el tono de la fecha. Con el ancho reservado para el
// texto más largo, así que contar para atrás no mueve a los vecinos. Click:
// lo apaga.
//
//     CafeinaChip { baseColor: clock.dateColor }
Pressable {
    id: root

    property color baseColor: Theme.textMuted
    // Modo gamer: el mismo peso que la fecha.
    property bool strong: false

    // Lo que falta; al apagarse queda lo último mientras el chip se cierra.
    readonly property string now: Services.Cafeina.etiqueta()
    property string label: now
    onNowChanged: if (now !== "")
        label = now

    readonly property font textFont: strong ? Theme.type.bodyStrong : Theme.type.body

    radius: height / 2
    padding: 0
    implicitWidth: Theme.space.sm * 2 + glyph.width + Theme.space.xs + widest.implicitWidth
    implicitHeight: Theme.hitTarget
    onClicked: Services.Cafeina.apagar()

    Icon {
        id: glyph

        x: Theme.space.sm
        y: (root.height - height) / 2
        name: "coffee"
        color: Theme.accent
    }
    // Reserva el ancho del más largo.
    Text {
        id: widest

        visible: false
        text: "8 h 59"
        font: root.textFont
    }
    SwapText {
        x: glyph.x + glyph.width + Theme.space.xs
        y: (root.height - height) / 2
        width: implicitWidth
        height: implicitHeight
        text: root.label
        font: root.textFont
        color: root.baseColor
    }
}
