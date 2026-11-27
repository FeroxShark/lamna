import QtQuick
import qs.motion
import qs.theme
import qs.ui
import qs.services as Services

// Caffeine mode (Services.Caffeine) in the pill (Ferox 2026-11-19): a button
// with the cup, next to the right controls. Off, just the cup (visible when
// the pill is revealed); on, highlighted (accent fill) with the cup in the
// accent and the time left ("47 min", "1 h 20", "∞"), also at rest. The
// width is reserved for the longest text, so counting down does not move the
// neighbors. Click: toggles with the last used time; right click: the next
// time (30 min, 1 h, 2 h, until turned off) and turns it on.
//
//     CaffeineChip { baseColor: clock.dateColor }
Pressable {
    id: root

    property color baseColor: Theme.textMuted
    // Gamer mode: same weight as the date.
    property bool strong: false

    // Time left; when turning off, the last value stays while the chip closes.
    readonly property string now: Services.Caffeine.label()
    property string label: now
    onNowChanged: if (now !== "")
        label = now

    readonly property bool lit: Services.Caffeine.active
    readonly property font textFont: strong ? Theme.type.bodyStrong : Theme.type.body

    radius: height / 2
    padding: 0
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    implicitWidth: lit ? Theme.space.sm * 2 + glyph.width + Theme.space.xs + widest.implicitWidth : Theme.hitTarget
    implicitHeight: Theme.hitTarget
    objectName: "caffeine"
    onClicked: Services.Caffeine.toggle()
    onSecondaryClicked: Services.Caffeine.next()

    Spring {
        id: glow

        token: Motion.snappy
        to: root.lit ? 1 : 0
        fade: true
    }

    // The highlight when on.
    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: Theme.activeFill
        opacity: glow.value
    }
    Icon {
        id: glyph

        x: root.lit ? Theme.space.sm : (root.width - width) / 2
        y: (root.height - height) / 2
        name: "coffee"
        color: Theme.mix(Theme.text, Theme.accent, glow.value)
    }
    // Reserves the width of the longest one.
    Text {
        id: widest

        visible: false
        text: "8 h 59"
        font: root.textFont
    }
    SwapText {
        x: glyph.x + glyph.width + Theme.space.xs
        y: (root.height - height) / 2
        width: implicitWidth
        height: implicitHeight
        text: root.label
        font: root.textFont
        color: root.baseColor
        opacity: glow.value
    }
}
