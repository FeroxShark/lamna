pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs.i18n

// The machine's own battery (the laptop, mi-notebook; task
// docs/tarea-bateria-de-la-notebook.md). Peripherals stay in
// services/Batteries.qml, which discards it on purpose.
//
// By UPower events (D-Bus), without polling: the numbers come from
// `UPower.displayDevice` (what UPower builds for display; with a single
// battery it is the same BAT0 as `upower -i`) and `present` from there being
// an `isLaptopBattery` device. On the PC there is none: `present` stays
// false and the view creates nothing.
//
//     LaptopBattery.present       there is an own (or simulated) battery
//     LaptopBattery.percent       0..100, integer (like `upower -i`)
//     LaptopBattery.level         0..1
//     LaptopBattery.charging      charging right now
//     LaptopBattery.plugged       on the charger (charging, full or
//                                 pending); unplugged = discharging
//     LaptopBattery.minutesLeft   to empty (unplugged) or to fill
//                                 (charging); -1 if UPower does not
//                                 estimate it yet or it is full
//     LaptopBattery.warned        the last warning of this discharge:
//                                 "", "low" or "critical"
//     LaptopBattery.caption       the chip's tooltip (mouse over):
//                                 "2 h 10 min left · Balanced"
//     LaptopBattery.describe()
//
// Power profile (power-profiles-daemon over D-Bus, Quickshell's
// PowerProfiles singleton; only touched if there is an own battery):
//
//     LaptopBattery.profile       PowerProfile.PowerSaver | Balanced |
//                                 Performance (the requested one, optimistic)
//     LaptopBattery.profileName   "Power saver", "Balanced", "Performance"
//     LaptopBattery.cycleProfile()  to the next (saver → balanced →
//                                 performance → saver; without performance
//                                 if the machine lacks it)
//     LaptopBattery.setProfile(p) one of `profiles`
//     LaptopBattery.profileFailed "" or why it could not (clears itself)
//
// The change is optimistic: `profile` goes to the requested one at once and,
// if the daemon does not confirm it within `profileTimeoutMs`, it returns to
// the real one and `profileFailed` says so.
//
// Warnings (the logic lives here, never in the view): a notification at
// `lowAt` (20 %) and a critical one at `criticalAt` (5 %), once per
// discharge; they rearm on plugging in. Plugging or unplugging shows nothing
// visual besides the chip.
//
// To test without discharging it (IPC, on the running shell):
//     battery simulate 18 discharging  present, 18 %, no charger
//     battery simulate 60 charging     also: plugged | full
//     battery real                     back to UPower
//     battery status
//     battery profile                  like the click: next profile
// The simulated one goes through the same warnings as the real one.
Singleton {
    id: root

    readonly property int lowAt: 20
    readonly property int criticalAt: 5

    // The simulated one: { percentage, state } or null.
    property var sim: null

    // The first device that is the machine's battery.
    readonly property var bat: {
        const list = UPower.devices.values;
        for (let i = 0; i < list.length; i++) {
            const d = list[i];
            if (d && d.isLaptopBattery && d.isPresent)
                return d;
        }
        return null;
    }
    // Where the numbers come from: UPower's aggregate if it is a single battery,
    // otherwise the battery itself.
    readonly property var dev: {
        const dd = UPower.displayDevice;
        if (!bat)
            return null;
        return dd && dd.isPresent && dd.type === UPowerDeviceType.Battery ? dd : bat;
    }

    readonly property bool present: sim !== null || bat !== null
    readonly property real level: {
        if (sim)
            return Math.max(0, Math.min(1, sim.percentage / 100));
        if (!dev)
            return 0;
        // Quickshell gives 0..1; just in case, as in Batteries.qml.
        const p = dev.percentage > 1 ? dev.percentage / 100 : dev.percentage;
        return Math.max(0, Math.min(1, p));
    }
    readonly property int percent: Math.round(level * 100)
    readonly property int deviceState: dev ? dev.state : UPowerDeviceState.Unknown
    readonly property bool charging: sim ? sim.state === "charging" : deviceState === UPowerDeviceState.Charging
    readonly property bool plugged: sim ? sim.state !== "discharging" : present && (!UPower.onBattery || charging || deviceState === UPowerDeviceState.FullyCharged || deviceState === UPowerDeviceState.PendingCharge)
    readonly property int minutesLeft: {
        if (sim) {
            // A made-up but believable estimate: ~3 h for a full charge discharging,
            // ~1.5 h to fill.
            if (sim.state === "discharging")
                return Math.round(sim.percentage * 1.8);
            if (sim.state === "charging")
                return Math.round((100 - sim.percentage) * 0.9);
            return -1;
        }
        if (!dev)
            return -1;
        const s = charging ? dev.timeToFull : plugged ? 0 : dev.timeToEmpty;
        return s > 0 ? Math.round(s / 60) : -1;
    }

    // "1 h 20 min", "45 min": for the warnings and whoever wants text.
    function formatDuration(min: int): string {
        if (min < 0)
            return "";
        if (min < 60)
            return `${min} min`;
        const h = Math.floor(min / 60);
        const m = min % 60;
        return m > 0 ? `${h} h ${m} min` : `${h} h`;
    }

    // ---- Power profile ----
    // Without an own battery PowerProfiles is not touched (the PC has no daemon).
    // Simulated, the profile is fake too (`simProfile`).
    readonly property bool _realProfile: bat !== null && sim === null
    property int simProfile: PowerProfile.Balanced
    readonly property int daemonProfile: _realProfile ? PowerProfiles.profile : simProfile
    readonly property bool hasPerformance: _realProfile ? PowerProfiles.hasPerformanceProfile : true
    // The requested one while the daemon does not answer; -1 = none.
    property int _requested: -1
    readonly property int profile: _requested >= 0 ? _requested : daemonProfile
    readonly property string profileName: nameOf(profile)
    property string profileFailed: ""
    readonly property int profileTimeoutMs: 2000

    function nameOf(p: int): string {
        return p === PowerProfile.PowerSaver ? I18n.tr("Power saver") : p === PowerProfile.Performance ? I18n.tr("Performance") : I18n.tr("Balanced");
    }
    readonly property var profiles: hasPerformance ? [PowerProfile.PowerSaver, PowerProfile.Balanced, PowerProfile.Performance] : [PowerProfile.PowerSaver, PowerProfile.Balanced]
    function cycleProfile() {
        if (!present)
            return;
        const i = profiles.indexOf(profile);
        setProfile(profiles[(i + 1) % profiles.length]);
    }
    // One in particular (Settings → Screen and power).
    function setProfile(sig: int) {
        if (!present || profiles.indexOf(sig) < 0 || sig === profile)
            return;
        profileFailed = "";
        _requested = sig;
        if (_realProfile) {
            PowerProfiles.profile = sig;
            _wait.restart();
        } else {
            simProfile = sig;
        }
    }
    onDaemonProfileChanged: {
        if (daemonProfile === _requested) {
            _requested = -1;
            _wait.stop();
        }
    }
    Timer {
        id: _wait
        interval: root.profileTimeoutMs
        onTriggered: {
            if (root._requested < 0 || root.daemonProfile === root._requested)
                return;
            root.profileFailed = I18n.tr("Couldn't switch to {profile}", { profile: root.nameOf(root._requested) });
            root._requested = -1;
            _failureShown.restart();
        }
    }
    // The failure is readable for a while and the caption goes back to usual.
    Timer {
        id: _failureShown
        interval: root.profileTimeoutMs * 2
        onTriggered: root.profileFailed = ""
    }

    // The chip's tooltip: how much is left (or how long until full) and the
    // profile, which is what the click changes.
    readonly property string caption: {
        if (!present)
            return "";
        if (profileFailed)
            return profileFailed;
        const t = formatDuration(minutesLeft);
        const status = charging ? (t ? I18n.tr("Full in {t}", { t: t }) : I18n.tr("Charging")) : plugged ? (percent >= 100 ? I18n.tr("Full") : I18n.tr("Plugged in")) : (t ? I18n.tr("{t} left", { t: t }) : "");
        return status ? `${status} · ${profileName}` : profileName;
    }

    // ---- Warnings ----
    // The data has arrived: UPower registers the device before sending its
    // properties (until then the percentage is 0 and a false critical warning
    // would appear at startup).
    readonly property bool ready: sim !== null || (dev !== null && dev.ready)
    property string warned: ""
    // At the end of the event: several properties change together (percentage,
    // state, minutes) and the warning has to read them already settled.
    function _scheduleReview() {
        Qt.callLater(_review);
    }
    function _review() {
        if (!ready)
            return;
        if (!present || plugged) {
            warned = "";
            return;
        }
        if (percent <= criticalAt && warned !== "critical") {
            warned = "critical";
            _sendNotice(true);
        } else if (percent <= lowAt && warned === "") {
            warned = "low";
            _sendNotice(false);
        }
    }
    onPercentChanged: _scheduleReview()
    onPluggedChanged: _scheduleReview()
    onReadyChanged: _scheduleReview()
    Component.onCompleted: _scheduleReview()

    function _sendNotice(crit: bool) {
        const left = formatDuration(minutesLeft);
        const title = I18n.tr("Battery at {percent} %", { percent: percent });
        const body = crit ? (left ? I18n.tr("Shutting down in ~{time}: plug it in now.", { time: left }) : I18n.tr("About to shut down: plug it in now.")) : (left ? I18n.tr("{time} left. Plug it in when you can.", { time: left }) : I18n.tr("Plug it in when you can."));
        Quickshell.execDetached(["notify-send", "-a", I18n.tr("Battery"), "-i", crit ? "battery-empty" : "battery-caution", "-u", crit ? "critical" : "normal", title, body]);
    }

    function describe(): string {
        if (!present)
            return "no laptop battery";  // i18n: no
        const state = charging ? "charging" : plugged ? "plugged" : "discharging";
        const left = minutesLeft >= 0 ? ` left=${formatDuration(minutesLeft)}` : "";
        const warn = warned || "-";
        return `${percent} % ${state}${left} warning=${warn} profile=${profileName}${_requested >= 0 ? "(requested)" : ""}${profileFailed ? " failed=" + profileFailed : ""}${sim ? " (simulated)" : ""}`; // i18n: no
    }

    IpcHandler {
        id: mainIpc
        target: "battery"

        // state: discharging | charging | plugged | full
        function simulate(percentage: int, state: string): string {
            // lang-check: legacy-start
            const legacy = { descargando: "discharging", cargando: "charging", enchufada: "plugged", llena: "full" };
            // lang-check: legacy-end
            const asked = state || "discharging";
            const e = legacy[asked] ?? asked;
            if (["discharging", "charging", "plugged", "full"].indexOf(e) < 0)
                return "usage: simulate <0..100> discharging|charging|plugged|full"; // i18n: no
            root.sim = {
                percentage: Math.max(0, Math.min(100, percentage)),
                state: e
            };
            return root.describe();
        }
        function real(): string {
            root.sim = null;
            return root.describe();
        }
        function status(): string {
            return root.describe();
        }
        // The same as clicking the chip.
        function profile(): string {
            root.cycleProfile();
            return root.describe();
        }
    }
    // lang-check: legacy-start
    IpcHandler {
        target: "bateria"

        function simular(porcentaje: int, estado: string): string { return mainIpc.simulate(porcentaje, estado); }
        function real(): string { return mainIpc.real(); }
        function status(): string { return mainIpc.status(); }
        function perfil(): string { return mainIpc.profile(); }
        function profile(): string { return mainIpc.profile(); }
    }
    // lang-check: legacy-end
}
