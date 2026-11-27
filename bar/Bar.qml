pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.motion
import qs.services as Services

// How the pill coexists with windows (Ferox's request, 2026-10-06). Each
// profile (main and side, Ferox 2026-10-09) has its mode and its collapse in
// Settings (Bar; Services.Settings), and live:
//
//     ./run.sh ipc call bar mode floating     no exclusive zone: windows go up
//                                             to the top and the pill collapses
//                                             when one crosses it
//     ./run.sh ipc call bar mode reserved     always visible, reserves its
//                                             strip with half of gaps_out above
//                                             and below (side ones, by default)
//     ./run.sh ipc call bar mode notch        stuck to the top at 1 px, with
//                                             less air, reserves height + 1 px
//     ./run.sh ipc call bar collapse line     floating: covered, the line
//                                             remains (default)
//     ./run.sh ipc call bar collapse compact  floating: covered, the compact
//                                             pill remains
//     ./run.sh ipc call bar collapse none     floating: covered, nothing
//                                             remains (the line zone still
//                                             reveals it)
//     ./run.sh ipc call bar profile side mode floating   the same for another
//                                             profile (mode, collapse or reset)
//     ./run.sh ipc call bar profile side copy main   pieces and order of the
//                                             main one (the shape stays)
//     ./run.sh ipc call bar piece side tray false    one piece of a profile
//     ./run.sh ipc call bar move main tray -1        moves it one place (the
//                                             time does not move)
//     ./run.sh ipc call bar main DP-1         the main monitor ("-" = that of
//                                             SHELL_MAIN_OUTPUT)
//     ./run.sh ipc call bar covered yes       forces "a window crosses it" (or
//                                             no, or auto): to test the collapse
//                                             and the line without moving
//                                             windows
//     ./run.sh ipc call bar volume            shows the volume OSD as if the
//                                             volume had changed
//     ./run.sh ipc call bar mic               the microphone OSD, without
//                                             touching mute
//     ./run.sh ipc call bar peek true         like Super held (and false:
//                                             released): the bars peek out
//     ./run.sh ipc call bar status            current mode and state
//
// `mode` and `collapse` without a profile are those of the main one. By
// default, the main one floats with the line and the side ones reserve (Ferox,
// 2026-10-07). The state (`covered`, `collapsed`...) is written by the main
// pill (BarA with main: true) for `status`.
//
// When floating, what remains when a window crosses the pill is the collapse
// (decided 2026-10-07): `line` (default), the same glass of the pill turned
// into a line, with its soft outline, centered between the edge and the
// windows; `compact`, a small pill of the same glass with the workspaces, the
// time and the short date ("05:08  Wed 7"); or `none` (2026-10-09): the line
// that switches off. SHELL_BAR_MODE and SHELL_BAR_COLLAPSE are the usual value
// of the main one.
Singleton {
    id: root

    // The mode and collapse of the main one live in Settings
    // (Services.Settings, "main" profile; SHELL_BAR_MODE and
    // SHELL_BAR_COLLAPSE are the usual value): `set` and
    // `setCollapse` write them there. The side ones have their own.
    readonly property var modes: Services.Settings.barModes
    readonly property string mode: Services.Settings.barMode("main")
    readonly property bool floating: mode === "floating"
    readonly property bool notched: mode === "notch"

    readonly property var collapseModes: Services.Settings.barCollapses
    readonly property string collapseMode: Services.Settings.barCollapse("main")
    readonly property bool collapsesToCompact: collapseMode === "compact"
    readonly property bool line: collapseMode === "line"

    // The pill shape (Ferox 2026-11-19, variant A of the split pill): three
    // pills with air between them (left: batteries and workspaces; center:
    // time, bell and weather; right: volume, captions, caffeine, settings and
    // power) or the usual single pill. By default the split one;
    // SHELL_PILL=single or `ipc call bar shape single` go back to the previous
    // one. Fixed fake data for screenshots: SHELL_PILL_DEMO=1 (never in the
    // real shell).
    readonly property list<string> shapes: ["split", "single"]
    // lang-check: legacy-start
    readonly property string _pillEnv: Quickshell.env("SHELL_PILL") || Quickshell.env("SHELL_PASTILLA") || ""
    readonly property string _pillInit: ({ dividida: "split", unica: "single" })[_pillEnv] ?? _pillEnv
    // lang-check: legacy-end
    property string shape: shapes.indexOf(_pillInit) >= 0 ? _pillInit : "split"
    readonly property bool split: shape === "split"
    readonly property string _pillDemoEnv: Quickshell.env("SHELL_PILL_DEMO") || Quickshell.env("SHELL_PASTILLA_DEMO") || "" // lang-check: no
    property bool demo: _pillDemoEnv === "1"

    // Floating: some window of the active workspace crosses the pill.
    property bool covered: false
    // Floating: the pill is (or is going) collapsed (compact or line).
    property bool collapsed: false
    // 0 = pill, 1 = collapsed.
    property real collapse: 0
    // The mouse is over the pill or left less than Motion.lingerMs ago.
    property bool linger: false
    // What the window reserves now (0 when floating).
    property int exclusive: 0
    // The pill at rest, in monitor coordinates.
    property rect pill
    // { monitor: y }: where the glass of the resting pill of each monitor
    // ends, from the top edge, or -1 if there is none. BarA publishes it; the
    // notifications detach from there (notifs/NotifsWindow). A single object
    // rebuilt whole, so a binding on `restBottomOf` notices.
    property var restBottoms: ({})
    function setRestBottom(name: string, y: real) {
        if ((restBottoms[name] ?? -1) === y)
            return;
        const next = Object.assign({}, restBottoms);
        next[name] = y;
        restBottoms = next;
    }
    function restBottomOf(name: string): real {
        return restBottoms[name] ?? -1;
    }
    // The compact pill (the target of the `compact` collapse), in
    // monitor coordinates.
    property rect compact
    // Times it collapsed.
    property int collapses: 0
    // Force `covered` by IPC: -1 = the real thing (Services.Clients), 0
    // = no, 1 = yes.
    property int coveredOverride: -1
    // Floating: the line, described by StripTone (color, measured
    // luminance, samples). Empty since the line is glass (2026-10-07):
    // StripTone remains unused.
    property string strip: ""

    // The volume OSD (Ferox's request 2026-10-07): each change of volume or
    // mute of the default output (Services.Audio.adjusted) shows it in the
    // pills of all three monitors at once, in the place they already have
    // (see VolumeOsd and BarA), until Motion.osdHoldMs after the last
    // change. The microphone OSD (`micShown`) also uses it: it is the same
    // OSD, with other content.
    property bool volumeShown: false
    // The OSD shows the microphone mute instead of the volume (Ferox's
    // request 2026-10-07, Services.Audio.micAdjusted): the last one that
    // changed wins.
    property bool micShown: false
    // Times it appeared (a burst of changes counts as one).
    property int volumeShows: 0

    // The glance of the main pill (BarA.glancing, which writes it): with
    // the line, switching workspace, the monitor gaining focus or the
    // volume OSD bring it out of the collapse for a while.
    property bool glancing: false
    // Times it came out by workspace or focus (the volume OSD does not count).
    property int glances: 0

    function showVolume() {
        micShown = false;
        _show();
    }
    function showMic() {
        micShown = true;
        _show();
    }
    function _show() {
        if (!volumeShown)
            volumeShows += 1;
        volumeShown = true;
        volumeHold.restart();
    }
    Timer {
        id: volumeHold
        interval: Motion.osdHoldMs
        onTriggered: root.volumeShown = false
    }
    Connections {
        target: Services.Audio

        // With the OSD off in Settings (Settings.volumeOsd), the change
        // does not bring it out; the IPC (`bar volume`) does, for testing.
        function onAdjusted() {
            if (Services.Settings.volumeOsd)
                root.showVolume();
        }
        function onMicAdjusted() {
            if (Services.Settings.volumeOsd)
                root.showMic();
        }
    }

    // Super held = the bars peek out (decided 2026-10-07): on all three
    // monitors the pill looks exactly as with the mouse over it (the same
    // `revealed` of hover, BarWindow.peeked; Ferox, 2026-10-07), coming out of
    // the line if needed; on release it goes back. No delay (Ferox,
    // 2026-10-07): it peeks as soon as it is pressed; tapping Super (F19, the
    // launcher) may flash the pill, and that is fine. It arrives through the
    // global shortcut `shell:asomar` (below) or by IPC (`bar peek`).
    //
    // The global shortcut and not two `exec_cmd` (press and release): each
    // would be a separate `qs ipc` process and on a quick tap the release one
    // may arrive before the press one and leave them peeking. The global one
    // travels over Wayland, in order, and Hyprland sends the release even if
    // Super+key was used in between (a global is not "shadowed").
    //
    // It can be turned off in Settings (Bar, "Holding Super unfolds the pill";
    // Services.Settings.superPeek, Ferox 2026-10-09): off, Super still arrives
    // (peekHeld) but nothing peeks.
    property bool peekHeld: false
    readonly property bool peeking: peekHeld && Services.Settings.superPeek
    // Times they peeked.
    property int peeks: 0

    function peek(on: bool) {
        if (on && !peekHeld && Services.Settings.superPeek)
            peeks += 1;
        peekHeld = on;
    }
    // An appid:name can only be registered by one client (the second is a
    // protocol error): the test instance runs with
    // SHELL_GLOBAL_SHORTCUTS=0.
    readonly property string _globalShortcutsEnv: Quickshell.env("SHELL_GLOBAL_SHORTCUTS") || Quickshell.env("SHELL_ATAJOS") || "" // lang-check: no
    LazyLoader {
        active: root._globalShortcutsEnv !== "0"

        GlobalShortcut {
            appid: "shell"
            name: "asomar"
            description: "Holding Super unfolds the bars" // i18n: no
            onPressed: root.peek(true)
            onReleased: root.peek(false)
        }
    }

    function cover(name: string): bool {
        const v = { auto: -1, no: 0, yes: 1 }[name];
        if (v === undefined)
            return false;
        coveredOverride = v;
        return true;
    }

    function set(name: string): bool {
        name = Services.Settings.normBarMode(name);
        return modes.indexOf(name) >= 0 && Services.Settings.setBarMode("main", name);
    }

    function setCollapse(name: string): bool {
        name = Services.Settings.normBarCollapse(name);
        return collapseModes.indexOf(name) >= 0 && Services.Settings.setBarCollapse("main", name);
    }

    function describe(): string {
        return `shape=${shape} mode=${mode} collapseTo=${collapseMode} side=${Services.Settings.barMode("side")}/${Services.Settings.barCollapse("side")} covered=${covered} collapsed=${collapsed} collapseProgress=${collapse.toFixed(3)} collapses=${collapses} mouse=${linger} reserved=${exclusive} pill=${pill.x},${pill.y} ${pill.width}x${pill.height} compact=${compact.x},${compact.y} ${compact.width}x${compact.height} forcedCovered=${coveredOverride < 0 ? "auto" : coveredOverride > 0 ? "yes" : "no"} osd=${volumeShown} mic=${micShown} osds=${volumeShows} glance=${glancing} glances=${glances} peeking=${peeking} super=${peekHeld} peeks=${peeks} ${strip}`;
    }
}
