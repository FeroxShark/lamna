import QtQuick
Item { property string path; property bool printErrors; property bool watchChanges; property var adapter; signal loaded(); signal fileChanged(); signal loadFailed(var error); signal saved(); signal saveFailed(var error); signal adapterUpdated(); function text() { return "" } function setText(t) {} function reload() {} }
