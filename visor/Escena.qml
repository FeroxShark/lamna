import QtQuick
import Quickshell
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

    // El indicador de volumen a la vista (rueda, ↑/↓, M en un video).
    property bool osd: false
    // Controles a la vista.
    property bool hot: true
    readonly property bool cursorHidden: !hot && !controls.hovered

    // Cambia el volumen en `delta` y muestra el indicador.
    function nudgeVolume(delta: real) {
        Visor.setVolume(Math.round((Visor.volume + delta) * 100) / 100);
        showOsd();
    }
    function showOsd() {
        osd = true;
        osdTimer.restart();
    }
    // Para los videos y termina el proceso: sin esto el audio sigue sonando.
    function salir() {
        slotA.viewer?.shutdown?.();
        slotB.viewer?.shutdown?.();
        // Red de seguridad: si el cierre normal cuelga (hilos de ffmpeg), se
        // mata este mismo proceso, por su pid, a los 1,5 s.
        Quickshell.execDetached(["sh", "-c", "sleep 1.5; kill -KILL \"$1\" 2>/dev/null", "sh", String(Quickshell.processId)]);
        Qt.quit();
    }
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
        forceActiveFocus();
    }
    // El teclado siempre en la escena: al abrir, al recibir el foco la ventana
    // y después de usar un control con el mouse, sin hacer click antes.
    Window.onActiveChanged: {
        if (Window.active)
            forceActiveFocus();
    }
    onActiveFocusChanged: {
        if (!activeFocus && Window.active)
            forceActiveFocus();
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

    Timer {
        id: osdTimer

        interval: Motion.osdHoldMs
        onTriggered: root.osd = false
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
        function rueda(muescas: int): void {
            // Lo mismo que la rueda del mouse (arriba = positivo): volumen en
            // un video, zoom al centro en una foto (120 de delta por muesca).
            if (root.onVideo)
                root.nudgeVolume(muescas * 0.05);
            else if (root.onPhoto)
                root.viewer.zoomCenter(Math.exp(muescas * 120 * 0.0015));
        }
        function cerrar(): void {
            root.closeRequested();
        }
        function zoom(factor: real): void {
            if (root.onPhoto)
                root.viewer.zoomCenter(factor);
        }
        function estado(): string {
            const v = root.onVideo ? ` pos=${root.viewer.position} dur=${root.viewer.duration} reproduciendo=${root.viewer.playing}` : "";
            const z = root.onPhoto ? ` zoom=${root.viewer.zoom.toFixed(2)}` : "";
            const f = ` foco=${root.activeFocus} focoPedido=${root.focus} ventanaActiva=${root.Window.active} vol=${Visor.volume.toFixed(2)}`;
            return `${Visor.index + 1}/${Visor.total} ${Visor.name} pantalla=${root.fullscreen}${f}${v}${z}`;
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
        // Rueda: en una foto, zoom con el cursor fijo (acumula el delta,
        // continuo, con o sin Ctrl); en un video, volumen (muescas, no
        // eventos). Va acá y no en un WheelHandler: con la rueda real el
        // MouseArea se queda con el evento y el handler nunca lo ve.
        onWheel: wheel => {
            root.poke();
            if (root.onPhoto) {
                root.viewer.zoomAt(Math.exp(wheel.angleDelta.y * 0.0015), wheel.x, wheel.y);
                return;
            }
            const n = notches.feed(wheel.angleDelta.y);
            if (n !== 0 && root.onVideo && !(wheel.modifiers & Qt.ControlModifier))
                root.nudgeVolume(n * 0.05);
        }
    }

    AvisoVolumen {
        show: root.osd
    }

    Controles {
        id: controls

        anchors.fill: parent
        video: root.onVideo ? root.viewer : null
        show: root.hot
        fullscreen: root.fullscreen
        onToggleFullscreen: root.toggleFullscreen()
        onPrevious: root.go(-1)
        onNext: root.go(1)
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
            root.nudgeVolume(0.05);
            break;
        case Qt.Key_Down:
            root.nudgeVolume(-0.05);
            break;
        case Qt.Key_M:
            Visor.toggleMuted();
            root.showOsd();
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
