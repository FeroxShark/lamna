import QtQuick
import qs.theme
import qs.services as Services

// Workspaces (reales, los del monitor `output`) y el toggle de apps en
// segundo plano.
Row {
    id: root

    required property FakeData fake
    // Nombre de la salida cuyos workspaces se muestran (screen.name).
    required property string output

    spacing: Theme.space.xs

    Workspaces {
        items: Services.Workspaces.of(root.output).shown
        current: Services.Workspaces.of(root.output).active
        onPicked: id => Services.Workspaces.goTo(id)
    }
    IconButton {
        icon: "apps"
        checked: root.fake.backgroundApps
        onClicked: root.fake.backgroundApps = !root.fake.backgroundApps
    }
}
