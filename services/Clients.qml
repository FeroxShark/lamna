pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland

// Las ventanas de Hyprland que están a la vista en cada monitor: las del
// workspace activo, con su rectángulo en coordenadas del monitor. Datos
// reales por eventos de socket2 (Quickshell.Hyprland), sin polling: cada
// evento que puede mover o cambiar de tamaño una ventana (abrir, cerrar,
// mover de workspace, flotar, pantalla completa, grupos, recarga de config)
// vuelve a pedir `clients` una sola vez por ráfaga.
//
// Lo que Hyprland no avisa no se ve: arrastrar o cambiar de tamaño una
// flotante con el mouse no emite evento, así que esa geometría se actualiza
// recién con el siguiente evento.
//
//     Clients.of("HDMI-A-1")                 [{ x, y, w, h, floating, fullscreen, address, cls, title }]
//     Clients.covers("HDMI-A-1", rect)       alguna de esas se cruza con rect
Singleton {
    id: root

    // Eventos que pueden cambiar la geometría de alguna ventana.
    readonly property list<string> geometryEvents: ["openwindow", "closewindow", "movewindow", "movewindowv2", "changefloatingmode", "fullscreen", "pin", "togglegroup", "moveintogroup", "moveoutofgroup", "configreloaded", "monitoradded", "monitorremoved", "moveworkspace"]

    // { salida: [rectángulos del workspace activo de ese monitor] }. Se
    // rehace entero con cada cambio (ventanas, geometría, workspace activo,
    // monitores): nunca pasa de unas decenas de ventanas.
    readonly property var byMonitor: {
        const out = {};
        const active = {};
        const origin = {};
        const monitors = Hyprland.monitors.values;
        for (let i = 0; i < monitors.length; i++) {
            const mon = monitors[i];
            out[mon.name] = [];
            // Sin foco, Quickshell lo deja en null hasta un evento: el de
            // hyprctl monitors (Workspaces.monitorsActive), como la vista.
            active[mon.name] = mon.activeWorkspace?.id ?? Workspaces.monitorsActive[mon.name] ?? -1;
            origin[mon.name] = { x: mon.x, y: mon.y };
        }
        const list = Hyprland.toplevels.values;
        for (let i = 0; i < list.length; i++) {
            const tl = list[i];
            const name = tl.monitor?.name;
            const ws = tl.workspace?.id ?? -1;
            if (!name || !(name in out) || ws !== active[name])
                continue;
            const info = tl.lastIpcObject;
            if (!info || !info.at || !info.size)
                continue;
            out[name].push({
                x: info.at[0] - origin[name].x,
                y: info.at[1] - origin[name].y,
                w: info.size[0],
                h: info.size[1],
                floating: !!info.floating,
                fullscreen: info.fullscreen || 0, // 0 ninguno, 1 maximizada, 2 pantalla completa
                address: tl.address,
                cls: info.class || "",
                title: info.title || ""
            });
        }
        return out;
    }

    readonly property var empty: []

    // Las de un monitor, nunca undefined.
    function of(output: string): var {
        return byMonitor[output] ?? empty;
    }

    // Alguna ventana a la vista en `output` se cruza con `r` (coordenadas
    // del monitor).
    function covers(output: string, r: rect): bool {
        const list = of(output);
        for (let i = 0; i < list.length; i++) {
            const c = list[i];
            if (c.x < r.x + r.width && c.x + c.w > r.x && c.y < r.y + r.height && c.y + c.h > r.y)
                return true;
        }
        return false;
    }

    // Hay una ventana en pantalla completa (no maximizada) en `output`. Las
    // capas overlay del shell se desmapean ahí: mapeadas, aunque sean
    // transparentes, Hyprland no hace direct scanout ni tearing
    // (`solitaryBlockedBy: OVERLAYS`) y el juego pierde rendimiento.
    function fullscreenOn(output: string): bool {
        const list = of(output);
        for (let i = 0; i < list.length; i++)
            if (list[i].fullscreen >= 2)
                return true;
        return false;
    }

    function describe(output: string): string {
        return of(output).map(c => `${c.x},${c.y} ${c.w}x${c.h}${c.floating ? " flot" : ""}${c.fullscreen ? " fs=" + c.fullscreen : ""}`).join(" | ") || "-";
    }

    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent) {
            if (root.geometryEvents.indexOf(event.name) >= 0)
                Qt.callLater(Hyprland.refreshToplevels);
        }
    }
}
