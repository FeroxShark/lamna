pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.motion
import qs.bar

// State of the workspaces view: while it's open, under the
// pill of the `screenName` monitor hangs a glass strip with the
// live thumbnails of its workspaces with windows (OverviewStrip, one
// window per monitor). The pill doesn't change: BarA looks at `open` and
// `screenName` only to be revealed, and publishes where its glass ends
// (`setBottom`). The IPC is OverviewIpc; details are in docs/overview.md.
//
//     Overview.open             the view is open (on `screenName`)
//     Overview.show("DP-1")     opens it on that monitor ("" = the focused one)
//     Overview.hide()           closes it
//
// How it opens with Super: Bar.peekHeld (the global shortcut `shell:asomar`)
// arms a Motion.overviewHoldMs timer. If within that time Hyprland
// reports something other than "Super alone" (another active window, another workspace,
// a new window...: `cancelEvents`), it disarms until the next time
// Super is pressed, so Super+key shortcuts don't open it. Releasing Super
// closes it, unless it was opened by IPC. What doesn't go through Hyprland
// (Super+V, Super+I: the shell's own IPC) it doesn't see; in practice the panel
// they open takes the focus, and that does arrive as an active-window change.
Singleton {
    id: root

    property bool open: false
    // Monitor where it is (or was) open; kept on close so that
    // the output shows it there.
    property string screenName: ""
    // Opened by holding Super: releasing it closes it.
    property bool byHold: false
    // Super is held down, with nothing having happened since.
    property bool armed: false
    // { monitor: y }: where the revealed pill's glass ends for each
    // monitor (from the top edge), or -1 if the view can't hang from
    // it. BarA publishes it; OverviewStrip hangs from there. A single object
    // rebuilt as a whole, so a binding on `bottomOf` finds out.
    property var bottoms: ({})
    function setBottom(name: string, y: real) {
        if ((bottoms[name] ?? -1) === y)
            return;
        const next = Object.assign({}, bottoms);
        next[name] = y;
        bottoms = next;
    }
    function bottomOf(name: string): real {
        return bottoms[name] ?? -1;
    }
    // For `status`.
    property int opens: 0
    property int cancels: 0

    // Hyprland events that cancel the wait for Super.
    readonly property list<string> cancelEvents: ["activewindow", "activewindowv2", "workspace", "workspacev2", "focusedmon", "focusedmonv2", "openwindow", "closewindow", "movewindow", "movewindowv2", "fullscreen", "changefloatingmode", "pin", "togglegroup", "moveintogroup", "moveoutofgroup", "submap", "createworkspace", "createworkspacev2", "destroyworkspace", "destroyworkspacev2", "moveworkspace", "moveworkspacev2", "activespecial", "activespecialv2", "minimized"]

    function show(output: string) {
        const name = output !== "" ? output : (Hyprland.focusedMonitor?.name ?? "");
        if (name === "")
            return;
        screenName = name;
        // The windows' positions are already up to date: Services.Clients
        // refreshes the toplevels on each geometry event. They aren't requested
        // again on open: refreshToplevels rebuilds the data of all the
        // windows, and it cost a lost frame (~25 ms) on each opening.
        if (!open)
            opens += 1;
        open = true;
    }

    function hide() {
        open = false;
        byHold = false;
    }

    function toggle(output: string) {
        if (open)
            hide();
        else
            show(output);
    }

    function describe(): string {
        return `open=${open} monitor=${screenName} byHold=${byHold} armed=${armed} opens=${opens} cancels=${cancels}`;
    }

    // Spam test (SMOOTHNESS §11): opens and closes `perSecond` times per
    // second, for `seconds`.
    property int spamLeft: 0
    function spamTest(perSecond: real, seconds: real) {
        spamLeft = Math.round(perSecond * seconds);
        spamTimer.interval = Math.max(1, Math.round(1000 / perSecond));
        spamTimer.start();
    }
    Timer {
        id: spamTimer
        repeat: true
        onTriggered: {
            if (root.spamLeft <= 0) {
                stop();
                root.hide();
                return;
            }
            root.spamLeft -= 1;
            root.toggle(root.screenName);
        }
    }

    // --- Super held --------------------------------------------------

    Connections {
        target: Bar

        function onPeekHeldChanged() {
            root.armed = Bar.peekHeld;
            if (!Bar.peekHeld && root.open && root.byHold)
                root.hide();
        }
    }

    Timer {
        interval: Motion.overviewHoldMs
        running: root.armed && !root.open
        onTriggered: {
            root.armed = false;
            root.show("");
            root.byHold = root.open;
        }
    }

    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent) {
            if (root.armed && root.cancelEvents.indexOf(event.name) >= 0) {
                root.armed = false;
                root.cancels += 1;
            }
        }
    }
}
