pragma ComponentBehavior: Bound
import QtQuick
import qs.motion
import qs.theme
import qs.ui
import qs.notifs

// A history notification in the panel (NotifPanel): the app logo (NotifArt, as
// on the card; big and centered in the entry height, to see at a glance where
// it came from; Ferox 2026-10-08), the app with the relative time, the title,
// the body, the action buttons (while the notification is alive) and a cross
// to dismiss it. Unread ones carry an accent dot in the margin. It is a
// delegate of the panel Repeater over Notifs.history.
//
// `inView` is decided by the panel (unread or the whole history). It enters
// with `smooth` (scale, shift from the right and fade) and leaves reversed
// with `smoothExit`; y travels with `smooth`, so the ones below move. What is
// not visible jumps to its place: when it re-enters, it enters there. If it
// leaves the history (`gone`), once it finished leaving it asks Notifs to
// remove it.
//
// Click on the entry: runs the "default" action, if the app offers it and the
// notification is still alive.
//
// Stack (NotifPanel decides the `slot` of each): entries of the same app (not
// critical ones) are grouped; the front one, the newest, carries the "+N" chip
// (or "Collapse" with the stack open) next to the app name, and the ones
// behind are plates without content that only show their bottom edge (`peek`),
// smaller and fainter, as on the cards (notifs/NotifCard). With the stack
// closed, clicking the front one unfolds it. Everything comes from a `depth`
// spring (0 = front, 1 and 2 = peeking, 3 = hidden).
Item {
    id: entry

    required property int index
    required property int key
    required property real time
    required property string appName
    required property string summary
    required property string body
    required property string icon
    required property string image
    required property bool system
    required property int urgency
    required property string actions
    required property bool hasDefault
    required property bool read
    required property bool live
    required property bool gone

    // Decided by the panel.
    property bool inView: false
    property var slot: ({ y: 0, rank: 0, count: 1, stacked: false, first: false, frontH: 0 })
    property int peek: Theme.space.sm
    readonly property real targetY: slot.y
    readonly property string group: Notifs.groupKey(appName, urgency, key)
    // Reference time for the age (the panel refreshes it).
    property real now: 0

    signal discard()
    signal toggleStack(string group)

    readonly property bool critical: urgency === 2
    readonly property var buttons: live ? JSON.parse(actions || "[]") : []
    readonly property int pad: Theme.space.sm
    readonly property int art: Theme.space.xxl + Theme.space.sm
    readonly property real radius: Theme.innerRadius(Theme.radius.lg, Theme.space.sm)
    // Something is visible (entering, in view or leaving).
    readonly property bool showing: visual.visible
    readonly property bool animating: presence.running || presenceFade.running || ySpring.running || depthSpring.running || heightSpring.running
    readonly property real depth: depthSpring.value
    readonly property real plateScale: 1 - Motion.stackStep * Math.min(depth, Motion.stackPeek)
    readonly property real plateOpacity: Math.max(0, Math.min(1 - Motion.stackFade * Math.min(depth, Motion.stackPeek), Motion.stackPeek + 1 - depth))
    readonly property real contentOpacity: Math.max(0, Math.min(1, 1 - depth))

    implicitHeight: content.implicitHeight + pad * 2
    // The ones behind have the height of the front one, so they peek evenly.
    height: heightSpring.value
    y: ySpring.value
    z: -index
    enabled: inView

    Spring {
        id: presence
        objectName: "notifs.entry"
        token: entry.inView ? Motion.smooth : Motion.smoothExit
        to: entry.inView ? 1 : 0
    }
    Spring {
        id: presenceFade
        token: presence.token
        to: presence.to
        fade: true
        onSettled: entry._maybeGone()
    }
    Spring {
        id: ySpring
        objectName: "notifs.list"
        token: Motion.smooth
        to: entry.targetY
    }
    Spring {
        id: depthSpring
        objectName: "notifs.list.background"
        token: Motion.smooth
        to: entry.slot.stacked ? Math.min(entry.slot.rank, Motion.stackPeek + 1) : 0
    }
    Spring {
        id: heightSpring
        objectName: "notifs.list.height"
        token: Motion.smooth
        to: entry.slot.stacked ? entry.slot.frontH : entry.implicitHeight
        precision: 0.05
    }
    // Without being visible, it does not travel: it jumps to its place.
    onTargetYChanged: {
        if (presenceFade.value <= 0 && !entry.inView) {
            ySpring.jump(targetY);
            depthSpring.jump(depthSpring.to);
            heightSpring.jump(heightSpring.to);
        }
    }
    onInViewChanged: {
        if (inView)
            swipe.reset();
        if (inView && presenceFade.value <= 0) {
            ySpring.jump(targetY);
            depthSpring.jump(depthSpring.to);
            heightSpring.jump(heightSpring.to);
        }
    }
    onGoneChanged: Qt.callLater(entry._maybeGone)
    Component.onCompleted: {
        ySpring.jump(targetY);
        depthSpring.jump(depthSpring.to);
        heightSpring.jump(heightSpring.to);
        Qt.callLater(entry._maybeGone);
    }
    function _maybeGone() {
        if (gone && !presenceFade.running && presenceFade.value <= 0)
            Notifs._purge(key);
    }

    // Swiping right dismisses it (like the cross).
    Swipe {
        id: swipe

        anchors.fill: parent
        active: entry.inView && entry.depth < 0.5
        onSwiped: entry.discard()
    }
    Item {
        id: visual

        width: entry.width
        height: entry.height
        x: swipe.offset
        opacity: Math.max(0, Math.min(1, presenceFade.value)) * (1 - swipe.progress)
        visible: opacity > 0
        scale: Motion.scaleAt(presence.value)
        transform: Translate {
            x: Motion.offsetAt(presence.value)
        }

        // The plates of a stack only show their bottom edge (`peek`): a
        // rectangular clip that rises with `depth` until it takes the whole
        // entry when in front.
        Item {
            id: plate

            readonly property real near: Math.min(1, entry.depth)
            readonly property real shown: entry.height * (1 - near) + entry.peek * near
            readonly property real cutTop: entry.height - shown

            y: cutTop
            width: entry.width
            height: entry.height - cutTop
            clip: true

            // In a stack, the ones behind shrink from below and get lighter.
            Item {
                id: face

                y: -plate.cutTop
                width: entry.width
                height: entry.height
                scale: entry.plateScale
                transformOrigin: Item.Bottom
                opacity: entry.plateOpacity

                Rectangle {
                    anchors.fill: parent
                    radius: entry.radius
                    color: Theme.hoverTint
                    border.width: entry.critical ? Theme.outlineWidth : 0
                    border.color: Theme.criticalOutline
                }

                // The whole entry: the "default" action.
                Pressable {
                    anchors.fill: parent
                    radius: entry.radius
                    padding: 0
                    objectName: "notifs.panel.entry"
                    enabled: entry.inView && entry.depth < 0.5 && (entry.slot.stacked && entry.slot.first || entry.live && entry.hasDefault)
                    onClicked: {
                        // With the stack closed, the front one unfolds it.
                        if (entry.slot.stacked && entry.slot.first)
                            entry.toggleStack(entry.group);
                        else
                            Notifs.invoke(entry.key, "default");
                    }
                }

                // Unread: an accent dot in the left margin.
                Spring {
                    id: unreadDot
                    token: entry.read ? Motion.smoothExit : Motion.smooth
                    to: entry.read ? 0 : 1
                    fade: true
                }
                Rectangle {
                    readonly property int size: Theme.space.xs

                    width: size
                    height: size
                    radius: size / 2
                    color: Theme.accent
                    x: Math.round((entry.pad - size) / 2)
                    y: Math.round(entry.pad + (appLine.height - size) / 2)
                    opacity: unreadDot.value * entry.contentOpacity
                    visible: opacity > 0
                }

                Item {
                    id: content

                    x: entry.pad
                    y: entry.pad
                    width: parent.width - entry.pad * 2
                    opacity: entry.contentOpacity
                    enabled: entry.depth < 0.5
                    // Text and buttons, right of the icon.
                    readonly property real textH: text.implicitHeight + (buttonRow.visible ? Theme.space.sm + buttonRow.height : 0)

                    implicitHeight: Math.max(entry.art, textH)

                    NotifArt {
                        y: Math.round((content.implicitHeight - entry.art) / 2)
                        size: entry.art
                        radius: Theme.innerRadius(entry.radius, entry.pad)
                        image: entry.image
                        icon: entry.icon
                        system: entry.system
                        critical: entry.critical
                        appName: entry.appName
                    }

                    Column {
                        id: text

                        x: entry.art + entry.pad
                        // The cross goes top right, outside the column.
                        width: parent.width - x - close.width
                        spacing: Theme.space.xs

                        Item {
                            id: appLine

                            width: parent.width
                            height: Math.max(appText.implicitHeight, age.implicitHeight)

                            Text {
                                id: appText

                                width: parent.width - age.width - Theme.space.sm - chipOn.value * (stackChip.width + Theme.space.sm)
                                text: entry.appName || "?"
                                font: Theme.type.caption
                                color: Theme.textMuted
                                renderType: Theme.textRenderType
                                elide: Text.ElideRight
                            }
                            // The stack chip, next to the app name.
                            StackChip {
                                id: stackChip

                                x: Math.min(appText.contentWidth, appText.width) + Theme.space.sm
                                y: Math.round((appLine.height - height) / 2)
                                extra: entry.slot.count - 1
                                expanded: !entry.slot.stacked
                                opacity: chipOn.value
                                visible: opacity > 0
                                enabled: entry.slot.first && entry.inView
                                onToggled: entry.toggleStack(entry.group)
                            }
                            Spring {
                                id: chipOn
                                token: Motion.snappy
                                to: entry.slot.first ? 1 : 0
                                fade: true
                            }
                            SwapText {
                                id: age

                                x: parent.width - width
                                width: implicitWidth
                                height: implicitHeight
                                text: Notifs.ageText(entry.time, entry.now)
                                font: Theme.type.caption
                                color: Theme.textMuted
                            }
                        }
                        Text {
                            width: parent.width
                            text: entry.summary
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
                            text: entry.body
                            visible: text !== ""
                            font: Theme.type.body
                            color: Theme.textMuted
                            renderType: Theme.textRenderType
                            textFormat: Text.PlainText
                            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                            maximumLineCount: 3
                            elide: Text.ElideRight
                        }
                    }

                    // Dismiss: unread, it becomes read; in the history, it
                    // goes away.
                    IconButton {
                        id: close

                        objectName: "notifs.panel.dismiss"
                        x: parent.width - width + entry.pad
                        y: -entry.pad
                        icon: "close"
                        onClicked: entry.discard()
                    }

                    // The action buttons, below the text and spread out.
                    Row {
                        id: buttonRow

                        x: text.x
                        y: text.implicitHeight + Theme.space.sm
                        width: parent.width - x
                        height: Theme.hitTarget
                        spacing: Theme.space.xs
                        visible: entry.buttons.length > 0

                        Repeater {
                            model: entry.buttons

                            Pressable {
                                id: button

                                required property var modelData

                                width: (buttonRow.width - buttonRow.spacing * (entry.buttons.length - 1)) / entry.buttons.length
                                height: Theme.hitTarget
                                radius: Theme.innerRadius(entry.radius, entry.pad)
                                objectName: "notifs.panel.action"
                                onClicked: Notifs.invoke(entry.key, button.modelData.id)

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
                }
            }
        }
    }
}
