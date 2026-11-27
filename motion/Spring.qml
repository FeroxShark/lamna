import QtQuick
import qs.debug

// A spring that follows `to` and publishes `value`. Replaces
// SpringAnimation, which integrates at a fixed 62.5 Hz (see CLAUDE.md §8).
//
//     Spring { id: hover; token: Motion.snappy; to: area.containsMouse ? 1 : 0 }
//     scale: 1 + 0.04 * hover.value
//
// Changing `to` on any frame redirects without losing the velocity. Each
// frame advances with the exact solution of the damped oscillator, so the
// result doesn't depend on the frame rate or on a late frame.
QtObject {
    id: root

    property SpringToken token: Motion.snappy
    property real to: 0
    // Distance to the target below which it counts as at rest. Works as is for
    // 0..1 progress and for pixels.
    property real precision: 0.001
    // true if what it drives is opacity or color. With reducedMotion those do
    // a short fade; those that move something (fade: false) jump to the target.
    property bool fade: false

    readonly property real value: _value
    // Units per second.
    readonly property real velocity: _velocity
    readonly property bool running: _ticker.running

    signal settled()

    // Sets the value without animating (1:1 drag, initial state).
    function jump(v: real) {
        _value = v;
        _velocity = 0;
        _wake();
    }

    // Shifts the value without touching the velocity or the distance left. To
    // follow 1:1 something being dragged while the spring is still arriving:
    // move `to` and shift the value by the same amount.
    function shift(delta: real) {
        _value += delta;
    }

    // Releases with the velocity inherited from a gesture (§3.6).
    function fling(v: real) {
        _velocity = v;
        _wake();
    }

    property real _value: 0
    property real _velocity: 0
    property bool _ready: false

    onToChanged: _wake()
    Component.onCompleted: {
        _value = to;
        _ready = true;
    }
    Component.onDestruction: _setRunning(false)

    function _setRunning(on: bool) {
        if (_ticker.running === on)
            return;
        _ticker.running = on;
        Motion.activeSprings += on ? 1 : -1;
    }

    function _wake() {
        if (!_ready) {
            _value = to;
            return;
        }
        if (Motion.reducedMotion && !fade) {
            _rest();
            return;
        }
        _setRunning(_value !== to || _velocity !== 0);
    }

    function _rest() {
        _value = to;
        _velocity = 0;
        const wasRunning = _ticker.running;
        _setRunning(false);
        if (wasRunning)
            settled();
    }

    // With Debug.active it measures each step, which includes the bindings
    // that depend on `value`. Logged with the spring's objectName.
    function _step(frameTime: real) {
        if (!Debug.active) {
            _advance(frameTime);
            return;
        }
        const t0 = Debug.mark();
        _advance(frameTime);
        Debug.elapsed("Spring", t0, objectName || "no objectName"); // i18n: no
    }

    function _advance(frameTime: real) {
        if (Motion.reducedMotion && !fade) {
            _rest();
            return;
        }
        const tk = Motion.reducedMotion ? Motion.reduced : token;
        const w = tk.omega;
        const z = tk.dampingRatio;
        const t = Math.min(frameTime, Motion.maxFrameTime) * Motion.timeScale;
        // x: displacement from the target.
        const x = _value - to;
        const v = _velocity;
        let nx, nv;
        if (z < 0.9999) {
            const wd = w * Math.sqrt(1 - z * z);
            const e = Math.exp(-z * w * t);
            const c = Math.cos(wd * t);
            const s = Math.sin(wd * t);
            const b = (v + z * w * x) / wd;
            nx = e * (x * c + b * s);
            nv = e * (v * c - (z * w * b + wd * x) * s);
        } else if (z <= 1.0001) {
            const e = Math.exp(-w * t);
            const b = v + w * x;
            nx = e * (x + b * t);
            nv = e * (b - w * (x + b * t));
        } else {
            const q = w * Math.sqrt(z * z - 1);
            const r1 = -z * w + q;
            const r2 = -z * w - q;
            const c1 = (v - r2 * x) / (r1 - r2);
            const c2 = x - c1;
            const e1 = Math.exp(r1 * t);
            const e2 = Math.exp(r2 * t);
            nx = c1 * e1 + c2 * e2;
            nv = c1 * r1 * e1 + c2 * r2 * e2;
        }
        if (Math.abs(nx) < precision && Math.abs(nv) < precision * w) {
            _rest();
            return;
        }
        _velocity = nv;
        _value = to + nx;
    }

    property FrameAnimation _ticker: FrameAnimation {
        onTriggered: root._step(frameTime)
    }
}
