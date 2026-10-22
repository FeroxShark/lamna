import QtQuick
import QtQuick.Shapes
import qs.theme
import qs.motion

// La lengüeta de vidrio rojo que baja de la pastilla con el micrófono
// tachado (mute/). Nace adentro de la pastilla: `progress` 0 la deja toda
// arriba del borde de abajo (el contenedor recorta ahí), 1 la deja
// colgando; con resorte rebotón pasa de 1 y vuelve. Es el único deleite a
// la vez (SMOOTHNESS §3). Vive en la ventana de la pastilla para recibir su
// blur.
//
// Un solo trazo: filetes cóncavos que la pegan a la pastilla y esquinas de
// abajo redondeadas, así el vidrio no se duplica donde se juntan. Medidas:
// `Theme.muteDrop*`. El ícono es el de las maquetas, centrado en lo que
// asoma.
//
//     Gota { progress: caida.value }
Item {
    id: root

    property real progress: 0

    readonly property real cx: width / 2
    readonly property real hw: Theme.muteDropWidth / 2
    readonly property real depth: Theme.muteDropDepth
    readonly property real r: Theme.muteDropRadius
    readonly property real f: Theme.muteDropFillet
    // La forma llega 12 px arriba del borde para que, con el rebote, no
    // quede un hueco con la pastilla; el recorte la corta en el borde.
    readonly property real overlap: -12
    readonly property real shift: (progress - 1) * depth
    readonly property real content: Math.max(0, Math.min(1, (progress - Motion.dropContentFrom) / Motion.dropContentSpan))

    clip: true

    Shape {
        y: root.shift
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: Theme.alpha(Theme.mix(Theme.surface, Theme.critical, Theme.muteDropTint), Theme.muteDropAlpha)
            strokeColor: Theme.criticalOutline
            strokeWidth: Theme.outlineWidth
            joinStyle: ShapePath.RoundJoin
            startX: root.cx - root.hw - root.f
            startY: root.overlap
            PathLine { x: root.cx - root.hw - root.f; y: 0 }
            PathQuad { x: root.cx - root.hw; y: root.f; controlX: root.cx - root.hw; controlY: 0 }
            PathLine { x: root.cx - root.hw; y: root.depth - root.r }
            PathArc { x: root.cx - root.hw + root.r; y: root.depth; radiusX: root.r; radiusY: root.r; direction: PathArc.Counterclockwise }
            PathLine { x: root.cx + root.hw - root.r; y: root.depth }
            PathArc { x: root.cx + root.hw; y: root.depth - root.r; radiusX: root.r; radiusY: root.r; direction: PathArc.Counterclockwise }
            PathLine { x: root.cx + root.hw; y: root.f }
            PathQuad { x: root.cx + root.hw + root.f; y: 0; controlX: root.cx + root.hw; controlY: 0 }
            PathLine { x: root.cx + root.hw + root.f; y: root.overlap }
        }
    }

    // El micrófono tachado, centrado en el tramo que asoma bajo la pastilla.
    Item {
        id: glyph
        readonly property real size: icon.box * Theme.muteDropIconScale
        x: root.cx - size / 2
        y: root.shift + (root.depth - size) / 2 + 1
        width: size
        height: size
        opacity: root.content
        Icon {
            id: icon
            name: "micOff"
            color: Theme.text
            scale: Theme.muteDropIconScale
            transformOrigin: Item.TopLeft
        }
    }
}
