import QtQuick
Item { property bool running; property var command; property var stdout; property var stderr; signal exited(int code) }
