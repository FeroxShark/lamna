pragma Singleton
import QtQuick
// Imita el adjunto QsWindow: fuera de una ventana de Quickshell no hay ventana.
QtObject { readonly property var window: null }
