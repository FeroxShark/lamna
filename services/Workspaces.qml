pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland

// Workspaces de Hyprland, por monitor. Datos reales: salen de
// Quickshell.Hyprland, que sigue los eventos de socket2.
//
// Hyprland solo mantiene vivo un workspace si tiene ventanas o está activo
// en algún monitor, así que `Hyprland.workspaces` ya es "ocupados + activo".
// Los bloques por monitor (1-10, 11-25, 26-40) no están acá: cada workspace
// ya sabe en qué monitor vive, y por eso se agrupan por `monitor.name`.
//
//     Workspaces.byMonitor["HDMI-A-1"]    { ids: [15, 16], active: 16 }
//     Workspaces.goTo(16)                  cambia a ese workspace
Singleton {
    id: root

    // { nombre de salida: { ids: [ordenados], active: id } }. Es un solo
    // objeto que se rehace entero con cada cambio, así que un binding sobre
    // byMonitor[nombre] se entera de todo. Nunca pasa de unas decenas de
    // workspaces: rehacerlo cuesta nada.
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
                out[name] = { ids: [], active: -1 };
            out[name].ids.push(ws.id);
        }
        const monitors = Hyprland.monitors.values;
        for (let i = 0; i < monitors.length; i++) {
            const mon = monitors[i];
            const active = mon.activeWorkspace?.id ?? -1;
            if (!out[mon.name])
                out[mon.name] = { ids: [], active: -1 };
            out[mon.name].active = active;
        }
        for (const name in out)
            out[name].ids.sort((a, b) => a - b);
        return out;
    }

    readonly property var empty: ({ ids: [], active: -1 })

    // Lo de un monitor, nunca undefined.
    function of(output: string): var {
        return byMonitor[output] ?? empty;
    }

    // Hyprland 0.56 recibe los dispatchers en Lua (hl.dsp.*): "workspace N"
    // pelado ya no vale.
    function goTo(id: int) {
        Hyprland.dispatch(`hl.dsp.focus({ workspace = ${id} })`);
    }
}
