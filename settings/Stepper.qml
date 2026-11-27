import QtQuick
import qs.motion
import qs.theme
import qs.ui

// A number chosen by steps: − the value with its unit +. It doesn't store the
// value: it emits `stepped(dir)` and the owner writes it (the service knows the
// steps, Services.Settings.stepSetting).
//
//     Stepper { value: 30; unit: "min"; zeroText: "Never"; onStepped: d => ... }
//
// The text has a fixed width (tabular digits): changing the number pushes
// nobody. The new number enters with a short `snappy` fade.
Row {
    id: root

    property int value: 0
    property string unit
    // What reads at 0 instead of "0 unit" (locking: "Never").
    property string zeroText
    property bool atMin: false
    property bool atMax: false
    signal stepped(int dir)

    spacing: Theme.space.xs

    Spring {
        id: pulse
        token: Motion.snappy
        to: 1
        fade: true
    }
    onValueChanged: pulse.jump(Theme.mutedOpacity)

    StepButton {
        symbol: "remove"
        enabled: !root.atMin
        onClicked: root.stepped(-1)
    }
    Text {
        anchors.verticalCenter: parent.verticalCenter
        width: Theme.hitTarget * 2
        horizontalAlignment: Text.AlignHCenter
        text: root.value === 0 && root.zeroText !== "" ? root.zeroText : `${root.value} ${root.unit}`
        font: Theme.type.body
        color: Theme.text
        renderType: Theme.textRenderType
        opacity: Math.max(0, Math.min(1, pulse.value))
    }
    StepButton {
        symbol: "add"
        enabled: !root.atMax
        onClicked: root.stepped(1)
    }

    component StepButton: Pressable {
        id: b

        property string symbol

        width: Theme.hitTarget
        height: Theme.hitTarget
        radius: width / 2
        padding: 0
        opacity: enabled ? 1 : Theme.mutedOpacity

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: Theme.tile
        }
        SymbolIcon {
            anchors.centerIn: parent
            name: b.symbol
            size: Theme.space.lg + Theme.space.xs
            color: b.enabled ? Theme.text : Theme.textDisabled
        }
    }
}
