pragma Singleton
import QtQml
// El «lanzador falso»: cuenta los mpvpaper que el código lanza y mata, sin
// lanzar nada de verdad, y contesta lo que se le diga a hyprctl y al archivo.
QtObject {
    // Entorno que ve el código (esperas en ms: corta, ocultar, leer, reintento).
    property var envs: ({ XDG_RUNTIME_DIR: "/tmp/fp/run", SHELL_FONDO_AUSENCIA_MS: "300,300,40,200" })
    property var files: ({})
    property string capasText: ""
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
    // El primer cuadro del mpvpaper vivo (mpv imprime «V: …»).
    function frame() {
        for (const p of procs) {
            if (p.running && p.command[0] === "setpriv")
                p.stdout.read("V: 00:00:01 / 00:00:10"); // i18n: no
        }
    }
}
