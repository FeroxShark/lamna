import QtQuick
import qs.theme
import qs.services as Services

// Workspaces (real, those of the `output` monitor) and the background
// apps toggle.
Row {
    id: root

    required property FakeData fake
    // Name of the output whose workspaces are shown (screen.name).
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
