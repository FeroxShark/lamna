import QtQuick
import qs.motion
import qs.theme

// Texto que cambia con un crossfade en vez de un swap seco (SMOOTHNESS §3.4).
// Para la hora y la fecha: con dígitos tabulares el ancho no se mueve.
//
//     SwapText { text: reloj.hora; font: Theme.type.title }
Item {
    id: root

    property string text
    property font font: Theme.type.body
    property color color: Theme.text
    // Con elide, el ancho lo pone el dueño (`width`) y el texto se corta.
    property int elide: Text.ElideNone

    implicitWidth: Math.ceil(_onB ? b.implicitWidth : a.implicitWidth)
    implicitHeight: Math.ceil(a.implicitHeight)
    baselineOffset: a.baselineOffset

    // Cuál de las dos caras muestra el texto actual.
    property bool _onB: false
    property bool _ready: false

    onTextChanged: {
        if (!_ready)
            return;
        // La cara que se va se queda con su color y la que entra sigue el
        // de ahora: un número que cambia de color (GamerStats) lo cambia con
        // el mismo crossfade.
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

    // Progreso del crossfade: 0 = se ve `a`, 1 = se ve `b`.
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
