pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.debug
import qs.i18n
import qs.launcher
import qs.services as Services

// Power menu state. The view is PowerPanel, which lives inside the pill of
// mockup A (on any monitor) and transforms it, like the launcher; the IPC is
// in PowerIpc.
//
//     Power.toggle()             opens (on the focused monitor) or closes
//     Power.show("DP-2")         opens on that monitor's pill
//     Power.down() / up()        move the selection
//     Power.activate()           runs the chosen one and closes
//
// Three options and nothing else: shut down, restart, log out. Suspend and
// hibernate don't exist (Ferox, 2026-10-06). Choosing runs right away: the
// pill's transformation is already the confirmation. The command is run by
// Services.Power (in dry mode it doesn't run: see there).
Singleton {
    id: root

    property bool open: false
    // Monitor where it is (or was) open: that monitor's pill is the one that
    // transforms. It is kept on close, so the output shows there.
    property string screenName: ""
    property int selected: 0
    readonly property var options: [
        { action: "poweroff", label: I18n.tr("Shut down"), icon: "power" },
        { action: "reboot", label: I18n.tr("Restart"), icon: "restart" },
        { action: "logout", label: I18n.tr("Log out"), icon: "logout" }
    ]
    readonly property int count: options.length
    readonly property var current: options[selected] ?? null

    // Times opened, and the last requested action (for `status`).
    property int opens: 0
    // Times a click outside (the pill's focus grab) closed it.
    property int outsideClicks: 0
    property string lastAction: ""

    // For the §11 checklist (see Debug.spamTargets).
    readonly property string spamName: "power"
    property int spamLeft: 0
    // Largest progress jump between two frames; the view measures it.
    property real maxStep: 0
    // Set by the view: some spring of the menu is moving.
    property bool animating: false
    readonly property bool spamQuiet: !open && !animating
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

    // Hyprland's focused monitor (with follow_mouse, where the mouse is), or
    // the main one if unknown.
    function focusedOutput(): string {
        return Hyprland.focusedMonitor?.name ?? (Quickshell.env("SHELL_MAIN_OUTPUT") || (Quickshell.screens[0]?.name ?? ""));
    }

    function show(screen: string) {
        if (open)
            return;
        Launcher.hide();
        screenName = screen || focusedOutput();
        selected = 0;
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
        selected = (selected - 1 + count) % count;
    }
    function down() {
        selected = (selected + 1) % count;
    }
    // Runs the chosen one (or the one at `index`) and closes animated.
    function activate(index: int) {
        const option = options[index >= 0 ? index : selected] ?? null;
        if (!option)
            return;
        lastAction = option.action;
        Debug.measure("power.run", () => Services.Power.run(option.action));
        hide();
    }

    function spamTest(perSecond: real, seconds: real) {
        maxStep = 0;
        spamLeft = Math.round(perSecond * seconds);
        spammer.interval = Math.round(1000 / perSecond);
        spammer.restart();
    }

    function describe(): string {
        return `power=${open ? "on" : "off"} monitor=${screenName || "-"} focused=${focusedOutput()} selection=${selected} current=${current ? current.action : "-"} command=${current ? Services.Power.commandFor(current.action).join(" ") : "-"} dry=${Services.Power.dry} last=${lastAction || "-"} lastCommand=${Services.Power.lastCommand || "-"} runs=${Services.Power.runs} animating=${animating} maxStep=${maxStep.toFixed(4)} spam=${spamLeft} opens=${opens} clicksOutside=${outsideClicks}`;
    }

    Component.onCompleted: Debug.register(root)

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
