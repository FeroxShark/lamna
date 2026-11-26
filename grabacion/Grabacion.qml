pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.i18n

// Grabación de pantalla con gpu-screen-recorder (encoder de la GPU, NVENC:
// liviano). El IPC está en GrabacionIpc; la región la elige el selector de
// captura/ (Captura.pickForRecording) y llega acá con startRegion().
//
//     Grabacion.toggle()          graba el monitor enfocado, o para
//     Grabacion.startRegion(r)    graba ese rect global (ya recortado a un monitor)
//     Grabacion.stop()            para y guarda
//
// Guarda en ~/Videos/Grabaciones/grabacion_<fecha>.mp4. El audio del sistema
// (default_output) va si `audio` (SHELL_GRABACION_AUDIO, en vivo con
// `ipc call grabacion audio`). Parar es un SIGINT: gpu-screen-recorder
// cierra el archivo y sale; recién ahí avisa (notify-send, click abre la
// carpeta). Mientras graba, la pastilla del monitor grabado lleva un punto
// rojo (maquetas/MaquetaA).
//
// El proceso es hijo del shell: si Quickshell recarga o se cierra en medio
// de una grabación, la corta.
Singleton {
    id: root

    // idle → grabando → guardando (esperando que salga) → idle.
    property string state: "idle"
    readonly property bool recording: state === "grabando"
    readonly property bool busy: state !== "idle"

    // Qué se graba: el monitor (para el punto rojo) y, si es región, el rect.
    property string screenName: ""
    property string region: ""
    readonly property string _audioEnv: Quickshell.env("SHELL_RECORDING_AUDIO") || Quickshell.env("SHELL_GRABACION_AUDIO") || "" // lang-check: no
    property bool audio: (_audioEnv || "1") !== "0"

    // El archivo de la grabación en curso, el último guardado y el último error.
    property string file: ""
    property string lastFile: ""
    property string lastError: ""
    property int recordings: 0

    readonly property string outDir: Quickshell.env("HOME") + "/Videos/Grabaciones"
    // Cuadros por segundo del video: el de defecto de gpu-screen-recorder.
    // Grabar a los 200 Hz del principal pesa el triple y no se ve en ningún
    // reproductor común.
    readonly property int fps: 60

    function focusedOutput(): string {
        return Hyprland.focusedMonitor?.name ?? (Quickshell.env("SHELL_MAIN_OUTPUT") || (Quickshell.screens[0]?.name ?? ""));
    }

    function toggle() {
        if (busy)
            stop();
        else
            startMonitor("");
    }
    function startMonitor(screen: string) {
        if (busy)
            return;
        screenName = screen || focusedOutput();
        region = "";
        _start(["-w", screenName]);
    }
    // `r` en coordenadas globales de Hyprland, dentro de un solo monitor.
    // Lados pares: el encoder trabaja en bloques de 2 px.
    function startRegion(r: rect) {
        if (busy)
            return;
        const w = Math.floor(r.width / 2) * 2, h = Math.floor(r.height / 2) * 2;
        if (w < 2 || h < 2) {
            lastError = I18n.tr("empty region");
            return;
        }
        const s = Quickshell.screens.find(s => r.x + r.width / 2 >= s.x && r.x + r.width / 2 < s.x + s.width && r.y + r.height / 2 >= s.y && r.y + r.height / 2 < s.y + s.height);
        screenName = s?.name ?? focusedOutput();
        region = `${w}x${h}+${Math.round(r.x)}+${Math.round(r.y)}`;
        _start(["-w", "region", "-region", region]);
    }
    function stop() {
        if (state !== "grabando")
            return;
        state = "guardando";
        recorder.signal(2);
    }

    function _start(target: var) {
        lastError = "";
        file = `${outDir}/grabacion_${Qt.formatDateTime(new Date(), "yyyy-MM-dd_HH-mm-ss")}.mp4`;
        const args = target.concat(["-f", String(fps), "-c", "mp4", "-v", "no"]);
        if (audio)
            args.push("-a", "default_output");
        args.push("-o", file);
        // exec: el SIGINT de stop() le llega a gpu-screen-recorder, no a bash.
        recorder.command = ["bash", "-c", `mkdir -p "$1" && shift && exec gpu-screen-recorder "$@"`, "grabacion", outDir].concat(args); // i18n: no
        recorder.running = true;
        state = "grabando";
    }

    function _finished(code: int) {
        const wasStopped = state === "guardando";
        state = "idle";
        if (code === 0 && wasStopped) {
            lastFile = file;
            recordings += 1;
            // Detached: notify-send con acción espera el click, y eso no
            // puede depender de la vida del shell.
            Quickshell.execDetached(["bash", "-c", 'act=$(notify-send -a grabacion -i video-x-generic -A default="$3" "$4" "${1/#$HOME/\\~}" 2>/dev/null) && [ -n "$act" ] && xdg-open "$2"', "grabacion", file, outDir, I18n.tr("Open folder"), I18n.tr("Recording saved")]);
            return;
        }
        lastError = wasStopped ? I18n.tr("gpu-screen-recorder exited with code {code}", { code: code }) : I18n.tr("gpu-screen-recorder stopped unexpectedly (code {code}){detail}", { code: code, detail: root._lastLine(errors.text) });
        console.warn("grabacion:", lastError);
        Quickshell.execDetached(["bash", "-c", 'timeout 3 notify-send -a grabacion -u critical "$2" "$1" 2>/dev/null || true', "grabacion", lastError, I18n.tr("Recording failed")]);
    }

    function _lastLine(text: string): string {
        const line = text.trim().split("\n").pop();
        return line ? ": " + line : "";
    }

    function describe(): string {
        return `estado=${state} monitor=${screenName || "-"} region=${region || "-"} audio=${audio} archivo=${file || "-"} ultimo=${lastFile || "-"} grabaciones=${recordings} error=${lastError || "-"}`;
    }

    Process {
        id: recorder

        stderr: StdioCollector {
            id: errors
        }
        onExited: code => root._finished(code)
    }
}
