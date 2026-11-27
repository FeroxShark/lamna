import QtQuick
import qs.motion

// Swipe left to right to dismiss (notification cards and their panel rows,
// Ferox 2026-11-19). Goes on top of what is swiped, filling its whole area,
// and does not eat the click: it is a DragHandler, which only takes the
// gesture past Qt's drag threshold (a click or a still tap still reaches what
// is underneath).
//
// `offset` is how far it moved (px, rightward only): 1:1 while the finger or
// mouse drags and, on release, a `smooth` spring that inherits that point: it
// returns to 0 if it did not reach `threshold` (fraction of the width) or
// leaves (`away`, and signals `swiped`) if it did. `progress` (0..1) serves to
// fade it out gradually.
//
//     Swipe { anchors.fill: parent; onSwiped: Notifs.dismiss(key) }
//     Item { x: swipe.offset; opacity: 1 - swipe.progress }
Item {
    id: root

    // false = cannot be swiped (leaving, replying, plate behind).
    property bool active: true
    property real threshold: 0.35
    property bool away: false
    // To test without a mouse (`ipc call notifs swipeTest px`): sets the
    // offset; -1 = the real one.
    property real preview: -1
    readonly property real offset: preview >= 0 ? preview : drag.active ? Math.max(0, drag.translation.x) : back.value
    readonly property real progress: Math.max(0, Math.min(1, offset / Math.max(1, width * 0.8)))
    readonly property bool dragging: drag.active

    signal swiped()

    // Back in place without animating (a row that hides and reappears).
    function reset() {
        away = false;
        back.jump(0);
    }

    z: 10

    Spring {
        id: back

        token: Motion.smooth
        to: root.away ? root.width * 1.1 : 0
    }

    DragHandler {
        id: drag

        enabled: root.active
        target: null
        yAxis.enabled: false
        xAxis.minimum: 0
        property real last: 0
        onTranslationChanged: last = Math.max(0, translation.x)
        onActiveChanged: {
            if (active)
                return;
            back.jump(last);
            if (last > root.width * root.threshold) {
                root.away = true;
                root.swiped();
            }
        }
    }
}
