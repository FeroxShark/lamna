pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The single place for the motion numbers (SMOOTHNESS §3). No duration,
// curve or spring is written outside this file.
//
// The four springs come from motion/tokens.json, which reloads on save.
// Ferox tunes them from the motion lab (debug/MotionLab.qml), which changes
// them live and saves them with saveTokens().
Singleton {
    id: root

    // tokens.json has been read.
    readonly property bool ready: file.loaded

    // --- Global control (§3.7) -------------------------------------------

    // 1.0 normal; slowScale = debug slow motion. Affects everything: springs,
    // durations and stagger.
    property real speedScale: 1.0
    readonly property real slowScale: 0.1
    // The speeds the lab offers.
    readonly property list<real> speedSteps: [1.0, 0.5, 0.25, slowScale]
    // Replaces motion with short fades.
    property bool reducedMotion: false

    // At least one spring is moving. Used to queue data arriving in the middle
    // of an animation (§2) and to measure dropped frames (§8).
    readonly property bool busy: activeSprings > 0
    property int activeSprings: 0

    // --- Springs (§3.1) ---------------------------------------------------

    // The factory values are those of SMOOTHNESS §3.1; the running ones come
    // from `tuning` (further down), that is, from tokens.json.
    readonly property var defaults: ({
        snappy: { response: 0.25, dampingRatio: 0.90 },
        smooth: { response: 0.35, dampingRatio: 0.88 },
        gentle: { response: 0.50, dampingRatio: 0.85 },
        bouncy: { response: 0.40, dampingRatio: 0.72 }
    })
    readonly property list<string> tokenNames: ["snappy", "smooth", "gentle", "bouncy"]

    // hover, press, toggles, chips
    readonly property SpringToken snappy: SpringToken {
        response: root.clampResponse(root.tuning.snappy.response)
        dampingRatio: root.clampDamping(root.tuning.snappy.dampingRatio)
    }
    // popups, panels, menus
    readonly property SpringToken smooth: SpringToken {
        response: root.clampResponse(root.tuning.smooth.response)
        dampingRatio: root.clampDamping(root.tuning.smooth.dampingRatio)
    }
    // large transitions, overlays
    readonly property SpringToken gentle: SpringToken {
        response: root.clampResponse(root.tuning.gentle.response)
        dampingRatio: root.clampDamping(root.tuning.gentle.dampingRatio)
    }
    // occasional delight; at most one visible at a time
    readonly property SpringToken bouncy: SpringToken {
        response: root.clampResponse(root.tuning.bouncy.response)
        dampingRatio: root.clampDamping(root.tuning.bouncy.dampingRatio)
    }

    // What a token accepts. Below dampingRule is forbidden unless explicitly
    // asked for (§3.1): the lab lets you try it, marked as out of rule.
    readonly property real responseMin: 0.10
    readonly property real responseMax: 1.00
    readonly property real dampingMin: 0.50
    readonly property real dampingMax: 1.00
    readonly property real dampingRule: 0.70
    readonly property real tokenStep: 0.01

    // Exits (§3.4): ~70 % of the entrance's response and without bounce.
    readonly property real exitFactor: 0.7
    readonly property SpringToken snappyExit: SpringToken { response: root.snappy.response * root.exitFactor }
    readonly property SpringToken smoothExit: SpringToken { response: root.smooth.response * root.exitFactor }
    readonly property SpringToken gentleExit: SpringToken { response: root.gentle.response * root.exitFactor }

    // The slow fade-out of the cursor effect across monitors (cursorfx/): the
    // seam and the ripple fade with a `gentle` at double response, without
    // bounce, to stay about 600 ms.
    readonly property real cursorFadeFactor: 2
    readonly property SpringToken cursorFade: SpringToken { response: root.gentle.response * root.cursorFadeFactor }
    // The veil before turning the screen off (idle/DimWindow): comes in
    // slowly, a `gentle` at `dimFactor` times its response (a few seconds, so
    // it doesn't startle), and leaves with `snappyExit` on the first input.
    readonly property real dimFactor: 5
    readonly property SpringToken dimIn: SpringToken { response: root.gentle.response * root.dimFactor }
    // The effect's duration ("Duration" slider, in %): scales the `response`
    // of all its springs, never the damping, so the membrane's bounce keeps
    // its shape. 100 % = what it lasts today, `cursorFxMs` (by eye, the seam's
    // fade-out): the slider shows it in ms or s.
    readonly property int cursorFxMs: 600
    readonly property int cursorDurationMin: 50
    readonly property int cursorDurationMax: 300
    readonly property int cursorDurationDefault: 100
    readonly property int cursorDurationStep: 10

    // The mute tab (bar/Droplet): the icon appears in the stretch
    // `dropContentFrom` .. +`dropContentSpan` of the fall (0..1), once it has
    // already peeked out of the pill.
    readonly property real dropContentFrom: 0.45
    readonly property real dropContentSpan: 0.45

    // The mute frame (mute/): appears at full strength and, after
    // `muteHoldMs`, drops to its resting level with a `gentle` at triple
    // response, without bounce (it reads as calming down, not turning off).
    readonly property int muteHoldMs: 4000
    readonly property int muteHold: scaled(muteHoldMs)
    readonly property real muteSettleFactor: 3
    readonly property SpringToken muteSettle: SpringToken { response: root.gentle.response * root.muteSettleFactor }

    // Hover (§4): the leave is a bit slower than the enter and without bounce.
    readonly property SpringToken hoverLeave: SpringToken { response: root.smooth.response }

    // What opacity springs use while reducedMotion is on.
    readonly property SpringToken reduced: SpringToken { response: root.microMs / 1000 }

    // --- Curves and durations for the non-interactive (§3.1) --------------

    // For `easing.type: Easing.BezierSpline` + `easing.bezierCurve`.
    readonly property list<real> curveEnter: [0.2, 0, 0, 1, 1, 1]
    readonly property list<real> curveExit: [0.3, 0, 1, 1, 1, 1]

    // Base values in ms, within the ranges of §3.1.
    property int microMs: 120
    property int standardMs: 250
    property int largeMs: 400
    // Short linear exit of an overlay that leaves at once (the capture).
    property int quickFadeMs: 150
    // The ones used in `duration:` (speedScale already applied).
    readonly property int micro: scaled(microMs)
    readonly property int standard: scaled(standardMs)
    readonly property int large: scaled(largeMs)
    readonly property int quickFade: scaled(quickFadeMs)

    // --- Geometry of entrances, exits and feedback (§3.4, §3.5, §4) --------

    readonly property real enterScale: 0.96
    readonly property real exitScale: 0.97
    readonly property real enterOffset: 8
    readonly property real pressScale: 0.97
    // List stagger: the first staggerMax items stepped, the rest together.
    property int staggerMs: 20
    readonly property int staggerMax: 6
    // How long something revealed by hover waits after the mouse leaves before
    // hiding (the floating pill before collapsing). Doesn't follow speedScale:
    // it is waiting, not motion.
    readonly property int lingerMs: 400
    // How long the mouse has to stay on a row with a submenu in the tray menu
    // (bar/TrayMenu) for it to open, and on another row for the open one to
    // close: crossing diagonally towards the submenu doesn't change it.
    // Waiting: doesn't follow speedScale.
    readonly property int submenuDelayMs: 150
    // How often the collapsed pill looks at what is behind it to pick the
    // line's color (bar/StripTone). Slow on purpose: it is sampling, not
    // motion, and doesn't follow speedScale either.
    readonly property int stripSampleMs: 500
    // How long the bar's volume OSD (bar/VolumeOsd) stays visible after the
    // last change: each change restarts the count. Waiting, not motion:
    // doesn't follow speedScale.
    readonly property int osdHoldMs: 1500
    // How long "Copied" stays on the button of the text window (capture/).
    readonly property int copiedHoldMs: 1200
    // How long the viewer's floating controls (viewer/) stay visible after the
    // last mouse movement. Waiting: doesn't follow speedScale.
    readonly property int viewerHoldMs: 2200
    // How long the collapsed pill stays out on a workspace change or when its
    // monitor gets focus (the glance, bar/BarA), after the last change: show
    // where you are and go back to the line. Shorter than the volume OSD: it
    // is a piece of data read at a glance, not a level being adjusted.
    // Waiting: doesn't follow speedScale.
    readonly property int glanceHoldMs: 1000
    // How long Super has to stay held, with nothing happening in Hyprland
    // (another key, another workspace, another active window), for the
    // workspace view (overview/) to open. Before that, Super only peeks the
    // pill. Waiting: doesn't follow speedScale. 500 ms (Ferox 2026-11-11: 1 s
    // was slow).
    readonly property int overviewHoldMs: 500
    // How far a list moves per wheel notch (ui/WheelScroll): about three rows.
    // The shell gets the raw wheel (±120 per notch, no inertia:
    // ~/.config/smooth-scroll/rueda-cruda.conf) and animates the step itself,
    // with `snappy`.
    readonly property real wheelStep: 96
    // Inertial scroll (ui/SmoothScroll, the one from liquidglassdesign.com:
    // Lenis lerp 0.09, wheel x0.95 ~ wheelStep): the wheel moves a target and
    // the position approaches it each frame by 1 - exp(-scrollLerp * 60 * dt),
    // the same at 60 as at 200 Hz. Under scrollSnap px it snaps and the loop
    // stops.
    readonly property real scrollLerp: 0.09
    readonly property real scrollSnap: 0.5
    // The wheel in steps (ui/WheelNotches): after this long without wheel, the
    // next notch starts from zero (the leftover of the previous one doesn't
    // add up). Waiting: doesn't follow speedScale.
    readonly property int wheelPauseMs: 200
    // Pulse of the recording dot (recording/, in the pill): half an opacity
    // cycle, one way or back, with a soft curve at both ends. It is the only
    // loop allowed: it indicates real activity (§3.5).
    property int recordingPulseMs: 900
    readonly property int recordingPulse: scaled(recordingPulseMs)
    readonly property int pulseEasing: Easing.InOutSine
    // How long a notification (notifs/) stays visible if the app doesn't ask
    // for another time, not counting the time with the mouse over it (which
    // pauses it). Settings.notifSeconds overrides it. Waiting: doesn't follow
    // speedScale.
    readonly property int notifHoldMs: 6000
    // Adaptive duration (Ferox 2026-11-19, Notifs.holdMs): the Settings value
    // is the minimum; each word beyond `notifFreeWords` adds `notifPerWordMs`,
    // up to `notifMaxMs` (what is read at ~200 words per minute). Critical
    // ones don't leave on their own. Waits: they don't follow speedScale.
    readonly property int notifFreeWords: 12
    readonly property int notifPerWordMs: 300
    readonly property int notifMaxMs: 12000
    // With action buttons they stay a bit longer; if the app asks for its own
    // time, never more than `notifAppMaxMs` (Ferox 2026-11-19: they lasted
    // way too long). The mouse over it pauses at most `notifHoverCapMs`: if
    // the HoverHandler doesn't report the mouse left (the card moved from
    // under it), it starts counting again anyway.
    readonly property int notifActionsMs: 2000
    readonly property int notifAppMaxMs: 12000
    readonly property int notifHoverCapMs: 12000
    // The droplet of a notification (notifs/NotifCard): the presence spring
    // (0..1) has two stages. Up to `notifDropStage` the droplet detaches from
    // the pill (its gap drops and it shows); from there to 1 it expands into a
    // card. The content appears in the stretch `notifContentFrom` ..
    // +`notifContentSpan` of the expansion (0..1), with the glass almost at
    // its size. On closing, the path is the same in reverse.
    readonly property real notifDropStage: 0.35
    readonly property real notifContentFrom: 0.5
    readonly property real notifContentSpan: 0.4
    // The notification stack (notifs/NotifCard, bar/NotifEntry): those of the
    // same app stack up, the newest in front, and up to `stackPeek` peek out
    // behind like playing cards. Each place back loses `stackStep` of scale
    // and `stackFade` of opacity; how much each peeks out below is a spacing
    // (`Theme.space.sm`, set by the view).
    readonly property int stackPeek: 2
    readonly property real stackStep: 0.04
    readonly property real stackFade: 0.3
    // How often the relative time ("3 min ago") in the notification panel is
    // refreshed while it is open. Waiting: doesn't follow speedScale.
    readonly property int notifAgeMs: 30000
    // Shake of the password field on rejection (lock/): a `snappy` spring that
    // goes through these targets, in multiples of shakeOffset (px), one every
    // shakeStepMs. Each target change keeps the velocity: the result is a
    // wobble that dies out, with the damping of the tokens.
    readonly property real shakeOffset: 12
    readonly property list<real> shakeSteps: [1, -0.8, 0.5, -0.25, 0]
    property int shakeStepMs: 45
    readonly property int shakeStep: scaled(shakeStepMs)
    // How long PAM has to take for "Verifying…" to show below the field
    // (lock/): pam_unix with nodelay answers almost instantly, and a notice
    // that comes and goes in a blink is noise. Waiting: doesn't follow
    // speedScale.
    readonly property int lockBusyDelayMs: 150
    // How long a power button on the lock screen stays armed ("Tap again to
    // power off") waiting for the second click; then it disarms itself.
    // Waiting: doesn't follow speedScale.
    readonly property int powerArmMs: 4000
    // How long the lock screen stays awake without input (the field, the blur)
    // before going back to ghost (Ferox 2026-11-15, the mockup: 8 s). Waiting:
    // doesn't follow speedScale.
    readonly property int lockGhostMs: 8000

    // --- Helpers ----------------------------------------------------------

    readonly property real timeScale: Math.max(0.01, speedScale)
    // A frame longer than this is integrated as if it had lasted this: on a
    // hitch the animation falls behind instead of jumping.
    readonly property real maxFrameTime: 1 / 30

    function scaled(ms: real): int {
        return Math.round(ms / timeScale);
    }

    // Entrance delay of item `index` in a list.
    function stagger(index: int): int {
        return scaled(Math.min(index, staggerMax) * staggerMs);
    }

    // From progress (0 = closed, 1 = open) to entrance scale and offset. With
    // reducedMotion there is no movement: only the fade remains.
    function scaleAt(progress: real): real {
        return reducedMotion ? 1 : enterScale + (1 - enterScale) * progress;
    }
    function offsetAt(progress: real): real {
        return reducedMotion ? 0 : enterOffset * (1 - progress);
    }
    // The mirror of scaleAt for what comes in from bigger (the wallpaper on
    // change: it arrives zooming in, 1/enterScale → 1).
    function zoomAt(progress: real): real {
        return reducedMotion ? 1 : 2 - scaleAt(progress);
    }
    // From press progress (0 = released, 1 = pressed) to scale.
    function pressAt(progress: real): real {
        return reducedMotion ? 1 : 1 - (1 - pressScale) * progress;
    }

    // --- Live-tunable tokens ----------------------------------------------

    function clampResponse(v: real): real {
        return Math.max(responseMin, Math.min(responseMax, v));
    }
    function clampDamping(v: real): real {
        return Math.max(dampingMin, Math.min(dampingMax, v));
    }

    // The spring named `name` (one of tokenNames).
    function token(name: string): SpringToken {
        return root[name];
    }

    // Changes a token live. Doesn't touch the file: saveTokens() does that.
    function setToken(name: string, response: real, dampingRatio: real) {
        const t = tuning[name];
        t.response = _round(clampResponse(response));
        t.dampingRatio = _round(clampDamping(dampingRatio));
    }

    // Resets all four to the factory values, also without saving.
    function resetTokens() {
        for (const name of tokenNames)
            setToken(name, defaults[name].response, defaults[name].dampingRatio);
    }

    // Writes the current values to tokens.json without blocking the UI thread.
    // Reports with tokensSaved() or tokensSaveFailed().
    function saveTokens() {
        _writing = snapshot();
        file.setText(JSON.stringify(_writing, null, 2) + "\n");
    }

    signal tokensSaved()
    signal tokensSaveFailed(string reason)

    // The four tokens as a plain object, shaped like tokens.json.
    function snapshot(): var {
        const out = {};
        for (const name of tokenNames)
            out[name] = { response: tuning[name].response, dampingRatio: tuning[name].dampingRatio };
        return out;
    }

    // What is in the file, and whether what is running differs.
    property var saved: defaults
    readonly property bool dirty: tokenNames.some(name => tuning[name].response !== saved[name].response || tuning[name].dampingRatio !== saved[name].dampingRatio)

    property var _writing: null

    function _round(v: real): real {
        // Dividing by an integer leaves no floating point noise in the file.
        return Math.round(v / tokenStep) / Math.round(1 / tokenStep);
    }

    // The ones below are only the fallback if tokens.json is missing or broken.
    readonly property JsonAdapter tuning: JsonAdapter {
        property JsonObject snappy: JsonObject {
            property real response: root.defaults.snappy.response
            property real dampingRatio: root.defaults.snappy.dampingRatio
        }
        property JsonObject smooth: JsonObject {
            property real response: root.defaults.smooth.response
            property real dampingRatio: root.defaults.smooth.dampingRatio
        }
        property JsonObject gentle: JsonObject {
            property real response: root.defaults.gentle.response
            property real dampingRatio: root.defaults.gentle.dampingRatio
        }
        property JsonObject bouncy: JsonObject {
            property real response: root.defaults.bouncy.response
            property real dampingRatio: root.defaults.bouncy.dampingRatio
        }
    }

    FileView {
        id: file
        path: Quickshell.shellPath("motion/tokens.json")
        adapter: root.tuning
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.saved = root.snapshot()
        onLoadFailed: error => console.warn("Motion: could not read tokens.json:", FileViewError.toString(error)) // i18n: no
        onSaved: {
            root.saved = root._writing;
            root.tokensSaved();
        }
        onSaveFailed: error => {
            console.warn("Motion: could not save tokens.json:", FileViewError.toString(error));
            root.tokensSaveFailed(FileViewError.toString(error));
        }
    }
}
