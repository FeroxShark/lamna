//@ pragma AppId shell-mixer
// El app id del proceso es la clase de las ventanas normales del shell (la del
// mixer, mixer/MixerWindow, y la de Discos, discos/DiscosWindow): Quickshell no
// tiene app id por ventana.
import QtQuick
import Quickshell
import qs.debug
import qs.maquetas
import qs.captura
import qs.launcher
import qs.power
import qs.mixer
import qs.discos
import qs.fondo
import qs.portapapeles
import qs.bloqueo
import qs.colorpicker
import qs.grabacion
import qs.notifs
import qs.mute
import qs.reposo
import qs.cursorfx
import qs.overview
import qs.atajos
import qs.configuracion
import qs.services as Services

// Raíz del shell. Se lanza con ./run.sh, que define las variables de entorno.
ShellRoot {
    id: root

    // Monitor principal: acá vive el shell (CLAUDE.md §3). El de la
    // Configuración (Barra) manda si está conectado; si no, el de run.sh
    // (Services.Ajustes.mainScreenName).
    readonly property ShellScreen mainScreen: Quickshell.screens.find(s => s.name === Services.Ajustes.mainScreenName) ?? Quickshell.screens[0]
    // Las notificaciones: en el principal, salvo que la Configuración
    // (Comportamiento) elija otro monitor conectado.
    readonly property string notifOutput: Services.Ajustes.notifOutput
    readonly property ShellScreen notifScreen: Quickshell.screens.find(s => s.name === notifOutput) ?? mainScreen
    // Los programas de afuera que faltan (dependencias.sh): se revisan al
    // arrancar y avisan con una notificación. Nombrarlo acá lo crea.
    readonly property bool dependenciasRevisadas: Services.Dependencias.revisado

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
        id: maquetas

        screen: root.mainScreen
    }

    // Propuestas de pastilla dividida (SHELL_PROPUESTA, ipc call propuesta):
    // apagadas por defecto, no cambian la pastilla real. Al prenderse una,
    // apagan la maqueta elegida.
    Propuestas {
        screen: root.mainScreen
        onActivada: maquetas.variant = ""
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

    // Discos (ipc call discos open, el comando shell-discos): otra ventana
    // normal, para mirar qué discos y pendrives hay conectados.
    DiscosWindow {}
    DiscosIpc {}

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

    // Hoja de atajos (ipc call atajos toggle): lista buscable de los atajos
    // de hyprland.lua, una capa por monitor, mapeada desde el arranque.
    Variants {
        model: Quickshell.screens

        AtajosWindow {
            required property ShellScreen modelData
            screen: modelData
        }
    }
    AtajosIpc {}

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
        pillBottom: Barra.restBottomOf(root.notifScreen.name)
    }
    NotifsIpc {}
    // No molestar automático (Notifs.autoReason): modo gamer, una ventana en
    // pantalla completa en el monitor de las notificaciones o grabando. Las
    // notificaciones entran igual al historial; la pastilla lo muestra.
    Binding {
        target: Notifs
        property: "autoReason"
        value: Services.Gamer.active ? "gamer" : Services.Clients.fullscreenOn(root.notifScreen.name) ? "fullscreen" : Grabacion.recording ? "recording" : "" // i18n: no
    }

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

    // Micrófono muteado (Services.MicMute: el del sistema o el de Discord,
    // con Handy incluido): el marco rojo, una capa overlay por monitor sin
    // input, mapeada desde el arranque. La gota vive en la pastilla
    // (maquetas/MaquetaA). IPC: ipc call micmute status.
    Variants {
        model: Quickshell.screens

        MuteWindow {
            required property ShellScreen modelData
            screen: modelData
        }
    }
    MuteIpc {}

    // Apagado de la pantalla sin uso (Services.Reposo; Configuración →
    // Pantalla y energía): en la máquina sin presencia (la notebook), el velo
    // de "Atenuar antes de apagar", una capa overlay por monitor sin input,
    // mapeada desde el arranque. IPC: ipc call reposo status.
    Variants {
        model: Services.Reposo.propio ? Quickshell.screens : []

        AtenuarWindow {
            required property ShellScreen modelData
            screen: modelData
        }
    }
    ReposoIpc {}

    // El efecto del cursor al pasar de un monitor a otro (Services.CursorFx;
    // modo, color y demás en Configuración > Comportamiento): una capa overlay
    // por monitor, sin input. IPC: ipc call cursorfx.
    Variants {
        model: Quickshell.screens

        CursorFxWindow {
            required property ShellScreen modelData
            screen: modelData
        }
    }
    CursorFxIpc {}

    // Vista de workspaces (Super sostenida ~0,5 s o ipc call overview abrir):
    // una tira de vidrio por monitor que cuelga de la pastilla, mapeada desde
    // el arranque y se abre en el enfocado.
    Variants {
        model: Quickshell.screens

        OverviewStrip {
            required property ShellScreen modelData
            screen: modelData
        }
    }
    OverviewIpc {}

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
