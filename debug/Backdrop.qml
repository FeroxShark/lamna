// i18n: no
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.motion
import qs.theme

// Fondo de prueba de legibilidad (SMOOTHNESS §6.1 y §11): pone uno de los
// fondos de fondos/ detrás del shell sin tocar el fondo de pantalla real.
//
//     ./run.sh ipc call debug backdrop light | dark | saturated | off
//
// Es una capa propia en el layer `background` (namespace `shell-fondo`), así
// que queda debajo de todas las capas del shell y el blur de Hyprland la toma
// como lo que hay detrás del vidrio. No recibe input.
//
// La primera vez corre fondos/generar.py --si-faltan en un proceso aparte:
// los PNG no se versionan y se generan solo si no están.
//
// Es una herramienta de debug: la ventana se mapea al prenderla y se desmapea
// al terminar de apagarse.
Scope {
    id: root

    required property ShellScreen screen
    readonly property list<string> names: ["light", "dark", "saturated"]
    // "" = apagado.
    property string current: ""
    // El que se ve: sigue mostrándose el anterior mientras se apaga.
    property string _shown: ""
    // Ya se comprobó que los PNG existen.
    property bool _ready: false
    // La imagen terminó de cargar: recién ahí entra, para que no aparezca de
    // golpe a mitad del fade.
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
        objectName: "fondo"
        token: root.current !== "" ? Motion.gentle : Motion.gentleExit
        to: root.current !== "" && root._loaded ? 1 : 0
        fade: true
    }

    Process {
        id: generator

        command: ["python3", Quickshell.shellPath("backdrops/generate.py"), "--si-faltan"]
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim() !== "")
                    console.warn("backdrops/generate.py:", text.trim());
            }
        }
        onExited: code => {
            if (code !== 0) {
                console.warn(`backdrops/generate.py terminó con código ${code}`);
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
