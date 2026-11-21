pragma Singleton
import QtQuick
// Imita Quickshell.Hyprland para vidrio/ (Vidrio, Visibles): sin monitores ni ventanas.
QtObject {
    readonly property QtObject monitors: QtObject { readonly property var values: [] }
    readonly property QtObject toplevels: QtObject { readonly property var values: [] }
    signal rawEvent(var event)
    function refreshToplevels() {}
    function dispatch(d) {}
}
