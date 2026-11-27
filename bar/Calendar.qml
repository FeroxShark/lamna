pragma ComponentBehavior: Bound

import QtQuick
import qs.settings
import qs.debug
import qs.i18n
import qs.motion
import qs.services as Services
import qs.theme
import qs.ui

// Calendar (Ferox's request 2026-10-07): a popup born from the pill's clock
// (click) that hangs below it. The month in a grid, the week starts on
// Monday, names in the UI language, today filled with the accent. No events.
//
// Below the month, a quick timer (Services.Countdown: a few minute buttons
// and a field for another duration; while running it shows the time left and
// is cancelled with the cross; the pill shows the countdown next to the
// date). The area has a fixed height: the popup does not change size when
// the timer starts.
//
// The header arrows, the wheel over the popup and ← → on the keyboard change
// month; clicking the title goes back to the current one. The new month
// enters from the side you are going to while the old one leaves by the
// other: two pages crossing (fade + shift of Motion.offsetAt), never a hard
// swap. The 42 cells (6 weeks) are always there: the height does not change.
//
// Closes with Esc, with a click outside (the pill's HyprlandFocusGrab, same
// as the output picker), with another click on the clock or when opening the
// launcher, the power menu or the picker. The window adds its rect to the
// input mask while open (`pickZone` of BarWindow). Moving the mouse away
// does not close it.
//
//     Calendar { origin: clock; today: barData.clock.date }
Popup {
    id: root

    objectName: "calendar"
    edge: Qt.BottomEdge
    material: Theme.material.regular
    radius: Theme.radius.lg
    padding: Theme.space.sm

    // Today (from a SystemClock: at midnight it changes by itself).
    property date today: new Date()
    // Months from the current one that are being shown.
    property int offset: 0

    readonly property int cell: Theme.hitTarget
    readonly property int headerH: Theme.hitTarget
    readonly property int weekdayH: Theme.space.xl
    readonly property int gridW: cell * 7
    readonly property int gridH: cell * 6
    readonly property int gridTop: headerH + weekdayH
    // Timer: a row of buttons (or the countdown) and one for the field (or the
    // bar). The weather is no longer here (Ferox 2026-11-19): it lives in the
    // pill chip and in its own popup (WeatherPopup).
    readonly property int sectionGap: Theme.space.lg
    readonly property int timerTop: gridTop + gridH + sectionGap
    readonly property int timerH: Theme.hitTarget * 2 + Theme.space.sm
    readonly property var presets: [5, 10, 15, 30]
    readonly property real cellRadius: cell / 2
    readonly property var weekdays: [
        I18n.trc("weekday", "Mo"),
        I18n.trc("weekday", "Tu"),
        I18n.trc("weekday", "We"),
        I18n.trc("weekday", "Th"),
        I18n.trc("weekday", "Fr"),
        I18n.trc("weekday", "Sa"),
        I18n.trc("weekday", "Su")
    ]
    readonly property var locale: I18n.locale

    readonly property int shownYear: _ym(offset).year
    readonly property int shownMonth: _ym(offset).month
    readonly property bool busy: animating || pagesMoving > 0
    property int pagesMoving: 0

    // For `calendar status` and the checklist (Debug.spamTargets).
    readonly property string spamName: "calendar"
    // Register in Debug.spamTargets (only that of the main one).
    property bool register: true
    property int spamLeft: 0
    property real maxStep: 0
    readonly property bool spamQuiet: !open && !busy
    property int opens: 0
    property int flips: 0

    function _ym(months: int): var {
        const d = new Date(today.getFullYear(), today.getMonth() + months, 1);
        return { year: d.getFullYear(), month: d.getMonth() };
    }

    // Moves `delta` months forward (or back).
    function flip(delta: int) {
        if (delta === 0)
            return;
        offset += delta;
        _turn(delta > 0 ? 1 : -1);
    }
    function goToday() {
        if (offset === 0)
            return;
        const dir = offset > 0 ? -1 : 1;
        offset = 0;
        _turn(dir);
    }
    // The back page switches to showing the new month and enters from
    // `dir`; the front one leaves to the other side.
    property bool _onB: false
    function _turn(dir: int) {
        flips += 1;
        const incoming = pages.itemAt(_onB ? 0 : 1);
        const outgoing = pages.itemAt(_onB ? 1 : 0);
        outgoing.side = -dir;
        incoming.year = shownYear;
        incoming.month = shownMonth;
        incoming.side = dir;
        incoming.enter();
        _onB = !_onB;
    }

    onOpenChanged: {
        if (open) {
            opens += 1;
            forceActiveFocus();
        } else {
            resetSoon.restart();
        }
    }
    // When closed, already invisible, it goes back to the current month.
    Timer {
        id: resetSoon
        interval: Motion.lingerMs
        onTriggered: {
            if (root.open || root.offset === 0)
                return;
            root.offset = 0;
            root._syncFront();
        }
    }
    // The front page shows the chosen month: at startup, when going back
    // to today while closed and at midnight (`today` changes).
    function _syncFront() {
        const page = pages.itemAt(_onB ? 1 : 0);
        if (!page)
            return;
        page.year = shownYear;
        page.month = shownMonth;
    }
    onTodayChanged: _syncFront()

    Keys.onPressed: event => {
        switch (event.key) {
        case Qt.Key_Escape:
            root.open = false;
            break;
        case Qt.Key_Left:
        case Qt.Key_PageUp:
            root.flip(-1);
            break;
        case Qt.Key_Right:
        case Qt.Key_PageDown:
            root.flip(1);
            break;
        case Qt.Key_Home:
            root.goToday();
            break;
        default:
            return;
        }
        event.accepted = true;
    }

    Component.onCompleted: {
        if (register)
            Debug.register(root);
    }
    Component.onDestruction: Debug.unregister(root)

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
        return `calendar=${open ? "on" : "off"} month=${shownYear}-${String(shownMonth + 1).padStart(2, "0")} offset=${offset} today=${Qt.formatDate(today, "yyyy-MM-dd")} animating=${busy} maxStep=${maxStep.toFixed(4)} spam=${spamLeft} opens=${opens} monthFlips=${flips}`;
    }

    // --- Content
    // -----------------------------------------------------------------

    Item {
        id: content

        width: root.gridW
        height: root.timerTop + root.timerH

        // The wheel changes month (and does not reach the pill volume).
        // One month per notch, even if it arrives in little pieces
        // (ui/WheelNotches).
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            onWheel: wheel => {
                const steps = monthNotches.feed(wheel.angleDelta.y);
                // Wheel up = the previous month.
                if (steps !== 0)
                    root.flip(-steps);
                wheel.accepted = true;
            }

            WheelNotches {
                id: monthNotches
            }
        }

        // Header: ‹ month year ›.
        IconButton {
            x: 0
            y: 0
            icon: "chevron"
            objectName: "calendar.previous"
            rotation: -90
            onClicked: root.flip(-1)
        }
        Pressable {
            objectName: "calendar.today"
            x: Math.round((content.width - width) / 2)
            y: 0
            width: title.implicitWidth + Theme.space.lg * 2
            height: root.headerH
            radius: height / 2
            padding: 0
            onClicked: root.goToday()

            SwapText {
                id: title

                x: Math.round((parent.width - width) / 2)
                y: Math.round((parent.height - height) / 2)
                width: implicitWidth
                height: implicitHeight
                text: `${root.locale.standaloneMonthName(root.shownMonth, Locale.LongFormat)} ${root.shownYear}`
                font: Theme.type.label
            }
        }
        IconButton {
            x: content.width - width
            y: 0
            icon: "chevron"
            objectName: "calendar.next"
            rotation: 90
            onClicked: root.flip(1)
        }

        // The days of the week.
        Row {
            y: root.headerH

            Repeater {
                model: root.weekdays

                Text {
                    required property string modelData

                    width: root.cell
                    height: root.weekdayH
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: modelData
                    font: Theme.type.caption
                    color: Theme.textMuted
                    renderType: Theme.textRenderType
                }
            }
        }

        Item {
            y: root.headerH + root.weekdayH
            width: root.gridW
            height: root.gridH
            clip: true

            // One month: 6 weeks from Monday to Sunday. The front one is
            // visible; the other leaves to the opposite side from where the
            // new one entered.
            Repeater {
                id: pages

                model: 2
                onItemAdded: root._syncFront()

                Item {
                    id: page

                    required property int index
                    readonly property bool front: index === (root._onB ? 1 : 0)
                    property int year: 0
                    property int month: 0
                    // Which way it is shifted while not fully visible: -1
                    // left, 1 right.
                    property int side: 1
                    // Days of the previous month that complete the first week.
                    readonly property int lead: (new Date(year, month, 1).getDay() + 6) % 7

                    // Enters from scratch (what it showed was another month).
                    function enter() {
                        presence.jump(0);
                    }

                    width: root.gridW
                    height: root.gridH
                    x: side * Motion.offsetAt(presence.value)
                    opacity: Math.max(0, Math.min(1, presence.value))
                    visible: opacity > 0
                    enabled: false

                    Spring {
                        id: presence
                        objectName: "calendar.month"
                        onRunningChanged: root.pagesMoving += running ? 1 : -1
                        token: page.front ? Motion.smooth : Motion.smoothExit
                        to: page.front ? 1 : 0
                        fade: true
                    }

                    Grid {
                        columns: 7

                        Repeater {
                            model: 42

                            Item {
                                id: day

                                required property int index
                                readonly property date when: new Date(page.year, page.month, 1 - page.lead + index)
                                readonly property bool inMonth: when.getMonth() === page.month
                                readonly property bool isToday: inMonth && when.getFullYear() === root.today.getFullYear() && when.getMonth() === root.today.getMonth() && when.getDate() === root.today.getDate()

                                width: root.cell
                                height: root.cell

                                Rectangle {
                                    anchors.fill: parent
                                    radius: root.cellRadius
                                    color: Theme.accent
                                    visible: day.isToday
                                }
                                Text {
                                    anchors.fill: parent
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                    text: day.when.getDate()
                                    font: Theme.type.body
                                    color: day.isToday ? Theme.accentText : day.inMonth ? Theme.text : Theme.textDisabled
                                    renderType: Theme.textRenderType
                                }
                            }
                        }
                    }
                }
            }
        }

        // --- Timer
        // ---------------------------------------------------------------

        Rectangle {
            x: 0
            y: root.timerTop - root.sectionGap / 2
            width: content.width
            height: 1
            color: Theme.divider
        }

        Item {
            id: timer

            readonly property bool running: Services.Countdown.active

            y: root.timerTop
            width: content.width
            height: root.timerH

            Spring {
                id: timerMix
                token: Motion.smooth
                to: timer.running ? 1 : 0
                fade: true
            }

            // To create one: ready-made minutes and a field for another
            // duration.
            Item {
                id: creating

                width: parent.width
                height: parent.height
                opacity: 1 - Math.max(0, Math.min(1, timerMix.value))
                visible: opacity > 0
                enabled: !timer.running

                Row {
                    spacing: Theme.space.xs

                    Repeater {
                        model: root.presets

                        Pressable {
                            id: preset

                            required property int modelData

                            objectName: `calendar.timer.${modelData}`
                            width: Math.floor((creating.width - Theme.space.xs * (root.presets.length - 1)) / root.presets.length)
                            height: Theme.hitTarget
                            radius: height / 2
                            padding: 0
                            onClicked: Services.Countdown.startSeconds(modelData * 60)

                            Text {
                                anchors.centerIn: parent
                                text: `${preset.modelData} min`
                                font: Theme.type.label
                                color: Theme.text
                                renderType: Theme.textRenderType
                            }
                        }
                    }
                }
                Rectangle {
                    y: Theme.hitTarget + Theme.space.sm
                    width: creating.width
                    height: Theme.hitTarget
                    radius: height / 2
                    color: Theme.tile
                    border.width: field.activeFocus || field.bad ? Theme.focusWidth : 0
                    border.color: field.bad ? Theme.critical : Theme.accent

                    SymbolIcon {
                        id: fieldIcon

                        x: Theme.space.md
                        anchors.verticalCenter: parent.verticalCenter
                        name: "timer"
                        size: Theme.space.lg
                        color: Theme.textMuted
                    }
                    TextInput {
                        id: field

                        property bool bad: false

                        objectName: "calendar.timer.field"
                        anchors.fill: parent
                        anchors.leftMargin: fieldIcon.x + fieldIcon.width + Theme.space.sm
                        anchors.rightMargin: Theme.space.md
                        verticalAlignment: TextInput.AlignVCenter
                        font: Theme.type.body
                        color: Theme.text
                        selectionColor: Theme.activeFill
                        selectedTextColor: Theme.text
                        renderType: Theme.textRenderType
                        selectByMouse: true
                        maximumLength: 12
                        onTextChanged: bad = false
                        onAccepted: {
                            if (text.trim() === "")
                                return;
                            if (Services.Countdown.start(text)) {
                                text = "";
                                root.forceActiveFocus();
                            } else {
                                bad = true;
                            }
                        }
                        // Esc deletes what was typed; with nothing, closes the
                        // popup (bubbles to root).
                        Keys.onEscapePressed: event => {
                            event.accepted = text !== "";
                            text = "";
                        }

                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            visible: field.text === ""
                            text: I18n.tr("Other: 20m, 1h30, 1:30")
                            font: Theme.type.body
                            color: Theme.textDisabled
                            renderType: Theme.textRenderType
                        }
                    }
                }
            }

            // Running: the time left, out of how much it was, and the cross;
            // below, the elapsed part.
            Item {
                width: parent.width
                height: parent.height
                opacity: Math.max(0, Math.min(1, timerMix.value))
                visible: opacity > 0
                enabled: timer.running

                Text {
                    id: left

                    height: Theme.hitTarget
                    verticalAlignment: Text.AlignVCenter
                    text: Services.Countdown.active ? Services.Countdown.text : lastLeft
                    font: Theme.type.display
                    color: Theme.text
                    renderType: Theme.textRenderType

                    property string lastLeft: ""
                    onTextChanged: {
                        if (Services.Countdown.active)
                            lastLeft = Services.Countdown.text;
                    }
                }
                Text {
                    anchors.left: left.right
                    anchors.leftMargin: Theme.space.sm
                    y: left.y + left.baselineOffset - baselineOffset
                    text: I18n.tr("of {duration}", { duration: Services.Countdown.format(Services.Countdown.totalSec) })
                    font: Theme.type.body
                    color: Theme.textMuted
                    renderType: Theme.textRenderType
                }
                IconButton {
                    objectName: "calendar.timer.cancel"
                    x: parent.width - width
                    icon: "close"
                    onClicked: Services.Countdown.stop()
                }
                Rectangle {
                    y: Theme.hitTarget + Theme.space.sm + (Theme.hitTarget - height) / 2
                    width: parent.width
                    height: Theme.space.xs
                    radius: height / 2
                    color: Theme.track

                    Rectangle {
                        width: parent.width * Services.Countdown.progress
                        height: parent.height
                        radius: height / 2
                        color: Theme.accent
                    }
                }
            }
        }
    }
}
