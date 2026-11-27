import QtQuick
import Quickshell.Widgets
import qs.motion
import qs.theme
import qs.ui
import qs.services as Services

// The workspaces of a monitor, in a row. Each is a click slot: empty, a dot;
// with windows, the icons of its apps (up to `maxIcons`, then a "+N" with the
// rest) and the slot widens as needed. The active one has an accent fill
// behind (a small pill if empty, the whole background if it has windows) that
// travels from one to another and changes shape with springs. When a
// workspace appears or disappears, the slot fades in or out and the neighbors
// move; a window entering or leaving changes the width of its slot at the
// same pace. Everything is springs changing target: a quick switch
// (Super+wheel) redirects, never queues.
//
// On the active one each icon is its own button (request 2026-10-07): click
// focuses that window, and the focused one has a circle of the same fill on
// top of the active one's, concentric with it, travelling from icon to icon
// like the fill from workspace to workspace. If the focused one is among
// those summed up by "+N", the circle goes behind the "+N", and clicking
// there cycles through the hidden ones. On the other workspaces the whole
// slot is still a single button that goes to that workspace. The geometry is
// the same in both cases: nothing moves under the mouse when revealing or
// switching workspace.
//
// Right click on an icon (on any workspace, not only the active one) asks for
// that window's menu, `windowMenuRequested(zone)`; on the "+N", that of the
// ones it sums up (request 2026-10-11, "End task"; the menu is WindowMenu and
// whoever uses this provides it). The right click zones are separate from the
// buttons and only take that button: left and hover stay the same.
//
//     Workspaces {
//         items: ws.shown; current: ws.active; focused: Workspaces.focused
//         onPicked: id => Workspaces.goTo(id)
//         onWindowPicked: address => Workspaces.focusWindow(address)
//         onWindowMenuRequested: zone => menu.toggle(zone, ...zone.addresses)
//     }
Item {
    id: root

    // [{ id, windows: [{ class, address }] }], sorted by id.
    property var items: []
    // Id of the active one.
    property int current: -1
    // Address of the focused window ("" none): if it belongs to the
    // active one, its icon gets the circle.
    property string focused: ""

    signal picked(int id)
    signal windowPicked(string address)
    // Right click on an icon or on the "+N". `zone` is where the menu is
    // born from: it has `addresses` (the windows it represents) and `key`
    // (the same in a string: if it changes, the menu no longer belongs to
    // that icon).
    signal windowMenuRequested(Item zone)

    // The right click zone that currently shows window `address` (null if
    // not there), to open its menu without a mouse (IPC).
    function menuZone(address: string): Item {
        for (let i = 0; i < cells.count; i++) {
            const cell = cells.itemAt(i);
            const zone = cell && cell.alive ? cell.zoneOf(address) : null;
            if (zone)
                return zone;
        }
        return null;
    }
    // The first zone with a window, or null (the menu spam test).
    function firstMenuZone(): Item {
        for (let i = 0; i < cells.count; i++) {
            const cell = cells.itemAt(i);
            if (cell && cell.alive && cell.addressList.length > 0)
                return cell.zoneOf(cell.addressList[0]);
        }
        return null;
    }

    // Each workspace takes at least a whole click zone.
    readonly property int slot: Theme.hitTarget
    readonly property int iconSize: Theme.space.lg
    readonly property int iconGap: Theme.space.xs
    readonly property int padX: Theme.space.sm
    // Step between icons: what the click zone of each measures.
    readonly property int pitch: iconSize + iconGap
    // Icons per workspace before summing up with "+N".
    readonly property int maxIcons: 4
    // Height of the active fill with windows: the icons with their air.
    readonly property int fillH: slot - Theme.space.xs * 2
    // Extra air between slots: the balance of BarA, so that the workspaces
    // side measures exactly what the other does.
    property real between: 0
    onBetweenChanged: layout()
    // Visible slots (the leaving ones do not count).
    property int alive: 0
    // The active one is among the slots.
    property bool hasCurrent: false
    // Active fill: target.
    property real activeX: 0
    property real activeW: Theme.space.lg
    property real activeH: Theme.space.sm
    property real activeFill: 0
    // Focused circle: target center (x) and whether it is visible.
    property real focusX: 0
    property bool focusOn: false
    // Focused circle: concentric with the active fill.
    readonly property int focusSize: iconSize + iconGap

    implicitWidth: widthSpring.value
    implicitHeight: slot

    // The width goes through a spring, so the pill holding this settles
    // at the pace of the slots.
    Spring {
        id: widthSpring
        objectName: "workspaces.width"
        token: Motion.snappy
        to: root.totalW
    }
    property real totalW: 0

    // The "+N" is measured once per length (tabular digits): the layout
    // needs it before the text exists.
    TextMetrics {
        id: plus1
        font: Theme.type.caption
        text: "+9"
    }
    TextMetrics {
        id: plus2
        font: Theme.type.caption
        text: "+99"
    }
    function plusWidth(extra: int): real {
        return extra <= 0 ? 0 : Math.ceil(extra < 10 ? plus1.advanceWidth : plus2.advanceWidth);
    }
    // Width of a slot with `n` windows.
    function slotWidth(n: int): real {
        if (n <= 0)
            return slot;
        const k = Math.min(n, maxIcons);
        const extra = n - k;
        return Math.max(slot, padX * 2 + k * iconSize + (k - 1) * iconGap + (extra > 0 ? iconGap + plusWidth(extra) : 0));
    }

    // One row per slot, sorted by id. A gone workspace stays with alive =
    // false until its fade ends; if it comes back earlier, it revives in
    // place.
    ListModel {
        id: rows
    }

    onItemsChanged: sync()
    onCurrentChanged: layout()
    onFocusedChanged: layout()
    Component.onCompleted: sync()

    function sync() {
        const want = items;
        let i = 0;
        // Where the next live slot goes: a new one is born there, not at
        // 0 (otherwise it slides in from the tip).
        let x = 0;
        let last = -1;
        for (let k = 0; k < want.length; k++) {
            const it = want[k];
            const id = it.id;
            // A repeated id (a half updated read by whoever builds
            // `items`) would make a second row of the same workspace,
            // which on dying keeps the active fill.
            if (id === last)
                continue;
            last = id;
            const n = it.windows.length;
            // A string, not an array: ListModel turns arrays into
            // nested models and the slot could not read them.
            const classes = it.windows.slice(0, maxIcons).map(w => w.class).join("\n");
            // All of them, also those of the "+N": clicking there cycles the
            // hidden ones.
            const addresses = it.windows.map(w => w.address).join("\n");
            while (i < rows.count && rows.get(i).wsId < id) {
                rows.setProperty(i, "alive", false);
                i++;
            }
            if (i < rows.count && rows.get(i).wsId === id) {
                rows.setProperty(i, "alive", true);
                rows.setProperty(i, "count", n);
                rows.setProperty(i, "classes", classes);
                rows.setProperty(i, "addresses", addresses);
            } else {
                rows.insert(i, { wsId: id, targetX: x, targetW: slotWidth(n), alive: true, count: n, classes: classes, addresses: addresses });
            }
            x += slotWidth(n);
            i++;
        }
        for (; i < rows.count; i++)
            rows.setProperty(i, "alive", false);
        layout();
    }

    function layout() {
        let live = 0;
        for (let i = 0; i < rows.count; i++) {
            if (rows.get(i).alive)
                live += 1;
        }
        let x = 0;
        let n = 0;
        let found = false;
        let foundAlive = false;
        let focusAt = -1;
        for (let i = 0; i < rows.count; i++) {
            const row = rows.get(i);
            const w = slotWidth(row.count);
            rows.setProperty(i, "targetX", x);
            rows.setProperty(i, "targetW", w);
            // The one that counts is the live one: one leaving with the
            // same id does not take the fill from it.
            if (row.wsId === current && !foundAlive) {
                found = true;
                foundAlive = row.alive;
                if (row.count > 0) {
                    const k = focused === "" ? -1 : row.addresses.split("\n").indexOf(focused);
                    if (k >= 0) {
                        const shown = Math.min(row.count, maxIcons);
                        focusAt = x + padX + (k < maxIcons ? k * pitch + iconSize / 2 : shown * pitch + plusWidth(row.count - shown) / 2);
                    }
                    activeX = x;
                    activeW = w;
                    activeH = fillH;
                    activeFill = 1;
                } else {
                    activeX = x + (slot - Theme.space.lg) / 2;
                    activeW = Theme.space.lg;
                    activeH = Theme.space.sm;
                    activeFill = 0;
                }
            }
            if (row.alive) {
                x += w;
                n += 1;
                if (n < live)
                    x += between;
            }
        }
        alive = n;
        totalW = x;
        hasCurrent = found;
        // If the focused one does not belong to the active one, the circle
        // turns off where it was.
        focusOn = focusAt >= 0;
        if (focusOn)
            focusX = focusAt;
    }

    // The fade out finished: the row really goes away.
    function drop(id: int) {
        for (let i = 0; i < rows.count; i++) {
            if (rows.get(i).wsId === id && !rows.get(i).alive) {
                rows.remove(i);
                return;
            }
        }
    }

    // The active one: a small pill on an empty workspace, the whole
    // background on one with windows. It goes below the icons.
    Spring {
        id: ax
        objectName: "workspaces.active"
        token: Motion.snappy
        to: root.activeX
    }
    Spring {
        id: aw
        token: Motion.snappy
        to: root.activeW
    }
    Spring {
        id: ah
        token: Motion.snappy
        to: root.activeH
    }
    Spring {
        id: afill
        token: Motion.snappy
        to: root.activeFill
        fade: true
    }
    Rectangle {
        readonly property bool moving: ax.running || aw.running || ah.running

        x: moving ? ax.value : Math.round(ax.value)
        y: moving ? (root.slot - height) / 2 : Math.round((root.slot - height) / 2)
        width: moving ? aw.value : Math.round(aw.value)
        height: moving ? ah.value : Math.round(ah.value)
        radius: height / 2
        color: root._mix(Theme.accent, Theme.activeFill, afill.value)
        visible: root.hasCurrent
    }

    // The focused one: the same fill again, as a circle behind its icon.
    Spring {
        id: fx
        objectName: "workspaces.focus"
        token: Motion.snappy
        to: root.focusX
    }
    Spring {
        id: focusFade
        token: root.focusOn ? Motion.snappy : Motion.snappyExit
        to: root.focusOn ? 1 : 0
        fade: true
    }
    Rectangle {
        x: fx.running ? fx.value - width / 2 : Math.round(fx.value - width / 2)
        y: Math.round((root.slot - height) / 2)
        width: root.focusSize
        height: width
        radius: width / 2
        color: Theme.activeFill
        opacity: focusFade.value
        scale: Motion.scaleAt(focusFade.value)
        visible: opacity > 0
    }

    function _mix(a: color, b: color, t: real): color {
        const k = Math.max(0, Math.min(1, t));
        return Qt.rgba(a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k, a.a + (b.a - a.a) * k);
    }

    Repeater {
        id: cells

        model: rows

        Pressable {
            id: cell

            required property int index
            required property int wsId
            required property real targetX
            required property real targetW
            required property bool alive
            required property int count
            required property string classes
            required property string addresses

            readonly property list<string> classList: classes === "" ? [] : classes.split("\n")
            readonly property list<string> addressList: addresses === "" ? [] : addresses.split("\n")

            readonly property bool active: wsId === root.current
            readonly property int shownIcons: Math.min(count, root.maxIcons)
            readonly property int extra: count - shownIcons

            function zoneOf(address: string): Item {
                const k = addressList.indexOf(address);
                if (k < 0)
                    return null;
                return k < root.maxIcons ? zones.itemAt(k) : plusZone;
            }

            x: px.running ? px.value : Math.round(px.value)
            width: pw.running ? pw.value : Math.round(pw.value)
            height: root.slot
            radius: root.slot / 2
            padding: 0
            opacity: presence.value
            scale: Motion.scaleAt(presence.value)
            enabled: alive
            onClicked: root.picked(wsId)

            // Born where it will end up, with the neighbors making room.
            Component.onCompleted: presence.jump(0)

            Spring {
                id: px
                token: Motion.snappy
                to: cell.targetX
            }
            Spring {
                id: pw
                objectName: "workspaces.slot"
                token: Motion.snappy
                to: cell.targetW
            }
            Spring {
                id: presence
                token: cell.alive ? Motion.snappy : Motion.snappyExit
                to: cell.alive ? 1 : 0
                fade: true
                // Deferred: removing the row destroys this item, and
                // better not from inside its own signal. One function per
                // row: Qt.callLater merges calls to the same function in
                // the same tick and would only remove the last one that
                // finished.
                onSettled: {
                    if (!cell.alive) {
                        const id = cell.wsId;
                        Qt.callLater(() => root.drop(id));
                    }
                }
            }
            // The empty dot and the icons crossfade when the first window
            // arrives or leaves.
            Spring {
                id: dotFade
                token: Motion.snappy
                to: cell.count > 0 ? 0 : 1
                fade: true
            }
            // Icons of the active one at full; the others, dimmed.
            Spring {
                id: dim
                token: Motion.snappy
                to: cell.active ? 1 : Theme.textMuted.a
                fade: true
            }

            Item {
                anchors.fill: parent

                Rectangle {
                    anchors.centerIn: parent
                    width: Theme.space.sm
                    height: width
                    radius: width / 2
                    color: Theme.textDisabled
                    opacity: dotFade.value
                }

                Repeater {
                    model: root.maxIcons

                    // One button per icon, the size of the focused
                    // circle; its click zone is the step between icons by
                    // the slot height. Only on the active one: on the
                    // others it is off and the slot takes the click.
                    Pressable {
                        id: iconSlot

                        required property int index
                        readonly property string klass: index < cell.classList.length ? cell.classList[index] : ""
                        readonly property bool present: klass !== ""

                        x: root.padX + index * root.pitch + (root.iconSize - width) / 2
                        y: Math.round((cell.height - height) / 2)
                        width: root.focusSize
                        height: root.focusSize
                        radius: width / 2
                        padding: 0
                        hitWidth: root.pitch
                        hitHeight: root.slot
                        enabled: cell.active && cell.alive && present
                        opacity: iconPresence.value * dim.value
                        scale: Motion.scaleAt(iconPresence.value)
                        visible: opacity > 0
                        onClicked: {
                            if (index < cell.addressList.length)
                                root.windowPicked(cell.addressList[index]);
                        }

                        // The path is resolved in the handler, not in a
                        // binding: iconForClass caches the first time (see
                        // Applications).
                        onKlassChanged: {
                            if (klass !== "") {
                                icon.source = Services.Applications.iconForClass(klass);
                                fallback.visible = icon.source === "";
                            }
                        }

                        Spring {
                            id: iconPresence
                            token: iconSlot.present ? Motion.snappy : Motion.snappyExit
                            to: iconSlot.present ? 1 : 0
                            fade: true
                        }
                        Spring {
                            id: iconLoaded
                            token: Motion.snappy
                            to: icon.status === Image.Ready ? 1 : 0
                            fade: true
                        }

                        IconImage {
                            id: icon

                            anchors.centerIn: parent
                            width: root.iconSize
                            height: root.iconSize
                            asynchronous: true
                            opacity: iconLoaded.value
                        }
                        // No icon in the theme: a dot in its place.
                        Rectangle {
                            id: fallback

                            anchors.centerIn: parent
                            width: Theme.space.sm
                            height: width
                            radius: width / 2
                            color: Theme.text
                            visible: false
                        }
                    }
                }

                // On the active one, clicking the "+N" focuses the next
                // hidden one (after the focused one, if it is one).
                Pressable {
                    id: plus

                    readonly property real textW: root.plusWidth(Math.max(cell.extra, 1))

                    x: Math.round(root.padX + cell.shownIcons * root.pitch + (textW - width) / 2)
                    y: Math.round((cell.height - height) / 2)
                    width: root.focusSize
                    height: root.focusSize
                    radius: width / 2
                    padding: 0
                    hitWidth: root.pitch
                    hitHeight: root.slot
                    enabled: cell.active && cell.alive && cell.extra > 0
                    opacity: plusFade.value * dim.value
                    visible: opacity > 0
                    onClicked: {
                        const hidden = cell.addressList.slice(root.maxIcons);
                        if (hidden.length === 0)
                            return;
                        const k = hidden.indexOf(root.focused);
                        root.windowPicked(hidden[(k + 1) % hidden.length]);
                    }

                    Text {
                        x: Math.round((plus.width - width) / 2)
                        y: Math.round((plus.height - height) / 2)
                        width: plus.textW
                        horizontalAlignment: Text.AlignHCenter
                        text: "+" + Math.max(cell.extra, 1)
                        font: Theme.type.caption
                        color: Theme.text
                        renderType: Theme.textRenderType
                    }

                    Spring {
                        id: plusFade
                        token: cell.extra > 0 ? Motion.snappy : Motion.snappyExit
                        to: cell.extra > 0 ? 1 : 0
                        fade: true
                    }
                }

                // The right click: one zone per icon and one for the "+N",
                // on top of the buttons and with their same click zone.
                // They only take the right button (no hover): the left one
                // passes through.
                Repeater {
                    id: zones

                    model: root.maxIcons

                    MouseArea {
                        id: zone

                        required property int index
                        readonly property string key: index < cell.shownIcons && index < cell.addressList.length ? cell.addressList[index] : ""
                        readonly property list<string> addresses: key === "" ? [] : [key]

                        x: root.padX + index * root.pitch - root.iconGap / 2
                        width: root.pitch
                        height: cell.height
                        acceptedButtons: Qt.RightButton
                        enabled: cell.alive && key !== ""
                        onClicked: root.windowMenuRequested(zone)
                    }
                }
                MouseArea {
                    id: plusZone

                    readonly property list<string> addresses: cell.extra > 0 ? cell.addressList.slice(root.maxIcons) : []
                    readonly property string key: addresses.join("\n")

                    x: Math.round(root.padX + cell.shownIcons * root.pitch + (plus.textW - width) / 2)
                    width: root.pitch
                    height: cell.height
                    acceptedButtons: Qt.RightButton
                    enabled: cell.alive && key !== ""
                    onClicked: root.windowMenuRequested(plusZone)
                }
            }
        }
    }
}
