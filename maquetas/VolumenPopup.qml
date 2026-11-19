import QtQuick
import qs.theme
import qs.ui

// El slider del volumen de las pastillas divididas (Propuesta): un popup chico
// que cuelga del VolumenChip mientras el mouse está encima de él o del popup.
// Llega hasta el máximo del sistema (150 %); el tramo que pasa de 100 % va de
// advertencia, como en VolumeControl.
//
//     VolumenPopup { origin: volumen; datos: datos; open: ... }
Popup {
    id: root

    required property PropuestaDatos datos

    // El mouse está sobre el popup (el dueño lo suma al del chip).
    readonly property alias over: hover.hovered

    objectName: "volumen"
    edge: Qt.BottomEdge
    material: Theme.material.regular
    radius: Theme.hitTarget / 2 + Theme.space.xs
    padding: Theme.space.sm
    gap: Theme.space.xs

    HoverHandler {
        id: hover
    }
    Slider {
        id: slider

        width: Theme.space.xxl * 5
        height: Theme.hitTarget
        to: root.datos.volumenMax
        warnAbove: root.datos.volumenMax > 1 ? 1 : NaN
        value: root.datos.volumen
        fill: Theme.accent
        opacity: root.datos.mute ? Theme.mutedOpacity : 1
        onMoved: v => root.datos.setVolumen(v)
    }
}
