import QtQuick
import QtQuick.Shapes
import qs.theme

// Mockup icons, drawn with strokes: all of the same thickness
// (SMOOTHNESS §6.5). They are provisional, until a set is chosen.
//
//     Icon { name: "power" }
Shape {
    id: root

    // "power", "restart", "logout", "volume", "volumeOff" (the crossed out
    // speaker: the system muted), "apps", "chevron" (upwards: the button
    // that unfolds the tray), and those of the output picker: "check",
    // "pencil", "pin", "eye", "eyeOff", "headphones", "speaker" and
    // "monitor"; and those of the mixer: "mic", "cycle" and "mixer"
    // ("micOff", the crossed out microphone, belongs to the microphone OSD;
    // the mixer mute uses the same "volumeOff"); and that of the clipboard:
    // "close" (delete an entry); and those of notifications: "bell",
    // "bellOff" (crossed out: do not disturb) and "history" (the circular
    // arrow with the clock inside); and those of Settings: "startup"
    // (startup apps: play in a circle), "palette" (colors), "bar" (a window
    // with its top strip) and "picker" (the eyedropper); and those of the
    // peripheral batteries: "battery", "mouse", "headset", "keyboard",
    // "gamepad" and "phone"; and those of the notebook battery: "bolt"
    // (charging) and "plug" (plugged in, not charging); and that of live
    // captions: "captions" (the CC: a screen with two c); and that of
    // caffeine mode: "coffee" (the cup); and the gamer mode data
    // (GamerStats): "fps" (a speedometer), "gpu" (the card with its fan),
    // "cpu" (the chip with its pins), "ram" (the module with its chips) and
    // "ping" (the signal bars).
    property string name
    property color color: Theme.text

    // The paths are drawn in a box of this size.
    readonly property int box: 16
    readonly property real stroke: 1.5
    // The inner hole of "battery", where the level goes (in the box).
    readonly property rect batteryWell: Qt.rect(3.25, 6.25, 8, 3.5)

    readonly property var paths: ({
        power: "M 8 1.75 L 8 7.5 M 4.92 3.94 A 5.5 5.5 0 1 0 11.08 3.94",
        restart: "M 14 8 A 6 6 0 1 1 8 2 C 9.68 2 11.29 2.67 12.49 3.83 L 14 5.33 M 14 2 V 5.33 H 10.67",
        logout: "M 6 14 H 3.33 A 1.33 1.33 0 0 1 2 12.67 V 3.33 A 1.33 1.33 0 0 1 3.33 2 H 6 M 10.67 11.33 L 14 8 L 10.67 4.67 M 14 8 H 6",
        volume: "M 2 6.25 H 4.5 L 8 3.25 V 12.75 L 4.5 9.75 H 2 Z M 10.5 5.75 A 3 3 0 0 1 10.5 10.25 M 12.25 3.75 A 5.5 5.5 0 0 1 12.25 12.25",
        volumeOff: "M 2 6.25 H 4.5 L 8 3.25 V 12.75 L 4.5 9.75 H 2 Z M 2.75 2.75 L 13.25 13.25",
        apps: _square(2.25, 2.25) + _square(9.25, 2.25) + _square(2.25, 9.25) + _square(9.25, 9.25),
        chevron: "M 4.5 10 L 8 6.5 L 11.5 10",
        check: "M 3.5 8.25 L 6.75 11.5 L 12.5 4.75",
        pencil: "M 2.75 13.25 L 3.5 10.25 L 11 2.75 L 13.25 5 L 5.75 12.5 Z M 9.5 4.25 L 11.75 6.5",
        pin: "M 9.75 2.25 L 13.75 6.25 L 11.25 7 L 9 9.25 L 8.75 12.25 L 3.75 7.25 L 6.75 7 L 9 4.75 Z M 2.25 13.75 L 5.5 10.5",
        eye: _eye(),
        eyeOff: _eye() + "M 2.75 2.75 L 13.25 13.25",
        headphones: "M 2.5 11.5 V 8 A 5.5 5.5 0 0 1 13.5 8 V 11.5 M 2.5 9.5 H 4.75 V 13.25 H 2.5 Z M 11.25 9.5 H 13.5 V 13.25 H 11.25 Z",
        speaker: "M 4.25 2 H 11.75 V 14 H 4.25 Z M 8 7 A 2.5 2.5 0 1 0 8 12 A 2.5 2.5 0 1 0 8 7 M 8 4.25 A 0.6 0.6 0 1 0 8 5.45 A 0.6 0.6 0 1 0 8 4.25",
        monitor: "M 2 3 H 14 V 11 H 2 Z M 8 11 V 13.5 M 5 13.5 H 11",
        // The mixer ones: microphone, cycler and mixing desk.
        mic: "M 8 1.75 A 2.25 2.25 0 0 1 10.25 4 V 8 A 2.25 2.25 0 0 1 5.75 8 V 4 A 2.25 2.25 0 0 1 8 1.75 Z M 3.75 7.5 A 4.25 4.25 0 0 0 12.25 7.5 M 8 11.75 V 14.25 M 5.5 14.25 H 10.5",
        micOff: "M 8 1.75 A 2.25 2.25 0 0 1 10.25 4 V 8 A 2.25 2.25 0 0 1 5.75 8 V 4 A 2.25 2.25 0 0 1 8 1.75 Z M 3.75 7.5 A 4.25 4.25 0 0 0 12.25 7.5 M 8 11.75 V 14.25 M 5.5 14.25 H 10.5 M 2.75 2.75 L 13.25 13.25",
        cycle: "M 2.5 6 H 13 L 10.5 3.5 M 13.5 10 H 3 L 5.5 12.5",
        mixer: "M 3 2.5 V 13.5 M 8 2.5 V 13.5 M 13 2.5 V 13.5 M 1.5 9.5 H 4.5 M 6.5 5 H 9.5 M 11.5 11 H 14.5",
        // The clipboard one: a cross.
        close: "M 4.5 4.5 L 11.5 11.5 M 11.5 4.5 L 4.5 11.5",
        // The notification ones.
        bell: _bell(),
        bellOff: _bell() + "M 2.75 2.75 L 13.25 13.25",
        history: "M 2 8 A 6 6 0 1 0 8 2 A 6.5 6.5 0 0 0 3.51 3.83 L 2 5.33 M 2 2 V 5.33 H 5.33 M 8 4.67 V 8 L 10.67 9.33",
        // The Settings ones.
        settings: "M 6.57 3.31 L 6.78 1.72 L 9.22 1.72 L 9.43 3.31 L 10.30 3.67 L 11.58 2.69 L 13.31 4.42 L 12.33 5.70 L 12.69 6.57 L 14.28 6.78 L 14.28 9.22 L 12.69 9.43 L 12.33 10.30 L 13.31 11.58 L 11.58 13.31 L 10.30 12.33 L 9.43 12.69 L 9.22 14.28 L 6.78 14.28 L 6.57 12.69 L 5.70 12.33 L 4.42 13.31 L 2.69 11.58 L 3.67 10.30 L 3.31 9.43 L 1.72 9.22 L 1.72 6.78 L 3.31 6.57 L 3.67 5.70 L 2.69 4.42 L 4.42 2.69 L 5.70 3.67 Z M 8 5.75 A 2.25 2.25 0 1 0 8 10.25 A 2.25 2.25 0 1 0 8 5.75",
        startup: "M 8 1.75 A 6.25 6.25 0 1 0 8 14.25 A 6.25 6.25 0 1 0 8 1.75 Z M 6.75 5.5 L 10.5 8 L 6.75 10.5 Z",
        palette: "M 8 1.75 A 6.25 6.25 0 0 0 8 14.25 C 9.1 14.25 9.6 13.4 9.1 12.5 C 8.6 11.6 9.1 10.5 10.3 10.5 H 11.75 A 2.5 2.5 0 0 0 14.25 8 A 6.25 6.25 0 0 0 8 1.75 Z M 5.25 6.4 A 0.6 0.6 0 1 0 5.25 7.6 A 0.6 0.6 0 1 0 5.25 6.4 M 8 4.15 A 0.6 0.6 0 1 0 8 5.35 A 0.6 0.6 0 1 0 8 4.15 M 10.75 6.4 A 0.6 0.6 0 1 0 10.75 7.6 A 0.6 0.6 0 1 0 10.75 6.4",
        bar: "M 3.5 2.75 H 12.5 A 1.5 1.5 0 0 1 14 4.25 V 11.75 A 1.5 1.5 0 0 1 12.5 13.25 H 3.5 A 1.5 1.5 0 0 1 2 11.75 V 4.25 A 1.5 1.5 0 0 1 3.5 2.75 Z M 5 5.5 H 11",
        // The battery of a peripheral (the "battery" piece): the body and the
        // terminal; BatteryChip paints the level inside (x 3..11, y
        // 6.5..9.5).
        battery: "M 2.75 4.75 H 11.75 A 1 1 0 0 1 12.75 5.75 V 10.25 A 1 1 0 0 1 11.75 11.25 H 2.75 A 1 1 0 0 1 1.75 10.25 V 5.75 A 1 1 0 0 1 2.75 4.75 Z M 14.25 7 V 9",
        // The notebook battery (NotebookBattery): charging and plugged in.
        bolt: "M 9 1.75 L 4.25 8.75 H 7.75 L 7 14.25 L 11.75 7.25 H 8.25 Z",
        plug: "M 6 1.75 V 4.75 M 10 1.75 V 4.75 M 4.5 4.75 H 11.5 V 7.75 A 3.5 3.5 0 0 1 4.5 7.75 Z M 8 11.25 V 14.25",
        // Caffeine mode (the "caffeine" piece): the cup with the steam.
        coffee: "M 2.75 7 H 10.75 V 10 A 3 3 0 0 1 7.75 13 H 5.75 A 3 3 0 0 1 2.75 10 Z M 10.75 8 H 11.5 A 1.5 1.5 0 0 1 11.5 11 H 10.5 M 5 2.5 V 4.5 M 8 2.5 V 4.5",
        // Live captions (the "captions" piece): the screen and the two c.
        captions: "M 3.5 3.25 H 12.5 A 1.75 1.75 0 0 1 14.25 5 V 11 A 1.75 1.75 0 0 1 12.5 12.75 H 3.5 A 1.75 1.75 0 0 1 1.75 11 V 5 A 1.75 1.75 0 0 1 3.5 3.25 Z M 7 6.5 A 1.5 1.5 0 1 0 7 9.5 M 12 6.5 A 1.5 1.5 0 1 0 12 9.5",
        // The peripherals of the "battery" piece (the unknown kind uses
        // "battery").
        mouse: "M 8 1.75 A 4.25 4.25 0 0 1 12.25 6 V 10 A 4.25 4.25 0 0 1 3.75 10 V 6 A 4.25 4.25 0 0 1 8 1.75 Z M 8 4.25 V 6.5",
        headset: "M 2.5 11.5 V 8 A 5.5 5.5 0 0 1 13.5 8 V 11.5 M 2.5 9.5 H 4.75 V 13.25 H 2.5 Z M 11.25 9.5 H 13.5 V 13.25 H 11.25 Z M 12.4 13.25 C 12.4 14.5 11 14.75 9 14.75",
        keyboard: "M 2.5 4 H 13.5 A 1 1 0 0 1 14.5 5 V 11 A 1 1 0 0 1 13.5 12 H 2.5 A 1 1 0 0 1 1.5 11 V 5 A 1 1 0 0 1 2.5 4 Z M 4.5 6.5 H 4.75 M 7.875 6.5 H 8.125 M 11.25 6.5 H 11.5 M 5 9.25 H 11",
        gamepad: "M 4.5 4.5 H 11.5 A 3.25 3.25 0 0 1 14.75 7.75 V 9.5 A 1.75 1.75 0 0 1 11.75 10.5 L 10.5 9 H 5.5 L 4.25 10.5 A 1.75 1.75 0 0 1 1.25 9.5 V 7.75 A 3.25 3.25 0 0 1 4.5 4.5 Z M 5 6 V 8 M 4 7 H 6 M 10.5 6.5 H 10.75 M 12 7.75 H 12.25",
        phone: "M 5 1.75 H 11 A 1 1 0 0 1 12 2.75 V 13.25 A 1 1 0 0 1 11 14.25 H 5 A 1 1 0 0 1 4 13.25 V 2.75 A 1 1 0 0 1 5 1.75 Z M 7 12 H 9",
        picker: "M 10.25 2.5 L 13.5 5.75 L 11.75 7.5 L 8.5 4.25 Z M 9.75 5.5 L 3.75 11.5 L 3.25 14 L 5.75 13.5 L 11.75 7.5",
        // The gamer mode data (GamerStats).
        fps: "M 2.25 11.75 A 6 6 0 1 1 13.75 11.75 M 8 10 L 10.75 6.75",
        gpu: "M 2.75 3.75 H 13.25 A 1 1 0 0 1 14.25 4.75 V 10 A 1 1 0 0 1 13.25 11 H 2.75 A 1 1 0 0 1 1.75 10 V 4.75 A 1 1 0 0 1 2.75 3.75 Z M 6 5.375 A 2 2 0 1 0 6 9.375 A 2 2 0 1 0 6 5.375 M 10.25 6 H 12 M 10.25 8.75 H 12 M 4.5 11 V 13.25 H 9.5 V 11",
        cpu: "M 5 4 H 11 A 1 1 0 0 1 12 5 V 11 A 1 1 0 0 1 11 12 H 5 A 1 1 0 0 1 4 11 V 5 A 1 1 0 0 1 5 4 Z M 6.5 1.75 V 4 M 9.5 1.75 V 4 M 6.5 12 V 14.25 M 9.5 12 V 14.25 M 1.75 6.5 H 4 M 1.75 9.5 H 4 M 12 6.5 H 14.25 M 12 9.5 H 14.25 M 6.75 6.75 H 9.25 V 9.25 H 6.75 Z",
        ram: "M 2.75 4.25 H 13.25 A 1 1 0 0 1 14.25 5.25 V 10.25 H 1.75 V 5.25 A 1 1 0 0 1 2.75 4.25 Z M 3.75 6.5 H 5.75 V 8.25 H 3.75 Z M 7 6.5 H 9 V 8.25 H 7 Z M 10.25 6.5 H 12.25 V 8.25 H 10.25 Z M 3.5 10.25 V 12.25 M 6 10.25 V 12.25 M 10 10.25 V 12.25 M 12.5 10.25 V 12.25",
        ping: "M 3 13.25 V 11 M 6.33 13.25 V 8.5 M 9.67 13.25 V 6 M 13 13.25 V 3.25"
    })

    function _eye(): string {
        return "M 1.5 8 C 3.5 4.5 5.5 3.25 8 3.25 C 10.5 3.25 12.5 4.5 14.5 8 C 12.5 11.5 10.5 12.75 8 12.75 C 5.5 12.75 3.5 11.5 1.5 8 Z M 8 10.25 A 2.25 2.25 0 1 0 8 5.75 A 2.25 2.25 0 1 0 8 10.25 ";
    }

    // The bell: the body, the bottom edge and the clapper.
    function _bell(): string {
        return "M 3.75 11 V 7.25 A 4.25 4.25 0 0 1 12.25 7.25 V 11 L 13.5 12.25 H 2.5 Z M 6.5 13.5 A 1.5 1.5 0 0 0 9.5 13.5 M 8 1.75 V 3 ";
    }

    // Rounded square of the "apps" grid.
    function _square(x: real, y: real): string {
        const s = 4.5, r = 1.25, l = s - r * 2;
        return `M ${x + r} ${y} h ${l} a ${r} ${r} 0 0 1 ${r} ${r} v ${l} a ${r} ${r} 0 0 1 ${-r} ${r} h ${-l} a ${r} ${r} 0 0 1 ${-r} ${-r} v ${-l} a ${r} ${r} 0 0 1 ${r} ${-r} Z `; // i18n: no
    }

    // Shape takes as implicit size the rectangle covered by the strokes, not
    // the box: centered like that, the drawing ends up shifted. The size is
    // the box, explicitly.
    width: box
    height: box
    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        strokeColor: root.color
        strokeWidth: root.stroke
        fillColor: "transparent"
        capStyle: ShapePath.RoundCap
        joinStyle: ShapePath.RoundJoin

        PathSvg {
            path: root.paths[root.name] ?? ""
        }
    }
}
