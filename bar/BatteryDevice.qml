import QtQuick
import qs.i18n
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
// Apagado (`dev.off`, Ferox 2026-11-11): atenuado (Theme.mutedOpacity), en
// Theme.textMuted, con la última lectura. Con el mouse encima, el
// porcentaje cruza a las horas de uso hasta la próxima carga (`dev.hours`,
// la estimación del widget de pilas): "~45m", "~8h", "~3d", o "ya"; entra
// en el mismo ancho reservado, así no empuja a nadie.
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
    readonly property bool off: !!(dev && dev.off)
    readonly property color tone: !dev || off ? Theme.textMuted : dev.charging ? Theme.accent : level <= Services.Batteries.low ? Theme.warning : Theme.text
    readonly property string kind: dev ? dev.kind : "other"
    // El ícono de cada tipo ("other" usa la pila).
    readonly property string iconName: kind === "mouse" ? "mouse" : kind === "headset" ? "headset" : kind === "keyboard" ? "keyboard" : kind === "gamepad" ? "gamepad" : kind === "phone" ? "phone" : "battery"

    readonly property real ring: Theme.hitTarget - Theme.space.sm
    // Lo que ocupa entero (el dueño lo usa para ubicar a los vecinos).
    readonly property real devWidth: ring + Theme.space.xs + widest.implicitWidth

    implicitWidth: devWidth
    implicitHeight: Theme.hitTarget
    opacity: fade.value * dim.value
    visible: fade.value > 0.01

    Spring {
        id: fade
        token: root.shown ? Motion.smooth : Motion.smoothExit
        to: root.shown ? 1 : 0
        fade: true
    }
    Spring {
        id: dim
        token: Motion.smooth
        to: root.off ? Theme.mutedOpacity : 1
        fade: true
    }
    // Horas hasta la próxima carga, en corto (cabe en "100 %").
    readonly property string remaining: {
        const h = dev ? dev.hours : -1;
        if (typeof h !== "number" || h < 0)
            return "";
        if (h <= 0)
            return I18n.trc("battery", "now");
        if (h < 1)
            return `~${Math.max(5, Math.round(h * 12) * 5)}m`;
        if (h < 24)
            return `~${Math.round(h)}h`;
        return h >= 99 * 24 ? "~99d" : `~${Math.round(h / 24)}d`;
    }
    HoverHandler {
        id: hover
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
        text: !root.dev ? "–" : hover.hovered && root.remaining !== "" ? root.remaining : `${Math.round(root.level * 100)} %`
        font: Theme.type.label
        color: root.tone
    }
}
