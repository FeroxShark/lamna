pragma Singleton

import QtQuick
import Quickshell
import qs.glass

// The Hyprland windows visible on each monitor: those of the active
// workspace, with their rectangle in monitor coordinates. Real data by
// socket2 events (Quickshell.Hyprland), no polling: every event that can move
// or resize a window (open, close, move workspace, float, fullscreen, groups,
// config reload) asks for `clients` again just once per burst.
//
// What Hyprland does not report is not seen: dragging or resizing a floating
// window with the mouse emits no event, so that geometry only updates with
// the next event.
//
//     Clients.of("DP-1")                 [{ x, y, w, h, floating, fullscreen, address, cls, title }]
//     Clients.covers("DP-1", rect)       some of those intersects rect
Singleton {
    id: root

    // { output: [rectangles of that monitor's active workspace] }: computed by
    // qs.vidrio/Visibles (the liquid glass uses them to know whether what is
    // behind is the wallpaper), with hyprctl monitors' active workspace as a
    // fallback while Quickshell does not know it (unfocused it stays null).
    readonly property var byMonitor: VisibleWindows.byMonitor
    Binding {
        target: VisibleWindows
        property: "activeFallback"
        value: Workspaces.monitorsActive
    }

    readonly property var empty: []

    // A monitor's, never undefined.
    function of(output: string): var {
        return byMonitor[output] ?? empty;
    }

    // Some visible window on `output` intersects `r` (monitor coordinates).
    function covers(output: string, r: rect): bool {
        const list = of(output);
        for (let i = 0; i < list.length; i++) {
            const c = list[i];
            if (c.x < r.x + r.width && c.x + c.w > r.x && c.y < r.y + r.height && c.y + c.h > r.y)
                return true;
        }
        return false;
    }

    // There is a fullscreen window (not maximized) on `output`. The shell's
    // overlay layers unmap there: mapped, even transparent, Hyprland does not do
    // direct scanout or tearing (`solitaryBlockedBy: OVERLAYS`) and the game
    // loses performance.
    function fullscreenOn(output: string): bool {
        const list = of(output);
        for (let i = 0; i < list.length; i++)
            if (list[i].fullscreen >= 2)
                return true;
        return false;
    }

    function describe(output: string): string {
        return of(output).map(c => `${c.x},${c.y} ${c.w}x${c.h}${c.floating ? " float" : ""}${c.fullscreen ? " fs=" + c.fullscreen : ""}`).join(" | ") || "-";
    }
}
