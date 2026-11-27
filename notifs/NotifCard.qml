pragma ComponentBehavior: Bound
import QtQuick
import qs.i18n
import qs.motion
import qs.theme
import qs.ui

// A notification on screen: glass with the logo (NotifArt: the image, the app
// icon or the system one), the app, the title, the body (up to three lines)
// and the action buttons. It is a delegate of NotifsWindow's Repeater over
// Notifs.popups.
//
// It is born from the pill (Ferox 2026-11-19): below it, centered, a glass
// droplet comes out, detaches downwards (`fall`) and expands into a card
// (`grow`, the glass grows from the droplet to the card size; the fixed-size
// content appears at the end inside a clip). A single `smooth` spring from 0
// to 1 (`presence`, in two stages: Motion.notifDropStage); it leaves with
// `smoothExit`, no bounce, the same path reversed (shrinks into a droplet and
// returns to the pill) and when done asks to be removed from the model. If
// interrupted (leaves while entering), the spring turns around from where it
// is. With reducedMotion it jumps to the final size and only the fade stays.
// The window measures the height it takes in the stack; y travels with
// `smooth`, so the ones below slide instead of jumping.
//
// Swiping left to right (ui/Swipe) dismisses it: the card follows the finger,
// fades as it goes and, past the threshold, leaves.
//
// Click on the card: runs the "default" action if the app offers it, and
// dismisses it. With the mouse over it, it does not expire (on leave it counts
// again), neither it nor the ones in its stack. Critical ones last twice as
// long and carry the critical-color border.
//
// Stack (NotifsWindow decides each one's `slot`): the front one shows the "+N"
// chip (or "Collapse" if the stack is open); the back ones are glass plates
// with no content, shifted `peek` down, smaller (they shrink from the bottom)
// and fainter. It all comes from a `depth` spring (0 = front, 1 and 2 = peek,
// 3 = hidden) that follows its place: if the front one leaves, the next rises
// to 0 with a spring, and when expanding, the plates open and get their
// content back. With the stack closed, clicking the front one expands it; the
// buttons keep working.
//
// Reply (only if the app offers inline-reply, `canReply`): "Reply" goes with
// the buttons; on tap the button row crossfades into a text field (Enter
// sends, Esc cancels, "Send" also sends) and the card does not expire while
// typing. The window asks for the keyboard (Notifs.replyKey).
Item {
    id: card

    required property int index
    required property int key
    required property string appName
    required property string summary
    required property string body
    required property string image
    required property string icon
    required property bool system
    required property int urgency
    required property string actions
    required property bool hasDefault
    required property bool canReply
    required property string replyHint
    required property int timeout
    required property int serial
    required property bool leaving

    // Its place in the stack, decided by the window (NotifsWindow.slots), and
    // how much each back card peeks out.
    property var slot: ({ y: 0, rank: 0, count: 1, stacked: false, first: false, frontH: 0 })
    property int peek: Theme.space.sm
    readonly property real targetY: slot.y
    readonly property string group: Notifs.groupKey(appName, urgency, key)
    // Something in its stack is under the mouse (the window knows).
    property bool groupHeld: false
    signal hoverMove(string group, bool on)
    readonly property bool replying: Notifs.replyKey === key
    // How much of the gamer mode solid (0..1; ui/Surface).
    property real solid: 0
    readonly property bool critical: urgency === 2
    // The app actions and, at the end, "Reply" if offered.
    readonly property var buttons: JSON.parse(actions || "[]").concat(canReply ? [{ id: "", text: I18n.tr("Reply"), reply: true }] : [])
    // 0 = front (or alone), 1 and 2 = peek behind, 3 = hidden.
    readonly property real depth: depthSpring.value
    readonly property real plateScale: 1 - Motion.stackStep * Math.min(depth, Motion.stackPeek)
    readonly property real plateOpacity: Math.max(0, Math.min(1 - Motion.stackFade * Math.min(depth, Motion.stackPeek), Motion.stackPeek + 1 - depth))
    readonly property real contentOpacity: Math.max(0, Math.min(1, 1 - depth))
    readonly property int pad: Theme.space.md
    readonly property int art: Theme.space.xxl + Theme.space.xs
    // The droplet: its size and how far it detaches from the pill (the gap
    // between pill and stack, set by the window). `fall` 0..1 (detaches),
    // `grow` 0..1 (expands) and `reveal` (content appears).
    readonly property real dropSize: Theme.space.xxl
    readonly property real dropGap: Theme.space.md
    readonly property real pc: Math.max(0, Math.min(1, presence.value))
    readonly property real fall: Math.min(1, pc / Motion.notifDropStage)
    readonly property real grow: Math.max(0, (pc - Motion.notifDropStage) / (1 - Motion.notifDropStage))
    readonly property real reveal: Math.max(0, Math.min(1, (grow - Motion.notifContentFrom) / Motion.notifContentSpan))
    readonly property real glassW: dropSize + (width - dropSize) * grow
    readonly property real glassH: dropSize + (height - dropSize) * grow
    readonly property bool animating: presence.running || presenceFade.running || ySpring.running || depthSpring.running || heightSpring.running

    implicitHeight: content.implicitHeight + pad * 2
    // Back cards take the front one's height, so they peek out evenly.
    height: heightSpring.value
    y: ySpring.value
    z: -index

    // Enters one tick after creation: the spring is ready by then and animates.
    property bool arrived: false
    Component.onCompleted: Qt.callLater(() => card.arrived = true)

    Spring {
        id: presence
        objectName: "notifs.card"
        token: card.leaving ? Motion.smoothExit : Motion.smooth
        to: card.arrived && !card.leaving ? 1 : 0
    }
    Spring {
        id: presenceFade
        token: presence.token
        to: presence.to
        fade: true
        onSettled: card._maybeGone()
    }
    Spring {
        id: ySpring
        objectName: "notifs.stack"
        token: Motion.smooth
        to: card.targetY
    }
    Spring {
        id: depthSpring
        objectName: "notifs.stack.depth"
        token: Motion.smooth
        to: card.slot.stacked ? Math.min(card.slot.rank, Motion.stackPeek + 1) : 0
    }
    Spring {
        id: heightSpring
        objectName: "notifs.stack.height"
        token: Motion.smooth
        to: card.slot.stacked ? card.slot.frontH : card.implicitHeight
        precision: 0.05
    }
    onLeavingChanged: {
        // Leaves with the mouse over it: the HoverHandler never reports the exit.
        if (leaving && hover.hovered)
            card.hoverMove(card.group, false);
        Qt.callLater(card._maybeGone);
    }
    function _maybeGone() {
        if (leaving && !presenceFade.running && presenceFade.value <= 0)
            Notifs._drop(key);
    }

    // Time on screen: what the app asked for or the adaptive one (longer with
    // more text, minimum Settings.notifSeconds; critical ones until
    // dismissed). Notifs.holdMs.
    readonly property int holdMs: Notifs.holdMs(timeout, urgency, summary, body, buttons.length > 0)
    // The mouse over it (or its stack) pauses, but at most
    // Motion.notifHoverCapMs: if the HoverHandler never reports the exit, it
    // does not stay stuck.
    readonly property bool held: hover.hovered || groupHeld
    property bool capped: false
    onHeldChanged: if (!held)
        capped = false
    Timer {
        interval: Motion.notifHoverCapMs
        running: card.held && !card.capped
        onTriggered: card.capped = true
    }
    Timer {
        id: hold
        interval: Math.max(1, card.holdMs)
        running: card.arrived && !card.leaving && card.holdMs > 0 && (!card.held || card.capped) && !card.replying
        onTriggered: Notifs.expire(card.key)
    }
    // Replaced by the app: starts counting again.
    onSerialChanged: {
        if (hold.running)
            hold.restart();
    }

    HoverHandler {
        id: hover

        onHoveredChanged: card.hoverMove(card.group, hovered)
    }
    // Destroyed with the mouse over it, the HoverHandler never reports the
    // exit: without this the group pause stays stuck and the app's next cards
    // never leave on their own.
    Component.onDestruction: {
        if (hover.hovered)
            card.hoverMove(card.group, false);
    }

    Item {
        id: visual

        width: card.width
        height: card.height
        x: swipe.offset
        opacity: Math.max(0, Math.min(1, presenceFade.value)) * (1 - swipe.progress)
        visible: opacity > 0

        // A stack's plates only show their bottom edge (`peek`): a rectangular
        // clip that rises with `depth` until it takes the whole card when it
        // is in front. That way the inside of the front one (translucent
        // glass) does not reveal the edges of the back ones. The clip leaves
        // room for the card's shadow (`m`).
        Item {
            id: plate

            readonly property real m: Theme.shadowMargin
            readonly property real near: Math.min(1, card.depth)
            readonly property real shown: card.height * (1 - near) + card.peek * near
            readonly property real cutTop: card.height - shown - m * (1 - near)

            x: -m
            y: cutTop
            width: card.width + m * 2
            height: card.height - cutTop + m
            clip: true

            // In a stack, the back ones shrink from the bottom (so their
            // bottom edge peeks out) and fade.
            Surface {
                id: glass

                x: plate.m + (card.width - width) / 2
                y: -plate.cutTop - card.dropGap * (1 - card.fall)
                width: card.glassW
                height: card.glassH
                scale: card.plateScale
                transformOrigin: Item.Bottom
                opacity: card.plateOpacity
                material: Theme.material.thick
                radius: Theme.radius.lg
                outline: card.critical ? Theme.criticalOutline : Theme.outline
                sheen: Theme.sheen
                // A critical one keeps its outline.
                solid: card.solid
                solidOutline: card.critical ? Theme.criticalOutline : Theme.gamerOutline

                // The content turns off on the back ones (an empty plate) and
                // appears at the end of the expansion. It has a fixed size; a
                // clip the size of the glass follows it while it grows.
                Item {
                    anchors.fill: parent
                    clip: true
                    opacity: card.contentOpacity * card.reveal
                    visible: opacity > 0
                    enabled: card.depth < 0.5 && card.reveal > 0.99

                    Item {
                        id: face

                        x: (glass.width - card.width) / 2
                        width: card.width
                        height: card.height

                        // The whole card: dismisses (and runs "default" if any).
                        // With the stack closed, the front one expands it; with
                        // the reply field open, it closes it.
                        Pressable {
                            anchors.fill: parent
                            radius: Theme.radius.lg
                            padding: 0
                            objectName: "notifs.card"
                            enabled: !card.leaving
                            onClicked: {
                                if (card.replying)
                                    Notifs.stopReply();
                                else if (card.slot.stacked && card.slot.first)
                                    Notifs.toggleStack(card.group);
                                else if (card.hasDefault)
                                    Notifs.invoke(card.key, "default");
                                else
                                    Notifs.dismiss(card.key);
                            }
                        }

                        Item {
                            id: content

                            x: card.pad
                            y: card.pad
                            width: parent.width - card.pad * 2
                            implicitHeight: Math.max(card.art, text.implicitHeight) + (lower.visible ? Theme.space.sm + Theme.hitTarget : 0)

                            // The image, the app icon or the system logo.
                            NotifArt {
                                id: art

                                size: card.art
                                radius: Theme.innerRadius(Theme.radius.lg, card.pad)
                                image: card.image
                                icon: card.icon
                                system: card.system
                                critical: card.critical
                                appName: card.appName
                            }

                            Column {
                                id: text

                                x: card.art + card.pad
                                width: parent.width - x
                                spacing: Theme.space.xs

                                Text {
                                    id: appText

                                    // Leaves room for the stack chip.
                                    width: parent.width - chipOn.value * (stackChip.width + Theme.space.sm)
                                    text: card.appName
                                    visible: text !== ""
                                    font: Theme.type.caption
                                    color: Theme.textMuted
                                    renderType: Theme.textRenderType
                                    elide: Text.ElideRight
                                }
                                Text {
                                    width: parent.width
                                    text: card.summary
                                    visible: text !== ""
                                    font: Theme.type.label
                                    color: Theme.text
                                    renderType: Theme.textRenderType
                                    textFormat: Text.PlainText
                                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                }
                                Text {
                                    width: parent.width
                                    text: card.body
                                    visible: text !== ""
                                    font: Theme.type.body
                                    color: Theme.textMuted
                                    renderType: Theme.textRenderType
                                    textFormat: Text.StyledText
                                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                    maximumLineCount: 3
                                    elide: Text.ElideRight
                                }
                            }

                            // Bottom: the action buttons (with "Reply") and, in
                            // the same place, the reply field.
                            Item {
                                id: lower

                                y: Math.max(card.art, text.implicitHeight) + Theme.space.sm
                                width: parent.width
                                height: Theme.hitTarget
                                visible: card.buttons.length > 0

                                Row {
                                    id: buttonRow

                                    anchors.fill: parent
                                    spacing: Theme.space.xs
                                    opacity: 1 - replyOn.value
                                    visible: opacity > 0
                                    enabled: !card.replying

                                    Repeater {
                                        model: card.buttons

                                        Pressable {
                                            id: button

                                            required property var modelData

                                            width: (buttonRow.width - buttonRow.spacing * (card.buttons.length - 1)) / card.buttons.length
                                            height: Theme.hitTarget
                                            radius: Theme.innerRadius(Theme.radius.lg, card.pad)
                                            objectName: button.modelData.reply ? "notifs.reply" : "notifs.action"
                                            enabled: !card.leaving
                                            onClicked: {
                                                if (button.modelData.reply)
                                                    Notifs.startReply(card.key);
                                                else
                                                    Notifs.invoke(card.key, button.modelData.id);
                                            }

                                            Rectangle {
                                                anchors.fill: parent
                                                radius: button.radius
                                                color: Theme.hoverTint
                                            }
                                            Text {
                                                anchors.centerIn: parent
                                                width: parent.width - Theme.space.sm * 2
                                                horizontalAlignment: Text.AlignHCenter
                                                text: button.modelData.text
                                                font: Theme.type.label
                                                color: Theme.text
                                                renderType: Theme.textRenderType
                                                elide: Text.ElideRight
                                            }
                                        }
                                    }
                                }

                                // The reply field: Enter sends, Esc cancels.
                                Item {
                                    id: replyRow

                                    anchors.fill: parent
                                    opacity: replyOn.value
                                    visible: opacity > 0 || card.replying
                                    enabled: card.replying

                                    function send() {
                                        Notifs.reply(card.key, input.text);
                                    }

                                    Rectangle {
                                        id: field

                                        anchors.left: parent.left
                                        anchors.right: sendButton.left
                                        anchors.rightMargin: Theme.space.xs
                                        height: parent.height
                                        radius: Theme.innerRadius(Theme.radius.lg, card.pad)
                                        color: Theme.hoverTint
                                        border.width: input.activeFocus ? Theme.focusWidth : 0
                                        border.color: Theme.accent

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.IBeamCursor
                                            onClicked: input.forceActiveFocus()
                                        }
                                        TextInput {
                                            id: input

                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.margins: Theme.space.sm
                                            anchors.verticalCenter: parent.verticalCenter
                                            font: Theme.type.body
                                            color: Theme.text
                                            renderType: Theme.textRenderType
                                            selectByMouse: true
                                            selectionColor: Theme.accent
                                            selectedTextColor: Theme.accentText
                                            clip: true
                                            objectName: "notifs.replyInput"

                                            Keys.onPressed: event => {
                                                if (event.key === Qt.Key_Escape) {
                                                    Notifs.stopReply();
                                                    event.accepted = true;
                                                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                                    replyRow.send();
                                                    event.accepted = true;
                                                }
                                            }
                                        }
                                        Text {
                                            anchors.left: input.left
                                            anchors.right: input.right
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: card.replyHint !== "" ? card.replyHint : I18n.tr("Write your reply")
                                            visible: input.text === ""
                                            font: Theme.type.body
                                            color: Theme.textMuted
                                            renderType: Theme.textRenderType
                                            elide: Text.ElideRight
                                        }
                                    }
                                    Pressable {
                                        id: sendButton

                                        anchors.right: parent.right
                                        width: sendText.implicitWidth + Theme.space.md * 2
                                        height: Theme.hitTarget
                                        radius: Theme.innerRadius(Theme.radius.lg, card.pad)
                                        padding: 0
                                        objectName: "notifs.send"
                                        enabled: input.text.trim() !== ""
                                        opacity: enabled ? 1 : Theme.mutedOpacity
                                        onClicked: replyRow.send()

                                        Rectangle {
                                            anchors.fill: parent
                                            radius: sendButton.radius
                                            color: Theme.hoverTint
                                        }
                                        Text {
                                            id: sendText

                                            anchors.centerIn: parent
                                            text: I18n.tr("Send")
                                            font: Theme.type.label
                                            color: Theme.text
                                            renderType: Theme.textRenderType
                                        }
                                    }
                                }
                            }

                            // The stack chip, on the app line, to the right.
                            StackChip {
                                id: stackChip

                                x: content.width - width
                                y: Math.round((appText.implicitHeight - height) / 2)
                                extra: card.slot.count - 1
                                expanded: !card.slot.stacked
                                opacity: chipOn.value
                                visible: opacity > 0
                                enabled: card.slot.first && !card.leaving
                                onToggled: Notifs.toggleStack(card.group)
                            }
                            Spring {
                                id: chipOn
                                token: Motion.snappy
                                to: card.slot.first ? 1 : 0
                                fade: true
                            }
                        }
                    }
                }
            }
        }
    }

    // Swiping right dismisses it (Ferox 2026-11-19); a normal click keeps
    // working.
    Swipe {
        id: swipe

        anchors.fill: parent
        preview: Notifs.swipePreview
        active: !card.leaving && card.depth < 0.5 && !card.replying
        onSwiped: Notifs.dismiss(card.key)
    }

    // Reply open: the buttons give way to the field, which takes the keyboard.
    Spring {
        id: replyOn
        token: card.replying ? Motion.snappy : Motion.snappyExit
        to: card.replying ? 1 : 0
        fade: true
    }
    onReplyingChanged: {
        if (replying) {
            input.text = "";
            Qt.callLater(() => input.forceActiveFocus());
        }
    }
}
