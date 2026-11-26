pragma Singleton
import QtQml
QtObject {
    property bool enabled: true
    property string dir: "/tmp/fp/cfg/"
    property var drawn: ({})
    signal applied(string path, string salida)
    function pathOf(output): string { return "/tmp/fp/video.mp4"; }
    function isVideo(path): bool { return path.endsWith(".mp4"); }
}
