import QtQuick
import Quickshell
import qs.debug
import qs.maquetas
import qs.captura
import qs.launcher
import qs.power
import qs.mixer

// Raíz del shell. Se lanza con ./run.sh, que define las variables de entorno.
ShellRoot {
    id: root

    // Monitor principal: acá vive el shell (CLAUDE.md §3).
    readonly property string mainOutput: Quickshell.env("SHELL_MAIN_OUTPUT") || "HDMI-A-1"
    readonly property ShellScreen mainScreen: Quickshell.screens.find(s => s.name === mainOutput) ?? Quickshell.screens[0]

    DebugOverlay {
        id: debugOverlay

        screen: root.mainScreen
    }

    MotionLab {
        screen: root.mainScreen
        overlay: debugOverlay
    }

    FontLab {
        screen: root.mainScreen
        overlay: debugOverlay
    }

    // Fase 3: las maquetas del elemento siempre visible (SHELL_MAQUETA).
    Maquetas {
        screen: root.mainScreen
    }

    // Fase 4: selector de capturas (ipc call captura iniciar).
    Captura {}

    // Launcher (ipc call launcher toggle) y menú de apagado (ipc call power
    // toggle): las vistas viven en la pastilla de la maqueta A de cada
    // monitor; acá solo el IPC.
    LauncherIpc {}
    PowerIpc {}

    // Mixer (ipc call mixer toggle): una capa propia en el monitor derecho
    // (SHELL_MIXER_OUTPUT, DP-1), mapeada desde el arranque.
    MixerWindow {
        screen: Quickshell.screens.find(s => s.name === Mixer.outputName) ?? root.mainScreen
    }
    MixerIpc {}

    LazyLoader {
        active: Quickshell.env("SHELL_DEMO") === "1"

        PrimitivesDemo {
            screen: root.mainScreen
        }
    }
}
