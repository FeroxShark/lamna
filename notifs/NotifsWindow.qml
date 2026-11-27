pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.motion
import qs.theme
import qs.services as Services

// The notifications on screen: a layer at the top of the main monitor
// (namespace shell-notifs, with the glass of ^shell-.*$), mapped from startup.
// Without cards it is transparent and takes no input; with cards, the mask is
// the stack and nothing else.
//
// Newest on top. The cards (NotifCard) stack with Theme.space.sm between them,
// at gaps_out from the edges, like windows. `relayout()` decides the place of
// each one (`slots`: the sum of the heights of the ones above that are not
// leaving); the leaving one stays where it is while it goes and the others
// take its place with `smooth`.
//
// Cards of the same app form a stack (Notifs.groupKey; critical ones never
// stack): the newest in front and behind it up to Motion.stackPeek peek out,
// shifted Theme.space.sm down, smaller and fainter, like playing cards. The
// rest hide behind the second one. A click on the stack expands it
// (`Notifs.toggleStack`) and the cards open one below the other, with a spring;
// the "+N" on the front one turns into "Collapse". A stack takes the height of
// the front card plus what the back ones peek out.
//
// Keyboard: only while a reply is being typed (Notifs.replyKey): the layer
// asks for focus on demand (OnDemand, never Exclusive: an exclusive layer
// breaks clicking outside) plus a HyprlandFocusGrab; a click outside cancels
// the reply. Otherwise the keyboard stays on None and the layer steals nothing.
//
// In gamer mode (Services.Gamer) the cards use the pill's solid instead of the
// glass: without blur they are unreadable.
PanelWindow {
    id: win

    // Compact (Ferox 2026-11-19: they covered things).
    readonly property int cardW: Theme.space.xxl * 10
    readonly property int gap: Theme.space.sm
    // Room on each side so the card can swipe right without the window
    // cutting it off (the window stays centered, and so does the stack).
    readonly property int slideRoom: Math.round(cardW * 0.45)
    // Where the resting pill ends (from the monitor's top edge), or -1 if
    // there is none (shell.qml passes it; Bar.restBottomOf), and Hyprland's
    // top gaps_out in case there is no pill.
    property real pillBottom: -1
    property int topGap: Theme.space.sm
    // Where the stack starts: the droplet detaches from the pill and falls
    // `drop` down to there (NotifCard.dropGap).
    readonly property int drop: Theme.space.md
    readonly property real stackTop: (pillBottom >= 0 ? pillBottom : topGap) + drop

    // key → its place in the stack: { y, rank (0 = front or alone), count
    // (size of its stack), stacked (closed stack), first (is the front one of
    // a stack of two or more), frontH (height of the front one) }.
    property var slots: ({})
    readonly property var noSlot: ({ y: 0, rank: 0, count: 1, stacked: false, first: false, frontH: 0 })
    // How much each back card peeks out below the front one.
    readonly property int peek: Theme.space.sm
    // The stack under the mouse: none of its cards expire.
    property string hoverGroup: ""
    // How far down the stack reaches (for the mask).
    property real stackBottom: 0

    // 0 = the usual glass, 1 = the gamer mode solid.
    Spring {
        id: gamerFade
        objectName: "notifs.gamer"
        token: Services.Gamer.active ? Motion.smooth : Motion.smoothExit
        to: Services.Gamer.active ? 1 : 0
        fade: true
    }

    function relayout() {
        // The stacks, in the order of their newest card (the model goes from
        // newest to oldest). Whatever is leaving stays where it is.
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

    // Top center, below the pill: with no side anchors the compositor
    // centers it.
    anchors.top: true
    implicitWidth: (Theme.shadowMargin + slideRoom) * 2 + cardW
    implicitHeight: Math.round(screen.height / 2)

    // For the documentation screenshots (`ipc call notifswindow capture
    // PATH`): what the window draws, on a transparent background.
    IpcHandler {
        id: windowIpc

        target: "notifswindow"

        function capture(path: string): string {
            stackGrab.grabToImage(r => r.saveToFile(path));
            // Where it ends up on the monitor (the window is top-centered).
            return `${Math.round((win.screen.width - win.width) / 2 + stackGrab.x)},${Math.round(stackGrab.y)}`;
        }
    }

    // lang-check: legacy-start
    IpcHandler {
        target: "notifsventana"

        function capturar(path: string): string { return windowIpc.capture(path); }
    }
    // lang-check: legacy-end

    // What takes input: the whole stack.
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
