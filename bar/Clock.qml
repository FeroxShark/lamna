import QtQuick
import qs.settings
import qs.motion
import qs.theme

// Time and date (day name and number). Tabular digits and a crossfade on
// change: the new minute moves nothing.
//
//     Clock { fake: data }                 inline: "14:32  Tuesday 6"
//     Clock { fake: data; stacked: true }  big time with the date below
//     Clock { fake: data; compact: true }  small, with the short date: "14:32  Tue 6"
//                                          (the compact pill, see BarA)
//     Clock { fake: data; countdown: "14:32" }  the timer countdown
//                                          (services/Countdown), discreet, right of the date
Item {
    id: root

    required property FakeData fake
    property bool stacked: false
    property bool compact: false
    property color timeColor: Theme.text
    property color dateColor: Theme.textMuted
    // Heavier weight (gamer mode, over the solid pill).
    property bool strong: false
    // Time left on the timer ("" = none): it appears next to the date, small
    // and in the date's gray; the extra width comes in by spring.
    property string countdown: ""
    readonly property bool counting: countdown !== "" && !stacked
    // When it empties it keeps the last value, so the fade out is not blank.
    property string _lastCount: ""
    onCountdownChanged: {
        if (countdown !== "")
            _lastCount = countdown;
    }

    Spring {
        id: countShow
        token: Motion.smooth
        to: root.counting ? 1 : 0
        fade: true
    }
    readonly property real countW: Math.max(0, Math.min(1, countShow.value)) * (Theme.space.sm + count.width)

    implicitWidth: stacked ? Math.max(time.implicitWidth, date.implicitWidth) : time.implicitWidth + Theme.space.sm + date.implicitWidth + countW
    implicitHeight: stacked ? time.implicitHeight + date.implicitHeight : time.implicitHeight

    SwapText {
        id: time

        x: root.stacked ? Math.round((root.width - width) / 2) : 0
        width: implicitWidth
        height: implicitHeight
        text: root.fake.time
        font: root.stacked ? Theme.type.display : root.compact ? (root.strong ? Theme.type.labelStrong : Theme.type.label) : Theme.type.title
        color: root.timeColor
    }
    SwapText {
        id: date

        x: root.stacked ? Math.round((root.width - width) / 2) : time.width + Theme.space.sm
        // Inline, on the same baseline as the time.
        y: root.stacked ? time.height : time.baselineOffset - baselineOffset
        width: implicitWidth
        height: implicitHeight
        text: root.compact ? root.fake.dateShort : root.fake.date
        font: root.compact ? (root.strong ? Theme.type.labelStrong : Theme.type.label) : (root.strong ? Theme.type.bodyStrong : Theme.type.body)
        color: root.dateColor
    }

    // The timer: a stopwatch and the time left, tabular.
    Row {
        id: count

        x: time.width + Theme.space.sm + date.width + Theme.space.sm
        y: time.baselineOffset - countText.baselineOffset
        spacing: Theme.space.xs
        opacity: Math.max(0, Math.min(1, countShow.value))
        visible: opacity > 0

        SymbolIcon {
            size: 14
            name: "timer"
            color: root.dateColor
            anchors.verticalCenter: parent.verticalCenter
        }
        Text {
            id: countText

            text: root.countdown !== "" ? root.countdown : root._lastCount
            font: root.compact ? (root.strong ? Theme.type.labelStrong : Theme.type.label) : (root.strong ? Theme.type.bodyStrong : Theme.type.body)
            color: root.dateColor
            renderType: Theme.textRenderType
        }
    }
}
