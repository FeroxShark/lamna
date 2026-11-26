// i18n: no
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.motion
import qs.theme
import qs.services as Services

// Overlay de instrumentación (SMOOTHNESS §8) y control por IPC:
//
//     ./run.sh ipc call debug overlay    muestra u oculta el overlay
//     ./run.sh ipc call debug slowmo     alterna la cámara lenta
//     ./run.sh ipc call debug speed 0.5  fija Motion.speedScale
//     ./run.sh ipc call debug reduced    alterna reducedMotion
//     ./run.sh ipc call debug status
//     ./run.sh ipc call debug stats      los números del overlay, como texto
//     ./run.sh ipc call debug measure    log de operaciones lentas sin overlay
//     ./run.sh ipc call debug slow 5     fuerza una operación de 5 ms (prueba)
//     ./run.sh ipc call debug backdrop light|dark|saturated|off
//     ./run.sh ipc call debug checklist  arranca el checklist de §11
//     ./run.sh ipc call debug report     su resultado
//
// Mientras el overlay se ve (o con `medir`, o durante el checklist) queda
// prendido el log de operaciones lentas del hilo de UI (ver Debug.qml).
//
// Entra y sale desde el borde de arriba con Motion.smooth; si se lo togglea
// a mitad de camino el resorte se redirige. Solo mide mientras se ve.
Scope {
    id: root

    required property ShellScreen screen
    property bool shown: Quickshell.env("SHELL_DEBUG_OVERLAY") === "1"
    // Se ve algo: está abierto o todavía está saliendo. `reveal.value` cubre
    // el instante en que `shown` ya cambió y el resorte todavía no arrancó.
    readonly property bool showing: shown || reveal.running || reveal.value !== 0
    // Log de operaciones lentas sin el overlay a la vista.
    property bool measuring: false

    // Solo si Hyprland no informa el refresco del monitor.
    readonly property real fallbackHz: 200
    readonly property HyprlandMonitor monitor: Hyprland.monitorFor(screen)
    readonly property string outputName: screen?.name ?? ""
    readonly property real targetHz: monitor?.lastIpcObject?.refreshRate ?? fallbackHz

    Component.onCompleted: Hyprland.refreshMonitors()

    function describe(): string {
        return `overlay=${shown ? "on" : "off"} speedScale=${Motion.speedScale} reducedMotion=${Motion.reducedMotion} medir=${Debug.active} lentas=${Debug.slowCount}`;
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
        // Ocupa el hilo de UI `ms` milisegundos adentro de Debug.mide: para
        // ver que el log de operaciones lentas anda.
        function slow(ms: real): string {
            Debug.measure("debug.lento", () => {
                const end = Date.now() + ms;
                while (Date.now() < end) {}
            });
            return `lentas=${Debug.slowCount} última=${Debug.lastSlow || "-"}${Debug.active ? "" : " (measuring is off: turn on the overlay or `debug measure`)"}`;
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
            return `fps=${stats.fps.toFixed(1)} hz=${root.targetHz.toFixed(0)} frameMs=${stats.avgMs.toFixed(2)} peorMs=${stats.worstMs.toFixed(2)} perdidos=${stats.dropped} ventanaS=${stats.windowSeconds} animPerdidos=${stats.animDropped} animFrames=${stats.animFrames}`;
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
        // Con un fullscreen en el monitor, desmapeada mientras no se muestre
        // (Clients.fullscreenOn: bloquearía el direct scanout del juego).
        visible: root.showing || !Services.Clients.fullscreenOn(root.outputName)
        // Fuera de eso, siempre mapeada (oculto es transparente): mapear y desmapear
        // cuesta decenas de ms, y eso le hacía perder frames a lo que se
        // estuviera animando en ese momento.
        color: "transparent"
        // No recibe clicks ni teclado: es solo lectura.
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
        // El alto incluye el recorrido de la entrada.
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
                    value: `${stats.fps.toFixed(0)} de ${root.targetHz.toFixed(0)}`
                }
                StatRow {
                    label: "frame"
                    value: `${stats.avgMs.toFixed(2)} ms`
                }
                StatRow {
                    label: `peor en ${stats.windowSeconds} s`
                    value: `${stats.worstMs.toFixed(2)} ms`
                }
                StatRow {
                    label: `perdidos en ${stats.windowSeconds} s`
                    value: stats.dropped
                    alert: stats.dropped > 0
                }
                StatRow {
                    label: "última animación"
                    value: `${stats.animDropped} de ${stats.animFrames}`
                    alert: stats.animDropped > 0
                }
                StatRow {
                    label: "velocidad"
                    value: `${Motion.speedScale}×${Motion.reducedMotion ? " · reducido" : ""}`
                    alert: Motion.speedScale !== 1 || Motion.reducedMotion
                    alertColor: Theme.warning
                }

                // Pulso: avanza un píxel por frame. Un tirón se ve como un
                // salto y se pinta de rojo.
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
