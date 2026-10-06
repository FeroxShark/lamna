import QtQuick
import qs.theme

// Workspaces y el toggle de apps en segundo plano.
Row {
    id: root

    required property FakeData fake

    spacing: Theme.space.xs

    Workspaces {
        count: root.fake.workspaceCount
        current: root.fake.workspace
        onPicked: index => root.fake.workspace = index
    }
    IconButton {
        icon: "apps"
        checked: root.fake.backgroundApps
        onClicked: root.fake.backgroundApps = !root.fake.backgroundApps
    }
}
