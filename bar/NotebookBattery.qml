import QtQuick
import qs.motion
import qs.theme
import qs.ui
import qs.services as Services

// The notebook battery (Services.LaptopBattery) next to the date, at rest
// and revealed (Ferox 2026-11-15, option C of four): a small battery with
// its fill and the percentage in the date tone, with the width reserved for
// "100 %".
//
// Tone: that of the date (`baseColor`); discharging at 20 % or less,
// Theme.warning, and at 5 % or less, Theme.critical; charging, the accent.
// Icon: the battery with its level; charging, the bolt; plugged without
// charging, the plug. Everything crossfades by spring.
//
// Click: the next power profile (LaptopBattery.cycleProfile). The time and
// the profile do not go here: they go in the tooltip that shows on mouse
// over (BarA, `nbTip`).
//
//     NotebookBattery { baseColor: clock.dateColor; onClicked: ... }
Pressable {
    id: root

    property color baseColor: Theme.textMuted
    // Gamer mode: same weight as the date.
    property bool strong: false

    readonly property var bp: Services.LaptopBattery
    readonly property bool low: !bp.plugged && bp.percent <= bp.lowAt
    readonly property bool crit: !bp.plugged && bp.percent <= bp.criticalAt
    readonly property bool plugged: bp.plugged && !bp.charging
    readonly property font textFont: strong ? Theme.type.bodyStrong : Theme.type.body

    radius: height / 2
    padding: 0
    implicitWidth: Theme.space.sm * 2 + glyph.width + Theme.space.xs + widest.implicitWidth
    implicitHeight: Theme.hitTarget
    onClicked: bp.cycleProfile()

    Spring {
        id: lowK
        token: Motion.smooth
        to: root.low ? 1 : 0
        fade: true
    }
    Spring {
        id: critK
        token: Motion.smooth
        to: root.crit ? 1 : 0
        fade: true
    }
    Spring {
        id: chargeK
        token: Motion.smooth
        to: root.bp.charging ? 1 : 0
        fade: true
    }
    Spring {
        id: plugK
        token: Motion.smooth
        to: root.plugged ? 1 : 0
        fade: true
    }
    Spring {
        id: fill
        token: Motion.smooth
        to: root.bp.level
    }
    readonly property color tone: Theme.mix(Theme.mix(Theme.mix(baseColor, Theme.warning, lowK.value), Theme.critical, critK.value), Theme.accent, chargeK.value)

    // Battery, bolt and plug, one on top of another: they crossfade.
    Item {
        id: glyph

        x: Theme.space.sm
        y: (root.height - height) / 2
        width: battery.width
        height: battery.height

        Icon {
            id: battery

            name: "battery"
            color: root.tone
            opacity: (1 - chargeK.value) * (1 - plugK.value)

            Rectangle {
                readonly property rect well: battery.batteryWell

                x: well.x
                y: well.y
                width: Math.max(well.height / 4, well.width * Math.max(0, Math.min(1, fill.value)))
                height: well.height
                radius: well.height / 4
                color: root.tone
            }
        }
        Icon {
            name: "bolt"
            color: root.tone
            opacity: chargeK.value
        }
        Icon {
            name: "plug"
            color: root.tone
            opacity: plugK.value * (1 - chargeK.value)
        }
    }
    // Reserves the width of the longest one.
    Text {
        id: widest

        visible: false
        text: "100 %"
        font: root.textFont
    }
    SwapText {
        x: glyph.x + glyph.width + Theme.space.xs
        y: (root.height - height) / 2
        width: implicitWidth
        height: implicitHeight
        text: `${root.bp.percent} %`
        font: root.textFont
        color: root.tone
    }
}
