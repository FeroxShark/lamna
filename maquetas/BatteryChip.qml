import QtQuick
import qs.motion
import qs.theme
import qs.services as Services

// La pieza "bateria" de la pastilla revelada (MaquetaA): el periférico con
// menos batería (Services.Bateria.lowest), una pila con su nivel adentro y
// el porcentaje con dígitos tabulares, en un ancho reservado para "100 %"
// (cambiar de número no mueve a los vecinos). Bajo `Bateria.low`, en
// Theme.warning; cargando, del acento. Solo se ve: los datos son del
// servicio, por eventos de UPower.
Item {
    id: root

    readonly property var dev: Services.Bateria.lowest
    readonly property real level: dev ? Math.max(0, Math.min(1, dev.level)) : 0
    readonly property color tone: !dev ? Theme.textMuted : dev.charging ? Theme.accent : level <= Services.Bateria.low ? Theme.warning : Theme.text

    implicitWidth: Theme.hitTarget + widest.implicitWidth
    implicitHeight: Theme.hitTarget

    Spring {
        id: fill
        token: Motion.smooth
        to: root.level
    }

    Icon {
        id: icon

        anchors.verticalCenter: parent.verticalCenter
        x: (Theme.hitTarget - width) / 2
        name: "battery"
        color: root.tone

        // El nivel, adentro del cuerpo (coordenadas de la caja de Icon).
        Rectangle {
            x: 3.25
            y: 6.25
            width: Math.max(0, 8 * fill.value)
            height: 3.5
            radius: 0.75
            color: root.tone
        }
    }
    // Reserva el ancho del más largo.
    Text {
        id: widest

        visible: false
        text: "100 %"
        font: Theme.type.label
    }
    SwapText {
        anchors.verticalCenter: parent.verticalCenter
        x: Theme.hitTarget - Theme.space.xs
        width: implicitWidth
        height: implicitHeight
        text: root.dev ? `${Math.round(root.level * 100)} %` : "–"
        font: Theme.type.label
        color: root.tone
    }
}
