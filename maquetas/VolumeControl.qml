import QtQuick
import qs.theme
import qs.ui

// Volumen: ícono, slider y el número. No guarda el valor: avisa con `moved`.
// Si el valor cambia desde afuera (la ruedita), el pulgar viaja hasta el lugar
// nuevo y el número lo acompaña.
//
//     VolumeControl { value: algo.volume; onMoved: v => algo.volume = v }
Row {
    id: root

    // De 0 a 1.
    property real value: 0

    signal moved(real value)

    spacing: Theme.space.xs

    Item {
        width: Theme.hitTarget
        height: Theme.hitTarget

        Icon {
            anchors.centerIn: parent
            name: "volume"
        }
    }
    Slider {
        id: slider

        width: Theme.space.xxl * 3
        value: root.value
        onMoved: v => root.moved(v)
    }
    Text {
        // Ancho reservado para el número más largo: no empuja a los vecinos.
        width: Math.ceil(widest.advanceWidth)
        height: Theme.hitTarget
        horizontalAlignment: Text.AlignRight
        verticalAlignment: Text.AlignVCenter
        text: Math.round(slider.shownValue * 100)
        font: Theme.type.label
        color: Theme.textMuted
        renderType: Theme.textRenderType

        TextMetrics {
            id: widest
            font: Theme.type.label
            text: "100"
        }
    }
}
