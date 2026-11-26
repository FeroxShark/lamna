import QtQuick
import qs.i18n
import qs.motion
import qs.theme

// The launcher view: search field on top (at the height of the pill, which is
// what transforms) and the results list below. It has no glass of its own: the
// pill of mockup A draws it, growing to the size of this. It lives inside an
// item clipped to the glass, so the glass reveals it gradually.
//
// The height follows the number of visible rows with a spring: typing makes the
// list grow or shrink, never jump. `maxHeight` is what the window has to leave
// for it.
//
// Scroll: the list shows Launcher.visibleRows rows starting at Launcher.offset
// (in rows). A spring takes that target to pixels and the rows are recycled:
// there is one more than visible, and each slot shows the result whose index is
// due to it (index ≡ slot, modulo slots), so when scrolling by a row only the one
// that left at the top changes content and re-enters at the bottom, out of view.
// The wheel and the touchpad move the target; the arrows move the list just
// enough to keep the selection visible.
Item {
    id: root

    // Height of the field row: the pill's height at rest.
    property real fieldHeight: Theme.hitTarget
    // Radius of the glass that contains it; the rows are concentric.
    property real radius: Theme.radius.xl
    readonly property int pad: Theme.space.sm
    readonly property int rowHeight: Theme.hitTarget + Theme.space.sm
    readonly property real rowRadius: Theme.innerRadius(radius, pad)
    readonly property int iconSize: Theme.space.xl
    // Where a row's text starts (after the icon column): the field aligns to
    // that, and gets some room away from the radius.
    readonly property int textX: pad * 2 + iconSize + pad
    readonly property int slots: Launcher.visibleRows + 1
    readonly property real maxHeight: fieldHeight + Launcher.visibleRows * rowHeight + pad

    readonly property int rows: Launcher.results.length
    readonly property int shownRows: Math.min(rows, Launcher.visibleRows)
    readonly property bool animating: listH.running || selY.running || selFade.running || scroll.running || rowsAnimating
    property bool rowsAnimating: false

    implicitHeight: fieldHeight + Math.max(0, listH.value)

    // Opening on this pill focuses the field (the power menu, in the same
    // window, requests it too when its turn comes).
    onEnabledChanged: {
        if (enabled)
            field.forceActiveFocus();
    }

    Spring {
        id: listH
        objectName: "launcher.lista"
        token: Motion.smooth
        to: root.rows > 0 ? root.shownRows * root.rowHeight + root.pad : 0
    }
    // List scroll offset, in pixels.
    Spring {
        id: scroll
        objectName: "launcher.scroll"
        token: Motion.snappy
        to: Launcher.offset * root.rowHeight
    }
    // The selection travels between rows (in list space, without subtracting
    // the scroll: that happens at draw time, so they stay in sync).
    Spring {
        id: selY
        objectName: "launcher.selection"
        token: Motion.snappy
        to: Launcher.selected * root.rowHeight
    }
    Spring {
        id: selFade
        token: Motion.snappy
        to: root.rows > 0 ? 1 : 0
        fade: true
    }

    // The wheel and the touchpad over the panel scroll the list. (The volume
    // wheel of the window is off while the launcher has the keyboard.)
    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            if (event.pixelDelta.y !== 0)
                Launcher.scrollBy(-event.pixelDelta.y / root.rowHeight);
            else
                Launcher.wheel(event.angleDelta.y / 120);
        }
    }

    // Search field. The text goes to Launcher.query and comes back from there
    // (the IPC also writes it).
    Item {
        id: fieldRow

        width: parent.width
        height: root.fieldHeight

        TextInput {
            id: field

            x: root.textX
            width: parent.width - x - root.textX
            anchors.verticalCenter: parent.verticalCenter
            font: Theme.type.title
            color: Theme.text
            renderType: Theme.textRenderType
            selectByMouse: true
            selectionColor: Theme.accent
            selectedTextColor: Theme.accentText
            cursorVisible: true
            focus: true
            clip: true

            onTextChanged: {
                if (Launcher.query !== text)
                    Launcher.query = text;
            }
            Connections {
                target: Launcher

                function onQueryChanged() {
                    if (field.text !== Launcher.query)
                        field.text = Launcher.query;
                }
            }

            Keys.onPressed: event => {
                switch (event.key) {
                case Qt.Key_Down:
                case Qt.Key_Tab:
                    Launcher.down();
                    break;
                case Qt.Key_Up:
                case Qt.Key_Backtab:
                    Launcher.up();
                    break;
                case Qt.Key_Return:
                case Qt.Key_Enter:
                    Launcher.activate(-1);
                    break;
                case Qt.Key_Escape:
                    Launcher.hide();
                    break;
                default:
                    return;
                }
                event.accepted = true;
            }

            Text {
                anchors.fill: parent
                text: I18n.tr("Search for an app")
                font: field.font
                color: Theme.textMuted
                renderType: Theme.textRenderType
                visible: field.text === "" && !field.preeditText
            }
        }
    }

    // The list, clipped to the visible rows: what scrolls away disappears under
    // the field or at the bottom, and the bottom pad stays empty (no row peeks
    // out halfway).
    Item {
        id: list

        y: root.fieldHeight
        width: parent.width
        height: Math.max(0, listH.value - root.pad)
        clip: true

        // The chosen row: hover + press stacked, like a pressed Pressable.
        Item {
            readonly property real raw: selY.value - scroll.value

            x: root.pad
            y: selY.running || scroll.running ? raw : Math.round(raw)
            width: parent.width - root.pad * 2
            height: root.rowHeight
            opacity: selFade.value

            Rectangle {
                anchors.fill: parent
                radius: root.rowRadius
                color: Theme.hoverTint
            }
            Rectangle {
                anchors.fill: parent
                radius: root.rowRadius
                color: Theme.pressTint
            }
        }

        // First row to draw. Bounded to the list, so the spring's overshoot at
        // the ends doesn't change any slot's content.
        readonly property int base: Math.max(0, Math.min(Math.floor(scroll.value / root.rowHeight), root.rows - Launcher.visibleRows))

        Repeater {
            model: root.slots

            LauncherRow {
                id: row

                required property int modelData
                // The result of this slot: the first index >= base that falls in it.
                readonly property int at: list.base + (((row.modelData - list.base) % root.slots) + root.slots) % root.slots

                index: row.at
                app: Launcher.results[row.at] ?? null
                selected: Launcher.selected === row.at
                radius: root.rowRadius
                pad: root.pad
                iconSize: root.iconSize
                x: root.pad
                y: row.at * root.rowHeight - scroll.value
                width: root.width - root.pad * 2
                height: root.rowHeight
                onPicked: i => Launcher.activate(i)
                onAnimatingChanged: root._pollRows()
            }
        }
    }

    function _pollRows() {
        let any = false;
        for (const child of list.children)
            if (child.animating === true)
                any = true;
        rowsAnimating = any;
    }
}
