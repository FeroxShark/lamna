import QtQuick
import Quickshell
import Quickshell.Io

// Las tres maquetas del elemento siempre visible (CLAUDE.md §6, Fase 3), para
// que Ferox elija. Solo existen si el shell arranca con SHELL_MAQUETA o si se
// elige una por IPC; de ahí en más las tres quedan cargadas y cambiar es
// instantáneo.
//
//     SHELL_MAQUETA=a ./run.sh               arranca con la A
//     ./run.sh ipc call maqueta set b        cambia en vivo (a, b, c u off)
//     ./run.sh ipc call maqueta hover        la deja revelada sin mouse (o la suelta)
//     ./run.sh ipc call maqueta spam 10 3    10 cambios de reveal por segundo, 3 s
//     ./run.sh ipc call maqueta reserve      reserva la franja sí / no
//     ./run.sh ipc call maqueta status
//
// `status` trae el salto más grande de progreso entre dos frames desde el
// último hover o spam (una interrupción con salto se vería ahí), `hovers`:
// cuántas veces el mouse real entró en la zona de la variante, y las
// medidas: alto en reposo y revelada, hueco con el borde, hueco con las
// ventanas y lo que reserva (sin los gaps_out de Hyprland). Los frames
// perdidos se leen con `debug stats`.
Scope {
    id: root

    required property ShellScreen screen

    readonly property list<string> names: ["a", "b", "c"]
    // "" = ninguna a la vista.
    property string variant: names.indexOf(Quickshell.env("SHELL_MAQUETA") ?? "") >= 0 ? Quickshell.env("SHELL_MAQUETA") : ""
    property bool pinned: false
    property bool reserve: Quickshell.env("SHELL_MAQUETA_RESERVE") !== "0"
    // Una vez cargadas, quedan cargadas.
    property bool loaded: variant !== ""

    readonly property MaquetaWindow current: loader.item?.byName(variant) ?? null

    property int spamLeft: 0
    property real maxStep: 0
    property real lastProgress: 0

    function describe(): string {
        if (!current)
            return `maqueta=off reserva=${reserve}`;
        return `maqueta=${variant} revelada=${current.revealed} fija=${pinned} progreso=${current.progress.toFixed(3)} animando=${current.animating} saltoMax=${maxStep.toFixed(4)} spam=${spamLeft} hovers=${current.hovers} reserva=${reserve} altoReposo=${current.restExtent.toFixed(1)} altoAbierta=${current.openExtent.toFixed(1)} huecoBorde=${current.edgeGap} huecoVentanas=${current.windowGap} reservado=${current.reservation} recargas=${HyprlandGaps.reloads}`;
    }

    onVariantChanged: {
        if (variant !== "")
            loaded = true;
        lastProgress = current?.progress ?? 0;
    }

    IpcHandler {
        target: "maqueta"

        function set(name: string): string {
            if (name === "off")
                root.variant = "";
            else if (root.names.indexOf(name) >= 0)
                root.variant = name;
            else
                return "uso: set <a|b|c|off>";
            return root.describe();
        }
        function hover(): string {
            root.maxStep = 0;
            root.pinned = !root.pinned;
            return root.describe();
        }
        function spam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "uso: spam <cambios por segundo> <segundos>";
            root.maxStep = 0;
            root.spamLeft = Math.round(perSecond * seconds);
            spammer.interval = Math.round(1000 / perSecond);
            spammer.restart();
            return root.describe();
        }
        function reserve(): string {
            root.reserve = !root.reserve;
            return root.describe();
        }
        function status(): string {
            return root.describe();
        }
    }

    Timer {
        id: spammer

        repeat: true
        onTriggered: {
            root.pinned = !root.pinned;
            root.spamLeft -= 1;
            if (root.spamLeft > 0)
                return;
            stop();
            root.pinned = false;
        }
    }

    FrameAnimation {
        running: root.current?.animating ?? false
        onTriggered: {
            const p = root.current.progress;
            root.maxStep = Math.max(root.maxStep, Math.abs(p - root.lastProgress));
            root.lastProgress = p;
        }
    }

    LazyLoader {
        id: loader

        active: root.loaded

        Scope {
            function byName(name: string): MaquetaWindow {
                return name === "a" ? a : name === "b" ? b : name === "c" ? c : null;
            }

            FakeData {
                id: fake
            }

            MaquetaA {
                id: a
                screen: root.screen
                fake: fake
                shown: root.variant === "a"
                pinned: root.pinned
                reserve: root.reserve
            }
            MaquetaB {
                id: b
                screen: root.screen
                fake: fake
                shown: root.variant === "b"
                pinned: root.pinned
                reserve: root.reserve
            }
            MaquetaC {
                id: c
                screen: root.screen
                fake: fake
                shown: root.variant === "c"
                pinned: root.pinned
                reserve: root.reserve
            }
        }
    }
}
