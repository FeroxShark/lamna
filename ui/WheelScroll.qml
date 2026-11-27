import QtQuick
import qs.motion

// The wheel over a Flickable: each notch moves Motion.wheelStep px (about three
// rows) with its own `snappy` spring, instead of Qt's flick, which with the raw
// wheel (±120 per notch, ~/.config/smooth-scroll/rueda-cruda.conf) advances
// very little. Consecutive notches add to the destination without losing
// speed; the touchpad (pixelDelta) goes 1:1, no spring (§3.6).
//
//     Flickable { id: list; ...; WheelScroll { flickable: list } }
//
// Can go inside the Flickable or in an ancestor; in an ancestor, the Flickable
// has to ignore the wheel (`interactive: false`), otherwise it takes it first.
// With nowhere to go (everything fits) it lets it through.
WheelHandler {
    id: root

    property Flickable flickable: null

    readonly property real top: flickable ? flickable.originY - flickable.topMargin : 0
    readonly property real bottom: flickable ? Math.max(top, flickable.originY + flickable.contentHeight + flickable.bottomMargin - flickable.height) : 0
    readonly property bool scrollable: bottom > top

    target: null
    enabled: flickable !== null && scrollable
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad

    function clamp(y: real): real {
        return Math.max(top, Math.min(bottom, y));
    }

    // A handler has no default property: the spring goes in its own.
    // It follows contentY also on arrival (and with reducedMotion, which jumps).
    readonly property Spring spring: Spring {
        token: Motion.snappy
        precision: 0.5
        onValueChanged: {
            if (root.flickable)
                root.flickable.contentY = value;
        }
    }

    onWheel: event => {
        const f = root.flickable;
        const spring = root.spring;
        if (event.pixelDelta.y !== 0) {
            spring.to = root.clamp(f.contentY - event.pixelDelta.y);
            spring.jump(spring.to);
            f.contentY = spring.to;
            return;
        }
        if (event.angleDelta.y === 0) {
            event.accepted = false;
            return;
        }
        // From where it was heading (in a row), or from where it is.
        const from = spring.running ? spring.to : f.contentY;
        if (!spring.running)
            spring.jump(f.contentY);
        spring.to = root.clamp(from - event.angleDelta.y / 120 * Motion.wheelStep);
    }
}
