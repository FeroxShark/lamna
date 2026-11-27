pragma Singleton

import QtQuick
import Quickshell
import qs.i18n

// Caffeine mode (Ferox 2026-11-19): manually pauses, for a while, turning the
// screen off when idle (Services.Idle) and autolock (Lock). It never suspends
// anything: there is no suspend in the shell, and this only holds two timers.
//
//     Caffeine.active        it is on
//     Caffeine.remaining     seconds left; -1 = until turned off
//     Caffeine.duration      the minutes of "turn on" (0 = until turned off)
//     Caffeine.activate(min) on for `min` minutes (0 = until turned off); if it
//                            already was, changes the term
//     Caffeine.stop()
//     Caffeine.toggle()      on with `duration`, or off
//     Caffeine.label()       "47 min", "1 h 20" or "∞" (the pill's chip)
//
// It is not saved: on restarting the shell it comes back off (an "awake" mode
// forgotten until the next morning is not wanted). On expiry it turns itself
// off and the Idle and Lock IdleMonitors count from zero again. Besides
// holding those two, a Wayland IdleInhibitor (maquetas/MaquetaWindow) covers
// external things that respect the protocol (hypridle).
// IPC: ipc call caffeine on <min>|off|toggle|status.
Singleton {
    id: root

    readonly property var steps: [30, 60, 120, 0]
    // The minutes `toggle()` turns it on with: the last choice.
    property int duration: 60

    property bool active: false
    // When it expires (Date.now() ms); 0 = until turned off.
    property double until: 0
    property double now: Date.now()
    readonly property int remaining: !active ? 0 : until <= 0 ? -1 : Math.max(0, Math.ceil((until - now) / 1000))

    property int activations: 0
    property int expirations: 0

    function start(min: int): bool {
        if (!Number.isFinite(min) || min < 0 || min > 24 * 60)
            return false;
        duration = min;
        now = Date.now();
        until = min > 0 ? now + min * 60000 : 0;
        if (!active)
            activations += 1;
        active = true;
        console.log(`caffeine: on ${min > 0 ? `for ${min} min` : "until turned off"}`);
        return true;
    }
    function stop() {
        if (!active)
            return;
        active = false;
        until = 0;
        console.log("caffeine: off");
    }
    function toggle() {
        if (active)
            stop();
        else
            start(duration);
    }

    // "47 min", "1 h 20", "∞"; under a minute, in seconds.
    // The next time in `steps` after `duration` (30 min, 1 h, 2 h, until turned
    // off, and around): turns it on like that (right click on the pill's button).
    // A free one, from Settings or `ipc call caffeine on N`, falls on the first.
    function next() {
        const i = steps.indexOf(duration);
        start(steps[(i + 1) % steps.length]);
    }
    // "30 min", "1 h", "2 h" or "until turned off".
    function durationText(): string {
        if (duration <= 0)
            return I18n.tr("until turned off");
        return duration % 60 === 0 ? `${duration / 60} h` : `${duration} min`;
    }
    // What the tooltip of the pill's button says.
    function notice(): string {
        if (!active)
            return duration <= 0
            ? I18n.tr("Caffeine mode: click to turn it on until you turn it off · right click changes the duration")
            : I18n.tr("Caffeine mode: click to turn it on for {time} · right click changes the duration", { time: durationText() });
        return remaining < 0
            ? I18n.tr("Caffeine on until you turn it off · click to turn it off · right click changes the duration")
            : I18n.tr("Caffeine · {time} left · click to turn it off · right click changes the duration", { time: label() });
    }

    function label(): string {
        if (!active)
            return "";
        const s = remaining;
        if (s < 0)
            return "∞";
        if (s >= 3600) {
            const total = Math.ceil(s / 60);
            return `${Math.floor(total / 60)} h ${String(total % 60).padStart(2, "0")}`;
        }
        if (s >= 60)
            return `${Math.ceil(s / 60)} min`;
        return `${s} s`;
    }

    // "30", "90m", "2h", "1.5h" → minutes (null if not understood).
    function parse(text: string): var {
        const m = /^\s*(\d+(?:[.,]\d+)?)\s*(m|min|h|hs)?\s*$/i.exec(text);
        if (!m)
            return null;
        const n = parseFloat(m[1].replace(",", "."));
        const min = Math.round(/^h/i.test(m[2] ?? "") ? n * 60 : n);
        return min;
    }

    function describe(): string {
        return `caffeine=${active ? "on" : "off"} remaining=${remaining} duration=${duration} activations=${activations} expirations=${expirations} idle=${Idle.active ? "counting" : "held"}`;
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.active && root.until > 0
        onTriggered: {
            root.now = Date.now();
            if (root.now >= root.until) {
                root.expirations += 1;
                console.log("caffeine: expired");
                root.stop();
            }
        }
    }
}
