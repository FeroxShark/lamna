pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.motion
import qs.maquetas
import qs.services as Services

// Estado de la vista de workspaces: los workspaces del monitor enfocado como
// una grilla de miniaturas con sus ventanas en vivo, y debajo los atajos de
// Super. La vista es OverviewWindow (una por monitor, mapeada desde el
// arranque); el IPC, OverviewIpc; el detalle, docs/overview.md.
//
//     Overview.open             la vista está abierta (en `screenName`)
//     Overview.show("DP-1")     la abre en ese monitor ("" = el enfocado)
//     Overview.hide()           la cierra
//     Overview.workspaceIds     los ids de la grilla, congelados al abrir
//     Overview.atajos           [{ keys, label }] de overview/atajos.py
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
    // Para `status`.
    property int opens: 0
    property int cancels: 0

    // Los ids de la grilla: los workspaces del monitor (ocupados y activo) y
    // un vacío más para llevar cosas. Se calculan al abrir y se congelan: si
    // la lista cambiara con la vista abierta (por ejemplo al ir al vacío), la
    // grilla se reacomodaría de golpe.
    property var workspaceIds: []

    // Eventos de Hyprland que cancelan la espera de Super.
    readonly property list<string> cancelEvents: ["activewindow", "activewindowv2", "workspace", "workspacev2", "focusedmon", "focusedmonv2", "openwindow", "closewindow", "movewindow", "movewindowv2", "fullscreen", "changefloatingmode", "pin", "togglegroup", "moveintogroup", "moveoutofgroup", "submap", "createworkspace", "createworkspacev2", "destroyworkspace", "destroyworkspacev2", "moveworkspace", "moveworkspacev2", "activespecial", "activespecialv2", "minimized"]

    function show(output: string) {
        const name = output !== "" ? output : (Hyprland.focusedMonitor?.name ?? "");
        if (name === "")
            return;
        screenName = name;
        _refreshIds();
        // Que las posiciones de las ventanas estén al día (Services.Clients
        // ya las refresca con cada evento de geometría).
        Hyprland.refreshToplevels();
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

    // Los ids que tocan a `screenName`: los que muestra la pastilla (ocupados
    // y activo) más el primer vacío después del último, o el menor si no hay.
    function _refreshIds() {
        const m = Services.Workspaces.of(screenName);
        const ids = m.shown.map(s => s.id);
        if (ids.length > 0) {
            const max = Math.max(...ids);
            const extra = m.spare.find(i => i > max) ?? m.spare[0];
            if (extra !== undefined)
                ids.push(extra);
        }
        ids.sort((a, b) => a - b);
        if (JSON.stringify(ids) !== JSON.stringify(workspaceIds))
            workspaceIds = ids;
    }

    function describe(): string {
        return `abierta=${open} monitor=${screenName} porSuper=${byHold} armada=${armed} workspaces=${workspaceIds.join(",")} atajos=${atajos.length} aperturas=${opens} canceladas=${cancels}`;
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

    // --- Los atajos de Super ----------------------------------------------

    // [{ keys, label }]: los lee overview/atajos.py de hyprland.lua, al
    // arrancar y cada vez que el archivo cambia (Motion.fileDebounceMs después del
    // último cambio: un guardado dispara varios eventos).
    property var atajos: []
    readonly property string configPath: Quickshell.env("HOME") + "/.config/hypr/hyprland.lua"

    Process {
        id: reader

        command: ["python3", Quickshell.shellPath("overview/atajos.py"), root.configPath]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const list = JSON.parse(text);
                    if (Array.isArray(list))
                        root.atajos = list;
                } catch (e) {
                    console.warn("Overview: atajos.py dio algo ilegible:", e);
                }
            }
        }
        onExited: code => {
            if (code !== 0)
                console.warn(`Overview: atajos.py terminó con código ${code}`);
        }
    }

    FileView {
        path: root.configPath
        watchChanges: true
        printErrors: false
        onFileChanged: debounce.restart()
    }
    Timer {
        id: debounce

        interval: Motion.fileDebounceMs
        onTriggered: {
            if (reader.running)
                debounce.restart();
            else
                reader.running = true;
        }
    }
}
