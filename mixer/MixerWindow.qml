import QtQuick
import Quickshell
import qs.i18n
import qs.theme
import qs.ui
import qs.services as Services

// La ventana del mixer: una ventana normal (toplevel xdg, no una capa), así
// se queda abierta hasta que Ferox la cierre (pedido 2026-10-07). La clase
// es `shell-mixer` (el `//@ pragma AppId` de shell.qml: Quickshell no tiene
// app id por ventana; la comparte con la ventana Discos, discos/) y el título
// "Mezclador". El monitor (DP-1), el flotar, el centrado y el radio los pone
// una window rule de Hyprland en los dotfiles de Ferox; sin la regla abre
// flotante (mínimo = máximo) en el monitor enfocado.
//
// Cierra con Esc (enfocada), con el cierre de ventana del compositor
// (Super+Q) o por IPC (`close`, o `toggle` estando enfocada). Nada de click
// afuera ni perder el foco. La entrada y la salida las anima Hyprland (popin
// de `windows` / `windowsOut`): un resorte propio adentro duplicaría el
// movimiento. El contenido está instanciado desde el arranque (oculto);
// abrir es mapear la ventana.
FloatingWindow {
    id: win

    title: I18n.tr("Mixer")
    color: "transparent"
    visible: false
    implicitWidth: panel.width
    implicitHeight: panel.height
    minimumSize: Qt.size(panel.width, panel.height)
    maximumSize: Qt.size(panel.width, panel.height)

    // Sin binding a `visible`: el compositor también la cierra (Super+Q), y
    // eso tiene que llegar a Mixer.open.
    Connections {
        target: Mixer

        function onOpenChanged() {
            win.visible = Mixer.open;
        }
        // Ya abierta: se enfoca en vez de duplicarse. Por título y pid: la
        // ventana Discos (discos/) es del mismo proceso.
        function onFocusedChanged() {
            if (Mixer.focused)
                Services.Ventanas.track();
        }
        function onFocusRequested() {
            Services.Ventanas.focusOwn(win.title);
        }
    }
    Binding {
        target: Mixer
        property: "focused"
        value: win.visible && panel.Window.active
    }
    onVisibleChanged: {
        if (visible)
            panel.forceActiveFocus();
        else
            Mixer.hide();
    }

    Surface {
        id: panel

        width: content.width + content.pad * 2
        height: content.height + content.pad * 2
        // Sin sombra propia (la ventana es justo el vidrio; la sombra y el
        // blur los pone Hyprland) y el radio igual al `rounding` de la regla.
        elevated: false
        focus: true
        material: Theme.material.thick
        radius: Theme.radius.lg

        Keys.onEscapePressed: Mixer.hide()

        MixerPanel {
            id: content
            x: pad
            y: pad
            radius: panel.radius
        }
    }
}
