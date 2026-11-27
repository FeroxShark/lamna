pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.theme

// The cursor crossing from one monitor to another, for the cursorfx/ effect
// (Ferox 2026-10-21).
//
//     CursorFx.enabled        the mode is not Off and gamer mode is not on
//     CursorFx.crossed(...)   signal: it entered `enters` coming from `leaves`,
//                             through edge `edge` (0 left, 1 right, 2 top,
//                             3 bottom) of `enters`, at the height (or width)
//                             `along`, in layout coordinates
//     CursorFx.test(name)     the same event without moving the mouse (the
//                             Test button and `ipc call cursorfx test`)
//
// No polling: nothing runs until Hyprland reports that the focused monitor
// changed. Then `hyprctl cursorpos` is asked for the cursor position (a short,
// asynchronous process) and it only counts as a crossing if it is against the
// edge shared with another monitor (within `Theme.cursorFxReach`): a focus
// change by keyboard shortcut leaves the cursor in the center of the other
// monitor and does not fire. Which edge and at what height come from the
// monitor geometry, so it also works with monitors above and below.
Singleton {
    id: root

    readonly property bool enabled: Settings.cursorMode !== "off" && !Gamer.active

    signal crossed(string enters, string leaves, int edge, real along)

    // From Settings' 0 to 100 to what the effect uses.
    readonly property real sizeFactor: Theme.cursorFxSizeMin + (1 - Theme.cursorFxSizeMin) * 2 * Settings.cursorSize / 100
    readonly property real alphaFactor: Theme.cursorFxAlphaMin + (1 - Theme.cursorFxAlphaMin) * Settings.cursorIntensity / 100
    // The duration in % to a factor on the springs' `response`.
    readonly property real durationFactor: Settings.cursorDuration / 100
    readonly property real glowFactor: 0.5 + Settings.cursorIntensity / 100
    readonly property color color: Settings.cursorColor === "white" ? "#ffffff" : Settings.cursorColor === "accent" ? Theme.accent : Settings.cursorColor

    property int crossings: 0
    property string lastEvent: "-"

    // The focused monitor before the change, and which one it moved to.
    property string _from: ""
    property string _to: ""

    // The monitor focused now (where the cursor is, unless it was focused with
    // the keyboard).
    function focusedName(): string {
        return Hyprland.focusedMonitor?.name ?? Settings.mainScreenName;
    }

    function screenNamed(name: string): var {
        return Quickshell.screens.find(s => s.name === name) ?? null;
    }

    // If `n` and `s` touch along an edge and the cursor (cx, cy) is on the shared
    // span, less than `reach` from that edge of `n`: which edge and how far. null
    // otherwise.
    function _edgeBetween(n: var, s: var, cx: real, cy: real, reach: real): var {
        const tol = 2;
        const inY = cy >= Math.max(n.y, s.y) && cy < Math.min(n.y + n.height, s.y + s.height);
        const inX = cx >= Math.max(n.x, s.x) && cx < Math.min(n.x + n.width, s.x + s.width);
        let best = null;
        const tries = [
            {
                edge: 0,
                ok: inY && Math.abs(s.x + s.width - n.x) <= tol,
                dist: cx - n.x,
                along: cy
            },
            {
                edge: 1,
                ok: inY && Math.abs(n.x + n.width - s.x) <= tol,
                dist: n.x + n.width - cx,
                along: cy
            },
            {
                edge: 2,
                ok: inX && Math.abs(s.y + s.height - n.y) <= tol,
                dist: cy - n.y,
                along: cx
            },
            {
                edge: 3,
                ok: inX && Math.abs(n.y + n.height - s.y) <= tol,
                dist: n.y + n.height - cy,
                along: cx
            }
        ];
        for (const t of tries)
            if (t.ok && t.dist >= -tol && t.dist <= reach && (!best || t.dist < best.dist))
                best = t;
        return best;
    }

    function _resolve(cx: real, cy: real) {
        const n = screenNamed(_to);
        if (!n)
            return;
        let best = null;
        for (const s of Quickshell.screens) {
            if (s.name === n.name)
                continue;
            const e = _edgeBetween(n, s, cx, cy, Theme.cursorFxReach);
            // On a tie, the monitor it came from.
            if (e && (!best || e.dist < best.e.dist || (e.dist === best.e.dist && s.name === _from)))
                best = { e: e, leaves: s.name };
        }
        if (!best)
            return;
        crossings += 1;
        lastEvent = `${best.leaves}->${n.name} borde=${best.e.edge} a=${Math.round(best.e.along)}`;
        crossed(n.name, best.leaves, best.e.edge, best.e.along);
    }

    // The same event without moving the mouse: on monitor `name`, through the
    // edge shared with another (the first one found) and at 40 % of the shared
    // span. Without neighbors, from the left and without an echo.
    function test(name: string): bool {
        if (!enabled)
            return false;
        const n = screenNamed(name) ?? Quickshell.screens[0];
        if (!n)
            return false;
        for (const s of Quickshell.screens) {
            if (s.name === n.name)
                continue;
            const x0 = Math.max(n.x, s.x);
            const x1 = Math.min(n.x + n.width, s.x + s.width);
            const y0 = Math.max(n.y, s.y);
            const y1 = Math.min(n.y + n.height, s.y + s.height);
            const tol = 2;
            let edge = -1;
            if (y1 > y0 && Math.abs(s.x + s.width - n.x) <= tol)
                edge = 0;
            else if (y1 > y0 && Math.abs(n.x + n.width - s.x) <= tol)
                edge = 1;
            else if (x1 > x0 && Math.abs(s.y + s.height - n.y) <= tol)
                edge = 2;
            else if (x1 > x0 && Math.abs(n.y + n.height - s.y) <= tol)
                edge = 3;
            if (edge < 0)
                continue;
            const along = edge < 2 ? y0 + (y1 - y0) * 0.4 : x0 + (x1 - x0) * 0.4;
            lastEvent = `test ${s.name}->${n.name} edge=${edge} at=${Math.round(along)}`;
            crossed(n.name, s.name, edge, along);
            return true;
        }
        lastEvent = `test ${n.name} no neighbors`; // i18n: no
        crossed(n.name, "", 0, n.y + n.height * 0.4);
        return true;
    }

    function describe(): string {
        return `active=${enabled} mode=${Settings.cursorMode} color=${Settings.cursorColor} intensity=${Settings.cursorIntensity} size=${Settings.cursorSize} duration=${Settings.cursorDuration} crossings=${crossings} last=${lastEvent}`;
    }

    Connections {
        target: Hyprland

        function onFocusedMonitorChanged() {
            const name = Hyprland.focusedMonitor?.name ?? "";
            if (name === "" || name === root._to)
                return;
            root._from = root._to;
            root._to = name;
            if (root._from !== "" && root.enabled && !pos.running)
                pos.running = true;
        }
    }

    Process {
        id: pos

        command: ["hyprctl", "cursorpos", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let p = null;
                try {
                    p = JSON.parse(text);
                } catch (e) {
                    return;
                }
                if (typeof p?.x === "number" && typeof p?.y === "number")
                    root._resolve(p.x, p.y);
            }
        }
    }
}
