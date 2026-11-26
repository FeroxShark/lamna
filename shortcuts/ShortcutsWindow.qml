pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.settings
import qs.i18n
import qs.bar
import qs.motion
import qs.theme
import qs.ui

// The shortcut sheet on a monitor: a centered layer (namespace
// atajos-shell, outside the glass rule ^shell-.*$ on purpose: no
// blur, like the clipboard, because it's a text list and has to
// be readable over any background, hence the opaque glass), mapped from
// startup, transparent and with no input until Shortcuts opens here
// (Shortcuts.screenName).
//
// It fades in and out with a linear Motion.quickFade, with no scale or
// offset (like the clipboard). Interrupted halfway, it continues from
// where it is, at the same speed.
//
// Up top: the search field (filters live, highlights what matches), and
// how many shortcuts there are (or how many match). Below, a dense grid by
// category (header and cards, ShortcutCard): each shortcut is a card
// compact, with the action's icon, the short name and the keys as
// chips. All of them fit without scrolling on a 1440p monitor (on a smaller one, the
// wheel moves the grid). The long description shows as a tooltip when the
// mouse passes over it. It's read-only: no selection or action when picked.
//
// The panel's height comes from the whole list (not from what matches), so it
// doesn't move while typing: what doesn't match disappears and the rest moves up.
//
// Keyboard (OnDemand only while open; HyprlandFocusGrab gives the focus):
// typing filters, ↑ ↓ and Page Up / Page Down move the grid if it doesn't fit, Esc
// closes. Clicking outside closes it.
PanelWindow {
    id: win

    readonly property bool here: Shortcuts.screenName === screen.name
    readonly property bool on: Shortcuts.open && here

    readonly property int pad: Theme.space.lg
    readonly property int gap: Theme.space.sm
    readonly property int cardH: 56
    readonly property int minCardW: 240
    readonly property int catH: 38
    readonly property int searchH: Theme.hitTarget + Theme.space.sm
    readonly property int headerH: searchH + pad * 2
    readonly property int panelW: Math.min(1560, screen.width - Theme.space.xxl * 2)
    readonly property int cols: Math.max(1, Math.floor((panelW - pad * 2 + gap) / (minCardW + gap)))
    readonly property int cardW: Math.floor((panelW - pad * 2 - gap * (cols - 1)) / cols)
    // Grid height with all the shortcuts (empty categories don't count).
    readonly property int fullGridH: {
        let h = 0;
        for (const c of Shortcuts.categories) {
            const n = Shortcuts.totals[c.id] ?? 0;
            if (n > 0)
                h += catH + Math.ceil(n / cols) * (cardH + gap) - gap + pad;
        }
        return h;
    }
    readonly property int panelH: Math.min(headerH + fullGridH, screen.height - Theme.space.xxl * 2 - Theme.shadowMargin * 2)

    // Entrance progress: 0 closed, 1 open. Linear fade.
    property real reveal: 0
    NumberAnimation {
        id: fader
        target: win
        property: "reveal"
        easing.type: Easing.Linear
    }
    onOnChanged: {
        fader.stop();
        fader.to = on ? 1 : 0;
        fader.duration = Math.round(Motion.quickFade * Math.abs(fader.to - reveal));
        fader.start();
        if (on) {
            list.contentY = 0;
            wheel.spring.jump(0);
            field.forceActiveFocus();
        }
    }

    // Searching changes what's there: the list goes back to the top.
    Connections {
        target: Shortcuts

        function onQueryChanged() {
            if (win.here) {
                list.contentY = 0;
                wheel.spring.jump(0);
                tipTimer.stop();
                tipTimer.shown = false;
            }
        }
        function onScrolled(px: real) {
            if (win.on)
                win.scrollBy(px);
        }
    }

    // Move the list `px` (the keys and the IPC), with the same spring as the
    // wheel, adding up if it was still on its way.
    function scrollBy(px: real) {
        const spring = wheel.spring;
        const from = spring.running ? spring.to : list.contentY;
        if (!spring.running)
            spring.jump(list.contentY);
        spring.to = wheel.clamp(from + px);
    }

    Binding {
        target: Shortcuts
        property: "animating"
        value: fader.running || wheel.spring.running || emptyFade.running
        when: win.here
    }
    FrameAnimation {
        property real last: 0
        running: win.here && fader.running
        onTriggered: {
            Shortcuts.maxStep = Math.max(Shortcuts.maxStep, Math.abs(win.reveal - last));
            last = win.reveal;
        }
    }

    Spring {
        id: emptyFade
        token: Motion.snappy
        to: Shortcuts.matches === 0 && Shortcuts.loaded ? 1 : 0
        fade: true
    }

    color: "transparent"
    mask: Region {
        item: win.on ? panel : null
    }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "atajos-shell"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: win.on ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    implicitWidth: panel.width + Theme.shadowMargin * 2
    implicitHeight: panel.height + Theme.shadowMargin * 2

    HyprlandFocusGrab {
        windows: [win]
        active: win.on
        onCleared: {
            if (win.on) {
                Shortcuts.outsideClicks += 1;
                Shortcuts.hide();
            }
        }
    }

    Surface {
        id: panel

        x: Theme.shadowMargin
        y: Theme.shadowMargin
        width: win.panelW
        height: win.panelH
        opacity: win.reveal
        visible: opacity > 0
        enabled: win.on
        material: Theme.material.opaque
        radius: Theme.radius.xl
        outline: Theme.outline
        sheen: Theme.sheen

        // --- Field and count --------------------------------------------------

        Rectangle {
            id: search

            x: win.pad
            y: win.pad
            width: parent.width - win.pad * 2
            height: win.searchH
            radius: Theme.radius.md
            color: Theme.card

            SymbolIcon {
                id: lens

                x: win.pad
                anchors.verticalCenter: parent.verticalCenter
                name: "search"
                size: 20
                color: Theme.textMuted
            }

            TextInput {
                id: field

                x: lens.x + lens.width + Theme.space.sm
                width: count.x - x - win.pad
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
                    if (Shortcuts.query !== text)
                        Shortcuts.query = text;
                }
                Connections {
                    target: Shortcuts

                    function onQueryChanged() {
                        if (field.text !== Shortcuts.query)
                            field.text = Shortcuts.query;
                    }
                }

                Keys.onPressed: event => {
                    switch (event.key) {
                    case Qt.Key_Down:
                        win.scrollBy(win.cardH + win.gap);
                        break;
                    case Qt.Key_Up:
                        win.scrollBy(-(win.cardH + win.gap));
                        break;
                    case Qt.Key_PageDown:
                        win.scrollBy(list.height - win.cardH);
                        break;
                    case Qt.Key_PageUp:
                        win.scrollBy(-(list.height - win.cardH));
                        break;
                    case Qt.Key_Escape:
                        Shortcuts.hide();
                        break;
                    default:
                        return;
                    }
                    event.accepted = true;
                }

                Text {
                    anchors.fill: parent
                    text: I18n.tr("Search a shortcut, key or action")
                    font: field.font
                    color: Theme.textMuted
                    renderType: Theme.textRenderType
                    elide: Text.ElideRight
                    visible: field.text === "" && !field.preeditText
                }
            }

            // "59 shortcuts", or "3 of 59" while filtering.
            Text {
                id: count

                x: parent.width - width - win.pad
                anchors.verticalCenter: parent.verticalCenter
                text: Shortcuts.query.trim() === "" ? I18n.trn("{n} shortcut", "{n} shortcuts", Shortcuts.entries.length) : I18n.tr("{n} of {total}", { n: Shortcuts.matches, total: Shortcuts.entries.length })
                font: Theme.type.label
                color: Theme.textDisabled
                renderType: Theme.textRenderType
                visible: Shortcuts.loaded
            }
        }

        // --- Grid ------------------------------------------------------------

        Flickable {
            id: list

            y: win.headerH
            x: win.pad
            width: parent.width - win.pad * 2
            height: parent.height - win.headerH
            contentWidth: width
            contentHeight: column.height + win.pad
            clip: true
            boundsBehavior: Flickable.DragOverBounds
            interactive: false

            WheelScroll {
                id: wheel

                flickable: list
            }

            Column {
                id: column

                width: list.width
                spacing: win.pad

                Repeater {
                    model: Shortcuts.categories

                    Column {
                        id: section

                        required property var modelData
                        readonly property int n: Shortcuts.counts[modelData.id] ?? 0

                        width: column.width
                        spacing: 0
                        visible: n > 0

                        // Header: symbol, name, and how many there are.
                        Item {
                            width: parent.width
                            height: win.catH

                            SymbolIcon {
                                id: catIcon

                                x: Theme.space.xs
                                anchors.verticalCenter: parent.verticalCenter
                                name: section.modelData.icon
                                size: 18
                                color: Theme.textMuted
                            }
                            Text {
                                id: catName

                                x: catIcon.x + catIcon.width + Theme.space.sm
                                anchors.verticalCenter: parent.verticalCenter
                                text: section.modelData.name
                                font: Theme.type.bodyStrong
                                color: Theme.textMuted
                                renderType: Theme.textRenderType
                            }
                            Text {
                                x: catName.x + catName.width + Theme.space.sm
                                anchors.verticalCenter: parent.verticalCenter
                                text: String(section.n)
                                font: Theme.type.caption
                                color: Theme.textDisabled
                                renderType: Theme.textRenderType
                            }
                        }

                        Grid {
                            columns: win.cols
                            spacing: win.gap

                            Repeater {
                                model: Shortcuts.entries.filter(e => e.cat === section.modelData.id)

                                ShortcutCard {
                                    required property var modelData

                                    entry: modelData
                                    width: win.cardW
                                    height: win.cardH
                                    onHoveredChanged: win.tipFor(this, hovered)
                                }
                            }
                        }
                    }
                }
            }
        }

        // No matches (outside the Flickable, where `parent` is the
        // content, not the view).
        Text {
            x: win.pad
            y: win.headerH + (list.height - height) / 2
            width: parent.width - win.pad * 2
            horizontalAlignment: Text.AlignHCenter
            text: I18n.tr("Nothing matches «{query}»", { query: Shortcuts.query })
            font: Theme.type.body
            color: Theme.textMuted
            renderType: Theme.textRenderType
            elide: Text.ElideRight
            opacity: emptyFade.value
            visible: opacity > 0
        }

        // --- Tooltip -----------------------------------------------------------
        // The long description of the card under the mouse, with a pause
        // so it doesn't show when just passing by. It goes in the panel (not in the
        // grid), so the Flickable doesn't clip it.

        Rectangle {
            id: tip

            property var card: null
            readonly property var entry: card ? card.entry : null
            readonly property bool wanted: card !== null && entry !== null && (entry.desc !== "" || entry.label !== entry.name)

            z: 10
            width: Math.min(300, tipText.implicitWidth + Theme.space.md * 2)
            height: tipText.implicitHeight + Theme.space.sm * 2
            radius: Theme.radius.sm
            color: Theme.mix(Theme.surface, "#ffffff", 0.1)
            border.width: 1
            border.color: Theme.divider
            opacity: tipTimer.shown && wanted ? 1 : 0
            visible: opacity > 0
            Behavior on opacity {
                NumberAnimation {
                    duration: 110
                }
            }

            Text {
                id: tipText

                x: Theme.space.md
                y: Theme.space.sm
                width: Math.min(300 - Theme.space.md * 2, implicitWidth)
                wrapMode: Text.WordWrap
                text: tip.card ? tip.card.tipHtml() : ""
                textFormat: Text.StyledText
                font: Theme.type.body
                color: Theme.text
                renderType: Theme.textRenderType
            }
        }
    }

    Timer {
        id: tipTimer

        property bool shown: false

        interval: 420
        onTriggered: shown = true
    }

    // A card comes under the mouse (or stops being under it).
    function tipFor(card: Item, on: bool) {
        if (!on) {
            if (tip.card === card) {
                tipTimer.stop();
                tipTimer.shown = false;
            }
            return;
        }
        tip.card = card;
        tipTimer.shown = false;
        tipTimer.restart();
        // With the new text already measured (width and height change).
        Qt.callLater(win.tipPlace);
    }
    // Below the card, or above it if there's no room below.
    function tipPlace() {
        if (!tip.card)
            return;
        const p = tip.card.mapToItem(panel, 0, 0);
        tip.x = Math.max(win.pad, Math.min(panel.width - win.pad - tip.width, p.x + Theme.space.sm));
        tip.y = p.y + tip.card.height + 4 + tip.height > panel.height ? p.y - tip.height - 4 : p.y + tip.card.height + 4;
    }
}
