pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.i18n

// Screen recording with gpu-screen-recorder (the GPU encoder, NVENC: light).
// The IPC is in RecordingIpc; the region is picked by the selector in capture/
// (Capture.pickForRecording) and arrives here through startRegion().
//
//     Recording.toggle()          records the focused monitor, or stops
//     Recording.startRegion(r)    records that global rect (already cropped to one monitor)
//     Recording.stop()            stops and saves
//
// Saves to ~/Videos/Grabaciones/grabacion_<date>.mp4 (the output names are kept
// as they were, so existing files and paths still match). The system audio
// (default_output) is recorded if `audio` (SHELL_RECORDING_AUDIO, or the legacy
// SHELL_GRABACION_AUDIO; live with `ipc call recording audio`). Stopping sends a
// SIGINT: gpu-screen-recorder closes the file and exits; only then it notifies
// (notify-send, clicking opens the folder). While recording, the pill of the
// recorded monitor shows a red dot (maquetas/MaquetaA).
//
// The process is a child of the shell: if Quickshell reloads or closes in the
// middle of a recording, it cuts it.
Singleton {
    id: root

    // idle → recording → saving (waiting for it to exit) → idle.
    property string state: "idle"
    readonly property bool recording: state === "recording"
    readonly property bool busy: state !== "idle"

    // What is recorded: the monitor (for the red dot) and, if it is a region, the rect.
    property string screenName: ""
    property string region: ""
    readonly property string _audioEnv: Quickshell.env("SHELL_RECORDING_AUDIO") || Quickshell.env("SHELL_GRABACION_AUDIO") || "" // lang-check: no
    property bool audio: (_audioEnv || "1") !== "0"

    // The file of the recording in progress, the last one saved and the last error.
    property string file: ""
    property string lastFile: ""
    property string lastError: ""
    property int recordings: 0

    readonly property string outDir: Quickshell.env("HOME") + "/Videos/Grabaciones"
    // Frames per second of the video: gpu-screen-recorder's default. Recording at
    // the main monitor's 200 Hz weighs three times as much and does not show in any common player.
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
    // `r` in Hyprland's global coordinates, inside a single monitor.
    // Even sides: the encoder works in 2 px blocks.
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
        if (state !== "recording")
            return;
        state = "saving";
        recorder.signal(2);
    }

    function _start(target: var) {
        lastError = "";
        file = `${outDir}/grabacion_${Qt.formatDateTime(new Date(), "yyyy-MM-dd_HH-mm-ss")}.mp4`;
        const args = target.concat(["-f", String(fps), "-c", "mp4", "-v", "no"]);
        if (audio)
            args.push("-a", "default_output");
        args.push("-o", file);
        // exec: the SIGINT from stop() reaches gpu-screen-recorder, not bash.
        recorder.command = ["bash", "-c", `mkdir -p "$1" && shift && exec gpu-screen-recorder "$@"`, "recording", outDir].concat(args); // i18n: no
        recorder.running = true;
        state = "recording";
    }

    function _finished(code: int) {
        const wasStopped = state === "saving";
        state = "idle";
        if (code === 0 && wasStopped) {
            lastFile = file;
            recordings += 1;
            // Detached: notify-send with an action waits for the click, and that
            // cannot depend on the shell being alive.
            Quickshell.execDetached(["bash", "-c", 'act=$(notify-send -a recording -i video-x-generic -A default="$3" "$4" "${1/#$HOME/\\~}" 2>/dev/null) && [ -n "$act" ] && xdg-open "$2"', "recording", file, outDir, I18n.tr("Open folder"), I18n.tr("Recording saved")]);
            return;
        }
        lastError = wasStopped ? I18n.tr("gpu-screen-recorder exited with code {code}", { code: code }) : I18n.tr("gpu-screen-recorder stopped unexpectedly (code {code}){detail}", { code: code, detail: root._lastLine(errors.text) });
        console.warn("recording:", lastError);
        Quickshell.execDetached(["bash", "-c", 'timeout 3 notify-send -a recording -u critical "$2" "$1" 2>/dev/null || true', "recording", lastError, I18n.tr("Recording failed")]);
    }

    function _lastLine(text: string): string {
        const line = text.trim().split("\n").pop();
        return line ? ": " + line : "";
    }

    function describe(): string {
        return `state=${state} monitor=${screenName || "-"} region=${region || "-"} audio=${audio} file=${file || "-"} last=${lastFile || "-"} recordings=${recordings} error=${lastError || "-"}`;
    }

    Process {
        id: recorder

        stderr: StdioCollector {
            id: errors
        }
        onExited: code => root._finished(code)
    }
}
