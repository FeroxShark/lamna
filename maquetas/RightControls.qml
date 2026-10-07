import QtQuick
import qs.theme

// Volumen y apagado. El botón de apagado avisa con `power`: la pastilla
// que lo aloja abre el menú ahí mismo (qs.power).
Row {
    id: root

    required property FakeData fake

    signal power()

    spacing: Theme.space.xs

    VolumeControl {
        value: root.fake.volume
        onMoved: value => root.fake.volume = value
    }
    IconButton {
        icon: "power"
        objectName: "apagado"
        onClicked: root.power()
    }
}
