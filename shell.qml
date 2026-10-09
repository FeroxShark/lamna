//@ pragma AppId shell-mixer
// El app id del proceso es la clase de la ventana del mixer (mixer/MixerWindow),
// la única toplevel del shell: Quickshell no tiene app id por ventana.
import QtQuick
import Quickshell
import qs.debug
import qs.maquetas
import qs.captura
import qs.launcher
import qs.power
import qs.mixer
import qs.fondo
import qs.portapapeles
import qs.bloqueo
import qs.colorpicker
import qs.grabacion
import qs.notifs
import qs.configuracion
import qs.services as Services

// Raíz del shell. Se lanza con ./run.sh, que define las variables de entorno.
ShellRoot {
    id: root

    // Monitor principal: acá vive el shell (CLAUDE.md §3). El de la
    // Configuración (Barra) manda si está conectado; si no, el de run.sh.
    readonly property string chosenOutput: Services.Ajustes.mainOutput
    readonly property string mainOutput: chosenOutput !== "" && Quickshell.screens.some(s => s.name === chosenOutput) ? chosenOutput : (Quickshell.env("SHELL_MAIN_OUTPUT") || "HDMI-A-1")
    readonly property ShellScreen mainScreen: Quickshell.screens.find(s => s.name === mainOutput) ?? Quickshell.screens[0]
    // Las notificaciones: en el principal, salvo que la Configuración
    // (Comportamiento) elija otro monitor conectado.
    readonly property string notifOutput: Services.Ajustes.notifOutput
    readonly property ShellScreen notifScreen: Quickshell.screens.find(s => s.name === notifOutput) ?? mainScreen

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
    Captura {
        id: captura
    }

    // Grabación de pantalla (ipc call grabacion toggle | region | parar):
    // gpu-screen-recorder; la región la elige el selector de captura.
    GrabacionIpc {
        captura: captura
    }

    // Launcher (ipc call launcher toggle) y menú de apagado (ipc call power
    // toggle): las vistas viven en la pastilla de la maqueta A de cada
    // monitor; acá solo el IPC.
    LauncherIpc {}
    PowerIpc {}

    // Mixer (ipc call mixer toggle): una ventana normal (clase shell-mixer),
    // instanciada oculta desde el arranque.
    MixerWindow {}
    MixerIpc {}

    // Fondo de pantalla (SHELL_FONDO=1: una capa background por monitor,
    // fondo/FondoWindow) y su selector (ipc call fondos toggle: una capa por
    // monitor, mapeada desde el arranque, se abre en el enfocado).
    Variants {
        model: Fondo.enabled ? Quickshell.screens : []

        FondoWindow {
            required property ShellScreen modelData
            screen: modelData
        }
    }
    Variants {
        model: Quickshell.screens

        FondosWindow {
            required property ShellScreen modelData
            screen: modelData
        }
    }
    FondoIpc {}

    // Historial del portapapeles (ipc call portapapeles alternar, Super+V):
    // una capa por monitor, mapeada desde el arranque, se abre en el enfocado.
    Variants {
        model: Quickshell.screens

        PortapapelesWindow {
            required property ShellScreen modelData
            screen: modelData
        }
    }
    PortapapelesIpc {}

    // Selector de color (ipc call colorpicker pick): hyprpicker en un proceso
    // aparte, copia el hex y avisa con una muestra.
    ColorPickerIpc {}

    // Notificaciones (notifs/): el servidor de org.freedesktop.Notifications
    // vive en el singleton Notifs; las tarjetas, en una capa arriba a la
    // derecha del principal (o del que diga la Configuración), mapeada desde
    // el arranque. IPC: ipc call notifs.
    NotifsWindow {
        screen: root.notifScreen
        topGap: HyprlandGaps.top
        rightGap: HyprlandGaps.right
    }
    NotifsIpc {}

    // Configuración (ipc call configuracion toggle, Super+I): una capa por
    // monitor, mapeada desde el arranque, se abre en el enfocado.
    Variants {
        model: Quickshell.screens

        ConfiguracionWindow {
            required property ShellScreen modelData
            screen: modelData
        }
    }
    ConfiguracionIpc {}

    // Pantalla de bloqueo (ipc call bloqueo bloquear): un WlSessionLock, que
    // crea una superficie por monitor solo mientras está bloqueado. La demo
    // (ipc call bloqueo demo) es la misma UI en una ventana, sin lock.
    BloqueoLock {}
    BloqueoIpc {}
    LazyLoader {
        active: Bloqueo.demo

        BloqueoDemo {}
    }

    LazyLoader {
        active: Quickshell.env("SHELL_DEMO") === "1"

        PrimitivesDemo {
            screen: root.mainScreen
        }
    }
}
