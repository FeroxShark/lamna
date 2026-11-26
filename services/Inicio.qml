pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Lo que arranca con la sesión, para la sección "Apps de inicio" de la
// Configuración. Lo lee services/inicio.py en un proceso aparte:
//
//     units      units de usuario de graphical-session.target (las arranca
//                uwsm con la sesión) y de default.target (con el usuario)
//     hyprland   lo que corre hl.on("hyprland.start") en hyprland.lua
//     xdg        el autostart de XDG (~/.config/autostart, /etc/xdg/autostart)
//
// Solo las units se cambian, y solo de usuario: `systemctl --user enable` o
// `disable` (sin --now: vale para la próxima sesión, como en Windows; lo que
// está corriendo sigue corriendo). Nada de units de sistema ni sudo. Lo de
// Hyprland y XDG es de solo lectura.
//
// El cambio es optimista: el interruptor cambia en el acto; si systemctl
// falla, vuelve y `lastError` dice por qué. shell.service no se toca
// (protegida): sin el shell no hay desde dónde volver a prenderlo.
Singleton {
    id: root

    // Cada una: { unit, nombre, detalle, descripcion, target, estado,
    // habilitada, activa, protegida, tambien (de dónde más arranca la
    // misma app, si arranca de dos lados) }, y en las tres: grupo (apps o
    // sistema), icono (ruta en disco o ""), simbolo (Material Symbols, el
    // respaldo sin ícono).
    property var units: []
    property var hyprland: []
    property var xdg: []
    property bool loaded: false
    readonly property bool loading: reader.running
    property string lastError: ""
    property int reads: 0
    property int toggles: 0

    // Lo pedido que todavía no volvió de systemctl: unit → habilitada.
    property var pending: ({})

    readonly property string script: Quickshell.shellPath("services/inicio.py")

    function refresh() {
        if (reader.running) {
            _again = true;
            return;
        }
        reader.running = true;
    }
    property bool _again: false

    // Las de cada target, en el orden del script.
    readonly property var sessionUnits: units.filter(u => u.target === "graphical-session.target")
    readonly property var userUnits: units.filter(u => u.target === "default.target")

    // Lo mismo agrupado como lo ve Ferox: "apps" (Spotify, Vesktop, Handy…)
    // y "sistema" (el shell, widgets, audio, daemons), según `grupo` de
    // inicio.py. Cada entrada lleva `tipo` (unit, hyprland o xdg); primero
    // las que se pueden apagar, después las de solo lectura, cada tanda por
    // nombre.
    readonly property var apps: _group("apps")
    readonly property var sistema: _group("sistema")
    function _group(grupo: string): var {
        const byName = (a, b) => a.nombre.localeCompare(b.nombre, "es");
        const tag = (list, tipo) => list.filter(e => e.grupo === grupo).map(e => Object.assign({ tipo: tipo }, e));
        return tag(units, "unit").sort(byName).concat(tag(hyprland, "hyprland").concat(tag(xdg, "xdg")).sort(byName));
    }

    function find(unit: string): var {
        return units.find(u => u.unit === unit) ?? null;
    }
    function enabled(unit: string): bool {
        const p = pending[unit];
        if (p !== undefined)
            return p;
        return find(unit)?.habilitada ?? false;
    }

    // Habilita o deshabilita una unit de la lista (solo esas: el nombre no
    // sale del IPC directo a systemctl).
    function setEnabled(unit: string, on: bool): bool {
        const u = find(unit);
        if (!u) {
            lastError = `no está en la lista: ${unit}`; // i18n: no
            return false;
        }
        if (u.protegida) {
            lastError = `${unit} no se puede apagar desde el shell`; // i18n: no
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
            lastError = `systemctl ${want ? "enable" : "disable"} ${unit}: ${err || "falló"}`; // i18n: no
            console.warn("inicio:", lastError);
        }
        // El estado real lo dice la relectura; mientras, si falló, vuelve.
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
        return `units=${units.length} habilitadas=${on} apps=${apps.length} sistema=${sistema.length} hyprland=${hyprland.length} xdg=${xdg.length} leyendo=${loading} lecturas=${reads} cambios=${toggles} pendientes=${Object.keys(pending).length} error=${lastError || "-"}`;
    }
    function list(): string {
        const lines = [];
        for (const u of units)
            lines.push(`${enabled(u.unit) ? "[x]" : "[ ]"} ${u.unit}${u.protegida ? " (protegida)" : ""}${u.activa ? " corriendo" : ""}  ${u.nombre}`);
        for (const h of hyprland)
            lines.push(`[h] ${h.nombre}  ${h.comando}`); // i18n: no
        for (const x of xdg)
            lines.push(`${x.arranca ? "[x]" : "[ ]"} xdg ${x.archivo}  ${x.nombre}`); // i18n: no
        return lines.join("\n") || "vacío"; // i18n: no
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
                // Lo pendiente que ya coincide con lo leído se suelta.
                const next = {};
                for (const unit in root.pending) {
                    const u = root.find(unit);
                    if (u && u.habilitada !== root.pending[unit])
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

    // Se lee al arrancar, en otro proceso: abrir la Configuración no espera.
    Component.onCompleted: refresh()
}
