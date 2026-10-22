import QtQuick
import qs.motion

// La ruedita sobre un Flickable: cada muesca baja Motion.wheelStep px (unas
// cinco filas) con el resorte Motion.wheelSpring, en vez del flick de Qt, que
// con la rueda cruda (±120 por muesca, ~/.config/smooth-scroll/rueda-cruda.conf)
// avanza muy poco. Las muescas seguidas suman destino sin perder la
// velocidad; el touchpad (pixelDelta) va 1:1, sin resorte, y al soltar sigue
// con la velocidad que llevaba, con inercia (§3.6).
//
//     Flickable { id: list; ...; WheelScroll { flickable: list } }
//
// Puede ir adentro del Flickable o en un ancestro; en un ancestro, el
// Flickable tiene que ignorar la rueda (`interactive: false`), si no la toma
// él primero. Sin para dónde ir (todo entra) la deja pasar.
WheelHandler {
    id: root

    property Flickable flickable: null

    readonly property real top: flickable ? flickable.originY - flickable.topMargin : 0
    readonly property real bottom: flickable ? Math.max(top, flickable.originY + flickable.contentHeight + flickable.bottomMargin - flickable.height) : 0
    readonly property bool scrollable: bottom > top

    target: null
    enabled: flickable !== null && scrollable
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad

    function clamp(y: real): real {
        return Math.max(top, Math.min(bottom, y));
    }

    // Un handler no tiene propiedad por defecto: el resorte va en una propia.
    // Sigue a contentY también al llegar (y con reducedMotion, que salta).
    readonly property Spring spring: Spring {
        token: Motion.wheelSpring
        precision: 0.5
        onValueChanged: {
            if (root.flickable)
                root.flickable.contentY = value;
        }
    }

    // Touchpad: velocidad de los dedos (px/s, EMA) para la inercia al soltar.
    property real touchVelocity: 0
    property real touchLast: 0
    readonly property Timer touchEnd: Timer {
        interval: Motion.touchEndMs
        onTriggered: root.release()
    }

    // Los dedos se levantaron: el resorte sigue con la velocidad que llevaban
    // y llega a `touchGlide` segundos de recorrido.
    function release() {
        const v = root.touchVelocity;
        root.touchVelocity = 0;
        touchEnd.stop();
        const f = root.flickable;
        if (!f || Math.abs(v) < Motion.touchMinVelocity)
            return;
        const spring = root.spring;
        // v es la de pixelDelta; contentY se mueve al revés.
        const y = f.contentY;
        const to = root.clamp(y - v * Motion.touchGlide);
        spring.token = Motion.smooth;
        spring.jump(y);
        spring.to = to;
        spring.fling(Math.abs(to - y) < 1 ? 0 : -v);
    }

    onWheel: event => {
        const f = root.flickable;
        const spring = root.spring;
        if (event.pixelDelta.y !== 0) {
            const now = Date.now();
            const dt = Math.max(4, now - root.touchLast);
            // Un gesto nuevo (más de un parón de distancia) arranca sin velocidad.
            const fresh = now - root.touchLast > Motion.touchEndMs * 2;
            root.touchVelocity = fresh ? 0 : root.touchVelocity * 0.5 + event.pixelDelta.y / dt * 1000 * 0.5;
            root.touchLast = now;
            spring.token = Motion.wheelSpring;
            spring.to = root.clamp(f.contentY - event.pixelDelta.y);
            spring.jump(spring.to);
            f.contentY = spring.to;
            touchEnd.restart();
            if (event.phase === Qt.ScrollEnd)
                root.release();
            return;
        }
        if (event.phase === Qt.ScrollEnd && touchEnd.running) {
            root.release();
            return;
        }
        if (event.angleDelta.y === 0) {
            event.accepted = false;
            return;
        }
        root.notch(event.angleDelta.y / 120);
    }

    // `n` muescas (con signo; positivo = hacia arriba). Las seguidas suman al
    // destino, desde donde iba o desde donde está.
    function notch(n: real) {
        const f = root.flickable;
        const spring = root.spring;
        spring.token = Motion.wheelSpring;
        const from = spring.running ? spring.to : f.contentY;
        if (!spring.running)
            spring.jump(f.contentY);
        spring.to = root.clamp(from - n * Motion.wheelStep);
    }
}
