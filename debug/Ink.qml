// i18n: no
import QtQuick
import qs.theme

// Text that goes from the normal color to the on-accent one, without a swap.
Item {
    property string text
    property font font: Theme.type.label
    property color color: Theme.text
    // 0 = normal color, 1 = on the accent.
    property real mix: 0

    implicitWidth: base.implicitWidth
    implicitHeight: base.implicitHeight
    baselineOffset: base.baselineOffset

    Label {
        id: base

        text: parent.text
        font: parent.font
        color: parent.color
        opacity: 1 - parent.mix
    }
    Label {
        text: parent.text
        font: parent.font
        color: Theme.accentText
        opacity: parent.mix
    }
}
