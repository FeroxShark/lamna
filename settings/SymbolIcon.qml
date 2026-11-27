import QtQuick
import qs.motion
import qs.theme

// A Material Symbols icon (Theme.symbolFamily) by ligature name:
//
//     SymbolIcon { name: "palette"; size: 20; filled: true }
//
// `filled` crossfades the outline with the fill with a `snappy` fade (the chosen
// section fills in), so there is no hard swap. Two fixed texts and not the
// animated FILL axis: each axis value would be a new font per frame.
Item {
    id: root

    property string name
    property int size: Theme.space.xl - Theme.space.xs
    property bool filled: false
    property color color: Theme.text

    implicitWidth: size
    implicitHeight: size

    Spring {
        id: fill
        token: Motion.snappy
        to: root.filled ? 1 : 0
        fade: true
    }

    Glifo {
        fill: 0
        opacity: 1 - Math.max(0, Math.min(1, fill.value))
    }
    Glifo {
        fill: 1
        opacity: Math.max(0, Math.min(1, fill.value))
    }

    component Glifo: Text {
        property int fill

        anchors.centerIn: parent
        visible: opacity > 0
        text: root.name
        color: root.color
        renderType: Text.CurveRendering
        font.family: Theme.symbolFamily
        font.pixelSize: root.size
        font.variableAxes: ({
                "FILL": fill,
                "wght": 400,
                "opsz": Math.max(20, Math.min(48, root.size))
            })
    }
}
