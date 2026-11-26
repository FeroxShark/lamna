import QtQuick
import Quickshell
import Quickshell.Io
import qs.i18n
import qs.motion
import qs.theme

// Una ranura de la escena: carga un archivo (foto o video) y se funde hacia
// adentro cuando ya está lista. La escena alterna dos para que el cambio de
// archivo sea un crossfade y nunca un salto.
Item {
    id: slot

    property string path: ""
    // Es la que se pidió (la última); `shown` la maneja la escena.
    property bool wanted: false
    property bool shown: false

    // Se fija a mano en onPathChanged, antes que `source`: un binding podría
    // actualizarse después del handler y cargar el tipo anterior.
    property string kind: ""
    // La URL que se carga: la del archivo, o la del PNG convertido.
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

    // Fuera de escena y ya invisible: se descarga (libera el decodificador).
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
        sourceComponent: slot.isVideo ? videoC : fotoC
    }

    Component {
        id: fotoC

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
