import QtQuick
import qs.motion

// Deslizar de izquierda a derecha para descartar (las tarjetas de
// notificación y sus filas del panel, Ferox 2026-11-19). Va encima de lo que
// se desliza, ocupando todo su lugar, y no come el click: es un
// DragHandler, que solo toma el gesto pasado el umbral de arrastre de Qt
// (un click o un toque quieto siguen llegando a lo de abajo).
//
// `offset` es cuánto corrió (px, solo hacia la derecha): 1:1 mientras el
// dedo o el mouse arrastran y, al soltar, un resorte `smooth` que hereda
// ese punto: vuelve a 0 si no llegó a `threshold` (fracción del ancho) o se
// va (`away`, y avisa `swiped`) si llegó. `progress` (0..1) sirve para
// apagarlo de a poco.
//
//     Deslizar { anchors.fill: parent; onSwiped: Notifs.dismiss(key) }
//     Item { x: swipe.offset; opacity: 1 - swipe.progress }
Item {
    id: root

    // false = no se puede deslizar (saliendo, respondiendo, placa de atrás).
    property bool active: true
    property real threshold: 0.35
    property bool away: false
    // Para probar sin mouse (`ipc call notifs deslizarPrueba px`): fija el
    // corrimiento; -1 = el real.
    property real preview: -1
    readonly property real offset: preview >= 0 ? preview : drag.active ? Math.max(0, drag.translation.x) : back.value
    readonly property real progress: Math.max(0, Math.min(1, offset / Math.max(1, width * 0.8)))
    readonly property bool dragging: drag.active

    signal swiped()

    // Vuelve a su lugar sin animar (una fila que se oculta y reaparece).
    function reset() {
        away = false;
        back.jump(0);
    }

    z: 10

    Spring {
        id: back

        token: Motion.smooth
        to: root.away ? root.width * 1.1 : 0
    }

    DragHandler {
        id: drag

        enabled: root.active
        target: null
        yAxis.enabled: false
        xAxis.minimum: 0
        property real last: 0
        onTranslationChanged: last = Math.max(0, translation.x)
        onActiveChanged: {
            if (active)
                return;
            back.jump(last);
            if (last > root.width * root.threshold) {
                root.away = true;
                root.swiped();
            }
        }
    }
}
