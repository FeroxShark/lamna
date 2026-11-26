import QtQuick
import qs.motion
import qs.theme
import qs.ui

// Un interruptor de sí o no. No guarda el estado: avisa con `toggled` y el
// dueño lo escribe (el cambio es optimista en el servicio).
//
//     Interruptor { checked: algo.on; onToggled: on => algo.set(on) }
//
// La perilla viaja con `snappy` y el riel se llena con el acento en un
// cruce: interrumpido a mitad, vuelve desde donde está.
Pressable {
    id: root

    property bool checked: false
    signal toggled(bool on)

    readonly property int trackW: Theme.space.xxl + Theme.space.sm
    readonly property int trackH: Theme.space.xl
    readonly property int knob: trackH - Theme.space.xs * 2

    width: trackW
    height: trackH
    radius: trackH / 2
    padding: 0
    onClicked: toggled(!checked)

    Spring {
        id: on
        token: Motion.snappy
        to: root.checked ? 1 : 0
    }

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: Theme.track
    }
    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: Theme.accent
        opacity: Math.max(0, Math.min(1, on.value))
    }
    // La perilla: blanca sobre el riel apagado, del color del texto sobre
    // el acento prendida; los dos colores se cruzan.
    Item {
        x: Theme.space.xs + (root.trackW - root.knob - Theme.space.xs * 2) * on.value
        y: Theme.space.xs
        width: root.knob
        height: root.knob

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: Theme.text
            opacity: 1 - Math.max(0, Math.min(1, on.value))
        }
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: Theme.accentText
            opacity: Math.max(0, Math.min(1, on.value))
        }
    }
}
