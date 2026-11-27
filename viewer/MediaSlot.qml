import QtQuick
import Quickshell
import Quickshell.Io
import qs.i18n
import qs.motion
import qs.theme

// A slot of the scene: loads a file (photo or video) and fades in once it is
// ready. The scene alternates two so that changing files is a crossfade and
// never a jump.
Item {
    id: slot

    property string path: ""
    // It is the requested one (the latest); `shown` is handled by the scene.
    property bool wanted: false
    property bool shown: false

    // Set by hand in onPathChanged, before `source`: a binding could update
    // after the handler and load the previous type.
    property string kind: ""
    // The URL being loaded: the file's, or the converted PNG's.
    property url source: ""
    readonly property var viewer: loader.item
    readonly property bool isVideo: kind === "video"
    readonly property bool failed: _convertFailed || (viewer !== null && viewer.failed)
    readonly property bool ready: path !== "" && (failed || (viewer !== null && viewer.ready))
    property bool _convertFailed: false

    opacity: fade.value
    visible: opacity > 0

    onPathChanged: {
        kind = Viewer.kindOf(path);
        source = "";
        _convertFailed = false;
        if (path === "")
            return;
        if (kind === "convert") {
            convert.running = false;
            convert.command = [Quickshell.shellPath("viewer-convert"), path];
            convert.running = true;
        } else {
            source = Viewer.fileUrl(path);
        }
    }

    // Off scene and already invisible: unloaded (frees the decoder).
    onOpacityChanged: {
        if (!shown && !wanted && opacity < 0.01 && path !== "")
            path = "";
    }

    Spring {
        id: fade
        token: slot.shown ? Motion.smooth : Motion.smoothExit
        to: slot.shown ? 1 : 0
        fade: true
    }

    Process {
        id: convert

        stdout: StdioCollector {
            onStreamFinished: {
                const out = text.trim();
                if (out !== "")
                    slot.source = Viewer.fileUrl(out);
            }
        }
        onExited: code => {
            if (code !== 0)
                slot._convertFailed = true;
        }
    }

    Loader {
        id: loader

        anchors.fill: parent
        active: slot.source != ""
        sourceComponent: slot.isVideo ? videoC : photoC
    }

    Component {
        id: photoC

        Photo {
            source: slot.source
            animated: slot.kind === "animated"
        }
    }
    Component {
        id: videoC

        Vid {
            source: slot.source
            active: slot.wanted
        }
    }

    Column {
        anchors.centerIn: parent
        visible: slot.failed
        spacing: Theme.space.sm

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: I18n.tr("Failed to open")
            font: Theme.type.title
            color: Theme.text
            renderType: Theme.textRenderType
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Viewer.baseName(slot.path)
            font: Theme.type.body
            color: Theme.textMuted
            renderType: Theme.textRenderType
        }
    }
}
