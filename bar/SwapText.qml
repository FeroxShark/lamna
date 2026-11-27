import QtQuick
import qs.motion
import qs.theme

// Text that changes with a crossfade instead of a hard swap (SMOOTHNESS
// §3.4). For the time and date: with tabular digits the width does not move.
//
//     SwapText { text: clock.time; font: Theme.type.title }
Item {
    id: root

    property string text
    property font font: Theme.type.body
    property color color: Theme.text
    // With elide, the owner sets the width (`width`) and the text is cut.
    property int elide: Text.ElideNone

    implicitWidth: Math.ceil(_onB ? b.implicitWidth : a.implicitWidth)
    implicitHeight: Math.ceil(a.implicitHeight)
    baselineOffset: a.baselineOffset

    // Which of the two faces shows the current text.
    property bool _onB: false
    property bool _ready: false

    onTextChanged: {
        if (!_ready)
            return;
        // The leaving face keeps its color and the entering one follows the
        // current color: a number that changes color (GamerStats) does so
        // with the same crossfade.
        const outgoing = _onB ? b : a;
        const incoming = _onB ? a : b;
        outgoing.color = outgoing.color;
        incoming.text = text;
        incoming.color = Qt.binding(() => root.color);
        _onB = !_onB;
    }
    Component.onCompleted: {
        a.text = text;
        _ready = true;
    }

    // Crossfade progress: 0 = `a` is visible, 1 = `b` is visible.
    Spring {
        id: swap

        token: Motion.smooth
        fade: true
        to: root._onB ? 1 : 0
    }

    Text {
        id: a

        width: root.elide === Text.ElideNone ? implicitWidth : root.width
        elide: root.elide
        font: root.font
        color: root.color
        renderType: Theme.textRenderType
        opacity: 1 - swap.value
    }
    Text {
        id: b

        width: root.elide === Text.ElideNone ? implicitWidth : root.width
        elide: root.elide
        font: root.font
        color: root.color
        renderType: Theme.textRenderType
        opacity: swap.value
    }
}
