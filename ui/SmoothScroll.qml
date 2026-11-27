pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import qs.motion
import qs.theme
import qs.services as Services

// Scroll of a list (Flickable) like liquidglassdesign.com's:
//
//  - The wheel does not move the content: it moves a TARGET (±Motion.wheelStep
//    per notch, clamped to the range) and the position approaches it each
//    frame, `pos += (target - pos) * (1 - exp(-scrollLerp * 60 * dt))`: same
//    inertia at 60 as at 200 Hz. Within scrollSnap px it snaps and the loop
//    stops: with the list still nothing runs.
//  - The touchpad (pixelDelta) follows the finger 1:1, no smoothing.
//  - Keyboard and everything programmatic goes through the same target:
//    `scrollTo` and `reveal` (also called automatically when the focused
//    control is out of view).
//  - The edges fade to transparent (gradient mask, not to a color: there is
//    glass underneath) only on the side with hidden content, and the fade
//    grows with the distance from the limit, without jumps. No scrollbar.
//  - With reducedMotion or gamer mode, scrolling is direct and unmasked.
//
//     Flickable { id: list; ... }
//     SmoothScroll { flickable: list; anchors.fill: parent }
//
// Goes in the Flickable or in an ancestor with the area where the wheel is
// wanted; in an ancestor the Flickable needs `interactive: false`. With
// nowhere to go (everything fits) it lets the wheel through.
Item {
    id: root

    property Flickable flickable: null
    // Height of the top and bottom fade.
    property real fadeTop: Theme.space.xl
    property real fadeBottom: Theme.space.xl * 2
    property bool fade: true

    readonly property real minY: flickable ? flickable.originY - flickable.topMargin : 0
    readonly property real maxY: flickable ? Math.max(minY, flickable.originY + flickable.contentHeight + flickable.bottomMargin - flickable.height) : 0
    readonly property bool scrollable: maxY > minY
    readonly property bool direct: Motion.reducedMotion || Services.Gamer.active
    readonly property bool fading: fade && !Services.Gamer.active && scrollable && flickable !== null
    readonly property bool animating: ticker.running

    // Where the list is going. At rest it is where it is.
    property real target: 0

    function clamp(y: real): real {
        return Math.max(minY, Math.min(maxY, y));
    }

    // Takes the list to `y` (clamped), smoothly or directly.
    function scrollTo(y: real) {
        if (!flickable)
            return;
        if (!ticker.running)
            target = flickable.contentY;
        target = clamp(y);
        if (direct) {
            _stop();
            flickable.contentY = target;
        } else {
            _wake();
        }
    }

    // The minimum for `item` (inside the list) to be fully visible, outside
    // the fades.
    function reveal(item: Item) {
        const f = root.flickable;
        if (!f || !item)
            return;
        let inside = false;
        for (let p = item; p; p = p.parent) {
            if (p === f.contentItem) {
                inside = true;
                break;
            }
        }
        if (!inside)
            return;
        const y = f.contentItem.mapFromItem(item, 0, 0).y;
        const h = item.height;
        const from = ticker.running ? target : f.contentY;
        const lo = y - fadeTop;
        const hi = y + h + fadeBottom - f.height;
        if (lo < from)
            scrollTo(lo);
        else if (hi > from)
            scrollTo(hi);
    }

    function _wake() {
        if (!ticker.running && Math.abs(target - flickable.contentY) > Motion.scrollSnap) {
            ticker.running = true;
            Motion.activeSprings += 1;
        }
    }
    function _stop() {
        if (ticker.running) {
            ticker.running = false;
            Motion.activeSprings -= 1;
        }
    }
    Component.onDestruction: _stop()

    FrameAnimation {
        id: ticker

        onTriggered: {
            const f = root.flickable;
            if (!f || root.direct) {
                root._stop();
                return;
            }
            root.target = root.clamp(root.target);
            const dt = Math.min(frameTime, Motion.maxFrameTime) * Motion.timeScale;
            const k = 1 - Math.exp(-Motion.scrollLerp * 60 * dt);
            const remaining = root.target - f.contentY;
            if (Math.abs(remaining) <= Motion.scrollSnap) {
                f.contentY = root.target;
                root._stop();
            } else {
                f.contentY += remaining * k;
            }
        }
    }

    WheelHandler {
        target: null
        enabled: root.flickable !== null && root.scrollable
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad

        onWheel: event => {
            const f = root.flickable;
            if (event.pixelDelta.y !== 0) {
                // With the finger, no smoothing.
                root._stop();
                root.target = root.clamp(f.contentY - event.pixelDelta.y);
                f.contentY = root.target;
                return;
            }
            if (event.angleDelta.y === 0) {
                event.accepted = false;
                return;
            }
            const from = ticker.running ? root.target : f.contentY;
            root.scrollTo(from - event.angleDelta.y / 120 * Motion.wheelStep);
        }
    }

    // Tab (or whatever) to a control that is out of view.
    readonly property Item focused: root.Window.window?.activeFocusItem ?? null
    onFocusedChanged: reveal(focused)

    // --- Edge fade ----------------------------------------------------------

    readonly property real y0: flickable ? flickable.contentY : 0
    readonly property real topAmt: fading ? Math.max(0, Math.min(1, (y0 - minY) / Math.max(1, fadeTop))) : 0
    readonly property real bottomAmt: fading ? Math.max(0, Math.min(1, (maxY - y0) / Math.max(1, fadeBottom))) : 0
    readonly property real h: flickable ? Math.max(1, flickable.height) : 1

    // The mask: opaque in the middle, transparent toward the ends, and only on
    // the side with hidden content.
    Item {
        id: mask

        visible: false
        width: root.flickable ? root.flickable.width : 0
        height: root.flickable ? root.flickable.height : 0
        layer.enabled: root.fading

        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop {
                    position: 0
                    color: Qt.rgba(0, 0, 0, 1 - root.topAmt)
                }
                GradientStop {
                    position: Math.min(0.5, root.fadeTop / root.h)
                    color: "black"
                }
                GradientStop {
                    position: Math.max(0.5, 1 - root.fadeBottom / root.h)
                    color: "black"
                }
                GradientStop {
                    position: 1
                    color: Qt.rgba(0, 0, 0, 1 - root.bottomAmt)
                }
            }
        }
    }

    Component {
        id: effect

        MultiEffect {
            maskEnabled: true
            maskSource: mask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }
    }

    Binding {
        target: root.flickable ? root.flickable.layer : null
        property: "enabled"
        value: root.fading
        when: root.flickable !== null
    }
    Binding {
        target: root.flickable ? root.flickable.layer : null
        property: "effect"
        value: effect
        when: root.flickable !== null && root.fading
    }
}
