// i18n: no
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.motion
import qs.theme
import qs.ui

// Escena chica para probar Surface, Pressable y Popup. Solo existe si el
// shell arranca con SHELL_DEMO=1 (ver run.sh).
//
//     ./run.sh ipc call demo toggle       abre o cierra el popup
//     ./run.sh ipc call demo spam 20 3    20 cambios por segundo durante 3 s
//     ./run.sh ipc call demo status
//
// `status` trae el salto más grande de progreso entre dos frames desde el
// último toggle o spam: si una interrupción hiciera saltar la animación, se
// vería ahí. Los frames perdidos se leen con `debug stats`.
Scope {
    id: root

    required property ShellScreen screen

    property int spamLeft: 0
    property real maxStep: 0
    property real lastProgress: 0

    // Para el checklist de §11 (ver Debug.spamTargets).
    readonly property string spamName: "demo"
    readonly property bool spamQuiet: !popup.open && !popup.animating

    Component.onCompleted: Debug.register(root)
    Component.onDestruction: Debug.unregister(root)

    function spamTest(perSecond: real, seconds: real) {
        maxStep = 0;
        spamLeft = Math.round(perSecond * seconds);
        spammer.interval = Math.round(1000 / perSecond);
        spammer.restart();
    }

    function describe(): string {
        return `open=${popup.open} progress=${popup.progress.toFixed(3)} animando=${popup.animating} saltoMax=${maxStep.toFixed(4)} spam=${spamLeft}`;
    }

    IpcHandler {
        target: "demo"

        function toggle(): string {
            root.maxStep = 0;
            Debug.measure("demo.toggle", () => popup.toggle());
            return root.describe();
        }
        function spam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "uso: spam <cambios por segundo> <segundos>";
            root.spamTest(perSecond, seconds);
            return root.describe();
        }
        function status(): string {
            return root.describe();
        }
    }

    Timer {
        id: spammer

        repeat: true
        onTriggered: Debug.measure("demo.spam", () => {
            popup.toggle();
            root.spamLeft -= 1;
            if (root.spamLeft > 0)
                return;
            stop();
            popup.open = false;
        })
    }

    FrameAnimation {
        running: popup.animating
        onTriggered: {
            root.maxStep = Math.max(root.maxStep, Math.abs(popup.progress - root.lastProgress));
            root.lastProgress = popup.progress;
        }
    }

    PanelWindow {
        screen: root.screen
        color: "transparent"
        // Solo la barra y el popup abierto reciben input: el resto de la
        // ventana deja pasar los clicks.
        mask: Region {
            item: bar
            regions: [popup.region]
        }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "shell-demo"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

        anchors.top: true
        margins.top: Theme.space.xxl
        implicitWidth: Theme.space.xxl * 14
        implicitHeight: Theme.space.xxl * 8

        Surface {
            id: bar

            x: Math.round((parent.width - width) / 2)
            y: Theme.shadowMargin
            width: row.width + Theme.space.sm * 2
            height: row.height + Theme.space.sm * 2
            radius: Theme.radius.lg

            Row {
                id: row

                x: Theme.space.sm
                y: Theme.space.sm
                spacing: Theme.space.xs

                Pressable {
                    id: opener

                    radius: Theme.innerRadius(bar.radius, Theme.space.sm)
                    padding: Theme.space.md
                    onClicked: popup.toggle()

                    Label {
                        anchors.centerIn: parent
                        text: "Popup"
                    }
                }
                Pressable {
                    radius: Theme.innerRadius(bar.radius, Theme.space.sm)
                    padding: Theme.space.md
                    onClicked: Motion.speedScale = Motion.speedScale === 1 ? Motion.slowScale : 1

                    Label {
                        anchors.centerIn: parent
                        text: "Cámara lenta"
                    }
                }
            }
        }

        Popup {
            id: popup

            origin: opener

            Column {
                spacing: Theme.space.sm

                Label {
                    text: "Nace del botón y vuelve a él"
                    font: Theme.type.title
                }
                Label {
                    text: "Se puede cerrar a mitad de camino."
                    color: Theme.textMuted
                }
                Pressable {
                    radius: Theme.innerRadius(popup.radius, popup.padding)
                    onClicked: popup.open = false

                    Label {
                        anchors.centerIn: parent
                        text: "Cerrar"
                    }
                }
            }
        }
    }

    component Label: Text {
        font: Theme.type.body
        color: Theme.text
        renderType: Theme.textRenderType
    }
}
