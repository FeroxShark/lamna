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
// Eso es lo que se muestra (`shown`, pedido de Ferox 2026-10-07: los vacíos
// no se ven). Los bloques por monitor (1-10, 11-25, 26-40) salen de las
// workspace rules del compositor (`hyprctl workspacerules -j`, se vuelven a
// leer con `configreloaded`) y dan `spare`: los vacíos del bloque que no se
// muestran, de menor a mayor. La vista los usa como equilibrador: agrega los
// que hagan falta a la izquierda para que la hora quede centrada.
//
//     Workspaces.of("DP-1")
//         { ids: [15, 16], active: 16,
//           shown: [{ id: 15, windows: [{ class: "kitty", address }, ...] }, { id: 16, windows: [...] }],
//           spare: [11, 12, 13, 14, 17, 18, 19, 20] }
//     Workspaces.goTo(16)                  cambia a ese workspace
//     Workspaces.focused                   "0x5585…", la ventana enfocada ("" ninguna)
//     Workspaces.focusWindow(address)      le da el foco a esa ventana
Singleton {
    id: root

    // { salida: { lo, hi } }: el bloque de workspaces de cada monitor según
    // las workspace rules. Vacío hasta que hyprctl responde: mientras tanto
    // no hay vacíos de reserva (`spare` queda vacío).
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
            out[ws].push({ class: klass, address: hex(tl.address) });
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

    // Los que se muestran: los ocupados y el activo, ordenados. Un ocupado
    // de otro bloque no es de este monitor por mucho que Hyprland lo haya
    // traído: igual se muestra, porque está acá.
    function shownFor(ids: var, active: int): var {
        const want = new Set(ids);
        if (active > 0)
            want.add(active);
        return Array.from(want).sort((a, b) => a - b).map(id => ({ id: id, windows: windows[id] ?? [] }));
    }

    // { salida: id }: el workspace activo de cada monitor según `hyprctl
    // monitors`, al arrancar y con cada recarga. Quickshell 0.3.1 deja en
    // null el `activeWorkspace` de los monitores que no tienen el foco hasta
    // que reciben un evento (medido 2026-10-07: los laterales quedaban sin
    // activo); mientras tanto vale esto.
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

    // Los vacíos del bloque de `output` que no se muestran, de menor a
    // mayor: la reserva del equilibrador. Sin bloque conocido, ninguno.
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

    // Lo de un monitor, nunca undefined.
    function of(output: string): var {
        return byMonitor[output] ?? empty;
    }

    // La dirección de la ventana enfocada, con "0x" como la da hyprctl
    // (Quickshell la da sin), o "" si no hay ninguna. Sale del evento
    // activewindowv2: sin polling. Quickshell 0.3.1 deja `activeToplevel` en
    // null hasta el primer evento (medido 2026-10-08); mientras tanto vale
    // lo que dijo `hyprctl activewindow` al arrancar.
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
                    // Sin ventana enfocada hyprctl da "{}" o nada: queda "".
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

    // Hyprland 0.56 recibe los dispatchers en Lua (hl.dsp.*): "workspace N"
    // pelado ya no vale.
    function goTo(id: int) {
        Hyprland.dispatch(`hl.dsp.focus({ workspace = ${id} })`); // i18n: no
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
            if (event.name === "activewindowv2")
                root.focusEvented = true;
            if (event.name === "configreloaded")
                rules.reload();
            if (event.name === "configreloaded" || event.name === "monitoradded")
                monitorsQuery.running = true;
        }
    }
}
