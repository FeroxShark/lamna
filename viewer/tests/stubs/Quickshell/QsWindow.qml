pragma Singleton
import QtQuick
// Imitates the QsWindow attached object: outside a Quickshell window there is no window.
QtObject { readonly property var window: null }
