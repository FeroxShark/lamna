import QtQuick
import QtQuick.Shapes
import qs.theme
import qs.motion

// The red glass tab that drops from the pill with the crossed-out
// microphone (mute/). It is born inside the pill: `progress` 0 leaves it
// entirely above the bottom edge (the container clips there), 1 leaves it
// hanging; with a bouncy spring it overshoots 1 and comes back. It is the
// only delight at a time (SMOOTHNESS §3). It lives in the pill window to
// receive its blur.
//
// A single stroke: concave fillets that stick it to the pill and rounded
// bottom corners, so the glass is not doubled where they meet. Measures:
// `Theme.muteDrop*`. The icon is the one of the mockups, centered in what
// sticks out.
//
//     Droplet { progress: drop.value }
Item {
    id: root

    property real progress: 0

    readonly property real cx: width / 2
    readonly property real hw: Theme.muteDropWidth / 2
    readonly property real depth: Theme.muteDropDepth
    readonly property real r: Theme.muteDropRadius
    readonly property real f: Theme.muteDropFillet
    // The shape reaches 12 px above the edge so that the bounce leaves
    // no gap with the pill; the clip cuts it at the edge.
    readonly property real overlap: -12
    readonly property real shift: (progress - 1) * depth
    readonly property real content: Math.max(0, Math.min(1, (progress - Motion.dropContentFrom) / Motion.dropContentSpan))

    clip: true

    Shape {
        y: root.shift
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: Theme.alpha(Theme.mix(Theme.surface, Theme.critical, Theme.muteDropTint), Theme.muteDropAlpha)
            strokeColor: Theme.criticalOutline
            strokeWidth: Theme.outlineWidth
            joinStyle: ShapePath.RoundJoin
            startX: root.cx - root.hw - root.f
            startY: root.overlap
            PathLine { x: root.cx - root.hw - root.f; y: 0 }
            PathQuad { x: root.cx - root.hw; y: root.f; controlX: root.cx - root.hw; controlY: 0 }
            PathLine { x: root.cx - root.hw; y: root.depth - root.r }
            PathArc { x: root.cx - root.hw + root.r; y: root.depth; radiusX: root.r; radiusY: root.r; direction: PathArc.Counterclockwise }
            PathLine { x: root.cx + root.hw - root.r; y: root.depth }
            PathArc { x: root.cx + root.hw; y: root.depth - root.r; radiusX: root.r; radiusY: root.r; direction: PathArc.Counterclockwise }
            PathLine { x: root.cx + root.hw; y: root.f }
            PathQuad { x: root.cx + root.hw + root.f; y: 0; controlX: root.cx + root.hw; controlY: 0 }
            PathLine { x: root.cx + root.hw + root.f; y: root.overlap }
        }
    }

    // The crossed-out microphone, centered in the part that sticks out below
    // the pill.
    Item {
        id: glyph
        readonly property real size: icon.box * Theme.muteDropIconScale
        x: root.cx - size / 2
        y: root.shift + (root.depth - size) / 2 + 1
        width: size
        height: size
        opacity: root.content
        Icon {
            id: icon
            name: "micOff"
            color: Theme.text
            scale: Theme.muteDropIconScale
            transformOrigin: Item.TopLeft
        }
    }
}
