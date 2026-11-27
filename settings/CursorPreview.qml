pragma ComponentBehavior: Bound
import QtQuick
import qs.cursorfx
import qs.motion
import qs.theme
import qs.services as Services

// The preview of "Cursor between displays": the shared edge of two monitors and
// a cursor crossing it, with the real effect (cursorfx/EdgeEffect.qml, the same
// as on the real screen) scaled. Each panel is a window onto the `screenW` ×
// `screenH` px screen, reduced by `zoom` and glued to its inner edge: seam,
// ripple and membrane keep their proportions and are visible (a whole screen at
// 1:16 would leave the line under a pixel). With mode, color, intensity and
// size live: `replay()` crosses again (back and forth, so the cursor never
// teleports).
//
//     CursorPreview { width: parent.width; screenW: 1920; screenH: 1080 }
Rectangle {
    id: root

    property real screenW: 1920
    property real screenH: 1080
    // Which monitor the next crossing goes to.
    property bool toRight: false

    readonly property bool off: Services.Settings.cursorMode === "off"
    readonly property real gap: Theme.space.sm
    readonly property real monW: Math.floor((width - Theme.space.md * 2 - gap) / 2)
    // Effect scale (real screen → view) and height of each panel.
    readonly property real zoom: 0.6
    readonly property real monH: Math.round(monW * 0.65)
    // At what screen height the cursor crosses (like `Services.CursorFx.test`).
    readonly property real along: 0.4
    readonly property real startX: Theme.space.md + monW * 0.55
    readonly property real endX: Theme.space.md + monW + gap + monW * 0.45
    readonly property real crossFrac: (Theme.space.md + monW + gap / 2 - startX) / (endX - startX)

    property bool _fired: true

    function replay() {
        toRight = !toRight;
        _fired = false;
    }

    function _fire() {
        if (off)
            return;
        const px = screenH * along;
        const echo = Services.Settings.cursorMode === "seam" || Services.Settings.cursorMode === "mixed";
        if (toRight) {
            rightFx.fire(0, px, false);
            if (echo)
                leftFx.fire(1, px, true);
        } else {
            leftFx.fire(1, px, false);
            if (echo)
                rightFx.fire(0, px, true);
        }
    }

    height: monH + Theme.space.md * 2
    radius: Theme.radius.sm
    color: Theme.scrim

    Spring {
        id: travel
        token: Motion.smooth
        to: root.toRight ? 1 : 0
        onValueChanged: {
            if (root._fired)
                return;
            if (root.toRight ? value >= root.crossFrac : value <= root.crossFrac) {
                root._fired = true;
                root._fire();
            }
        }
    }
    Spring {
        id: dim
        token: Motion.snappy
        to: root.off ? Theme.mutedOpacity : 1
        fade: true
    }

    MonitorPanel {
        x: Theme.space.md
        y: Theme.space.md
        hostX: root.monW - root.screenW * root.zoom

        EdgeEffect {
            id: leftFx

            areaWidth: root.screenW
            areaHeight: root.screenH
        }
    }
    MonitorPanel {
        x: Theme.space.md + root.monW + root.gap
        y: Theme.space.md
        hostX: 0

        EdgeEffect {
            id: rightFx

            areaWidth: root.screenW
            areaHeight: root.screenH
        }
    }

    // The cursor.
    Rectangle {
        x: root.startX + (root.endX - root.startX) * travel.value - width / 2
        y: Theme.space.md + root.monH / 2 - height / 2
        width: Theme.space.md
        height: width
        radius: width / 2
        color: Theme.text
        opacity: dim.value
    }

    // A monitor: a frame with the screen inside, scaled. What is declared inside
    // (the EdgeEffect) lives in real screen coordinates.
    component MonitorPanel: Rectangle {
        default property alias screen: host.data
        // Where the real screen's corner falls inside the panel; the crossing (`along`)
        // lands at mid height.
        property real hostX

        width: root.monW
        height: root.monH
        radius: Theme.radius.xs
        color: Theme.tile
        border.width: Theme.outlineWidth
        border.color: Theme.divider
        opacity: dim.value
        clip: true

        Item {
            id: host

            x: hostX
            y: root.monH / 2 - root.screenH * root.along * root.zoom
            width: root.screenW
            height: root.screenH
            scale: root.zoom
            transformOrigin: Item.TopLeft
        }
    }
}
