import QtQuick
import qs.theme
import qs.ui

// Volumen: ícono, slider y el número. No guarda el valor: avisa con `moved`.
// Si el valor cambia desde afuera (la ruedita), el pulgar viaja hasta el lugar
// nuevo y el número lo acompaña. Click derecho sobre el slider avisa con
// `secondary`: la pastilla abre ahí el selector de salida (OutputPicker),
// anclado a `sliderItem`.
//
//     VolumeControl { value: algo.volume; onMoved: v => algo.volume = v }
Row {
    id: root

    // De 0 a 1.
    property real value: 0
    // El slider, para anclarle un popup.
    readonly property alias sliderItem: slider

    signal moved(real value)
    signal secondary()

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

        // El slider solo toma el botón izquierdo: el derecho pasa a esta
        // capa, que está encima.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.RightButton
            onClicked: root.secondary()
        }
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
