import QtQuick
import qs.theme

// El aviso de volumen dentro de una pastilla sin revelar (pedido de Ferox
// 2026-10-07): el parlante, una barra chica con el nivel y el número. No anima
// nada propio: el dueño (MaquetaA) le pasa el nivel y el mute ya por resorte,
// el fade de entrada y salida en `opacity`, y lo achica con un Scale mientras
// el vidrio crece (Theme.osdScale).
//
// Todo se dibuja `zoom` veces más grande (el ícono, la barra, el aire y el
// texto, que va con el pixelSize multiplicado y no escalado): con el aviso
// del todo crecido el dueño lo deja a escala 1 y llega nítido.
//
// Lo lleno de la barra va del color del nivel (Theme.levelColor): frío abajo,
// el acento a la mitad, cálido cerca de 100 %, y gris en mute. La escala va
// hasta `max` (Audio.volumeMax, 150 %; más si otra app pasó de ahí) y el
// tramo por encima de 100 % se pinta aparte, de advertencia a crítico, como
// el slider (Slider.warnAbove). Con mute el parlante se cruza con el tachado y la barra y el número
// bajan además a Theme.mutedOpacity, como en VolumeControl.
//
// Con `mic` en 1 es el aviso de micrófono (pedido de Ferox 2026-10-07): el
// micrófono (tachado en mute, del color de advertencia), y la barra y el
// número con el nivel del micrófono; en mute lo lleno va a advertencia en
// vez de a gris y no se apaga. El dueño le pasa el nivel y el mute del
// micrófono en `level` y `muted`.
//
//     VolumeOsd { level: nivel.value; muted: mute.value; mic: esMic.value; zoom: Theme.osdScale; width: ...; height: ... }
Item {
    id: root

    // El volumen, ya por resorte: de 0 a 1, o más.
    property real level: 0
    // Hasta dónde llega la escala de la barra (1 = 100 %).
    property real max: 1
    // 0 = sonando, 1 = en mute (por resorte, con fade).
    property real muted: 0
    // 0 = el volumen, 1 = el micrófono (por resorte: cruza los íconos).
    property real mic: 0
    // Cuántas veces más grande se dibuja todo.
    property real zoom: 1
    // Lo más larga que puede ser la barra: en una pastilla ancha no se
    // estira de punta a punta.
    readonly property real maxBarWidth: Theme.space.xxl * 3 * zoom

    // El micrófono no pasa de 100 % por sí solo: su escala vuelve a 1.
    readonly property real range: Math.max(max + (1 - max) * mic, level)
    readonly property real dim: 1 - muted * (1 - mic) * (1 - Theme.mutedOpacity)
    // Hasta 100 %, el color del nivel; el tramo que pasa, el de su punta,
    // que ya arranca en la advertencia. El micrófono en mute va a advertencia.
    readonly property color fill: Theme.mix(Theme.levelColor(Math.min(1, level), muted),
                                            Theme.mix(Theme.levelColor(Math.min(1, level), 0), Theme.warning, muted), mic)
    readonly property color overFill: Theme.mix(Theme.levelColor(Math.max(Theme.levelWarnAt, level), muted),
                                                Theme.mix(Theme.levelColor(Math.max(Theme.levelWarnAt, level), 0), Theme.warning, muted), mic)
    readonly property int spacing: Math.round(Theme.space.sm * zoom)
    readonly property font numberFont: Theme.font(Math.round(Theme.type.label.pixelSize * zoom), Theme.type.label.weight)
    // Ancho reservado para el número más largo: no corre la barra.
    readonly property real numberW: Math.ceil(widest.advanceWidth)
    readonly property real iconW: on.box * zoom
    readonly property real barW: Math.max(0, Math.min(maxBarWidth, width - iconW - numberW - spacing * 2))
    readonly property real groupW: iconW + spacing * 2 + barW + numberW

    implicitHeight: Theme.hitTarget * zoom

    TextMetrics {
        id: widest
        font: root.numberFont
        text: "150"
    }

    // Centrado en lo que le dan.
    Item {
        x: Math.round((root.width - root.groupW) / 2)
        width: root.groupW
        height: root.height

        Item {
            id: icon

            width: root.iconW
            height: root.iconW
            anchors.verticalCenter: parent.verticalCenter

            // Los dos íconos se cruzan: nunca cambia de golpe. Son trazos:
            // agrandados siguen nítidos.
            Icon {
                id: on
                name: "volume"
                opacity: (1 - root.muted) * (1 - root.mic)
                scale: root.zoom
                transformOrigin: Item.TopLeft
            }
            Icon {
                name: "volumeOff"
                opacity: root.muted * (1 - root.mic)
                scale: root.zoom
                transformOrigin: Item.TopLeft
            }
            Icon {
                name: "mic"
                opacity: (1 - root.muted) * root.mic
                scale: root.zoom
                transformOrigin: Item.TopLeft
            }
            Icon {
                name: "micOff"
                color: Theme.warning
                opacity: root.muted * root.mic
                scale: root.zoom
                transformOrigin: Item.TopLeft
            }
        }
        Item {
            x: root.iconW + root.spacing
            width: root.barW
            height: Theme.space.xs * root.zoom
            anchors.verticalCenter: parent.verticalCenter
            opacity: root.dim

            Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: Theme.track
            }
            Rectangle {
                width: parent.width * Math.min(1, root.level) / root.range
                height: parent.height
                radius: height / 2
                color: root.fill
            }
            // El tramo por encima de 100 %.
            Rectangle {
                readonly property real start: parent.width / root.range

                visible: root.level > 1
                x: start
                width: Math.max(0, parent.width * root.level / root.range - start)
                height: parent.height
                radius: height / 2
                color: root.overFill
            }
        }
        Text {
            x: root.iconW + root.spacing * 2 + root.barW
            width: root.numberW
            height: root.height
            horizontalAlignment: Text.AlignRight
            verticalAlignment: Text.AlignVCenter
            text: Math.round(root.level * 100)
            font: root.numberFont
            color: Theme.text
            opacity: root.dim
            renderType: Theme.textRenderType
        }
    }
}
