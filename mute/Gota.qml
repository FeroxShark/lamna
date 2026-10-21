import QtQuick
import QtQuick.Shapes
import qs.theme
import qs.motion

// La gota que cae de la píldora con el micrófono tachado (maqueta). Nace
// adentro de la píldora: `progress` 0 la deja toda arriba del borde de abajo
// (el contenedor recorta ahí), 1 la deja colgando; con resorte rebotón pasa
// de 1 y vuelve. Es el único deleite a la vez (SMOOTHNESS §3).
//
// El cuello se pega a la píldora con un filete cóncavo, la barriga es una
// elipse; todo es un solo trazo, así que el vidrio no se duplica donde se
// juntan. `ripple` (0..1) es el anillo que sale una sola vez al terminar de
// caer (variante 1).
//
//     Gota { variant: 0; progress: caida.value; ripple: onda.value }
Item {
    id: root

    property int variant: 0
    property real progress: 0
    property real ripple: 0

    readonly property real cx: width / 2
    // Ancho del cuello pegado a la píldora y del hueco más fino.
    readonly property real neck: 18
    // Forma de la barriga y cuánto baja el centro, por variante.
    readonly property real rx: [25, 27, 21][variant]
    readonly property real ry: [25, 27, 35][variant]
    readonly property real depth: [58, 64, 80][variant]
    readonly property real cy: -ry + progress * (depth + ry)
    readonly property real waist: rx * (0.30 + 0.12 * Math.max(0, Math.min(1, progress)))
    readonly property real joinY: Math.max(1, cy - ry * Math.sqrt(1 - (waist / rx) * (waist / rx)))
    readonly property real content: Math.max(0, Math.min(1, (progress - 0.55) / 0.4))

    clip: true

    // Resplandor rojo bajo la barriga (solo la variante 1 lo lleva fuerte).
    Shape {
        visible: root.variant !== 2
        opacity: root.content
        ShapePath {
            strokeColor: "transparent"
            fillGradient: RadialGradient {
                centerX: root.cx
                centerY: root.cy
                centerRadius: root.variant === 1 ? 70 : 52
                focalX: root.cx
                focalY: root.cy
                GradientStop { position: 0; color: Theme.alpha(Theme.critical, root.variant === 1 ? 0.42 : 0.22) }
                GradientStop { position: 1; color: Theme.alpha(Theme.critical, 0) }
            }
            PathRectangle { x: 0; y: 0; width: root.width; height: root.height }
        }
    }

    // El cuerpo. Tres Shape, uno por variante: comparten la geometría.
    component Cuerpo: Shape {
        id: body

        property color fill
        property color stroke: "transparent"
        property real strokeW: 0
        property alias gradient: path.fillGradient

        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            id: path
            fillColor: body.fill
            strokeColor: body.stroke
            strokeWidth: body.strokeW
            joinStyle: ShapePath.RoundJoin
            startX: root.cx - root.neck
            startY: -6
            PathLine { x: root.cx - root.neck; y: 0 }
            PathQuad { x: root.cx - root.waist; y: root.joinY; controlX: root.cx - root.waist; controlY: root.joinY * 0.28 }
            PathArc {
                x: root.cx + root.waist
                y: root.joinY
                radiusX: root.rx
                radiusY: root.ry
                direction: PathArc.Counterclockwise
                useLargeArc: true
            }
            PathQuad { x: root.cx + root.neck; y: 0; controlX: root.cx + root.waist; controlY: root.joinY * 0.28 }
            PathLine { x: root.cx + root.neck; y: -6 }
        }
    }

    // 0: vidrio con tinte rojo y contorno.
    Cuerpo {
        visible: root.variant === 0
        fill: Theme.alpha(Theme.mix(Theme.surface, Theme.critical, 0.30), 0.62)
        stroke: Theme.criticalOutline
        strokeW: Theme.outlineWidth
    }
    // 1: lleno de rojo, más claro arriba; el ícono va oscuro.
    Cuerpo {
        visible: root.variant === 1
        fill: Theme.critical
        gradient: LinearGradient {
            x1: 0
            y1: root.cy - root.ry
            x2: 0
            y2: root.cy + root.ry
            GradientStop { position: 0; color: Theme.mix(Theme.critical, Theme.stripLight, 0.28) }
            GradientStop { position: 1; color: Theme.mix(Theme.critical, Theme.surface, 0.32) }
        }
    }
    // 2: opaca y oscura, con contorno rojo pleno.
    Cuerpo {
        visible: root.variant === 2
        fill: Theme.material.opaque
        stroke: Theme.critical
        strokeW: Theme.outlineWidth + 0.5
    }

    // Brillo de arriba a la izquierda (0 y 1).
    Rectangle {
        visible: root.variant !== 2
        x: root.cx - root.rx * 0.62
        y: root.cy - root.ry * 0.72
        width: root.rx * 0.5
        height: root.ry * 0.22
        radius: height / 2
        rotation: -28
        color: Theme.alpha(Theme.stripLight, root.variant === 1 ? 0.45 : 0.16)
        opacity: root.content
    }

    // Anillo que sale una vez (1).
    Rectangle {
        visible: root.variant === 1 && root.ripple > 0
        readonly property real r: root.rx * (1 + 2.6 * root.ripple)
        x: root.cx - r
        y: root.cy - r
        width: r * 2
        height: r * 2
        radius: r
        color: "transparent"
        border.width: Theme.outlineWidth
        border.color: Theme.alpha(Theme.critical, 0.55 * (1 - root.ripple))
    }

    // El micrófono tachado.
    Item {
        x: root.cx - width / 2
        y: root.cy - height / 2 - (root.variant === 2 ? 9 : 0)
        width: 24
        height: 24
        opacity: root.content
        Icon {
            name: "micOff"
            color: root.variant === 1 ? Theme.surface : root.variant === 2 ? Theme.critical : Theme.text
            scale: 1.5
            transformOrigin: Item.TopLeft
        }
    }

    // Silencio: cinco rayitas planas donde iría el nivel (2).
    Row {
        visible: root.variant === 2
        x: root.cx - width / 2
        y: root.cy + 14
        spacing: 3
        opacity: root.content
        Repeater {
            model: 5
            Rectangle {
                width: 3
                height: 2
                radius: 1
                color: Theme.alpha(Theme.critical, 0.85)
            }
        }
    }
}
