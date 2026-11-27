pragma Singleton

import QtQuick
import Quickshell
import qs.glass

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
//     Clients.of("DP-1")                 [{ x, y, w, h, floating, fullscreen, address, cls, title }]
//     Clients.covers("DP-1", rect)       alguna de esas se cruza con rect
Singleton {
    id: root

    // { salida: [rectángulos del workspace activo de ese monitor] }: los
    // calcula qs.vidrio/Visibles (el vidrio líquido los usa para saber si lo
    // de atrás es el fondo), con el workspace activo de hyprctl monitors como
    // respaldo mientras Quickshell no lo sabe (sin foco queda en null).
    readonly property var byMonitor: VisibleWindows.byMonitor
    Binding {
        target: VisibleWindows
        property: "activeFallback"
        value: Workspaces.monitorsActive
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
        return of(output).map(c => `${c.x},${c.y} ${c.w}x${c.h}${c.floating ? " float" : ""}${c.fullscreen ? " fs=" + c.fullscreen : ""}`).join(" | ") || "-";
    }
}
