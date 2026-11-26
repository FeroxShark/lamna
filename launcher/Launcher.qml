pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.debug
import qs.motion
import qs.power
import qs.services as Services

// Launcher state (Spotlight-style app search). The view is LauncherPanel, which
// lives inside the pill of mockup A on each monitor and transforms it; the IPC
// is in LauncherIpc. It opens on the focused Hyprland monitor's pill (with
// follow_mouse, where the mouse is), or on the one requested. There is one view
// per monitor, but the app index is only one (Services.Applications).
//
//     Launcher.toggle()        opens (on the focused monitor) or closes
//     Launcher.show("DP-2")    opens on that monitor's pill
//     Launcher.query = "fire"  results are recomputed automatically
//     Launcher.down() / up()   move the selection (and the list follows)
//     Launcher.wheel(notches)  the wheel: scrolls the list
//     Launcher.activate()      launches the selected one and closes
//
// Results are all that match; the view shows a window of `visibleRows` rows
// starting at `offset` (in rows, can be fractional because of the touchpad).
// The empty-query results are computed on startup: opening doesn't search, it
// only moves a spring.
Singleton {
    id: root

    property bool open: false
    // Monitor where it is (or was) open: that monitor's pill is the one that
    // transforms. It is kept on close, so the output shows there.
    property string screenName: ""
    property string query: ""
    property int selected: 0
    // How many rows the list shows at once.
    readonly property int visibleRows: 8
    // All results, sorted.
    property var results: []
    readonly property var current: results[selected] ?? null
    // First visible row, in rows. The view converts it to pixels with a
    // spring, so scrolling is moving a target.
    property real offset: 0
    readonly property real maxOffset: Math.max(0, results.length - visibleRows)
    // Rows per wheel notch.
    readonly property int wheelRows: 3

    // Times opened, and the last app launched (for `status`).
    property int opens: 0
    // Times a click outside (the pill's focus grab) closed it.
    property int outsideClicks: 0
    property string lastLaunched: ""

    // For the §11 checklist (see Debug.spamTargets).
    readonly property string spamName: "launcher"
    property int spamLeft: 0
    // Largest progress jump between two frames; the view (LauncherPanel)
    // measures it from its spring.
    property real maxStep: 0
    // Set by the view: some spring of the launcher is moving.
    property bool animating: false
    readonly property bool spamQuiet: !open && !animating
    // The checklist opens and closes through here; it's the same as `open`.
    property bool shown: false
    onShownChanged: {
        if (shown !== open) {
            if (shown)
                show("");
            else
                hide();
        }
    }
    onOpenChanged: shown = open

    // Hyprland's focused monitor, or the main one if unknown.
    function focusedOutput(): string {
        return Hyprland.focusedMonitor?.name ?? (Quickshell.env("SHELL_MAIN_OUTPUT") || (Quickshell.screens[0]?.name ?? ""));
    }

    function show(screen: string) {
        if (open)
            return;
        Power.hide();
        screenName = screen || focusedOutput();
        query = "";
        selected = 0;
        offset = 0;
        opens += 1;
        open = true;
    }
    function hide() {
        open = false;
    }
    function toggle(screen: string) {
        if (open)
            hide();
        else
            show(screen);
    }
    function up() {
        if (results.length > 0)
            selected = (selected - 1 + results.length) % results.length;
        _follow();
    }
    function down() {
        if (results.length > 0)
            selected = (selected + 1) % results.length;
        _follow();
    }
    // Scrolls the list `rows` rows (positive = down). The wheel sends notches
    // (wheel) or pixels already converted to rows (the view).
    function scrollBy(rows: real) {
        scrollTo(offset + rows);
    }
    function wheel(notches: real) {
        scrollBy(-notches * wheelRows);
    }
    function scrollTo(rows: real) {
        offset = Math.max(0, Math.min(maxOffset, rows));
    }
    // The selection is always kept in view: if it went off the top or bottom,
    // the list moves just enough.
    function _follow() {
        if (selected < Math.ceil(offset))
            scrollTo(selected);
        else if (selected + 1 > offset + visibleRows)
            scrollTo(selected + 1 - visibleRows);
    }
    // Launches the selected one (or the one at `index`) and closes animated.
    function activate(index: int) {
        const app = results[index >= 0 ? index : selected] ?? null;
        if (!app)
            return;
        if (app.kind) {
            Services.Search.run(app);
            lastLaunched = `${app.kind}:${app.name}`;
        } else {
            Debug.measure("launcher.launch", () => Services.Applications.launch(app));
            lastLaunched = app.id;
        }
        hide();
    }

    function spamTest(perSecond: real, seconds: real) {
        maxStep = 0;
        spamLeft = Math.round(perSecond * seconds);
        spammer.interval = Math.round(1000 / perSecond);
        spammer.restart();
    }

    function describe(): string {
        return `launcher=${open ? "on" : "off"} monitor=${screenName || "-"} focused=${focusedOutput()} apps=${Services.Applications.count} query="${query}" results=${results.length} selection=${selected} first=${offset.toFixed(2)} current=${current ? (current.kind ? `${current.kind}:${current.name}` : current.id) : "-"} command=${current && !current.kind ? Services.Applications.launchCommand(current).join(" ") : "-"} animating=${animating} maxStep=${maxStep.toFixed(4)} spam=${spamLeft} opens=${opens} clicksOutside=${outsideClicks} last=${lastLaunched || "-"}`;
    }

    function _search() {
        // The count or conversion above, the apps, and then emojis and recent
        // files (Services.Search).
        results = Debug.measure("launcher.search", () => Services.Search.results(query).concat(Services.Applications.search(query, Services.Applications.count), Services.Search.tail(query)));
        if (selected >= results.length)
            selected = 0;
        scrollTo(offset);
        _follow();
    }

    onQueryChanged: {
        selected = 0;
        _search();
    }
    Connections {
        target: Services.Applications

        function onIndexChanged() {
            root._search();
        }
    }
    Connections {
        target: Services.Search

        function onEmojisChanged() {
            if (root.query !== "")
                root._search();
        }
        function onFilesChanged() {
            if (root.query !== "")
                root._search();
        }
    }
    Component.onCompleted: {
        _search();
        Debug.register(root);
    }

    property Timer spammer: Timer {
        repeat: true
        onTriggered: {
            // In the same pill where it was opened, not in the focused
            // monitor's (opening a panel there moves Hyprland's focus).
            root.toggle(root.screenName);
            root.spamLeft -= 1;
            if (root.spamLeft > 0)
                return;
            stop();
            root.hide();
        }
    }
}
