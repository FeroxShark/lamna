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
// va en blanco. Las temperaturas van en oscuro sobre un fondo pleno del
// color de cuán calientes están, de frío a muy caliente (`Gamer.heat`).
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
    // Qué datos: "all", "left" (fps y GPU) o "right" (procesador, memoria y
    // ping).
    property string part: "all"
    // Aire de cada lado (adentro de la pieza): el que la separa de las
    // demás piezas de su pastilla, que van más juntas entre sí.
    property real padStart: 0
    property real padEnd: 0

    readonly property bool leftData: part !== "right"
    readonly property bool rightData: part !== "left"

    readonly property string none: "–"
    readonly property bool fpsOn: leftData && Services.Gamer.fps >= 0
    // Los últimos que hubo: mientras se van, siguen diciendo eso.
    property int fps: 0
    // Lo que ocupan los fps con su separación.
    readonly property real fpsSlot: fpsStat.implicitWidth + row.spacing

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

    // El fondo de una temperatura (`Gamer.heat`, 0..3): entre las paradas
    // de `Theme.gamerHeat` (frío, normal, caliente, muy caliente). Se mezcla
    // en HSL, no en RGB: de azul a verde a ámbar a rojo los tonos del medio
    // quedan vivos (en RGB salían grises y oliva).
    function heatColor(h: real): color {
        const stops = Theme.gamerHeat;
        const k = Math.max(0, Math.min(stops.length - 1, h));
        const i = Math.min(stops.length - 2, Math.floor(k));
        const t = k - i;
        const a = stops[i];
        const b = stops[i + 1];
        const lerp = (x, y) => x + (y - x) * t;
        return Qt.hsla(lerp(a.hslHue, b.hslHue), lerp(a.hslSaturation, b.hslSaturation), lerp(a.hslLightness, b.hslLightness), 1);
    }

    implicitWidth: padStart + row.implicitWidth + (fpsOn ? fpsSlot : 0) + padEnd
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

    component Stat: Item {
        id: dato

        property string icon: ""
        property string value: ""
        // El valor más ancho que puede salir: reserva su lugar.
        property string widest: ""
        // El estado del dato (`Gamer.level`; -1 sin estado: blanco).
        property int level: -1
        // Las temperaturas: el número va en oscuro sobre un fondo del color
        // de cuán caliente está (`heat`, `Gamer.heat`; -1 sin dato).
        property bool chip: false
        property real heat: -1

        readonly property real iconW: icon === "" ? 0 : glyph.width + Theme.space.xs
        readonly property real chipPad: chip ? Theme.space.xs : 0

        implicitWidth: iconW + box.width + chipPad * 2
        implicitHeight: number.implicitHeight

        // El color sigue a la temperatura por resorte y el fondo entra y
        // sale con un fade cuando hay o deja de haber dato.
        Spring {
            id: heatSpring
            token: Motion.smooth
            to: Math.max(0, dato.heat)
        }
        Spring {
            id: chipFade
            token: dato.heat >= 0 ? Motion.smooth : Motion.smoothExit
            to: dato.chip && dato.heat >= 0 ? 1 : 0
            fade: true
        }
        Rectangle {
            x: box.x - dato.chipPad
            width: box.width + dato.chipPad * 2
            height: number.implicitHeight
            radius: Theme.radius.xs
            color: Theme.alpha(root.heatColor(heatSpring.value), Theme.gamerHeatAlpha)
            opacity: Math.max(0, Math.min(1, chipFade.value))
            visible: dato.chip && opacity > 0
        }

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

            x: dato.iconW + dato.chipPad
            width: Math.ceil(metrics.advanceWidth)
            height: number.implicitHeight

            SwapText {
                id: number

                x: dato.chip ? Math.round((box.width - width) / 2) : box.width - width
                width: implicitWidth
                height: implicitHeight
                text: dato.value
                font: Theme.type.bodyStrong
                // Con el fondo, oscuro: pasa de un color al otro junto con
                // el fade del fondo (nunca oscuro sobre el sólido negro).
                color: dato.chip ? Theme.mix(root.tone(dato.level), Theme.gamerHeatText, Math.max(0, Math.min(1, chipFade.value))) : root.tone(dato.level)
            }
        }
    }

    Stat {
        id: fpsStat

        // Pegados a los demás datos: creciendo hacia la izquierda, donde
        // estaban en la pantalla aunque la pieza ya se haya achicado.
        x: root.growLeft ? row.x - root.fpsSlot : root.padStart
        opacity: Math.max(0, Math.min(1, fpsFade.value))
        visible: opacity > 0
        icon: "fps"
        value: `${Math.min(999, root.fps)} fps`
        widest: "999 fps"
        level: Services.Gamer.level("fps", root.fps)
    }

    Row {
        id: row

        x: root.padStart + (root.growLeft ? (root.fpsOn ? root.fpsSlot : 0) : Math.round(fpsShift.value))
        spacing: root.compact ? Theme.space.md : Theme.space.lg

        Row {
            visible: root.leftData
            spacing: root.compact ? Theme.space.xs : Theme.space.sm

            Stat {
                icon: "gpu"
                value: root.degrees(Services.Gamer.gpuTemp)
                widest: "100°"
                chip: true
                heat: Services.Gamer.heat("gpuTemp", Services.Gamer.gpuTemp)
            }
            Stat {
                value: Services.Gamer.gpuUse < 0 ? root.none : `${Services.Gamer.gpuUse} %`
                widest: "100 %"
            }
        }
        Row {
            visible: root.rightData
            spacing: root.compact ? Theme.space.xs : Theme.space.sm

            Stat {
                icon: "cpu"
                value: root.degrees(Services.Gamer.cpuTemp)
                widest: "100°"
                chip: true
                heat: Services.Gamer.heat("cpuTemp", Services.Gamer.cpuTemp)
            }
            Stat {
                value: Services.Gamer.cpuUse < 0 ? root.none : `${Services.Gamer.cpuUse} %`
                widest: "100 %"
            }
        }
        Stat {
            visible: root.rightData
            icon: "ram"
            value: Services.Gamer.ramUsed < 0 ? root.none : `${Services.Gamer.ramUsed.toFixed(1).replace(".", ",")} GB`
            widest: "00,0 GB"
            level: Services.Gamer.level("ram", Services.Gamer.ramPct)
        }
        Stat {
            visible: root.rightData
            icon: "ping"
            value: Services.Gamer.ping < 0 ? root.none : `${Math.min(999, Math.max(1, Math.round(Services.Gamer.ping)))} ms`
            widest: "999 ms"
            level: Services.Gamer.level("ping", Services.Gamer.ping)
        }
    }
}
