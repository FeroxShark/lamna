import QtQuick
import qs.debug
import qs.motion
import qs.theme

// A draggable value between `from` and `to` (SMOOTHNESS §3.6 and §4).
//
//     Slider {
//         from: 0; to: 1; step: 0.01
//         value: thing.level
//         onMoved: v => thing.level = v
//     }
//
// It does not store the value: it signals `moved` and the owner writes it.
// While dragging, the thumb follows the pointer 1:1 and the value jumps by
// `step`; if the value changes from outside, the thumb travels to the new
// spot. With focus, the arrows move one step at a time.
Item {
    id: root

    property real from: 0
    property real to: 1
    property real step: 0.01
    property real value: 0
    // Decimals the value is rounded to.
    property int decimals: 2
    // Below this value it paints as a warning, and the limit is marked on the
    // rail. NaN = no mark.
    property real warnBelow: NaN
    // Above this value the filled stretch past it paints as a warning (the
    // mixer: 100 to 150 %). NaN = no stretch.
    property real warnAbove: NaN
    // Color of the fill and the thumb (the volume control tints it with the
    // level during the volume popup).
    property color fill: Theme.accent

    readonly property bool hovered: area.containsMouse
    readonly property bool pressed: _dragging
    readonly property bool warned: value < warnBelow
    // The value where the thumb is on this frame: so the number next to it
    // travels with it instead of changing abruptly.
    readonly property real shownValue: _snap(from + pos.value * (to - from))

    signal moved(real value)
    // Double click on the rail (the mixer goes back to 100 % with it).
    signal doubleClicked()

    property bool _dragging: false
    property real _dragFraction: 0
    // Where the thumb was grabbed, measured from its center.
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
    // Measures what the owner does in onMoved (Debug.active).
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

    // Thumb position, 0 to 1. While dragging the destination is the pointer;
    // on release, the rounded value.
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
            // Grabbed by the thumb, it is carried from where it was touched.
            // On the rail, the thumb travels to the pointer and then follows.
            const onThumb = Math.abs(mouse.x - root._thumbCenter) <= root._thumbSize;
            root._grab = onThumb ? mouse.x - root._thumbCenter : 0;
            root._drag(mouse.x);
            root._dragging = true;
        }
        onPositionChanged: mouse => {
            if (!root._dragging)
                return;
            // Destination and value shift by the same amount: it follows the
            // pointer 1:1 even if still arriving from where it was.
            const before = root._dragFraction;
            root._drag(mouse.x);
            pos.shift(root._dragFraction - before);
        }
        onReleased: root._dragging = false
        onCanceled: root._dragging = false
        onDoubleClicked: root.doubleClicked()
    }

    // Rail. Goes end to end; the thumb's center travels `_travel`.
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
        // The fill, up to the thumb.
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
        // The stretch above warnAbove, up to the thumb.
        Rectangle {
            readonly property real start: root._thumbSize / 2 + root._toFraction(root.warnAbove) * root._travel

            visible: root.warnAbove > root.from && root.warnAbove < root.to
            x: start
            width: Math.max(0, root._thumbCenter - start)
            height: parent.height
            radius: height / 2
            color: Theme.warning
        }
        // Mark where the warning starts.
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

    // Thumb. The halo is Pressable's feedback: hover + press.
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
        // Keyboard focus: the same ring across the shell.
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
