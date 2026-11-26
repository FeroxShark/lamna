import QtQuick
import Quickshell
import qs.i18n
import qs.theme
import qs.ui
import qs.services as Services

// The mixer window: a normal window (xdg toplevel, not a layer), so it stays
// open until Ferox closes it (request 2026-10-07). The class is `shell-mixer`
// (the `//@ pragma AppId` of shell.qml: Quickshell has no app id per window;
// it shares it with the Disks window, discos/) and the title "Mixer". The
// monitor (DP-1), floating, centering and radius are set by a Hyprland window
// rule in Ferox's dotfiles; without the rule it opens floating (minimum =
// maximum) on the focused monitor.
//
// Closes with Esc (when focused), with the compositor's window close (Super+Q)
// or via IPC (`close`, or `toggle` while focused). No click-outside or losing
// focus. Hyprland animates the entry and the exit (popin of `windows` /
// `windowsOut`): a spring of our own inside would double the motion. The
// content is instantiated from startup (hidden); opening maps the window.
FloatingWindow {
    id: win

    title: I18n.tr("Mixer")
    color: "transparent"
    visible: false
    implicitWidth: panel.width
    implicitHeight: panel.height
    minimumSize: Qt.size(panel.width, panel.height)
    maximumSize: Qt.size(panel.width, panel.height)

    // No binding to `visible`: the compositor also closes it (Super+Q), and
    // that has to reach Mixer.open.
    Connections {
        target: Mixer

        function onOpenChanged() {
            win.visible = Mixer.open;
        }
        // Already open: it gets focused instead of duplicated. By title and
        // pid: the Disks window (discos/) is from the same process.
        function onFocusedChanged() {
            if (Mixer.focused)
                Services.Windows.track();
        }
        function onFocusRequested() {
            Services.Windows.focusOwn(win.title);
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
        // No own shadow (the window is just the glass; Hyprland sets the shadow
        // and the blur) and the radius equal to the rule's `rounding`.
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
