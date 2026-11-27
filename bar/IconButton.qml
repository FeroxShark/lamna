import QtQuick
import qs.motion
import qs.theme
import qs.ui

// Round button with an icon. With `checked` it is filled with the accent: that
// is how an enabled toggle looks.
//
//     IconButton { icon: "apps"; checked: foo.on; onClicked: foo.on = !foo.on }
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
    // The two icon colors crossfade: it never changes abruptly.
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
