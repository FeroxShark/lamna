import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.motion
import qs.theme
import qs.services as Services

// The veil before the screen turns off (Services.Idle, with "Dim before
// turning off"): darkens the screen one minute early and goes away at the first
// input. Edge-to-edge overlay, no input (empty mask: the click passes through
// to what's below), mapped from startup and transparent while there's no veil.
// Own namespace `atenuar-shell`, outside the blur rules: it's a veil, not a
// glass. It enters slowly (`Motion.dimIn`) and leaves with `snappyExit`. It only
// exists where the shell turns the screen off (the laptop).
PanelWindow {
    id: root

    // The output name, separately: reading `screen` inside `visible` is a binding loop (the window re-notifies `screen` when mapped).
    readonly property string outputName: screen?.name ?? ""
    // With a fullscreen on this screen it unmaps (doesn't cut a game's direct scanout), unless there's a veil.
    visible: !Services.Clients.fullscreenOn(outputName) || veil.value > 0
    color: "transparent"
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    mask: Region {}
    WlrLayershell.namespace: "atenuar-shell"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Spring {
        id: veil
        token: Services.Idle.dimmed ? Motion.dimIn : Motion.snappyExit
        to: Services.Idle.dimmed ? 1 : 0
        fade: true
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.scrim
        opacity: veil.value
        visible: veil.value > 0
    }
}
