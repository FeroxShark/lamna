import QtQuick
import qs.motion
import qs.theme

// A Material Symbols icon by ligature name. When `name` changes it crossfades
// the old one into the new one with a `snappy` fade (never a hard swap).
Item {
    id: root

    property string name
    property int size: Theme.space.xl - Theme.space.xs
    property color color: Theme.text

    // Which glyph is showing: A or B.
    property bool _useA: true
    property string _a: name
    property string _b: ""

    implicitWidth: size
    implicitHeight: size

    onNameChanged: {
        if (_useA) {
            _b = name;
            _useA = false;
        } else {
            _a = name;
            _useA = true;
        }
    }

    Spring {
        id: mix
        token: Motion.snappy
        to: root._useA ? 1 : 0
        fade: true
    }

    Glifo {
        text: root._a
        opacity: Math.max(0, Math.min(1, mix.value))
    }
    Glifo {
        text: root._b
        opacity: 1 - Math.max(0, Math.min(1, mix.value))
    }

    component Glifo: Text {
        anchors.centerIn: parent
        visible: opacity > 0
        color: root.color
        renderType: Text.CurveRendering
        font.family: Theme.symbolFamily
        font.pixelSize: root.size
        font.variableAxes: ({
                "FILL": 1,
                "wght": 400,
                "opsz": Math.max(20, Math.min(48, root.size))
            })
    }
}
