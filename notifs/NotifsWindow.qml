pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.motion
import qs.theme
import qs.services as Services

// Las notificaciones a la vista: una capa arriba a la derecha del monitor
// principal (namespace shell-notifs, con el vidrio de ^shell-.*$), mapeada
// desde el arranque. Sin tarjetas es transparente y sin input; con tarjetas,
// la máscara es la pila y nada más.
//
// La más nueva arriba. Las tarjetas (NotifCard) se apilan con Theme.space.sm
// entre ellas, a gaps_out del borde de arriba y del derecho, como las
// ventanas. La y de cada una la decide `relayout()` (la suma de los altos de
// las de arriba que no están saliendo); la que sale se queda donde está
// mientras se va y las demás ocupan su lugar con `smooth`.
//
// En modo gamer (Services.Gamer) las tarjetas van con el sólido de la
// pastilla en vez del vidrio: sin blur no se leen.
PanelWindow {
    id: win

    readonly property int cardW: Theme.space.xxl * 11
    readonly property int gap: Theme.space.sm
    // gaps_out de Hyprland (los pasa shell.qml desde HyprlandGaps).
    property int topGap: Theme.space.sm
    property int rightGap: Theme.space.sm

    // key → y en la pila.
    property var offsets: ({})
    // Hasta dónde llega la pila (para la máscara).
    property real stackBottom: 0

    // 0 = el vidrio de siempre, 1 = el sólido del modo gamer.
    Spring {
        id: gamerFade
        objectName: "notifs.gamer"
        token: Services.Gamer.active ? Motion.smooth : Motion.smoothExit
        to: Services.Gamer.active ? 1 : 0
        fade: true
    }

    function relayout() {
        const next = {};
        let y = 0;
        let bottom = 0;
        for (let i = 0; i < cards.count; i++) {
            const c = cards.itemAt(i);
            if (!c)
                continue;
            if (c.leaving) {
                next[c.key] = offsets[c.key] ?? c.targetY;
            } else {
                next[c.key] = y;
                y += c.implicitHeight + gap;
            }
            bottom = Math.max(bottom, next[c.key] + c.implicitHeight);
        }
        offsets = next;
        stackBottom = bottom;
    }

    color: "transparent"
    mask: Region {
        item: Notifs.popups.count > 0 ? stackBox : null
    }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "shell-notifs"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors.top: true
    anchors.right: true
    implicitWidth: Theme.shadowMargin + cardW + rightGap
    implicitHeight: Math.round(screen.height * 2 / 3)

    // Lo que recibe input: la pila entera.
    Item {
        id: stackBox

        x: Theme.shadowMargin
        y: win.topGap
        width: win.cardW
        height: Math.min(win.stackBottom, win.height - y)
    }

    Item {
        x: Theme.shadowMargin
        y: win.topGap
        width: win.cardW
        height: win.height - y

        Repeater {
            id: cards

            model: Notifs.popups
            onItemAdded: Qt.callLater(win.relayout)
            onItemRemoved: Qt.callLater(win.relayout)

            NotifCard {
                width: win.cardW
                targetY: win.offsets[key] ?? 0
                solid: gamerFade.value
                onImplicitHeightChanged: Qt.callLater(win.relayout)
                onLeavingChanged: Qt.callLater(win.relayout)
            }
        }
    }
}
