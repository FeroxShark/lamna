import QtQuick
import Quickshell
import qs.i18n
import qs.theme
import qs.ui
import qs.services as Services

// The Disks window: a normal window (xdg toplevel, not a layer) like the
// mixer's, titled "Disks". Its class is `shell-mixer`, the same as the
// mixer's (the `//@ pragma AppId` of shell.qml: Quickshell has no app id per
// window), so it gets the same Hyprland window rule from Ferox's dotfiles:
// floating, centered, on DP-1, with the radius of Theme.radius.lg. Without the
// rule it opens floating (min = max) on the focused monitor.
//
// Closes with Esc (when focused), with the compositor's window close
// (Super+Q), or by IPC. Hyprland animates the entry and exit. The content is
// instantiated from startup (hidden) and this PC's disks are already read:
// opening just maps the window.
//
// The height is set on open, depending on how many disks there are (between
// Disks.listMin and Disks.listMax), and does not change while the window is in
// view: a pendrive plugged in later comes in at the top and, if there is no
// room, the list is scrolled with the wheel. A window that resizes on its own
// jumps.
FloatingWindow {
    id: win

    property real listH: Disks.listMin

    function fit() {
        const need = Math.max(Disks.listHeight(Services.Disks.local), Disks.listHeight(Services.Disks.remote));
        listH = Math.max(Disks.listMin, Math.min(Disks.listMax, need));
    }

    title: I18n.tr("Disks")
    color: "transparent"
    visible: false
    implicitWidth: panel.width
    implicitHeight: panel.height
    minimumSize: Qt.size(panel.width, panel.height)
    maximumSize: Qt.size(panel.width, panel.height)

    // No binding to `visible`: the compositor also closes it (Super+Q), and that
    // has to reach Disks.open.
    Connections {
        target: Disks

        function onOpenChanged() {
            if (Disks.open)
                win.fit();
            win.visible = Disks.open;
        }
        // Already open: it gets focused instead of duplicated.
        function onFocusedChanged() {
            if (!Disks.focused)
                return;
            Services.Windows.track();
            // Looking at it again rereads the server, without waiting for the cycle.
            Services.Disks.pollRemote();
        }
        function onFocusRequested() {
            Services.Windows.focusOwn(win.title);
        }
    }
    Binding {
        target: Disks
        property: "focused"
        value: win.visible && panel.Window.active
    }
    // The server is reread on its own only while the window is in view: closed,
    // or on a workspace not being shown, nothing runs.
    Binding {
        target: Services.Disks
        property: "watching"
        value: win.visible && Services.Windows.ownOnScreen(win.title)
    }
    onVisibleChanged: {
        if (visible)
            panel.forceActiveFocus();
        else
            Disks.hide();
    }

    Surface {
        id: panel

        width: content.width + content.pad * 2
        height: content.height + content.pad * 2
        // No shadow of its own (the window is just the glass; Hyprland adds the
        // shadow and blur) and the radius equal to the rule's `rounding`.
        elevated: false
        focus: true
        material: Theme.material.thick
        radius: Theme.radius.lg

        Keys.onEscapePressed: Disks.hide()

        DisksPanel {
            id: content
            x: pad
            y: pad
            radius: panel.radius
            listH: win.listH
            animated: win.visible
        }
    }
}
