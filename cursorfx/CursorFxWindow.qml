import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services as Services

// The cursor-effect layer between monitors for one screen
// (Services.CursorFx). Edge-to-edge overlay, no input (empty mask: the
// click passes through to what's below) and no exclusive zone. Own namespace
// `cursor-borde-shell`, outside `^shell-.*$`: it's a veil, not a glass, and
// has no blur. Two strips (EdgeEffect) per screen, so a quick crossing doesn't
// cut off the previous one. It's mapped while the effect is on (a mode other
// than Off and no gamer mode: there it doesn't get in the way of a fullscreen
// game), not per crossing; the strips hide themselves when they finish.
PanelWindow {
    id: root

    property int next: 0
    readonly property var slots: [a, b]

    // The output name, separately: reading `screen` inside `visible` is a binding loop (the window re-notifies `screen` when mapped).
    readonly property string outputName: screen?.name ?? ""
    // With a fullscreen on this screen, it doesn't show either (Clients.fullscreenOn).
    visible: Services.CursorFx.enabled && !Services.Clients.fullscreenOn(outputName)
    color: "transparent"
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    mask: Region {}
    WlrLayershell.namespace: "cursor-borde-shell"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    // A quick crossing on the same edge, near one that's still active, resets it
    // (two lights don't pile up until saturated); otherwise a free strip; if both
    // are active, the one that's more faded.
    function place(edge: int, along: real, echo: bool) {
        let slot = slots.find(s => s.busy && s.edgeIndex === edge && Math.abs(s.along - along) < s.stripLength);
        if (!slot)
            slot = slots.find(s => !s.busy);
        if (!slot)
            slot = a.fresh <= b.fresh ? a : b;
        slot.fire(edge, along, echo);
    }

    Connections {
        target: Services.CursorFx

        function onCrossed(enters: string, leaves: string, edge: int, along: real) {
            const mode = Services.Settings.cursorMode;
            if (root.screen.name === enters)
                root.place(edge, along - (edge < 2 ? root.screen.y : root.screen.x), false);
            else if (root.screen.name === leaves && (mode === "seam" || mode === "mixed"))
                root.place(edge ^ 1, along - (edge < 2 ? root.screen.y : root.screen.x), true);
        }
    }

    EdgeEffect {
        id: a

        areaWidth: root.width
        areaHeight: root.height
    }
    EdgeEffect {
        id: b

        areaWidth: root.width
        areaHeight: root.height
    }
}
