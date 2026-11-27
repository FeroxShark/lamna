import QtQuick
import qs.theme

// The volume OSD inside an unrevealed pill (Ferox's request 2026-10-07): the
// speaker, a small bar with the level and the number. It animates nothing of
// its own: the owner (BarA) passes level and mute already by spring, the fade
// in and out in `opacity`, and shrinks it with a Scale while the glass grows
// (Theme.osdScale).
//
// Everything is drawn `zoom` times bigger (icon, bar, air and text, which goes
// with the pixelSize multiplied and not scaled): with the OSD fully grown the
// owner leaves it at scale 1 and it arrives sharp.
//
// The bar fill takes the level color (Theme.levelColor): cold at the bottom,
// the accent at half, warm near 100 %, and gray on mute. The scale goes up to
// `max` (Audio.volumeMax, 150 %; more if another app went past) and the part
// above 100 % is painted separately, from warning to critical, like the slider
// (Slider.warnAbove). On mute the speaker crossfades with the crossed one and
// bar and number also drop to Theme.mutedOpacity, as in VolumeControl.
//
// With `mic` at 1 it is the microphone OSD (Ferox's request 2026-10-07): the
// microphone (crossed out on mute, in the warning color), and bar and number
// with the microphone level; on mute the fill goes to warning instead of gray
// and does not dim. The owner passes the microphone level and mute in `level`
// and `muted`.
//
//     VolumeOsd { level: level.value; muted: mute.value; mic: isMic.value; zoom: Theme.osdScale; width: ...; height: ... }
Item {
    id: root

    // The volume, already by spring: 0 to 1, or more.
    property real level: 0
    // How far the bar scale reaches (1 = 100 %).
    property real max: 1
    // 0 = playing, 1 = muted (by spring, with fade).
    property real muted: 0
    // 0 = volume, 1 = microphone (by spring: crossfades the icons).
    property real mic: 0
    // How many times bigger everything is drawn.
    property real zoom: 1
    // The longest the bar can be: in a wide pill it does not stretch
    // end to end.
    readonly property real maxBarWidth: Theme.space.xxl * 3 * zoom

    // The microphone does not exceed 100 % by itself: its scale goes back to
    // 1.
    readonly property real range: Math.max(max + (1 - max) * mic, level)
    readonly property real dim: 1 - muted * (1 - mic) * (1 - Theme.mutedOpacity)
    // Up to 100 %, the level color; the excess part, that of its end, which
    // already starts at warning. The muted microphone goes to warning.
    readonly property color fill: Theme.mix(Theme.levelColor(Math.min(1, level), muted),
                                            Theme.mix(Theme.levelColor(Math.min(1, level), 0), Theme.warning, muted), mic)
    readonly property color overFill: Theme.mix(Theme.levelColor(Math.max(Theme.levelWarnAt, level), muted),
                                                Theme.mix(Theme.levelColor(Math.max(Theme.levelWarnAt, level), 0), Theme.warning, muted), mic)
    readonly property int spacing: Math.round(Theme.space.sm * zoom)
    readonly property font numberFont: Theme.font(Math.round(Theme.type.label.pixelSize * zoom), Theme.type.label.weight)
    // Width reserved for the longest number: it does not move the bar.
    readonly property real numberW: Math.ceil(widest.advanceWidth)
    readonly property real iconW: on.box * zoom
    readonly property real barW: Math.max(0, Math.min(maxBarWidth, width - iconW - numberW - spacing * 2))
    readonly property real groupW: iconW + spacing * 2 + barW + numberW

    implicitHeight: Theme.hitTarget * zoom

    TextMetrics {
        id: widest
        font: root.numberFont
        text: "150"
    }

    // Centered in what it is given.
    Item {
        x: Math.round((root.width - root.groupW) / 2)
        width: root.groupW
        height: root.height

        Item {
            id: icon

            width: root.iconW
            height: root.iconW
            anchors.verticalCenter: parent.verticalCenter

            // The two icons crossfade: it never changes abruptly. They are
            // strokes: enlarged they stay sharp.
            Icon {
                id: on
                name: "volume"
                opacity: (1 - root.muted) * (1 - root.mic)
                scale: root.zoom
                transformOrigin: Item.TopLeft
            }
            Icon {
                name: "volumeOff"
                opacity: root.muted * (1 - root.mic)
                scale: root.zoom
                transformOrigin: Item.TopLeft
            }
            Icon {
                name: "mic"
                opacity: (1 - root.muted) * root.mic
                scale: root.zoom
                transformOrigin: Item.TopLeft
            }
            Icon {
                name: "micOff"
                color: Theme.warning
                opacity: root.muted * root.mic
                scale: root.zoom
                transformOrigin: Item.TopLeft
            }
        }
        Item {
            x: root.iconW + root.spacing
            width: root.barW
            height: Theme.space.xs * root.zoom
            anchors.verticalCenter: parent.verticalCenter
            opacity: root.dim

            Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: Theme.track
            }
            Rectangle {
                width: parent.width * Math.min(1, root.level) / root.range
                height: parent.height
                radius: height / 2
                color: root.fill
            }
            // The part above 100 %.
            Rectangle {
                readonly property real start: parent.width / root.range

                visible: root.level > 1
                x: start
                width: Math.max(0, parent.width * root.level / root.range - start)
                height: parent.height
                radius: height / 2
                color: root.overFill
            }
        }
        Text {
            x: root.iconW + root.spacing * 2 + root.barW
            width: root.numberW
            height: root.height
            horizontalAlignment: Text.AlignRight
            verticalAlignment: Text.AlignVCenter
            text: Math.round(root.level * 100)
            font: root.numberFont
            color: Theme.text
            opacity: root.dim
            renderType: Theme.textRenderType
        }
    }
}
