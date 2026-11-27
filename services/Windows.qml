pragma Singleton

import QtQuick
import QtQml
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// What can be done to a Hyprland window from the pill: today, ending its
// process (the right click menu of the workspace icons,
// maquetas/WindowMenu; Ferox request 2026-10-11, for a hung app).
//
//     Windows.titleOf("0x5585…")      "Mozilla Firefox" ("" if absent)
//     Windows.nameOf("0x5585…")       the title or, if none, the app
//     Windows.endTask("0x5585…")      SIGTERM to its pid; after 2 s, SIGKILL
//
// Ending runs services/end_task.py in another process (none of this happens
// on the UI thread): there address -> pid is resolved with
// `hyprctl -j clients` at that moment, SIGTERM is sent to THAT pid and, if
// still alive after 2 s, SIGKILL. Never by name or pattern, never pid <= 1
// or the shell's (the script refuses them; the reason for each check is
// there).
//
// Note: the process is killed, not the window. If the app has several
// windows in one process (a browser, kitty with --single-instance), they
// all go.
Singleton {
    id: root

    readonly property string script: Quickshell.shellPath("services/end_task.py")
    // Seconds between SIGTERM and SIGKILL.
    readonly property real grace: 2
    // How many at once; the extra ones wait their turn.
    readonly property int slots: 4

    // Addresses in progress (SIGTERM sent or about to be) and waiting.
    property var running: []
    property var queued: []
    // The last thing the script answered and how many were requested, for
    // `status`.
    property string lastResult: ""
    property int requests: 0

    // A request finished: `ok` if the process is gone; `line` is what the script
    // said (`ok term pid=N`, `ok kill pid=N` or `error: reason`).
    signal finished(string address, bool ok, string line)

    function hex(address: string): string {
        return address.startsWith("0x") ? address : "0x" + address;
    }

    // The window title, read at the moment. It is a function and not model data
    // on purpose: titles change all the time (a terminal, a browser) and must
    // not rebuild the workspaces.
    function titleOf(address: string): string {
        return find(address)?.title ?? "";
    }

    // How it is named in the menu: the title or, if none, the app name (that of
    // its .desktop, or the class). "" if absent. From a handler, never from a
    // binding (Applications.nameForClass).
    function nameOf(address: string): string {
        const tl = find(address);
        if (!tl)
            return "";
        const title = (tl.title ?? "").trim();
        if (title !== "")
            return title;
        const info = tl.lastIpcObject ?? {};
        return Applications.nameForClass(info.class || info.initialClass || tl.wayland?.appId || "");
    }

    // The shell's own window with that title (the mixer one, the Disks one): its
    // address, or "" if Hyprland has not reported it yet. By pid and title: both
    // share the class, and another app may have the same name.
    function own(title: string): string {
        const list = Hyprland.toplevels.values;
        for (let i = 0; i < list.length; i++) {
            if (list[i].title === title && (list[i].lastIpcObject?.pid ?? -1) === Quickshell.processId)
                return list[i].address;
        }
        return "";
    }
    // The own window with that title is on a workspace being shown on its
    // monitor. While Hyprland has not reported it, it is taken as visible.
    // Works in a binding: it changes by itself when the window or the workspace
    // change.
    function ownOnScreen(title: string): bool {
        const list = Hyprland.toplevels.values;
        for (let i = 0; i < list.length; i++) {
            if (list[i].title === title && (list[i].lastIpcObject?.pid ?? -1) === Quickshell.processId)
                return list[i].workspace?.active ?? true;
        }
        return true;
    }
    // An own window took focus: ask Hyprland for the windows' data. A new one's
    // (pid, class) does not come with it, and without the pid `own` cannot find
    // it.
    function track() {
        Qt.callLater(Hyprland.refreshToplevels);
    }

    // Focuses it. Without an address yet, by pid: enough while there is only
    // one.
    function focusOwn(title: string) {
        const address = own(title);
        if (address !== "") {
            Hyprland.dispatch(`hl.dsp.focus({ window = "address:${hex(address)}" })`); // i18n: no
            return;
        }
        Hyprland.refreshToplevels();
        Hyprland.dispatch(`hl.dsp.focus({ window = "pid:${Quickshell.processId}" })`); // i18n: no
    }

    function find(address: string): var {
        const want = hex(address);
        const list = Hyprland.toplevels.values;
        for (let i = 0; i < list.length; i++) {
            if (hex(list[i].address) === want)
                return list[i];
        }
        return null;
    }

    function busy(address: string): bool {
        return running.indexOf(address) >= 0 || queued.indexOf(address) >= 0;
    }

    // Ends the process of window `address`. Returns whether it was requested (an
    // empty address or one already in progress, no).
    function endTask(address: string): bool {
        if (address === "")
            return false;
        const want = hex(address);
        if (busy(want))
            return false;
        requests += 1;
        queued = queued.concat([want]);
        pump();
        return true;
    }

    function pump() {
        for (let i = 0; i < pool.count && queued.length > 0; i++) {
            const proc = pool.objectAt(i);
            if (!proc || proc.running)
                continue;
            const address = queued[0];
            queued = queued.slice(1);
            running = running.concat([address]);
            proc.address = address;
            proc.command = ["python3", root.script, address, String(Quickshell.processId), String(root.grace)];
            console.log(`Ventanas: finalizar ${address}`);
            proc.running = true;
        }
    }

    function describe(): string {
        return `running=${JSON.stringify(running)} queued=${JSON.stringify(queued)} requests=${requests} last=${lastResult || "-"}`;
    }

    Instantiator {
        id: pool

        model: root.slots

        Process {
            id: proc

            property string address: ""
            property string line: ""

            stdout: StdioCollector {
                onStreamFinished: proc.line = text.trim()
            }
            onExited: code => {
                const address = proc.address;
                const line = proc.line || `error: end_task.py exited with code ${code}`; // i18n: no
                proc.line = "";
                root.running = root.running.filter(a => a !== address);
                root.lastResult = `${address} ${line}`;
                if (code === 0)
                    console.log(`Ventanas: ${address}: ${line}`);
                else
                    console.warn(`Ventanas: ${address}: ${line}`);
                root.finished(address, code === 0, line);
                root.pump();
            }
        }
    }
}
