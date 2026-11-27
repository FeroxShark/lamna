pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs.i18n

// La batería propia de la máquina (la notebook, mi-notebook; tarea
// docs/tarea-bateria-de-la-notebook.md). Los periféricos siguen en
// services/Bateria.qml, que la descarta a propósito.
//
// Por eventos de UPower (D-Bus), sin polling: los números salen de
// `UPower.displayDevice` (lo que UPower arma para mostrar; con una sola
// batería es la misma BAT0 de `upower -i`) y `presente` de que haya un
// dispositivo `isLaptopBattery`. En la PC no hay ninguno: `presente` queda
// en false y la vista no crea nada.
//
//     BateriaPropia.presente          hay batería propia (o simulada)
//     BateriaPropia.porcentaje        0..100, entero (como `upower -i`)
//     BateriaPropia.nivel             0..1
//     BateriaPropia.cargando          está cargando ahora
//     BateriaPropia.enchufada         con cargador (cargando, llena o en
//                                     espera); desenchufada = descargando
//     BateriaPropia.minutosRestantes  para vaciarse (desenchufada) o para
//                                     llenarse (cargando); -1 si UPower
//                                     todavía no lo estima o está llena
//     BateriaPropia.aviso             el último aviso de esta descarga:
//                                     "", "bajo" o "critico"
//     BateriaPropia.leyenda           el cartelito del chip (mouse encima):
//                                     "Quedan 2 h 10 min · Equilibrado"
//     BateriaPropia.describe()
//
// Perfil de energía (power-profiles-daemon por D-Bus, el singleton
// PowerProfiles de Quickshell; solo se toca si hay batería propia):
//
//     BateriaPropia.perfil            PowerProfile.PowerSaver | Balanced |
//                                     Performance (el pedido, optimista)
//     BateriaPropia.perfilNombre      "Ahorro", "Equilibrado", "Rendimiento"
//     BateriaPropia.cambiarPerfil()   al siguiente (ahorro → equilibrado →
//                                     rendimiento → ahorro; sin rendimiento
//                                     si la máquina no lo tiene)
//     BateriaPropia.elegirPerfil(p)   uno de `perfiles`
//     BateriaPropia.perfilFallo       "" o por qué no se pudo (vuelve solo)
//
// El cambio es optimista: `perfil` pasa ya al pedido y, si el daemon no lo
// confirma en `perfilEsperaMs`, vuelve al real y `perfilFallo` lo dice.
//
// Avisos (la lógica vive acá, nunca en la vista): una notificación al
// `bajo` (20 %) y otra crítica al `critico` (5 %), una vez por descarga; se
// rearman al enchufar. Enchufar o desenchufar no saca nada visual aparte
// del chip.
//
// Para probar sin descargarla (IPC, en el shell que corre):
//     battery simulate 18 discharging  presente, 18 %, sin cargador
//     battery simulate 60 charging     también: plugged | full
//     battery real                     vuelve a UPower
//     battery status
//     battery profile                  como el click: al siguiente perfil
// Lo simulado pasa por los mismos avisos que lo real.
Singleton {
    id: root

    readonly property int lowAt: 20
    readonly property int criticalAt: 5

    // La simulada: { porcentaje, estado } o null.
    property var sim: null

    // El primer dispositivo que es la batería de la máquina.
    readonly property var bat: {
        const list = UPower.devices.values;
        for (let i = 0; i < list.length; i++) {
            const d = list[i];
            if (d && d.isLaptopBattery && d.isPresent)
                return d;
        }
        return null;
    }
    // De dónde salen los números: el agregado de UPower si es una batería, si
    // no la batería misma.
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
        // Quickshell da 0..1; por las dudas, como en Bateria.qml.
        const p = dev.percentage > 1 ? dev.percentage / 100 : dev.percentage;
        return Math.max(0, Math.min(1, p));
    }
    readonly property int percent: Math.round(level * 100)
    readonly property int deviceState: dev ? dev.state : UPowerDeviceState.Unknown
    readonly property bool charging: sim ? sim.state === "charging" : deviceState === UPowerDeviceState.Charging
    readonly property bool plugged: sim ? sim.state !== "discharging" : present && (!UPower.onBattery || charging || deviceState === UPowerDeviceState.FullyCharged || deviceState === UPowerDeviceState.PendingCharge)
    readonly property int minutesLeft: {
        if (sim) {
            // Una estimación inventada pero creíble: ~3 h la carga entera
            // descargando, ~1,5 h para llenarse.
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

    // "1 h 20 min", "45 min": para los avisos y para el que quiera texto.
    function formatDuration(min: int): string {
        if (min < 0)
            return "";
        if (min < 60)
            return `${min} min`;
        const h = Math.floor(min / 60);
        const m = min % 60;
        return m > 0 ? `${h} h ${m} min` : `${h} h`;
    }

    // ---- Perfil de energía ----
    // Sin batería propia no se toca PowerProfiles (en la PC no hay daemon).
    // Simulada, el perfil también es de mentira (`perfilSim`).
    readonly property bool _realProfile: bat !== null && sim === null
    property int simProfile: PowerProfile.Balanced
    readonly property int daemonProfile: _realProfile ? PowerProfiles.profile : simProfile
    readonly property bool hasPerformance: _realProfile ? PowerProfiles.hasPerformanceProfile : true
    // El pedido mientras el daemon no contesta; -1 = ninguno.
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
    // Uno en particular (Configuración → Pantalla y energía).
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
    // El fallo se lee un rato y la leyenda vuelve a lo de siempre.
    Timer {
        id: _failureShown
        interval: root.profileTimeoutMs * 2
        onTriggered: root.profileFailed = ""
    }

    // El cartelito del chip: cuánto queda (o cuánto falta para llenarse)
    // y el perfil, que es lo que cambia el click.
    readonly property string caption: {
        if (!present)
            return "";
        if (profileFailed)
            return profileFailed;
        const t = formatDuration(minutesLeft);
        const status = charging ? (t ? I18n.tr("Full in {t}", { t: t }) : I18n.tr("Charging")) : plugged ? (percent >= 100 ? I18n.tr("Full") : I18n.tr("Plugged in")) : (t ? I18n.tr("{t} left", { t: t }) : "");
        return status ? `${status} · ${profileName}` : profileName;
    }

    // ---- Avisos ----
    // Los datos ya llegaron: UPower registra el dispositivo antes de mandar
    // sus propiedades (hasta entonces el porcentaje es 0 y saldría un aviso
    // crítico falso al arrancar).
    readonly property bool ready: sim !== null || (dev !== null && dev.ready)
    property string warned: ""
    // Al terminar el evento: varias propiedades cambian juntas (porcentaje,
    // estado, minutos) y el aviso tiene que leerlas ya asentadas.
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
        // Lo mismo que el click en el chip.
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
