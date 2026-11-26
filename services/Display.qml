pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.motion

// Luz nocturna y escala de grises (Ferox 2026-11-10): dos ajustes aparte y
// combinables, con su intensidad, que vienen apagados y solo se prenden a
// mano (Configuración → Comportamiento → Pantalla, o `ipc call configuracion
// ajuste nightLight true`). Se aplican con una matriz de color (CTM) que
// hace la placa, por pantalla/ctm (hyprland-ctm-control-v1): sin shader,
// sin costo de GPU y sin cortar el direct scanout. Con NVIDIA Hyprland no
// anima el CTM, así que el cambio lo funde este servicio (Motion.standard).
// Con los dos apagados el proceso no corre y la pantalla queda como siempre.
//
// Matriz = cálido · grises: primero se saca el color (mezcla con la
// luminancia Rec. 709) y después se tiñe con el blanco de la temperatura.
Singleton {
    id: root

    readonly property bool nightOn: Settings.setting("nightLight") === true
    readonly property bool grayOn: Settings.setting("grayscale") === true
    readonly property real nightTarget: nightOn ? Settings.setting("nightIntensity") / 100 : 0
    readonly property real grayTarget: grayOn ? Settings.setting("grayIntensity") / 100 : 0
    // Lo que se ve ahora (fundido hacia el destino).
    property real night: nightTarget
    property real gray: grayTarget
    Behavior on night {
        NumberAnimation {
            duration: Motion.standard
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Motion.curveEnter
        }
    }
    Behavior on gray {
        NumberAnimation {
            duration: Motion.standard
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Motion.curveEnter
        }
    }
    readonly property bool active: night > 0.001 || gray > 0.001 || nightOn || grayOn
    property string lastError: ""

    // 6500 K (neutro) a 2700 K con intensidad 1.
    readonly property real kelvin: 6500 - night * 3800

    // El blanco de una temperatura (aproximación de Tanner Helland),
    // normalizado a 6500 K.
    function _rgb(k: real): var {
        const t = k / 100;
        const r = t <= 66 ? 255 : 329.698727446 * Math.pow(t - 60, -0.1332047592);
        const g = t <= 66 ? 99.4708025861 * Math.log(t) - 161.1195681661 : 288.1221695283 * Math.pow(t - 60, -0.0755148492);
        const b = t >= 66 ? 255 : t <= 19 ? 0 : 138.5177312231 * Math.log(t - 10) - 305.0447927307;
        const c = v => Math.max(0, Math.min(255, v)) / 255;
        return [c(r), c(g), c(b)];
    }
    function matrix(): var {
        const w = _rgb(kelvin);
        const n = _rgb(6500);
        const tint = [w[0] / n[0], w[1] / n[1], w[2] / n[2]];
        const L = [0.2126, 0.7152, 0.0722];
        const m = [];
        for (let row = 0; row < 3; row++)
            for (let col = 0; col < 3; col++) {
                const g = (1 - gray) * (row === col ? 1 : 0) + gray * L[col];
                m.push(Math.min(1, tint[row]) * g);
            }
        return m;
    }
    function _send() {
        if (!ctm.running)
            return;
        ctm.write(matrix().map(v => v.toFixed(4)).join(" ") + "\n");
    }
    onNightChanged: _send()
    onGrayChanged: _send()

    function describe(): string {
        return `noche=${nightOn ? Math.round(nightTarget * 100) + " %" : "off"} grises=${grayOn ? Math.round(grayTarget * 100) + " %" : "off"} ahora=${night.toFixed(2)}/${gray.toFixed(2)} ${Math.round(kelvin)} K ctm=${ctm.running ? "corriendo" : "parado"} error=${lastError || "-"}`;
    }

    Process {
        id: ctm

        command: [Quickshell.shellPath("display/ctm")]
        running: root.active
        stdinEnabled: true
        onStarted: root._send()
        stderr: StdioCollector {
            onStreamFinished: if (text.trim() !== "") root.lastError = text.trim()
        }
    }
}
