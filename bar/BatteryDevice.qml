import QtQuick
import qs.i18n
import QtQuick.Shapes
import qs.motion
import qs.theme
import qs.services as Services

// A peripheral in the "battery" piece (BatteryChip): the icon of its kind
// inside a ring that fills with the level, and beside it the percentage in
// tabular digits, with the width reserved for "100 %". The level reads
// twice: the arc and the number. Color: normal text; under
// `Services.Batteries.low`, Theme.warning; charging, the accent. View only:
// the data comes from Services.Batteries.
//
//     BatteryDevice { dev: Services.Batteries.devices[0]; shown: true }
//
// Off (`dev.off`, Ferox 2026-11-11): dimmed (Theme.mutedOpacity), in
// Theme.textMuted, with the last reading. With the mouse over it, the
// percentage crosses to the hours of use until the next charge (`dev.hours`,
// the estimate of the battery widget): "~45m", "~8h", "~3d", or "now"; it
// fits in the same reserved width, so it pushes nobody.
//
// `shown` is the owner's fade (born at 0 and rises with a spring; the owner
// lowers it to fold it). No tooltip: the project does not have that
// mechanism.
Item {
    id: root

    // { name, kind, level (0..1), charging }, or null.
    property var dev: null
    // The owner sets it to true to bring it in, to false to fold it.
    property bool shown: false

    readonly property real level: dev ? Math.max(0, Math.min(1, dev.level)) : 0
    readonly property bool off: !!(dev && dev.off)
    readonly property color tone: !dev || off ? Theme.textMuted : dev.charging ? Theme.accent : level <= Services.Batteries.low ? Theme.warning : Theme.text
    readonly property string kind: dev ? dev.kind : "other"
    // The icon of each kind ("other" uses the battery).
    readonly property string iconName: kind === "mouse" ? "mouse" : kind === "headset" ? "headset" : kind === "keyboard" ? "keyboard" : kind === "gamepad" ? "gamepad" : kind === "phone" ? "phone" : "battery"

    readonly property real ring: Theme.hitTarget - Theme.space.sm
    // All the space it takes (the owner uses it to place the neighbors).
    readonly property real devWidth: ring + Theme.space.xs + widest.implicitWidth

    implicitWidth: devWidth
    implicitHeight: Theme.hitTarget
    opacity: fade.value * dim.value
    visible: fade.value > 0.01

    Spring {
        id: fade
        token: root.shown ? Motion.smooth : Motion.smoothExit
        to: root.shown ? 1 : 0
        fade: true
    }
    Spring {
        id: dim
        token: Motion.smooth
        to: root.off ? Theme.mutedOpacity : 1
        fade: true
    }
    // Hours until the next charge, short (fits in "100 %").
    readonly property string remaining: {
        const h = dev ? dev.hours : -1;
        if (typeof h !== "number" || h < 0)
            return "";
        if (h <= 0)
            return I18n.trc("battery", "now");
        if (h < 1)
            return `~${Math.max(5, Math.round(h * 12) * 5)}m`;
        if (h < 24)
            return `~${Math.round(h)}h`;
        return h >= 99 * 24 ? "~99d" : `~${Math.round(h / 24)}d`;
    }
    HoverHandler {
        id: hover
    }
    Spring {
        id: fill
        token: Motion.smooth
        to: root.level
    }

    Shape {
        id: gauge

        readonly property real r: (root.ring - Theme.focusWidth) / 2

        x: 0
        y: (root.height - root.ring) / 2
        width: root.ring
        height: root.ring
        preferredRendererType: Shape.CurveRenderer

        // The track: the whole ring, barely visible.
        ShapePath {
            strokeColor: Theme.track
            strokeWidth: Theme.focusWidth
            fillColor: "transparent"

            PathAngleArc {
                centerX: root.ring / 2
                centerY: root.ring / 2
                radiusX: gauge.r
                radiusY: gauge.r
                startAngle: -90
                sweepAngle: 359.9
            }
        }
        // The level: starts at the top and turns clockwise.
        ShapePath {
            strokeColor: root.tone
            strokeWidth: Theme.focusWidth
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap

            PathAngleArc {
                centerX: root.ring / 2
                centerY: root.ring / 2
                radiusX: gauge.r
                radiusY: gauge.r
                startAngle: -90
                sweepAngle: Math.max(0.1, 359.9 * fill.value)
            }
        }
    }
    Icon {
        x: (root.ring - width) / 2
        y: (root.height - height) / 2
        name: root.iconName
        color: root.tone
    }
    // Reserves the width of the longest one.
    Text {
        id: widest

        visible: false
        text: "100 %"
        font: Theme.type.label
    }
    SwapText {
        x: root.ring + Theme.space.xs
        y: (root.height - height) / 2
        width: implicitWidth
        height: implicitHeight
        text: !root.dev ? "–" : hover.hovered && root.remaining !== "" ? root.remaining : `${Math.round(root.level * 100)} %`
        font: Theme.type.label
        color: root.tone
    }
}
