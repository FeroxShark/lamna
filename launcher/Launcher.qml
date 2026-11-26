pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.debug
import qs.motion
import qs.power
import qs.services as Services

// Estado del launcher (buscador de apps, estilo Spotlight). La vista es
// LauncherPanel, que vive adentro de la pastilla de la maqueta A de cada
// monitor y la transforma; el IPC está en LauncherIpc. Se abre en la
// pastilla del monitor enfocado de Hyprland (con follow_mouse, donde está
// el mouse), o en la que se pida. Hay una vista por monitor, pero el índice
// de apps es uno solo (Services.Applications).
//
//     Launcher.toggle()        abre (en el monitor enfocado) o cierra
//     Launcher.show("DP-2")    abre en la pastilla de ese monitor
//     Launcher.query = "fire"  los resultados se recalculan solos
//     Launcher.down() / up()   mueven la selección (y la lista la sigue)
//     Launcher.wheel(notches)  la ruedita: desplaza la lista
//     Launcher.activate()      lanza la seleccionada y cierra
//
// Los resultados son todos los que matchean; la vista muestra una ventana
// de `visibleRows` filas a partir de `offset` (en filas, puede ser
// fraccionario por el touchpad). Los de la consulta vacía se calculan al
// arrancar: abrir no busca nada, solo mueve un resorte.
Singleton {
    id: root

    property bool open: false
    // Monitor donde está (o estuvo) abierto: la pastilla de ese monitor es
    // la que se transforma. Se conserva al cerrar, así la salida se ve ahí.
    property string screenName: ""
    property string query: ""
    property int selected: 0
    // Cuántas filas muestra la lista a la vez.
    readonly property int visibleRows: 8
    // Todos los resultados, ordenados.
    property var results: []
    readonly property var current: results[selected] ?? null
    // Primera fila visible, en filas. La vista la convierte a píxeles con
    // un resorte, así que scrollear es mover un destino.
    property real offset: 0
    readonly property real maxOffset: Math.max(0, results.length - visibleRows)
    // Filas por muesca de la ruedita.
    readonly property int wheelRows: 3

    // Veces que se abrió, y la última app lanzada (para `status`).
    property int opens: 0
    // Veces que un click afuera (el grab de foco de la pastilla) lo cerró.
    property int outsideClicks: 0
    property string lastLaunched: ""

    // Para el checklist de §11 (ver Debug.spamTargets).
    readonly property string spamName: "launcher"
    property int spamLeft: 0
    // Salto más grande de progreso entre dos frames; lo mide la vista
    // (LauncherPanel) desde su resorte.
    property real maxStep: 0
    // Lo pone la vista: hay algún resorte del launcher moviéndose.
    property bool animating: false
    readonly property bool spamQuiet: !open && !animating
    // El checklist abre y cierra por acá; es lo mismo que `open`.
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

    // El monitor enfocado de Hyprland, o el principal si no se sabe.
    function focusedOutput(): string {
        return Hyprland.focusedMonitor?.name ?? (Quickshell.env("SHELL_MAIN_OUTPUT") || (Quickshell.screens[0]?.name ?? ""));
    }

    function show(screen: string) {
        if (open)
            return;
        Power.hide();
        screenName = screen || focusedOutput();
        query = "";
        selected = 0;
        offset = 0;
        opens += 1;
        open = true;
    }
    function hide() {
        open = false;
    }
    function toggle(screen: string) {
        if (open)
            hide();
        else
            show(screen);
    }
    function up() {
        if (results.length > 0)
            selected = (selected - 1 + results.length) % results.length;
        _follow();
    }
    function down() {
        if (results.length > 0)
            selected = (selected + 1) % results.length;
        _follow();
    }
    // Desplaza la lista `rows` filas (positivo = hacia abajo). La ruedita
    // manda muescas (wheel) o píxeles ya convertidos a filas (la vista).
    function scrollBy(rows: real) {
        scrollTo(offset + rows);
    }
    function wheel(notches: real) {
        scrollBy(-notches * wheelRows);
    }
    function scrollTo(rows: real) {
        offset = Math.max(0, Math.min(maxOffset, rows));
    }
    // La selección siempre queda a la vista: si se fue por arriba o por
    // abajo, la lista se corre lo justo.
    function _follow() {
        if (selected < Math.ceil(offset))
            scrollTo(selected);
        else if (selected + 1 > offset + visibleRows)
            scrollTo(selected + 1 - visibleRows);
    }
    // Lanza la seleccionada (o la de `index`) y cierra animado.
    function activate(index: int) {
        const app = results[index >= 0 ? index : selected] ?? null;
        if (!app)
            return;
        if (app.kind) {
            Services.Buscador.run(app);
            lastLaunched = `${app.kind}:${app.name}`;
        } else {
            Debug.mide("launcher.lanzar", () => Services.Applications.launch(app));
            lastLaunched = app.id;
        }
        hide();
    }

    function spamTest(perSecond: real, seconds: real) {
        maxStep = 0;
        spamLeft = Math.round(perSecond * seconds);
        spammer.interval = Math.round(1000 / perSecond);
        spammer.restart();
    }

    function describe(): string {
        return `launcher=${open ? "on" : "off"} monitor=${screenName || "-"} enfocado=${focusedOutput()} apps=${Services.Applications.count} consulta="${query}" resultados=${results.length} seleccion=${selected} primera=${offset.toFixed(2)} actual=${current ? (current.kind ? `${current.kind}:${current.name}` : current.id) : "-"} comando=${current && !current.kind ? Services.Applications.launchCommand(current).join(" ") : "-"} animando=${animating} saltoMax=${maxStep.toFixed(4)} spam=${spamLeft} aperturas=${opens} clicksAfuera=${outsideClicks} ultima=${lastLaunched || "-"}`;
    }

    function _search() {
        // La cuenta o la conversión arriba, las apps, y después emojis y
        // archivos recientes (Services.Buscador).
        results = Debug.mide("launcher.buscar", () => Services.Buscador.results(query).concat(Services.Applications.search(query, Services.Applications.count), Services.Buscador.tail(query)));
        if (selected >= results.length)
            selected = 0;
        scrollTo(offset);
        _follow();
    }

    onQueryChanged: {
        selected = 0;
        _search();
    }
    Connections {
        target: Services.Applications

        function onIndexChanged() {
            root._search();
        }
    }
    Connections {
        target: Services.Buscador

        function onEmojisChanged() {
            if (root.query !== "")
                root._search();
        }
        function onFilesChanged() {
            if (root.query !== "")
                root._search();
        }
    }
    Component.onCompleted: {
        _search();
        Debug.registrar(root);
    }

    property Timer spammer: Timer {
        repeat: true
        onTriggered: {
            // En la misma pastilla donde se abrió, no en la del monitor
            // enfocado (abrir un panel ahí mueve el foco de Hyprland).
            root.toggle(root.screenName);
            root.spamLeft -= 1;
            if (root.spamLeft > 0)
                return;
            stop();
            root.hide();
        }
    }
}
