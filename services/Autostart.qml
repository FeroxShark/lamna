pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// What starts with the session, for Settings' "Startup apps" section.
// services/autostart.py reads it in a separate process:
//
//     units      user units of graphical-session.target (uwsm starts them with
//                the session) and of default.target (with the user)
//     hyprland   what hl.on("hyprland.start") runs in hyprland.lua
//     xdg        XDG autostart (~/.config/autostart, /etc/xdg/autostart)
//
// Only units are changed, and only user ones: `systemctl --user enable` or
// `disable` (without --now: it applies to the next session, like on Windows;
// whatever is running keeps running). No system units or sudo. The Hyprland
// and XDG ones are read only.
//
// The change is optimistic: the switch flips at once; if systemctl fails, it
// goes back and `lastError` says why. shell.service is not touched
// (protected): without the shell there is nowhere to turn it back on from.
Singleton {
    id: root

    // Each one: { unit, name, detail, description, target, state, enabled,
    // active, protected, also (where else the same app starts from, if it starts
    // from two places) }, and in all three: group (apps or system), icon (path on
    // disk or ""), symbol (Material Symbols, the fallback without an icon).
    property var units: []
    property var hyprland: []
    property var xdg: []
    property bool loaded: false
    readonly property bool loading: reader.running
    property string lastError: ""
    property int reads: 0
    property int toggles: 0

    // What was requested and has not come back from systemctl yet: unit → enabled.
    property var pending: ({})

    readonly property string script: Quickshell.shellPath("services/autostart.py")

    function refresh() {
        if (reader.running) {
            _again = true;
            return;
        }
        reader.running = true;
    }
    property bool _again: false

    // Each target's, in the script's order.
    readonly property var sessionUnits: units.filter(u => u.target === "graphical-session.target")
    readonly property var userUnits: units.filter(u => u.target === "default.target")

    // The same grouped the way Ferox sees it: "apps" (Spotify, Vesktop, Handy…)
    // and "system" (the shell, widgets, audio, daemons), per autostart.py's
    // `group`. Each entry carries `kind` (unit, hyprland or xdg); first the ones
    // that can be turned off, then the read only ones, each batch by name.
    readonly property var apps: _group("apps")
    readonly property var system: _group("system")
    function _group(group: string): var {
        const byName = (a, b) => a.name.localeCompare(b.name, "es");
        const tag = (list, kind) => list.filter(e => e.group === group).map(e => Object.assign({ kind: kind }, e));
        return tag(units, "unit").sort(byName).concat(tag(hyprland, "hyprland").concat(tag(xdg, "xdg")).sort(byName));
    }

    function find(unit: string): var {
        return units.find(u => u.unit === unit) ?? null;
    }
    function enabled(unit: string): bool {
        const p = pending[unit];
        if (p !== undefined)
            return p;
        return find(unit)?.enabled ?? false;
    }

    // Enables or disables a unit from the list (only those: the name does not go
    // from the IPC straight to systemctl).
    function setEnabled(unit: string, on: bool): bool {
        const u = find(unit);
        if (!u) {
            lastError = `not in the list: ${unit}`; // i18n: no
            return false;
        }
        if (u.protected) {
            lastError = `${unit} cannot be turned off from the shell`; // i18n: no
            return false;
        }
        if (enabled(unit) === on)
            return true;
        lastError = "";
        const next = Object.assign({}, pending);
        next[unit] = on;
        pending = next;
        toggles += 1;
        const proc = toggler.createObject(root, {
            unit: unit,
            want: on,
            command: ["systemctl", "--user", on ? "enable" : "disable", "--", unit]
        });
        proc.running = true;
        return true;
    }

    function _done(unit: string, want: bool, ok: bool, err: string) {
        if (!ok) {
            lastError = `systemctl ${want ? "enable" : "disable"} ${unit}: ${err || "failed"}`; // i18n: no
            console.warn("inicio:", lastError);
        }
        // The re-read says the real state; meanwhile, if it failed, it goes back.
        const next = Object.assign({}, pending);
        if (ok)
            next[unit] = want;
        else
            delete next[unit];
        pending = next;
        refresh();
    }

    function describe(): string {
        const on = units.filter(u => enabled(u.unit)).length;
        return `units=${units.length} enabled=${on} apps=${apps.length} system=${system.length} hyprland=${hyprland.length} xdg=${xdg.length} loading=${loading} reads=${reads} changes=${toggles} pending=${Object.keys(pending).length} error=${lastError || "-"}`;
    }
    function list(): string {
        const lines = [];
        for (const u of units)
            lines.push(`${enabled(u.unit) ? "[x]" : "[ ]"} ${u.unit}${u.protected ? " (protected)" : ""}${u.active ? " running" : ""}  ${u.name}`);
        for (const h of hyprland)
            lines.push(`[h] ${h.name}  ${h.command}`); // i18n: no
        for (const x of xdg)
            lines.push(`${x.starts ? "[x]" : "[ ]"} xdg ${x.file}  ${x.name}`); // i18n: no
        return lines.join("\n") || "empty"; // i18n: no
    }

    Process {
        id: reader

        command: ["python3", root.script]
        stdout: StdioCollector {
            onStreamFinished: {
                let data = null;
                try {
                    data = JSON.parse(text);
                } catch (e) {
                    root.lastError = `inicio.py: ${e}`; // i18n: no
                    console.warn("inicio:", root.lastError);
                    return;
                }
                root.units = data.units ?? [];
                root.hyprland = data.hyprland ?? [];
                root.xdg = data.xdg ?? [];
                // Pending items that already match what was read are released.
                const next = {};
                for (const unit in root.pending) {
                    const u = root.find(unit);
                    if (u && u.enabled !== root.pending[unit])
                        next[unit] = root.pending[unit];
                }
                root.pending = next;
                root.loaded = true;
                root.reads += 1;
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim() !== "")
                    console.warn("inicio.py:", text.trim());
            }
        }
        onExited: {
            if (root._again) {
                root._again = false;
                root.refresh();
            }
        }
    }

    Component {
        id: toggler

        Process {
            id: proc

            property string unit
            property bool want
            stderr: StdioCollector {
                id: err
            }
            onExited: code => {
                root._done(proc.unit, proc.want, code === 0, err.text.trim());
                proc.destroy();
            }
        }
    }

    // Read at startup, in another process: opening Settings does not wait.
    Component.onCompleted: refresh()
}
