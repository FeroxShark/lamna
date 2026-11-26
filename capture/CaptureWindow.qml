import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.i18n
import qs.motion
import qs.theme
import qs.services as Services
import qs.ui

// La capa del selector de capturas en un monitor: el congelado de ese
// monitor, el oscurecido alrededor del realce y el marco del realce. El
// estado (realce, puntero, ventanas) vive en Captura; acá solo se dibuja y
// se le pasa el input en coordenadas globales.
//
// Mapeada desde el arranque, transparente, sin input ni foco de teclado
// hasta que el selector está activo (CLAUDE.md §8).
PanelWindow {
    id: root

    required property Capture captura

    readonly property bool on: captura.active
    // Un rect global en coordenadas de esta ventana, como vector4d del shader.
    function local(r: rect): vector4d {
        return Qt.vector4d(r.x - screen.x, r.y - screen.y, r.width, r.height);
    }

    // El nombre de la salida, aparte: leer `screen` dentro de `visible`
    // es un binding loop (la ventana renotifica `screen` al mapearse).
    readonly property string outputName: screen?.name ?? ""
    // Con un fullscreen en este monitor se desmapea hasta que el selector se
    // abre (Clients.fullscreenOn): mapeada bloquea el direct scanout del juego.
    visible: on || !Services.Clients.fullscreenOn(outputName)
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    // Fuera de ^shell-.*$ a propósito: la layerrule de vidrio le ponía blur, y
    // al desvanecerse se veía el escritorio desenfocado detrás del congelado.
    WlrLayershell.namespace: "captura-shell"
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
        // se ve entrar es el oscurecido. Al salir se va todo junto, rápido.
        opacity: root.captura.exitFade
        visible: root.captura.frozen

        Image {
            id: frozen

            anchors.fill: parent
            source: root.captura.frozen ? "file://" + root.captura.frozenPath(root.screen.name) : ""
            // En físicos: con escala != 1 el congelado no se ve borroso.
            sourceSize.width: Math.round(root.screen.width * root.screen.devicePixelRatio)
            sourceSize.height: Math.round(root.screen.height * root.screen.devicePixelRatio)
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

        // Oscurecido con los huecos redondeados (el realce que viaja y las
        // ventanas en crossfade) y su borde de luz, en un solo shader
        // (captura/shaders/scrim.frag): afuera Theme.scrim, adentro limpio.
        ShaderEffect {
            readonly property size itemSize: Qt.size(width, height)
            readonly property vector4d mover: root.local(root.captura.hole)
            readonly property vector4d hole0: root.local(root.captura.slots[0])
            readonly property vector4d hole1: root.local(root.captura.slots[1])
            readonly property vector4d hole2: root.local(root.captura.slots[2])
            readonly property vector4d lights: root.captura.lights
            readonly property real radius: root.captura.rounding
            readonly property real edgeSoft: Theme.focusWidth
            readonly property color scrim: Theme.scrim
            readonly property color edge: Theme.edgeTop

            anchors.fill: parent
            opacity: root.captura.dim
            fragmentShader: Qt.resolvedUrl("shaders/scrim.frag.qsb")
        }
    }

    // La pista, abajo al centro: solo al capturar (al leer texto o grabar el
    // clic derecho no es eso) y se va mientras se arrastra, para no tapar.
    Spring {
        id: hintFade
        token: Motion.snappy
        to: root.captura.purpose === "captura" && root.captura.active && !root.captura.dragging ? 1 : 0
        fade: true
    }
    Surface {
        id: hint

        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height - height - Theme.space.xxl
        width: hintText.implicitWidth + Theme.space.lg * 2
        height: Theme.hitTarget
        material: Theme.material.opaque
        radius: Theme.radius.md
        opacity: hintFade.value * root.captura.exitFade
        visible: opacity > 0

        Text {
            id: hintText

            anchors.centerIn: parent
            text: I18n.tr("right click: copy text")
            font: Theme.type.caption
            color: Theme.textMuted
            renderType: Theme.textRenderType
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
