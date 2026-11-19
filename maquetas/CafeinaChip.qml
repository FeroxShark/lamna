import QtQuick
import qs.motion
import qs.theme
import qs.ui
import qs.services as Services

// El modo cafeína (Services.Cafeina) en la pastilla (Ferox 2026-11-19): un
// botón con la taza, junto a los controles de la derecha. Apagado, solo la
// taza (se ve al revelar la pastilla); prendido, resaltado (relleno del
// acento) con la taza en el acento y lo que falta ("47 min", "1 h 20", "∞"),
// y también en reposo. Con el ancho reservado para el texto más largo, así
// que contar para atrás no mueve a los vecinos. Click: alterna con el último
// tiempo usado; click derecho: el siguiente tiempo (30 min, 1 h, 2 h, hasta
// apagarlo) y lo prende.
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

    readonly property bool lit: Services.Cafeina.activa
    readonly property font textFont: strong ? Theme.type.bodyStrong : Theme.type.body

    radius: height / 2
    padding: 0
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    implicitWidth: lit ? Theme.space.sm * 2 + glyph.width + Theme.space.xs + widest.implicitWidth : Theme.hitTarget
    implicitHeight: Theme.hitTarget
    objectName: "cafeina"
    onClicked: Services.Cafeina.alternar()
    onSecondaryClicked: Services.Cafeina.siguiente()

    Spring {
        id: glow

        token: Motion.snappy
        to: root.lit ? 1 : 0
        fade: true
    }

    // El resaltado del prendido.
    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: Theme.activeFill
        opacity: glow.value
    }
    Icon {
        id: glyph

        x: root.lit ? Theme.space.sm : (root.width - width) / 2
        y: (root.height - height) / 2
        name: "coffee"
        color: Theme.mix(Theme.text, Theme.accent, glow.value)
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
        opacity: glow.value
    }
}
