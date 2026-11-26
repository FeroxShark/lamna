import QtQuick
import Quickshell
import Quickshell.Io
import qs.i18n
import qs.motion
import qs.services as Services
import qs.theme

// Selector de capturas de pantalla (Fase 4, "Capturas"). Reemplaza al
// grim + slurp de ~/.local/bin/captura.
//
//     ./run.sh ipc call capture start     congela la pantalla y abre el selector
//     ./run.sh ipc call capture text       lo mismo, pero lee el texto del área (OCR)
//     ./run.sh ipc call capture cancel
//     ./run.sh ipc call capture status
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
// su centro. La grabación de pantalla (grabacion/) usa el mismo selector
// con pickForRecording(): el área elegida sale por areaPicked, recortada
// igual, en vez de guardarse. Y con readText() el recorte no se guarda: lo lee
// tesseract en otro proceso (leer-texto.sh) y el texto va al portapapeles.
// Con el click DERECHO (arrastre o click en una ventana) pasa lo mismo y
// además se abre junto a la zona TextoWindow, con el texto seleccionable y
// "Copiar todo". El izquierdo es la captura de siempre.
//
// Las ventanas están mapeadas desde el arranque, transparentes y sin input:
// abrir es cargar las imágenes y mover resortes.
//
// Para probar sin mover el mouse real (coordenadas globales de Hyprland):
//     ./run.sh ipc call capture move X Y      hover
//     ./run.sh ipc call capture press        click izquierdo abajo donde está
//     ./run.sh ipc call capture release         ... y arriba (sin arrastre = ventana)
//     ./run.sh ipc call capture click X Y      move + press + release
//     ./run.sh ipc call capture esc   
//     ./run.sh ipc call capture windows       las ventanas que ve el selector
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

    // Para qué se abrió: "captura" (recorta y guarda), "texto" (recorta y
    // lee el texto con tesseract) o "grabacion" (el área elegida se le pasa
    // a grabacion/ con areaPicked, recién cuando la capa ya se fue, así no
    // sale en el video).
    property string purpose: "captura"
    property var _picked: null
    signal areaPicked(rect r)

    // Dónde quedó la última captura, y cómo le fue.
    property string lastFile: ""
    property string lastError: ""
    // El último texto leído (modo "texto").
    property string lastText: ""
    // La ventanita del texto (click derecho): "leyendo" → "listo", "vacio" o
    // "error". `textoRect` es la zona elegida en globales (de ahí nace) y
    // `textoOutput` el monitor donde se abre.
    property bool textOpen: false
    property string textState: "leyendo"
    property rect textRect: Qt.rect(0, 0, 0, 0)
    property string textOutput: ""
    // Si la lectura en curso es la de la ventanita (el IPC `texto` no la abre).
    property bool _readerPopup: false
    // Botón con el que se apretó (Qt.LeftButton o Qt.RightButton).
    property int pressedButton: 0
    // Veces que una ventana del selector recibió un movimiento del mouse real.
    property int hovers: 0

    readonly property string tmpDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/shell-captura"
    readonly property string outDir: Quickshell.env("HOME") + "/Pictures/Screenshots"

    readonly property real dragDistance: Application.styleHints.startDragDistance

    // --- Realce ------------------------------------------------------------

    // El realce que viaja: un solo objeto, resorte `snappy` sobre su centro y
    // su tamaño (los cuatro con el mismo token). Durante el arrastre sigue
    // al cursor 1:1 (shift).
    readonly property rect hole: Qt.rect(cx.value - sw.value / 2, cy.value - sh.value / 2, sw.value, sh.value)
    Spring { id: cx; objectName: "captura.cx"; token: Motion.snappy; precision: 0.05 }
    Spring { id: cy; objectName: "captura.cy"; token: Motion.snappy; precision: 0.05 }
    Spring { id: sw; objectName: "captura.w"; token: Motion.snappy; precision: 0.05 }
    Spring { id: sh; objectName: "captura.h"; token: Motion.snappy; precision: 0.05 }

    // Crossfade del recorte: la ventana que se deja sigue iluminada y se
    // apaga mientras la nueva se prende, cada una en su lugar. Así ningún
    // borde del realce barre el contenido de una ventana; el realce que
    // viaja solo une las dos. Tres lugares: con hover rápido por varias
    // ventanas las que se van apagando conviven; si hacen falta más se
    // recicla la más apagada.
    readonly property list<rect> slots: [slot0.rect, slot1.rect, slot2.rect]
    readonly property vector4d lights: Qt.vector4d(_clamp(slot0.value), _clamp(slot1.value), _clamp(slot2.value), 0)
    function _clamp(v: real): real { return Math.max(0, Math.min(1, v)); }
    Spring { id: slot0; objectName: "captura.luz0"; property rect rect; token: Motion.snappy; fade: true }
    Spring { id: slot1; objectName: "captura.luz1"; property rect rect; token: Motion.snappy; fade: true }
    Spring { id: slot2; objectName: "captura.luz2"; property rect rect; token: Motion.snappy; fade: true }
    readonly property list<Spring> _slots: [slot0, slot1, slot2]

    // Esquinas del realce y de los huecos: el decoration:rounding de
    // Hyprland, leído al iniciar. Igual para ventanas, áreas y monitores.
    property real rounding: 0

    // Oscurecido: entra con gentle al activarse. Al cerrar no se apaga
    // solo: se va todo junto (congelado y oscurecido) con `exitFade`.
    readonly property real dim: Math.max(0, Math.min(1, dimSpring.value))
    Spring {
        id: dimSpring
        objectName: "captura.dim"
        token: Motion.gentle
        to: root.active || root.state === "closing" ? 1 : 0
        fade: true
    }
    // Salida corta (Ferox, 2026-10-07): un fundido lineal a 0, sin escala,
    // sin retardo y sin curva.
    property real exitFade: 1
    NumberAnimation {
        id: exitAnim
        target: root
        property: "exitFade"
        to: 0
        duration: Motion.quickFade
        easing.type: Easing.Linear
        onFinished: {
            if (root.state === "closing")
                root.state = "idle";
        }
    }
    readonly property bool animating: cx.running || cy.running || sw.running || sh.running || slot0.running || slot1.running || slot2.running || dimSpring.running || exitAnim.running

    onStateChanged: {
        if (state === "idle") {
            const picked = _picked;
            _picked = null;
            if (picked)
                areaPicked(picked);
            dimSpring.jump(0);
            for (const sl of _slots)
                sl.jump(0);
        }
    }

    function _same(a: rect, b: rect): bool {
        return a.x === b.x && a.y === b.y && a.width === b.width && a.height === b.height;
    }
    // Prende el lugar de `r` (o le da uno) y apaga los demás. "" = ninguno.
    function _light(r: rect, kind: string, jump: bool) {
        let chosen = null;
        if (kind !== "area") {
            chosen = _slots.find(sl => sl.to === 1 && _same(sl.rect, r)) ?? null;
            if (!chosen) {
                chosen = _slots.find(sl => sl.to === 0 && sl.value === 0) ?? _slots.reduce((a, b) => b.value < a.value ? b : a);
                chosen.rect = r;
                chosen.jump(0);
            }
        }
        for (const sl of _slots) {
            sl.to = sl === chosen ? 1 : 0;
            if (jump)
                sl.jump(sl.to);
        }
    }
    function _setTarget(r: rect, kind: string) {
        target = r;
        targetKind = kind;
        cx.to = r.x + r.width / 2;
        cy.to = r.y + r.height / 2;
        sw.to = r.width;
        sh.to = r.height;
        _light(r, kind, false);
    }
    function _jumpTarget(r: rect, kind: string) {
        _setTarget(r, kind);
        cx.jump(cx.to);
        cy.jump(cy.to);
        sw.jump(sw.to);
        sh.jump(sh.to);
        _light(r, kind, true);
    }
    // Durante el arrastre: el destino cambia y el valor se corre lo mismo,
    // así el resorte que todavía viene llegando no agrega lag (§3.6).
    function _dragTarget(r: rect) {
        cx.shift((r.x + r.width / 2) - (target.x + target.width / 2));
        cy.shift((r.y + r.height / 2) - (target.y + target.height / 2));
        sw.shift(r.width - target.width);
        sh.shift(r.height - target.height);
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
        // El derecho cancela solo al grabar: al capturar (o leer texto) elige
        // igual que el izquierdo, y lo que sale es el texto de la zona.
        if (button === Qt.RightButton && purpose === "grabacion") {
            cancel();
            return;
        }
        // Mientras hay un botón apretado, el otro no cuenta.
        if (pressed)
            return;
        pressedButton = button;
        pressed = true;
        pressX = x;
        pressY = y;
    }
    function pointerReleased(x: real, y: real, button: int) {
        if (!pressed || button !== pressedButton)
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
        capture(r, button === Qt.RightButton && purpose === "captura" ? "popup" : purpose);
    }

    // --- Ciclo ----------------------------------------------------------------

    function start(): string {
        return _startFor("captura");
    }
    // El mismo selector, para elegir el área de una grabación.
    function pickForRecording(): string {
        return _startFor("grabacion");
    }
    // El mismo selector, para leer el texto de lo elegido (tesseract).
    function readText(): string {
        // El lector es un solo proceso: mientras lee no se abre otro.
        if (reader.running)
            return describe();
        return _startFor("texto");
    }
    function _startFor(what: string): string {
        if (state !== "idle")
            return describe();
        // Una ventanita de texto abierta se va: el selector es lo que sigue.
        closeText();
        purpose = what;
        _picked = null;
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
        exitAnim.restart();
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
            lastError = "could not load frozen frame"; // i18n: no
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
            if (root.state === "loading") {
                root.exitFade = 1;
                root.state = "active";
            }
        }
    }

    // Recorta del congelado del monitor donde cae el centro del área. `what`:
    // lo que se hace con el recorte ("popup" = leer el texto y abrir la
    // ventanita; si no, el `purpose` del selector).
    function capture(r: rect, what: string) {
        const m = monitorAt(r.x + r.width / 2, r.y + r.height / 2);
        if (!m) {
            lastError = "no monitor"; // i18n: no
            _close();
            return;
        }
        const x0 = Math.max(r.x, m.x), y0 = Math.max(r.y, m.y);
        const x1 = Math.min(r.x + r.width, m.x + m.width), y1 = Math.min(r.y + r.height, m.y + m.height);
        if (x1 - x0 < 1 || y1 - y0 < 1) {
            _close();
            return;
        }
        if (what === "grabacion") {
            _picked = Qt.rect(x0, y0, x1 - x0, y1 - y0);
            _close();
            return;
        }
        // El congelado está en píxeles físicos: con escala != 1 (la laptop,
        // 1.25) recortar con los lógicos sacaba un pedazo chico de arriba a
        // la izquierda. Se pasan los bordes a físicos y se ajustan al monitor.
        const fx0 = Math.max(0, Math.round((x0 - m.x) * m.scale)), fy0 = Math.max(0, Math.round((y0 - m.y) * m.scale));
        const fx1 = Math.min(m.physW, Math.round((x1 - m.x) * m.scale)), fy1 = Math.min(m.physH, Math.round((y1 - m.y) * m.scale));
        const geometry = `${fx1 - fx0}x${fy1 - fy0}+${fx0}+${fy0}`;
        if (what === "texto" || what === "popup") {
            // El lector es un solo proceso: si todavía lee, esta lectura no se lanza.
            if (reader.running) {
                _close();
                return;
            }
            lastText = "";
            _readerPopup = what === "popup";
            reader.command = [Quickshell.shellPath("capture/read-text.sh"), frozenPath(m.name), geometry, tmpDir].concat(_readerPopup ? ["-q"] : []);
            reader.running = true;
            if (_readerPopup) {
                textRect = Qt.rect(x0, y0, x1 - x0, y1 - y0);
                textOutput = m.name;
                textState = "leyendo";
                textOpen = true;
            }
            _close();
            return;
        }
        lastFile = `${outDir}/screenshot_${Qt.formatDateTime(new Date(), "yyyy-MM-dd_HH-mm-ss")}.png`;
        const fileName = lastFile.split("/").pop();
        saver.command = [
            "bash", "-c",
            "set -e; mkdir -p \"$3\"; magick \"$1\" -crop \"$2\" +repage \"$4\"; wl-copy --type image/png < \"$4\"; timeout 3 notify-send -a captura -i \"$4\" \"$5\" \"$6\" 2>/dev/null || true", // i18n: no
            "captura", frozenPath(m.name), geometry, outDir, lastFile,
            I18n.tr("Screenshot saved"),
            I18n.tr("{file} · copied to clipboard", { file: fileName })
        ];
        saver.running = true;
        _close();
    }

    function frozenPath(output: string): string {
        return `${tmpDir}/${output}.png`;
    }

    function describe(): string {
        return `state=${state} for=${purpose} windows=${windows.length} monitors=${monitors.length} pointer=${Math.round(px)},${Math.round(py)} target=${targetKind}:${target.x},${target.y},${target.width}x${target.height} highlight=${hole.x.toFixed(1)},${hole.y.toFixed(1)},${hole.width.toFixed(1)}x${hole.height.toFixed(1)} radius=${rounding} lights=${lights.x.toFixed(2)},${lights.y.toFixed(2)},${lights.z.toFixed(2)} exit=${exitFade.toFixed(3)} dim=${dim.toFixed(3)} animating=${animating} pressed=${pressed} drag=${dragging} hovers=${hovers} text=${lastText.length} textwindow=${textOpen ? textState : "-"} file=${lastFile || "-"} error=${lastError || "-"}`;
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
                        root.lastError = `grim ${grimScope.modelData.name} exited with code ${code}`; // i18n: no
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
        property string err: ""
        stderr: StdioCollector {
            onStreamFinished: {
                saver.err = text.trim();
                if (saver.err !== "")
                    console.warn("captura: guardar:", saver.err);
            }
        }
        // Que no falle callado: un programa que falta (127) o un recorte
        // que no sale se avisa con una notificación, además del log.
        onExited: code => {
            if (code !== 0)
                root._failed("save", I18n.tr("Could not save screenshot"), saver.err, code);
        }
    }
    // El modo "texto": recorta, lee con tesseract, copia y avisa
    // (leer-texto.sh). Por la salida vuelve el texto; si falla, la última
    // línea del error es la oración que va a la notificación.
    Process {
        id: reader
        property string err: ""
        stdout: StdioCollector {
            onStreamFinished: {
                root.lastText = text.trim();
                // Si ya falló (onExited), el error manda.
                if (root._readerPopup && root.textState === "leyendo")
                    root.textState = root.lastText === "" ? "vacio" : "listo";
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                reader.err = text.trim();
                if (reader.err !== "")
                    console.warn("captura: leer el texto:", reader.err);
            }
        }
        onExited: code => {
            if (code !== 0) {
                if (root._readerPopup)
                    root.textState = "error";
                root._failed("read-text", I18n.tr("Could not read text"), reader.err, code);
            }
        }
    }
    // "Copiar todo" de la ventanita (la vista no ejecuta comandos). wl-copy
    // queda vivo sirviendo el portapapeles: se lanza suelto.
    function copyAllText() {
        if (lastText === "")
            return;
        Quickshell.execDetached(["bash", "-c", "printf '%s' \"$1\" | wl-copy --type text/plain >/dev/null 2>&1", "copiar-texto", lastText]);
    }
    function closeText(): string {
        textOpen = false;
        return describe();
    }
    // Un proceso de salida que falló: al log y a una notificación, con el
    // programa que falta y su paquete si fue eso.
    function _failed(what: string, title: string, err: string, code: int) {
        lastError = `${what} exited with code ${code}`; // i18n: no
        console.warn("captura:", lastError);
        const falta = (err.match(/([\w.-]+): command not found/) || [])[1];
        const pkg = falta ? Services.Dependencies.packageOf(falta) : "";
        const cuerpo = falta ? (pkg ? I18n.tr("Missing program {program} (package {pkg}).", { program: falta, pkg: pkg }) : I18n.tr("Missing program {program}.", { program: falta })) : (err.split("\n").pop() || lastError);
        Quickshell.execDetached(["notify-send", "-a", "captura", "-u", "critical", "-i", "dialog-error", title, cuerpo]);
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
            // hyprctl da el modo en píxeles físicos (y sin girar si el
            // transform es impar), pero x/y, las ventanas y el puntero van en
            // lógicos: width/height son lógicos (físicos / scale) y physW/
            // physH, el tamaño del congelado de grim, que es físico.
            monitors = ms.map(m => {
                const pw = m.transform % 2 ? m.height : m.width;
                const ph = m.transform % 2 ? m.width : m.height;
                const s = m.scale > 0 ? m.scale : 1;
                return { name: m.name, x: m.x, y: m.y, width: Math.round(pw / s), height: Math.round(ph / s), scale: s, physW: pw, physH: ph };
            });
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

        CaptureWindow {
            required property ShellScreen modelData
            screen: modelData
            captura: root
        }
    }

    Variants {
        model: Quickshell.screens

        TextWindow {
            required property ShellScreen modelData
            screen: modelData
            captura: root
        }
    }

    // --- IPC ----------------------------------------------------------------------

    IpcHandler {
        id: mainIpc
        target: "capture"

        function start(): string {
            return root.start();
        }
        function text(): string {
            return root.readText();
        }
        function cancel(): string {
            return root.cancel();
        }
        function status(): string {
            return root.describe();
        }
        function move(x: real, y: real): string {
            root.pointerMoved(x, y);
            return root.describe();
        }
        function press(): string {
            root.pointerPressed(root.px, root.py, Qt.LeftButton);
            return root.describe();
        }
        function release(): string {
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
        // Click derecho de prueba: leer el texto de lo que hay bajo X Y.
        function rightclick(x: real, y: real): string {
            root.pointerPressed(x, y, Qt.RightButton);
            root.pointerReleased(x, y, Qt.RightButton);
            return root.describe();
        }
        function rightpress(): string {
            root.pointerPressed(root.px, root.py, Qt.RightButton);
            return root.describe();
        }
        function rightrelease(): string {
            root.pointerReleased(root.px, root.py, Qt.RightButton);
            return root.describe();
        }
        function closetext(): string {
            return root.closeText();
        }
        function copyall(): string {
            root.copyAllText();
            return root.describe();
        }
        function windows(): string {
            return root.windows.map(w => `${w.x},${w.y} ${w.width}x${w.height}${w.floating ? " floating" : ""} ${w.title}`).join("\n") || "none";
        }
    }
    // lang-check: legacy-start
    IpcHandler {
        target: "captura"

        function iniciar(): string { return mainIpc.start(); }
        function texto(): string { return mainIpc.text(); }
        function cancelar(): string { return mainIpc.cancel(); }
        function status(): string { return mainIpc.status(); }
        function mover(x: real, y: real): string { return mainIpc.move(x, y); }
        function apretar(): string { return mainIpc.press(); }
        function soltar(): string { return mainIpc.release(); }
        function click(x: real, y: real): string { return mainIpc.click(x, y); }
        function esc(): string { return mainIpc.esc(); }
        function clickder(x: real, y: real): string { return mainIpc.rightclick(x, y); }
        function apretarder(): string { return mainIpc.rightpress(); }
        function soltarder(): string { return mainIpc.rightrelease(); }
        function cerrartexto(): string { return mainIpc.closetext(); }
        function copiartodo(): string { return mainIpc.copyall(); }
        function ventanas(): string { return mainIpc.windows(); }
    }
    // lang-check: legacy-end
}
