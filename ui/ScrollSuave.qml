pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import qs.motion
import qs.theme
import qs.services as Services

// Scroll de una lista (Flickable) como el de liquidglassdesign.com:
//
//  - La rueda no mueve el contenido: mueve un OBJETIVO (±Motion.wheelStep por
//    muesca, acotado al rango) y la posición se le acerca cada cuadro,
//    `pos += (objetivo - pos) * (1 - exp(-scrollLerp * 60 * dt))`: inercia
//    igual a 60 que a 200 Hz. A menos de scrollSnap px se clava y el bucle se
//    apaga: con la lista quieta no corre nada.
//  - El touchpad (pixelDelta) sigue al dedo 1:1, sin suavizado.
//  - El teclado y todo lo programático pasa por el mismo objetivo: `scrollTo`
//    y `reveal` (que también se llama solo con el control enfocado que
//    queda fuera de vista).
//  - Los bordes se desvanecen a transparente (máscara de gradiente, no a un
//    color: debajo hay vidrio) solo del lado que tiene contenido oculto, y el
//    desvanecido crece con lo que se aleja del tope, sin saltos. Sin barra.
//  - Con reducedMotion o el modo gamer, el scroll es directo y sin máscara.
//
//     Flickable { id: list; ... }
//     ScrollSuave { flickable: list; anchors.fill: parent }
//
// Va en el Flickable o en un ancestro con el área donde se quiere la rueda;
// en un ancestro el Flickable tiene que ir con `interactive: false`. Sin
// para dónde ir (todo entra) deja pasar la rueda.
Item {
    id: root

    property Flickable flickable: null
    // Alto del desvanecido de arriba y de abajo.
    property real fadeTop: Theme.space.xl
    property real fadeBottom: Theme.space.xl * 2
    property bool fade: true

    readonly property real minY: flickable ? flickable.originY - flickable.topMargin : 0
    readonly property real maxY: flickable ? Math.max(minY, flickable.originY + flickable.contentHeight + flickable.bottomMargin - flickable.height) : 0
    readonly property bool scrollable: maxY > minY
    readonly property bool direct: Motion.reducedMotion || Services.Gamer.active
    readonly property bool fading: fade && !Services.Gamer.active && scrollable && flickable !== null
    readonly property bool animating: ticker.running

    // Adónde va la lista. En reposo es donde está.
    property real objetivo: 0

    function clamp(y: real): real {
        return Math.max(minY, Math.min(maxY, y));
    }

    // Lleva la lista a `y` (acotado), suave o directo.
    function scrollTo(y: real) {
        if (!flickable)
            return;
        if (!ticker.running)
            objetivo = flickable.contentY;
        objetivo = clamp(y);
        if (direct) {
            _stop();
            flickable.contentY = objetivo;
        } else {
            _wake();
        }
    }

    // Lo mínimo para que `item` (de adentro de la lista) se vea entero,
    // fuera de los desvanecidos.
    function reveal(item: Item) {
        const f = root.flickable;
        if (!f || !item)
            return;
        let inside = false;
        for (let p = item; p; p = p.parent) {
            if (p === f.contentItem) {
                inside = true;
                break;
            }
        }
        if (!inside)
            return;
        const y = f.contentItem.mapFromItem(item, 0, 0).y;
        const h = item.height;
        const from = ticker.running ? objetivo : f.contentY;
        const lo = y - fadeTop;
        const hi = y + h + fadeBottom - f.height;
        if (lo < from)
            scrollTo(lo);
        else if (hi > from)
            scrollTo(hi);
    }

    function _wake() {
        if (!ticker.running && Math.abs(objetivo - flickable.contentY) > Motion.scrollSnap) {
            ticker.running = true;
            Motion.activeSprings += 1;
        }
    }
    function _stop() {
        if (ticker.running) {
            ticker.running = false;
            Motion.activeSprings -= 1;
        }
    }
    Component.onDestruction: _stop()

    FrameAnimation {
        id: ticker

        onTriggered: {
            const f = root.flickable;
            if (!f || root.direct) {
                root._stop();
                return;
            }
            root.objetivo = root.clamp(root.objetivo);
            const dt = Math.min(frameTime, Motion.maxFrameTime) * Motion.timeScale;
            const k = 1 - Math.exp(-Motion.scrollLerp * 60 * dt);
            const falta = root.objetivo - f.contentY;
            if (Math.abs(falta) <= Motion.scrollSnap) {
                f.contentY = root.objetivo;
                root._stop();
            } else {
                f.contentY += falta * k;
            }
        }
    }

    WheelHandler {
        target: null
        enabled: root.flickable !== null && root.scrollable
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad

        onWheel: event => {
            const f = root.flickable;
            if (event.pixelDelta.y !== 0) {
                // Al dedo, sin suavizado.
                root._stop();
                root.objetivo = root.clamp(f.contentY - event.pixelDelta.y);
                f.contentY = root.objetivo;
                return;
            }
            if (event.angleDelta.y === 0) {
                event.accepted = false;
                return;
            }
            const from = ticker.running ? root.objetivo : f.contentY;
            root.scrollTo(from - event.angleDelta.y / 120 * Motion.wheelStep);
        }
    }

    // Tab (o lo que sea) a un control que queda fuera de vista.
    readonly property Item focused: root.Window.window?.activeFocusItem ?? null
    onFocusedChanged: reveal(focused)

    // --- Desvanecido de bordes ---------------------------------------------

    readonly property real y0: flickable ? flickable.contentY : 0
    readonly property real topAmt: fading ? Math.max(0, Math.min(1, (y0 - minY) / Math.max(1, fadeTop))) : 0
    readonly property real bottomAmt: fading ? Math.max(0, Math.min(1, (maxY - y0) / Math.max(1, fadeBottom))) : 0
    readonly property real h: flickable ? Math.max(1, flickable.height) : 1

    // La máscara: opaca en el medio, a transparente en las puntas, y solo
    // del lado con contenido oculto.
    Item {
        id: mask

        visible: false
        width: root.flickable ? root.flickable.width : 0
        height: root.flickable ? root.flickable.height : 0
        layer.enabled: root.fading

        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop {
                    position: 0
                    color: Qt.rgba(0, 0, 0, 1 - root.topAmt)
                }
                GradientStop {
                    position: Math.min(0.5, root.fadeTop / root.h)
                    color: "black"
                }
                GradientStop {
                    position: Math.max(0.5, 1 - root.fadeBottom / root.h)
                    color: "black"
                }
                GradientStop {
                    position: 1
                    color: Qt.rgba(0, 0, 0, 1 - root.bottomAmt)
                }
            }
        }
    }

    Component {
        id: efecto

        MultiEffect {
            maskEnabled: true
            maskSource: mask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }
    }

    Binding {
        target: root.flickable ? root.flickable.layer : null
        property: "enabled"
        value: root.fading
        when: root.flickable !== null
    }
    Binding {
        target: root.flickable ? root.flickable.layer : null
        property: "effect"
        value: efecto
        when: root.flickable !== null && root.fading
    }
}
