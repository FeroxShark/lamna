import QtQuick
import qs.theme

// Volumen y apagado. El botón de apagado todavía no hace nada.
Row {
    id: root

    required property FakeData fake

    spacing: Theme.space.xs

    VolumeControl {
        value: root.fake.volume
        onMoved: value => root.fake.volume = value
    }
    IconButton {
        icon: "power"
    }
}
