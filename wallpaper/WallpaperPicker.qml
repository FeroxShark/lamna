pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.debug
import qs.theme

// Estado del selector de fondos: una tira de miniaturas de
// Fondo.wallpapersDir, con la elegida grande y con preview en vivo en
// todos los monitores (lo mismo que haría Enter). La vista es FondosWindow (una por monitor,
// mapeada desde el arranque); el IPC, FondoIpc.
//
//     Fondos.toggle()          abre en el monitor enfocado o cierra
//     Fondos.show("DP-2")      abre en ese monitor
//     Fondos.next() / prev()   mueve la selección (y el preview la sigue)
//     Fondos.apply(false)      Enter: la elegida a todos los monitores
//     Fondos.apply(true)       Shift+Enter: solo a este
//     Fondos.hide()            Esc o click afuera: vuelve al que estaba
//
// Las miniaturas las genera fondo/miniaturas.sh en un proceso aparte al
// arrancar (una vez: quedan en Fondo.cacheDir, a cacheW×cacheH, el doble de
// la grande, con mipmaps para la chica), así la lista ya está decodificada
// cuando se abre. Las imágenes van entrando a la lista a medida que el
// script las confirma, ordenadas por nombre. Los videos de Wallpapers/videos
// entran con un frame suyo (el fondo es fijo) y su nombre de archivo.
//
// La lista se mantiene sola: fondo/vigilar.py avisa (inotify) cuando entra,
// sale o se mueve un archivo de las carpetas, y se relee (rescan es
// incremental: suma lo nuevo y saca lo que ya no está, sin vaciar la tira).
// Si el vigía no corre, se relee al abrir el selector.
Singleton {
    id: root

    property bool open: false
    // Monitor donde está (o estuvo) abierto; se conserva al cerrar para
    // que la salida se vea ahí.
    property string screenName: ""
    property int selected: 0
    // La que tenía ese monitor al abrir (índice, o -1 si no está en la lista).
    property int original: -1

    // Las imágenes: { path, thumb, name }, ordenadas por nombre. `model` es
    // el espejo para el Repeater (insertar no rehace las filas).
    property var items: []
    readonly property ListModel model: ListModel {}
    readonly property int count: items.length
    readonly property var current: items[selected] ?? null
    property bool scanned: false
    readonly property bool scanning: scanner.running

    // Geometría de la tira, en tokens: miniatura 16:9 de 6 xxl de ancho, la
    // elegida de 9 xxl; el caché al doble de la grande.
    readonly property int thumbW: Theme.space.xxl * 6
    readonly property int thumbH: Math.round(thumbW * 9 / 16)
    readonly property int bigW: Theme.space.xxl * 9
    readonly property int bigH: Math.round(bigW * 9 / 16)
    readonly property int gap: Theme.space.sm
    readonly property int pitch: thumbW + gap
    readonly property int cacheW: bigW * 2
    readonly property int cacheH: bigH * 2
    // Ancho del panel (provisorio hasta que lo vea Ferox).
    readonly property int panelW: Theme.space.xxl * 40

    // Para `status` y el checklist (Debug.spamTargets).
    readonly property string spamName: "fondos"
    property int opens: 0
    property int applies: 0
    property int outsideClicks: 0
    property int spamLeft: 0
    property real maxStep: 0
    property bool animating: false
    readonly property bool spamQuiet: !open && !animating
    property bool shown: false
    onShownChanged: {
        if (shown !== open) {
            if (shown)
                show("");
            else
                hide();
        }
    }
    onOpenChanged: shown = open

    function focusedOutput(): string {
        return Hyprland.focusedMonitor?.name ?? (Quickshell.env("SHELL_MAIN_OUTPUT") || (Quickshell.screens[0]?.name ?? ""));
    }
    function indexOf(path: string): int {
        return items.findIndex(it => it.path === path);
    }
    // La entrada de un archivo de fondo (lo que dice ~/.config/fondo). Un
    // video está listado por su frame, así que se busca por el frame.
    function indexOfFile(file: string): int {
        return indexOf(Wallpaper.imageOf(file));
    }

    function show(screen: string) {
        if (open)
            return;
        screenName = screen || focusedOutput();
        original = indexOfFile(Wallpaper.fileOf(screenName));
        selected = Math.max(0, original);
        wheelAcc = 0;
        opens += 1;
        open = true;
        // Sin vigía, o con la lista vacía (por si la carpeta apareció de una
        // forma que el vigía no vio), se relee al abrir.
        if (!watcher.running || count === 0)
            rescan();
    }
    // Cerrar sin aplicar: el preview se suelta y el fondo vuelve.
    function hide() {
        if (!open)
            return;
        Wallpaper.clearPreviews();
        open = false;
    }
    function toggle(screen: string) {
        if (open)
            hide();
        else
            show(screen);
    }

    function select(i: int) {
        if (count === 0)
            return;
        selected = Math.max(0, Math.min(count - 1, i));
        if (Wallpaper.enabled && open)
            Wallpaper.previewAll(items[selected].path);
    }
    function next() {
        select(selected + 1);
    }
    function prev() {
        select(selected - 1);
    }
    function first() {
        select(0);
    }
    function last() {
        select(count - 1);
    }
    // La ruedita: una muesca por imagen (hacia arriba o a la izquierda,
    // la anterior). El touchpad manda píxeles: se acumulan.
    property real wheelAcc: 0
    function wheel(notches: real) {
        wheelAcc += notches;
        while (wheelAcc >= 1) {
            wheelAcc -= 1;
            prev();
        }
        while (wheelAcc <= -1) {
            wheelAcc += 1;
            next();
        }
    }

    // Aplica la elegida (a todos, o solo a este monitor) y cierra. El
    // preview queda hasta que el archivo diga lo mismo (FondoWindow), así
    // no hay doble transición. Solo a este: los demás vuelven ya al suyo.
    function apply(onlyHere: bool) {
        if (!current)
            return;
        if (onlyHere)
            Wallpaper.clearPreviewsExcept(screenName);
        Wallpaper.set(current.path, onlyHere ? screenName : "todos");
        applies += 1;
        open = false;
    }

    function spamTest(perSecond: real, seconds: real) {
        maxStep = 0;
        spamLeft = Math.round(perSecond * seconds);
        spammer.interval = Math.round(1000 / perSecond);
        spammer.restart();
    }

    function describe(): string {
        return `fondos=${open ? "on" : "off"} monitor=${screenName} imagenes=${count} vigia=${watcher.running ? "si" : "no"} relecturas=${rescans} escaneo=${scanning ? "corriendo" : (scanned ? "listo" : "no")} seleccion=${selected} original=${original} actual=${current?.name ?? "-"} miniatura=${current?.thumb ? "si" : "no"} animando=${animating} saltoMax=${maxStep.toFixed(4)} aperturas=${opens} aplicadas=${applies} clicksAfuera=${outsideClicks}`;
    }
    function list(): string {
        return items.map((it, i) => `${i}:${it.name}${it.thumb ? "" : "(sin miniatura)"}`).join(" "); // i18n: no
    }

    // Vuelve a leer las carpetas (las miniaturas que ya están no se rehacen).
    // Incremental: lo nuevo entra a su lugar y lo que ya no está sale, la
    // tira no se vacía. Si ya hay una lectura en curso, pide otra al terminar.
    property int rescans: 0
    property bool dirty: false
    property var seen: ({})
    function rescan() {
        if (scanner.running) {
            dirty = true;
            return;
        }
        dirty = false;
        seen = ({});
        rescans += 1;
        scanner.running = true;
    }
    // Saca lo que la última lectura no vio, cuidando la selección.
    function _prune() {
        for (let i = items.length - 1; i >= 0; i--) {
            if (seen[items[i].path])
                continue;
            const next = items.slice();
            next.splice(i, 1);
            items = next;
            model.remove(i);
            if (i < selected || selected >= items.length)
                selected = Math.max(0, selected - 1);
            if (i < original)
                original -= 1;
            else if (i === original)
                original = -1;
        }
    }

    // `label` es el nombre a mostrar (un video muestra el suyo, aunque la
    // ruta sea el frame que se pone de fondo).
    function _add(path: string, thumb: string, label: string) {
        const name = label || path.substring(path.lastIndexOf("/") + 1);
        if (indexOf(path) >= 0)
            return;
        let i = 0;
        while (i < items.length && items[i].name.localeCompare(name, undefined, { numeric: true, sensitivity: "base" }) < 0)
            i += 1;
        const it = { path: path, thumb: thumb, thumbPath: thumb, name: name };
        const next = items.slice();
        next.splice(i, 0, it);
        items = next;
        model.insert(i, it);
        if (open && i <= selected && items.length > 1)
            selected += 1;
    }

    Component.onCompleted: {
        Debug.register(root);
        scanner.running = true;
    }

    property Process scanner: Process {
        command: [Quickshell.shellPath("wallpaper/thumbnails.sh"), Wallpaper.wallpapersDir, Wallpaper.cacheDir, `${root.cacheW}x${root.cacheH}`]
        stdout: SplitParser {
            onRead: line => {
                const cols = line.split("\t");
                if (cols.length < 2)
                    return;
                root.seen[cols[0]] = true;
                root._add(cols[0], cols[1], cols[2] ?? "");
            }
        }
        onExited: code => {
            root.scanned = true;
            if (code === 0)
                root._prune();
            else
                console.warn(`Fondos: miniaturas.sh terminó con código ${code}`);
            if (root.dirty)
                root.rescan();
        }
    }

    // El vigía de las carpetas: cada tanda de cambios relee, con un respiro
    // para que un archivo que se está copiando termine de entrar.
    property Process watcher: Process {
        running: true
        command: [Quickshell.shellPath("wallpaper/watch.py"), Wallpaper.wallpapersDir, Wallpaper.wallpapersDir + "/videos"]
        stdout: SplitParser {
            onRead: _ => rescanDebounce.restart()
        }
        onExited: code => console.warn(`Fondos: vigilar.py terminó con código ${code}; se relee al abrir`) // i18n: no
    }
    property Timer rescanDebounce: Timer {
        interval: 600
        onTriggered: root.rescan()
    }

    property Timer spammer: Timer {
        repeat: true
        onTriggered: {
            root.toggle("");
            root.spamLeft -= 1;
            if (root.spamLeft > 0)
                return;
            stop();
            root.hide();
        }
    }
}
