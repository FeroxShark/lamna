import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.motion
import qs.theme
import qs.services as Services

// A screen's red frame while the microphone is muted (Services.MicMute).
// Edge-to-edge overlay, no input (empty mask: the click passes through to
// what's below), mapped from startup: closed is transparent. Own namespace
// `mute-borde-shell`, outside the blur rules: it's a veil, not a glass. It
// enters with `gentle`, calms to its rest level and leaves faster; no loops.
// The drop lives in the pill's window (bar/BarA).
PanelWindow {
    id: root

    // The output name, separately: reading `screen` inside `visible` is a binding loop (the window re-notifies `screen` when mapped).
    readonly property string outputName: screen?.name ?? ""
    // With a fullscreen on this screen it unmaps (Clients.fullscreenOn), unless there's a frame to show: the mute is a notice that matters.
    visible: !Services.Clients.fullscreenOn(outputName) || Services.MicMute.muted || edge.value > 0
    color: "transparent"
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    mask: Region {}
    WlrLayershell.namespace: "mute-borde-shell"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    // When muting, the frame appears whole and, after `Motion.muteHold`, calms to its rest level: no loops (zero cost at rest), but it doesn't stay static or loud.
    property bool calm: false
    Connections {
        target: Services.MicMute
        function onMutedChanged() {
            root.calm = false;
            if (Services.MicMute.muted)
                hold.restart();
            else
                hold.stop();
        }
    }
    Component.onCompleted: if (Services.MicMute.muted) hold.start()
    Timer {
        id: hold
        interval: Motion.muteHold
        onTriggered: root.calm = true
    }

    Spring {
        id: edge
        token: !Services.MicMute.muted ? Motion.gentleExit : root.calm ? Motion.muteSettle : Motion.gentle
        to: !Services.MicMute.muted ? 0 : root.calm ? Theme.muteFrameRest : 1
        fade: true
    }

    EdgeFrame {
        anchors.fill: parent
        amount: edge.value
    }
}
