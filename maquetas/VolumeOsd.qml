import QtQuick
import qs.theme

// El aviso de volumen dentro de una pastilla sin revelar (pedido de Ferox
// 2026-10-07): el parlante, una barra chica con el nivel y el número, en el
// lugar que la pastilla ya tiene. No anima nada propio: el dueño (MaquetaA)
// le pasa el nivel y el mute ya por resorte, y el fade de entrada y salida
// en `opacity`.
//
// Con mute el parlante se cruza con el tachado y la barra y el número bajan a
// Theme.mutedOpacity, como en VolumeControl. Si el nodo pasa de 1 (wpctl lo
// permite), la escala va hasta el nivel y el tramo de más de 100 % se pinta
// de advertencia.
//
//     VolumeOsd { level: nivel.value; muted: mute.value; width: pastilla.width }
Item {
    id: root

    // El volumen, ya por resorte: de 0 a 1, o más.
    property real level: 0
    // 0 = sonando, 1 = en mute (por resorte, con fade).
    property real muted: 0
    // Lo más larga que puede ser la barra: en una pastilla ancha no se
    // estira de punta a punta.
    property real maxBarWidth: Theme.space.xxl * 3

    readonly property real range: Math.max(1, level)
    readonly property real dim: 1 - muted * (1 - Theme.mutedOpacity)
    readonly property int spacing: Theme.space.sm
    // Ancho reservado para el número más largo: no corre la barra.
    readonly property real numberW: Math.ceil(widest.advanceWidth)
    readonly property real barW: Math.max(0, Math.min(maxBarWidth, width - icon.width - numberW - spacing * 2))
    readonly property real groupW: icon.width + spacing * 2 + barW + numberW

    implicitHeight: Theme.hitTarget

    TextMetrics {
        id: widest
        font: Theme.type.label
        text: "100"
    }

    // Centrado en lo que le dan.
    Item {
        x: Math.round((root.width - root.groupW) / 2)
        width: root.groupW
        height: root.height

        Item {
            id: icon

            width: on.width
            height: on.height
            anchors.verticalCenter: parent.verticalCenter

            // Los dos íconos se cruzan: nunca cambia de golpe.
            Icon {
                id: on
                name: "volume"
                opacity: 1 - root.muted
            }
            Icon {
                name: "volumeOff"
                opacity: root.muted
            }
        }
        Item {
            x: icon.width + root.spacing
            width: root.barW
            height: Theme.space.xs
            anchors.verticalCenter: parent.verticalCenter
            opacity: root.dim

            Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: Theme.track
            }
            Rectangle {
                width: parent.width * Math.min(root.level, 1) / root.range
                height: parent.height
                radius: height / 2
                color: Theme.accent
            }
            // De 100 % para arriba.
            Rectangle {
                visible: root.level > 1
                x: parent.width / root.range
                width: parent.width * (root.level - 1) / root.range
                height: parent.height
                radius: height / 2
                color: Theme.warning
            }
        }
        Text {
            x: icon.width + root.spacing * 2 + root.barW
            width: root.numberW
            height: root.height
            horizontalAlignment: Text.AlignRight
            verticalAlignment: Text.AlignVCenter
            text: Math.round(root.level * 100)
            font: Theme.type.label
            color: Theme.text
            opacity: root.dim
            renderType: Theme.textRenderType
        }
    }
}
