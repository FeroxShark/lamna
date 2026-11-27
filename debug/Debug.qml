pragma Singleton
// i18n: no

import QtQuick
import Quickshell

// Log of slow operations on the UI thread (SMOOTHNESS §8): every measured
// block that takes longer than `slowMs` is printed with its name.
//
//     Debug.measure("lab.save", () => Motion.saveTokens())
//
//     // Where building a function is not convenient (something per frame):
//     if (!Debug.active) { work(); return; }
//     const t = Debug.mark();
//     work();
//     Debug.elapsed("Spring", t, objectName);
//
// It only measures while `active`: the overlay (while visible), the checklist
// and `./run.sh ipc call debug measure` turn it on. Off, `measure` is a plain
// call to the function.
//
// The QML clock (Date.now) has 1 ms resolution: "took 3 ms" means between 2
// and 4. Enough to tell what goes over the limit from what does not.
//
// What does not run in JavaScript (layout, polish, render) is not seen here: a
// dropped frame with no slow operation in the log comes from there.
Singleton {
    id: root

    property bool active: false
    readonly property real slowMs: 2

    // Since measuring was turned on.
    property int slowCount: 0
    property string lastSlow: ""

    signal slow(string name, real ms)

    // What the §11 checklist knows how to spam. Each one signs up on creation
    // with `register(this)` and leaves with `unregister(this)`, and has:
    //   spamName              how it appears in the report
    //   spamTest(perSec, s)   starts the spam test
    //   spamLeft              changes left
    //   spamQuiet             closed and nothing animating
    //   maxStep               largest progress jump between two frames
    //   shown (optional)      if present, the checklist opens it to test it
    property list<QtObject> spamTargets: []

    function register(target: QtObject) {
        if (spamTargets.indexOf(target) < 0)
            spamTargets.push(target);
    }
    function unregister(target: QtObject) {
        const i = spamTargets.indexOf(target);
        if (i >= 0)
            spamTargets.splice(i, 1);
    }

    function measure(name: string, fn: var): var {
        if (!active)
            return fn();
        const t0 = Date.now();
        try {
            return fn();
        } finally {
            _check(name, "", Date.now() - t0);
        }
    }

    // Start mark for `elapsed`. -1 if not measuring.
    function mark(): real {
        return active ? Date.now() : -1;
    }

    // `detail` is appended to the name only if the operation was slow. It can be
    // a function: then building the text costs nothing in the normal case.
    function elapsed(name: string, t0: real, detail: var) {
        if (t0 >= 0)
            _check(name, detail, Date.now() - t0);
    }

    function _check(name: string, detail: var, ms: real) {
        if (ms <= slowMs)
            return;
        const extra = typeof detail === "function" ? detail() : detail;
        const full = extra ? `${name} ${extra}` : name;
        slowCount += 1;
        lastSlow = `${full} ${ms} ms`;
        console.warn(`slow: ${full} took ${ms} ms on the UI thread (limit ${slowMs} ms)`);
        slow(full, ms);
    }

    onActiveChanged: {
        if (active)
            slowCount = 0;
    }
}
