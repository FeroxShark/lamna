pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.theme

// El cruce del cursor de un monitor a otro, para el efecto de cursorfx/
// (Ferox 2026-10-21).
//
//     CursorFx.enabled        el modo no es Apagado y el modo gamer no está prendido
//     CursorFx.crossed(...)   señal: entró a `enters` viniendo de `leaves`, por
//                             el borde `edge` (0 izquierda, 1 derecha, 2 arriba,
//                             3 abajo) de `enters`, a la altura (o a lo ancho)
//                             `along`, en coordenadas del layout
//     CursorFx.test(name)     el mismo evento sin mover el mouse (el botón
//                             Probar y `ipc call cursorfx probar`)
//
// Sin sondeo: nada corre hasta que Hyprland avisa que cambió el monitor
// enfocado. Entonces se le pide la posición del cursor a `hyprctl cursorpos`
// (un proceso corto, asíncrono) y solo cuenta como cruce si está pegado al
// borde que comparte con otro monitor (a menos de `Theme.cursorFxReach`): un
// cambio de foco por atajo de teclado deja el cursor en el centro del otro
// monitor y no dispara. Qué borde y a qué altura salen de la geometría de los
// monitores, así que sirve también con monitores arriba y abajo.
Singleton {
    id: root

    readonly property bool enabled: Settings.cursorMode !== "off" && !Gamer.active

    signal crossed(string enters, string leaves, int edge, real along)

    // De 0 a 100 de la Configuración a lo que usa el efecto.
    readonly property real sizeFactor: Theme.cursorFxSizeMin + (1 - Theme.cursorFxSizeMin) * 2 * Settings.cursorSize / 100
    readonly property real alphaFactor: Theme.cursorFxAlphaMin + (1 - Theme.cursorFxAlphaMin) * Settings.cursorIntensity / 100
    // La duración en % a un factor sobre el `response` de los resortes.
    readonly property real durationFactor: Settings.cursorDuration / 100
    readonly property real glowFactor: 0.5 + Settings.cursorIntensity / 100
    readonly property color color: Settings.cursorColor === "white" ? "#ffffff" : Settings.cursorColor === "accent" ? Theme.accent : Settings.cursorColor

    property int crossings: 0
    property string lastEvent: "-"

    // El monitor enfocado antes del cambio, y a cuál se pasó.
    property string _from: ""
    property string _to: ""

    // El monitor enfocado ahora (donde está el cursor, salvo que se enfocara
    // con el teclado).
    function focusedName(): string {
        return Hyprland.focusedMonitor?.name ?? Settings.mainScreenName;
    }

    function screenNamed(name: string): var {
        return Quickshell.screens.find(s => s.name === name) ?? null;
    }

    // Si `n` y `s` se tocan por un borde y el cursor (cx, cy) está sobre el
    // tramo que comparten, a menos de `reach` de ese borde de `n`: cuál borde
    // y a qué distancia. null si no.
    function _edgeBetween(n: var, s: var, cx: real, cy: real, reach: real): var {
        const tol = 2;
        const inY = cy >= Math.max(n.y, s.y) && cy < Math.min(n.y + n.height, s.y + s.height);
        const inX = cx >= Math.max(n.x, s.x) && cx < Math.min(n.x + n.width, s.x + s.width);
        let best = null;
        const tries = [
            {
                edge: 0,
                ok: inY && Math.abs(s.x + s.width - n.x) <= tol,
                dist: cx - n.x,
                along: cy
            },
            {
                edge: 1,
                ok: inY && Math.abs(n.x + n.width - s.x) <= tol,
                dist: n.x + n.width - cx,
                along: cy
            },
            {
                edge: 2,
                ok: inX && Math.abs(s.y + s.height - n.y) <= tol,
                dist: cy - n.y,
                along: cx
            },
            {
                edge: 3,
                ok: inX && Math.abs(n.y + n.height - s.y) <= tol,
                dist: n.y + n.height - cy,
                along: cx
            }
        ];
        for (const t of tries)
            if (t.ok && t.dist >= -tol && t.dist <= reach && (!best || t.dist < best.dist))
                best = t;
        return best;
    }

    function _resolve(cx: real, cy: real) {
        const n = screenNamed(_to);
        if (!n)
            return;
        let best = null;
        for (const s of Quickshell.screens) {
            if (s.name === n.name)
                continue;
            const e = _edgeBetween(n, s, cx, cy, Theme.cursorFxReach);
            // Con empate, el monitor del que venía.
            if (e && (!best || e.dist < best.e.dist || (e.dist === best.e.dist && s.name === _from)))
                best = { e: e, leaves: s.name };
        }
        if (!best)
            return;
        crossings += 1;
        lastEvent = `${best.leaves}->${n.name} borde=${best.e.edge} a=${Math.round(best.e.along)}`;
        crossed(n.name, best.leaves, best.e.edge, best.e.along);
    }

    // El mismo evento sin mover el mouse: en el monitor `name`, por el borde
    // que comparte con otro (el primero que encuentre) y a 40 % del tramo
    // compartido. Sin vecinos, por la izquierda y sin eco.
    function test(name: string): bool {
        if (!enabled)
            return false;
        const n = screenNamed(name) ?? Quickshell.screens[0];
        if (!n)
            return false;
        for (const s of Quickshell.screens) {
            if (s.name === n.name)
                continue;
            const x0 = Math.max(n.x, s.x);
            const x1 = Math.min(n.x + n.width, s.x + s.width);
            const y0 = Math.max(n.y, s.y);
            const y1 = Math.min(n.y + n.height, s.y + s.height);
            const tol = 2;
            let edge = -1;
            if (y1 > y0 && Math.abs(s.x + s.width - n.x) <= tol)
                edge = 0;
            else if (y1 > y0 && Math.abs(n.x + n.width - s.x) <= tol)
                edge = 1;
            else if (x1 > x0 && Math.abs(s.y + s.height - n.y) <= tol)
                edge = 2;
            else if (x1 > x0 && Math.abs(n.y + n.height - s.y) <= tol)
                edge = 3;
            if (edge < 0)
                continue;
            const along = edge < 2 ? y0 + (y1 - y0) * 0.4 : x0 + (x1 - x0) * 0.4;
            lastEvent = `prueba ${s.name}->${n.name} borde=${edge} a=${Math.round(along)}`;
            crossed(n.name, s.name, edge, along);
            return true;
        }
        lastEvent = `prueba ${n.name} sin vecinos`; // i18n: no
        crossed(n.name, "", 0, n.y + n.height * 0.4);
        return true;
    }

    function describe(): string {
        return `activo=${enabled} modo=${Settings.cursorMode} color=${Settings.cursorColor} intensidad=${Settings.cursorIntensity} tamano=${Settings.cursorSize} duracion=${Settings.cursorDuration} cruces=${crossings} ultimo=${lastEvent}`;
    }

    Connections {
        target: Hyprland

        function onFocusedMonitorChanged() {
            const name = Hyprland.focusedMonitor?.name ?? "";
            if (name === "" || name === root._to)
                return;
            root._from = root._to;
            root._to = name;
            if (root._from !== "" && root.enabled && !pos.running)
                pos.running = true;
        }
    }

    Process {
        id: pos

        command: ["hyprctl", "cursorpos", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let p = null;
                try {
                    p = JSON.parse(text);
                } catch (e) {
                    return;
                }
                if (typeof p?.x === "number" && typeof p?.y === "number")
                    root._resolve(p.x, p.y);
            }
        }
    }
}
