import QtQuick
import qs.motion
import qs.theme

// Un ícono de Material Symbols (Theme.symbolFamily) por nombre de ligadura:
//
//     Simbolo { name: "palette"; size: 20; filled: true }
//
// `filled` cruza el trazo con el relleno con un fade `snappy` (la sección
// elegida se rellena), así no hay swap seco. Son dos textos fijos y no el
// eje FILL animado: cada valor del eje sería una fuente nueva por frame.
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
