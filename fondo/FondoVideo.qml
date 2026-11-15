pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.bloqueo
import qs.services as Services

// Los fondos de video: cuando el fondo de un monitor es un .mp4 (Fondo.poner
// con la ruta del video; el selector lo hace solo), corre un mpvpaper en
// ese monitor, en loop y sin audio, con decodificación por hardware
// (hwdec=nvdec en NVIDIA, vaapi en otra GPU: SHELL_FONDO_HWDEC). Una
// instancia por monitor; al pasar a una imagen se mata.
// Solo con SHELL_FONDO=1 (y SHELL_FONDO_VIDEO distinto de 0).
//
//     FondoVideo.readyPath("DP-1")   el video que ya mueve ese monitor, o ""
//
// Capas: mpvpaper vive en la capa background y la ventana del fondo
// (FondoWindow, fondo-shell) en bottom, encima. Mientras el video no tiene su
// primer cuadro, la ventana muestra el frame fijo del video (Fondo.imageOf);
// cuando lo tiene (`readyPath`), esa ranura se desvanece y deja ver el video.
// Una imagen o un video que llega se cruza sobre el video viejo, y recién
// cuando la ranura nueva lo tapa del todo se mata o reemplaza el proceso (una
// instancia por monitor: no hay dos mpvpaper a la vez).
//
// Video → video no reinicia mpvpaper: cuando la ranura nueva ya tapa, un
// `loadfile` por el socket de mpv cambia el archivo (~150 ms hasta su primer
// cuadro, `playback-restart`); matar y arrancar de nuevo eran ~3 s con los tres
// monitores. Solo la primera vez (o desde una imagen) se arranca un proceso.
//
// Pausa (mpv por su socket, `set_property pause`; mpvpaper -p/-s no: su
// auto-stop hace execv de un holder y es lo que dejó superficies huérfanas
// en la 3090, ver ~/Proyectos/mpvpaper-guard): el monitor está tapado por
// ventanas (la unión de las del workspace activo cubre `coverMin` del monitor,
// flotantes incluidas; o hay una en pantalla completa), el modo gamer está
// activo o la sesión está bloqueada. Se despausa solo al revés. Los widgets
// transparentes de DP-1 (clock-panel, wave-panel…) son flotantes y dejan ver
// el fondo: no cuentan. Se reconocen por clase o título contra una lista de
// expresiones regulares (`ignorar`), una por línea, en
// `~/.config/fondo/widgets-transparentes` (`Fondo.dir`; `#` comenta; si el
// archivo no existe rige `ignorarDefecto`).
//
// Trampa: si mpvpaper muere solo no se relanza (un bucle de arranques fue
// justo lo que fugó superficies): el frame fijo queda y `status` lo dice.
// Se reintenta una vez cuando se elige un fondo para ese monitor (aunque sea
// el mismo video: Fondo.puesto) o cuando Dependencias ve que mpvpaper ya está
// (Ferox 2026-11-15: lo instaló con el shell andando y el video seguía quieto
// hasta reiniciar). setpriv busca el binario en el PATH en cada arranque, así
// que uno recién instalado se encuentra sin reiniciar el shell.
Singleton {
    id: root

    readonly property bool enabled: Fondo.enabled && Quickshell.env("SHELL_FONDO_VIDEO") !== "0"
    // SHELL_MPVPAPER: otra ruta del binario (una instancia de prueba).
    readonly property string bin: Quickshell.env("SHELL_MPVPAPER") || "mpvpaper"
    readonly property string runDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    // hwdec=nvdec a propósito (no auto): auto elige nvidia-vaapi y mpvpaper
    // aborta dentro de cuCtxCreate (ver ~/Proyectos/fondo-video).
    // gpu-hwdec-interop=cuda: libmpv prueba TODAS las interops al arrancar
    // (vaapi abre el driver nvdec de VA-API: ~430 ms, y después cuda, vdpau,
    // drmprime...) y el arranque pasa de ~820 ms a ~530 ms con solo la de cuda.
    // Fuera de NVIDIA (SHELL_FONDO_HWDEC, lo elige run.sh) la interop es la
    // que mpv elija para ese hwdec.
    readonly property string hwdec: Quickshell.env("SHELL_FONDO_HWDEC") || "nvdec"
    readonly property string mpvOptions: "no-audio loop hwdec=" + hwdec + (hwdec === "nvdec" ? " gpu-hwdec-interop=cuda" : "") + " scale=bilinear interpolation=no video-sync=display-resample panscan=1.0 video-align-x=0.5 video-align-y=0.5 load-scripts=no"
    // Fracción del monitor tapada por ventanas a partir de la cual se pausa.
    // Dos ventanas pegadas dejan los gaps de Hyprland (10 px afuera, 5 entre
    // ellas): ~96% para una maximizada.
    readonly property real coverMin: 0.9

    // Qué ventanas no tapan el fondo (widgets transparentes): expresiones
    // regulares contra la clase o el título. Por defecto, los `*-panel` de
    // widgets-reactivos (gif-panel, clock-panel, org.quickshell/audio-panel…).
    readonly property var ignorarDefecto: ["-panel$"]
    property var ignorar: compilar(ignorarDefecto)
    function compilar(lineas: var): var {
        const out = [];
        for (const l of lineas) {
            try {
                out.push(new RegExp(l));
            } catch (e) {
                console.warn(`FondoVideo: expresión inválida en widgets-transparentes: ${l}`);
            }
        }
        return out;
    }
    function esWidget(c: var): bool {
        return ignorar.some(re => re.test(c.cls) || re.test(c.title));
    }
    FileView {
        path: root.enabled ? Fondo.dir + "widgets-transparentes" : ""
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.ignorar = root.compilar(text().split("\n").map(l => l.trim()).filter(l => l !== "" && !l.startsWith("#")))
        onLoadFailed: error => {
            root.ignorar = root.compilar(root.ignorarDefecto);
            if (error !== FileViewError.FileNotFound)
                console.warn("FondoVideo: no se pudo leer widgets-transparentes:", FileViewError.toString(error));
        }
    }

    // salida → ruta del video que corre con su primer cuadro hecho.
    property var ready: ({})
    function readyPath(output: string): string {
        return ready[output] ?? "";
    }
    function _setReady(output: string, path: string) {
        if ((ready[output] ?? "") === path)
            return;
        const r = Object.assign({}, ready);
        r[output] = path;
        ready = r;
    }

    // Para `status`: salida → texto.
    property var info: ({})
    function _setInfo(output: string, text: string) {
        if (info[output] === text)
            return;
        const i = Object.assign({}, info);
        i[output] = text;
        info = i;
    }
    function describe(): string {
        if (!enabled)
            return "apagado";
        const outs = Object.keys(info).sort();
        return outs.map(o => `${o}[${info[o]}]`).join(" ") || "-";
    }

    // Qué fracción (0..1) de w×h tapa la unión de los rectángulos. Se
    // comprimen las coordenadas y se suman las celdas cubiertas: unas
    // decenas de ventanas, solo cuando cambia alguna.
    function coverage(rects: var, w: real, h: real): real {
        if (w <= 0 || h <= 0 || !rects || rects.length === 0)
            return 0;
        const xs = [0, w], ys = [0, h];
        const cl = [];
        for (const r of rects) {
            const x0 = Math.max(0, r.x), y0 = Math.max(0, r.y);
            const x1 = Math.min(w, r.x + r.w), y1 = Math.min(h, r.y + r.h);
            if (x1 <= x0 || y1 <= y0)
                continue;
            cl.push([x0, y0, x1, y1]);
            xs.push(x0, x1);
            ys.push(y0, y1);
        }
        xs.sort((a, b) => a - b);
        ys.sort((a, b) => a - b);
        let area = 0;
        for (let i = 0; i + 1 < xs.length; i++) {
            const cw = xs[i + 1] - xs[i];
            if (cw <= 0)
                continue;
            for (let j = 0; j + 1 < ys.length; j++) {
                const ch = ys[j + 1] - ys[j];
                if (ch <= 0)
                    continue;
                const mx = xs[i] + cw / 2, my = ys[j] + ch / 2;
                if (cl.some(c => mx > c[0] && mx < c[2] && my > c[1] && my < c[3]))
                    area += cw * ch;
            }
        }
        return area / (w * h);
    }

    component Player: Scope {
        id: p

        required property ShellScreen modelData
        readonly property string output: modelData.name

        // El video que el monitor tiene que mostrar ("" si es una imagen).
        readonly property string wanted: Fondo.pathOf(output)
        readonly property string target: Fondo.isVideo(wanted) ? wanted : ""
        // Lo que FondoWindow dibuja de verdad, y qué es lo que tapa del todo.
        readonly property var drawn: Fondo.drawn[output]
        readonly property string settledOn: drawn && !drawn.animating && drawn.pending === "" ? drawn.showing : ""

        // Lo que corre (o arranca) y si ya hizo su primer cuadro.
        property string playing: ""
        property bool up: false
        property bool stopping: false
        property string failedFor: ""

        // Qué debería correr. Un video nuevo arranca de una si no había
        // ninguno; si había uno (o una imagen está entrando sobre él), espera
        // a que la ranura nueva lo tape. Así el viejo no desaparece de golpe.
        function wantNow(): string {
            if (target !== "")
                return (playing === "" || settledOn === target) ? target : playing;
            return (playing !== "" && settledOn !== "" && !Fondo.isVideo(settledOn)) ? "" : playing;
        }
        onTargetChanged: reconcile()
        onSettledOnChanged: reconcile()
        Component.onCompleted: reconcile()

        // Reintento: el que falló se olvida y se vuelve a intentar.
        function retry() {
            if (failedFor === "")
                return;
            failedFor = "";
            reconcile();
        }
        Connections {
            target: Fondo
            // Solo si es justo el que falló: otro video no lo frena failedFor.
            function onPuesto(path: string, salida: string) {
                if ((salida === "todos" || salida === p.output) && path === p.failedFor)
                    p.retry();
            }
        }
        Connections {
            target: Services.Dependencias
            function onFaltanChanged() {
                if (Services.Dependencias.paqueteDe("mpvpaper") === "")
                    p.retry();
            }
        }

        function reconcile() {
            const want = wantNow();
            if (proc.running) {
                if (want !== playing && !stopping) {
                    if (want !== "" && ipc.running) {
                        load(want);
                    } else {
                        stopping = true;
                        proc.running = false;
                    }
                }
            } else if (want !== "" && failedFor !== want) {
                playing = want;
                up = false;
                stopping = false;
                proc.command = ["setpriv", "--pdeathsig", "TERM", root.bin, "-o", root.mpvOptions + " input-ipc-server=" + sockPath, output, want];
                proc.running = true;
            }
            publish();
        }

        // Video → video sin reiniciar mpvpaper: arrancarlo cuesta ~530 ms solo
        // (mucho más con los tres monitores a la vez) y matarlo ~500 ms; un
        // `loadfile` por el socket de mpv tarda ~100 ms. `loading`: 1 esperando
        // `file-loaded`, 2 esperando `playback-restart` (su primer cuadro). Un
        // restart sin carga en curso es la vuelta del loop: se ignora.
        property int loading: 0
        function load(path: string) {
            playing = path;
            loading = 1;
            up = false;
            send(["loadfile", path, "replace"]);
            publish();
        }
        function onMpvEvent(line: string) {
            if (loading === 1 && line.indexOf('"file-loaded"') >= 0) {
                loading = 2;
            } else if (loading === 2 && line.indexOf('"playback-restart"') >= 0) {
                loading = 0;
                up = true;
            }
        }

        // ¿Hay algo que tape el monitor? Se pausa si sí.
        // Las flotantes grandes cuentan; los widgets transparentes de DP-1
        // (root.ignorar) no: el fondo se ve por entre ellos.
        readonly property var rects: Services.Clients.of(output).filter(c => c.fullscreen > 0 || !root.esWidget(c))
        readonly property real covered: root.coverage(rects, modelData?.width ?? 0, modelData?.height ?? 0) ?? 0
        readonly property string pauseReason: Services.Gamer.active ? "gamer" : Bloqueo.locked ? "bloqueo" : covered >= root.coverMin ? "tapado" : ""
        readonly property bool paused: pauseReason !== ""
        onPausedChanged: sendPause()
        onUpChanged: {
            if (up) {
                if (!ipc.running)
                    ipc.running = true;
                sendPause();
            }
            root._setReady(output, up ? playing : "");
            publish();
        }

        function sendPause() {
            if (up)
                send(["set_property", "pause", paused]);
        }

        function publish() {
            let t = target !== "" ? "video" : "imagen";
            if (playing !== "")
                t += ` mpvpaper=${playing.substring(playing.lastIndexOf("/") + 1)}${up ? " andando" : " arrancando"}${pauseReason !== "" ? " PAUSA:" + pauseReason : ""}`;
            t += ` tapa=${Math.round(covered * 100)}%`;
            if (failedFor !== "")
                t += " FALLO";
            root._setInfo(output, t);
        }
        onPauseReasonChanged: publish()
        onCoveredChanged: publish()

        Process {
            id: proc
            stdout: SplitParser {
                onRead: line => {
                    // El primer cuadro: mpv empieza a imprimir "V: 00:00:00".
                    // (Con un loadfile en curso el viejo sigue imprimiendo: no cuenta.)
                    if (!p.up && p.loading === 0 && /^(\(Paused\) )?(AV|V): /.test(line))
                        p.up = true;
                }
            }
            stderr: StdioCollector {
                onStreamFinished: {
                    if (text.trim() && !p.stopping)
                        console.warn(`FondoVideo ${p.output}: ${text.trim().split("\n").slice(-2).join(" | ")}`);
                }
            }
            onExited: (code, status) => {
                if (!p.stopping) {
                    console.warn(`FondoVideo ${p.output}: mpvpaper terminó solo (${code}); no se relanza`);
                    p.failedFor = p.playing;
                }
                p.stopping = false;
                p.playing = "";
                p.loading = 0;
                p.up = false;
                ipc.running = false;
                p.reconcile();
            }
        }

        // El socket de mpv (input-ipc-server) con un socat que queda abierto
        // desde el primer cuadro: por ahí van la pausa, el `loadfile` y llegan
        // los eventos de la carga. (Quickshell.Io.Socket funciona, pero avisa
        // PeerClosedError en el log cada vez que muere mpvpaper; el socat
        // simplemente termina.)
        readonly property string sockPath: root.runDir + "/shell-fondo-" + output + ".sock"
        function send(cmd: var) {
            if (ipc.running)
                ipc.write(JSON.stringify({ command: cmd }) + "\n");
        }
        Process {
            id: ipc
            command: ["socat", "-", "UNIX-CONNECT:" + p.sockPath]
            stdinEnabled: true
            stdout: SplitParser {
                onRead: line => p.onMpvEvent(line)
            }
            stderr: StdioCollector {
                onStreamFinished: {
                    if (text.trim() && p.up && !p.stopping)
                        console.warn(`FondoVideo ${p.output}: socket de mpv: ${text.trim()}`);
                }
            }
        }
    }

    Variants {
        model: root.enabled ? Quickshell.screens : []

        Player {}
    }
}
