pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs.i18n

// La batería de los periféricos inalámbricos (Ferox 2026-11-10: el mouse
// Logitech PRO X y los auriculares HyperX), de dos fuentes:
//   - UPower, por eventos de D-Bus, sin polling. La de una notebook no cuenta.
//   - `services/auriculares.py` para los auriculares USB que UPower no ve:
//     el JSON de `headsetcontrol -b -o json` más los que headsetcontrol no
//     soporta, leídos por hidraw (HyperX Cloud Flight S, 0951:16ea). Un
//     Process asíncrono al arrancar y cada `headsetPollMs`; un auricular
//     apagado no aparece.
// La pastilla revelada muestra todos (la pieza "bateria" de MaquetaA) y, al
// bajar de `low` y de `critical`, sale una notificación por dispositivo, una
// vez por descarga: se rearma al cargar o al pasar `rearm`.
//
// Además (Ferox 2026-11-11, como el widget de pilas de widgets-reactivos):
//   - un periférico que se apaga sigue en la lista con `off: true` y su
//     última lectura (la pastilla lo muestra atenuado). Lo último de cada
//     uno sale de lo visto en esta sesión o, si no, de lo que guardó el
//     widget (services/pilas.py);
//   - `hours`: horas de uso hasta la próxima carga, la estimación del widget
//     (services/pilas.py importa la suya; acá no se recalcula), por `kind`.
//
//     Bateria.devices      [{ name, kind, level (0..1), charging, key, off,
//                          hours (o -1) }], en
//                          orden estable: por `kind` (mouse, headset,
//                          keyboard, gamepad, phone, other) y nombre, nunca
//                          por nivel, para que no salten de lugar
//     Bateria.present      hay algún periférico con batería
//     Bateria.lowest       el de menos nivel, o null
//     Bateria.describe()
//
// SHELL_BATERIA_FALSA=N (run.sh) reemplaza a los reales por N dispositivos
// falsos de distintos tipos y niveles, y apaga los avisos: es para probar la
// pastilla.
Singleton {
    id: root

    readonly property real low: 0.15
    readonly property real critical: 0.05
    readonly property real rearm: 0.20
    readonly property int headsetPollMs: 60000
    // Lo del widget (última lectura y estimación): cada minuto.
    readonly property int estimatePollMs: 60000
    // El mismo corte que el widget: 40 min sin lectura = apagado.
    readonly property int widgetFreshS: 2400

    readonly property string _fakeEnv: Quickshell.env("SHELL_FAKE_BATTERY") || Quickshell.env("SHELL_BATERIA_FALSA") || "" // lang-check: no
    readonly property int fakeCount: Math.max(0, parseInt(_fakeEnv || "0", 10) || 0)
    readonly property var kindOrder: ["mouse", "headset", "keyboard", "gamepad", "phone", "other"]

    // Los de headsetcontrol: { name, kind: "headset", level, charging, key }.
    property var headsets: []

    function kindOf(type: int): string {
        switch (type) {
        case UPowerDeviceType.Mouse:
            return "mouse";
        case UPowerDeviceType.Headset:
        case UPowerDeviceType.Headphones:
            return "headset";
        case UPowerDeviceType.Keyboard:
            return "keyboard";
        case UPowerDeviceType.GamingInput:
            return "gamepad";
        case UPowerDeviceType.Phone:
            return "phone";
        default:
            return "other";
        }
    }

    function _fromUPower(): var {
        const out = [];
        const list = UPower.devices.values;
        for (let i = 0; i < list.length; i++) {
            const d = list[i];
            if (!d || d.isLaptopBattery || !d.isPresent || d.type === UPowerDeviceType.LinePower || d.type === UPowerDeviceType.Battery || d.type === UPowerDeviceType.Unknown)
                continue;
            // UPower da 0..100 en algunos dispositivos y Quickshell 0..1.
            const level = d.percentage > 1 ? d.percentage / 100 : d.percentage;
            out.push({
                name: d.model || I18n.tr("Device"),
                kind: kindOf(d.type),
                level: level,
                charging: d.state === UPowerDeviceState.Charging || d.state === UPowerDeviceState.FullyCharged,
                key: d.nativePath
            });
        }
        return out;
    }

    function _fake(n: int): var {
        const set = [
            { name: "Logitech PRO X", kind: "mouse", level: 0.72, charging: false },  // i18n: no
            { name: "HyperX Cloud Flight S", kind: "headset", level: 0.41, charging: false },  // i18n: no
            { name: I18n.tr("Keyboard"), kind: "keyboard", level: 0.12, charging: false },
            { name: I18n.tr("Gamepad"), kind: "gamepad", level: 0.88, charging: true },
            { name: I18n.tr("Phone"), kind: "phone", level: 0.55, charging: false },
            { name: I18n.tr("Stylus"), kind: "other", level: 0.30, charging: false }
        ];
        const out = [];
        for (let i = 0; i < n; i++) {
            const t = set[i % set.length];
            const round = Math.floor(i / set.length);
            out.push({
                name: round > 0 ? `${t.name} ${round + 1}` : t.name,
                kind: t.kind,
                level: t.level,
                charging: t.charging,
                key: `falso:${i}`
            });
        }
        return out;
    }

    function _byKind(a: var, b: var): int {
        const ka = kindOrder.indexOf(a.kind);
        const kb = kindOrder.indexOf(b.kind);
        if (ka !== kb)
            return ka - kb;
        return a.name < b.name ? -1 : a.name > b.name ? 1 : a.key < b.key ? -1 : a.key > b.key ? 1 : 0;
    }

    // Los prendidos ahora.
    readonly property var live: {
        if (fakeCount > 0)
            return _fake(fakeCount);
        const out = _fromUPower();
        // Un auricular que UPower ya ve no se cuenta dos veces.
        for (const h of headsets) {
            const mine = h.name.toLowerCase();
            if (!out.some(d => d.kind === "headset" && (d.name.toLowerCase().indexOf(mine) >= 0 || mine.indexOf(d.name.toLowerCase()) >= 0)))
                out.push(h);
        }
        out.sort(_byKind);
        return out;
    }
    // key -> la última lectura de cada uno visto en esta sesión.
    property var seen: ({})
    function _remember() {
        const next = Object.assign({}, seen);
        for (const d of live)
            next[d.key] = d;
        seen = next;
    }
    // Lo que sabe el widget de pilas: { headset: { level (%), ts, hours }, ... }.
    property var widget: ({})
    readonly property var kindNames: ({ headset: I18n.tr("Headphones"), mouse: I18n.tr("Mouse") })

    readonly property var devices: {
        const out = live.map(d => Object.assign({}, d, { off: false }));
        if (fakeCount === 0) {
            // Apagados: los vistos que ya no están y, para los tipos que no
            // aparecen, la última lectura del widget.
            for (const key in seen)
                if (!out.some(d => d.key === key))
                    out.push(Object.assign({}, seen[key], { off: true, charging: false }));
            for (const kind in widget) {
                const w = widget[kind];
                // El widget lee cada 2 min (el mouse por solaar, que UPower
                // no ve): una lectura de hace menos de `widgetFreshS` es de
                // un dispositivo prendido.
                const fresh = typeof w.ts === "number" && Date.now() / 1000 - w.ts < widgetFreshS;
                if (typeof w.level === "number" && !out.some(d => d.kind === kind))
                    out.push({ name: kindNames[kind] ?? kind, kind: kind, level: Math.max(0, Math.min(1, w.level / 100)), charging: false, key: `widget:${kind}`, off: !fresh });
            }
        }
        for (const d of out)
            d.hours = typeof widget[d.kind]?.hours === "number" ? widget[d.kind].hours : -1;
        out.sort(_byKind);
        return out;
    }
    readonly property bool present: devices.length > 0
    readonly property var lowest: {
        let best = null;
        for (const d of devices)
            if (!best || d.level < best.level)
                best = d;
        return best;
    }

    // La salida de `headsetcontrol -b -o json` (versión 4.x):
    // {"devices":[{"device","product","battery":{"status","level"}}]}.
    // Defensivo: lo que no cierra se ignora. Un auricular apagado
    // (BATTERY_UNAVAILABLE) no cuenta.
    function _parseHeadsets(text: string) {
        const out = [];
        try {
            const list = JSON.parse(text).devices;
            for (const d of Array.isArray(list) ? list : []) {
                const b = d.battery;
                if (!b || b.status === "BATTERY_UNAVAILABLE" || typeof b.level !== "number" || b.level < 0)
                    continue;
                const name = d.product || d.device || I18n.tr("Headphones");
                out.push({
                    name: name,
                    kind: "headset",
                    level: Math.max(0, Math.min(1, b.level / 100)),
                    charging: b.status === "BATTERY_CHARGING",
                    key: `headsetcontrol:${name}`
                });
            }
        } catch (e) {
            // Sin salida o no es JSON (sin auriculares conectados): ninguno.
        }
        const same = out.length === headsets.length && out.every((h, i) => h.name === headsets[i].name && h.level === headsets[i].level && h.charging === headsets[i].charging);
        if (!same)
            headsets = out;
    }

    Process {
        id: hs

        command: ["python3", "-I", Quickshell.shellPath("services/headsets.py")]
        stdout: StdioCollector {
            onStreamFinished: root._parseHeadsets(text)
        }
    }
    Timer {
        interval: root.headsetPollMs
        repeat: true
        running: root.fakeCount === 0
        triggeredOnStart: true
        onTriggered: {
            if (!hs.running)
                hs.running = true;
        }
    }

    Process {
        id: est

        command: ["python3", "-I", Quickshell.shellPath("services/widget_batteries.py")]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const w = JSON.parse(text);
                    if (JSON.stringify(w) !== JSON.stringify(root.widget))
                        root.widget = w;
                } catch (e) {
                    // Sin widget: nada.
                }
            }
        }
    }
    Timer {
        interval: root.estimatePollMs
        repeat: true
        running: root.fakeCount === 0
        triggeredOnStart: true
        onTriggered: {
            if (!est.running)
                est.running = true;
        }
    }

    // key → el último aviso dado ("", "low", "critical"). Solo los prendidos.
    property var warned: ({})
    onLiveChanged: {
        _remember();
        if (fakeCount > 0)
            return;
        const next = Object.assign({}, warned);
        for (const d of live) {
            const was = next[d.key] ?? "";
            if (d.charging || d.level >= rearm) {
                next[d.key] = "";
            } else if (d.level <= critical && was !== "critical") {
                next[d.key] = "critical";
                _notify(d, true);
            } else if (d.level <= low && was === "") {
                next[d.key] = "low";
                _notify(d, false);
            }
        }
        warned = next;
    }
    function _notify(d: var, crit: bool) {
        const pct = Math.round(d.level * 100);
        Quickshell.execDetached(["notify-send", "-a", I18n.tr("Battery"), "-i", "battery-caution", "-u", crit ? "critical" : "normal", `${d.name}: ${pct} %`, crit ? I18n.tr("Charge it now: it's about to shut down.") : I18n.tr("Battery is running low.")]);
    }

    function describe(): string {
        return devices.map(d => `${d.name} ${Math.round(d.level * 100)} %${d.off ? " off" : ""}${d.charging ? " charging" : ""} hours=${d.hours >= 0 ? d.hours.toFixed(1) : "-"} warning=${warned[d.key] || "-"}`).join(" | ") || "no peripherals with a battery";  // i18n: no
    }
}
