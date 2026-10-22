import QtQuick
import qs.motion

// La ruedita sobre un Flickable: cada muesca baja Motion.wheelStep px (unas
// tres filas) con un resorte `snappy` propio, en vez del flick de Qt, que con
// la rueda cruda (±120 por muesca, ~/.config/smooth-scroll/rueda-cruda.conf)
// avanza muy poco. Las muescas seguidas suman destino sin perder la
// velocidad; el touchpad (pixelDelta) va 1:1, sin resorte (§3.6).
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
        token: Motion.snappy
        precision: 0.5
        onValueChanged: {
            if (root.flickable)
                root.flickable.contentY = value;
        }
    }

    onWheel: event => {
        const f = root.flickable;
        const spring = root.spring;
        if (event.pixelDelta.y !== 0) {
            spring.to = root.clamp(f.contentY - event.pixelDelta.y);
            spring.jump(spring.to);
            f.contentY = spring.to;
            return;
        }
        if (event.angleDelta.y === 0) {
            event.accepted = false;
            return;
        }
        // Desde donde iba (seguido), o desde donde está.
        const from = spring.running ? spring.to : f.contentY;
        if (!spring.running)
            spring.jump(f.contentY);
        spring.to = root.clamp(from - event.angleDelta.y / 120 * Motion.wheelStep);
    }
}
