pragma Singleton
import QtQml
// The "fake launcher": counts the mpvpapers the code launches and kills,
// without launching anything for real, and answers whatever it is told to
// hyprctl and the file.
QtObject {
    // Environment the code sees (delays in ms: cut, hide, read, retry).
    property var envs: ({ XDG_RUNTIME_DIR: "/tmp/fp/run", SHELL_WALLPAPER_ABSENCE_MS: "300,300,40,200" })
    property var files: ({})
    property string layersText: ""
    property var starts: []
    property int alive: 0
    property int maxAlive: 0
    property int hyprctlCalls: 0
    property var procs: []
    function setFile(path: string, on: bool) {
        const f = Object.assign({}, files);
        f[path] = on;
        files = f;
    }
    function layers(n: int): string {
        return Array(n).fill('{"namespace": "mpvpaper", "pid": -1}').join("\n"); // i18n: no
    }
    // The first frame of the live mpvpaper (mpv prints "V: …").
    function frame() {
        for (const p of procs) {
            if (p.running && p.command[0] === "setpriv")
                p.stdout.read("V: 00:00:01 / 00:00:10"); // i18n: no
        }
    }
}
