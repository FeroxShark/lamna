pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.debug
import qs.i18n
import qs.launcher
import qs.services as Services

// Estado del menú de apagado. La vista es PowerPanel, que vive adentro de la
// pastilla de la maqueta A (en cualquier monitor) y la transforma, igual que
// el launcher; el IPC está en PowerIpc.
//
//     Power.toggle()             abre (en el monitor enfocado) o cierra
//     Power.show("DP-2")         abre en la pastilla de ese monitor
//     Power.down() / up()        mueven la selección
//     Power.activate()           ejecuta la elegida y cierra
//
// Tres opciones y nada más: apagar, reiniciar, cerrar sesión. Suspender e
// hibernar no existen (Ferox, 2026-10-06). Elegir ejecuta directo: la
// transformación de la pastilla ya es la confirmación. El comando lo corre
// Services.Power (en seco no corre: ver ahí).
Singleton {
    id: root

    property bool open: false
    // Monitor donde está (o estuvo) abierto: la pastilla de ese monitor es
    // la que se transforma. Se conserva al cerrar, así la salida se ve ahí.
    property string screenName: ""
    property int selected: 0
    readonly property var options: [
        { action: "apagar", label: I18n.tr("Shut down"), icon: "power" },
        { action: "reiniciar", label: I18n.tr("Restart"), icon: "restart" },
        { action: "salir", label: I18n.tr("Log out"), icon: "logout" }
    ]
    readonly property int count: options.length
    readonly property var current: options[selected] ?? null

    // Veces que se abrió, y la última acción pedida (para `status`).
    property int opens: 0
    // Veces que un click afuera (el grab de foco de la pastilla) lo cerró.
    property int outsideClicks: 0
    property string lastAction: ""

    // Para el checklist de §11 (ver Debug.spamTargets).
    readonly property string spamName: "power"
    property int spamLeft: 0
    // Salto más grande de progreso entre dos frames; lo mide la vista.
    property real maxStep: 0
    // Lo pone la vista: hay algún resorte del menú moviéndose.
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

    // El monitor enfocado de Hyprland (con follow_mouse, donde está el
    // mouse), o el principal si no se sabe.
    function focusedOutput(): string {
        return Hyprland.focusedMonitor?.name ?? (Quickshell.env("SHELL_MAIN_OUTPUT") || (Quickshell.screens[0]?.name ?? ""));
    }

    function show(screen: string) {
        if (open)
            return;
        Launcher.hide();
        screenName = screen || focusedOutput();
        selected = 0;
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
        selected = (selected - 1 + count) % count;
    }
    function down() {
        selected = (selected + 1) % count;
    }
    // Ejecuta la elegida (o la de `index`) y cierra animado.
    function activate(index: int) {
        const option = options[index >= 0 ? index : selected] ?? null;
        if (!option)
            return;
        lastAction = option.action;
        Debug.measure("power.ejecutar", () => Services.Power.run(option.action));
        hide();
    }

    function spamTest(perSecond: real, seconds: real) {
        maxStep = 0;
        spamLeft = Math.round(perSecond * seconds);
        spammer.interval = Math.round(1000 / perSecond);
        spammer.restart();
    }

    function describe(): string {
        return `power=${open ? "on" : "off"} monitor=${screenName || "-"} enfocado=${focusedOutput()} seleccion=${selected} actual=${current ? current.action : "-"} comando=${current ? Services.Power.commandFor(current.action).join(" ") : "-"} seco=${Services.Power.dry} ultimo=${lastAction || "-"} ultimoComando=${Services.Power.lastCommand || "-"} corridas=${Services.Power.runs} animando=${animating} saltoMax=${maxStep.toFixed(4)} spam=${spamLeft} aperturas=${opens} clicksAfuera=${outsideClicks}`;
    }

    Component.onCompleted: Debug.register(root)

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
