pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland

// The Hyprland windows in view on each monitor: those of the active
// workspace, with their rectangle in monitor coordinates. Real data through
// socket2 events (Quickshell.Hyprland), no polling: every event that can move
// or resize a window (open, close, workspace move, float, fullscreen, groups,
// config reload) asks for `clients` again, once per burst. Liquid glass uses
// it to know whether what is behind is the wallpaper (Glass.covers); the shell
// exposes it as services/Clients.
//
// What Hyprland does not report is not seen: dragging or resizing a floating
// window with the mouse emits no event, so that geometry only updates with the
// next event.
//
//     VisibleWindows.of("DP-1")             [{ x, y, w, h, floating, fullscreen, address, cls, title }]
//     VisibleWindows.covers("DP-1", rect)   one of those intersects rect
Singleton {
    id: root

    // Events that can change some window's geometry.
    readonly property list<string> geometryEvents: ["openwindow", "closewindow", "movewindow", "movewindowv2", "changefloatingmode", "fullscreen", "pin", "togglegroup", "moveintogroup", "moveoutofgroup", "configreloaded", "monitoradded", "monitorremoved", "moveworkspace"]

    // { output: id of the active workspace } for when Quickshell does not know
    // it yet (without focus it stays null until an event). The shell puts here
    // the one from hyprctl monitors (Workspaces.monitorsActive).
    property var activeFallback: ({})

    // { output: [rectangles of that monitor's active workspace] }. Rebuilt
    // whole on every change (windows, geometry, active workspace, monitors):
    // never more than a few dozen windows.
    readonly property var byMonitor: {
        const out = {};
        const active = {};
        const origin = {};
        const monitors = Hyprland.monitors.values;
        for (let i = 0; i < monitors.length; i++) {
            const mon = monitors[i];
            out[mon.name] = [];
            active[mon.name] = mon.activeWorkspace?.id ?? activeFallback[mon.name] ?? -1;
            origin[mon.name] = { x: mon.x, y: mon.y };
        }
        const list = Hyprland.toplevels.values;
        for (let i = 0; i < list.length; i++) {
            const tl = list[i];
            const name = tl.monitor?.name;
            const ws = tl.workspace?.id ?? -1;
            if (!name || !(name in out) || ws !== active[name])
                continue;
            const info = tl.lastIpcObject;
            if (!info || !info.at || !info.size)
                continue;
            out[name].push({
                x: info.at[0] - origin[name].x,
                y: info.at[1] - origin[name].y,
                w: info.size[0],
                h: info.size[1],
                floating: !!info.floating,
                fullscreen: info.fullscreen || 0, // 0 none, 1 maximized, 2 fullscreen
                address: tl.address,
                cls: info.class || "",
                title: info.title || ""
            });
        }
        return out;
    }

    readonly property var empty: []

    // One monitor's, never undefined.
    function of(output: string): var {
        return byMonitor[output] ?? empty;
    }

    function covers(output: string, r: rect): bool {
        const list = of(output);
        for (let i = 0; i < list.length; i++) {
            const c = list[i];
            if (c.x < r.x + r.width && c.x + c.w > r.x && c.y < r.y + r.height && c.y + c.h > r.y)
                return true;
        }
        return false;
    }

    Component.onCompleted: Hyprland.refreshToplevels()

    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent) {
            if (root.geometryEvents.indexOf(event.name) >= 0)
                Qt.callLater(Hyprland.refreshToplevels);
        }
    }
}
