pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Workspaces de Hyprland, por monitor. Datos reales: salen de
// Quickshell.Hyprland, que sigue los eventos de socket2.
//
// Hyprland solo mantiene vivo un workspace si tiene ventanas o está activo
// en algún monitor, así que `Hyprland.workspaces` ya es "ocupados + activo".
// Los bloques por monitor (1-10, 11-25, 26-40) salen de las workspace rules
// del compositor (`hyprctl workspacerules -j`, se vuelven a leer con
// `configreloaded`): el elemento muestra siempre los primeros N del bloque
// de cada monitor (`fixedMain` en el principal, `fixedSide` en los otros),
// estén ocupados o no, y además cualquier ocupado o activo que esté más
// allá, al final, mientras exista (pedido de Ferox, 2026-10-06).
//
//     Workspaces.of("HDMI-A-1")
//         { ids: [15, 16], active: 16,
//           shown: [{ id: 11, windows: [] }, { id: 12, windows: [] }, { id: 13, windows: [] },
//                   { id: 15, windows: [{ class: "kitty", address }, ...] }, { id: 16, windows: [...] }] }
//     Workspaces.goTo(16)                  cambia a ese workspace
Singleton {
    id: root

    // Cuántos workspaces se muestran siempre, por monitor.
    readonly property string mainOutput: Quickshell.env("SHELL_MAIN_OUTPUT") || "HDMI-A-1"
    readonly property int fixedMain: 3
    readonly property int fixedSide: 5

    function fixedCount(output: string): int {
        return output === mainOutput ? fixedMain : fixedSide;
    }

    // { salida: { lo, hi } }: el bloque de workspaces de cada monitor según
    // las workspace rules. Vacío hasta que hyprctl responde: mientras tanto
    // se muestran solo los ocupados, como antes.
    property var blocks: ({})
    readonly property bool blocksReady: Object.keys(blocks).length > 0

    // { id de workspace: [{ class, address }] }: las ventanas de cada
    // workspace, en todos los monitores. La clase sale del último `clients`
    // (Services.Clients lo refresca con cada evento de geometría) o, si
    // todavía no llegó, del app id de Wayland.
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
            out[ws].push({ class: klass, address: tl.address });
        }
        return out;
    }

    // { nombre de salida: { ids: [ocupados, ordenados], active: id, shown } }.
    // Es un solo objeto que se rehace entero con cada cambio, así que un
    // binding sobre byMonitor[nombre] se entera de todo. Nunca pasa de unas
    // decenas de workspaces: rehacerlo cuesta nada.
    readonly property var byMonitor: {
        const out = {};
        const list = Hyprland.workspaces.values;
        for (let i = 0; i < list.length; i++) {
            const ws = list[i];
            // Los especiales (id negativo) no son del elemento. Sin monitor
            // todavía (recién creado, Quickshell lo está consultando) no se
            // sabe dónde va: entra en la próxima pasada.
            if (ws.id <= 0 || !ws.monitor)
                continue;
            const name = ws.monitor.name;
            if (!out[name])
                out[name] = { ids: [], active: -1, shown: [] };
            out[name].ids.push(ws.id);
        }
        const monitors = Hyprland.monitors.values;
        for (let i = 0; i < monitors.length; i++) {
            const mon = monitors[i];
            const active = mon.activeWorkspace?.id ?? -1;
            if (!out[mon.name])
                out[mon.name] = { ids: [], active: -1, shown: [] };
            out[mon.name].active = active;
        }
        for (const name in out) {
            const m = out[name];
            m.ids.sort((a, b) => a - b);
            m.shown = shownFor(name, m.ids, m.active);
        }
        return out;
    }

    // Los que se muestran en `output`: los primeros N del bloque, más los
    // ocupados (y el activo) que estén después, ordenados. Sin bloque
    // conocido, los ocupados y el activo, como antes.
    function shownFor(output: string, ids: var, active: int): var {
        const want = new Set(ids);
        if (active > 0)
            want.add(active);
        const block = blocks[output];
        if (block) {
            const n = Math.min(fixedCount(output), block.hi - block.lo + 1);
            for (let id = block.lo; id < block.lo + n; id++)
                want.add(id);
            // Un ocupado de otro bloque no es de este monitor por mucho que
            // Hyprland lo haya traído: igual se muestra, porque está acá.
        }
        return Array.from(want).sort((a, b) => a - b).map(id => ({ id: id, windows: windows[id] ?? [] }));
    }

    readonly property var empty: ({ ids: [], active: -1, shown: [] })

    // Lo de un monitor, nunca undefined.
    function of(output: string): var {
        return byMonitor[output] ?? empty;
    }

    // Hyprland 0.56 recibe los dispatchers en Lua (hl.dsp.*): "workspace N"
    // pelado ya no vale.
    function goTo(id: int) {
        Hyprland.dispatch(`hl.dsp.focus({ workspace = ${id} })`);
    }

    // Las workspace rules, para armar los bloques. Solo cuentan las reglas
    // con un número de workspace y un monitor.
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
                console.warn(`hyprctl workspacerules terminó con código ${code}`);
            if (stale) {
                stale = false;
                running = true;
            }
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event: HyprlandEvent) {
            if (event.name === "configreloaded")
                rules.reload();
        }
    }
}
