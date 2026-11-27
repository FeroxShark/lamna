import QtQuick
import qs.motion
import qs.theme
import qs.ui
import qs.services as Services

// The "battery" piece of the revealed pill (BarA): every battery powered
// peripheral (Services.Batteries.devices), each one a BatteryDevice (icon of
// its kind, ring with the level and the percentage). Up to `maxInline` (2)
// go inline; with more, a "…" button (click area Theme.hitTarget, Pressable)
// extends them all inline and another click folds them. When the pill stops
// being revealed (`open`), it folds by itself.
//
// Motion (SMOOTHNESS §3, §5): the own width (`implicitWidth`) is the target
// one and BarA follows it with its spring `batW`: the glass uncovers what is
// there. Inside, the "…" moves with a spring and the incoming ones are born
// from it; when folding they return to it. No per frame relayout: everything
// is `x` and `opacity`. The slots have the same size (a device with "100 %"
// reserved), so a changing number moves nobody.
//
// `growLeft`: the piece is left of the time; the still edge is the right one
// and the list is built from there (the first next to the time).
Item {
    id: root

    // The pill is revealed: when it stops being so, it folds.
    property bool open: true
    property bool growLeft: false
    // How many go inline without extending.
    readonly property int maxInline: 2

    readonly property var devices: Services.Batteries.devices
    readonly property int count: devices.length
    readonly property bool overflow: count > maxInline
    property bool expanded: false
    // Really extended: there has to be something to extend.
    readonly property bool wide: expanded && overflow

    // One device slot, and its distance to the next.
    readonly property real devW: probe.devWidth
    readonly property real gap: Theme.space.md
    readonly property real lead: (Theme.hitTarget - probe.ring) / 2
    readonly property int slots: wide ? count : Math.min(count, maxInline)

    // From the still edge to the end of slot k (counting k slots).
    function endOf(k: int): real {
        return lead + k * (devW + gap) - gap;
    }
    function slotAt(i: int): real {
        return lead + i * (devW + gap);
    }
    // Where the "…" ends up (its near edge) with k slots.
    function dotsFor(k: int): real {
        return endOf(k) + Theme.space.xs;
    }
    // The near edge of something of width `w` that is `off` away from the
    // still edge.
    function place(off: real, w: real): real {
        return growLeft ? implicitWidth - off - w : off;
    }

    // Some spring in here is moving (BarA adds it to `extraAnimating`).
    readonly property bool animating: expand.running || dotsSlide.running || dotsFade.running || dotsOn.running

    // The far end has the same air as the still one (`lead`): at the tip of
    // the pill, the ring ends up as far from the edge as from top and bottom
    // (Ferox 2026-11-15).
    implicitWidth: overflow ? dotsFor(slots) + Theme.hitTarget : count > 0 ? endOf(slots) + lead : lead
    implicitHeight: Theme.hitTarget

    onOpenChanged: {
        if (!open)
            expanded = false;
    }
    onOverflowChanged: {
        if (!overflow)
            expanded = false;
    }

    // To measure a slot without depending on there being devices.
    BatteryDevice {
        id: probe

        visible: false
        width: 0
        height: 0
    }

    // 0 = folded, 1 = extended: what moves the ones born from the "…".
    Spring {
        id: expand
        token: root.wide ? Motion.smooth : Motion.smoothExit
        to: root.wide ? 1 : 0
    }
    Spring {
        id: dotsSlide
        token: Motion.smooth
        to: root.dotsFor(root.slots)
        precision: 0.05
    }
    Spring {
        id: dotsFade
        token: Motion.smooth
        to: root.overflow ? 1 : 0
        fade: true
    }
    Spring {
        id: dotsOn
        token: Motion.snappy
        to: root.wide ? 1 : 0
        fade: true
    }

    Repeater {
        model: root.count

        BatteryDevice {
            id: entry

            required property int index
            readonly property bool inline: index < root.maxInline
            // Born at 0 and rises: no device appears abruptly.
            property bool born: false
            // The inner ones, still in their slot; the extended ones are
            // born from the "…" and travel to theirs.
            readonly property real from: root.dotsFor(root.maxInline)
            readonly property real off: inline ? root.slotAt(index) : from + (root.slotAt(index) - from) * expand.value

            dev: root.devices[index] ?? null
            shown: born && (inline || root.wide)
            x: Math.round(root.place(off, width))
            y: Math.round((root.height - height) / 2)
            width: implicitWidth
            height: implicitHeight
            Component.onCompleted: Qt.callLater(() => entry.born = true)
        }
    }

    Pressable {
        id: more

        objectName: "battery.more"
        visible: dotsFade.value > 0.01
        opacity: dotsFade.value
        x: Math.round(root.place(dotsSlide.value, width))
        y: Math.round((root.height - height) / 2)
        width: Theme.hitTarget
        height: Theme.hitTarget
        radius: Theme.hitTarget / 2
        onClicked: root.expanded = !root.expanded

        // Three dots: the color goes from dim to text when it is extended.
        Row {
            anchors.centerIn: parent
            spacing: Theme.space.xs - 1

            Repeater {
                model: 3

                Rectangle {
                    width: Theme.space.xs - 1
                    height: width
                    radius: width / 2
                    color: Theme.mix(Theme.textMuted, Theme.text, dotsOn.value)
                }
            }
        }
    }
}
