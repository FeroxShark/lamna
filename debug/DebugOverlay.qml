// i18n: no
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.motion
import qs.theme
import qs.services as Services

// Instrumentation overlay (SMOOTHNESS §8) and IPC control:
//
//     ./run.sh ipc call debug overlay    shows or hides the overlay
//     ./run.sh ipc call debug slowmo     toggles slow motion
//     ./run.sh ipc call debug speed 0.5  sets Motion.speedScale
//     ./run.sh ipc call debug reduced    toggles reducedMotion
//     ./run.sh ipc call debug status
//     ./run.sh ipc call debug stats      the overlay numbers, as text
//     ./run.sh ipc call debug measure    slow operation log without the overlay
//     ./run.sh ipc call debug slow 5     forces a 5 ms operation (test)
//     ./run.sh ipc call debug backdrop light|dark|saturated|off
//     ./run.sh ipc call debug checklist  starts the §11 checklist
//     ./run.sh ipc call debug report     its result
//
// While the overlay is visible (or with `measure`, or during the checklist)
// the log of slow UI thread operations stays on (see Debug.qml).
//
// It enters and leaves from the top edge with Motion.smooth; toggling it
// halfway redirects the spring. It only measures while visible.
Scope {
    id: root

    required property ShellScreen screen
    property bool shown: Quickshell.env("SHELL_DEBUG_OVERLAY") === "1"
    // Something is visible: it is open or still leaving. `reveal.value` covers
    // the instant where `shown` already changed and the spring has not started.
    readonly property bool showing: shown || reveal.running || reveal.value !== 0
    // Slow operation log without the overlay on screen.
    property bool measuring: false

    // Only if Hyprland does not report the monitor's refresh rate.
    readonly property real fallbackHz: 200
    readonly property HyprlandMonitor monitor: Hyprland.monitorFor(screen)
    readonly property string outputName: screen?.name ?? ""
    readonly property real targetHz: monitor?.lastIpcObject?.refreshRate ?? fallbackHz

    Component.onCompleted: Hyprland.refreshMonitors()

    function describe(): string {
        return `overlay=${shown ? "on" : "off"} speedScale=${Motion.speedScale} reducedMotion=${Motion.reducedMotion} measure=${Debug.active} slow=${Debug.slowCount}`;
    }

    IpcHandler {
        target: "debug"

        function overlay(): string {
            root.shown = !root.shown;
            return root.describe();
        }
        function slowmo(): string {
            Motion.speedScale = Motion.speedScale === 1 ? Motion.slowScale : 1;
            return root.describe();
        }
        function speed(scale: real): string {
            if (scale > 0)
                Motion.speedScale = scale;
            return root.describe();
        }
        function reduced(): string {
            Motion.reducedMotion = !Motion.reducedMotion;
            return root.describe();
        }
        function status(): string {
            return root.describe();
        }
        function measure(): string {
            root.measuring = !root.measuring;
            return root.describe();
        }
        // Keeps the UI thread busy for `ms` milliseconds inside Debug.measure: to
        // see that the slow operation log works.
        function slow(ms: real): string {
            Debug.measure("debug.slow", () => {
                const end = Date.now() + ms;
                while (Date.now() < end) {}
            });
            return `slow=${Debug.slowCount} last=${Debug.lastSlow || "-"}${Debug.active ? "" : " (measuring is off: turn on the overlay or `debug measure`)"}`;
        }
        function backdrop(name: string): string {
            return backdropLayer.set(name);
        }
        function checklist(): string {
            return checks.start();
        }
        function report(): string {
            if (checks.running)
                return "running";
            return checks.report || "not run yet: `debug checklist`";
        }
        function stats(): string {
            if (!stats.active)
                return "overlay hidden: not measuring";
            return `fps=${stats.fps.toFixed(1)} hz=${root.targetHz.toFixed(0)} frameMs=${stats.avgMs.toFixed(2)} worstMs=${stats.worstMs.toFixed(2)} dropped=${stats.dropped} windowS=${stats.windowSeconds} animDropped=${stats.animDropped} animFrames=${stats.animFrames}`;
        }
        // lang-check: legacy-start
        function medir(): string { return measure(); }
        function lento(ms: real): string { return slow(ms); }
        function fondo(name: string): string { return backdrop(name); }
        function informe(): string { return report(); }
        // lang-check: legacy-end
    }

    Spring {
        id: reveal
        objectName: "overlay"
        token: root.shown ? Motion.smooth : Motion.smoothExit
        to: root.shown ? 1 : 0
        fade: true
    }

    FrameStats {
        id: stats
        active: root.showing || checks.running
        targetHz: root.targetHz
    }

    Binding {
        target: Debug
        property: "active"
        value: root.showing || root.measuring || checks.running
    }

    Checklist {
        id: checks
        stats: stats
    }

    Backdrop {
        id: backdropLayer
        screen: root.screen
    }

    PanelWindow {
        id: win

        screen: root.screen
        // With a fullscreen window on the monitor, unmapped while not shown
        // (Clients.fullscreenOn: it would block the game's direct scanout).
        visible: root.showing || !Services.Clients.fullscreenOn(root.outputName)
        // Otherwise always mapped (hidden is transparent): mapping and unmapping
        // costs tens of ms, and that made whatever was animating at that moment
        // drop frames.
        color: "transparent"
        // Takes no clicks or keyboard: it is read-only.
        mask: Region {}
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "shell-debug"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        anchors {
            top: true
            right: true
        }
        margins {
            top: Theme.space.sm
            right: Theme.space.lg
        }
        // The height includes the travel of the entrance.
        implicitWidth: panel.width
        implicitHeight: panel.height + Motion.enterOffset

        Rectangle {
            id: panel

            width: Theme.space.xxl * 7
            height: rows.height + Theme.space.md * 2
            y: Motion.enterOffset - Motion.offsetAt(reveal.value)
            opacity: reveal.value
            scale: Motion.scaleAt(reveal.value)
            transformOrigin: Item.Top

            color: Theme.material.thick
            radius: Theme.radius.md
            border.width: 1
            border.color: Theme.edgeBottom

            Column {
                id: rows

                x: Theme.space.md
                y: Theme.space.md
                width: parent.width - Theme.space.md * 2
                spacing: Theme.space.xs

                StatRow {
                    label: "fps"
                    value: `${stats.fps.toFixed(0)} of ${root.targetHz.toFixed(0)}`
                }
                StatRow {
                    label: "frame"
                    value: `${stats.avgMs.toFixed(2)} ms`
                }
                StatRow {
                    label: `worst in ${stats.windowSeconds} s`
                    value: `${stats.worstMs.toFixed(2)} ms`
                }
                StatRow {
                    label: `dropped in ${stats.windowSeconds} s`
                    value: stats.dropped
                    alert: stats.dropped > 0
                }
                StatRow {
                    label: "last animation"
                    value: `${stats.animDropped} of ${stats.animFrames}`
                    alert: stats.animDropped > 0
                }
                StatRow {
                    label: "speed"
                    value: `${Motion.speedScale}×${Motion.reducedMotion ? " · reduced" : ""}`
                    alert: Motion.speedScale !== 1 || Motion.reducedMotion
                    alertColor: Theme.warning
                }

                // Pulse: advances one pixel per frame. A hitch shows as a jump and is
                // painted red.
                Item {
                    width: parent.width
                    height: Theme.space.xs

                    Rectangle {
                        width: Theme.space.sm
                        height: parent.height
                        radius: height / 2
                        x: stats.frame % (parent.width - width)
                        color: stats.lastLate ? Theme.critical : Theme.accent
                    }
                }
            }
        }
    }

    component StatRow: Item {
        property string label
        property var value
        property bool alert: false
        property color alertColor: Theme.critical

        width: parent.width
        height: valueText.implicitHeight

        Text {
            text: parent.label
            font: Theme.type.caption
            color: Theme.textMuted
            renderType: Theme.textRenderType
        }
        Text {
            id: valueText

            anchors.right: parent.right
            text: parent.value
            font: Theme.type.label
            color: parent.alert ? parent.alertColor : Theme.text
            renderType: Theme.textRenderType
        }
    }
}
