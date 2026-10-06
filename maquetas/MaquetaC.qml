import QtQuick
import QtQuick.Effects
import qs.motion
import qs.theme
import qs.ui

// Maqueta C: reloj suelto.
//
// En reposo no hay vidrio ni barra: solo la hora grande y la fecha, arriba al
// centro, apoyadas sobre el fondo con una sombra suave para leerse. Al
// acercar el mouse el vidrio se condensa alrededor de la hora y se estira
// hacia abajo en una tarjeta, y los controles bajan desde abajo de la hora.
// La hora no se mueve.
MaquetaWindow {
    id: root

    edge: Qt.TopEdge

    // Relleno de la tarjeta.
    readonly property int pad: Theme.space.lg
    // Entre la fecha y los controles.
    readonly property int gap: Theme.space.md

    // Lo que se mide pasa por un resorte: si cambia la fuente o la fecha, la
    // tarjeta se acomoda en vez de saltar.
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
        id: rowW
        token: Motion.smooth
        to: controls.implicitWidth
    }

    readonly property real restW: clockW.value + pad * 2
    readonly property real restH: clockH.value + pad * 2
    readonly property real openW: Math.max(clockW.value, rowW.value) + pad * 2
    readonly property real openH: clockH.value + gap + Theme.hitTarget + pad * 2

    // La franja reservada llega hasta la fecha: el reloj se apoya sobre el
    // fondo y no sobre una ventana.
    restExtent: pad + clockH.value
    restZone: edgeRect(restW + slack * 2, edgeGap + restH)
    openZone: edgeRect(openW + slack * 2, edgeGap + openH + slack)

    implicitWidth: Math.ceil(openW + (Theme.shadowMargin + slack) * 2)
    implicitHeight: Math.ceil(edgeGap + openH + Theme.shadowMargin + slack)

    // Nace del rectángulo de la hora y crece hacia abajo y a los costados.
    Surface {
        id: card

        width: root.lerp(root.restW, root.openW, root.progress)
        height: root.lerp(root.restH, root.openH, root.progress)
        x: root.px((root.width - width) / 2)
        y: root.edgeGap
        radius: Theme.radius.xl
        material: Theme.material.regular
        opacity: Math.max(0, Math.min(1, root.progress))
    }

    Clock {
        id: clock

        fake: root.fake
        stacked: true
        width: implicitWidth
        height: implicitHeight
        x: Math.round((root.width - width) / 2)
        y: root.edgeGap + root.pad

        // Sin vidrio, la sombra es lo que lo despega del fondo. Se va cuando
        // llega el vidrio.
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Theme.shadow
            shadowBlur: 1
            blurMax: Theme.shadowBlur
            shadowVerticalOffset: 0
            shadowHorizontalOffset: 0
            shadowOpacity: 1 - Math.max(0, Math.min(1, root.progress))
        }
    }

    Row {
        id: controls

        x: Math.round((root.width - width) / 2)
        y: Math.round(root.edgeGap + root.pad + clockH.value + root.gap)
        spacing: Theme.space.md
        opacity: root.contentFade
        enabled: root.revealed

        transform: Translate {
            y: -Motion.offsetAt(root.progress)
        }

        LeftControls {
            fake: root.fake
        }
        RightControls {
            fake: root.fake
        }
    }
}
