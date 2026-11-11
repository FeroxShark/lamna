pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.motion
import qs.maquetas

// Estado de la vista de workspaces: mientras está abierta, debajo de la
// pastilla del monitor `screenName` cuelga una tira de vidrio con las
// miniaturas en vivo de sus workspaces con ventanas (OverviewStrip, una
// ventana por monitor). La pastilla no cambia: MaquetaA mira `open` y
// `screenName` solo para quedar revelada, y publica dónde termina su vidrio
// (`setBottom`). El IPC, OverviewIpc; el detalle, docs/overview.md.
//
//     Overview.open             la vista está abierta (en `screenName`)
//     Overview.show("DP-1")     la abre en ese monitor ("" = el enfocado)
//     Overview.hide()           la cierra
//
// Cómo se abre con Super: Barra.peekHeld (el atajo global `shell:asomar`)
// arma un temporizador de Motion.overviewHoldMs. Si en ese tiempo Hyprland
// avisa algo que no es "Super sola" (otra ventana activa, otro workspace,
// una ventana nueva...: `cancelEvents`), se desarma hasta la próxima vez que
// se apriete Super, así los atajos de Super+tecla no la abren. Soltar Super la
// cierra, salvo que se haya abierto por IPC. Lo que no pasa por Hyprland
// (Super+V, Super+I: IPC del propio shell) no lo ve; en la práctica el panel
// que abren toma el foco y eso sí llega como cambio de ventana activa.
Singleton {
    id: root

    property bool open: false
    // Monitor donde está (o estuvo) abierta; se conserva al cerrar para que
    // la salida se vea ahí.
    property string screenName: ""
    // Se abrió por mantener Super: soltarla la cierra.
    property bool byHold: false
    // Super está apretada, sin que haya pasado nada desde entonces.
    property bool armed: false
    // { monitor: y }: dónde termina el vidrio de la pastilla revelada de cada
    // monitor (desde el borde de arriba), o -1 si la vista no puede colgar de
    // ella. Lo publica MaquetaA; de ahí cuelga OverviewStrip. Un solo objeto
    // que se rehace entero, así un binding sobre `bottomOf` se entera.
    property var bottoms: ({})
    function setBottom(name: string, y: real) {
        if ((bottoms[name] ?? -1) === y)
            return;
        const next = Object.assign({}, bottoms);
        next[name] = y;
        bottoms = next;
    }
    function bottomOf(name: string): real {
        return bottoms[name] ?? -1;
    }
    // Para `status`.
    property int opens: 0
    property int cancels: 0

    // Eventos de Hyprland que cancelan la espera de Super.
    readonly property list<string> cancelEvents: ["activewindow", "activewindowv2", "workspace", "workspacev2", "focusedmon", "focusedmonv2", "openwindow", "closewindow", "movewindow", "movewindowv2", "fullscreen", "changefloatingmode", "pin", "togglegroup", "moveintogroup", "moveoutofgroup", "submap", "createworkspace", "createworkspacev2", "destroyworkspace", "destroyworkspacev2", "moveworkspace", "moveworkspacev2", "activespecial", "activespecialv2", "minimized"]

    function show(output: string) {
        const name = output !== "" ? output : (Hyprland.focusedMonitor?.name ?? "");
        if (name === "")
            return;
        screenName = name;
        // Las posiciones de las ventanas ya están al día: Services.Clients
        // refresca los toplevels con cada evento de geometría. No se piden de
        // nuevo al abrir: refreshToplevels rehace los datos de todas las
        // ventanas y costaba un frame perdido (~25 ms) en cada apertura.
        if (!open)
            opens += 1;
        open = true;
    }

    function hide() {
        open = false;
        byHold = false;
    }

    function toggle(output: string) {
        if (open)
            hide();
        else
            show(output);
    }

    function describe(): string {
        return `abierta=${open} monitor=${screenName} porSuper=${byHold} armada=${armed} aperturas=${opens} canceladas=${cancels}`;
    }

    // Spam test (SMOOTHNESS §11): abre y cierra `perSecond` veces por
    // segundo durante `seconds`.
    property int spamLeft: 0
    function spamTest(perSecond: real, seconds: real) {
        spamLeft = Math.round(perSecond * seconds);
        spamTimer.interval = Math.max(1, Math.round(1000 / perSecond));
        spamTimer.start();
    }
    Timer {
        id: spamTimer
        repeat: true
        onTriggered: {
            if (root.spamLeft <= 0) {
                stop();
                root.hide();
                return;
            }
            root.spamLeft -= 1;
            root.toggle(root.screenName);
        }
    }

    // --- Super sostenida --------------------------------------------------

    Connections {
        target: Barra

        function onPeekHeldChanged() {
            root.armed = Barra.peekHeld;
            if (!Barra.peekHeld && root.open && root.byHold)
                root.hide();
        }
    }

    Timer {
        interval: Motion.overviewHoldMs
        running: root.armed && !root.open
        onTriggered: {
            root.armed = false;
            root.show("");
            root.byHold = root.open;
        }
    }

    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent) {
            if (root.armed && root.cancelEvents.indexOf(event.name) >= 0) {
                root.armed = false;
                root.cancels += 1;
            }
        }
    }
}
