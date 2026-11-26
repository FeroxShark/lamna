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
// Ausencia (2026-11-23, para que el modelo local de nightloop entre en la GPU):
// mientras exista `$XDG_RUNTIME_DIR/idle-mode/activo` (idle-mode, con Ferox
// ausente) mpvpaper se TERMINA, no solo se pausa: un mpv pausado conserva su
// contexto nvdec y su VRAM. El archivo se mira cada 2 s (FileView + Timer, como
// Gamer) y el corte espera 4 s de ausencia sostenida (un parpadeo del archivo no
// toca nada). El fondo estático es el frame fijo del video que ya dibuja
// FondoWindow: antes de matar se oculta el video (`readyPath` vuelve a "") y se
// espera ~0,8 s a que el frame lo tape, así no hay un salto a negro. Se mata el
// proceso propio (`proc.running = false`: SIGTERM a su PID), nunca por patrón.
// Al desaparecer el archivo el video vuelve solo, una vez, desde el principio
// (mismo video, una instancia nueva), pero antes se cuentan las superficies
// `mpvpaper` de `hyprctl layers -j`: con 15 o más (el límite de
// ~/Proyectos/mpvpaper-guard) hay un episodio de superficies huérfanas en
// curso y relanzar EMPEORA, así que se espera (reintento cada 30 s, el frame
// fijo mientras tanto). El guard no relanza durante la ausencia porque sale
// antes si no hay mpvpaper (`pgrep -x mpvpaper`). Pruebas: fondo/pruebas/correr.sh.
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

    readonly property string _videoEnv: Quickshell.env("SHELL_WALLPAPER_VIDEO") || Quickshell.env("SHELL_FONDO_VIDEO") || "" // lang-check: no
    readonly property bool enabled: Fondo.enabled && _videoEnv !== "0"
    // SHELL_MPVPAPER: otra ruta del binario (una instancia de prueba).
    readonly property string bin: Quickshell.env("SHELL_MPVPAPER") || "mpvpaper"
    readonly property string runDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    // hwdec=nvdec a propósito (no auto): auto elige nvidia-vaapi y mpvpaper
    // aborta dentro de cuCtxCreate (ver ~/Proyectos/fondo-video).
    // gpu-hwdec-interop=cuda: libmpv prueba TODAS las interops al arrancar
    // (vaapi abre el driver nvdec de VA-API: ~430 ms, y después cuda, vdpau,
    // drmprime...) y el arranque pasa de ~820 ms a ~530 ms con solo la de cuda.
    // Fuera de NVIDIA (SHELL_WALLPAPER_HWDEC, lo elige run.sh) la interop es la
    // que mpv elija para ese hwdec.
    readonly property string _hwdecEnv: Quickshell.env("SHELL_WALLPAPER_HWDEC") || Quickshell.env("SHELL_FONDO_HWDEC") || "" // lang-check: no
    readonly property string hwdec: _hwdecEnv || "nvdec"
    readonly property string mpvOptions: "no-audio loop hwdec=" + hwdec + (hwdec === "nvdec" ? " gpu-hwdec-interop=cuda" : "") + " scale=bilinear interpolation=no video-sync=display-resample panscan=1.0 video-align-x=0.5 video-align-y=0.5 load-scripts=no" // i18n: no
    // Fracción del monitor tapada por ventanas a partir de la cual se pausa.
    // Dos ventanas pegadas dejan los gaps de Hyprland (10 px afuera, 5 entre
    // ellas): ~96% para una maximizada.
    readonly property real coverMin: 0.9

    // --- Ausencia de Ferox ---------------------------------------------------
    // El archivo que crea idle-mode. SHELL_WALLPAPER_ABSENT_FILE: otra ruta (pruebas).
    readonly property string _absentEnv: Quickshell.env("SHELL_WALLPAPER_ABSENT_FILE") || Quickshell.env("SHELL_FONDO_AUSENTE") || "" // lang-check: no
    readonly property string ausenteFile: _absentEnv || runDir + "/idle-mode/activo"
    // Esperas en ms: ausencia sostenida antes de cortar, ocultar el video antes
    // de matarlo, lectura del archivo, reintento con episodio en curso.
    // SHELL_WALLPAPER_ABSENCE_MS="a,b,c,d" las cambia (las pruebas las acortan).
    readonly property string _absenceMsEnv: Quickshell.env("SHELL_WALLPAPER_ABSENCE_MS") || Quickshell.env("SHELL_FONDO_AUSENCIA_MS") || "" // lang-check: no
    readonly property var esperas: {
        const d = [4000, 800, 2000, 30000];
        const e = _absenceMsEnv.split(",").map(x => parseInt(x));
        return d.map((v, i) => e.length === 4 && e[i] >= 0 ? e[i] : v);
    }
    // Superficies de mpvpaper a partir de las cuales hay un episodio (el LIMITE
    // de mpvpaper-guard; lo normal es una por monitor).
    readonly property int limiteSuperficies: 15
    // El archivo existe ahora / existe hace `esperas[0]` ms: mpvpaper abajo.
    property bool ausente: false
    property bool cortado: false
    // Superficies de mpvpaper vistas al volver (-1: sin saber todavía).
    property int capasN: -1

    function _setAusente(on: bool) {
        if (on === ausente)
            return;
        ausente = on;
        if (on) {
            corta.restart();
        } else {
            corta.stop();
            if (cortado) {
                cortado = false;
                capasN = -1;
                consultarCapas();
            }
        }
    }
    Timer {
        id: corta
        interval: root.esperas[0]
        onTriggered: {
            if (root.ausente) {
                root.capasN = -1;
                root.cortado = true;
            }
        }
    }
    FileView {
        id: ausenteView
        path: root.enabled ? root.ausenteFile : ""
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root._setAusente(true)
        onLoadFailed: root._setAusente(false)
    }
    Timer {
        interval: root.esperas[2]
        repeat: true
        running: root.enabled
        onTriggered: ausenteView.reload()
    }

    // ¿Hay un episodio de superficies huérfanas? Se pregunta a Hyprland al
    // volver; si hyprctl no contesta se sigue adelante (no se deja el fondo
    // quieto para siempre por eso).
    function consultarCapas() {
        if (!capas.running)
            capas.running = true;
    }
    function _capasListas(texto: string) {
        const m = texto.match(/"namespace":\s*"mpvpaper"/g);
        const n = m ? m.length : 0;
        if (n >= limiteSuperficies) {
            console.warn(`FondoVideo: ${n} superficies de mpvpaper (límite ${limiteSuperficies}): episodio en curso, no se relanza el fondo todavía`);
            reintento.restart();
        }
        capasN = n;
    }
    Process {
        id: capas
        command: ["hyprctl", "layers", "-j"]
        stdout: StdioCollector {
            onStreamFinished: root._capasListas(text)
        }
    }
    Timer {
        id: reintento
        interval: root.esperas[3]
        onTriggered: {
            root.capasN = -1;
            root.consultarCapas();
        }
    }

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
        // Ausencia: el video ya está oculto detrás del frame fijo (la muerte no
        // se ve) y falta matarlo; y: paré por la ausencia, así que antes de
        // volver a lanzar hace falta el visto bueno de `root` (sin episodio).
        property bool ocultando: false
        property bool volviendo: false
        function puedeVolver(): bool {
            return !volviendo || (!root.cortado && root.capasN >= 0 && root.capasN < root.limiteSuperficies);
        }

        // Qué debería correr. Un video nuevo arranca de una si no había
        // ninguno; si había uno (o una imagen está entrando sobre él), espera
        // a que la ranura nueva lo tape. Así el viejo no desaparece de golpe.
        function wantNow(): string {
            if (root.cortado || !puedeVolver())
                return "";
            if (target !== "")
                return (playing === "" || settledOn === target) ? target : playing;
            return (playing !== "" && settledOn !== "" && !Fondo.isVideo(settledOn)) ? "" : playing;
        }
        Connections {
            target: root
            function onCortadoChanged() {
                p.reconcile();
            }
            function onCapasNChanged() {
                p.reconcile();
            }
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

        // Termina el proceso de este monitor (su PID: Process.running = false).
        // Por la ausencia, antes se esconde el video detrás del frame fijo.
        function detener() {
            stopping = true;
            if (root.cortado && up) {
                ocultando = true;
                root._setReady(output, "");
                soltar.restart();
            } else {
                volviendo = root.cortado;
                proc.running = false;
            }
        }
        Timer {
            id: soltar
            interval: root.esperas[1]
            onTriggered: {
                p.volviendo = true;
                proc.running = false;
            }
        }

        function reconcile() {
            const want = wantNow();
            // La ausencia terminó antes de matarlo: sigue el mismo proceso.
            if (ocultando && soltar.running && !root.cortado) {
                soltar.stop();
                ocultando = false;
                stopping = false;
                root._setReady(output, up ? playing : "");
                publish();
                return;
            }
            if (proc.running) {
                if (want !== playing && !stopping) {
                    if (want !== "" && ipc.running) {
                        load(want);
                    } else {
                        detener();
                    }
                }
            } else if (want !== "" && failedFor !== want) {
                volviendo = false;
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
            root._setReady(output, up && !ocultando ? playing : "");
            publish();
        }

        function sendPause() {
            if (up)
                send(["set_property", "pause", paused]);
        }

        function publish() {
            let t = target !== "" ? "video" : "imagen";
            if (root.cortado)
                t += " AUSENTE";
            else if (volviendo)
                t += " VOLVIENDO";
            if (playing !== "")
                t += ` mpvpaper=${playing.substring(playing.lastIndexOf("/") + 1)}${up ? " andando" : " arrancando"}${pauseReason !== "" ? " PAUSA:" + pauseReason : ""}`; // i18n: no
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
                if (!p.stopping && root.cortado) {
                    // Murió durante la ausencia (el guard, otro): no es un fallo.
                    p.volviendo = true;
                } else if (!p.stopping) {
                    console.warn(`FondoVideo ${p.output}: mpvpaper terminó solo (${code}); no se relanza`);
                    p.failedFor = p.playing;
                }
                soltar.stop();
                p.ocultando = false;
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
