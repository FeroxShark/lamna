import QtQuick
import Quickshell.Io
import qs.motion
import qs.theme
import qs.ui

// Todo lo que hay dentro de la ventana: las dos ranuras (crossfade), el mouse,
// la rueda, el teclado y los controles flotantes.
FocusScope {
    id: root

    property bool fullscreen: false

    signal toggleFullscreen()
    signal closeRequested()

    // Ranura que se pidió (la última) y su visor.
    property int wantedIdx: 0
    readonly property var wantedSlot: wantedIdx === 0 ? slotA : slotB
    readonly property var viewer: wantedSlot.viewer
    readonly property bool onVideo: wantedSlot.isVideo && viewer !== null
    readonly property bool onPhoto: !wantedSlot.isVideo && viewer !== null && viewer.zoomAt !== undefined

    // Controles a la vista.
    property bool hot: true
    readonly property bool cursorHidden: !hot && !controls.hovered

    function poke() {
        hot = true;
        hideTimer.restart();
    }
    function show(p: string) {
        if (p === "" || wantedSlot.path === p)
            return;
        if (wantedSlot.path === "") {
            wantedSlot.path = p;
            return;
        }
        const next = wantedIdx === 0 ? slotB : slotA;
        next.path = p;
        wantedIdx = 1 - wantedIdx;
    }
    function go(delta: int) {
        Visor.go(delta);
        poke();
    }

    Connections {
        target: Visor

        function onPathChanged() {
            root.show(Visor.path);
        }
    }
    Component.onCompleted: {
        show(Visor.path);
        hideTimer.start();
    }

    Timer {
        id: hideTimer

        interval: Motion.visorHoldMs
        onTriggered: {
            if (controls.hovered || controls.busy || drag.pressed)
                restart();
            else
                root.hot = false;
        }
    }

    WheelNotches {
        id: notches
    }

    // Los mismos gestos por IPC (`qs -p visor/ --pid PID ipc call visor ...`):
    // sirven para probar sin teclado ni mouse reales.
    IpcHandler {
        target: "visor"

        function siguiente(): void {
            root.go(1);
        }
        function anterior(): void {
            root.go(-1);
        }
        function play(): void {
            if (root.onVideo)
                root.viewer.togglePlay();
            root.poke();
        }
        function buscar(ms: int): void {
            if (root.onVideo)
                root.viewer.seekBy(ms);
            root.poke();
        }
        function pantalla(): void {
            root.toggleFullscreen();
        }
        function controles(): void {
            root.poke();
        }
        function zoom(factor: real): void {
            if (root.onPhoto)
                root.viewer.zoomCenter(factor);
        }
        function estado(): string {
            const v = root.onVideo ? ` pos=${root.viewer.position} dur=${root.viewer.duration} reproduciendo=${root.viewer.playing}` : "";
            const z = root.onPhoto ? ` zoom=${root.viewer.zoom.toFixed(2)}` : "";
            return `${Visor.index + 1}/${Visor.total} ${Visor.name} pantalla=${root.fullscreen}${v}${z}`;
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.surface
    }

    MediaSlot {
        id: slotA

        anchors.fill: parent
        wanted: root.wantedIdx === 0
        shown: root.wantedIdx === 0 ? ready : (path !== "" && !slotB.ready)
    }
    MediaSlot {
        id: slotB

        anchors.fill: parent
        wanted: root.wantedIdx === 1
        shown: root.wantedIdx === 1 ? ready : (path !== "" && !slotA.ready)
    }

    // El de al lado ya decodificado: la rueda no espera al disco.
    Repeater {
        model: [Visor.files[Visor.index - 1] ?? "", Visor.files[Visor.index + 1] ?? ""]

        Image {
            required property string modelData

            width: 1
            height: 1
            visible: false
            source: Visor.kindOf(modelData) === "photo" ? Visor.fileUrl(modelData) : ""
            asynchronous: true
            autoTransform: true
            cache: true
        }
    }

    // Mouse: mover muestra los controles, arrastrar corre la foto con zoom,
    // doble click es pantalla completa.
    MouseArea {
        id: drag

        property real lastX: 0
        property real lastY: 0

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.cursorHidden ? Qt.BlankCursor : (pressed && root.onPhoto && root.viewer.zoom > 1 ? Qt.ClosedHandCursor : Qt.ArrowCursor)
        onPressed: mouse => {
            lastX = mouse.x;
            lastY = mouse.y;
            root.forceActiveFocus();
        }
        onPositionChanged: mouse => {
            root.poke();
            if (pressed && root.onPhoto)
                root.viewer.dragBy(mouse.x - lastX, mouse.y - lastY);
            lastX = mouse.x;
            lastY = mouse.y;
        }
        onDoubleClicked: root.toggleFullscreen()
    }

    // Rueda: archivo anterior/siguiente (muescas, no eventos). Con Ctrl, zoom.
    WheelHandler {
        acceptedModifiers: Qt.NoModifier
        onWheel: event => {
            const n = notches.feed(event.angleDelta.y);
            if (n !== 0)
                root.go(-n);
        }
    }
    WheelHandler {
        acceptedModifiers: Qt.ControlModifier
        onWheel: event => {
            root.poke();
            if (root.onPhoto)
                root.viewer.zoomAt(Math.exp(event.angleDelta.y * 0.0015), point.position.x, point.position.y);
        }
    }

    Controles {
        id: controls

        anchors.fill: parent
        video: root.onVideo ? root.viewer : null
        show: root.hot
        fullscreen: root.fullscreen
        onToggleFullscreen: root.toggleFullscreen()
    }

    focus: true
    Keys.onPressed: event => {
        const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
        switch (event.key) {
        case Qt.Key_Escape:
            if (root.fullscreen)
                root.toggleFullscreen();
            else
                root.closeRequested();
            break;
        case Qt.Key_F:
        case Qt.Key_F11:
            root.toggleFullscreen();
            break;
        case Qt.Key_Space:
            if (root.onVideo)
                root.viewer.togglePlay();
            root.poke();
            break;
        case Qt.Key_Left:
            if (root.onVideo) {
                root.viewer.seekBy(-5000);
                root.poke();
            } else {
                root.go(-1);
            }
            break;
        case Qt.Key_Right:
            if (root.onVideo) {
                root.viewer.seekBy(5000);
                root.poke();
            } else {
                root.go(1);
            }
            break;
        case Qt.Key_PageUp:
            root.go(-1);
            break;
        case Qt.Key_PageDown:
            root.go(1);
            break;
        case Qt.Key_Home:
            Visor.goTo(0);
            root.poke();
            break;
        case Qt.Key_End:
            Visor.goTo(Visor.total - 1);
            root.poke();
            break;
        case Qt.Key_Up:
            Visor.setVolume(Visor.volume + 0.05);
            root.poke();
            break;
        case Qt.Key_Down:
            Visor.setVolume(Visor.volume - 0.05);
            root.poke();
            break;
        case Qt.Key_M:
            Visor.toggleMuted();
            root.poke();
            break;
        case Qt.Key_Plus:
        case Qt.Key_Equal:
            if (root.onPhoto)
                root.viewer.zoomCenter(1.25);
            break;
        case Qt.Key_Minus:
            if (root.onPhoto)
                root.viewer.zoomCenter(1 / 1.25);
            break;
        case Qt.Key_0:
            if (root.onPhoto)
                root.viewer.reset();
            break;
        case Qt.Key_Q:
            if (ctrl)
                root.closeRequested();
            else
                return;
            break;
        default:
            return;
        }
        event.accepted = true;
    }
}
