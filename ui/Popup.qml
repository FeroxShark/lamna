import QtQuick
import Quickshell
import qs.debug
import qs.motion
import qs.theme

// Glass that is born from an item and goes back into it (SMOOTHNESS §3.2 and
// §3.4).
//
//     Popup {
//         id: menu
//         origin: button
//         Column { ... }
//     }
//     Pressable { id: button; onClicked: menu.toggle() }
//
// It lives in the same window as its origin, as a child of an item covering
// the area where it may appear; the window leaves that room and adds `region`
// to its input mask. It is always instantiated and in the scene (closed means
// opacity 0), so opening is just moving a spring: `open` can change on any
// frame and the animation redirects without jumps. While closing it no longer
// receives input.
Item {
    id: root

    // Item it is born from. Must be in the same window.
    required property Item origin
    property bool open: false
    // Side of the origin it comes out of: Qt.BottomEdge, TopEdge, LeftEdge or RightEdge.
    property int edge: Qt.BottomEdge
    // Gap to the origin and to the parent's edges.
    property real gap: Theme.space.sm
    property real padding: Theme.space.md
    property color material: Theme.material.thick
    property real radius: Theme.radius.lg
    // How much of the gamer mode solid (0..1): its Surface's `solid`.
    property real solid: 0
    // Enter and exit springs.
    property SpringToken token: Motion.smooth
    property SpringToken exitToken: Motion.smoothExit

    // 0 = closed, 1 = open.
    readonly property real progress: reveal.value
    readonly property bool animating: reveal.running
    // For the window mask: empty while closed.
    readonly property Region region: Region {
        item: root.open ? root : null
    }

    default property alias content: holder.data

    function toggle() {
        open = !open;
    }

    // Recomputes where the origin is. Called on its own on open and when the
    // origin changes size or position inside its parent.
    function place() {
        if (!origin || !parent)
            return;
        const t0 = Debug.mark();
        const p = origin.mapToItem(parent, 0, 0);
        _left = p.x;
        _top = p.y;
        Debug.elapsed("Popup.place", t0, objectName); // i18n: no
    }

    function _follow() {
        if (open || animating)
            place();
    }

    // The origin's corner, in parent coordinates.
    property real _left: 0
    property real _top: 0
    readonly property real _centerX: _left + (origin?.width ?? 0) / 2
    readonly property real _centerY: _top + (origin?.height ?? 0) / 2
    readonly property bool _vertical: edge === Qt.TopEdge || edge === Qt.BottomEdge
    // +1 if it moves away from the origin downward or to the right.
    readonly property int _direction: edge === Qt.BottomEdge || edge === Qt.RightEdge ? 1 : -1

    function _fit(pos: real, size: real, available: real): real {
        return Math.round(Math.max(gap, Math.min(pos, available - size - gap)));
    }

    implicitWidth: holder.childrenRect.width + padding * 2
    implicitHeight: holder.childrenRect.height + padding * 2
    width: implicitWidth
    height: implicitHeight

    // Final position, pixel aligned. The entrance travel is separate, in
    // `transform`.
    x: {
        if (_vertical)
            return _fit(_centerX - width / 2, width, parent?.width ?? 0);
        return Math.round(edge === Qt.RightEdge ? _left + (origin?.width ?? 0) + gap : _left - gap - width);
    }
    y: {
        if (!_vertical)
            return _fit(_centerY - height / 2, height, parent?.height ?? 0);
        return Math.round(edge === Qt.BottomEdge ? _top + (origin?.height ?? 0) + gap : _top - gap - height);
    }

    opacity: Math.max(0, Math.min(1, progress))
    enabled: open

    transform: [
        // Grows from the center of the origin.
        Scale {
            origin.x: root._centerX - root.x
            origin.y: root._centerY - root.y
            xScale: Motion.scaleAt(root.progress)
            yScale: xScale
        },
        // And starts shifted toward it.
        Translate {
            x: root._vertical ? 0 : -root._direction * Motion.offsetAt(root.progress)
            y: root._vertical ? -root._direction * Motion.offsetAt(root.progress) : 0
        }
    ]

    onOpenChanged: {
        if (open)
            place();
    }
    onParentChanged: place()
    Component.onCompleted: place()

    Connections {
        target: root.origin

        // Closed and still it is not visible: no recompute on every frame the
        // origin moves (on open, `onOpenChanged` already places it).
        function onXChanged() { root._follow(); }
        function onYChanged() { root._follow(); }
        function onWidthChanged() { root._follow(); }
        function onHeightChanged() { root._follow(); }
    }

    Spring {
        id: reveal
        objectName: root.objectName ? `Popup ${root.objectName}` : "Popup"
        token: root.open ? root.token : root.exitToken
        to: root.open ? 1 : 0
        fade: true
    }

    Surface {
        anchors.fill: parent
        material: root.material
        radius: root.radius
        solid: root.solid

        Item {
            id: holder

            x: root.padding
            y: root.padding
            width: root.width - root.padding * 2
            height: root.height - root.padding * 2
        }
    }
}
