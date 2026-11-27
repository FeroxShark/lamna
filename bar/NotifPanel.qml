pragma ComponentBehavior: Bound

import QtQuick
import qs.i18n
import qs.motion
import qs.theme
import qs.ui
import qs.notifs

// Notifications panel (Ferox's request 2026-10-07): a popup born from the pill
// bell (click) that hangs below it, with the same mechanics as the calendar
// and the output picker (the three do not coexist).
//
// Shows the unread ones (NotifEntry, newest on top): app, relative time,
// title, body, action buttons, a cross to dismiss each and "Clear all". In the
// header, the history button (the circular arrow with the clock) switches to
// showing the whole history, read ones included, and another click goes back;
// next to it, do not disturb. The change is a transition: the extra ones
// leave, the missing ones enter in place and the rest move, all with `smooth`,
// and the panel height follows by spring. Opening the panel marks nothing as
// read.
//
// Those of the same app are grouped in a stack (not critical ones): the newest
// in front, with the "+N" chip next to the app name, and the others peek
// behind as plates. A click on the stack unfolds it (`expanded`) and
// "Collapse" closes it again; all with springs (see NotifEntry). Stacks are
// built from what is shown (unread or history).
//
// Dismissing in "unread" leaves it read (and closes it); in the history,
// removes it. "Clear all" (unread) dismisses the unread ones, which stay in
// the history (Ferox 2026-10-09: it must not empty it); the history is emptied
// only with "Clear history", in its view and with confirmation.
//
// Closes with Esc, click outside, another click on the bell, `notifs panel` or
// when opening the launcher, power menu, calendar or picker. Moving the mouse
// away does not close it. The state lives in Notifs (panelOpen, panelScreen):
// the pill of that monitor opens it.
//
//     NotifPanel { origin: bell; open: Notifs.panelOpen && here }
Popup {
    id: root

    objectName: "notifs.panel"
    edge: Qt.BottomEdge
    material: Theme.material.thick
    radius: Theme.radius.lg
    padding: Theme.space.sm

    // The whole history (true) or only the unread ones.
    property bool showAll: false

    readonly property int panelW: Theme.space.xxl * 13
    readonly property int headerH: Theme.hitTarget
    readonly property int headerGap: Theme.space.xs
    readonly property int rowGap: Theme.space.xs
    readonly property int maxListH: Theme.space.xxl * 14
    readonly property int emptyH: Theme.space.xxl * 2
    // The tallest it can be (the window allows for it from startup).
    readonly property real maxHeight: padding * 2 + headerH + headerGap + maxListH
    readonly property bool busy: animating || listH.running

    // Reference time for the ages: refreshed while open.
    property real now: Date.now()

    // key → its place in the list: { y, rank, count, stacked, first, frontH
    // } (like NotifsWindow.slots), the height of what is visible and how
    // many.
    property var slots: ({})
    readonly property var noSlot: ({ y: 0, rank: 0, count: 1, stacked: false, first: false, frontH: 0 })
    // How much each entry behind peeks below the front one.
    readonly property int peek: Theme.space.sm
    // Unfolded stacks (Notifs.panelStacks): app → true.
    readonly property var expanded: Notifs.panelStacks
    property real listTarget: 0
    property int inViewCount: 0

    function inViewFor(read: bool, gone: bool): bool {
        return !gone && (showAll || !read);
    }

    function relayout() {
        // The stacks, in the order of their newest entry (the list goes
        // from newest to oldest).
        const groups = [];
        const byGroup = {};
        for (let i = 0; i < entries.count; i++) {
            const e = entries.itemAt(i);
            if (!e || !e.inView)
                continue;
            const g = Notifs.groupKey(e.appName, e.urgency, e.key);
            if (!byGroup[g]) {
                byGroup[g] = { name: g, members: [] };
                groups.push(byGroup[g]);
            }
            byGroup[g].members.push(e);
        }
        const next = {};
        let y = 0;
        let n = 0;
        for (const g of groups) {
            const count = g.members.length;
            const stacked = count > 1 && !expanded[g.name];
            const frontH = g.members[0].implicitHeight;
            for (let r = 0; r < count; r++) {
                const e = g.members[r];
                if (stacked) {
                    next[e.key] = { y: y + Math.min(r, Motion.stackPeek) * peek, rank: r, count: count, stacked: true, first: r === 0, frontH: frontH };
                } else {
                    next[e.key] = { y: y, rank: 0, count: count, stacked: false, first: count > 1 && r === 0, frontH: e.implicitHeight };
                    y += e.implicitHeight + rowGap;
                }
                n += 1;
            }
            if (stacked)
                y += frontH + Math.min(count - 1, Motion.stackPeek) * peek + rowGap;
        }
        // What leaves stays where it is; what is not visible, at the end
        // of the list (if it enters, it enters there and settles).
        for (let i = 0; i < entries.count; i++) {
            const e = entries.itemAt(i);
            if (!e || e.inView)
                continue;
            next[e.key] = slots[e.key] !== undefined && e.showing ? slots[e.key] : Object.assign({}, noSlot, { y: y });
        }
        slots = next;
        listTarget = Math.max(0, y - rowGap);
        inViewCount = n;
    }
    onShowAllChanged: {
        confirmingClear = false;
        Notifs.panelStacks = ({});
        Qt.callLater(root.relayout);
    }

    function discard(key: int) {
        if (showAll)
            Notifs.remove(key);
        else
            Notifs.dismiss(key);
    }
    // "Clear history" asks for confirmation (like "Clear all" of
    // the clipboard); switching view, Esc or closing release it.
    property bool confirmingClear: false

    onOpenChanged: {
        if (open) {
            resetSoon.stop();
            forceActiveFocus();
        } else {
            confirmingClear = false;
            resetSoon.restart();
        }
    }
    // When closed, already invisible, it goes back to the unread ones.
    Timer {
        id: resetSoon
        interval: Motion.lingerMs
        onTriggered: {
            if (!root.open) {
                root.showAll = false;
                Notifs.panelStacks = ({});
            }
        }
    }
    Timer {
        interval: Motion.notifAgeMs
        running: root.open
        repeat: true
        triggeredOnStart: true
        onTriggered: root.now = Date.now()
    }

    Keys.onPressed: event => {
        if (event.key !== Qt.Key_Escape)
            return;
        if (confirmingClear)
            confirmingClear = false;
        else
            Notifs.hidePanel();
        event.accepted = true;
    }

    Component.onCompleted: Notifs.views += 1
    Component.onDestruction: Notifs.views -= 1

    Connections {
        target: Notifs

        function onPanelStacksChanged() { Qt.callLater(root.relayout); }
    }
    Connections {
        target: Notifs.history

        function onRowsInserted() { Qt.callLater(root.relayout); }
        function onRowsRemoved() { Qt.callLater(root.relayout); }
        function onRowsMoved() { Qt.callLater(root.relayout); }
        function onDataChanged() { Qt.callLater(root.relayout); }
    }

    Spring {
        id: listH
        objectName: "notifs.panel.height"
        token: Motion.smooth
        to: Math.min(root.maxListH, Math.max(root.emptyH, root.listTarget))
    }

    function describe(): string {
        return `panel=${open ? "on" : "off"} view=${showAll ? "history" : "unread"} entries=${inViewCount} height=${listH.value.toFixed(1)}/${listTarget.toFixed(1)} animating=${busy}`;
    }

    // --- Content
    // -----------------------------------------------------------------

    Item {
        id: content

        width: root.panelW - root.padding * 2
        height: root.headerH + root.headerGap + listH.value

        // Header: the title, and on the right clear all (or clear the
        // history), history and do not disturb.
        SwapText {
            x: Theme.space.sm
            y: Math.round((root.headerH - height) / 2)
            width: implicitWidth
            height: implicitHeight
            text: root.showAll ? I18n.tr("History") : I18n.tr("Unread")
            font: Theme.type.label
        }
        // The buttons and the "Clear history" question take the same
        // place, crossfading.
        Row {
            x: content.width - width
            height: root.headerH
            spacing: Theme.space.xs
            opacity: 1 - confirmFade.value
            visible: opacity > 0
            enabled: !root.confirmingClear

            // "Clear all" (unread) and "Clear history" (history), in the
            // same place: the width is that of the longest.
            Item {
                width: Math.max(clear.width, wipe.width)
                height: Theme.hitTarget

                TextChip {
                    id: clear

                    objectName: "notifs.panel.clearAll"
                    anchors.right: parent.right
                    label: I18n.trc("notifications", "Clear all")
                    shown: 1 - viewFade.value
                    enabled: !root.showAll && Notifs.unread > 0
                    onClicked: Notifs.dismissUnread()
                }
                TextChip {
                    id: wipe

                    objectName: "notifs.panel.empty"
                    anchors.right: parent.right
                    label: I18n.tr("Clear history")
                    shown: viewFade.value
                    enabled: root.showAll && Notifs.kept > 0
                    onClicked: root.confirmingClear = true
                }
            }
            IconButton {
                objectName: "notifs.panel.history"
                icon: "history"
                checked: root.showAll
                onClicked: root.showAll = !root.showAll
            }
            IconButton {
                objectName: "notifs.panel.dnd"
                icon: "bellOff"
                checked: Notifs.dnd
                onClicked: Notifs.setDnd(!Notifs.dnd)
            }
        }
        Row {
            x: content.width - width
            height: root.headerH
            spacing: Theme.space.xs
            opacity: confirmFade.value
            visible: opacity > 0
            enabled: root.confirmingClear

            Text {
                anchors.verticalCenter: parent.verticalCenter
                rightPadding: Theme.space.xs
                text: I18n.tr("Clear history?")
                font: Theme.type.label
                color: Theme.text
                renderType: Theme.textRenderType
            }
            TextChip {
                objectName: "notifs.panel.confirm"
                label: I18n.trc("notifications", "Clear")
                tone: Theme.critical
                onClicked: {
                    root.confirmingClear = false;
                    Notifs.clearHistory();
                }
            }
            TextChip {
                objectName: "notifs.panel.cancel"
                label: I18n.tr("Cancel")
                tone: Theme.textMuted
                onClicked: root.confirmingClear = false
            }
        }
        Spring {
            id: viewFade
            token: Motion.snappy
            to: root.showAll ? 1 : 0
            fade: true
        }
        Spring {
            id: confirmFade
            token: root.confirmingClear ? Motion.snappy : Motion.snappyExit
            to: root.confirmingClear ? 1 : 0
            fade: true
        }

        Item {
            id: listBox

            y: root.headerH + root.headerGap
            width: content.width
            height: listH.value
            clip: true

            // The wheel does not reach the pill volume even if the list has
            // nowhere to go.
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.NoButton
                onWheel: wheel => wheel.accepted = true
            }

            // Empty state: the bell and what is missing. With nothing in the
            // history (the bell opens it anyway when revealed), "No
            // notifications".
            Column {
                anchors.centerIn: parent
                spacing: Theme.space.xs
                opacity: emptyOn.value
                visible: opacity > 0

                Icon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    name: "bell"
                    color: Theme.textMuted
                }
                SwapText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: implicitWidth
                    height: implicitHeight
                    text: Notifs.kept === 0 ? I18n.tr("No notifications") : root.showAll ? I18n.tr("History is empty") : I18n.tr("Nothing unread")
                    font: Theme.type.body
                    color: Theme.textMuted
                }
            }
            Spring {
                id: emptyOn
                token: root.inViewCount === 0 ? Motion.smooth : Motion.smoothExit
                to: root.inViewCount === 0 ? 1 : 0
                fade: true
            }

            Flickable {
                id: listFlick

                anchors.fill: parent
                contentWidth: width
                contentHeight: root.listTarget
                interactive: contentHeight > height
                boundsBehavior: Flickable.DragOverBounds

                // The raw wheel, one notch = about three rows.
                WheelScroll {
                    flickable: listFlick
                }

                Repeater {
                    id: entries

                    model: Notifs.history
                    onItemAdded: Qt.callLater(root.relayout)
                    onItemRemoved: Qt.callLater(root.relayout)

                    NotifEntry {
                        width: listBox.width
                        inView: root.inViewFor(read, gone)
                        slot: root.slots[key] ?? root.noSlot
                        peek: root.peek
                        onToggleStack: group => Notifs.togglePanelStack(group)
                        now: root.now
                        onDiscard: root.discard(key)
                        onImplicitHeightChanged: Qt.callLater(root.relayout)
                        onInViewChanged: Qt.callLater(root.relayout)
                        onShowingChanged: Qt.callLater(root.relayout)
                    }
                }
            }
        }
    }

    // A text button: Pressable's hover pill with the label. `shown` crosses
    // it with another in the same place.
    component TextChip: Pressable {
        id: chip

        property string label
        property color tone: Theme.text
        property real shown: 1

        width: chipText.implicitWidth + Theme.space.md * 2
        height: Theme.hitTarget
        radius: height / 2
        padding: 0
        opacity: shown * (chipOn.value * (1 - Theme.mutedOpacity) + Theme.mutedOpacity)
        visible: opacity > 0

        Spring {
            id: chipOn
            token: Motion.snappy
            to: chip.enabled ? 1 : 0
            fade: true
        }
        Text {
            id: chipText

            anchors.centerIn: parent
            text: chip.label
            font: Theme.type.label
            color: chip.tone
            renderType: Theme.textRenderType
        }
    }
}
