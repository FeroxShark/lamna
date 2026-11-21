pragma Singleton
import QtQuick
QtObject {
    property int processId: 1
    readonly property var screens: []
    function env(n) { return ""; }
    function shellPath(p) { return "/x/" + p; }
    function execDetached(a) {}
    function iconPath(n) { return ""; }
}
