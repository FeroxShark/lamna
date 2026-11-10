pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.UPower

// La batería de los periféricos inalámbricos (Ferox 2026-11-10: hoy el
// mouse Logitech PRO X), por UPower: por eventos de D-Bus, sin polling. La
// de una notebook no cuenta. La pastilla revelada muestra la más baja (la
// pieza "bateria" de MaquetaA) y, al bajar de `low` y de `critical`, sale
// una notificación, una vez por descarga: se rearma al cargar o al pasar
// `rearm`.
//
//     Bateria.present      hay algún periférico con batería
//     Bateria.lowest       { name, level (0..1), charging } o null
//     Bateria.describe()
Singleton {
    id: root

    readonly property real low: 0.15
    readonly property real critical: 0.05
    readonly property real rearm: 0.20

    readonly property var devices: {
        const out = [];
        const list = UPower.devices.values;
        for (let i = 0; i < list.length; i++) {
            const d = list[i];
            if (!d || d.isLaptopBattery || !d.isPresent || d.type === UPowerDeviceType.LinePower || d.type === UPowerDeviceType.Battery || d.type === UPowerDeviceType.Unknown)
                continue;
            // UPower da 0..100 en algunos dispositivos y Quickshell 0..1.
            const level = d.percentage > 1 ? d.percentage / 100 : d.percentage;
            out.push({
                name: d.model || "Dispositivo",
                level: level,
                charging: d.state === UPowerDeviceState.Charging || d.state === UPowerDeviceState.FullyCharged,
                key: d.nativePath
            });
        }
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

    // nativePath → el último aviso dado ("", "low", "critical").
    property var warned: ({})
    onDevicesChanged: {
        const next = Object.assign({}, warned);
        for (const d of devices) {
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
        Quickshell.execDetached(["notify-send", "-a", "Batería", "-i", "battery-caution", "-u", crit ? "critical" : "normal", `${d.name}: ${pct} %`, crit ? "Cargalo ya: está por apagarse." : "Queda poca batería."]);
    }

    function describe(): string {
        return devices.map(d => `${d.name} ${Math.round(d.level * 100)} %${d.charging ? " cargando" : ""} aviso=${warned[d.key] || "-"}`).join(" | ") || "sin periféricos con batería";
    }
}
