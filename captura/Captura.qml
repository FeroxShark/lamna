import QtQuick
import Quickshell
import Quickshell.Io
import qs.motion
import qs.theme

// Selector de capturas de pantalla (Fase 4, "Capturas"). Reemplaza al
// grim + slurp de ~/.local/bin/captura.
//
//     ./run.sh ipc call captura iniciar     congela la pantalla y abre el selector
//     ./run.sh ipc call captura cancelar
//     ./run.sh ipc call captura status
//
// Al iniciar se saca un grim de cada monitor a un temporal y recién con las
// imágenes cargadas se muestran, en una capa overlay por monitor (namespace
// shell-captura), con el oscurecido entrando animado. Hover sobre una
// ventana (las de los workspaces visibles, por hyprctl clients): el realce
// viaja y cambia de tamaño con resorte de una a otra; fuera de las ventanas
// el realce es el monitor entero. Click sin arrastrar = eso. Arrastrar = un
// área libre, con el mismo realce siguiendo al cursor 1:1. Esc o click
// derecho = cancelar, con la salida más rápida que la entrada.
//
// La captura se recorta del congelado (no se saca otra), se guarda en
// ~/Pictures/Screenshots/screenshot_<fecha>.png y se copia al portapapeles
// con wl-copy. Si el área cruza monitores se recorta al monitor donde está
// su centro.
//
// Las ventanas están mapeadas desde el arranque, transparentes y sin input:
// abrir es cargar las imágenes y mover resortes.
//
// Para probar sin mover el mouse real (coordenadas globales de Hyprland):
//     ./run.sh ipc call captura mover X Y      hover
//     ./run.sh ipc call captura apretar        click izquierdo abajo donde está
//     ./run.sh ipc call captura soltar         ... y arriba (sin arrastre = ventana)
//     ./run.sh ipc call captura click X Y      mover + apretar + soltar
//     ./run.sh ipc call captura esc   
//     ./run.sh ipc call captura ventanas       las ventanas que ve el selector
Scope {
    id: root

    // idle → freezing (grim + hyprctl) → loading (imágenes) → active →
    // closing (sale animado) → idle.
    property string state: "idle"
    readonly property bool active: state === "active"
    readonly property bool frozen: state === "loading" || state === "active" || state === "closing"

    // Ventanas visibles: { x, y, width, height, floating, address, title }.
    property var windows: []
    // Monitores: { name, x, y, width, height }.
    property var monitors: []

    // Puntero en coordenadas globales.
    property real px: 0
    property real py: 0
    property bool pressed: false
    property bool dragging: false
    property real pressX: 0
    property real pressY: 0
    // Lo que el realce está yendo a mostrar (rect global).
    property rect target: Qt.rect(0, 0, 0, 0)
    // Qué es el target: "ventana", "monitor" o "area".
    property string targetKind: ""

    // Dónde quedó la última captura, y cómo le fue.
    property string lastFile: ""
    property string lastError: ""
    // Veces que una ventana del selector recibió un movimiento del mouse real.
    property int hovers: 0

    readonly property string tmpDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/shell-captura"
    readonly property string outDir: Quickshell.env("HOME") + "/Pictures/Screenshots"

    readonly property real dragDistance: Application.styleHints.startDragDistance

    // --- Realce ------------------------------------------------------------

    // Cuatro resortes para el rect del realce. `snappy` para pasar de una
    // ventana a otra. Durante el arrastre siguen al cursor 1:1 (shift).
    readonly property rect hole: Qt.rect(hx.value, hy.value, hw.value, hh.value)
    Spring { id: hx; objectName: "captura.x"; token: Motion.snappy; precision: 0.05 }
    Spring { id: hy; objectName: "captura.y"; token: Motion.snappy; precision: 0.05 }
    Spring { id: hw; objectName: "captura.w"; token: Motion.snappy; precision: 0.05 }
    Spring { id: hh; objectName: "captura.h"; token: Motion.snappy; precision: 0.05 }

    // Oscurecido y marco: entran con gentle, salen más rápido (gentleExit).
    readonly property real dim: Math.max(0, Math.min(1, dimSpring.value))
    Spring {
        id: dimSpring
        objectName: "captura.dim"
        token: root.active ? Motion.gentle : Motion.gentleExit
        to: root.active ? 1 : 0
        fade: true
        onSettled: {
            if (root.state === "closing" && value === 0)
                root.state = "idle";
        }
    }
    // Radio de las esquinas del realce: el de las ventanas (decoration:rounding
    // de Hyprland, leído al iniciar) sobre una ventana, 0 sobre un área o un
    // monitor. Viaja con resorte igual que el rect.
    property real rounding: 0
    readonly property real holeRadius: Math.max(0, hr.value)
    Spring { id: hr; objectName: "captura.r"; token: Motion.snappy; precision: 0.05 }
    readonly property bool animating: hx.running || hy.running || hw.running || hh.running || hr.running || dimSpring.running

    function _setTarget(r: rect, kind: string) {
        target = r;
        targetKind = kind;
        hx.to = r.x;
        hy.to = r.y;
        hw.to = r.width;
        hh.to = r.height;
        hr.to = kind === "ventana" ? rounding : 0;
    }
    function _jumpTarget(r: rect, kind: string) {
        _setTarget(r, kind);
        hx.jump(r.x);
        hy.jump(r.y);
        hw.jump(r.width);
        hh.jump(r.height);
        hr.jump(hr.to);
    }
    // Durante el arrastre: el destino cambia y el valor se corre lo mismo,
    // así el resorte que todavía viene llegando no agrega lag (§3.6).
    function _dragTarget(r: rect) {
        hx.shift(r.x - target.x);
        hy.shift(r.y - target.y);
        hw.shift(r.width - target.width);
        hh.shift(r.height - target.height);
        _setTarget(r, "area");
    }

    // La ventana bajo el punto: flotantes primero (están encima), y entre
    // las que quedan la más chica (una anidada o una que asoma).
    function windowAt(x: real, y: real): var {
        let best = null;
        for (const w of windows) {
            if (x < w.x || y < w.y || x >= w.x + w.width || y >= w.y + w.height)
                continue;
            if (!best || (w.floating && !best.floating) || (w.floating === best.floating && w.width * w.height < best.width * best.height))
                best = w;
        }
        return best;
    }
    function monitorAt(x: real, y: real): var {
        for (const m of monitors)
            if (x >= m.x && y >= m.y && x < m.x + m.width && y < m.y + m.height)
                return m;
        return monitors[0] ?? null;
    }
    function _hoverTarget(x: real, y: real): var {
        const w = windowAt(x, y);
        if (w)
            return { rect: Qt.rect(w.x, w.y, w.width, w.height), kind: "ventana" };
        const m = monitorAt(x, y);
        if (m)
            return { rect: Qt.rect(m.x, m.y, m.width, m.height), kind: "monitor" };
        return { rect: Qt.rect(x, y, 0, 0), kind: "" };
    }
    function _areaRect(): rect {
        const x0 = Math.min(pressX, px), y0 = Math.min(pressY, py);
        const x1 = Math.max(pressX, px), y1 = Math.max(pressY, py);
        return Qt.rect(Math.round(x0), Math.round(y0), Math.round(x1 - x0), Math.round(y1 - y0));
    }

    // --- Input (lo llaman las ventanas y el IPC de prueba) ------------------

    function pointerMoved(x: real, y: real) {
        px = x;
        py = y;
        if (!active)
            return;
        if (pressed && !dragging && Math.hypot(x - pressX, y - pressY) >= dragDistance) {
            dragging = true;
            _setTarget(_areaRect(), "area");
            return;
        }
        if (dragging) {
            _dragTarget(_areaRect());
            return;
        }
        const t = _hoverTarget(x, y);
        _setTarget(t.rect, t.kind);
    }
    function pointerPressed(x: real, y: real, button: int) {
        pointerMoved(x, y);
        if (!active)
            return;
        if (button === Qt.RightButton) {
            cancel();
            return;
        }
        pressed = true;
        pressX = x;
        pressY = y;
    }
    function pointerReleased(x: real, y: real, button: int) {
        if (button !== Qt.LeftButton || !pressed)
            return;
        pointerMoved(x, y);
        pressed = false;
        if (!active)
            return;
        const r = dragging ? _areaRect() : target;
        dragging = false;
        if (r.width < 1 || r.height < 1) {
            // Un arrastre de nada: queda abierto, el realce vuelve al hover.
            const t = _hoverTarget(x, y);
            _setTarget(t.rect, t.kind);
            return;
        }
        capture(r);
    }

    // --- Ciclo ----------------------------------------------------------------

    function start(): string {
        if (state !== "idle")
            return describe();
        lastError = "";
        state = "freezing";
        pending = Quickshell.screens.length + 4;
        clientsProc.running = true;
        monitorsProc.running = true;
        cursorProc.running = true;
        roundingProc.running = true;
        for (const g of grims.instances)
            g.proc.running = true;
        return describe();
    }
    function cancel(): string {
        if (!active)
            return describe();
        _close();
        return describe();
    }
    function _close() {
        pressed = false;
        dragging = false;
        state = "closing";
    }

    property int pending: 0
    function _froze() {
        pending -= 1;
        if (pending > 0 || state !== "freezing")
            return;
        state = "loading";
        loaded = 0;
        // Las ventanas cargan sus imágenes y avisan con imageReady().
    }
    property int loaded: 0
    function imageReady(ok: bool) {
        if (state !== "loading")
            return;
        if (!ok) {
            lastError = "no se pudo cargar el congelado";
            console.warn("captura:", lastError);
            state = "idle";
            return;
        }
        loaded += 1;
        if (loaded < Quickshell.screens.length)
            return;
        // Todo listo: el realce arranca ya donde está el cursor, sin viajar.
        const t = _hoverTarget(px, py);
        _jumpTarget(t.rect, t.kind);
        // Los congelados ya se ven (idénticos a la pantalla), pero sus
        // texturas suben al render en el primer frame. Activar recién
        // después: el oscurecido no arranca en ese frame y no pierde frames.
        warmLeft = warmFrames;
        warmer.running = true;
    }
    readonly property int warmFrames: 2
    property int warmLeft: 0
    FrameAnimation {
        id: warmer
        running: false
        onTriggered: {
            root.warmLeft -= 1;
            if (root.warmLeft > 0)
                return;
            running = false;
            if (root.state === "loading")
                root.state = "active";
        }
    }

    // Recorta del congelado del monitor donde cae el centro del área.
    function capture(r: rect) {
        const m = monitorAt(r.x + r.width / 2, r.y + r.height / 2);
        if (!m) {
            lastError = "sin monitor";
            _close();
            return;
        }
        const x0 = Math.max(r.x, m.x), y0 = Math.max(r.y, m.y);
        const x1 = Math.min(r.x + r.width, m.x + m.width), y1 = Math.min(r.y + r.height, m.y + m.height);
        if (x1 - x0 < 1 || y1 - y0 < 1) {
            _close();
            return;
        }
        const geometry = `${x1 - x0}x${y1 - y0}+${x0 - m.x}+${y0 - m.y}`;
        lastFile = `${outDir}/screenshot_${Qt.formatDateTime(new Date(), "yyyy-MM-dd_HH-mm-ss")}.png`;
        saver.command = ["bash", "-c", `set -e; mkdir -p "$3"; magick "$1" -crop "$2" +repage "$4"; wl-copy --type image/png < "$4"; timeout 3 notify-send -a captura -i "$4" "Captura guardada" "$(basename "$4") · copiada al portapapeles" 2>/dev/null || true`, "captura", frozenPath(m.name), geometry, outDir, lastFile];
        saver.running = true;
        _close();
    }

    function frozenPath(output: string): string {
        return `${tmpDir}/${output}.png`;
    }

    function describe(): string {
        return `estado=${state} ventanas=${windows.length} monitores=${monitors.length} puntero=${Math.round(px)},${Math.round(py)} target=${targetKind}:${target.x},${target.y},${target.width}x${target.height} realce=${hole.x.toFixed(1)},${hole.y.toFixed(1)},${hole.width.toFixed(1)}x${hole.height.toFixed(1)} radio=${holeRadius.toFixed(1)}/${rounding} oscurecido=${dim.toFixed(3)} animando=${animating} apretado=${pressed} arrastre=${dragging} hovers=${hovers} archivo=${lastFile || "-"} error=${lastError || "-"}`;
    }

    // --- Procesos ---------------------------------------------------------------

    Process {
        id: clientsProc
        command: ["hyprctl", "-j", "clients"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.windows = _parseClients(text);
                root._froze();
            }
        }
    }
    Process {
        id: monitorsProc
        command: ["hyprctl", "-j", "monitors"]
        stdout: StdioCollector {
            onStreamFinished: {
                root._parseMonitors(text);
                root._froze();
            }
        }
    }
    Process {
        id: cursorProc
        command: ["hyprctl", "-j", "cursorpos"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const c = JSON.parse(text);
                    root.px = c.x;
                    root.py = c.y;
                } catch (e) {
                    console.warn("captura: cursorpos:", e);
                }
                root._froze();
            }
        }
    }
    Process {
        id: roundingProc
        command: ["hyprctl", "-j", "getoption", "decoration:rounding"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.rounding = JSON.parse(text).int;
                } catch (e) {
                    console.warn("captura: decoration:rounding:", e);
                }
                root._froze();
            }
        }
    }
    // Un grim por monitor, los tres a la vez. -l 1: lo que menos tarda en
    // comprimir; el temporal se pisa en cada captura.
    Variants {
        id: grims
        model: Quickshell.screens

        Scope {
            id: grimScope
            required property ShellScreen modelData
            readonly property alias proc: grimProc

            Process {
                id: grimProc
                command: ["bash", "-c", `mkdir -p "$1" && grim -l 1 -o "$2" "$1/$2.png"`, "captura", root.tmpDir, grimScope.modelData.name]
                onExited: code => {
                    if (code !== 0) {
                        root.lastError = `grim ${grimScope.modelData.name} terminó con código ${code}`;
                        console.warn("captura:", root.lastError);
                        root.state = "idle";
                        return;
                    }
                    root._froze();
                }
            }
        }
    }
    Process {
        id: saver
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim() !== "")
                    console.warn("captura: guardar:", text.trim());
            }
        }
        onExited: code => {
            if (code !== 0) {
                root.lastError = `guardar terminó con código ${code}`;
                console.warn("captura:", root.lastError);
            }
        }
    }

    // Las ventanas que se ven: mapeadas, no ocultas, en el workspace activo
    // (o el especial abierto) de algún monitor. El radio de las esquinas sale
    // de decoration:rounding. `at` y `size` ya son globales.
    property var _visibleWorkspaces: []
    function _parseMonitors(text: string) {
        try {
            const ms = JSON.parse(text);
            const ws = [];
            for (const m of ms) {
                ws.push(m.activeWorkspace.id);
                if (m.specialWorkspace && m.specialWorkspace.id !== 0)
                    ws.push(m.specialWorkspace.id);
            }
            _visibleWorkspaces = ws;
            // Con transform impar el ancho y el alto vienen sin girar.
            monitors = ms.map(m => ({ name: m.name, x: m.x, y: m.y, width: m.transform % 2 ? m.height : m.width, height: m.transform % 2 ? m.width : m.height }));
        } catch (e) {
            console.warn("captura: monitors:", e);
            monitors = [];
        }
        _filterWindows();
    }
    property var _clients: []
    function _parseClients(text: string): var {
        try {
            _clients = JSON.parse(text);
        } catch (e) {
            console.warn("captura: clients:", e);
            _clients = [];
        }
        return _filterWindows();
    }
    function _filterWindows(): var {
        const ws = _visibleWorkspaces;
        windows = _clients.filter(c => c.mapped && !c.hidden && ws.indexOf(c.workspace.id) >= 0).map(c => ({ x: c.at[0], y: c.at[1], width: c.size[0], height: c.size[1], floating: c.floating, address: c.address, title: c.title }));
        return windows;
    }

    // --- Ventanas ---------------------------------------------------------------

    Variants {
        model: Quickshell.screens

        CapturaWindow {
            required property ShellScreen modelData
            screen: modelData
            captura: root
        }
    }

    // --- IPC ----------------------------------------------------------------------

    IpcHandler {
        target: "captura"

        function iniciar(): string {
            return root.start();
        }
        function cancelar(): string {
            return root.cancel();
        }
        function status(): string {
            return root.describe();
        }
        function mover(x: real, y: real): string {
            root.pointerMoved(x, y);
            return root.describe();
        }
        function apretar(): string {
            root.pointerPressed(root.px, root.py, Qt.LeftButton);
            return root.describe();
        }
        function soltar(): string {
            root.pointerReleased(root.px, root.py, Qt.LeftButton);
            return root.describe();
        }
        function click(x: real, y: real): string {
            root.pointerPressed(x, y, Qt.LeftButton);
            root.pointerReleased(x, y, Qt.LeftButton);
            return root.describe();
        }
        function esc(): string {
            return root.cancel();
        }
        function ventanas(): string {
            return root.windows.map(w => `${w.x},${w.y} ${w.width}x${w.height}${w.floating ? " flotante" : ""} ${w.title}`).join("\n") || "ninguna";
        }
    }
}
