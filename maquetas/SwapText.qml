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

    implicitWidth: Math.ceil(_onB ? b.implicitWidth : a.implicitWidth)
    implicitHeight: Math.ceil(a.implicitHeight)
    baselineOffset: a.baselineOffset

    // Cuál de las dos caras muestra el texto actual.
    property bool _onB: false
    property bool _ready: false

    onTextChanged: {
        if (!_ready)
            return;
        if (_onB)
            a.text = text;
        else
            b.text = text;
        _onB = !_onB;
    }
    Component.onCompleted: {
        a.text = text;
        _ready = true;
    }

    Text {
        id: a

        font: root.font
        color: root.color
        renderType: Theme.textRenderType
        opacity: root._onB ? 0 : 1

        Behavior on opacity {
            OpacityAnimator {
                duration: Motion.standard
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Motion.curveEnter
            }
        }
    }
    Text {
        id: b

        font: root.font
        color: root.color
        renderType: Theme.textRenderType
        opacity: root._onB ? 1 : 0

        Behavior on opacity {
            OpacityAnimator {
                duration: Motion.standard
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Motion.curveEnter
            }
        }
    }
}
