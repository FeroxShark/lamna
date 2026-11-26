pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.debug
import qs.colorpicker
import qs.services as Services

// La Configuración del shell (Super+I, como Win+I). La vista es
// ConfiguracionWindow (una capa por monitor, mapeada desde el arranque, que
// se abre en el enfocado); el IPC, ConfiguracionIpc.
//
//     Configuracion.toggle("")        abre en el monitor enfocado o cierra
//     Configuracion.go("colores")     cambia de sección
//     Configuracion.pickAccent()      cierra, elige el acento de la pantalla
//                                     (hyprpicker) y vuelve a abrir
//
// Las secciones están en `sections` (`icon`: un nombre de Material
// Symbols): una nueva es una entrada acá y su vista en ConfiguracionWindow. Lo que se elige lo guardan los servicios
// (Services.Ajustes, Services.Inicio): la vista no corre comandos.
Singleton {
    id: root

    property bool open: false
    // Monitor donde está (o estuvo) abierta; se conserva al cerrar para que
    // la salida se vea ahí.
    property string screenName: ""
    property string section: sections[0].id
    // La pastilla que se edita en Barra ("principal" o "laterales"): una
    // para todas las ventanas, así abrir en otro monitor sigue en la misma.
    property string barProfile: "principal"

    readonly property var sections: [
        {
            id: "inicio",
            label: "Apps de inicio",
            icon: "rocket_launch",
            detail: "Lo que arranca con la sesión. Los cambios valen desde el próximo inicio."
        },
        {
            id: "colores",
            label: "Colores",
            icon: "palette",
            detail: "El acento del shell, mientras no salga del fondo de pantalla."
        },
        {
            id: "barra",
            label: "Barra",
            icon: "toolbar",
            detail: "Qué se ve en cada pastilla, en qué orden y cómo se despliega."
        },
        {
            id: "comportamiento",
            label: "Comportamiento",
            icon: "tune",
            detail: "Lo que el shell hace solo: vistazos, avisos, notificaciones y bloqueo."
        },
        {
            id: "pantalla",
            label: "Pantalla y energía",
            icon: "brightness_medium",
            detail: "Cuándo se apaga la pantalla, el perfil de energía y el color."
        },
        {
            id: "sistema",
            label: "Sistema",
            icon: "info",
            detail: "Este equipo, como lo ve el shell. Solo lectura."
        }
    ]
    readonly property int sectionIndex: Math.max(0, sections.findIndex(s => s.id === section))
    readonly property var current: sections[sectionIndex]

    // Para `status` y el checklist (Debug.spamTargets).
    readonly property string spamName: "configuracion"
    property int opens: 0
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

    // Esperando el acento de hyprpicker para volver a abrir.
    property bool pickingAccent: false

    function focusedOutput(): string {
        return Hyprland.focusedMonitor?.name ?? (Quickshell.env("SHELL_MAIN_OUTPUT") || (Quickshell.screens[0]?.name ?? ""));
    }

    function show(screen: string) {
        if (open)
            return;
        screenName = screen || focusedOutput();
        // Un error de la vez anterior no queda colgado al volver.
        Services.Inicio.lastError = "";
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
    function go(id: string): bool {
        if (!sections.some(s => s.id === id))
            return false;
        section = id;
        return true;
    }
    function step(delta: int) {
        const n = sections.length;
        section = sections[(sectionIndex + delta + n) % n].id;
    }

    // Un campo de texto que suelta el teclado (el código de la rueda, con
    // Enter o Esc) se lo devuelve a la ventana: ↑ ↓ y Esc vuelven a andar.
    signal keysBack()
    // Una rueda de prueba (ipc `rueda`): px de delta (positivo = baja) a la lista de la sección activa, por el mismo camino que la rueda.
    signal wheelRequested(real delta)
    property real scrollObjetivo: -1

    function pickAccent() {
        if (ColorPicker.picking)
            return;
        pickingAccent = true;
        hide();
        if (!ColorPicker.pickQuiet())
            pickingAccent = false;
    }
    Connections {
        target: ColorPicker

        function onPicked(hex: string) {
            if (ColorPicker.quiet)
                Services.Ajustes.setAccent(hex);
        }
        function onPickingChanged() {
            if (ColorPicker.picking || !root.pickingAccent)
                return;
            root.pickingAccent = false;
            root.section = "colores";
            root.show(root.screenName);
        }
    }

    function spamTest(perSecond: real, seconds: real) {
        maxStep = 0;
        spamLeft = Math.round(perSecond * seconds);
        spammer.interval = Math.round(1000 / perSecond);
        spammer.restart();
    }

    function describe(): string {
        return `configuracion=${open ? "on" : "off"} monitor=${screenName || "-"} enfocado=${focusedOutput()} seccion=${section} perfil=${barProfile} animando=${animating} saltoMax=${maxStep.toFixed(4)} spam=${spamLeft} aperturas=${opens} clicksAfuera=${outsideClicks} eligiendoAcento=${pickingAccent}`;
    }

    property Timer spammer: Timer {
        repeat: true
        onTriggered: {
            root.toggle(root.screenName);
            root.spamLeft -= 1;
            if (root.spamLeft > 0)
                return;
            stop();
            root.hide();
        }
    }

    Component.onCompleted: Debug.registrar(root)
}
