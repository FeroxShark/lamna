import QtQuick

// Minimal spring for Surface (the shell's motion/Spring, without its
// singletons): it follows `to` and publishes `value`, using the exact solution
// of the damped oscillator on each frame, so it does not depend on the frame
// rate. It only runs while moving.
QtObject {
    id: root

    // Seconds per oscillation and damping (the shell's Motion.smooth).
    property real response: 0.35
    property real dampingRatio: 0.88
    property real to: 0
    property real precision: 0.001

    readonly property real value: _value

    property real _value: 0
    property real _velocity: 0
    property bool _ready: false

    onToChanged: _wake()
    Component.onCompleted: {
        _value = to;
        _ready = true;
    }

    function _wake() {
        if (!_ready) {
            _value = to;
            return;
        }
        _ticker.running = _value !== to || _velocity !== 0;
    }

    function _advance(frameTime: real) {
        const w = 2 * Math.PI / Math.max(0.001, response);
        const z = dampingRatio;
        const t = Math.min(frameTime, 1 / 30);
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
        } else {
            const e = Math.exp(-w * t);
            const b = v + w * x;
            nx = e * (x + b * t);
            nv = e * (b - w * (x + b * t));
        }
        if (Math.abs(nx) < precision && Math.abs(nv) < precision * w) {
            _value = to;
            _velocity = 0;
            _ticker.running = false;
            return;
        }
        _velocity = nv;
        _value = to + nx;
    }

    property FrameAnimation _ticker: FrameAnimation {
        onTriggered: root._advance(frameTime)
    }
}
