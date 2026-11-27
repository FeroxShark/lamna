pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs.i18n

// The battery of the wireless peripherals (Ferox 2026-11-10: the Logitech
// PRO X mouse and the HyperX headphones), from two sources:
//   - UPower, by D-Bus events, no polling. A laptop's own does not count.
//   - `services/headsets.py` for the USB headphones UPower does not see: the
//     JSON of `headsetcontrol -b -o json` plus those headsetcontrol does not
//     support, read via hidraw (HyperX Cloud Flight S, 0951:16ea). An
//     asynchronous Process at startup and every `headsetPollMs`; a headset
//     that is off does not appear.
// The revealed pill shows all of them (the "battery" piece of MaquetaA) and,
// on dropping below `low` and `critical`, one notification per device is
// sent, once per discharge: it rearms on charging or on passing `rearm`.
//
// Also (Ferox 2026-11-11, like the batteries widget of widgets-reactivos):
//   - a peripheral that turns off stays in the list with `off: true` and its
//     last reading (the pill shows it dimmed). Each one's last value comes
//     from what was seen this session or, failing that, from what the widget
//     saved (services/widget_batteries.py);
//   - `hours`: hours of use until the next charge, the widget's estimate
//     (services/widget_batteries.py imports its own; nothing is recomputed
//     here), by `kind`.
//
//     Batteries.devices    [{ name, kind, level (0..1), charging, key, off,
//                          hours (or -1) }], in
//                          stable order: by `kind` (mouse, headset,
//                          keyboard, gamepad, phone, other) and name, never
//                          by level, so they do not jump around
//     Batteries.present    there is some peripheral with a battery
//     Batteries.lowest     the one with the lowest level, or null
//     Batteries.describe()
//
// SHELL_FAKE_BATTERY=N (run.sh) replaces the real ones with N fake devices
// of different types and levels, and turns off the warnings: it is for
// testing the pill.
Singleton {
    id: root

    readonly property real low: 0.15
    readonly property real critical: 0.05
    readonly property real rearm: 0.20
    readonly property int headsetPollMs: 60000
    // The widget's data (last reading and estimate): every minute.
    readonly property int estimatePollMs: 60000
    // The same cutoff as the widget: 40 min without a reading = off.
    readonly property int widgetFreshS: 2400

    readonly property string _fakeEnv: Quickshell.env("SHELL_FAKE_BATTERY") || Quickshell.env("SHELL_BATERIA_FALSA") || "" // lang-check: no
    readonly property int fakeCount: Math.max(0, parseInt(_fakeEnv || "0", 10) || 0)
    readonly property var kindOrder: ["mouse", "headset", "keyboard", "gamepad", "phone", "other"]

    // The headsetcontrol ones: { name, kind: "headset", level, charging, key }.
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
            // UPower gives 0..100 on some devices and Quickshell 0..1.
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

    // The ones on right now.
    readonly property var live: {
        if (fakeCount > 0)
            return _fake(fakeCount);
        const out = _fromUPower();
        // A headset UPower already sees is not counted twice.
        for (const h of headsets) {
            const mine = h.name.toLowerCase();
            if (!out.some(d => d.kind === "headset" && (d.name.toLowerCase().indexOf(mine) >= 0 || mine.indexOf(d.name.toLowerCase()) >= 0)))
                out.push(h);
        }
        out.sort(_byKind);
        return out;
    }
    // key -> the last reading of each one seen this session.
    property var seen: ({})
    function _remember() {
        const next = Object.assign({}, seen);
        for (const d of live)
            next[d.key] = d;
        seen = next;
    }
    // What the batteries widget knows: { headset: { level (%), ts, hours }, ... }.
    property var widget: ({})
    readonly property var kindNames: ({ headset: I18n.tr("Headphones"), mouse: I18n.tr("Mouse") })

    readonly property var devices: {
        const out = live.map(d => Object.assign({}, d, { off: false }));
        if (fakeCount === 0) {
            // Off ones: the ones seen that are gone and, for types that do not appear,
            // the widget's last reading.
            for (const key in seen)
                if (!out.some(d => d.key === key))
                    out.push(Object.assign({}, seen[key], { off: true, charging: false }));
            for (const kind in widget) {
                const w = widget[kind];
                // The widget reads every 2 min (the mouse via solaar, which UPower does not
                // see): a reading less than `widgetFreshS` old is from a device that is on.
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

    // The output of `headsetcontrol -b -o json` (version 4.x):
    // {"devices":[{"device","product","battery":{"status","level"}}]}.
    // Defensive: whatever does not fit is ignored. A headset that is off
    // (BATTERY_UNAVAILABLE) does not count.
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
            // No output or not JSON (no headphones connected): none.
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
                    // No widget: nothing.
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

    // key → the last warning given ("", "low", "critical"). Only the ones on.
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
