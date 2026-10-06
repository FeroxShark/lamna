pragma Singleton

import QtQuick
import Quickshell
import qs.debug
import qs.motion
import qs.services as Services

// Estado del launcher (buscador de apps, estilo Spotlight). La vista es
// LauncherPanel, que vive adentro de la pastilla de la maqueta A del
// monitor principal y la transforma; el IPC está en LauncherIpc.
//
//     Launcher.toggle()        abre o cierra
//     Launcher.query = "fire"  los resultados se recalculan solos
//     Launcher.down() / up()   mueven la selección
//     Launcher.activate()      lanza la seleccionada y cierra
//
// Los resultados de la consulta vacía se calculan al arrancar: abrir no
// busca nada, solo mueve un resorte.
Singleton {
    id: root

    property bool open: false
    property string query: ""
    property int selected: 0
    // Cuántas filas muestra la lista, como máximo.
    readonly property int maxResults: 8
    property var results: []
    readonly property var current: results[selected] ?? null

    // Veces que se abrió, y la última app lanzada (para `status`).
    property int opens: 0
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
                show();
            else
                hide();
        }
    }
    onOpenChanged: shown = open

    function show() {
        if (open)
            return;
        query = "";
        selected = 0;
        opens += 1;
        open = true;
    }
    function hide() {
        open = false;
    }
    function toggle() {
        if (open)
            hide();
        else
            show();
    }
    function up() {
        if (results.length > 0)
            selected = (selected - 1 + results.length) % results.length;
    }
    function down() {
        if (results.length > 0)
            selected = (selected + 1) % results.length;
    }
    // Lanza la seleccionada (o la de `index`) y cierra animado.
    function activate(index: int) {
        const app = results[index >= 0 ? index : selected] ?? null;
        if (!app)
            return;
        Debug.mide("launcher.lanzar", () => Services.Applications.launch(app));
        lastLaunched = app.id;
        hide();
    }

    function spamTest(perSecond: real, seconds: real) {
        maxStep = 0;
        spamLeft = Math.round(perSecond * seconds);
        spammer.interval = Math.round(1000 / perSecond);
        spammer.restart();
    }

    function describe(): string {
        return `launcher=${open ? "on" : "off"} apps=${Services.Applications.count} consulta="${query}" resultados=${results.length} seleccion=${selected} actual=${current ? current.id : "-"} comando=${current ? Services.Applications.launchCommand(current).join(" ") : "-"} animando=${animating} saltoMax=${maxStep.toFixed(4)} spam=${spamLeft} aperturas=${opens} ultima=${lastLaunched || "-"}`;
    }

    function _search() {
        results = Debug.mide("launcher.buscar", () => Services.Applications.search(query, maxResults));
        if (selected >= results.length)
            selected = 0;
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
    Component.onCompleted: {
        _search();
        Debug.registrar(root);
    }

    property Timer spammer: Timer {
        repeat: true
        onTriggered: {
            root.toggle();
            root.spamLeft -= 1;
            if (root.spamLeft > 0)
                return;
            stop();
            root.hide();
        }
    }
}
