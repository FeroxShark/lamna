import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import qs.motion
import qs.services as Services
import qs.theme
import qs.ui

// The system tray, folded (Ferox's request 2026-10-07): a button with a
// little arrow (like the Windows "^") and, on click, the icons of the
// background apps (Discord, Steam...) unfold to its right by spring; another
// click (or a click outside, decided by the window with `open`) folds them.
// On each icon, left click: if the app has an open window, focuses it
// (Services.Tray.windowFor); otherwise activate(), except on Ayatana
// AppIndicators (Spotify, Handy, Fatal Lyrics), which do not implement it:
// there it opens the menu. Right, always the menu. The tray does not draw the
// menu: it asks `menuRequested(cell)` and the window opens its own (TrayMenu,
// glass, below the icon). Apps talk over D-Bus (StatusNotifierItem) with
// Quickshell, which acts as watcher while the shell runs.
//
// An icon that fails to load (a name the theme lacks, like Fatal Lyrics'
// dialog-warning) is replaced by the initial of the app name: never a hole.
// With the mouse over it, `hint` is the cell and `hintText` the name, for the
// tooltip the window draws (BarA).
//
// Without items there is no button: it enters with the first and leaves with
// the last, by spring. When an icon arrives or leaves, it fades in or out and
// the neighbors move; the total width also goes by spring, so the pill
// holding it settles at the same pace. The row of a gone item stays until its
// fade finishes (with the last icon path copied, because the object no longer
// exists).
//
//     Tray { window: root }
Item {
    id: root

    // The window (QsWindow) it lives in.
    required property var window
    // Unfolded: the icons are visible.
    property bool open: false

    readonly property int slot: Theme.hitTarget
    readonly property int iconSize: Theme.space.lg
    // Visible items (the leaving ones do not count).
    property int alive: 0
    property real totalW: 0
    // Removed from the pill (Settings): not there even with apps.
    property bool hidden: false
    // There is a button: some live item.
    readonly property bool present: alive > 0 && !hidden
    // Clicks received (left and right) and times it unfolded, to verify
    // without looking.
    property int activations: 0
    property int menus: 0
    property int opens: 0
    // The cell with the mouse over it (or null) and its app name.
    property Item hint: null
    property string hintText: ""
    // Folded by the window (the launcher or power menu took the pill, or it
    // collapsed to the line): closes and does not open.
    property bool blocked: false
    readonly property bool animating: buttonW.running || iconsW.running
    // Open (or close, if it is the open one) the menu of the cell: a
    // Pressable with `item`, the SystemTrayItem.
    signal menuRequested(Item cell)
    // A click went to the app (its window or activate), not to a menu: the
    // open menu closes.
    signal activated()

    // The target width, without springs: the button and, unfolded, the icons.
    readonly property real targetWidth: (present ? slot : 0) + (open && present ? totalW : 0)
    implicitWidth: buttonW.value + iconsW.value
    implicitHeight: slot

    onOpenChanged: {
        if (open)
            opens += 1;
    }
    onBlockedChanged: {
        if (blocked)
            open = false;
    }
    // With no items there is nothing to unfold.
    onPresentChanged: {
        if (!present)
            open = false;
    }

    // The button enters with the first item and leaves with the last.
    Spring {
        id: buttonW
        objectName: "tray.button"
        token: root.present ? Motion.snappy : Motion.snappyExit
        to: root.present ? root.slot : 0
    }
    Spring {
        id: buttonFade
        token: buttonW.token
        to: root.present ? 1 : 0
        fade: true
    }
    // Icons are uncovered when unfolding: folding is an exit. An icon
    // arriving or leaving with the tray open moves the same spring.
    Spring {
        id: iconsW
        objectName: "tray.icons"
        token: root.open ? Motion.smooth : Motion.smoothExit
        to: root.open && root.present ? root.totalW : 0
    }
    Spring {
        id: iconsFade
        token: iconsW.token
        to: root.open && root.present ? 1 : 0
        fade: true
    }
    // The arrow turns when unfolding.
    Spring {
        id: flip
        token: root.open ? Motion.snappy : Motion.snappyExit
        to: root.open ? 1 : 0
    }
    // One row per item, in arrival order. `icon` is a copy of the path: the
    // leaving row keeps drawing it without the object.
    ListModel {
        id: rows
    }

    function find(id: string): SystemTrayItem {
        const list = SystemTray.items.values;
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === id)
                return list[i];
        }
        return null;
    }

    // The cell of item `id` (for the IPC), or null.
    function cellFor(id: string): Item {
        for (let i = 0; i < cells.count; i++) {
            const c = cells.itemAt(i);
            if (c && c.trayId === id && c.alive)
                return c;
        }
        return null;
    }

    function unhint(cell: Item) {
        if (hint === cell && !cell.hovered)
            hint = null;
    }

    // The app name: the tooltip one, the title or the id.
    function label(it: SystemTrayItem): string {
        return it.tooltipTitle || it.title || it.id;
    }

    // Whether the icon will have something to draw. A theme name without
    // its own path (`image://icon/<name>` without `?path=`) is looked up
    // in the theme: Quickshell loads a missing one as an empty image,
    // without error.
    function resolves(icon: string): bool {
        if (icon === "")
            return false;
        const prefix = "image://icon/";
        if (!icon.startsWith(prefix) || icon.includes("?path="))
            return true;
        return Quickshell.iconPath(decodeURIComponent(icon.slice(prefix.length)), true) !== "";
    }

    function sync() {
        const list = SystemTray.items.values;
        const seen = new Set();
        for (let k = 0; k < list.length; k++) {
            const it = list[k];
            seen.add(it.id);
            let found = false;
            for (let i = 0; i < rows.count; i++) {
                if (rows.get(i).trayId === it.id) {
                    rows.setProperty(i, "alive", true);
                    rows.setProperty(i, "icon", it.icon);
                    rows.setProperty(i, "name", label(it));
                    rows.setProperty(i, "broken", !resolves(it.icon));
                    found = true;
                    break;
                }
            }
            if (!found)
                rows.append({ trayId: it.id, icon: it.icon, name: label(it), broken: !resolves(it.icon), targetX: 0, alive: true });
        }
        for (let i = 0; i < rows.count; i++) {
            if (!seen.has(rows.get(i).trayId))
                rows.setProperty(i, "alive", false);
        }
        layout();
    }

    function layout() {
        let x = 0;
        let n = 0;
        for (let i = 0; i < rows.count; i++) {
            rows.setProperty(i, "targetX", x);
            if (rows.get(i).alive) {
                x += slot;
                n += 1;
            }
        }
        alive = n;
        totalW = x;
    }

    // The fade out finished: the row really goes away.
    function drop(id: string) {
        for (let i = 0; i < rows.count; i++) {
            if (rows.get(i).trayId === id && !rows.get(i).alive) {
                rows.remove(i);
                return;
            }
        }
    }

    Component.onCompleted: {
        sync();
        // Have Services.Tray read the watcher now, not only on the first
        // click.
        Services.Tray.refresh();
    }
    Connections {
        target: SystemTray.items
        function onValuesChanged() {
            root.sync();
        }
    }

    // The unfold button.
    Pressable {
        id: button

        objectName: "tray"
        x: 0
        width: root.slot
        height: root.slot
        radius: root.slot / 2
        padding: 0
        opacity: buttonFade.value
        scale: Motion.scaleAt(buttonFade.value)
        enabled: root.present && !root.blocked
        visible: opacity > 0
        onClicked: root.open = !root.open

        Icon {
            anchors.centerIn: parent
            name: "chevron"
            // Upwards when folded; downwards when unfolded.
            rotation: 180 * flip.value
        }
    }

    // The icons, right of the button, clipped to what the spring has
    // uncovered.
    Item {
        id: icons

        x: buttonW.value
        width: iconsW.value
        height: root.slot
        clip: true
        opacity: iconsFade.value
        enabled: root.open
        visible: opacity > 0

        Repeater {
            id: cells

            model: rows

            Pressable {
                id: cell

                required property int index
                required property string trayId
                required property string icon
                required property string name
                required property bool broken
                required property real targetX
                required property bool alive

                // The live object, or null if gone.
                readonly property SystemTrayItem item: alive ? root.find(trayId) : null

                x: px.running ? px.value : Math.round(px.value)
                width: root.slot
                height: root.slot
                radius: root.slot / 2
                padding: 0
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                opacity: presence.value
                scale: Motion.scaleAt(presence.value)
                enabled: alive
                // Without a loadable icon, the initial.
                readonly property bool fallback: broken || image.status === Image.Error

                onClicked: {
                    if (!item)
                        return;
                    root.activations += 1;
                    if (item.onlyMenu && item.hasMenu) {
                        root.menuRequested(cell);
                        return;
                    }
                    const address = Services.Tray.windowFor(item);
                    if (address !== "") {
                        root.activated();
                        Services.Workspaces.focusWindow(address);
                    } else if (item.hasMenu && Services.Tray.isAyatana(item)) {
                        root.menuRequested(cell);
                    } else {
                        root.activated();
                        item.activate();
                    }
                }
                onHoveredChanged: {
                    if (hovered) {
                        root.hint = cell;
                        root.hintText = name;
                    } else {
                        // After the neighbor takes the mouse: going from
                        // one icon to another does not turn off the
                        // tooltip.
                        Qt.callLater(root.unhint, cell);
                    }
                }
                Component.onDestruction: {
                    if (root.hint === cell)
                        root.hint = null;
                }
                onSecondaryClicked: {
                    if (!item)
                        return;
                    root.menus += 1;
                    if (item.hasMenu) {
                        root.menuRequested(cell);
                    } else {
                        root.activated();
                        item.secondaryActivate();
                    }
                }

                Component.onCompleted: presence.jump(0)

                // The icon changes live (app state): the row follows it.
                Connections {
                    target: cell.item
                    function onIconChanged() {
                        rows.setProperty(cell.index, "icon", cell.item.icon);
                        rows.setProperty(cell.index, "broken", !root.resolves(cell.item.icon));
                    }
                }

                Spring {
                    id: px
                    token: Motion.snappy
                    to: cell.targetX
                }
                Spring {
                    id: presence
                    token: cell.alive ? Motion.snappy : Motion.snappyExit
                    to: cell.alive ? 1 : 0
                    fade: true
                    onSettled: {
                        if (!cell.alive)
                            Qt.callLater(root.drop, cell.trayId);
                    }
                }
                Spring {
                    id: loaded
                    token: Motion.snappy
                    to: image.status === Image.Ready && !cell.fallback ? 1 : 0
                    fade: true
                }
                Spring {
                    id: initial
                    token: Motion.snappy
                    to: cell.fallback ? 1 : 0
                    fade: true
                }

                IconImage {
                    id: image

                    anchors.centerIn: parent
                    implicitSize: root.iconSize
                    asynchronous: true
                    source: cell.icon
                    opacity: loaded.value
                }
                Text {
                    anchors.centerIn: parent
                    text: cell.name.charAt(0).toUpperCase()
                    font: Theme.type.title
                    color: Theme.text
                    renderType: Theme.textRenderType
                    opacity: initial.value
                    visible: opacity > 0
                }
            }
        }
    }
}
