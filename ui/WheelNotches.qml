import QtQuick
import qs.motion

// The wheel in whole steps (volume, calendar month): each notch is exactly one
// step, whether it arrives raw (±120 in one event) or in small inertial pieces
// from smooth-scroll (many small events adding up to about 120). The bar is a
// layer-shell, not Hyprland's `activewindow`, so rueda-cruda.conf does not
// reach it and it gets the pieces.
//
// Rule: angleDelta is accumulated and notches are counted, never events. The
// step fires on crossing half a notch (feedback on the first piece that gets
// there) and the next ones every further 120. The accumulator resets on a
// direction change or after Motion.wheelPauseMs without wheel: that way the
// short tail of a notch (119) does not linger and add to the next one.
//
//     WheelNotches { id: notches }
//     WheelHandler { onWheel: event => step(notches.feed(event.angleDelta.y)) }
QtObject {
    id: root

    property real acc: 0
    property int fired: 0
    property real last: 0

    // Returns the new steps (signed; 0 if none yet).
    function feed(delta: real): int {
        if (delta === 0)
            return 0;
        const now = Date.now();
        if (now - last > Motion.wheelPauseMs || (acc !== 0 && Math.sign(delta) !== Math.sign(acc))) {
            acc = 0;
            fired = 0;
        }
        last = now;
        acc += delta;
        const want = Math.sign(acc) * Math.round(Math.abs(acc) / 120);
        const steps = want - fired;
        fired = want;
        return steps;
    }
}
