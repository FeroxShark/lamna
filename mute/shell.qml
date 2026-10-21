import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.motion
import qs.theme
import qs.ui

// Previsualizador del overlay de micrófono muteado (maqueta, NO está en la
// píldora real). Dibuja el borde rojo en todas las pantallas y, en la
// principal, la gota que cuelga del borde de abajo de la píldora.
//
//     qs -p mute                       arranca ya muteado, variante a
//     MUTE_VARIANTE=b qs -p mute       a marco, b niebla, c señal
//     MUTE_ESCENA=1 qs -p mute         fondo de pantalla propio y una píldora de mentira
//                                      (para mirarlo sin el shell real; por defecto
//                                      la gota cuelga de la píldora de verdad)
//     qs -p mute ipc call mute toggle  on | off | toggle | variante a|b|c | status
//
// Variables: MUTE_VARIANTE (a), MUTE_ESCENA (0), MUTE_ON (1: arranca muteado),
// MUTE_PANTALLAS (todas; lista separada por comas), MUTE_FONDO (imagen de la
// escena). La pantalla principal es SHELL_MAIN_OUTPUT (HDMI-A-1).
//
// Una ventana por pantalla, sin input, en la capa overlay y con namespace
// `mute-borde-shell` (fuera de las reglas de blur: el borde es un velo, no
// un vidrio). Todo entra y sale con resortes (Motion.gentle el borde,
// Motion.bouncy la gota); los números de forma son propuestas de token.
ShellRoot {
    id: root

    readonly property var names: ["a", "b", "c"]
    property int variant: Math.max(0, names.indexOf((Quickshell.env("MUTE_VARIANTE") || "a").toLowerCase()))
    property bool muted: (Quickshell.env("MUTE_ON") || "1") !== "0"
    readonly property bool scene: (Quickshell.env("MUTE_ESCENA") || "0") === "1"
    readonly property string mainOutput: Quickshell.env("SHELL_MAIN_OUTPUT") || "HDMI-A-1"
    readonly property var only: (Quickshell.env("MUTE_PANTALLAS") || "").split(",").filter(s => s.length > 0)
    readonly property url wallpaper: "file://" + (Quickshell.env("MUTE_FONDO") || (Quickshell.env("HOME") + "/Pictures/Wallpapers/1408090.jpg"))

    // La pastilla de verdad: arriba, a Theme.space.xs del borde, 36 de alto.
    readonly property real pillTop: Theme.space.xs
    readonly property real pillH: 36
    readonly property real pillW: 176

    // El borde: gentle (overlays); sale más rápido que entra.
    Spring {
        id: edge
        token: root.muted ? Motion.gentle : Motion.gentleExit
        to: root.muted ? 1 : 0
        fade: true
    }
    // La gota cae con el único resorte rebotón y vuelve a la píldora liso.
    Spring {
        id: fall
        token: root.muted ? Motion.bouncy : Motion.smoothExit
        to: root.muted ? 1 : 0
        fade: true
        onSettled: if (root.muted && to === 1) onda.restart()
    }
    // El anillo: va de 0 a 1 una vez y se queda; se rearma al soltarse la gota.
    Spring {
        id: onda
        token: Motion.gentle
        to: 0
        fade: true
        function restart() {
            jump(0);
            to = 1;
        }
    }
    Connections {
        target: root
        function onMutedChanged() {
            if (!root.muted) {
                onda.to = 0;
                onda.jump(0);
            }
        }
    }

    function describe(): string {
        return `mute: ${muted ? "muteado" : "sin mute"}, variante ${names[variant]}`;
    }

    IpcHandler {
        target: "mute"

        function on(): string {
            root.muted = true;
            return root.describe();
        }
        function off(): string {
            root.muted = false;
            return root.describe();
        }
        function toggle(): string {
            root.muted = !root.muted;
            return root.describe();
        }
        function variante(v: string): string {
            const i = root.names.indexOf(v.toLowerCase());
            if (i < 0)
                return "variantes: a, b, c";
            root.variant = i;
            return root.describe();
        }
        function status(): string {
            return root.describe();
        }
    }

    Variants {
        model: Quickshell.screens.filter(s => root.only.length === 0 || root.only.indexOf(s.name) >= 0)

        PanelWindow {
            id: win

            required property var modelData
            readonly property bool main: modelData.name === root.mainOutput

            screen: modelData
            color: "transparent"
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            exclusionMode: ExclusionMode.Ignore
            // Sin región = sin input: el click pasa a lo que hay debajo.
            mask: Region {}
            WlrLayershell.namespace: "mute-borde-shell"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            Image {
                anchors.fill: parent
                visible: root.scene
                source: root.scene ? root.wallpaper : ""
                asynchronous: true
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(win.width, win.height)
            }

            Borde {
                anchors.fill: parent
                variant: root.variant
                amount: edge.value
            }

            // Píldora de mentira, solo en la escena.
            Surface {
                visible: root.scene && win.main
                x: Math.round((win.width - root.pillW) / 2)
                y: root.pillTop
                width: root.pillW
                height: root.pillH
                radius: height / 2
                material: Theme.material.regular
                outline: Theme.outline
                sheen: Theme.sheen
                Text {
                    anchors.centerIn: parent
                    text: "12:34  ·  mar 21 oct"
                    color: Theme.text
                    font: Theme.type.body
                    renderType: Theme.textRenderType
                }
            }

            Gota {
                visible: win.main
                x: Math.round((win.width - width) / 2)
                y: root.pillTop + root.pillH
                width: 240
                height: 200
                variant: root.variant
                progress: fall.value
                ripple: onda.value
            }
        }
    }
}
