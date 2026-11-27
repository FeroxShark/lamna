pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Pam
import Quickshell.Wayland
import qs.i18n
import qs.motion
import qs.services as Services

// Lock screen state. The lock itself is LockSession (WlSessionLock,
// ext-session-lock-v1 protocol: one surface per monitor, which the compositor
// puts on top of everything); the view, LockView; the IPC, LockIpc.
//
//     Lock.lock("")      locks; the field goes on the main monitor
//     Lock.type("a")     appends to the field (called by the keys)
//     Lock.submit()      checks with PAM; if it is right, unlocks
//     Lock.clear()       empties the field (Esc)
//
// The password is checked by PAM with lock/pam/lock (pam_unix and nothing
// else), read from the repo: nothing has to be installed in /etc/pam.d.
// Unlocking only goes through a successful PAM, or through SHELL_LOCK_TEST (the
// auto-unlock of a test instance, see run.sh). Locking does not suspend or turn
// off screens: the PC is never suspended (Ferox).
//
// Autolock: after the minutes set in Settings without activity
// (Settings.autolockMinutes, 30; SHELL_AUTOLOCK_MIN overrides them; 0 = off)
// it locks by itself, unless there is an idle inhibitor (fullscreen with
// idle_inhibit, a video, an IdleInhibitor). It only locks: it does not suspend
// or turn off screens. `ipc call lock autolock false` pauses it live.
//
// If the process dies with the session locked, the compositor leaves it locked
// (red screen in Hyprland): it is recovered from a TTY (docs/bloqueo.md).
Singleton {
    id: root

    // Lock request: LockSession follows it with `locked`.
    property bool locked: false
    // With the session locked the shell does not reload when a file is saved:
    // reloading destroys the WlSessionLock and Hyprland stays on the red screen
    // (happened on 2026-11-11 with a merge while Ferox was away). On unlock it
    // watches again; what was saved meanwhile applies from the next change or
    // restart.
    onLockedChanged: Quickshell.watchFiles = !locked
    // The compositor confirmed the lock (all surfaces drawn): written by
    // LockSession.
    property bool secure: false
    // PAM said yes: the view plays the exit and when done calls _finish(), which
    // releases the lock.
    property bool unlocking: false
    // Monitor where the field goes: always the main one (Settings.mainScreenName,
    // the middle one; Ferox 2026-11-15), except with `at OUTPUT`. The others show
    // only the wallpaper and the clock.
    property string screenName: ""
    // With Travel mode on (~/Proyectos/modos) there is the virtual output VIAJE,
    // which is the only thing Ferox sees over Moonlight (the physical monitors are
    // asleep): the field, the error and the clock go there, even if another output
    // is requested. It is a binding: if VIAJE appears or disappears while the
    // session is locked, it moves.
    readonly property string _travelEnv: Quickshell.env("SHELL_TRAVEL_OUTPUT") || Quickshell.env("SHELL_VIAJE_OUTPUT") || "" // lang-check: no
    readonly property string travelOutput: _travelEnv || "VIAJE"
    readonly property bool travel: Quickshell.screens.some(s => s.name === travelOutput)
    readonly property string fieldScreen: travel ? travelOutput : Quickshell.screens.some(s => s.name === screenName) ? screenName : Services.Settings.mainScreenName

    // The test view (LockDemo): the same UI in a normal window, without taking the
    // lock. It checks with PAM all the same; if it is right, it closes.
    property bool demo: false
    // The demo shows a side monitor (no field, small clock): `ipc call lock
    // demoside`.
    property bool demoSide: false
    readonly property bool active: locked || demo
    // The demo view, for `ipc call lock photo` (it writes it itself).
    property Item demoView: null

    // What has been typed. It lives here (not in a TextInput) because keyboard
    // focus may be on the surface of any monitor: they all write here.
    property string buffer: ""
    readonly property int maxLength: 256
    // PAM is checking.
    readonly property bool busy: pam.active
    // What is shown below the field.
    property string message: ""
    property bool messageIsError: false
    // The view shakes the field.
    signal rejected()

    // Ghost (Ferox 2026-11-15): locked and idle, the view shows the sharp
    // wallpaper (the video keeps playing), the clock and the info; a key, a click
    // or moving the mouse wakes it: the blur comes in and the field rises. After
    // Motion.lockGhostMs without touching anything it goes back to ghost and what
    // was typed is erased. While PAM is checking it does not fall asleep.
    property bool awake: false
    // The weather in the info (Services.Weather) starts with the shell, not with
    // the first lock: when locking there is already a value.
    readonly property bool weatherReady: Services.Weather.ready
    function wake() {
        if (!active || unlocking)
            return;
        awake = true;
        ghost.restart();
    }
    // Back to ghost right away (what the wait does; for testing).
    function sleep() {
        if (!active || unlocking || busy)
            return;
        _reset();
    }
    property Timer ghost: Timer {
        interval: Motion.lockGhostMs
        onTriggered: {
            if (root.busy || root.unlocking) {
                restart();
                return;
            }
            root._reset();
        }
    }

    // Caps Lock on: the warning below the field. Qt does not report the state of
    // the LEDs, so Hyprland is asked (`hyprctl devices`, the main keyboard,
    // async) on lock and every time the view sees the key go by (checkCaps).
    property bool capsLock: false
    function checkCaps() {
        if (active)
            caps.running = true;
    }
    property Process caps: Process {
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const kbs = JSON.parse(text).keyboards ?? [];
                    const main = kbs.find(k => k.main) ?? kbs.find(k => k.capsLock);
                    root.capsLock = !!main?.capsLock;
                } catch (e) {
                    root.capsLock = false;
                }
            }
        }
    }
    onActiveChanged: {
        if (active)
            checkCaps();
    }

    // Who is locked: the account name (GECOS from getent, once at startup;
    // otherwise the user) and the ~/.face image, if any.
    readonly property string user: Quickshell.env("USER") || ""
    property string userName: user
    readonly property string userInitial: userName.charAt(0).toUpperCase()
    readonly property string facePath: Quickshell.env("HOME") + "/.face"
    readonly property string faceUrl: "file://" + facePath
    property bool hasFace: false
    property Process face: Process {
        running: true
        command: ["test", "-r", root.facePath]
        onExited: code => root.hasFace = code === 0
    }
    property Process passwd: Process {
        running: root.user !== ""
        command: ["getent", "passwd", root.user]
        stdout: StdioCollector {
            onStreamFinished: {
                const gecos = (text.split(":")[4] ?? "").split(",")[0].trim();
                if (gecos !== "")
                    root.userName = gecos;
            }
        }
    }

    // For `status`.
    property int locks: 0
    property int failures: 0
    property string lastResult: ""

    // SHELL_LOCK_TEST=N: only for a test instance, unlocks by itself N seconds
    // after locking and enables `ipc call lock attempt`. 0 = never (the usual
    // value).
    readonly property string _testEnv: Quickshell.env("SHELL_LOCK_TEST") || Quickshell.env("SHELL_BLOQUEO_PRUEBA") || "" // lang-check: no
    readonly property int testSeconds: parseInt(_testEnv || "0") || 0
    // SHELL_LOCK_PAM: another folder with the PAM file, to test unlocking without
    // Ferox's password. Empty = the one in the repo.
    readonly property string _pamEnv: Quickshell.env("SHELL_LOCK_PAM") || Quickshell.env("SHELL_BLOQUEO_PAM") || "" // lang-check: no
    readonly property string pamDir: _pamEnv || Quickshell.shellPath("lock/pam")
    property string pamConfig: "bloqueo" // lang-check: no
    Process {
        id: pamProbe
        command: ["test", "-r", root.pamDir + "/lock"]
        running: true
        onExited: code => {
            if (code === 0)
                root.pamConfig = "lock";
        }
    }

    // Idle autolock: the minutes from Settings (Settings.autolockMinutes, 30 by
    // default). SHELL_AUTOLOCK_MIN, if set, overrides them (run.sh sets it to 0 in
    // a test instance), and SHELL_AUTOLOCK_SEC (seconds, only for testing)
    // overrides both. 0 = off.
    readonly property string _autolockSecEnv: Quickshell.env("SHELL_AUTOLOCK_SEC") || Quickshell.env("SHELL_AUTOLOCK_SEG") || "" // lang-check: no
    readonly property int autolockSeconds: {
        const sec = parseInt(_autolockSecEnv || "0") || 0;
        if (sec > 0)
            return sec;
        const min = parseInt(Quickshell.env("SHELL_AUTOLOCK_MIN") || "");
        return (isNaN(min) ? Services.Settings.autolockMinutes : Math.max(0, min)) * 60;
    }
    // Live pause (ipc call lock autolock false). Not saved.
    property bool autolockPaused: false
    // Caffeine mode (Services.Caffeine) also holds it back, while it is on.
    readonly property bool autolockOn: autolockSeconds > 0 && !autolockPaused && !Services.Caffeine.active
    property int autolocks: 0

    property IdleMonitor idle: IdleMonitor {
        enabled: root.autolockOn && !root.locked
        timeout: root.autolockSeconds
        respectInhibitors: true
        onIsIdleChanged: {
            if (!isIdle || root.locked || !root.autolockOn)
                return;
            root.autolocks += 1;
            console.log(`lock: autolock after ${root.autolockSeconds} s without activity`);
            root.lock("");
        }
    }

    function describeAutolock(): string {
        return `autolock=${autolockSeconds <= 0 ? "off" : autolockPaused ? "paused" : Services.Caffeine.active ? "caffeine" : "on"} wait=${autolockSeconds} s idle=${idle.isIdle} autolocks=${autolocks}`;
    }

    function focusedOutput(): string {
        return Hyprland.focusedMonitor?.name ?? Services.Settings.mainScreenName;
    }

    function lock(screen: string) {
        if (locked)
            return;
        demo = false;
        _reset();
        screenName = screen;
        locks += 1;
        unlocking = false;
        locked = true;
        console.log(`lock: locked, field on ${fieldScreen}${testSeconds > 0 ? `, unlocks by itself in ${testSeconds} s (SHELL_LOCK_TEST)` : ""}`);
    }

    function openDemo(screen: string, lateral: bool) {
        if (locked || demo)
            return;
        _reset();
        demoSide = lateral;
        screenName = screen;
        unlocking = false;
        demo = true;
    }
    function closeDemo() {
        if (!demo)
            return;
        pam.abort();
        _reset();
        demo = false;
    }

    function type(text: string) {
        if (!active || unlocking || busy || text === "")
            return;
        buffer = (buffer + text).substring(0, maxLength);
        if (messageIsError)
            message = "";
    }
    function backspace() {
        if (!active || unlocking || busy)
            return;
        buffer = buffer.substring(0, buffer.length - 1);
    }
    function clear() {
        if (!active || unlocking || busy)
            return;
        buffer = "";
        message = "";
    }
    function submit() {
        if (!active || unlocking || busy)
            return;
        // Empty: just the shake, does not count as an attempt.
        if (buffer === "") {
            rejected();
            return;
        }
        _pending = buffer;
        messageIsError = false;
        message = "";
        if (!pam.start()) {
            _pending = "";
            _reject(I18n.tr("Could not verify"));
        }
    }

    // Power off or restart from the lock screen (the bottom-right buttons, after
    // confirming in the view). Only those two: never suspend. Services.Power runs
    // it (systemctl; logind allows it to the active session without polkit), which
    // with SHELL_POWER_DRY=1 only logs it. In the demo it never runs: it is a test
    // view.
    readonly property list<string> powerActions: ["apagar", "reiniciar"]
    property int powerRequests: 0
    function power(action: string) {
        if (!active || unlocking || !powerActions.includes(action))
            return;
        powerRequests += 1;
        if (demo) {
            console.log(`lock (demo): ${action}, not run`);
            return;
        }
        Services.Power.run(action);
    }

    // The lock can be released now (the view finished the exit, or the backup
    // wait ran out).
    function _finish() {
        if (!unlocking)
            return;
        unlocking = false;
        _reset();
        if (demo) {
            demo = false;
            return;
        }
        locked = false;
        console.log("lock: unlocked");
    }

    function _accept(why: string) {
        lastResult = why;
        buffer = "";
        message = "";
        unlocking = true;
        exitFallback.restart();
    }
    function _reject(text: string) {
        failures += 1;
        buffer = "";
        messageIsError = text !== "";
        message = text;
        rejected();
    }
    function _reset() {
        ghost.stop();
        awake = false;
        _pending = "";
        buffer = "";
        message = "";
        messageIsError = false;
    }

    function describe(): string {
        return `locked=${locked} secure=${secure} awake=${awake} demo=${demo ? (demoSide ? "side" : "on") : "off"} monitor=${fieldScreen || "-"} focused=${focusedOutput()} field=${buffer.length} verifying=${busy} caps=${capsLock} unlocking=${unlocking} message=${message || "-"} locks=${locks} failures=${failures} last=${lastResult || "-"} power=${powerRequests} test=${testSeconds} pam=${pamDir} ${describeAutolock()}`;
    }

    property string _pending: ""

    property PamContext pam: PamContext {
        configDirectory: root.pamDir
        config: root.pamConfig

        onPamMessage: {
            if (!responseRequired)
                return;
            // pam_unix asks for the password only once: a second request is
            // something odd in the configuration, and it is aborted.
            if (root._pending === "") {
                abort();
                return;
            }
            respond(root._pending);
            root._pending = "";
        }
        onCompleted: result => {
            root._pending = "";
            if (result === PamResult.Success) {
                console.log("lock: password accepted");
                root._accept("ok");
                return;
            }
            root.lastResult = PamResult.toString(result);
            console.log(`lock: password rejected (${root.lastResult})`);
            root._reject(I18n.tr("Incorrect password"));
        }
        onError: error => {
            root._pending = "";
            root.lastResult = PamError.toString(error);
            console.log(`lock: PAM error (${root.lastResult})`);
            root._reject(I18n.tr("Could not verify"));
        }
    }

    // Exit backup: if the view does not report (there is no surface, it was
    // closed), the lock is released anyway. Follows speedScale like the exit.
    property Timer exitFallback: Timer {
        interval: Motion.large * 2
        onTriggered: root._finish()
    }

    // If the compositor does not confirm the lock within this time (it does not
    // support the protocol, there is already another locker), nothing is locked:
    // the request is dropped, so `lock` works again. A wait, not motion.
    readonly property int secureTimeoutMs: 3000
    property Timer secureTimer: Timer {
        interval: root.secureTimeoutMs
        running: root.locked && !root.secure && !root.unlocking
        onTriggered: {
            console.warn("lock: the compositor did not confirm the lock; dropping the request");
            root._reset();
            root.locked = false;
        }
    }

    // SHELL_LOCK_TEST: the auto-unlock of the test instance.
    property Timer testTimer: Timer {
        interval: root.testSeconds * 1000
        running: root.testSeconds > 0 && root.locked && !root.unlocking
        onTriggered: {
            console.log("lock: test auto-unlock (SHELL_LOCK_TEST)");
            root._accept("test");
        }
    }
}
