import QtQuick
import qs.motion
import qs.theme
import qs.services as Services

// The gamer mode data in the pill (BarA, the "stats" and "statsRight" pieces):
// the game fps, GPU temperature and usage, CPU temperature, memory in use and
// ping. View only: the numbers come from Services.Gamer.
//
//     [fps] 142 fps   [gpu] 65° 49 %   [cpu] 68° 35 %   [ram] 18,2 GB   [ping] 23 ms
//
// Each datum has its icon (Ferox 2026-11-22) and the number takes the color of
// its state (`Gamer.level`): fine, strained or at the limit; GPU and CPU usage
// have no state and go in white. Temperatures go dark over a solid background
// of the color of how hot they are (`Gamer.heat`).
//
// With the split pill the data is shared between both sides (`part`, Ferox
// 2026-11-22): fps and GPU on the left, CPU, memory and ping on the right.
// With the single one they all go together.
//
// Each number has the place of the widest possible one reserved (SMOOTHNESS
// §5): it changes with a crossfade and does not move the neighbors. Without a
// reading yet, a dash.
//
// The fps are there only if a game is running under MangoHud: without it there
// is neither number nor gap. When they come or go, the width (`implicitWidth`)
// changes at once and the pill follows it with its spring; in here the fps
// fade and the other data does not move on screen if the piece grows to the
// left (`growLeft`: its right edge is the still one), or moves with `smooth`
// if it grows to the right.
Item {
    id: root

    // Which side of the time the piece is on: on the left it grows to the
    // left (the fps, which go first, end up at the tip).
    property bool growLeft: true
    // The compact form (the secondary monitors, where the piece is
    // always visible): same data, with less air between them.
    property bool compact: false
    // Which data: "all", "left" (fps and GPU) or "right" (CPU, memory and
    // ping).
    property string part: "all"
    // Air on each side (inside the piece): what separates it from the
    // other pieces of its pill, which sit closer to each other.
    property real padStart: 0
    property real padEnd: 0

    readonly property bool leftData: part !== "right"
    readonly property bool rightData: part !== "left"

    readonly property string none: "–"
    readonly property bool fpsOn: leftData && Services.Gamer.fps >= 0
    // The last ones there were: while they leave, they keep saying that.
    property int fps: 0
    // What the fps take with their spacing.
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
    // The color of the number by its state (`Gamer.level`).
    function tone(level: int): color {
        return level === 2 ? Theme.critical : level === 1 ? Theme.warning : level === 0 ? Theme.success : Theme.gamerText;
    }

    // The background of a temperature (`Gamer.heat`, 0..3): between the
    // stops of `Theme.gamerHeat` (cold, normal, hot, very hot). Mixed in
    // HSL, not RGB: the middle tones stay vivid (in RGB they came out gray
    // and olive).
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
        // The widest value that can show: reserves its place.
        property string widest: ""
        // The state of the datum (`Gamer.level`; -1 no state: white).
        property int level: -1
        // Temperatures: the number goes dark over a background of the color
        // of how hot it is (`heat`, `Gamer.heat`; -1 no data).
        property bool chip: false
        property real heat: -1

        readonly property real iconW: icon === "" ? 0 : glyph.width + Theme.space.xs
        readonly property real chipPad: chip ? Theme.space.xs : 0

        implicitWidth: iconW + box.width + chipPad * 2
        implicitHeight: number.implicitHeight

        // The color follows the temperature by spring and the background
        // fades in and out when there is or stops being data.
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
                // With the background, dark: it goes from one color to the
                // other together with the background fade (never dark over
                // the black solid).
                color: dato.chip ? Theme.mix(root.tone(dato.level), Theme.gamerHeatText, Math.max(0, Math.min(1, chipFade.value))) : root.tone(dato.level)
            }
        }
    }

    Stat {
        id: fpsStat

        // Stuck to the other data: growing to the left, where they were
        // on screen even if the piece has already shrunk.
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
