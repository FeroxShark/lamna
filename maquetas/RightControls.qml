import QtQuick
import qs.theme
import qs.services as Services

// Volumen y apagado. El volumen es el real (services/Audio): el slider lo
// pide y el valor vuelve del nodo. El botón de apagado avisa con `power`: la
// pastilla que lo aloja abre el menú ahí mismo (qs.power). El click derecho
// sobre el control de volumen avisa con `outputs`: la pastilla abre el
// selector de salida. El click en el parlante silencia o devuelve el sistema.
Row {
    id: root

    // El slider del volumen, para anclarle el selector de salida.
    readonly property alias slider: volume.sliderItem
    // El resalte del aviso de volumen (ver VolumeControl).
    property real volumeHighlight: 0

    signal power()
    signal outputs()

    spacing: Theme.space.xs

    VolumeControl {
        id: volume

        value: Services.Audio.volume
        max: Services.Audio.volumeMax
        muted: Services.Audio.muted
        highlight: root.volumeHighlight
        onMoved: value => Services.Audio.setVolume(value)
        onSecondary: root.outputs()
        onMute: Services.Audio.toggleMuted()
    }
    IconButton {
        icon: "power"
        objectName: "apagado"
        onClicked: root.power()
    }
}
