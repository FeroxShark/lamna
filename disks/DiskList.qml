import QtQuick
import qs.motion
import qs.theme
import qs.ui

// A column of disks (DiskCard). The cards mirror `disks` in a ListModel, with a
// spring per card (and presence): a pendrive plugged in comes in with a fade at
// the top and shifts the others; one that is pulled out leaves with a fade.
// Never a jump.
//
// With `animated` false (the window closed) the mirror is laid out without
// animating: when opening, everything is already in place. What does not fit
// in the height is scrolled with the wheel.
Flickable {
    id: root

    property var disks: []
    property bool animated: false
    property real cardRadius: Theme.radius.sm
    // The height of all the cards, whether they fit or not.
    property real fullHeight: 0

    contentWidth: width
    contentHeight: fullHeight
    boundsBehavior: Flickable.StopAtBounds
    interactive: false
    clip: true

    onDisksChanged: sync()
    onAnimatedChanged: {
        if (!animated)
            sync();
    }
    Component.onCompleted: sync()

    WheelScroll {
        flickable: root
    }

    ListModel {
        id: rows
    }

    // The same device plugged in again is the same card, even if the kernel
    // changed its letter (sdc → sdd).
    function keyOf(disk: var): string {
        return `${disk.name}|${disk.size}|${disk.connection}`;
    }
    function rowIndex(key: string): int {
        for (let i = 0; i < rows.count; i++) {
            if (rows.get(i).key === key)
                return i;
        }
        return -1;
    }
    function drop(key: string) {
        const i = rowIndex(key);
        if (i >= 0 && !rows.get(i).alive)
            rows.remove(i);
    }

    function sync() {
        const seen = new Set();
        let y = 0;
        for (const d of disks) {
            // Two identical devices (same model and size) do not share a card.
            let key = keyOf(d);
            while (seen.has(key))
                key += "'";
            seen.add(key);
            const json = JSON.stringify(d);
            const h = Disks.cardHeight(d);
            const i = rowIndex(key);
            if (i >= 0)
                rows.set(i, { key: key, json: json, alive: true, cardH: h, targetY: y });
            else
                rows.append({ key: key, json: json, alive: true, cardH: h, targetY: y });
            y += h + Disks.cardGap;
        }
        for (let i = rows.count - 1; i >= 0; i--) {
            if (seen.has(rows.get(i).key))
                continue;
            if (animated)
                rows.setProperty(i, "alive", false);
            else
                rows.remove(i);
        }
        fullHeight = Math.max(0, y - Disks.cardGap);
    }

    Repeater {
        model: rows

        Item {
            id: row

            required property string key
            required property string json
            required property bool alive
            required property real cardH
            required property real targetY

            width: root.width
            height: cardH
            y: ry.running ? ry.value : Math.round(ry.value)
            opacity: presence.value
            scale: Motion.scaleAt(Math.max(0, Math.min(1, presence.value)))
            visible: opacity > 0

            onTargetYChanged: {
                if (!root.animated)
                    ry.jump(targetY);
            }
            Component.onCompleted: {
                if (root.animated)
                    presence.jump(0);
            }

            Spring {
                id: ry
                token: Motion.smooth
                to: row.targetY
                precision: 0.5
            }
            Spring {
                id: presence
                token: row.alive ? Motion.snappy : Motion.snappyExit
                to: row.alive ? 1 : 0
                fade: true
                onSettled: {
                    if (!row.alive)
                        Qt.callLater(root.drop, row.key);
                }
            }

            DiskCard {
                anchors.fill: parent
                radius: root.cardRadius
                disk: JSON.parse(row.json)
            }
        }
    }
}
