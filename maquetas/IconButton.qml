import QtQuick
import qs.motion
import qs.theme
import qs.ui

// Botón redondo con un ícono. Con `checked` queda lleno con el acento: así se
// ve un toggle prendido.
//
//     IconButton { icon: "apps"; checked: algo.on; onClicked: algo.on = !algo.on }
Pressable {
    id: root

    property string icon
    property bool checked: false

    width: Theme.hitTarget
    height: Theme.hitTarget
    radius: Theme.hitTarget / 2

    Spring {
        id: check
        token: Motion.snappy
        to: root.checked ? 1 : 0
        fade: true
    }

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: Theme.accent
        opacity: check.value
    }
    // Los dos colores del ícono se cruzan: nunca cambia de golpe.
    Icon {
        anchors.centerIn: parent
        name: root.icon
        opacity: 1 - check.value
    }
    Icon {
        anchors.centerIn: parent
        name: root.icon
        color: Theme.accentText
        opacity: check.value
    }
}
