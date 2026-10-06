import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.motion
import qs.theme

// La capa del selector de capturas en un monitor: el congelado de ese
// monitor, el oscurecido alrededor del realce y el marco del realce. El
// estado (realce, puntero, ventanas) vive en Captura; acá solo se dibuja y
// se le pasa el input en coordenadas globales.
//
// Mapeada desde el arranque, transparente, sin input ni foco de teclado
// hasta que el selector está activo (CLAUDE.md §8).
PanelWindow {
    id: root

    required property Captura captura

    readonly property bool on: captura.active
    // El realce en coordenadas de esta ventana.
    readonly property rect hole: Qt.rect(captura.hole.x - screen.x, captura.hole.y - screen.y, captura.hole.width, captura.hole.height)

    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "shell-captura"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: on ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    mask: Region {
        item: root.on ? area : null
    }

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    Item {
        id: stage

        anchors.fill: parent
        // El congelado es idéntico a lo que hay debajo: entra sin fade, lo que
        // se ve entrar es el oscurecido. Al salir se va todo junto, más rápido.
        opacity: root.captura.state === "closing" ? root.captura.dim : 1
        visible: root.captura.frozen

        Image {
            id: frozen

            anchors.fill: parent
            source: root.captura.frozen ? "file://" + root.captura.frozenPath(root.screen.name) : ""
            sourceSize.width: root.screen.width
            sourceSize.height: root.screen.height
            asynchronous: true
            cache: false
            smooth: false
            onStatusChanged: {
                if (status === Image.Ready)
                    root.captura.imageReady(true);
                else if (status === Image.Error)
                    root.captura.imageReady(false);
            }
        }

        // Oscurecido con el hueco redondeado del realce, en un solo shader
        // (captura/shaders/scrim.frag): afuera Theme.scrim, adentro limpio.
        ShaderEffect {
            readonly property size itemSize: Qt.size(width, height)
            readonly property vector4d hole: Qt.vector4d(root.hole.x, root.hole.y, root.hole.width, root.hole.height)
            readonly property real radius: root.captura.holeRadius
            readonly property color scrim: Theme.scrim

            anchors.fill: parent
            opacity: root.captura.dim
            fragmentShader: Qt.resolvedUrl("shaders/scrim.frag.qsb")
        }
    }

    MouseArea {
        id: area

        anchors.fill: parent
        enabled: root.on
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.CrossCursor
        focus: true

        onPositionChanged: mouse => {
            root.captura.hovers += 1;
            root.captura.pointerMoved(mouse.x + root.screen.x, mouse.y + root.screen.y);
        }
        onPressed: mouse => root.captura.pointerPressed(mouse.x + root.screen.x, mouse.y + root.screen.y, mouse.button)
        onReleased: mouse => root.captura.pointerReleased(mouse.x + root.screen.x, mouse.y + root.screen.y, mouse.button)
        Keys.onEscapePressed: root.captura.cancel()
    }
}
