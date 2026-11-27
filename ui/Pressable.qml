import QtQuick
import qs.debug
import qs.motion
import qs.theme

// Everything you can touch (SMOOTHNESS §4): hover, press, keyboard focus and
// the action on release.
//
//     Pressable {
//         onClicked: popup.toggle()
//         Text { anchors.centerIn: parent; text: "Open" } // i18n: no
//     }
//
// Hover and press start on the frame after the input. Press shrinks only what
// is visible: the click area stays put and is never smaller than
// Theme.hitTarget, even if the item is smaller.
Item {
    id: root

    property real radius: Theme.radius.sm
    property real padding: Theme.space.sm
    // Spring for hover and press, and the one for release.
    property SpringToken token: Motion.snappy
    property SpringToken exitToken: Motion.snappyExit

    readonly property bool hovered: area.containsMouse
    // Mouse inside with the button down, or Space/Enter held.
    readonly property bool pressed: area.containsPress || _keyDown

    default property alias content: holder.data

    // Fires on release inside, or on releasing Space/Enter while focused.
    signal clicked()
    // Right click (only if `acceptedButtons` includes it): something's menu.
    signal secondaryClicked()
    property int acceptedButtons: Qt.LeftButton
    // Click area: by default never under Theme.hitTarget. A row of packed
    // buttons that do not reach it (the window icons in Workspaces) shrinks it
    // to the pitch between them, so they do not overlap.
    property real hitWidth: Math.max(width, Theme.hitTarget)
    property real hitHeight: Math.max(height, Theme.hitTarget)

    property bool _keyDown: false

    // Measures what the owner does in onClicked (Debug.active).
    function _emitClicked() {
        if (!Debug.active) {
            clicked();
            return;
        }
        const t0 = Debug.mark();
        clicked();
        Debug.elapsed("Pressable.clicked", t0, _label); // i18n: no
    }

    // For the log: the objectName, or the text of the first child that has one.
    function _label(): string {
        if (objectName)
            return objectName;
        const pending = [holder];
        while (pending.length > 0) {
            const item = pending.shift();
            if (item !== holder && typeof item.text === "string" && item.text !== "")
                return `"${item.text}"`;
            for (const child of item.children)
                pending.push(child);
        }
        return "unnamed"; // i18n: no
    }

    function _isActionKey(key: int): bool {
        return key === Qt.Key_Space || key === Qt.Key_Return || key === Qt.Key_Enter;
    }

    implicitWidth: Math.max(Theme.hitTarget, holder.childrenRect.width + padding * 2)
    implicitHeight: Math.max(Theme.hitTarget, holder.childrenRect.height + padding * 2)
    activeFocusOnTab: true

    Keys.onPressed: event => {
        if (!_isActionKey(event.key))
            return;
        if (!event.isAutoRepeat)
            _keyDown = true;
        event.accepted = true;
    }
    Keys.onReleased: event => {
        if (!_keyDown || event.isAutoRepeat || !_isActionKey(event.key))
            return;
        _keyDown = false;
        event.accepted = true;
        _emitClicked();
    }
    onActiveFocusChanged: {
        if (!activeFocus)
            _keyDown = false;
    }

    Spring {
        id: hover
        objectName: "Pressable.hover"
        token: root.hovered ? root.token : Motion.hoverLeave
        to: root.hovered ? 1 : 0
        fade: true
    }
    Spring {
        id: press
        objectName: "Pressable.press"
        token: root.pressed ? root.token : root.exitToken
        to: root.pressed ? 1 : 0
        fade: true
    }
    Spring {
        id: focusRing
        token: root.token
        to: root.activeFocus ? 1 : 0
        fade: true
    }

    MouseArea {
        id: area

        anchors.centerIn: parent
        width: root.hitWidth
        height: root.hitHeight
        hoverEnabled: true
        acceptedButtons: root.acceptedButtons
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton)
                root.secondaryClicked();
            else
                root._emitClicked();
        }
    }

    Item {
        anchors.fill: parent
        scale: Motion.pressAt(press.value)

        Item {
            id: holder

            anchors.fill: parent
        }

        // The feedback layers go on top of the content: if the content has
        // its own background (a chip, one selected with the accent), they
        // would be hidden underneath.
        Rectangle {
            anchors.fill: parent
            radius: root.radius
            color: Theme.hoverTint
            opacity: hover.value
        }
        Rectangle {
            anchors.fill: parent
            radius: root.radius
            color: Theme.pressTint
            opacity: press.value
        }

        // Keyboard focus: the same ring across the shell.
        Rectangle {
            anchors.fill: parent
            radius: root.radius
            color: "transparent"
            border.width: Theme.focusWidth
            border.color: Theme.accent
            opacity: focusRing.value
        }
    }
}
