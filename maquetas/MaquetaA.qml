import QtQuick
import qs.motion
import qs.theme
import qs.ui

// Maqueta A: píldora arriba que crece a barra.
//
// En reposo, una píldora de vidrio fino con la hora y la fecha, pegada al
// borde de arriba, al centro. Al pasar el mouse el mismo vidrio se estira
// hacia los dos lados hasta ser una barra flotante, y se espesa; los
// controles ya están en su lugar y el vidrio los va descubriendo. El alto no
// cambia: los controles entran en el de la píldora. La hora no se mueve.
MaquetaWindow {
    id: root

    edge: Qt.TopEdge

    // Relleno de la barra a los costados de los controles.
    readonly property int pad: Theme.space.sm
    // Relleno de la píldora arriba y abajo del reloj.
    readonly property int padV: Theme.space.sm
    // Separación mínima entre la hora y cada grupo de controles.
    readonly property int gap: Theme.space.xl

    // Lo que se mide pasa por un resorte: si cambia la fuente o la fecha, la
    // píldora se acomoda en vez de saltar.
    Spring {
        id: clockW
        token: Motion.smooth
        to: clock.implicitWidth
    }
    Spring {
        id: clockH
        token: Motion.smooth
        to: clock.implicitHeight
    }
    Spring {
        id: sideW
        token: Motion.smooth
        to: Math.max(left.implicitWidth, right.implicitWidth)
    }

    readonly property real restW: clockW.value + Theme.space.lg * 2
    readonly property real openW: clockW.value + (sideW.value + gap + pad) * 2
    // Un solo alto, en reposo y revelada: el del reloj con su aire, y nunca
    // menos que un control.
    readonly property real barH: Math.max(clockH.value + padV * 2, Theme.hitTarget)

    restExtent: barH
    openExtent: barH
    restZone: edgeRect(restW, edgeGap + barH)
    openZone: edgeRect(openW + slack * 2, edgeGap + barH + slack)

    implicitWidth: Math.ceil(openW + (Theme.shadowMargin + slack) * 2)
    implicitHeight: Math.ceil(edgeGap + barH + Theme.shadowMargin + slack)

    Surface {
        id: bar

        width: root.lerp(root.restW, root.openW, root.progress)
        height: root.px(root.barH)
        x: root.px((root.width - width) / 2)
        y: root.px(root.fromEdge(root.edgeGap, height))
        radius: height / 2
        material: root.mix(Theme.material.thin, Theme.material.regular, root.fadeProgress)
    }

    // Los controles quedan quietos en su lugar final: el vidrio, al crecer,
    // los descubre.
    Item {
        id: uncover

        x: bar.x
        y: bar.y
        width: bar.width
        height: bar.height
        clip: true
        opacity: root.contentFade
        enabled: root.revealed

        LeftControls {
            id: left

            fake: root.fake
            x: Math.round((root.width - root.openW) / 2) + root.pad - uncover.x
            y: Math.round((uncover.height - height) / 2)
        }
        RightControls {
            id: right

            fake: root.fake
            x: Math.round((root.width + root.openW) / 2) - root.pad - width - uncover.x
            y: Math.round((uncover.height - height) / 2)
        }
    }

    Clock {
        id: clock

        fake: root.fake
        width: implicitWidth
        height: implicitHeight
        x: Math.round((root.width - width) / 2)
        y: root.px(bar.y + (bar.height - height) / 2)
    }
}
