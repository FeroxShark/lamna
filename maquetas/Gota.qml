import QtQuick
import QtQuick.Shapes
import qs.theme
import qs.motion

// La gota de vidrio rojo que cae de la pastilla con el micrófono tachado
// (mute/). Nace adentro de la pastilla: `progress` 0 la deja toda arriba del
// borde de abajo (el contenedor recorta ahí), 1 la deja colgando; con
// resorte rebotón pasa de 1 y vuelve. Es el único deleite a la vez
// (SMOOTHNESS §3). Vive en la ventana de la pastilla para recibir su blur.
//
// El cuello se pega a la pastilla con un filete cóncavo, la barriga es una
// elipse; todo es un solo trazo, así que el vidrio no se duplica donde se
// juntan. Medidas: `Theme.muteDrop*`.
//
//     Gota { progress: caida.value }
Item {
    id: root

    property real progress: 0

    readonly property real cx: width / 2
    readonly property real neck: Theme.muteDropNeck
    readonly property real rx: Theme.muteDropRx
    readonly property real ry: Theme.muteDropRy
    readonly property real cy: -ry + progress * (Theme.muteDropDepth + ry)
    // El hueco más fino, entre el cuello y la barriga: se ensancha al caer.
    readonly property real waist: rx * (0.30 + 0.12 * Math.max(0, Math.min(1, progress)))
    readonly property real joinY: Math.max(1, cy - ry * Math.sqrt(1 - (waist / rx) * (waist / rx)))
    readonly property real content: Math.max(0, Math.min(1, (progress - Motion.dropContentFrom) / Motion.dropContentSpan))

    clip: true

    // Resplandor rojo bajo la barriga.
    Shape {
        opacity: root.content
        ShapePath {
            strokeColor: "transparent"
            fillGradient: RadialGradient {
                centerX: root.cx
                centerY: root.cy
                centerRadius: Theme.muteDropGlowRadius
                focalX: root.cx
                focalY: root.cy
                GradientStop { position: 0; color: Theme.alpha(Theme.critical, Theme.muteDropGlowAlpha) }
                GradientStop { position: 1; color: Theme.alpha(Theme.critical, 0) }
            }
            PathRectangle { x: 0; y: 0; width: root.width; height: root.height }
        }
    }

    // El cuerpo: vidrio con tinte rojo y contorno.
    Shape {
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: Theme.alpha(Theme.mix(Theme.surface, Theme.critical, Theme.muteDropTint), Theme.muteDropAlpha)
            strokeColor: Theme.criticalOutline
            strokeWidth: Theme.outlineWidth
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

    // Brillo de arriba a la izquierda.
    Rectangle {
        x: root.cx - root.rx * 0.62
        y: root.cy - root.ry * 0.72
        width: root.rx * 0.5
        height: root.ry * 0.22
        radius: height / 2
        rotation: -28
        color: Theme.alpha(Theme.stripLight, Theme.muteDropSheen)
        opacity: root.content
    }

    // El micrófono tachado.
    Item {
        x: root.cx - width / 2
        y: root.cy - height / 2
        width: 24
        height: 24
        opacity: root.content
        Icon {
            name: "micOff"
            color: Theme.text
            scale: Theme.muteDropIconScale
            transformOrigin: Item.TopLeft
        }
    }
}
