pragma ComponentBehavior: Bound

import QtQuick
import qs.debug
import qs.i18n
import qs.motion
import qs.theme
import qs.ui

// The right click menu of the window icons (Workspaces), Ferox's request
// 2026-10-11: "End task", for a hung app. Same glass and rows as the tray menu
// (TrayMenuPanel), in a single level: it hangs below the pill, centered on the
// icon and without going off screen. It covers the pill window and is always
// in the scene (closed is opacity 0): opening creates only the rows.
//
// An icon is a window: its title on top, in secondary text (Ferox's decision
// 2026-10-11: with two windows of the same app one could not tell which was
// going), and one row, "End task". The "+N" sums up several: one row per
// window with its title, so as not to kill the wrong one. Without a title, the
// app (resolved by whoever builds `entries`).
//
// It kills nothing: it asks `killRequested(address)` and closes. Closing
// (`close()`) is decided by the window (click outside, another popup, the pill
// collapsing); it closes by itself only if the windows of that icon change.
//
// Keyboard: ↑ ↓ walk the rows, Enter or Space activate the chosen one (with no
// chosen row they do nothing: a stray Enter does not kill), Esc closes.
//
//     WindowMenu { anchors.fill: parent; under: ...; onKillRequested: a => ... }
//     menu.toggle(zone, [{ address, title }])   // the Workspaces zone
Item {
    id: root

    // Where it starts: below the pill.
    property real under: 0
    // While the pill moves, it follows the icon frame by frame.
    property bool tracking: false
    // Register the spam test in Debug (only one pill per process).
    property bool spammable: false
    // How much of the gamer mode solid (0..1; ui/Surface).
    property real solid: 0

    // The zone of the icon it was born from (Workspaces: it has
    // `key`, the addresses of its windows) and the `key` it had on
    // opening.
    property Item origin: null
    property string originKey: ""
    property bool open: false
    // [{ address, title }]: one row per window.
    property var entries: []
    // The lit row (-1 = none): the mouse's or the keyboard's.
    property int current: -1

    signal killRequested(string address)

    // Margin to the screen edges.
    readonly property real margin: Theme.space.sm
    readonly property real padding: Theme.space.xs
    readonly property real rowH: Theme.hitTarget - Theme.space.xs
    // The window title, above the row when there is only one: it is not a
    // row (neither mouse nor keyboard choose it).
    readonly property real headerH: rowH - Theme.space.xs
    readonly property string header: entries.length === 1 ? (entries[0].title !== "" ? entries[0].title : I18n.tr("Untitled window")) : ""
    readonly property real headH: header !== "" ? headerH : 0
    readonly property real minW: Theme.space.xxl * 5
    readonly property real maxW: Theme.space.xxl * 11

    // What it is born from, in own coordinates, and the gap with it.
    property rect anchorRect
    property real gap: Theme.space.xs
    property real naturalW: minW

    // Final size and place (without springs): the content, up to what fits.
    readonly property real targetW: Math.ceil(Math.max(minW, Math.min(maxW, naturalW, width - margin * 2)))
    readonly property real targetX: Math.round(Math.max(margin, Math.min(anchorRect.x + anchorRect.width / 2 - targetW / 2, width - targetW - margin)))
    readonly property real targetY: Math.round(anchorRect.y + anchorRect.height + gap)
    readonly property real maxH: Math.max(rowH + padding * 2, height - Theme.shadowMargin - margin - targetY)
    readonly property real targetH: Math.round(Math.min(headH + entries.length * rowH + padding * 2, maxH))

    readonly property real progress: reveal.value
    readonly property bool busy: reveal.running || widthSpring.running || heightSpring.running
    // The input rectangle, for the window mask.
    readonly property rect zone: open ? Qt.rect(targetX, targetY, targetW, targetH) : Qt.rect(0, 0, 0, 0)

    // Times it opened and tasks asked to end, to verify without looking.
    property int opens: 0
    property int triggers: 0

    function label(index: int): string {
        const e = entries[index];
        if (!e)
            return "";
        if (entries.length === 1)
            return I18n.tr("End task");
        return I18n.tr("End {title}", { title: e.title !== "" ? `“${e.title}”` : I18n.tr("untitled window") });
    }

    function place() {
        if (!origin)
            return;
        const p = origin.mapToItem(root, 0, 0);
        anchorRect = Qt.rect(p.x, p.y, origin.width, origin.height);
        gap = Math.max(0, under - p.y - origin.height);
    }

    // Opens the menu of `zone` or, if it is already the open one, closes it.
    function toggle(zone: Item, list: var) {
        if (open && origin === zone)
            close();
        else
            show(zone, list);
    }
    function show(zone: Item, list: var) {
        if (!zone || !list || list.length === 0)
            return;
        origin = zone;
        originKey = zone.key;
        entries = list;
        current = -1;
        flick.contentY = 0;
        // The rows are already there (the Repeater builds them on
        // assignment): the width comes out right from the first frame,
        // not that of the previous menu.
        measure();
        place();
        if (reveal.value <= 0) {
            widthSpring.jump(targetW);
            heightSpring.jump(targetH);
        }
        open = true;
        opens += 1;
        forceActiveFocus();
    }
    function close() {
        open = false;
        current = -1;
    }

    function activate(index: int) {
        const e = entries[index];
        if (!open || !e)
            return;
        triggers += 1;
        killRequested(e.address);
        close();
    }

    // A key: "up", "down", "enter" or "esc". Returns whether it used it.
    function key(name: string): bool {
        if (!open)
            return false;
        const n = entries.length;
        switch (name) {
        case "up":
        case "down":
            {
                const step = name === "down" ? 1 : -1;
                const from = current >= 0 ? current : (step > 0 ? -1 : 0);
                current = (((from + step) % n) + n) % n;
                showRow(current);
                return true;
            }
        case "enter":
            if (current >= 0)
                activate(current);
            return true;
        case "esc":
            close();
            return true;
        }
        return false;
    }

    Keys.onPressed: event => {
        const names = {
            [Qt.Key_Up]: "up",
            [Qt.Key_Down]: "down",
            [Qt.Key_Return]: "enter",
            [Qt.Key_Enter]: "enter",
            [Qt.Key_Space]: "enter",
            [Qt.Key_Escape]: "esc"
        };
        const name = names[event.key];
        if (name !== undefined)
            event.accepted = key(name);
    }

    // The windows of the icon changed (one closed, another entered): the
    // rows are no longer those of that icon.
    readonly property bool lost: open && (!origin || origin.key !== originKey)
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

    // Row `index` in view (the keyboard).
    function showRow(index: int) {
        const top = headH + index * rowH;
        const bottom = top + rowH;
        let target = flick.contentY;
        if (top < target)
            target = top;
        else if (bottom > target + flick.height)
            target = bottom - flick.height;
        if (target === flick.contentY)
            return;
        wheel.spring.jump(flick.contentY);
        wheel.spring.to = Math.max(0, Math.min(target, flick.contentHeight - flick.height));
    }

    Spring {
        id: reveal
        objectName: "windows.menu"
        token: root.open ? Motion.smooth : Motion.smoothExit
        to: root.open ? 1 : 0
        fade: true
    }
    Spring {
        id: widthSpring
        objectName: "windows.menu.ancho"
        token: Motion.smooth
        to: root.targetW
    }
    Spring {
        id: heightSpring
        objectName: "windows.menu.alto"
        token: Motion.smooth
        to: root.targetH
    }

    Item {
        id: panel

        x: root.targetX
        y: root.targetY
        width: widthSpring.value
        height: heightSpring.value
        opacity: Math.max(0, Math.min(1, root.progress))
        enabled: root.open
        visible: opacity > 0

        // Grows from the center of the icon and starts shifted towards it.
        transform: [
            Scale {
                origin.x: root.anchorRect.x + root.anchorRect.width / 2 - panel.x
                origin.y: 0
                xScale: Motion.scaleAt(root.progress)
                yScale: xScale
            },
            Translate {
                y: -Motion.offsetAt(root.progress)
            }
        ]

        // The wheel over the menu does not reach the pill volume.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            onWheel: wheel => wheel.accepted = true
        }

        Surface {
            anchors.fill: parent
            material: Theme.material.thick
            radius: Theme.radius.md
            outline: Theme.outline
            sheen: Theme.sheen
            solid: root.solid
        }

        Flickable {
            id: flick

            x: root.padding
            y: root.padding
            width: panel.width - root.padding * 2
            height: Math.max(0, panel.height - root.padding * 2)
            contentWidth: width
            contentHeight: column.height
            interactive: contentHeight > height + 1
            clip: true
            boundsBehavior: Flickable.DragOverBounds

            WheelScroll {
                id: wheel
                flickable: flick
            }

            Column {
                id: column

                width: flick.width

                Item {
                    id: head

                    readonly property real naturalW: Theme.space.sm * 2 + Math.ceil(headText.implicitWidth)

                    visible: root.headH > 0
                    width: column.width
                    height: root.headH

                    onNaturalWChanged: Qt.callLater(root.measure)

                    Text {
                        id: headText

                        x: Theme.space.sm
                        width: parent.width - Theme.space.sm * 2
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.header
                        font: Theme.type.label
                        color: Theme.textMuted
                        renderType: Theme.textRenderType
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                }

                Repeater {
                    id: rows

                    model: root.entries
                    onCountChanged: Qt.callLater(root.measure)

                    Item {
                        id: row

                        required property int index
                        readonly property bool lit: root.current === index
                        readonly property real naturalW: Theme.space.sm * 2 + Math.ceil(text.implicitWidth)

                        width: column.width
                        height: root.rowH

                        onNaturalWChanged: Qt.callLater(root.measure)

                        Spring {
                            id: lightSpring
                            token: row.lit ? Motion.snappy : Motion.hoverLeave
                            to: row.lit ? 1 : 0
                            fade: true
                        }
                        Spring {
                            id: pressSpring
                            token: area.pressed ? Motion.snappy : Motion.snappyExit
                            to: area.pressed ? 1 : 0
                            fade: true
                        }

                        Item {
                            anchors.fill: parent
                            scale: Motion.pressAt(pressSpring.value)

                            Rectangle {
                                anchors.fill: parent
                                radius: Theme.radius.sm
                                color: Theme.hoverTint
                                opacity: lightSpring.value
                            }
                            Rectangle {
                                anchors.fill: parent
                                radius: Theme.radius.sm
                                color: Theme.pressTint
                                opacity: pressSpring.value
                            }
                            Text {
                                id: text

                                x: Theme.space.sm
                                width: parent.width - Theme.space.sm * 2
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.label(row.index)
                                font: Theme.type.body
                                color: Theme.text
                                renderType: Theme.textRenderType
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }
                        }

                        // Left button only: the right one opens the menu,
                        // and a second right click kills nothing.
                        MouseArea {
                            id: area

                            anchors.fill: parent
                            hoverEnabled: true
                            onEntered: root.current = row.index
                            onExited: {
                                if (root.current === row.index)
                                    root.current = -1;
                            }
                            onClicked: root.activate(row.index)
                        }
                    }
                }
            }
        }
    }

    // The width asked by the title and the rows.
    function measure() {
        let w = root.headH > 0 ? head.naturalW : 0;
        for (let i = 0; i < rows.count; i++) {
            const item = rows.itemAt(i);
            if (item)
                w = Math.max(w, item.naturalW);
        }
        naturalW = w + padding * 2;
    }

    // --- Spam test (debug/Checklist) --------------------------------------

    readonly property string spamName: "windows.menu"
    property int spamLeft: 0
    readonly property bool spamQuiet: !open && !busy
    property real maxStep: 0
    // Where the spam takes the zone from: the first with windows of its
    // pill (set by BarA), or null if there is none.
    property var spamSource: null
    property var spamTarget: null

    // Opens and closes the menu of the first icon `perSecond` times per
    // second for `seconds`. Ends nothing.
    function spamTest(perSecond: real, seconds: real): string {
        spamTarget = spamSource ? spamSource() : null;
        if (!spamTarget)
            return "no windows on this pill's workspaces"; // i18n: no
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
            root.toggle(root.spamTarget.anchor, root.spamTarget.entries);
            root.spamLeft -= 1;
            if (root.spamLeft <= 0) {
                stop();
                root.close();
            }
        }
    }
    // The biggest jump from one frame to the next, to see if it breaks.
    FrameAnimation {
        property real last: 0
        running: root.spamLeft > 0 || root.busy
        onTriggered: {
            root.maxStep = Math.max(root.maxStep, Math.abs(root.progress - last));
            last = root.progress;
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
        return `${entries.length} rows ${targetW}x${targetH} at ${targetX},${targetY} ${header !== "" ? `title=${JSON.stringify(header)} (${Math.ceil(headText.implicitWidth)} px in ${Math.floor(headText.width)}) ` : ""}[${current >= 0 ? label(current) : "-"}] ${entries.map(e => e.address).join(",")}`; // i18n: no
    }
}
