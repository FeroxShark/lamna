// i18n: no
import QtQuick
import qs.theme

// Texto que pasa del color normal al que va sobre el acento, sin swap.
Item {
    property string text
    property font font: Theme.type.label
    property color color: Theme.text
    // 0 = color normal, 1 = sobre el acento.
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
