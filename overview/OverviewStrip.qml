pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs.motion
import qs.theme
import qs.ui
import qs.bar
import qs.services as Services

// The workspaces view on a monitor (Overview, Ferox 2026-11-11, "strip
// below"): the pill stays as in the usual reveal, and below it
// hangs this glass strip, centered on the monitor like it, with a
// live thumbnail (WorkspaceTile) per workspace with windows, plus the active one
// even if empty (to see where you are). Clicking a thumbnail goes to that
// workspace (the strip stays: it closes on releasing Super). One window of its own
// per monitor, namespace shell-overview (the blur comes from the layerrule of
// ^shell-.*$), edge to edge but only as tall as the strip, mapped from
// startup: closed, it's transparent and without input (empty mask).
//
// Where it hangs: `Overview.bottomOf(monitor)`, what BarA publishes from its
// revealed glass (-1 if the pill can't, because of the launcher, power-off or
// not in view: then the strip doesn't open).
//
// Entrance: it's born from the pill, dropping `Motion.enterOffset` with fade and
// a slight scale (`scaleAt`, never from 0) from the top edge; spring
// `smooth`, the exit `smoothExit`, faster. The thumbnails capture only
// while the strip is in view (`capturing`): closed, `captureSource` is null and
// costs nothing. A workspace that arrives or leaves while it's open comes in and
// leaves with a fade, and the rest settles with springs.
//
// With a fullscreen window on the monitor it's unmapped while closed: the
// Top layer mapped, even if transparent, takes a game's direct
// scanout away.
PanelWindow {
    id: win

    // Apart from `screen.name`: the binding on `screen` (null for a moment)
    // can't depend on itself through `visible`.
    readonly property string outName: screen?.name ?? ""
    readonly property real bottom: Overview.bottomOf(outName)
    readonly property bool on: Overview.open && Overview.screenName === outName && bottom >= 0 && count > 0
    // Open or leaving: with the strip in view (live capture).
    readonly property bool shown: reveal.value > 0.001

    // --- Measures --------------------------------------------------------

    readonly property real pad: Theme.space.md
    // Air between the pill's glass and the strip, and between boxes.
    readonly property real hang: Theme.space.sm
    readonly property real boxGap: Theme.space.sm
    readonly property int ring: Theme.wsActiveRing
    readonly property real aspect: screen && screen.height > 0 ? screen.width / screen.height : 16 / 9
    // The boxes (thumbnail + ring) have to fit in `wsStripMaxWidth`
    // of the monitor, or they shrink down to `wsTileMinHeight`.
    readonly property int tileHTarget: {
        if (count <= 0 || !screen)
            return Theme.wsTileHeight;
        const room = screen.width * Theme.wsStripMaxWidth - pad * 2;
        const w = (room - (count - 1) * boxGap) / count - ring * 2;
        return Math.max(Theme.wsTileMinHeight, Math.min(Theme.wsTileHeight, Math.floor(w / aspect)));
    }
    readonly property int tileH: Math.round(tileHSpring.value)
    readonly property int tileW: Math.round(tileH * aspect)
    readonly property int boxW: tileW + ring * 2
    readonly property int boxH: tileH + ring * 2
    // Concentric with the strip's glass (xl) at `pad` from the edge.
    readonly property real boxRadius: Theme.innerRadius(Theme.radius.xl, pad)
    // Same with the targets (where the boxes will end up).
    readonly property int boxWTarget: Math.round(tileHTarget * aspect) + ring * 2
    readonly property real stripWTarget: count > 0 ? pad * 2 + count * boxWTarget + (count - 1) * boxGap : 0
    readonly property real stripH: boxH + pad * 2
    readonly property real maxStripH: Theme.wsTileHeight + ring * 2 + pad * 2

    // --- The workspaces -------------------------------------------------

    // One row per workspace: { wsId, addresses (string: ListModel converts
    // the arrays into nested models), alive, targetX }.
    ListModel {
        id: rows
    }
    property int count: 0
    property int activeId: -1
    // Where the active one's box is (target), for the ring.
    property real activeX: 0
    property bool hasActive: false

    readonly property var monitorData: Services.Workspaces.of(outName)
    onMonitorDataChanged: sync()
    Component.onCompleted: sync()

    function sync() {
        const m = monitorData;
        const want = m.shown.filter(s => s.windows.length > 0 || s.id === m.active);
        activeId = m.active;
        let i = 0;
        let last = -1;
        // Where the next live box goes: a new one is born there, not at 0 (if
        // not, it slides in from the edge).
        let x = pad;
        for (let k = 0; k < want.length; k++) {
            const it = want[k];
            const id = it.id;
            if (id === last)
                continue;
            last = id;
            const addresses = it.windows.map(w => w.address).join("\n");
            while (i < rows.count && rows.get(i).wsId < id) {
                rows.setProperty(i, "alive", false);
                i++;
            }
            if (i < rows.count && rows.get(i).wsId === id) {
                rows.setProperty(i, "alive", true);
                rows.setProperty(i, "addresses", addresses);
            } else {
                rows.insert(i, { wsId: id, addresses: addresses, alive: true, targetX: x });
            }
            x += boxWTarget + boxGap;
            i++;
        }
        for (; i < rows.count; i++)
            rows.setProperty(i, "alive", false);
        layout();
    }

    function layout() {
        let x = pad;
        let n = 0;
        let found = false;
        for (let i = 0; i < rows.count; i++) {
            const row = rows.get(i);
            rows.setProperty(i, "targetX", x);
            if (row.wsId === activeId && row.alive) {
                activeX = x;
                found = true;
            }
            if (row.alive) {
                x += boxWTarget + boxGap;
                n += 1;
            }
        }
        count = n;
        hasActive = found;
    }
    onBoxWTargetChanged: layout()
    onActiveIdChanged: layout()

    // The exit fade ended: the row really goes away.
    function drop(id: int) {
        for (let i = 0; i < rows.count; i++) {
            if (rows.get(i).wsId === id && !rows.get(i).alive) {
                rows.remove(i);
                return;
            }
        }
    }

    // --- Window --------------------------------------------------------

    visible: !Services.Clients.fullscreenOn(outName)
    color: "transparent"
    anchors {
        top: true
        left: true
        right: true
    }
    // The strip hangs at `bottom + hang`; the height doesn't depend on how many
    // thumbnails there are (changing it is a compositor reconfigure).
    implicitHeight: Math.ceil(Math.max(0, bottom) + hang + maxStripH + Theme.shadowMargin * 2)
    exclusionMode: ExclusionMode.Ignore
    // Open, it takes the strip's input; closed, none.
    mask: Region {
        item: win.on ? stage : null
    }
    WlrLayershell.namespace: "shell-overview"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Spring {
        id: reveal

        objectName: "overview." + win.outName
        token: win.on ? Motion.smooth : Motion.smoothExit
        to: win.on ? 1 : 0
        fade: true
    }
    // Thumbnail size and strip width, with the usual spring:
    // they only move if a workspace arrives or leaves with the strip open.
    Spring {
        id: tileHSpring

        objectName: "overview.tile"
        token: Motion.snappy
        to: win.tileHTarget
    }
    Spring {
        id: widthSpring

        objectName: "overview.width"
        token: Motion.snappy
        to: win.stripWTarget
    }
    // 0 = the usual glass, 1 = the gamer mode's solid.
    Spring {
        id: gamerFade

        objectName: "overview.gamer"
        token: Services.Gamer.active ? Motion.smooth : Motion.smoothExit
        to: Services.Gamer.active ? 1 : 0
        fade: true
    }

    Item {
        id: stage

        readonly property real p: Math.max(0, Math.min(1, reveal.value))

        width: Math.round(widthSpring.value)
        height: win.stripH
        x: Math.round((win.width - width) / 2)
        // Born from the pill: it comes from above.
        y: Math.round(win.bottom + win.hang) - Motion.offsetAt(reveal.value)
        opacity: p
        scale: Motion.scaleAt(reveal.value)
        transformOrigin: Item.Top
        visible: opacity > 0

        Surface {
            anchors.fill: parent
            material: Theme.material.regular
            radius: Theme.radius.xl
            outline: Theme.outline
            sheen: Theme.sheen
            solid: gamerFade.value
        }

        // The active one's ring: a single box that travels from one thumbnail to
        // another (a workspace change with the strip open).
        Spring {
            id: ringX

            objectName: "overview.ring"
            token: Motion.snappy
            to: win.activeX
        }
        Rectangle {
            x: ringX.value
            y: win.pad
            width: win.boxW
            height: win.boxH
            z: 10
            radius: win.boxRadius
            color: "transparent"
            border.width: win.ring
            border.color: Theme.accent
            opacity: win.hasActive ? 1 : 0
            visible: win.hasActive
        }

        Repeater {
            model: rows

            delegate: Pressable {
                id: cell

                required property int wsId
                required property string addresses
                required property bool alive
                required property real targetX

                readonly property var addressList: addresses === "" ? [] : addresses.split("\n")
                readonly property bool active: wsId === win.activeId

                x: px.running ? px.value : Math.round(px.value)
                y: win.pad
                width: win.boxW
                height: win.boxH
                radius: win.boxRadius
                padding: 0
                opacity: presence.value
                enabled: alive && win.on
                onClicked: Services.Workspaces.goTo(wsId)

                // Born where it's going to end up, with its neighbors making room.
                // With the strip closed, straight to its place at full opacity.
                Component.onCompleted: {
                    px.jump(targetX);
                    presence.jump(win.shown ? 0 : 1);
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
                    // Deferred: removing the row destroys this item. One
                    // function per row (Qt.callLater merges the calls to the
                    // same function in the same tick).
                    onSettled: {
                        if (!cell.alive) {
                            const id = cell.wsId;
                            Qt.callLater(() => win.drop(id));
                        }
                    }
                }

                ClippingRectangle {
                    anchors.fill: parent
                    anchors.margins: win.ring
                    radius: Math.max(0, cell.radius - win.ring)
                    color: "transparent"

                    WorkspaceTile {
                        anchors.centerIn: parent
                        width: win.tileW
                        height: win.tileH
                        wsId: cell.wsId
                        addresses: cell.addressList
                        active: cell.active
                        screenName: win.outName
                        screenSize: win.screen ? Qt.size(win.screen.width, win.screen.height) : Qt.size(0, 0)
                        dpr: win.screen?.devicePixelRatio ?? 1
                        capturing: win.shown && cell.alive
                    }
                }
            }
        }
    }
}
