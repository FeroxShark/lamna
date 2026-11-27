import QtQuick
import qs.settings
import qs.motion
import qs.theme
import qs.ui

// The compact weather of the split pills (Proposal): the icon tinted by
// what is going on outside (rain in the low level blue, sun in the warm
// one, cloudy in gray) and the degrees, "rain 21°". `wide` (0..1, by a
// spring of the owner) adds the condition name ("Rain") beside it as far as
// it fits. Click: the hourly forecast (WeatherPopup).
//
//     WeatherChip { barData: barData; wide: 1; onClicked: popup.toggle() }
Pressable {
    id: root

    required property ProposalData barData
    // 0 = icon and degrees; 1 = also the condition name.
    property real wide: 1
    property bool popupOpen: false

    readonly property color tint: root.barData.tintOf(root.barData.symbol)
    readonly property real textW: Math.ceil(textM.advanceWidth)

    radius: height / 2
    padding: 0
    implicitHeight: Theme.hitTarget
    // Without and with the condition name (to measure the targets without
    // waiting for the spring).
    readonly property real narrowW: lead + icon.width + Theme.space.xs + degrees.implicitWidth + lead
    readonly property real wideW: narrowW + Theme.space.xs + textW
    implicitWidth: narrowW + wide * (Theme.space.xs + textW)
    readonly property real lead: Theme.space.sm

    TextMetrics {
        id: textM
        font: Theme.type.body
        text: root.barData.weatherText
    }

    // The chip stays "pressed" while the popup is open.
    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: Theme.activeFill
        opacity: root.popupOpen ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: Motion.scaled(120)
            }
        }
    }

    SymbolIcon {
        id: icon

        x: root.lead
        y: (root.height - height) / 2
        size: Theme.space.xl - Theme.space.xs
        name: root.barData.symbol
        color: root.tint
        filled: true
    }
    SwapText {
        id: degrees

        x: icon.x + icon.width + Theme.space.xs
        y: (root.height - height) / 2
        width: implicitWidth
        height: implicitHeight
        text: root.barData.weatherReady ? `${root.barData.degrees}°` : "–"
        font: Theme.type.title
        color: Theme.text
    }
    Text {
        x: degrees.x + degrees.width + Theme.space.xs
        y: (root.height - height) / 2
        text: root.barData.weatherText
        font: Theme.type.body
        color: Theme.textMuted
        renderType: Theme.textRenderType
        opacity: Math.max(0, Math.min(1, root.wide))
        visible: opacity > 0.01
    }
}
