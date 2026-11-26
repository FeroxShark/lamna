import QtQuick
import qs.motion
import qs.theme

// The power menu view: three rows (shut down, restart, log out). It has no
// glass of its own: the pill of mockup A draws it, growing to the size of
// this, and it lives inside an item clipped to the glass, so the glass reveals
// it gradually. The rows are instantiated in advance: opening is moving springs.
//
// Keyboard (while the window has exclusive focus): arrows and Tab move the
// selection wrapping around, Enter runs, Esc closes. Click on a row runs it.
// The selection travels between rows with a spring.
Item {
    id: panel

    // Radius of the glass that contains it; the rows are concentric.
    property real radius: Theme.radius.xl
    readonly property int pad: Theme.space.sm
    readonly property int rowHeight: Theme.hitTarget + Theme.space.sm
    readonly property real rowRadius: Theme.innerRadius(radius, pad)
    readonly property int iconSize: Theme.space.xl
    readonly property real maxHeight: pad * 2 + Power.count * rowHeight
    readonly property bool animating: selY.running

    implicitHeight: maxHeight
    focus: true

    // Opening on this pill takes the keyboard (the launcher, in the same
    // window, requests it too when its turn comes).
    onEnabledChanged: {
        if (enabled)
            forceActiveFocus();
    }

    Keys.onPressed: event => {
        switch (event.key) {
        case Qt.Key_Down:
        case Qt.Key_Tab:
            Power.down();
            break;
        case Qt.Key_Up:
        case Qt.Key_Backtab:
            Power.up();
            break;
        case Qt.Key_Return:
        case Qt.Key_Enter:
            Power.activate(-1);
            break;
        case Qt.Key_Escape:
            Power.hide();
            break;
        default:
            return;
        }
        event.accepted = true;
    }

    // The selection travels between rows.
    Spring {
        id: selY
        objectName: "power.selection"
        token: Motion.snappy
        to: panel.pad + Power.selected * panel.rowHeight
    }

    // The chosen row: hover + press stacked, like a pressed Pressable.
    Item {
        x: panel.pad
        y: selY.running ? selY.value : Math.round(selY.value)
        width: parent.width - panel.pad * 2
        height: panel.rowHeight

        Rectangle {
            anchors.fill: parent
            radius: panel.rowRadius
            color: Theme.hoverTint
        }
        Rectangle {
            anchors.fill: parent
            radius: panel.rowRadius
            color: Theme.pressTint
        }
    }

    Repeater {
        model: Power.options

        PowerRow {
            id: row

            required property var modelData

            label: row.modelData.label
            icon: row.modelData.icon
            radius: panel.rowRadius
            pad: panel.pad
            iconSize: panel.iconSize
            x: panel.pad
            y: panel.pad + row.index * panel.rowHeight
            width: panel.width - panel.pad * 2
            height: panel.rowHeight
            onPicked: i => Power.activate(i)
        }
    }
}
