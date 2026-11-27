pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Hyprland workspaces, per monitor. Real data: it comes from
// Quickshell.Hyprland, which follows the socket2 events.
//
// Hyprland only keeps a workspace alive if it has windows or is active on
// some monitor, so `Hyprland.workspaces` is already "occupied + active".
// That is what is shown (`shown`, Ferox request 2026-10-07: empty ones are
// not seen). The per-monitor blocks (1-10, 11-25, 26-40) come from the
// compositor's workspace rules (`hyprctl workspacerules -j`, re-read on
// `configreloaded`) and give `spare`: the block's empty ones that are not
// shown, lowest first. The view uses them as a balancer: it adds as many as
// needed on the left so the clock stays centered.
//
//     Workspaces.of("DP-1")
//         { ids: [15, 16], active: 16,
//           shown: [{ id: 15, windows: [{ class: "kitty", address }, ...] }, { id: 16, windows: [...] }],
//           spare: [11, 12, 13, 14, 17, 18, 19, 20] }
//     Workspaces.goTo(16)                  switches to that workspace
//     Workspaces.focused                   "0x5585…", the focused window ("" none)
//     Workspaces.focusWindow(address)      gives that window focus
Singleton {
    id: root

    // { output: { lo, hi } }: each monitor's workspace block per the workspace
    // rules. Empty until hyprctl answers: meanwhile there are no spare empties
    // (`spare` stays empty).
    property var blocks: ({})
    readonly property bool blocksReady: Object.keys(blocks).length > 0

    // { workspace id: [{ class, address }] }: the windows of each workspace, on
    // all monitors. The class comes from the last `clients` (Services.Clients
    // refreshes it on every geometry event) or, if not arrived yet, from the
    // Wayland app id.
    readonly property var windows: {
        const out = {};
        const list = Hyprland.toplevels.values;
        for (let i = 0; i < list.length; i++) {
            const tl = list[i];
            const ws = tl.workspace?.id ?? -1;
            if (ws <= 0)
                continue;
            const info = tl.lastIpcObject ?? {};
            const klass = info.class || info.initialClass || tl.wayland?.appId || "";
            if (!out[ws])
                out[ws] = [];
            out[ws].push({ class: klass, address: hex(tl.address) });
        }
        return out;
    }

    // { output name: { ids: [occupied, sorted], active: id, shown } }. It is a
    // single object rebuilt whole on every change, so a binding on
    // byMonitor[name] learns of everything. Never more than a few dozen
    // workspaces: rebuilding it costs nothing.
    readonly property var byMonitor: {
        const out = {};
        const list = Hyprland.workspaces.values;
        for (let i = 0; i < list.length; i++) {
            const ws = list[i];
            // Special ones (negative id) are not part of this. Without a monitor yet
            // (just created, Quickshell is querying it) it is unknown where it goes: it
            // enters on the next pass.
            if (ws.id <= 0 || !ws.monitor)
                continue;
            const name = ws.monitor.name;
            if (!out[name])
                out[name] = { ids: [], active: -1, shown: [], spare: [] };
            out[name].ids.push(ws.id);
        }
        const monitors = Hyprland.monitors.values;
        for (let i = 0; i < monitors.length; i++) {
            const mon = monitors[i];
            const active = mon.activeWorkspace?.id ?? monitorsActive[mon.name] ?? -1;
            if (!out[mon.name])
                out[mon.name] = { ids: [], active: -1, shown: [], spare: [] };
            out[mon.name].active = active;
        }
        for (const name in out) {
            const m = out[name];
            m.ids.sort((a, b) => a - b);
            m.shown = shownFor(m.ids, m.active);
            m.spare = spareFor(name, m.shown);
        }
        return out;
    }

    // The shown ones: occupied and active, sorted. An occupied one from another
    // block does not belong to this monitor however much Hyprland brought it:
    // it is shown anyway, because it is here.
    function shownFor(ids: var, active: int): var {
        const want = new Set(ids);
        if (active > 0)
            want.add(active);
        return Array.from(want).sort((a, b) => a - b).map(id => ({ id: id, windows: windows[id] ?? [] }));
    }

    // { output: id }: the active workspace of each monitor per
    // `hyprctl monitors`, at startup and on every reload. Quickshell 0.3.1
    // leaves `activeWorkspace` null on unfocused monitors until they receive an
    // event (measured 2026-10-07: the side ones had no active one); meanwhile
    // this counts.
    property var monitorsActive: ({})

    Process {
        id: monitorsQuery

        command: ["hyprctl", "-j", "monitors"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const out = {};
                try {
                    for (const m of JSON.parse(text))
                        out[m.name] = m.activeWorkspace?.id ?? -1;
                } catch (e) {
                    console.warn("Workspaces: monitors ilegible:", e);
                }
                root.monitorsActive = out;
            }
        }
    }

    // The empty ones of `output`'s block that are not shown, lowest first: the
    // balancer's reserve. Without a known block, none.
    function spareFor(output: string, shown: var): var {
        const block = blocks[output];
        if (!block)
            return [];
        const used = new Set(shown.map(s => s.id));
        const out = [];
        for (let id = block.lo; id <= block.hi; id++) {
            if (!used.has(id))
                out.push(id);
        }
        return out;
    }

    readonly property var empty: ({ ids: [], active: -1, shown: [], spare: [] })

    // A monitor's data, never undefined.
    function of(output: string): var {
        return byMonitor[output] ?? empty;
    }

    // The focused window's address, with "0x" as hyprctl gives it (Quickshell
    // gives it without), or "" if there is none. Comes from the activewindowv2
    // event: no polling. Quickshell 0.3.1 leaves `activeToplevel` null until the
    // first event (measured 2026-10-08); meanwhile what `hyprctl activewindow`
    // said at startup counts.
    readonly property string focused: Hyprland.activeToplevel ? hex(Hyprland.activeToplevel.address) : focusEvented ? "" : initialFocused
    property string initialFocused: ""
    property bool focusEvented: false

    Process {
        command: ["hyprctl", "-j", "activewindow"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.initialFocused = JSON.parse(text).address ?? "";
                } catch (e) {
                    // Without a focused window hyprctl gives "{}" or nothing: it stays "".
                }
            }
        }
    }

    function hex(address: string): string {
        return address.startsWith("0x") ? address : "0x" + address;
    }

    function focusWindow(address: string) {
        if (address !== "")
            Hyprland.dispatch(`hl.dsp.focus({ window = "address:${hex(address)}" })`); // i18n: no
    }

    // Hyprland 0.56 takes dispatchers in Lua (hl.dsp.*): a bare "workspace N" no
    // longer works.
    function goTo(id: int) {
        Hyprland.dispatch(`hl.dsp.focus({ workspace = ${id} })`); // i18n: no
    }

    // The workspace rules, to build the blocks. Only rules with a workspace
    // number and a monitor count.
    Process {
        id: rules

        property bool stale: false

        function reload() {
            if (running)
                stale = true;
            else
                running = true;
        }

        command: ["hyprctl", "-j", "workspacerules"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const out = {};
                let list = [];
                try {
                    list = JSON.parse(text);
                } catch (e) {
                    console.warn("Workspaces: workspacerules ilegible:", e);
                }
                for (const rule of list) {
                    const id = parseInt(rule.workspaceString, 10);
                    if (!rule.monitor || isNaN(id) || String(id) !== String(rule.workspaceString).trim())
                        continue;
                    const b = out[rule.monitor] ?? { lo: id, hi: id };
                    b.lo = Math.min(b.lo, id);
                    b.hi = Math.max(b.hi, id);
                    out[rule.monitor] = b;
                }
                root.blocks = out;
            }
        }
        onExited: code => {
            if (code !== 0)
                console.warn(`hyprctl workspacerules exited with code ${code}`);
            if (stale) {
                stale = false;
                running = true;
            }
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event: HyprlandEvent) {
            if (event.name === "activewindowv2")
                root.focusEvented = true;
            if (event.name === "configreloaded")
                rules.reload();
            if (event.name === "configreloaded" || event.name === "monitoradded")
                monitorsQuery.running = true;
        }
    }
}
