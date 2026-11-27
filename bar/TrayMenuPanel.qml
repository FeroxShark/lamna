pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.motion
import qs.theme
import qs.ui

// One level of the tray menu (TrayMenu): the app menu or one of its submenus,
// in glass. Rows come from `handle` (a QsMenuHandle: the `menu` of the tray
// item, or an entry with children) through QsMenuOpener, which while holding
// it tells the app it is open.
//
// Each row: the checkbox or radio mark (if some row of the level has one),
// the icon (if any brings one), the text and the submenu arrow. Disabled ones
// are faint and do not light up; separators are a line. There is a single lit
// row (`current`), the mouse's or the keyboard's.
//
// Born from `anchorRect` (the tray icon, or the parent row) on side `edge`,
// and if it does not fit on screen on that side it comes out on the other
// (`side`). Height and width follow the content by spring: rows arriving over
// D-Bus after opening enlarge it, they do not make it jump. What does not fit
// in height scrolls with the wheel.
//
// Built by TrayMenu: TrayMenuPanel { handle: menu; open: true; anchorRect: r
// }
Item {
    id: root

    // The menu of this level, or null. Closed it keeps it until it finishes
    // leaving, so it leaves with what it showed.
    property var handle: null
    property bool open: false
    // What it is born from, in parent coordinates (TrayMenu, which covers the
    // window).
    property rect anchorRect
    // Qt.BottomEdge (the first level, below the icon), Qt.RightEdge or
    // Qt.LeftEdge (a submenu, beside its row).
    property int edge: Qt.BottomEdge
    // Gap with what opened it.
    property real gap: Theme.space.xs
    // How much of the gamer mode solid (0..1; ui/Surface).
    property real solid: 0
    // The lit row (-1 = none) and the one with its submenu open.
    property int current: -1
    property int expanded: -1
    // Choose the first enabled row as soon as they arrive (the submenu
    // opened with the keyboard: its rows arrive over D-Bus later).
    property bool selectFirst: false

    // Margin to the screen edges.
    readonly property real margin: Theme.space.sm
    readonly property real padding: Theme.space.xs
    readonly property real rowH: Theme.hitTarget - Theme.space.xs
    readonly property real separatorH: Theme.space.sm + 1
    readonly property real minW: Theme.space.xxl * 5
    readonly property real maxW: Theme.space.xxl * 11
    readonly property real symbolSize: Theme.space.lg + 2
    readonly property real iconSize: Theme.space.lg

    // What the level has: marks, icons or submenus (they reserve their place
    // in every row, so texts are aligned).
    property bool hasToggles: false
    property bool hasIcons: false
    property bool hasSubmenus: false
    property real naturalW: minW
    property real naturalH: padding * 2

    // Side it really came out on: the requested one or, if it does not fit,
    // the other.
    readonly property bool vertical: edge === Qt.BottomEdge
    readonly property int side: {
        if (vertical)
            return Qt.BottomEdge;
        const avail = parent?.width ?? 0;
        const right = anchorRect.x + anchorRect.width + gap + targetW <= avail - margin;
        const left = anchorRect.x - gap - targetW >= margin;
        if (edge === Qt.RightEdge)
            return right || !left ? Qt.RightEdge : Qt.LeftEdge;
        return left || !right ? Qt.LeftEdge : Qt.RightEdge;
    }

    // Final size (without springs): the content, up to what fits.
    readonly property real targetW: Math.ceil(Math.max(minW, Math.min(maxW, naturalW)))
    readonly property real maxH: Math.max(rowH + padding * 2, (parent?.height ?? 0) - Theme.shadowMargin - margin - (vertical ? y : margin))
    readonly property real targetH: Math.round(Math.min(naturalH, maxH))

    readonly property real progress: reveal.value
    readonly property bool animating: reveal.running || widthSpring.running || heightSpring.running
    readonly property int count: rows.count
    // The rows (QsMenuEntry), for the keyboard.
    readonly property var entries: opener.children?.values ?? []

    signal rowHovered(int index)
    signal rowLeft(int index)
    signal rowClicked(int index)
    // The list scrolled (wheel or dragging): open submenus would hang from a
    // row that is no longer there.
    signal scrolled()

    // Final position, pixel aligned; the entrance goes in `transform`.
    x: {
        const avail = parent?.width ?? 0;
        let p;
        if (vertical)
            p = anchorRect.x + anchorRect.width / 2 - targetW / 2;
        else if (side === Qt.RightEdge)
            p = anchorRect.x + anchorRect.width + gap;
        else
            p = anchorRect.x - gap - targetW;
        return Math.round(Math.max(margin, Math.min(p, avail - targetW - margin)));
    }
    y: {
        if (vertical)
            return Math.round(anchorRect.y + anchorRect.height + gap);
        // The first row at the height of the parent's; if it does not fit,
        // higher.
        const avail = parent?.height ?? 0;
        const p = anchorRect.y - padding;
        return Math.round(Math.max(margin, Math.min(p, avail - Theme.shadowMargin - margin - targetH)));
    }
    width: widthSpring.value
    height: heightSpring.value
    opacity: Math.max(0, Math.min(1, progress))
    enabled: open
    visible: opacity > 0

    // Grows from the center of the icon, or from the edge of the parent row,
    // and starts shifted towards it.
    readonly property real _originX: vertical ? anchorRect.x + anchorRect.width / 2 - x : side === Qt.RightEdge ? 0 : width
    readonly property real _originY: vertical ? 0 : anchorRect.y + anchorRect.height / 2 - y
    transform: [
        Scale {
            origin.x: root._originX
            origin.y: root._originY
            xScale: Motion.scaleAt(root.progress)
            yScale: xScale
        },
        Translate {
            x: root.vertical ? 0 : (root.side === Qt.RightEdge ? -1 : 1) * Motion.offsetAt(root.progress)
            y: root.vertical ? -Motion.offsetAt(root.progress) : 0
        }
    ]

    // The first, like the other pill popups; submenus, shorter.
    Spring {
        id: reveal
        objectName: `tray.menu.${root.edge === Qt.BottomEdge ? "root" : "sub"}`
        token: root.open ? (root.vertical ? Motion.smooth : Motion.snappy) : (root.vertical ? Motion.smoothExit : Motion.snappyExit)
        to: root.open ? 1 : 0
        fade: true
        onSettled: {
            if (!root.open)
                root.handle = null;
        }
    }
    Spring {
        id: widthSpring
        token: Motion.smooth
        to: root.targetW
    }
    Spring {
        id: heightSpring
        token: Motion.smooth
        to: root.targetH
    }
    // Opens already with its size: it only grows with what arrives later.
    onOpenChanged: {
        if (open && reveal.value <= 0) {
            widthSpring.jump(targetW);
            heightSpring.jump(targetH);
            flick.contentY = 0;
        }
        if (!open) {
            current = -1;
            expanded = -1;
            selectFirst = false;
        }
    }
    onHandleChanged: {
        flick.contentY = 0;
        selectFirst = false;
    }

    QsMenuOpener {
        id: opener
        menu: root.handle
    }

    // Walks the rows: which columns are needed and the natural size.
    function measure() {
        let toggles = false, icons = false, subs = false, h = 0;
        for (let i = 0; i < rows.count; i++) {
            const row = rows.itemAt(i);
            if (!row)
                continue;
            const e = row.entry;
            if (!e.isSeparator) {
                toggles = toggles || e.buttonType !== QsMenuButtonType.None;
                icons = icons || e.icon !== "";
                subs = subs || e.hasChildren;
            }
            h += row.height;
        }
        hasToggles = toggles;
        hasIcons = icons;
        hasSubmenus = subs;
        let w = 0;
        for (let i = 0; i < rows.count; i++) {
            const row = rows.itemAt(i);
            if (row)
                w = Math.max(w, row.naturalW);
        }
        naturalW = w + padding * 2;
        naturalH = h + padding * 2;
    }
    function remeasure() {
        Qt.callLater(measure);
        if (selectFirst)
            Qt.callLater(pickFirst);
    }
    function pickFirst() {
        if (!selectFirst)
            return;
        for (let i = 0; i < entries.length; i++) {
            const e = entries[i];
            if (e && !e.isSeparator && e.enabled) {
                current = i;
                selectFirst = false;
                return;
            }
        }
    }
    onSelectFirstChanged: remeasure()

    // Row `index` in view (the keyboard), in panel coordinates.
    function showRow(index: int) {
        const row = rows.itemAt(index);
        if (!row)
            return;
        const top = row.y;
        const bottom = row.y + row.height;
        const view = flick.height;
        let target = flick.contentY;
        if (top < target)
            target = top;
        else if (bottom > target + view)
            target = bottom - view;
        if (target === flick.contentY)
            return;
        scroll.jump(flick.contentY);
        scroll.to = Math.max(0, Math.min(target, flick.contentHeight - view));
    }
    function rowRect(index: int): rect {
        const row = rows.itemAt(index);
        if (!row)
            return Qt.rect(x, y, width, rowH);
        const p = row.mapToItem(root.parent, 0, 0);
        return Qt.rect(x, p.y, targetW, row.height);
    }

    // The wheel, when the menu does not use it to scroll, does not reach the
    // pill volume either.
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

    Spring {
        id: scroll
        token: Motion.snappy
        onValueChanged: {
            if (running)
                flick.contentY = value;
        }
    }

    Flickable {
        id: flick

        x: root.padding
        y: root.padding
        width: root.width - root.padding * 2
        height: Math.max(0, root.height - root.padding * 2)
        contentWidth: width
        contentHeight: column.height
        interactive: contentHeight > height + 1
        clip: true
        boundsBehavior: Flickable.DragOverBounds
        onContentYChanged: {
            if (moving || wheel.spring.running)
                root.scrolled();
        }

        // The raw wheel, one notch = about three rows (with the Qt flick
        // it advanced very little).
        WheelScroll {
            id: wheel
            flickable: flick
        }

        Column {
            id: column

            width: flick.width

            Repeater {
                id: rows

                model: opener.children
                onCountChanged: root.remeasure()

                Item {
                    id: row

                    required property int index
                    required property QsMenuEntry modelData
                    readonly property QsMenuEntry entry: modelData
                    readonly property bool usable: !entry.isSeparator && entry.enabled
                    readonly property bool lit: root.current === index && usable
                    readonly property bool checked: entry.checkState !== Qt.Unchecked
                    readonly property real leftW: (root.hasToggles ? root.symbolSize + Theme.space.sm : 0) + (root.hasIcons ? root.iconSize + Theme.space.sm : 0)
                    readonly property real rightW: root.hasSubmenus ? root.symbolSize + Theme.space.xs : 0
                    readonly property real naturalW: entry.isSeparator ? 0 : Theme.space.sm * 2 + leftW + Math.ceil(label.implicitWidth) + (rightW > 0 ? Theme.space.md + rightW : 0)

                    width: column.width
                    height: entry.isSeparator ? root.separatorH : root.rowH

                    onNaturalWChanged: root.remeasure()
                    onHeightChanged: root.remeasure()
                    Component.onCompleted: root.remeasure()
                    Connections {
                        target: row.entry
                        function onIconChanged() { root.remeasure(); }
                        function onButtonTypeChanged() { root.remeasure(); }
                        function onHasChildrenChanged() { root.remeasure(); }
                        function onIsSeparatorChanged() { root.remeasure(); }
                    }

                    Spring {
                        id: lightSpring
                        token: row.lit || root.expanded === row.index ? Motion.snappy : Motion.hoverLeave
                        to: row.lit || (root.expanded === row.index && row.usable) ? 1 : 0
                        fade: true
                    }
                    Spring {
                        id: pressSpring
                        token: area.pressed ? Motion.snappy : Motion.snappyExit
                        to: area.pressed && row.usable ? 1 : 0
                        fade: true
                    }
                    Spring {
                        id: checkSpring
                        token: Motion.snappy
                        to: row.checked ? 1 : 0
                        fade: true
                    }

                    // Separator: a line with air.
                    Rectangle {
                        visible: row.entry.isSeparator
                        x: Theme.space.sm
                        width: parent.width - Theme.space.sm * 2
                        y: Math.round((parent.height - height) / 2)
                        height: 1
                        color: Theme.divider
                    }

                    Item {
                        anchors.fill: parent
                        visible: !row.entry.isSeparator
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

                        // The mark: checkbox or radio, on or off crossfading.
                        Item {
                            id: mark

                            readonly property bool radio: row.entry.buttonType === QsMenuButtonType.RadioButton
                            readonly property bool partial: row.entry.checkState === Qt.PartiallyChecked

                            visible: root.hasToggles && row.entry.buttonType !== QsMenuButtonType.None
                            x: Theme.space.sm
                            width: root.symbolSize
                            height: parent.height
                            opacity: row.entry.enabled ? 1 : Theme.mutedOpacity

                            Glyph {
                                name: mark.radio ? "radio_button_unchecked" : "check_box_outline_blank"
                                color: Theme.textMuted
                                opacity: 1 - Math.max(0, Math.min(1, checkSpring.value))
                            }
                            Glyph {
                                name: mark.radio ? "radio_button_checked" : mark.partial ? "indeterminate_check_box" : "check_box"
                                filled: !mark.radio
                                color: Theme.accent
                                opacity: Math.max(0, Math.min(1, checkSpring.value))
                            }
                        }

                        IconImage {
                            visible: root.hasIcons && row.entry.icon !== ""
                            x: Theme.space.sm + (root.hasToggles ? root.symbolSize + Theme.space.sm : 0)
                            anchors.verticalCenter: parent.verticalCenter
                            implicitSize: root.iconSize
                            asynchronous: true
                            source: row.entry.icon
                            opacity: row.entry.enabled ? 1 : Theme.mutedOpacity
                        }

                        Text {
                            id: label

                            x: Theme.space.sm + row.leftW
                            width: parent.width - x - Theme.space.sm - (row.rightW > 0 ? Theme.space.md + row.rightW : 0)
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.label(row.entry.text)
                            font: Theme.type.body
                            color: row.entry.enabled ? Theme.text : Theme.textDisabled
                            renderType: Theme.textRenderType
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }

                        Glyph {
                            visible: row.entry.hasChildren
                            x: parent.width - Theme.space.sm - width
                            name: "chevron_right"
                            color: row.entry.enabled ? Theme.textMuted : Theme.textDisabled
                        }
                    }

                    MouseArea {
                        id: area

                        anchors.fill: parent
                        enabled: !row.entry.isSeparator
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onEntered: root.rowHovered(row.index)
                        onExited: root.rowLeft(row.index)
                        onClicked: {
                            if (row.usable)
                                root.rowClicked(row.index);
                        }
                    }
                }
            }
        }
    }

    // DBusMenu text brings mnemonics ("_Quit"): the underscore goes away, a
    // double one stays as one.
    function label(text: string): string {
        return text.replace(/_(_?)/g, "$1");
    }

    // A Material Symbols Rounded glyph (Theme.symbolFamily), vertically
    // centered.
    component Glyph: Text {
        property string name
        property bool filled: false

        anchors.verticalCenter: parent.verticalCenter
        width: root.symbolSize
        horizontalAlignment: Text.AlignHCenter
        text: name
        renderType: Text.CurveRendering
        font.family: Theme.symbolFamily
        font.pixelSize: root.symbolSize
        font.variableAxes: ({
                "FILL": filled ? 1 : 0,
                "wght": 400,
                "opsz": 20
            })
    }
}
