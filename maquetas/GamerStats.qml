import QtQuick
import qs.motion
import qs.theme
import qs.services as Services

// Los datos del modo gamer en la pastilla revelada (MaquetaA, la pieza
// "datos"): los fps del juego, temperatura y uso de la GPU, temperatura del
// procesador y ping. Solo se ve: los números salen de Services.Gamer.
//
//     142 fps   GPU 65° 49 %   CPU 68°   Ping 23 ms
//
// Cada número tiene reservado el lugar del más ancho que puede salir
// (SMOOTHNESS §5): cambia con un crossfade y no mueve a los vecinos. Sin
// lectura todavía, una raya.
//
// Los fps están solo si hay un juego corriendo bajo MangoHud: sin él no hay
// ni número ni hueco. Al llegar o irse, el ancho (`implicitWidth`) cambia de
// una vez y la pastilla lo sigue con su resorte; acá adentro los fps hacen un
// fade y los demás datos no se mueven en la pantalla si la pieza crece hacia
// la izquierda (`growLeft`: su borde derecho es el quieto), o se corren con
// `smooth` si crece hacia la derecha.
Item {
    id: root

    // De qué lado de la hora está la pieza: a la izquierda crece hacia la
    // izquierda (los fps, que van primeros, quedan en la punta).
    property bool growLeft: true
    // La forma compacta (los monitores secundarios, donde la pieza está
    // siempre a la vista): mismos datos, con menos aire entre ellos.
    property bool compact: false

    readonly property string none: "–"
    readonly property bool fpsOn: Services.Gamer.fps >= 0
    // Los últimos que hubo: mientras se van, siguen diciendo eso.
    property int fps: 0
    // Lo que ocupan los fps con su separación.
    readonly property real fpsSlot: fpsDato.implicitWidth + row.spacing

    function keepFps() {
        if (Services.Gamer.fps >= 0)
            fps = Services.Gamer.fps;
    }
    Component.onCompleted: keepFps()
    Connections {
        target: Services.Gamer
        function onFpsChanged() {
            root.keepFps();
        }
    }

    function degrees(v: int): string {
        return v < 0 ? none : `${v}°`;
    }

    implicitWidth: row.implicitWidth + (fpsOn ? fpsSlot : 0)
    implicitHeight: row.implicitHeight

    Spring {
        id: fpsShift
        objectName: "gamer.fps"
        token: Motion.smooth
        to: root.fpsOn ? root.fpsSlot : 0
    }
    Spring {
        id: fpsFade
        token: root.fpsOn ? Motion.smooth : Motion.smoothExit
        to: root.fpsOn ? 1 : 0
        fade: true
    }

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

    Dato {
        id: fpsDato

        // Pegados a los demás datos: creciendo hacia la izquierda, donde
        // estaban en la pantalla aunque la pieza ya se haya achicado.
        x: root.growLeft ? row.x - root.fpsSlot : 0
        opacity: Math.max(0, Math.min(1, fpsFade.value))
        visible: opacity > 0
        value: `${Math.min(999, root.fps)} fps`
        widest: "999 fps"
    }

    Row {
        id: row

        x: root.growLeft ? (root.fpsOn ? root.fpsSlot : 0) : Math.round(fpsShift.value)
        spacing: root.compact ? Theme.space.md : Theme.space.lg

        Row {
            spacing: root.compact ? Theme.space.xs : Theme.space.sm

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
