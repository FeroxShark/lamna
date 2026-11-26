pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.motion

// El modo gamer (el `hypr-perf-mode` de ~/Proyectos/modos: sin blur, sin
// animaciones, sin sombras) y los datos que la pastilla muestra mientras
// dura. El shell no lo prende ni lo apaga: lo detecta.
//
//     Gamer.active                 la pastilla va con su sólido (MaquetaA)
//     Gamer.gpuTemp / gpuUse       °C y %, de nvidia-smi
//     Gamer.cpuTemp                °C, de /sys (k10temp, zenpower o coretemp)
//     Gamer.cpuUse                 %, de /proc/stat (entre dos lecturas)
//     Gamer.ping                   ms a `pingHost`
//     Gamer.ramUsed / ramPct       GiB y % de memoria en uso, de /proc/meminfo
//     Gamer.level(dato, valor)     0 bien, 1 exigido, 2 al límite, -1 sin
//                                  dato o sin estado (el color del número)
//     Gamer.heat(dato, valor)      0..3 de frío a muy caliente, -1 sin dato
//                                  (el fondo de las temperaturas)
//     Gamer.fps                    los del juego, si corre bajo MangoHud
//     Gamer.viewers                cuántas pastillas muestran los datos
//
// Detección: hypr-perf-mode deja su estado previo en
// $XDG_RUNTIME_DIR/hypr-perf-mode/previo.lua mientras está prendido. Se mira
// ese archivo (inotify, y cada `pollMs` por si la carpeta todavía no
// existía: es un stat, no un proceso) y se confirma una vez con
// `hyprctl getoption decoration:blur:enabled`: un `hyprctl reload` a mano con
// el modo prendido deja el archivo pero devuelve el blur, y ahí el vidrio se
// ve bien. SHELL_GAMER=1|0 o `ipc call gamer on|off` lo fuerzan (una
// instancia de prueba no toca Hyprland); `auto` vuelve a detectar.
//
// Los datos se leen solo con el modo prendido y alguna pastilla mostrándolos
// (`viewers`), y `holdMs` más para que pasar el mouse dos veces no relance
// nada. Nunca más de una lectura cada `sampleSec` segundos:
//   - GPU: un `nvidia-smi -l` que queda corriendo (un proceso, no uno por
//     lectura).
//   - CPU: el `temp1_input` del sensor, un archivo de /sys.
//   - Ping: un `ping -i` que queda corriendo.
//   - RAM: /proc/meminfo (en uso = MemTotal - MemAvailable).
//   - Fps: solo se miden desde adentro del juego, así que los mide MangoHud
//     (con el HUD vacío: gamer/MangoHud.conf) y los deja en su log, un CSV
//     en `fpsDir` (tmpfs). `gamer_fps.py` queda corriendo y avisa cuando
//     cambian; sin un juego bajo MangoHud no hay fps (-1) y la pastilla no
//     los muestra. Cómo se activa para los juegos: docs/modo-gamer.md.
// Un valor que todavía no llegó, o que se perdió, es -1.
Singleton {
    id: root

    readonly property string stateFile: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/hypr-perf-mode/previo.lua"
    readonly property int pollMs: 2000
    // Segundos entre lecturas (nvidia-smi -l, ping -i, el sensor de /sys).
    readonly property int sampleSec: 2
    readonly property int holdMs: 10000
    // Provisorio (lo ve Ferox): SHELL_GAMER_PING lo cambia.
    readonly property string pingHost: Quickshell.env("SHELL_GAMER_PING") || "1.1.1.1"
    // Donde MangoHud deja su log (el `output_folder` de gamer/MangoHud.conf).
    readonly property string fpsDir: Quickshell.env("SHELL_GAMER_FPS_DIR") || "/tmp/shell-fps"
    readonly property string fpsScript: Quickshell.shellPath("services/gamer_fps.py")

    // "auto" (lo que diga Hyprland), "on" u "off".
    property string mode: {
        const e = Quickshell.env("SHELL_GAMER");
        return e === "1" ? "on" : e === "0" ? "off" : "auto";
    }
    // El archivo de estado existe y no está vacío.
    property bool stateOn: false
    // Hyprland confirmó que el blur está apagado.
    property bool blurOff: false
    readonly property bool detected: stateOn && blurOff
    readonly property bool active: mode === "on" || (mode === "auto" && detected)

    // 0 = el vidrio, 1 = el sólido del modo gamer, por resorte. Piso de
    // `solid` de TODA Surface del shell (ui/Surface): con 1 ninguna conserva
    // shader, textura del fondo ni HoverHandler.
    readonly property real solid: Math.max(0, Math.min(1, solidFade.value))
    Spring {
        id: solidFade
        objectName: "gamer.solido"
        token: root.active ? Motion.smooth : Motion.smoothExit
        to: root.active ? 1 : 0
        fade: true
    }

    property int viewers: 0
    readonly property bool sampling: active && (viewers > 0 || hold.running)

    property int gpuTemp: -1
    property int gpuUse: -1
    property int cpuTemp: -1
    property int cpuUse: -1
    property real ping: -1
    property int fps: -1
    property real ramUsed: -1
    property int ramPct: -1

    // Cuándo un dato pasa a exigido y a al límite (provisorios, a confirmar
    // con Ferox). Los fps van al revés: menos es peor. El uso de la GPU y
    // del procesador no tiene estado: en un juego, mucho uso es lo normal.
    readonly property var limits: ({
            fps: [60, 30],
            gpuTemp: [75, 85],
            cpuTemp: [85, 95],
            ram: [75, 90],
            ping: [60, 120]
        })
    // Las temperaturas, de frío a muy caliente: frío, normal, caliente y
    // muy caliente (las paradas de `Theme.gamerHeat`). Provisorias.
    readonly property var heatStops: ({
            gpuTemp: [40, 60, 75, 85],
            cpuTemp: [45, 65, 85, 95]
        })
    function heat(kind: string, v: real): real {
        const s = heatStops[kind];
        if (s === undefined || v < 0)
            return -1;
        if (v <= s[0])
            return 0;
        for (let i = 0; i < s.length - 1; i++) {
            if (v <= s[i + 1])
                return i + (v - s[i]) / (s[i + 1] - s[i]);
        }
        return s.length - 1;
    }
    function level(kind: string, v: real): int {
        const l = limits[kind];
        if (l === undefined || v < 0)
            return -1;
        if (l[0] > l[1])
            return v < l[1] ? 2 : v < l[0] ? 1 : 0;
        return v >= l[1] ? 2 : v >= l[0] ? 1 : 0;
    }

    function setMode(name: string): bool {
        if (name !== "auto" && name !== "on" && name !== "off")
            return false;
        mode = name;
        return true;
    }
    // Mirar ya, sin esperar al próximo vistazo (`ipc call gamer revisar`:
    // para que hypr-perf-mode avise al prender o apagar).
    function refresh() {
        _tries = 0;
        stateView.reload();
        if (stateOn)
            _askBlur();
    }
    function describe(): string {
        return `activo=${active} modo=${mode} archivo=${stateOn} blurApagado=${blurOff} mirando=${viewers} leyendo=${sampling} fps=${fps < 0 ? "ninguno" : fps} gpu=${gpuTemp}C/${gpuUse}% cpu=${cpuTemp}C/${cpuUse}% ram=${ramUsed < 0 ? -1 : ramUsed.toFixed(1)}GiB/${ramPct}% ping=${ping < 0 ? -1 : Math.round(ping)}ms host=${pingHost} sensorCpu=${_cpuPath || "ninguno"}`;
    }

    onViewersChanged: {
        if (viewers <= 0)
            hold.restart();
    }
    onSamplingChanged: {
        if (sampling && _cpuPath === "" && !cpuFinder.running && !_cpuSearched)
            cpuFinder.running = true;
        if (sampling && _cpuPath !== "")
            cpuFile.reload();
    }

    // --- Detección ----------------------------------------------------------

    // Veces que se le preguntó a Hyprland desde el último cambio del
    // archivo: se escribe antes de aplicar la config, así que la primera
    // respuesta puede llegar tarde. Después de `_maxTries` no se insiste (un
    // archivo viejo no lanza un hyprctl cada dos segundos para siempre).
    property int _tries: 0
    readonly property int _maxTries: 3

    function _setState(on: bool) {
        if (on === stateOn)
            return;
        stateOn = on;
        _tries = 0;
        if (on)
            _askBlur();
        else
            blurOff = false;
    }
    function _askBlur() {
        if (blur.running) {
            blur.stale = true;
            return;
        }
        _tries += 1;
        blur.running = true;
    }

    FileView {
        id: stateView

        path: root.stateFile
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root._setState(text().trim().length > 0)
        onLoadFailed: root._setState(false)
    }
    Timer {
        interval: root.pollMs
        repeat: true
        running: root.mode === "auto"
        onTriggered: {
            stateView.reload();
            if (root.stateOn && !root.blurOff && root._tries < root._maxTries)
                root._askBlur();
        }
    }
    Process {
        id: blur

        property bool stale: false

        command: ["hyprctl", "getoption", "decoration:blur:enabled"]
        stdout: StdioCollector {
            onStreamFinished: {
                const m = /bool:\s*(\w+)/.exec(text);
                root.blurOff = root.stateOn && m !== null && m[1] === "false";
            }
        }
        onExited: {
            if (!stale)
                return;
            stale = false;
            root._askBlur();
        }
    }
    // Recargar la config de Hyprland devuelve el blur aunque el archivo siga.
    Connections {
        target: Hyprland
        function onRawEvent(event: HyprlandEvent) {
            if (event.name !== "configreloaded" || !root.stateOn)
                return;
            root._tries = 0;
            root._askBlur();
        }
    }

    // --- Datos --------------------------------------------------------------

    Timer {
        id: hold
        interval: root.holdMs
    }
    onActiveChanged: {
        if (active)
            return;
        gpuTemp = -1;
        gpuUse = -1;
        cpuTemp = -1;
        cpuUse = -1;
        _cpuPrev = [];
        ping = -1;
        fps = -1;
        ramUsed = -1;
        ramPct = -1;
    }

    Process {
        id: gpu

        command: ["nvidia-smi", "-i", "0", "--query-gpu=temperature.gpu,utilization.gpu", "--format=csv,noheader,nounits", "-l", String(root.sampleSec)]
        running: root.sampling
        stdout: SplitParser {
            onRead: line => {
                const parts = line.split(",").map(s => parseInt(s.trim(), 10));
                root.gpuTemp = parts.length > 0 && !isNaN(parts[0]) ? parts[0] : -1;
                root.gpuUse = parts.length > 1 && !isNaN(parts[1]) ? parts[1] : -1;
            }
        }
        onExited: {
            root.gpuTemp = -1;
            root.gpuUse = -1;
        }
    }

    // `-O` avisa cuando una respuesta no llegó: ahí el ping se queda sin
    // valor en vez de mostrar el viejo.
    Process {
        id: pinger

        command: ["env", "LC_ALL=C", "ping", "-n", "-O", "-i", String(root.sampleSec), root.pingHost]
        running: root.sampling
        stdout: SplitParser {
            onRead: line => {
                const m = /time=([\d.]+)\s*ms/.exec(line);
                if (m !== null)
                    root.ping = Number(m[1]);
                else if (line.indexOf("no answer") >= 0) // i18n: no
                    root.ping = -1;
            }
        }
        onExited: root.ping = -1
    }

    // Los fps del juego, del log de MangoHud: un renglón cada vez que
    // cambian, -1 cuando no hay ningún juego escribiendo.
    Process {
        id: fpsReader

        command: ["python3", root.fpsScript, root.fpsDir, String(root.sampleSec)]
        running: root.sampling
        stdout: SplitParser {
            onRead: line => {
                const v = parseInt(line.trim(), 10);
                root.fps = isNaN(v) || v < 0 ? -1 : v;
            }
        }
        onExited: root.fps = -1
    }

    // El sensor del procesador se busca una vez (el número de hwmon cambia
    // entre arranques, no durante la sesión).
    property string _cpuPath: ""
    property bool _cpuSearched: false
    Process {
        id: cpuFinder

        command: ["sh", "-c", 'for d in /sys/class/hwmon/hwmon*; do case "$(cat "$d/name" 2>/dev/null)" in k10temp|zenpower|coretemp) echo "$d/temp1_input"; break;; esac; done']
        stdout: StdioCollector {
            onStreamFinished: {
                root._cpuSearched = true;
                root._cpuPath = text.trim();
            }
        }
    }
    FileView {
        id: cpuFile

        path: root._cpuPath
        printErrors: false
        onLoaded: {
            const v = parseInt(text().trim(), 10);
            root.cpuTemp = isNaN(v) ? -1 : Math.round(v / 1000);
        }
        onLoadFailed: root.cpuTemp = -1
    }
    Timer {
        interval: root.sampleSec * 1000
        repeat: true
        running: root.sampling && root._cpuPath !== ""
        onTriggered: cpuFile.reload()
    }

    // La memoria: lo que no está disponible (MemAvailable ya cuenta la
    // caché que se puede soltar).
    FileView {
        id: memFile

        path: root.sampling ? "/proc/meminfo" : ""
        printErrors: false
        onLoaded: {
            const t = text();
            const total = /MemTotal:\s+(\d+)/.exec(t);
            const avail = /MemAvailable:\s+(\d+)/.exec(t);
            if (total === null || avail === null || Number(total[1]) <= 0) {
                root.ramUsed = -1;
                root.ramPct = -1;
                return;
            }
            const used = Number(total[1]) - Number(avail[1]);
            root.ramUsed = used / 1048576;
            root.ramPct = Math.round(used * 100 / Number(total[1]));
        }
        onLoadFailed: {
            root.ramUsed = -1;
            root.ramPct = -1;
        }
    }
    Timer {
        interval: root.sampleSec * 1000
        repeat: true
        triggeredOnStart: true
        running: root.sampling
        onTriggered: {
            memFile.reload();
            statFile.reload();
        }
    }

    // El uso del procesador: la primera línea de /proc/stat (tiempos
    // acumulados) contra la lectura anterior; la primera no da número.
    property var _cpuPrev: []
    FileView {
        id: statFile

        path: root.sampling ? "/proc/stat" : ""
        printErrors: false
        onLoaded: {
            const line = text().split("\n", 1)[0];
            const t = line.trim().split(/\s+/).slice(1).map(Number);
            if (t.length < 4 || t.some(isNaN)) {
                root.cpuUse = -1;
                return;
            }
            // idle + iowait
            const idle = t[3] + (t[4] ?? 0);
            const total = t.slice(0, 8).reduce((a, b) => a + b, 0);
            const prev = root._cpuPrev;
            root._cpuPrev = [idle, total];
            if (prev.length === 2 && total > prev[1])
                root.cpuUse = Math.max(0, Math.min(100, Math.round(100 * (1 - (idle - prev[0]) / (total - prev[1])))));
        }
        onLoadFailed: root.cpuUse = -1
    }
}
