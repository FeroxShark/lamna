import QtQuick
Item { property bool running; property var command; property var stdout; signal exited(int code) }
