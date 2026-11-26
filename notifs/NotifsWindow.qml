pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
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
// ventanas. El lugar de cada una (`slots`) lo decide `relayout()` (la suma de
// los altos de las de arriba que no están saliendo); la que sale se queda
// donde está mientras se va y las demás ocupan su lugar con `smooth`.
//
// Las de una misma app forman una pila (Notifs.groupKey; las críticas no se
// apilan): la más nueva adelante y detrás hasta Motion.stackPeek asoman
// corridas Theme.space.sm hacia abajo, más chicas y más tenues, como cartas.
// El resto queda escondido detrás de la segunda. Un click en la pila la
// despliega (`Notifs.toggleStack`) y las tarjetas se abren una debajo de la
// otra, con resorte; el "+N" del frente pasa a "Contraer". Una pila ocupa
// el alto de la tarjeta de adelante más lo que asoman las de atrás.
//
// Teclado: solo mientras se escribe una respuesta (Notifs.replyKey): la
// capa pide el foco a demanda (OnDemand, nunca Exclusive: una capa exclusiva
// rompe el click afuera) y un HyprlandFocusGrab; un click afuera cancela la
// respuesta. Fuera de eso, el teclado queda en None y la capa no roba nada.
//
// En modo gamer (Services.Gamer) las tarjetas van con el sólido de la
// pastilla en vez del vidrio: sin blur no se leen.
PanelWindow {
    id: win

    // Compacta (Ferox 2026-11-19: tapaban cosas).
    readonly property int cardW: Theme.space.xxl * 10
    readonly property int gap: Theme.space.sm
    // Lugar a cada lado para que la tarjeta deslice hacia la derecha sin que
    // la ventana la corte (la ventana queda centrada, la pila también).
    readonly property int slideRoom: Math.round(cardW * 0.45)
    // Dónde termina la pastilla en reposo (desde el borde de arriba del
    // monitor), o -1 si no hay (la pasa shell.qml; Barra.restBottomOf), y el
    // gaps_out de Hyprland de arriba por si no hay pastilla.
    property real pillBottom: -1
    property int topGap: Theme.space.sm
    // Donde empieza la pila: la gotita se despega de la pastilla y cae
    // `drop` hasta ahí (NotifCard.dropGap).
    readonly property int drop: Theme.space.md
    readonly property real stackTop: (pillBottom >= 0 ? pillBottom : topGap) + drop

    // key → su lugar en la pila: { y, rank (0 = adelante o suelta), count
    // (tamaño de su pila), stacked (pila cerrada), first (es la de adelante
    // de una pila de dos o más), frontH (alto de la de adelante) }.
    property var slots: ({})
    readonly property var noSlot: ({ y: 0, rank: 0, count: 1, stacked: false, first: false, frontH: 0 })
    // Lo que asoma cada tarjeta de atrás por debajo de la de adelante.
    readonly property int peek: Theme.space.sm
    // La pila que tiene el mouse encima: no expira ninguna de sus tarjetas.
    property string hoverGroup: ""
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
        // Las pilas, en el orden de su tarjeta más nueva (el modelo va de la
        // más nueva a la más vieja). Lo que se está yendo queda donde está.
        const groups = [];
        const byGroup = {};
        for (let i = 0; i < cards.count; i++) {
            const c = cards.itemAt(i);
            if (!c || c.leaving)
                continue;
            const g = Notifs.groupKey(c.appName, c.urgency, c.key);
            if (!byGroup[g]) {
                byGroup[g] = { name: g, members: [] };
                groups.push(byGroup[g]);
            }
            byGroup[g].members.push(c);
        }
        const next = {};
        let y = 0;
        let bottom = 0;
        for (const g of groups) {
            const n = g.members.length;
            const stacked = n > 1 && !Notifs.isExpanded(g.name);
            const frontH = g.members[0].implicitHeight;
            for (let r = 0; r < n; r++) {
                const c = g.members[r];
                if (stacked) {
                    const shown = Math.min(r, Motion.stackPeek);
                    next[c.key] = { y: y + shown * peek, rank: r, count: n, stacked: true, first: r === 0, frontH: frontH };
                    bottom = Math.max(bottom, y + shown * peek + frontH);
                } else {
                    next[c.key] = { y: y, rank: 0, count: n, stacked: false, first: n > 1 && r === 0, frontH: c.implicitHeight };
                    bottom = Math.max(bottom, y + c.implicitHeight);
                    y += c.implicitHeight + gap;
                }
            }
            if (stacked)
                y += frontH + Math.min(n - 1, Motion.stackPeek) * peek + gap;
        }
        for (let i = 0; i < cards.count; i++) {
            const c = cards.itemAt(i);
            if (!c || !c.leaving)
                continue;
            next[c.key] = slots[c.key] ?? Object.assign({}, noSlot, { y: c.targetY });
            bottom = Math.max(bottom, next[c.key].y + c.height);
        }
        slots = next;
        stackBottom = bottom;
    }

    Connections {
        target: Notifs

        function onExpandedAppsChanged() {
            Qt.callLater(win.relayout);
        }
    }

    color: "transparent"
    mask: Region {
        item: Notifs.popups.count > 0 ? stackBox : null
    }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "shell-notifs"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: Notifs.replyKey !== 0 ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    HyprlandFocusGrab {
        windows: [win]
        active: Notifs.replyKey !== 0
        onCleared: Notifs.stopReply()
    }

    // Arriba y al centro, bajo la pastilla: sin anclas a los lados el
    // compositor la centra.
    anchors.top: true
    implicitWidth: (Theme.shadowMargin + slideRoom) * 2 + cardW
    implicitHeight: Math.round(screen.height / 2)

    // Para las capturas de la documentación (`ipc call notifswindow capture
    // PATH`): lo que dibuja la ventana, con fondo transparente.
    IpcHandler {
        id: windowIpc

        target: "notifswindow"

        function capture(path: string): string {
            stackGrab.grabToImage(r => r.saveToFile(path));
            // Dónde queda en el monitor (la ventana va centrada arriba).
            return `${Math.round((win.screen.width - win.width) / 2 + stackGrab.x)},${Math.round(stackGrab.y)}`;
        }
    }

    // lang-check: legacy-start
    IpcHandler {
        target: "notifsventana"

        function capturar(path: string): string { return windowIpc.capture(path); }
    }
    // lang-check: legacy-end

    // Lo que recibe input: la pila entera.
    Item {
        id: stackBox

        x: Theme.shadowMargin + win.slideRoom
        y: win.stackTop
        width: win.cardW
        height: Math.min(win.stackBottom, win.height - y)
    }

    Item {
        id: stackGrab

        x: Theme.shadowMargin + win.slideRoom
        y: win.stackTop
        width: win.cardW
        height: win.height - y

        Repeater {
            id: cards

            model: Notifs.popups
            onItemAdded: Qt.callLater(win.relayout)
            onItemRemoved: Qt.callLater(win.relayout)

            NotifCard {
                width: win.cardW
                slot: win.slots[key] ?? win.noSlot
                peek: win.peek
                groupHeld: win.hoverGroup === group
                onHoverMove: (group, on) => {
                    if (on)
                        win.hoverGroup = group;
                    else if (win.hoverGroup === group)
                        win.hoverGroup = "";
                }
                solid: gamerFade.value
                onImplicitHeightChanged: Qt.callLater(win.relayout)
                onLeavingChanged: Qt.callLater(win.relayout)
            }
        }
    }
}
