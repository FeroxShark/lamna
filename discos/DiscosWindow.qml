import QtQuick
import Quickshell
import qs.i18n
import qs.theme
import qs.ui
import qs.services as Services

// La ventana Discos: una ventana normal (toplevel xdg, no una capa) como la
// del mezclador, con título "Discos". La clase es `shell-mixer`, la misma
// del mezclador (el `//@ pragma AppId` de shell.qml: Quickshell no tiene app
// id por ventana), así que recibe la misma window rule de Hyprland de los
// dotfiles de Ferox: flota, centrada, en DP-1, con el radio de
// Theme.radius.lg. Sin la regla abre flotante (mínimo = máximo) en el
// monitor enfocado.
//
// Cierra con Esc (enfocada), con el cierre de ventana del compositor
// (Super+Q) o por IPC. La entrada y la salida las anima Hyprland. El
// contenido está instanciado desde el arranque (oculto) y los discos de esta
// PC ya están leídos: abrir es mapear la ventana.
//
// El alto se fija al abrir, según cuántos discos hay (entre Discos.listMin y
// Discos.listMax), y no cambia con la ventana a la vista: un pendrive que se
// enchufa después entra arriba y, si no hay lugar, la lista se recorre con
// la rueda. Una ventana que cambia de tamaño sola salta.
FloatingWindow {
    id: win

    property real listH: Discos.listMin

    function fit() {
        const need = Math.max(Discos.listHeight(Services.Discos.local), Discos.listHeight(Services.Discos.remote));
        listH = Math.max(Discos.listMin, Math.min(Discos.listMax, need));
    }

    title: I18n.tr("Disks")
    color: "transparent"
    visible: false
    implicitWidth: panel.width
    implicitHeight: panel.height
    minimumSize: Qt.size(panel.width, panel.height)
    maximumSize: Qt.size(panel.width, panel.height)

    // Sin binding a `visible`: el compositor también la cierra (Super+Q), y
    // eso tiene que llegar a Discos.open.
    Connections {
        target: Discos

        function onOpenChanged() {
            if (Discos.open)
                win.fit();
            win.visible = Discos.open;
        }
        // Ya abierta: se enfoca en vez de duplicarse.
        function onFocusedChanged() {
            if (!Discos.focused)
                return;
            Services.Ventanas.track();
            // Volver a mirarla relee el servidor, sin esperar al ciclo.
            Services.Discos.pollRemote();
        }
        function onFocusRequested() {
            Services.Ventanas.focusOwn(win.title);
        }
    }
    Binding {
        target: Discos
        property: "focused"
        value: win.visible && panel.Window.active
    }
    // El servidor se relee solo nada más que con la ventana a la vista:
    // cerrada, o en un workspace que no se está mostrando, no corre nada.
    Binding {
        target: Services.Discos
        property: "watching"
        value: win.visible && Services.Ventanas.ownOnScreen(win.title)
    }
    onVisibleChanged: {
        if (visible)
            panel.forceActiveFocus();
        else
            Discos.hide();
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

        Keys.onEscapePressed: Discos.hide()

        DiscosPanel {
            id: content
            x: pad
            y: pad
            radius: panel.radius
            listH: win.listH
            animated: win.visible
        }
    }
}
