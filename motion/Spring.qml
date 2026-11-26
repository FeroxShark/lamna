import QtQuick
import qs.debug

// Resorte que sigue a `to` y publica `value`. Reemplaza a SpringAnimation,
// que integra a 62,5 Hz fijos (ver CLAUDE.md §8).
//
//     Spring { id: hover; token: Motion.snappy; to: area.containsMouse ? 1 : 0 }
//     scale: 1 + 0.04 * hover.value
//
// Cambiar `to` en cualquier frame redirige sin perder la velocidad. Cada frame
// avanza con la solución exacta del oscilador amortiguado, así que el
// resultado no depende del frame rate ni de un frame que llegue tarde.
QtObject {
    id: root

    property SpringToken token: Motion.snappy
    property real to: 0
    // Distancia al destino a partir de la cual se considera quieto. Sirve tal
    // cual para progreso 0..1 y para píxeles.
    property real precision: 0.001
    // true si lo que maneja es opacidad o color. Con reducedMotion esos hacen
    // un fade corto; los que mueven algo (fade: false) saltan al destino.
    property bool fade: false

    readonly property real value: _value
    // Unidades por segundo.
    readonly property real velocity: _velocity
    readonly property bool running: _ticker.running

    signal settled()

    // Pone el valor sin animar (arrastre 1:1, estado inicial).
    function jump(v: real) {
        _value = v;
        _velocity = 0;
        _wake();
    }

    // Corre el valor sin tocar la velocidad ni lo que falta para llegar. Para
    // seguir 1:1 algo que se arrastra mientras el resorte todavía viene
    // llegando: se mueve `to` y se corre el valor lo mismo.
    function shift(delta: real) {
        _value += delta;
    }

    // Suelta con velocidad heredada de un gesto (§3.6).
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

    // Con Debug.active mide cada paso, que incluye los bindings que
    // dependen de `value`. Se loguea con el objectName del resorte.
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
        // x: desplazamiento respecto del destino.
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
