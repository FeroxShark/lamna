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
// (hwdec=nvdec). Una instancia por monitor; al pasar a una imagen se mata.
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
Singleton {
    id: root

    readonly property bool enabled: Fondo.enabled && Quickshell.env("SHELL_FONDO_VIDEO") !== "0"
    // SHELL_MPVPAPER: otra ruta del binario (una instancia de prueba).
    readonly property string bin: Quickshell.env("SHELL_MPVPAPER") || "mpvpaper"
    readonly property string runDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    // hwdec=nvdec a propósito (no auto): auto elige nvidia-vaapi y mpvpaper
    // aborta dentro de cuCtxCreate (ver ~/Proyectos/fondo-video).
    readonly property string mpvOptions: "no-audio loop hwdec=nvdec scale=bilinear interpolation=no video-sync=display-resample panscan=1.0 video-align-x=0.5 video-align-y=0.5 load-scripts=no"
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
        if (w <= 0 || h <= 0 || rects.length === 0)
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

        function reconcile() {
            const want = wantNow();
            if (proc.running) {
                if (want !== playing && !stopping) {
                    stopping = true;
                    proc.running = false;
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

        // ¿Hay algo que tape el monitor? Se pausa si sí.
        // Las flotantes grandes cuentan; los widgets transparentes de DP-1
        // (root.ignorar) no: el fondo se ve por entre ellos.
        readonly property var rects: Services.Clients.of(output).filter(c => c.fullscreen > 0 || !root.esWidget(c))
        readonly property real covered: root.coverage(rects, modelData?.width ?? 0, modelData?.height ?? 0)
        readonly property string pauseReason: Services.Gamer.active ? "gamer" : Bloqueo.locked ? "bloqueo" : covered >= root.coverMin ? "tapado" : ""
        readonly property bool paused: pauseReason !== ""
        onPausedChanged: sendPause()
        onUpChanged: {
            if (up)
                sendPause();
            root._setReady(output, up ? playing : "");
            publish();
        }

        function sendPause() {
            if (!up)
                return;
            if (pauser.running) {
                pauseDirty = true;
                return;
            }
            pauser.command = ["bash", "-c", 'printf "%s\\n" "$1" | socat - "UNIX-CONNECT:$2" >/dev/null', "pausa",
                JSON.stringify({ command: ["set_property", "pause", paused] }), sockPath];
            pauser.running = true;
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
                    if (!p.up && /^(\(Paused\) )?(AV|V): /.test(line))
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
                p.up = false;
                p.reconcile();
            }
        }

        // Pausa o despausa por el socket de mpv (input-ipc-server) con socat,
        // un proceso corto por cambio. (Quickshell.Io.Socket funciona, pero
        // avisa PeerClosedError en el log cada vez que muere mpvpaper.)
        readonly property string sockPath: root.runDir + "/shell-fondo-" + output + ".sock"
        property bool pauseDirty: false
        Process {
            id: pauser
            stderr: StdioCollector {
                onStreamFinished: {
                    if (text.trim() && p.up && !p.stopping)
                        console.warn(`FondoVideo ${p.output}: pausa: ${text.trim()}`);
                }
            }
            onExited: {
                if (p.pauseDirty) {
                    p.pauseDirty = false;
                    p.sendPause();
                }
            }
        }
    }

    Variants {
        model: root.enabled ? Quickshell.screens : []

        Player {}
    }
}
