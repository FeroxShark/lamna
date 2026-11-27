// i18n: no
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.motion
import qs.theme

// Legibility test backdrop (SMOOTHNESS §6.1 and §11): puts one of the
// images from backdrops/ behind the shell without touching the real wallpaper.
//
//     ./run.sh ipc call debug backdrop light | dark | saturated | off
//
// It is its own layer on the `background` layer (namespace `shell-fondo`), so
// it sits below every shell layer and Hyprland's blur takes it as what is
// behind the glass. It receives no input.
//
// The first time it runs backdrops/generate.py --if-missing in a separate
// process: the PNGs are not versioned and are generated only when missing.
//
// It is a debug tool: the window is mapped when turned on and unmapped once it
// has finished fading out.
Scope {
    id: root

    required property ShellScreen screen
    readonly property list<string> names: ["light", "dark", "saturated"]
    // "" = off.
    property string current: ""
    // The one on screen: the previous one stays visible while it fades out.
    property string _shown: ""
    // The PNGs have already been checked to exist.
    property bool _ready: false
    // The image finished loading: only then does it come in, so it does not pop
    // up halfway through the fade.
    property bool _loaded: false

    function set(name: string): string {
        // lang-check: legacy-start
        name = ({ claro: "light", oscuro: "dark", saturado: "saturated" })[name] ?? name;
        // lang-check: legacy-end
        if (name === "off")
            current = "";
        else if (names.indexOf(name) >= 0)
            current = name;
        else
            return `backdrops: ${names.join(", ")} or off`;
        if (current !== "" && _ready)
            _shown = current;
        else if (current !== "")
            generator.running = true;
        return describe();
    }

    function describe(): string {
        return `backdrop=${current || "off"}${generator.running ? " (generating the PNGs)" : ""}`;
    }

    function _path(name: string): string {
        // generate.py still writes the files under the old names.
        const file = ({ light: "claro", dark: "oscuro", saturated: "saturado" })[name]; // lang-check: no
        return Quickshell.shellPath(`backdrops/${file}.png`);
    }

    Spring {
        id: reveal
        objectName: "backdrop"
        token: root.current !== "" ? Motion.gentle : Motion.gentleExit
        to: root.current !== "" && root._loaded ? 1 : 0
        fade: true
    }

    Process {
        id: generator

        command: ["python3", Quickshell.shellPath("backdrops/generate.py"), "--if-missing"]
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim() !== "")
                    console.warn("backdrops/generate.py:", text.trim());
            }
        }
        onExited: code => {
            if (code !== 0) {
                console.warn(`backdrops/generate.py exited with code ${code}`);
                return;
            }
            root._ready = true;
            if (root.current !== "")
                root._shown = root.current;
        }
    }

    LazyLoader {
        active: root.current !== "" || reveal.running || reveal.value !== 0

        PanelWindow {
            screen: root.screen
            color: "transparent"
            mask: Region {}
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "shell-fondo"
            WlrLayershell.layer: WlrLayer.Background
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            Image {
                id: image

                anchors.fill: parent
                source: root._shown !== "" ? root._path(root._shown) : ""
                sourceSize.width: root.screen.width
                sourceSize.height: root.screen.height
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                smooth: false
                opacity: reveal.value

                onStatusChanged: root._loaded = status === Image.Ready
                Component.onDestruction: root._loaded = false
            }
        }
    }
}
