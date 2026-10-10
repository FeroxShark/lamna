import QtQuick
import qs.theme
import qs.services as Services

// Los datos del modo gamer en la pastilla revelada (MaquetaA, la pieza
// "datos"): temperatura y uso de la GPU, temperatura del procesador y ping.
// Solo se ve: los números salen de Services.Gamer.
//
//     GPU 65° 49 %   CPU 68°   Ping 23 ms
//
// Cada número tiene reservado el lugar del más ancho que puede salir
// (SMOOTHNESS §5): cambia con un crossfade y no mueve a los vecinos. Sin
// lectura todavía, una raya.
Item {
    id: root

    readonly property string none: "–"

    function degrees(v: int): string {
        return v < 0 ? none : `${v}°`;
    }

    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    component Dato: Item {
        id: dato

        property string label: ""
        property string value: ""
        // El valor más ancho que puede salir: reserva su lugar.
        property string widest: ""

        readonly property real labelW: label === "" ? 0 : name.implicitWidth + Theme.space.xs

        implicitWidth: labelW + box.width
        implicitHeight: number.implicitHeight

        Text {
            id: name

            // Sobre la línea de base del número.
            y: number.baselineOffset - baselineOffset
            text: dato.label
            font: Theme.type.labelStrong
            color: Theme.gamerTextMuted
            renderType: Theme.textRenderType
        }
        TextMetrics {
            id: metrics

            font: Theme.type.bodyStrong
            text: dato.widest
        }
        Item {
            id: box

            x: dato.labelW
            width: Math.ceil(metrics.advanceWidth)
            height: number.implicitHeight

            SwapText {
                id: number

                x: box.width - width
                width: implicitWidth
                height: implicitHeight
                text: dato.value
                font: Theme.type.bodyStrong
                color: Theme.gamerText
            }
        }
    }

    Row {
        id: row

        spacing: Theme.space.lg

        Row {
            spacing: Theme.space.sm

            Dato {
                label: "GPU"
                value: root.degrees(Services.Gamer.gpuTemp)
                widest: "100°"
            }
            Dato {
                value: Services.Gamer.gpuUse < 0 ? root.none : `${Services.Gamer.gpuUse} %`
                widest: "100 %"
            }
        }
        Dato {
            label: "CPU"
            value: root.degrees(Services.Gamer.cpuTemp)
            widest: "100°"
        }
        Dato {
            label: "Ping"
            value: Services.Gamer.ping < 0 ? root.none : `${Math.min(999, Math.max(1, Math.round(Services.Gamer.ping)))} ms`
            widest: "999 ms"
        }
    }
}
