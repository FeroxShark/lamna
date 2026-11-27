pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import qs.debug
import qs.motion
import qs.theme

// The tray's own menu (Ferox's request 2026-10-09, instead of the native Qt
// one): the DBusMenu of an item (SystemTrayItem.menu) in glass, below its
// icon, with submenus cascading to the side. It covers the pill window and
// draws up to four levels (TrayMenuPanel), created at startup: opening
// creates nothing.
//
// Mouse: the row under the pointer lights up; staying Motion.submenuDelayMs
// on one with a submenu opens it (a click opens it right away), and on
// another one closes the open one, so crossing diagonally towards the
// submenu does not switch it. Clicking an enabled row without a submenu
// activates it and closes everything.
//
// Keyboard: ↑ ↓ walk the enabled rows of the deepest level, → or Enter open
// the submenu (and choose its first row), ← closes a level, Esc a level or,
// on the first, the menu. Enter on a row without a submenu activates it.
//
// Closing (`close()`) is decided by the window: click outside, another
// popup, the pill collapsing. It closes by itself only if the item goes
// away.
//
//     TrayMenu { anchors.fill: parent; under: ... }
//     menu.toggle(cell)    // the cell (Pressable) of Tray, with its `item`
Item {
    id: root

    // Where the first level starts: below the pill.
    property real under: 0
    // While the pill or the tray move, the first level follows the icon
    // frame by frame.
    property bool tracking: false
    // Register the spam test in Debug (only one pill per process).
    property bool spammable: false
    // The tray (Tray), to find cells by id.
    property Item tray: null
    // How much of the gamer mode solid (0..1), for all levels.
    property real solid: 0

    // The tray cell (Pressable with `item`, the SystemTrayItem) it was born
    // from, and whether it is open.
    property Item origin: null
    property bool open: false
    // Open levels: 1 = only the item menu.
    property int depth: 0
    // What the item says, in case the menu is asked for before opening.
    readonly property string itemId: origin?.item?.id ?? ""

    readonly property int levels: 4
    readonly property bool busy: {
        for (let i = 0; i < panels.count; i++) {
            if (panels.itemAt(i)?.animating)
                return true;
        }
        return false;
    }
    // The input rectangles: the first level and the open submenus.
    readonly property rect zone: open ? rectOf(0) : Qt.rect(0, 0, 0, 0)
    readonly property var extraZones: {
        const out = [];
        for (let i = 1; i < depth; i++)
            out.push(rectOf(i));
        return out;
    }

    // Times it opened and activated entries, to verify without looking.
    property int opens: 0
    property int triggers: 0

    function panel(level: int): TrayMenuPanel {
        return panels.itemAt(level) as TrayMenuPanel;
    }
    // Where the level will end up (without springs), in window coordinates.
    function rectOf(level: int): rect {
        const p = panel(level);
        if (!p)
            return Qt.rect(0, 0, 0, 0);
        return Qt.rect(p.x, p.y, p.targetW, p.targetH);
    }

    // The icon, in own coordinates.
    function originRect(): rect {
        if (!origin)
            return Qt.rect(0, 0, 0, 0);
        const p = origin.mapToItem(root, 0, 0);
        return Qt.rect(p.x, p.y, origin.width, origin.height);
    }
    function place() {
        const p = panel(0);
        if (!p)
            return;
        const r = originRect();
        p.anchorRect = r;
        p.gap = Math.max(0, under - r.y - r.height);
    }

    // Opens the menu of `cell` or, if it is already the open one, closes it.
    function toggle(cell: Item) {
        if (open && origin === cell)
            close();
        else
            show(cell);
    }
    function show(cell: Item) {
        const item = cell?.item ?? null;
        if (!item || !item.hasMenu || !item.menu)
            return;
        truncate(0);
        origin = cell;
        const p = panel(0);
        p.handle = item.menu;
        p.edge = Qt.BottomEdge;
        p.current = -1;
        p.expanded = -1;
        place();
        depth = 1;
        open = true;
        opens += 1;
        forceActiveFocus();
    }
    function close() {
        hoverTimer.stop();
        open = false;
        depth = 0;
    }

    // Leaves open the levels below `level`.
    function truncate(level: int) {
        if (depth > level)
            depth = level;
        if (level > 0)
            panel(level - 1).expanded = -1;
    }

    // Opens the submenu of row `index` of level `level`.
    function expand(level: int, index: int) {
        const parentPanel = panel(level);
        const entry = parentPanel.entries[index];
        if (!entry || !entry.hasChildren || !entry.enabled || level + 1 >= levels)
            return;
        if (parentPanel.expanded === index && depth > level + 1)
            return;
        truncate(level + 1);
        const sub = panel(level + 1);
        sub.handle = entry;
        // To the same side as its parent, if it fits.
        sub.edge = level === 0 || parentPanel.side === Qt.RightEdge ? Qt.RightEdge : Qt.LeftEdge;
        sub.anchorRect = parentPanel.rowRect(index);
        sub.current = -1;
        sub.expanded = -1;
        parentPanel.expanded = index;
        depth = level + 2;
    }

    function activate(level: int, index: int) {
        const entry = panel(level).entries[index];
        if (!entry || entry.isSeparator || !entry.enabled)
            return;
        if (entry.hasChildren) {
            expand(level, index);
            return;
        }
        triggers += 1;
        entry.triggered();
        close();
    }

    // The next enabled row from `from` in direction `step`, wrapping; -1 if
    // there is none.
    function nextUsable(level: int, from: int, step: int): int {
        const list = panel(level).entries;
        const n = list.length;
        for (let k = 1; k <= n; k++) {
            const i = (((from + step * k) % n) + n) % n;
            const e = list[i];
            if (e && !e.isSeparator && e.enabled)
                return i;
        }
        return -1;
    }
    function select(level: int, index: int) {
        const p = panel(level);
        p.current = index;
        if (index >= 0)
            p.showRow(index);
    }

    // A key: "up", "down", "right", "left", "enter" or "esc".
    // Returns whether it used it.
    function key(name: string): bool {
        if (!open || depth < 1)
            return false;
        hoverTimer.stop();
        const level = depth - 1;
        const p = panel(level);
        switch (name) {
        case "up":
        case "down":
            {
                const step = name === "down" ? 1 : -1;
                const from = p.current >= 0 ? p.current : (step > 0 ? -1 : 0);
                const i = nextUsable(level, from, step);
                if (i >= 0)
                    select(level, i);
                return true;
            }
        case "right":
        case "enter":
            {
                const e = p.entries[p.current];
                if (!e)
                    return true;
                if (e.hasChildren && e.enabled) {
                    expand(level, p.current);
                    panel(level + 1).selectFirst = true;
                } else if (name === "enter") {
                    activate(level, p.current);
                }
                return true;
            }
        case "left":
            if (level > 0)
                truncate(level);
            return true;
        case "esc":
            if (level > 0)
                truncate(level);
            else
                close();
            return true;
        }
        return false;
    }

    Keys.onPressed: event => {
        const names = {
            [Qt.Key_Up]: "up",
            [Qt.Key_Down]: "down",
            [Qt.Key_Right]: "right",
            [Qt.Key_Left]: "left",
            [Qt.Key_Return]: "enter",
            [Qt.Key_Enter]: "enter",
            [Qt.Key_Space]: "enter",
            [Qt.Key_Escape]: "esc"
        };
        const name = names[event.key];
        if (name !== undefined)
            event.accepted = key(name);
    }

    // The item went away (or lost its menu): the menu too.
    readonly property bool lost: open && (!origin || !origin.item || !origin.item.hasMenu)
    onLostChanged: {
        if (lost)
            close();
    }
    onUnderChanged: {
        if (open)
            place();
    }
    FrameAnimation {
        running: root.open && root.tracking
        onTriggered: root.place()
    }

    // The row with the mouse over it, waiting to open (or close) submenus.
    Timer {
        id: hoverTimer

        property int level: -1
        property int index: -1

        interval: Motion.submenuDelayMs
        onTriggered: {
            if (!root.open || level >= root.depth)
                return;
            const e = root.panel(level).entries[index];
            if (e && e.hasChildren && e.enabled)
                root.expand(level, index);
            else
                root.truncate(level + 1);
        }
    }

    Repeater {
        id: panels

        model: root.levels

        TrayMenuPanel {
            id: level

            required property int index

            open: root.open && index < root.depth
            solid: root.solid

            onRowHovered: i => {
                level.current = i;
                hoverTimer.level = level.index;
                hoverTimer.index = i;
                hoverTimer.restart();
            }
            onRowLeft: i => {
                if (level.current === i)
                    level.current = -1;
                if (hoverTimer.level === level.index && hoverTimer.index === i)
                    hoverTimer.stop();
            }
            onScrolled: root.truncate(level.index + 1)
            onRowClicked: i => {
                hoverTimer.stop();
                root.activate(level.index, i);
            }
        }
    }

    // --- Spam test (debug/Checklist) --------------------------------------

    readonly property string spamName: "tray.menu"
    property int spamLeft: 0
    readonly property bool spamQuiet: !open && !busy
    property real maxStep: 0

    // The first tray icon with a menu, opened and closed `perSecond` times
    // per second for `seconds`. Activates nothing.
    property Item spamCell: null
    function firstMenuCell(): Item {
        const list = SystemTray.items.values;
        for (let i = 0; i < list.length; i++) {
            if (list[i].hasMenu)
                return tray?.cellFor(list[i].id) ?? null;
        }
        return null;
    }
    function spamTest(perSecond: real, seconds: real): string {
        spamCell = firstMenuCell();
        if (!spamCell)
            return "no tray icon with a menu"; // i18n: no
        maxStep = 0;
        spamLeft = Math.max(1, Math.round(perSecond * seconds));
        spammer.interval = Math.max(1, Math.round(1000 / Math.max(1, perSecond)));
        spammer.start();
        return `ok: ${spamLeft} toggles`;
    }
    Timer {
        id: spammer
        repeat: true
        onTriggered: {
            root.toggle(root.spamCell);
            root.spamLeft -= 1;
            if (root.spamLeft <= 0) {
                stop();
                root.close();
            }
        }
    }
    // The biggest jump from one frame to the next of the first level, to
    // see if the animation breaks.
    FrameAnimation {
        property real last: 0
        running: root.spamLeft > 0 || root.busy
        onTriggered: {
            const v = root.panel(0)?.progress ?? 0;
            root.maxStep = Math.max(root.maxStep, Math.abs(v - last));
            last = v;
        }
    }
    Component.onCompleted: {
        if (spammable)
            Debug.register(root);
    }
    Component.onDestruction: {
        if (spammable)
            Debug.unregister(root);
    }

    // For the IPC: the state in one line.
    function describe(): string {
        if (!open)
            return "closed";
        const parts = [];
        for (let i = 0; i < depth; i++) {
            const p = panel(i);
            const e = p.entries[p.current];
            parts.push(`${i}:${p.count} rows ${p.targetW}x${p.targetH}${e ? ` [${p.label(e.text)}]` : ""}`); // i18n: no
        }
        return `${itemId} ${parts.join(" > ")}`;
    }
}
