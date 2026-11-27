pragma Singleton

import QtQuick
import Quickshell
import qs.theme
import qs.services as Services

// State of the Disks window (Ferox's request 2026-10-11, shape chosen on
// 2026-10-12: a small window like the mixer's). The view is DisksWindow, a
// normal window titled "Disks" that stays open until Ferox closes it; the IPC
// is in DisksIpc.
//
//     Disks.toggle() / show() / hide()
//
// For looking only: which disks and pendrives are on this PC and on the server,
// with their partitions and how full they are. It doesn't mount, eject or write.
// The data comes from services/Disks.qml; there are no commands here.
Singleton {
    id: root

    property bool open: false
    // The view sets it: the window has keyboard focus.
    property bool focused: false

    // Sizes: columns (this PC and, if any, the server) at the mixer's width.
    readonly property int pad: Theme.space.lg
    readonly property int gap: Theme.space.lg
    readonly property int colW: Theme.space.xxl * 13
    readonly property int titleH: Theme.hitTarget + Theme.space.sm
    readonly property int cardPad: Theme.space.md
    readonly property int cardGap: Theme.space.sm
    // The header of a disk (name and data line), the notice for one that does
    // not respond or is empty, and each partition (two lines).
    readonly property int headH: Theme.hitTarget + Theme.space.sm
    readonly property int noteH: Theme.space.xl
    readonly property int partH: Theme.hitTarget + Theme.space.xs
    // Cap on the lists' height: what does not fit is scrolled with the wheel.
    readonly property int listMin: Theme.space.xxl * 8
    readonly property int listMax: Theme.space.xxl * 21

    // For `status`.
    property int opens: 0
    property int focuses: 0

    // show() with the window already open focuses it (DisksWindow) instead of
    // opening another. toggle() closes only if it was already focused.
    signal focusRequested

    function show() {
        // Opening (or asking again) rereads everything: what is in use does not
        // announce itself, and the server, besides here and with the button,
        // rereads itself while the window is in view (Services.Disks.watching).
        Services.Disks.refresh();
        if (open) {
            focuses += 1;
            focusRequested();
            return;
        }
        opens += 1;
        open = true;
    }
    function hide() {
        open = false;
    }
    function toggle() {
        if (open && focused)
            hide();
        else
            show();
    }

    function cardHeight(disk: var): int {
        const parts = disk.partitions.length;
        return cardPad * 2 + headH + (disk.state !== "ok" ? noteH : 0) + parts * partH;
    }
    function listHeight(disks: var): int {
        let h = 0;
        for (const d of disks)
            h += cardHeight(d) + cardGap;
        return Math.max(0, h - cardGap);
    }

    function describe(): string {
        return `disks=${open ? "on" : "off"} focused=${focused} opens=${opens} focuses=${focuses}`;
    }
}
