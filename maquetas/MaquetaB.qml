import QtQuick
import qs.motion
import qs.theme
import qs.ui

// Maqueta B: cápsulas abajo.
//
// En reposo, una píldora de vidrio fino con la hora y la fecha, flotando
// abajo al centro. Al pasar el mouse se espesa y de atrás suyo salen dos
// cápsulas, una de cada costado: workspaces y apps a la izquierda, volumen y
// apagado a la derecha. No hay una barra: son tres piezas con aire entre
// ellas. La hora no se mueve.
MaquetaWindow {
    id: root

    edge: Qt.BottomEdge

    // Relleno de cada cápsula alrededor de sus controles.
    readonly property int pad: Theme.space.xs
    // Aire entre la píldora de la hora y cada cápsula.
    readonly property int gap: Theme.space.sm

    // Lo que se mide pasa por un resorte: si cambia la fuente o la fecha, las
    // piezas se acomodan en vez de saltar.
    Spring {
        id: clockW
        token: Motion.smooth
        to: clock.implicitWidth
    }
    Spring {
        id: leftW
        token: Motion.smooth
        to: left.implicitWidth
    }
    Spring {
        id: rightW
        token: Motion.smooth
        to: right.implicitWidth
    }

    readonly property real capH: Theme.hitTarget + pad * 2
    readonly property real pillW: clockW.value + Theme.space.lg * 2
    readonly property real leftCapW: leftW.value + pad * 2
    readonly property real rightCapW: rightW.value + pad * 2
    // Lo que ocupa todo abierto, simétrico alrededor del centro.
    readonly property real openW: pillW + (Math.max(leftCapW, rightCapW) + gap) * 2
    readonly property real center: width / 2

    restExtent: capH
    restZone: edgeRect(pillW, edgeGap + capH)
    openZone: edgeRect(openW + slack * 2, edgeGap + capH + slack)

    implicitWidth: Math.ceil(openW + (Theme.shadowMargin + slack) * 2)
    implicitHeight: Math.ceil(edgeGap + capH + Theme.shadowMargin + slack)

    // Cada cápsula nace del costado de la píldora que le toca: arranca un
    // poco más chica y corrida hacia ella. No pasan por detrás de la píldora
    // porque dos vidrios encimados se oscurecen.
    Capsule {
        id: leftCap

        width: root.leftCapW
        x: root.px(root.center - root.pillW / 2 - root.gap - width + Motion.offsetAt(root.progress))
        // El lado que da a la píldora.
        innerX: width

        LeftControls {
            id: left

            fake: root.fake
            output: root.screen.name
            x: root.pad
            y: root.pad
        }
    }
    Capsule {
        id: rightCap

        width: root.rightCapW
        x: root.px(root.center + root.pillW / 2 + root.gap - Motion.offsetAt(root.progress))
        innerX: 0

        RightControls {
            id: right

            fake: root.fake
            x: root.pad
            y: root.pad
        }
    }

    Surface {
        id: pill

        width: root.pillW
        height: root.capH
        x: root.px(root.center - width / 2)
        y: root.fromEdge(root.edgeGap, height)
        radius: height / 2
        material: root.mix(Theme.material.thin, Theme.material.regular, root.fadeProgress)

        Clock {
            id: clock

            fake: root.fake
            width: implicitWidth
            height: implicitHeight
            x: Math.round((pill.width - width) / 2)
            y: Math.round((pill.height - height) / 2)
        }
    }

    component Capsule: Surface {
        id: capsule

        // x (en la cápsula) del extremo que da a la píldora: de ahí crece.
        property real innerX: 0

        height: root.capH
        y: root.fromEdge(root.edgeGap, height)
        radius: height / 2
        material: Theme.material.regular
        opacity: root.fadeProgress
        enabled: root.revealed

        transform: Scale {
            origin.x: capsule.innerX
            origin.y: capsule.height / 2
            xScale: Motion.scaleAt(root.progress)
            yScale: xScale
        }
    }
}
