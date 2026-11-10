import QtQuick
import QtQuick.Shapes
import qs.motion
import qs.theme
import qs.services as Services

// Un periférico en la pieza "bateria" (BatteryChip): el ícono de su tipo
// dentro de un anillo que se llena con el nivel, y al lado el porcentaje en
// dígitos tabulares, con el ancho reservado para "100 %" (cambiar de número
// no mueve a los vecinos). El nivel se lee dos veces: el arco y el número.
// Color: texto normal; bajo `Services.Bateria.low`, Theme.warning; cargando,
// el acento. Solo se ve: los datos son de Services.Bateria.
//
//     BatteryDevice { dev: Services.Bateria.devices[0]; shown: true }
//
// `shown` es el fade del dueño (nace en 0 y sube con un resorte; el dueño lo
// baja para plegarlo). Sin tooltip: el proyecto no tiene ese mecanismo.
Item {
    id: root

    // { name, kind, level (0..1), charging }, o null.
    property var dev: null
    // El dueño lo pone en true para que entre, en false para que se pliegue.
    property bool shown: false

    readonly property real level: dev ? Math.max(0, Math.min(1, dev.level)) : 0
    readonly property color tone: !dev ? Theme.textMuted : dev.charging ? Theme.accent : level <= Services.Bateria.low ? Theme.warning : Theme.text
    readonly property string kind: dev ? dev.kind : "other"
    // El ícono de cada tipo ("other" usa la pila).
    readonly property string iconName: kind === "mouse" ? "mouse" : kind === "headset" ? "headset" : kind === "keyboard" ? "keyboard" : kind === "gamepad" ? "gamepad" : kind === "phone" ? "phone" : "battery"

    readonly property real ring: Theme.hitTarget - Theme.space.sm
    // Lo que ocupa entero (el dueño lo usa para ubicar a los vecinos).
    readonly property real devWidth: ring + Theme.space.xs + widest.implicitWidth

    implicitWidth: devWidth
    implicitHeight: Theme.hitTarget
    opacity: fade.value
    visible: fade.value > 0.01

    Spring {
        id: fade
        token: root.shown ? Motion.smooth : Motion.smoothExit
        to: root.shown ? 1 : 0
        fade: true
    }
    Spring {
        id: fill
        token: Motion.smooth
        to: root.level
    }

    Shape {
        id: gauge

        readonly property real r: (root.ring - Theme.focusWidth) / 2

        x: 0
        y: (root.height - root.ring) / 2
        width: root.ring
        height: root.ring
        preferredRendererType: Shape.CurveRenderer

        // La pista: el anillo entero, apenas visible.
        ShapePath {
            strokeColor: Theme.track
            strokeWidth: Theme.focusWidth
            fillColor: "transparent"

            PathAngleArc {
                centerX: root.ring / 2
                centerY: root.ring / 2
                radiusX: gauge.r
                radiusY: gauge.r
                startAngle: -90
                sweepAngle: 359.9
            }
        }
        // El nivel: arranca arriba y gira a la derecha.
        ShapePath {
            strokeColor: root.tone
            strokeWidth: Theme.focusWidth
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap

            PathAngleArc {
                centerX: root.ring / 2
                centerY: root.ring / 2
                radiusX: gauge.r
                radiusY: gauge.r
                startAngle: -90
                sweepAngle: Math.max(0.1, 359.9 * fill.value)
            }
        }
    }
    Icon {
        x: (root.ring - width) / 2
        y: (root.height - height) / 2
        name: root.iconName
        color: root.tone
    }
    // Reserva el ancho del más largo.
    Text {
        id: widest

        visible: false
        text: "100 %"
        font: Theme.type.label
    }
    SwapText {
        x: root.ring + Theme.space.xs
        y: (root.height - height) / 2
        width: implicitWidth
        height: implicitHeight
        text: root.dev ? `${Math.round(root.level * 100)} %` : "–"
        font: Theme.type.label
        color: root.tone
    }
}
