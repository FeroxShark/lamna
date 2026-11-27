pragma ComponentBehavior: Bound

import QtQuick
import qs.debug
import qs.i18n
import qs.motion
import qs.theme
import qs.ui
import qs.services as Services
import qs.mixer

// Audio output picker (audio-diseno.md §2 A): a popup born from the volume
// slider of the revealed pill (right click) that grows downwards. One row per
// output: icon, trimmed name and a check on the active one. Clicking a row
// makes it the default output (services/Audio moves what is playing); the
// popup stays open, with the check on the new one.
//
// Only the pinned ones are shown; below, "+ others (N)" shows the other
// plugged ones. The pencil enters edit mode: all appear, and each row has a
// pin and an eye (hide); saved in ~/.config/shell/audio.json. A pinned one
// that is not plugged shows in gray and cannot be chosen.
//
// The rows mirror Services.Audio.entries in a ListModel, with one spring per
// row (y, presence): appearing, leaving or switching mode is a fade plus a
// shift, never a jump. The height goes by spring too.
//
// Closes with Esc, with a click outside (the pill's HyprlandFocusGrab, same
// as the launcher) or when the mouse leaves the pill and the popup for more
// than Motion.lingerMs. The window adds its rect to the input mask while open
// (`pickZone` of BarWindow).
//
//     OutputPicker { origin: right.slider }
Popup {
    id: root

    objectName: "outputs"
    edge: Qt.BottomEdge
    material: Theme.material.regular
    radius: Theme.radius.lg
    padding: Theme.space.sm
    gap: Theme.space.sm

    // Edit mode: all outputs, with pin and eye per row.
    property bool editing: false
    // The unpinned ones visible (the "+ others").
    property bool showOthers: false

    readonly property int rowH: Theme.hitTarget
    readonly property int pickerW: Theme.space.xxl * 8
    readonly property real rowRadius: Theme.innerRadius(radius, padding)
    readonly property int pad: Theme.space.sm
    readonly property int iconSize: Theme.space.xl
    // Visible rows, the "others" (plugged and unpinned) and the target height.
    property int shownCount: 0
    property int othersCount: 0
    readonly property bool footer: !editing && othersCount > 0
    property real contentHeight: rowH
    // The tallest it can be, so the window leaves room from startup
    // (header, all rows and the footer).
    readonly property real maxHeight: padding * 2 + rowH * (Services.Audio.entries.length + 3)
    readonly property bool busy: animating || heightSpring.running || rowsMoving > 0
    property int rowsMoving: 0

    // For `status` and the checklist (Debug.spamTargets).
    readonly property string spamName: "outputs"
    // Register in Debug.spamTargets (only that of the main one: the side
    // ones have theirs instantiated but never open it).
    property bool register: true
    property int spamLeft: 0
    property real maxStep: 0
    readonly property bool spamQuiet: !open && !busy
    property int opens: 0
    property int picks: 0
    property int outsideClicks: 0

    focus: true

    onOpenChanged: {
        if (open) {
            opens += 1;
            forceActiveFocus();
        } else {
            // What was switched in mode goes back on close, already invisible.
            resetSoon.restart();
        }
    }
    Timer {
        id: resetSoon
        interval: Motion.lingerMs
        onTriggered: {
            if (root.open)
                return;
            root.editing = false;
            root.showOthers = false;
        }
    }

    Keys.onPressed: event => {
        if (event.key !== Qt.Key_Escape)
            return;
        root.open = false;
        event.accepted = true;
    }

    // Choosing does not close: Ferox is often testing which speaker is which
    // (2026-10-07). The check travels to the new one and the popup stays
    // open until Esc, a click outside or the mouse leaving
    // (BarWindow.pickLeft).
    function pick(name: string) {
        picks += 1;
        Services.Audio.setDefault(name);
    }

    // --- Mirror of the outputs
    // -------------------------------------------------

    ListModel {
        id: rows
    }

    function rowIndex(name: string): int {
        for (let i = 0; i < rows.count; i++) {
            if (rows.get(i).name === name)
                return i;
        }
        return -1;
    }
    function keyOf(label: string, name: string): string {
        return (label + " " + name).toLowerCase();
    }

    function sync() {
        const list = Services.Audio.entries;
        const seen = new Set();
        for (const e of list) {
            seen.add(e.name);
            const i = rowIndex(e.name);
            const data = { name: e.name, label: e.label, icon: e.icon, live: e.live, pinned: e.pinned, hidden: e.hidden, active: e.active, alive: true };
            if (i >= 0) {
                rows.set(i, data);
                continue;
            }
            // Enters in its place of the alphabetical order.
            const key = keyOf(e.label, e.name);
            let pos = rows.count;
            for (let k = 0; k < rows.count; k++) {
                if (keyOf(rows.get(k).label, rows.get(k).name) > key) {
                    pos = k;
                    break;
                }
            }
            data.shownRow = false;
            data.targetY = rowH;
            rows.insert(pos, data);
        }
        for (let i = 0; i < rows.count; i++) {
            if (!seen.has(rows.get(i).name))
                rows.setProperty(i, "alive", false);
        }
        layout();
    }

    function visibleRow(r: var): bool {
        if (!r.alive)
            return false;
        if (editing)
            return true;
        if (r.hidden)
            return false;
        return r.pinned || (showOthers && r.live);
    }

    function layout() {
        let y = rowH;
        let n = 0;
        let others = 0;
        for (let i = 0; i < rows.count; i++) {
            const r = rows.get(i);
            const show = visibleRow(r);
            rows.setProperty(i, "shownRow", show);
            if (show) {
                rows.setProperty(i, "targetY", y);
                y += rowH;
                n += 1;
            }
            if (r.alive && r.live && !r.pinned && !r.hidden)
                others += 1;
        }
        shownCount = n;
        othersCount = others;
        contentHeight = y + (!editing && others > 0 ? rowH : 0) + rowH; // + the mixer row
    }

    // The fade out finished: the row really goes away.
    function drop(name: string) {
        const i = rowIndex(name);
        if (i >= 0 && !rows.get(i).alive)
            rows.remove(i);
    }

    Component.onCompleted: {
        sync();
        if (register)
            Debug.register(root);
    }
    Component.onDestruction: Debug.unregister(root)
    Connections {
        target: Services.Audio
        function onEntriesChanged() {
            root.sync();
        }
    }
    onEditingChanged: layout()
    onShowOthersChanged: layout()

    Spring {
        id: heightSpring
        objectName: "outputs.height"
        token: Motion.smooth
        to: root.contentHeight
    }
    Spring {
        id: editFade
        token: Motion.snappy
        to: root.editing ? 1 : 0
        fade: true
    }

    // --- Spam test
    // ---------------------------------------------------------------

    function spamTest(perSecond: real, seconds: real) {
        maxStep = 0;
        spamLeft = Math.round(perSecond * seconds);
        spammer.interval = Math.round(1000 / perSecond);
        spammer.restart();
    }
    Timer {
        id: spammer
        repeat: true
        onTriggered: {
            root.open = !root.open;
            root.spamLeft -= 1;
            if (root.spamLeft > 0)
                return;
            stop();
            root.open = false;
        }
    }
    FrameAnimation {
        property real last: 0
        running: root.animating
        onTriggered: {
            root.maxStep = Math.max(root.maxStep, Math.abs(root.progress - last));
            last = root.progress;
        }
    }

    function describe(): string {
        return `picker=${open ? "on" : "off"} editing=${editing} others=${othersCount} showOthers=${showOthers} rows=${shownCount} height=${contentHeight.toFixed(0)} animating=${busy} maxStep=${maxStep.toFixed(4)} spam=${spamLeft} opens=${opens} picks=${picks} outsideClicks=${outsideClicks}`;
    }

    // --- Content
    // -----------------------------------------------------------------

    Item {
        id: content

        width: root.pickerW
        height: heightSpring.value
        clip: true

        // Header: the title and the pencil.
        Text {
            x: root.pad
            height: root.rowH
            verticalAlignment: Text.AlignVCenter
            text: I18n.tr("Output")
            font: Theme.type.label
            color: Theme.textMuted
            renderType: Theme.textRenderType
        }
        IconButton {
            x: content.width - width
            y: 0
            icon: "pencil"
            objectName: "outputs.edit"
            checked: root.editing
            onClicked: root.editing = !root.editing
        }

        Repeater {
            model: rows

            Item {
                id: row

                required property int index
                required property string name
                required property string label
                required property string icon
                required property bool live
                required property bool pinned
                required property bool hidden
                required property bool active
                required property bool alive
                required property bool shownRow
                required property real targetY

                // Choosable: plugged and outside edit mode.
                readonly property bool choosable: row.live && !root.editing

                x: 0
                y: ry.running ? ry.value : Math.round(ry.value)
                width: content.width
                height: root.rowH
                opacity: presence.value
                enabled: shownRow
                visible: opacity > 0

                Component.onCompleted: presence.jump(0)

                Spring {
                    id: ry
                    objectName: "outputs.row"
                    token: Motion.smooth
                    to: row.targetY
                    onRunningChanged: root.rowsMoving += running ? 1 : -1
                }
                Spring {
                    id: presence
                    token: row.shownRow ? Motion.snappy : Motion.snappyExit
                    to: row.shownRow ? 1 : 0
                    fade: true
                    onSettled: {
                        if (!row.alive)
                            Qt.callLater(root.drop, row.name);
                    }
                }
                Spring {
                    id: check
                    token: Motion.snappy
                    to: row.active && !root.editing ? 1 : 0
                    fade: true
                }
                Spring {
                    id: tone
                    token: Motion.snappy
                    to: row.live ? 1 : 0
                    fade: true
                }

                Pressable {
                    anchors.fill: parent
                    objectName: "output." + row.label
                    radius: root.rowRadius
                    padding: 0
                    enabled: row.shownRow && (row.choosable || root.editing)
                    onClicked: {
                        if (root.editing)
                            Services.Audio.togglePinned(row.name);
                        else if (row.live)
                            root.pick(row.name);
                    }

                    Item {
                        anchors.fill: parent

                        // The two tones of icon and text crossfade: gray if
                        // not plugged.
                        Icon {
                            x: root.pad + Math.round((root.iconSize - width) / 2)
                            y: Math.round((parent.height - height) / 2)
                            name: row.icon
                            color: Theme.textDisabled
                            opacity: 1 - tone.value
                        }
                        Icon {
                            x: root.pad + Math.round((root.iconSize - width) / 2)
                            y: Math.round((parent.height - height) / 2)
                            name: row.icon
                            opacity: tone.value
                        }
                        Text {
                            id: labelText

                            x: root.pad + root.iconSize + root.pad
                            y: Math.round((parent.height - height) / 2)
                            width: Math.max(0, tools.x - x - root.pad)
                            text: row.label
                            font: Theme.type.body
                            color: Theme.textDisabled
                            opacity: 1 - tone.value
                            renderType: Theme.textRenderType
                            elide: Text.ElideRight
                        }
                        Text {
                            x: labelText.x
                            y: labelText.y
                            width: labelText.width
                            text: row.label
                            font: Theme.type.body
                            color: Theme.text
                            opacity: tone.value
                            renderType: Theme.textRenderType
                            elide: Text.ElideRight
                        }
                        // The check of the active one.
                        Icon {
                            x: parent.width - root.pad - width
                            y: Math.round((parent.height - height) / 2)
                            name: "check"
                            color: Theme.accent
                            opacity: check.value
                            scale: Motion.scaleAt(check.value)
                        }
                        // Pin and eye, only in edit mode.
                        Row {
                            id: tools

                            x: parent.width - (root.editing ? width : Theme.space.lg + root.pad)
                            y: Math.round((parent.height - height) / 2)
                            opacity: editFade.value
                            enabled: root.editing && row.shownRow
                            visible: opacity > 0

                            IconButton {
                                icon: "pin"
                                objectName: "outputs.pin"
                                checked: row.pinned
                                onClicked: Services.Audio.togglePinned(row.name)
                            }
                            IconButton {
                                icon: row.hidden ? "eyeOff" : "eye"
                                objectName: "outputs.hide"
                                onClicked: Services.Audio.toggleHidden(row.name)
                            }
                        }
                    }
                }
            }
        }

        // The footer: "+ others (N)" shows the unpinned ones; again hides
        // them.
        Pressable {
            id: footerRow

            objectName: "outputs.others"
            x: 0
            y: fy.running ? fy.value : Math.round(fy.value)
            width: content.width
            height: root.rowH
            radius: root.rowRadius
            padding: 0
            opacity: footerFade.value
            enabled: root.footer && root.open
            visible: opacity > 0
            onClicked: root.showOthers = !root.showOthers

            Spring {
                id: fy
                token: Motion.smooth
                to: root.rowH * (root.shownCount + 1)
            }
            Spring {
                id: footerFade
                token: root.footer ? Motion.snappy : Motion.snappyExit
                to: root.footer ? 1 : 0
                fade: true
            }

            Text {
                x: root.pad + root.iconSize + root.pad
                y: Math.round((parent.height - height) / 2)
                text: root.showOthers ? I18n.tr("− less") : I18n.tr("+ {n} more", { n: root.othersCount })
                font: Theme.type.body
                color: Theme.textMuted
                renderType: Theme.textRenderType
            }
        }

        // Last row: opens the mixer (`mixer/`) on the monitor it belongs to
        // and closes the picker.
        Pressable {
            id: mixerRow

            objectName: "outputs.mixer"
            x: 0
            y: my.running ? my.value : Math.round(my.value)
            width: content.width
            height: root.rowH
            radius: root.rowRadius
            padding: 0
            enabled: root.open
            onClicked: {
                Mixer.show();
                root.open = false;
            }

            Spring {
                id: my
                token: Motion.smooth
                to: root.rowH * (root.shownCount + 1) + (root.footer ? root.rowH : 0)
            }

            Text {
                x: root.pad + root.iconSize + root.pad
                y: Math.round((parent.height - height) / 2)
                text: I18n.tr("Mixer…")
                font: Theme.type.body
                color: Theme.textMuted
                renderType: Theme.textRenderType
            }
        }
    }
}
