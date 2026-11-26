import QtQuick
import qs.debug
import qs.motion
import qs.theme

// Un valor entre `from` y `to` que se arrastra (SMOOTHNESS §3.6 y §4).
//
//     Slider {
//         from: 0; to: 1; step: 0.01
//         value: algo.valor
//         onMoved: v => algo.valor = v
//     }
//
// No guarda el valor: avisa con `moved` y el dueño lo escribe. Al arrastrar,
// el thumb sigue al puntero 1:1 y el valor va saltando de a `step`; si el
// valor cambia desde afuera, el thumb viaja hasta el lugar nuevo. Con el foco,
// las flechas mueven de a un paso.
Item {
    id: root

    property real from: 0
    property real to: 1
    property real step: 0.01
    property real value: 0
    // Decimales con los que se redondea el valor.
    property int decimals: 2
    // Por debajo de este valor se pinta como advertencia, y el límite queda
    // marcado en el riel. NaN = sin marca.
    property real warnBelow: NaN
    // Por encima de este valor el tramo llenado que lo pasa se pinta de
    // advertencia (el mixer: de 100 a 150 %). NaN = sin tramo.
    property real warnAbove: NaN
    // Color de lo llenado y del thumb (el control de volumen lo tiñe con el
    // nivel durante el aviso de volumen).
    property color fill: Theme.accent

    readonly property bool hovered: area.containsMouse
    readonly property bool pressed: _dragging
    readonly property bool warned: value < warnBelow
    // El valor donde está el thumb en este frame: para que el número que lo
    // acompaña viaje con él en vez de cambiar de golpe.
    readonly property real shownValue: _snap(from + pos.value * (to - from))

    signal moved(real value)
    // Doble click sobre el riel (el mixer vuelve a 100 % con eso).
    signal doubleClicked()

    property bool _dragging: false
    property real _dragFraction: 0
    // Dónde se agarró el thumb, medido desde su centro.
    property real _grab: 0

    readonly property real _thumbSize: Theme.space.lg
    readonly property real _travel: Math.max(1, width - _thumbSize)
    readonly property real _fraction: _toFraction(value)
    readonly property real _thumbCenter: _thumbSize / 2 + pos.value * _travel

    function _toFraction(v: real): real {
        return to > from ? Math.max(0, Math.min(1, (v - from) / (to - from))) : 0;
    }
    function _snap(v: real): real {
        const snapped = from + Math.round((v - from) / step) * step;
        return Number(Math.max(from, Math.min(to, snapped)).toFixed(decimals));
    }
    function _drag(mouseX: real) {
        _dragFraction = Math.max(0, Math.min(1, (mouseX - _grab - _thumbSize / 2) / _travel));
        const v = _snap(from + _dragFraction * (to - from));
        if (v !== value)
            _emitMoved(v);
    }
    function _nudge(steps: int) {
        const v = _snap(value + steps * step);
        if (v !== value)
            _emitMoved(v);
    }
    // Mide lo que hace el dueño en onMoved (Debug.active).
    function _emitMoved(v: real) {
        const t0 = Debug.mark();
        moved(v);
        Debug.elapsed("Slider.moved", t0, objectName); // i18n: no
    }

    implicitWidth: Theme.space.xxl * 6
    implicitHeight: Theme.hitTarget
    activeFocusOnTab: true

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Left || event.key === Qt.Key_Down)
            _nudge(-1);
        else if (event.key === Qt.Key_Right || event.key === Qt.Key_Up)
            _nudge(1);
        else
            return;
        event.accepted = true;
    }

    // Posición del thumb, de 0 a 1. Mientras se arrastra el destino es el
    // puntero; al soltar, el valor redondeado.
    Spring {
        id: pos
        objectName: "Slider.thumb"
        token: Motion.snappy
        to: root._dragging ? root._dragFraction : root._fraction
    }
    Spring {
        id: hover
        token: root.hovered || root._dragging ? Motion.snappy : Motion.hoverLeave
        to: root.hovered || root._dragging ? 1 : 0
        fade: true
    }
    Spring {
        id: press
        token: root._dragging ? Motion.snappy : Motion.snappyExit
        to: root._dragging ? 1 : 0
        fade: true
    }
    Spring {
        id: focusRing
        token: Motion.snappy
        to: root.activeFocus ? 1 : 0
        fade: true
    }
    Spring {
        id: warn
        token: Motion.snappy
        to: root.warned ? 1 : 0
        fade: true
    }

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        preventStealing: true
        onPressed: mouse => {
            // Agarrado del thumb, se lo lleva desde donde se lo tocó. En el
            // riel, el thumb viaja hasta el puntero y después lo sigue.
            const onThumb = Math.abs(mouse.x - root._thumbCenter) <= root._thumbSize;
            root._grab = onThumb ? mouse.x - root._thumbCenter : 0;
            root._drag(mouse.x);
            root._dragging = true;
        }
        onPositionChanged: mouse => {
            if (!root._dragging)
                return;
            // El destino y el valor se corren lo mismo: sigue al puntero
            // 1:1 aunque todavía esté llegando desde donde estaba.
            const before = root._dragFraction;
            root._drag(mouse.x);
            pos.shift(root._dragFraction - before);
        }
        onReleased: root._dragging = false
        onCanceled: root._dragging = false
        onDoubleClicked: root.doubleClicked()
    }

    // Riel. Va de punta a punta; el centro del thumb recorre `_travel`.
    Item {
        id: rail

        width: parent.width
        height: Theme.space.xs
        anchors.verticalCenter: parent.verticalCenter

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: Theme.track
        }
        // Lo llenado, hasta el thumb.
        Rectangle {
            width: root._thumbCenter
            height: parent.height
            radius: height / 2
            color: root.fill

            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: Theme.warning
                opacity: warn.value
            }
        }
        // El tramo por encima de warnAbove, hasta el thumb.
        Rectangle {
            readonly property real start: root._thumbSize / 2 + root._toFraction(root.warnAbove) * root._travel

            visible: root.warnAbove > root.from && root.warnAbove < root.to
            x: start
            width: Math.max(0, root._thumbCenter - start)
            height: parent.height
            radius: height / 2
            color: Theme.warning
        }
        // Marca desde dónde empieza la advertencia.
        Rectangle {
            visible: root.warnBelow > root.from
            x: Math.round(root._thumbSize / 2 + root._toFraction(root.warnBelow) * root._travel - width / 2)
            width: Theme.focusWidth
            height: Theme.space.md
            anchors.verticalCenter: parent.verticalCenter
            radius: width / 2
            color: Theme.warning
        }
    }

    // Thumb. El halo es el mismo feedback de Pressable: hover + press.
    Item {
        id: thumb

        readonly property real rest: pos.value * root._travel

        x: pos.running || root._dragging ? rest : Math.round(rest)
        width: root._thumbSize
        height: width
        anchors.verticalCenter: parent.verticalCenter

        Rectangle {
            anchors.centerIn: parent
            width: Theme.hitTarget
            height: width
            radius: width / 2
            color: Theme.hoverTint
            opacity: hover.value
        }
        Rectangle {
            anchors.centerIn: parent
            width: Theme.hitTarget
            height: width
            radius: width / 2
            color: Theme.pressTint
            opacity: press.value
        }
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: root.fill
            scale: Motion.pressAt(press.value)

            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: Theme.warning
                opacity: warn.value
            }
        }
        // Foco de teclado: el mismo anillo en todo el shell.
        Rectangle {
            anchors.centerIn: parent
            width: Theme.hitTarget
            height: width
            radius: width / 2
            color: "transparent"
            border.width: Theme.focusWidth
            border.color: Theme.accent
            opacity: focusRing.value
        }
    }
}
