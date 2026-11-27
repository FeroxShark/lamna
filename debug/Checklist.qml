// i18n: no
import QtQuick
import qs.motion

// The automatable part of the Definition of Done (SMOOTHNESS §11).
//
//     ./run.sh checklist                    runs everything and waits for the report
//     ./run.sh ipc call debug checklist     starts it
//     ./run.sh ipc call debug report        "running" or the report
//
// For each entry in Debug.spamTargets (the lab always; the demo with
// SHELL_DEMO=1) it runs the spam test at 10 changes per second, first normal
// and then with reducedMotion, and measures:
//   - the largest progress jump between two frames (an interruption that
//     jumped shows up there);
//   - that it ends closed and still (no stuck states);
//   - the frames dropped during the test;
//   - the slow UI thread operations (Debug.measure).
// If the target has `shown` (the lab), it opens it for the test and then
// leaves it as it was. During the test the speed goes back to 1×.
//
// What needs eyes (slow motion, origin, real mouse, backdrops) goes at the end
// of the report as a list of what is left to look at.
QtObject {
    id: root

    required property FrameStats stats

    readonly property bool running: _steps.length > 0
    property string report: ""

    // Rate and duration of the spam test (§11: ~10 per second).
    readonly property real spamPerSecond: 10
    readonly property real spamSeconds: 3
    readonly property real reducedSeconds: 2
    // How long to wait for something to open before spamming it, and for it to
    // settle after the last change.
    readonly property int openWaitMs: 800
    readonly property int settleTimeoutMs: 3000
    // At 200 Hz a popup spring advances ~0.06 per frame at its fastest point;
    // more than this between two frames is a jump.
    readonly property real maxStepAllowed: 0.15

    property var _steps: []
    property var _results: []
    property var _saved: ({})
    property real _stepStart: 0

    function start(): string {
        if (running)
            return "checklist running";
        const targets = Array.from(Debug.spamTargets);
        if (targets.length === 0)
            return "nothing to spam (neither lab nor demo)";

        _saved = { speedScale: Motion.speedScale, reducedMotion: Motion.reducedMotion };
        Motion.speedScale = 1;
        Motion.reducedMotion = false;
        _results = [];
        report = "";

        const steps = [];
        for (const t of targets) {
            const opened = t.shown === false;
            if (opened)
                steps.push(_showStep(t, true));
            steps.push(_spamStep(t, false, spamSeconds));
            steps.push(_spamStep(t, true, reducedSeconds));
            if (opened)
                steps.push(_showStep(t, false));
        }
        _steps = steps;
        _begin();
        return `checklist running: ~${Math.ceil(_estimateSeconds(targets))} s`;
    }

    function _estimateSeconds(targets: var): real {
        return targets.length * (spamSeconds + reducedSeconds + 2) + 1;
    }

    // Opens or closes the target and measures the frames meanwhile.
    function _showStep(t: var, open: bool): var {
        const result = { kind: open ? "open" : "close", name: t.spamName };
        let slowBefore = 0;
        return {
            begin: () => {
                stats.beginSession();
                slowBefore = Debug.slowCount;
                t.shown = open;
            },
            done: elapsed => {
                if (elapsed < openWaitMs)
                    return false;
                Object.assign(result, {
                    frames: stats.sessionFrames,
                    dropped: stats.sessionDropped,
                    worstMs: stats.sessionWorstMs,
                    slow: Debug.slowCount - slowBefore
                });
                _results.push(result);
                return true;
            }
        };
    }

    function _spamStep(t: var, reduced: bool, seconds: real): var {
        const result = { kind: "spam", name: t.spamName, reduced: reduced, seconds: seconds };
        let slowBefore = 0;
        return {
            begin: () => {
                Motion.reducedMotion = reduced;
                stats.beginSession();
                slowBefore = Debug.slowCount;
                t.spamTest(spamPerSecond, seconds);
            },
            done: elapsed => {
                const finished = t.spamLeft === 0 && t.spamQuiet;
                if (!finished && elapsed < (seconds * 1000 + settleTimeoutMs))
                    return false;
                Motion.reducedMotion = false;
                Object.assign(result, {
                    quiet: finished,
                    maxStep: t.maxStep,
                    frames: stats.sessionFrames,
                    dropped: stats.sessionDropped,
                    worstMs: stats.sessionWorstMs,
                    slow: Debug.slowCount - slowBefore
                });
                _results.push(result);
                return true;
            }
        };
    }

    function _begin() {
        _stepStart = Date.now();
        _steps[0].begin();
        _ticker.start();
    }

    function _tick() {
        if (!_steps[0].done(Date.now() - _stepStart))
            return;
        const rest = _steps.slice(1);
        if (rest.length > 0) {
            _steps = rest;
            _begin();
            return;
        }
        _ticker.stop();
        Motion.speedScale = _saved.speedScale;
        Motion.reducedMotion = _saved.reducedMotion;
        report = _format();
        _steps = [];
    }

    function _format(): string {
        const lines = ["Checklist §11: automated checks"];
        let failed = 0;
        for (const r of _results) {
            const frames = `${r.dropped} frames dropped of ${r.frames} (worst ${r.worstMs.toFixed(2)} ms), ${r.slow} slow operations`;
            if (r.kind !== "spam") {
                const shownOk = r.dropped === 0 && r.slow === 0;
                if (!shownOk)
                    failed += 1;
                lines.push(`[${shownOk ? "ok" : "FAIL"}] ${r.kind} ${r.name}: ${frames}`);
                continue;
            }
            const ok = r.quiet && r.maxStep <= maxStepAllowed && r.dropped === 0 && r.slow === 0;
            if (!ok)
                failed += 1;
            const mode = r.reduced ? " with reducedMotion" : "";
            lines.push(`[${ok ? "ok" : "FAIL"}] spam ${r.name}${mode} (${spamPerSecond}/s, ${r.seconds} s): `
                + `maxStep ${r.maxStep.toFixed(3)} (limit ${maxStepAllowed}), `
                + `${r.quiet ? "ends closed and still" : "did NOT settle"}, ${frames}`);
        }
        const exits = [["snappy", Motion.snappyExit], ["smooth", Motion.smoothExit], ["gentle", Motion.gentleExit]];
        const exitsOk = exits.every(([name, exit]) => exit.response < Motion.token(name).response);
        if (!exitsOk)
            failed += 1;
        lines.push(`[${exitsOk ? "ok" : "FAIL"}] exits faster than entrances: `
            + exits.map(([name, exit]) => `${name} ${exit.response.toFixed(3)} < ${Motion.token(name).response}`).join(", "));
        lines.push(failed === 0 ? "All automated checks passed." : `${failed} failed.`);
        lines.push("");
        lines.push("Left to check (manual):");
        lines.push("- Slow motion: `debug slowmo` and open/close each piece. No velocity breaks, pop-in or layout jumps.");
        lines.push("- Origin: each popup grows from the button that opened it and returns to it.");
        lines.push("- Hover and press with the real mouse: feedback shows on the next frame (`lab status` counts hoverDemo and pressDemo).");
        lines.push("- Legibility: `debug backdrop light`, `dark`, `saturated` and `off` (with the blur layerrule set).");
        lines.push("- reducedMotion on screen: `debug reduced`, a short fade shows and nothing moves.");
        lines.push("- Tokens: only from Motion and Theme (`./run.sh checklist` looks for loose numbers in the .qml files).");
        return lines.join("\n");
    }

    property Timer _ticker: Timer {
        interval: 100
        repeat: true
        onTriggered: root._tick()
    }
}
