import QtQuick
import qs.motion
import qs.theme
import qs.services as Services

// Los datos del modo gamer en la pastilla (MaquetaA, las piezas "datos" y
// "datosDer"): los fps del juego, temperatura y uso de la GPU, temperatura
// del procesador, memoria en uso y ping. Solo se ve: los números salen de
// Services.Gamer.
//
//     [fps] 142 fps   [gpu] 65° 49 %   [cpu] 68° 35 %   [ram] 18,2 GB   [ping] 23 ms
//
// Cada dato lleva su ícono (Ferox 2026-11-22: para reconocerlo de un
// vistazo) y el número va con el color de su estado (`Gamer.level`): bien,
// exigido o al límite; el uso de la GPU y del procesador no tiene estado y
// va en blanco.
//
// Con la pastilla dividida los datos se reparten entre los dos costados
// (`part`, Ferox 2026-11-22): a la izquierda los fps y la GPU, a la derecha
// el procesador, la memoria y el ping. Con la única van todos juntos.
//
// Cada número tiene reservado el lugar del más ancho que puede salir
// (SMOOTHNESS §5): cambia con un crossfade (y el color con él) y no mueve a
// los vecinos. Sin lectura todavía, una raya.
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
    // Qué datos: "todo", "izq" (fps y GPU) o "der" (procesador, memoria y
    // ping).
    property string part: "todo"

    readonly property bool leftData: part !== "der"
    readonly property bool rightData: part !== "izq"

    readonly property string none: "–"
    readonly property bool fpsOn: leftData && Services.Gamer.fps >= 0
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
    // El color del número según su estado (`Gamer.level`).
    function tone(level: int): color {
        return level === 2 ? Theme.critical : level === 1 ? Theme.warning : level === 0 ? Theme.success : Theme.gamerText;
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

        property string icon: ""
        property string value: ""
        // El valor más ancho que puede salir: reserva su lugar.
        property string widest: ""
        // El estado del dato (`Gamer.level`; -1 sin estado: blanco).
        property int level: -1

        readonly property real iconW: icon === "" ? 0 : glyph.width + Theme.space.xs

        implicitWidth: iconW + box.width
        implicitHeight: number.implicitHeight

        Icon {
            id: glyph

            visible: dato.icon !== ""
            y: Math.round((number.implicitHeight - height) / 2)
            name: dato.icon
            color: Theme.gamerTextMuted
        }
        TextMetrics {
            id: metrics

            font: Theme.type.bodyStrong
            text: dato.widest
        }
        Item {
            id: box

            x: dato.iconW
            width: Math.ceil(metrics.advanceWidth)
            height: number.implicitHeight

            SwapText {
                id: number

                x: box.width - width
                width: implicitWidth
                height: implicitHeight
                text: dato.value
                font: Theme.type.bodyStrong
                color: root.tone(dato.level)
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
        icon: "fps"
        value: `${Math.min(999, root.fps)} fps`
        widest: "999 fps"
        level: Services.Gamer.level("fps", root.fps)
    }

    Row {
        id: row

        x: root.growLeft ? (root.fpsOn ? root.fpsSlot : 0) : Math.round(fpsShift.value)
        spacing: root.compact ? Theme.space.md : Theme.space.lg

        Row {
            visible: root.leftData
            spacing: root.compact ? Theme.space.xs : Theme.space.sm

            Dato {
                icon: "gpu"
                value: root.degrees(Services.Gamer.gpuTemp)
                widest: "100°"
                level: Services.Gamer.level("gpuTemp", Services.Gamer.gpuTemp)
            }
            Dato {
                value: Services.Gamer.gpuUse < 0 ? root.none : `${Services.Gamer.gpuUse} %`
                widest: "100 %"
            }
        }
        Row {
            visible: root.rightData
            spacing: root.compact ? Theme.space.xs : Theme.space.sm

            Dato {
                icon: "cpu"
                value: root.degrees(Services.Gamer.cpuTemp)
                widest: "100°"
                level: Services.Gamer.level("cpuTemp", Services.Gamer.cpuTemp)
            }
            Dato {
                value: Services.Gamer.cpuUse < 0 ? root.none : `${Services.Gamer.cpuUse} %`
                widest: "100 %"
            }
        }
        Dato {
            visible: root.rightData
            icon: "ram"
            value: Services.Gamer.ramUsed < 0 ? root.none : `${Services.Gamer.ramUsed.toFixed(1).replace(".", ",")} GB`
            widest: "00,0 GB"
            level: Services.Gamer.level("ram", Services.Gamer.ramPct)
        }
        Dato {
            visible: root.rightData
            icon: "ping"
            value: Services.Gamer.ping < 0 ? root.none : `${Math.min(999, Math.max(1, Math.round(Services.Gamer.ping)))} ms`
            widest: "999 ms"
            level: Services.Gamer.level("ping", Services.Gamer.ping)
        }
    }
}
