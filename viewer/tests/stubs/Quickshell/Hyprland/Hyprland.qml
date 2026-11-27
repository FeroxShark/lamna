pragma Singleton
import QtQuick
// Imitates Quickshell.Hyprland for glass/ (Glass, VisibleWindows): no monitors or windows.
QtObject {
    readonly property QtObject monitors: QtObject { readonly property var values: [] }
    readonly property QtObject toplevels: QtObject { readonly property var values: [] }
    signal rawEvent(var event)
    function refreshToplevels() {}
    function dispatch(d) {}
}
