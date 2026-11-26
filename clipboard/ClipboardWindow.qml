pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.i18n
import qs.bar
import qs.motion
import qs.theme
import qs.ui

// The clipboard view on one monitor: a centered layer (namespace
// portapapeles-shell, outside the glass rule ^shell-.*$ on purpose: no blur,
// like capture), mapped from startup, transparent and with no input until
// Clipboard opens here (Clipboard.screenName).
//
// Fades in and out with a linear fade of Motion.quickFade (150 ms), no scale
// or shift. Interrupted midway, it carries on from where it is at the same
// speed.
//
// At the top, the search field (filters live) and "Clear all", which asks for
// confirmation in the same place. Below, the list: fixed rows that are
// recycled while scrolling, a selection that travels with `snappy`, and a
// scroll with `snappy` (like the launcher). Entries are not deleted one by
// one: only everything can be cleared.
//
// Right click on a row (or the Menu key on the selected one) opens its menu,
// a Popup that appears next to the mouse with a single option: "Pin" or
// "Unpin" (Clipboard.pin / unpin). Pinned ones go on top with a pin icon.
//
// Keyboard (OnDemand only when open; focus is given by HyprlandFocusGrab):
// arrows and Tab move, Enter copies (or picks the menu option), Esc closes
// (or drops the menu or the confirmation). Click outside closes.
PanelWindow {
    id: win

    readonly property bool here: Clipboard.screenName === screen.name
    readonly property bool on: Clipboard.open && here

    readonly property int pad: Theme.space.sm
    readonly property int fieldH: Theme.hitTarget + Theme.space.lg
    readonly property int rowH: Theme.hitTarget + Theme.space.xl
    readonly property int textX: pad * 3
    readonly property int slots: Clipboard.visibleRows + 1
    readonly property real rowRadius: Theme.innerRadius(Theme.radius.xl, pad)
    // Panel width (provisional until Ferox sees it).
    readonly property int panelW: Theme.space.xxl * 18

    // Fade progress: 0 closed, 1 open. Linear fade.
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
            scroll.jump(Clipboard.offset * rowH);
            selY.jump(Clipboard.selected * rowH);
            field.forceActiveFocus();
        }
    }

    // List scroll and selection position, in pixels.
    Spring {
        id: scroll
        objectName: "clipboard.scroll"
        token: Motion.snappy
        to: Clipboard.offset * win.rowH
    }
    Spring {
        id: selY
        objectName: "clipboard.selection"
        token: Motion.snappy
        to: Clipboard.selected * win.rowH
    }
    Spring {
        id: selFade
        token: Motion.snappy
        to: Clipboard.results.length > 0 ? 1 : 0
        fade: true
    }
    // The "Clear all" confirmation, crossfading with the button.
    Spring {
        id: confirmFade
        token: Clipboard.confirmingWipe ? Motion.snappy : Motion.snappyExit
        to: Clipboard.confirmingWipe ? 1 : 0
        fade: true
    }
    Spring {
        id: emptyFade
        token: Motion.snappy
        to: Clipboard.results.length === 0 ? 1 : 0
        fade: true
    }

    Binding {
        target: Clipboard
        property: "animating"
        value: fader.running || scroll.running || selY.running || confirmFade.running || menu.animating
        when: win.here
    }
    FrameAnimation {
        property real last: 0
        running: win.here && fader.running
        onTriggered: {
            Clipboard.maxStep = Math.max(Clipboard.maxStep, Math.abs(win.reveal - last));
            last = win.reveal;
        }
    }

    color: "transparent"
    mask: Region {
        item: win.on ? panel : null
    }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "portapapeles-shell"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: win.on ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    implicitWidth: panel.width + Theme.shadowMargin * 2
    implicitHeight: panel.height + Theme.shadowMargin * 2

    HyprlandFocusGrab {
        windows: [win]
        active: win.on
        onActiveChanged: console.log(`grab clipboard ${win.screen.name}: ${active ? "active" : "inactive"}`) // i18n: no
        onCleared: {
            console.log(`grab clipboard ${win.screen.name}: cleared (click outside or focus lost)`);
            if (win.on) {
                Clipboard.outsideClicks += 1;
                Clipboard.hide();
            }
        }
    }

    Surface {
        id: panel

        x: Theme.shadowMargin
        y: Theme.shadowMargin
        width: Math.min(win.panelW, win.screen.width - Theme.space.xxl * 2)
        height: win.fieldH + Clipboard.visibleRows * win.rowH + win.pad
        opacity: win.reveal
        visible: opacity > 0
        enabled: win.on
        material: Theme.material.opaque
        radius: Theme.radius.xl

        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => {
                if (event.pixelDelta.y !== 0)
                    Clipboard.scrollBy(-event.pixelDelta.y / win.rowH);
                else
                    Clipboard.wheel(event.angleDelta.y / 120);
            }
        }

        // --- Field and "Clear all" ------------------------------------------

        Item {
            id: header

            width: parent.width
            height: win.fieldH

            TextInput {
                id: field

                x: win.textX
                width: wipeArea.x - x - win.pad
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
                    if (Clipboard.query !== text)
                        Clipboard.query = text;
                }
                Connections {
                    target: Clipboard

                    function onQueryChanged() {
                        if (field.text !== Clipboard.query)
                            field.text = Clipboard.query;
                    }
                }

                Keys.onPressed: event => {
                    switch (event.key) {
                    case Qt.Key_Down:
                    case Qt.Key_Tab:
                        Clipboard.down();
                        break;
                    case Qt.Key_Up:
                    case Qt.Key_Backtab:
                        Clipboard.up();
                        break;
                    case Qt.Key_Return:
                    case Qt.Key_Enter:
                        Clipboard.enter();
                        break;
                    case Qt.Key_Escape:
                        Clipboard.back();
                        break;
                    case Qt.Key_Menu:
                        Clipboard.openMenu(-1, -1);
                        break;
                    default:
                        return;
                    }
                    event.accepted = true;
                }

                Text {
                    anchors.fill: parent
                    text: I18n.tr("Search clipboard")
                    font: field.font
                    color: Theme.textMuted
                    renderType: Theme.textRenderType
                    elide: Text.ElideRight
                    visible: field.text === "" && !field.preeditText
                }
            }

            // The button and the question take the same place: the width is the
            // question's, so the field does not change when confirming.
            Item {
                id: wipeArea

                width: confirmRow.implicitWidth
                height: Theme.hitTarget
                x: parent.width - width - win.pad * 2
                anchors.verticalCenter: parent.verticalCenter

                TextButton {
                    objectName: "clipboard.clear"
                    anchors.right: parent.right
                    label: I18n.tr("Clear all")
                    tone: Clipboard.entries.length > 0 ? Theme.textMuted : Theme.textDisabled
                    opacity: 1 - confirmFade.value
                    visible: opacity > 0
                    enabled: !Clipboard.confirmingWipe && Clipboard.entries.length > 0
                    onClicked: Clipboard.askWipe()
                }

                Row {
                    id: confirmRow

                    anchors.right: parent.right
                    height: parent.height
                    opacity: confirmFade.value
                    visible: opacity > 0
                    enabled: Clipboard.confirmingWipe

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        rightPadding: win.pad
                        text: I18n.tr("Clear everything?")
                        font: Theme.type.label
                        color: Theme.text
                        renderType: Theme.textRenderType
                    }
                    TextButton {
                        objectName: "clipboard.confirm"
                        label: I18n.tr("Clear")
                        tone: Theme.critical
                        onClicked: Clipboard.wipe()
                    }
                    TextButton {
                        objectName: "clipboard.cancel"
                        label: I18n.tr("Cancel")
                        tone: Theme.textMuted
                        onClicked: Clipboard.cancelWipe()
                    }
                }
            }
        }

        // --- List ------------------------------------------------------------

        Item {
            id: list

            y: win.fieldH
            width: parent.width
            height: Clipboard.visibleRows * win.rowH
            clip: true

            // The selected row: hover + press stacked, like in the launcher.
            Item {
                readonly property real raw: selY.value - scroll.value

                x: win.pad
                y: selY.running || scroll.running ? raw : Math.round(raw)
                width: parent.width - win.pad * 2
                height: win.rowH
                opacity: selFade.value

                Rectangle {
                    anchors.fill: parent
                    radius: win.rowRadius
                    color: Theme.hoverTint
                }
                Rectangle {
                    anchors.fill: parent
                    radius: win.rowRadius
                    color: Theme.pressTint
                }
            }

            readonly property int rows: Clipboard.results.length
            readonly property int base: Math.max(0, Math.min(Math.floor(scroll.value / win.rowH), rows - Clipboard.visibleRows))

            Repeater {
                model: win.slots

                ClipboardRow {
                    id: row

                    required property int modelData
                    readonly property int at: list.base + (((row.modelData - list.base) % win.slots) + win.slots) % win.slots

                    index: row.at
                    entry: Clipboard.results[row.at] ?? null
                    radius: win.rowRadius
                    pad: win.pad
                    x: win.pad
                    y: row.at * win.rowH - scroll.value
                    width: list.width - win.pad * 2
                    height: win.rowH
                    onPicked: i => Clipboard.choose(i)
                    onMenuRequested: (i, mx) => Clipboard.openMenu(i, mx < 0 ? -1 : row.x + mx)
                }
            }

            Text {
                anchors.centerIn: parent
                width: parent.width - win.textX * 2
                horizontalAlignment: Text.AlignHCenter
                text: Clipboard.total === 0 ? I18n.tr("Nothing copied yet") : I18n.tr("Nothing matches «{query}»", { query: Clipboard.query })
                font: Theme.type.body
                color: Theme.textMuted
                renderType: Theme.textRenderType
                elide: Text.ElideRight
                opacity: emptyFade.value
                visible: opacity > 0
            }
        }

        // --- Row menu ---------------------------------------------------------

        // With the menu open, a click anywhere else on the panel only closes it.
        MouseArea {
            anchors.fill: parent
            enabled: Clipboard.menuIndex >= 0
            acceptedButtons: Qt.AllButtons
            onPressed: Clipboard.closeMenu()
        }

        // Where the menu comes from: the click point, on its row. It stays there
        // while the menu closes.
        Item {
            id: menuAnchor

            property int at: 0
            property real px: -1
            readonly property real maxX: panel.width - menu.width - menu.gap * 2

            x: Math.round(px < 0 ? maxX : Math.max(0, Math.min(px, maxX)))
            y: win.fieldH + at * win.rowH - scroll.value
            height: win.rowH

            Connections {
                target: Clipboard

                function onMenuIndexChanged() {
                    if (Clipboard.menuIndex < 0 || !win.here)
                        return;
                    menuAnchor.at = Clipboard.menuIndex;
                    menuAnchor.px = Clipboard.menuX;
                }
            }
        }
        Popup {
            id: menu

            objectName: "clipboard.menu"
            origin: menuAnchor
            edge: Qt.RightEdge
            gap: win.pad
            padding: Theme.space.xs
            material: Theme.material.opaque
            radius: Theme.radius.md
            open: win.on && Clipboard.menuIndex >= 0

            Pressable {
                objectName: "clipboard.pin"
                width: menuRow.implicitWidth + Theme.space.md * 2
                height: Theme.hitTarget
                radius: Theme.innerRadius(menu.radius, menu.padding)
                onClicked: Clipboard.menuAct()

                Row {
                    id: menuRow

                    anchors.centerIn: parent
                    spacing: Theme.space.sm

                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: "pin"
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Clipboard.menuPinned ? I18n.tr("Unpin") : I18n.tr("Pin")
                        font: Theme.type.label
                        color: Theme.text
                        renderType: Theme.textRenderType
                    }
                }
            }
        }
    }

    // A text button of the header.
    component TextButton: Pressable {
        id: button

        property string label
        property color tone: Theme.text

        width: buttonText.implicitWidth + Theme.space.md * 2
        height: Theme.hitTarget
        radius: Theme.radius.sm

        Text {
            id: buttonText

            anchors.centerIn: parent
            text: button.label
            font: Theme.type.label
            color: button.tone
            renderType: Theme.textRenderType
        }
    }
}
