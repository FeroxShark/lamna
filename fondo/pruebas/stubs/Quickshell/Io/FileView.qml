import QtQml
import Quickshell
QtObject {
    property string path
    property bool watchChanges
    property bool printErrors
    signal loaded()
    signal fileChanged()
    signal loadFailed(var error)
    function text(): string { return ""; }
    function reload() {
        if (path === "")
            return;
        if (Fake.files[path])
            loaded();
        else
            loadFailed(1);
    }
}
