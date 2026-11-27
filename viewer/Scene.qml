import QtQuick
import Quickshell
import Quickshell.Io
import qs.i18n
import qs.motion
import qs.theme
import qs.ui

// Everything inside the window: the two slots (crossfade), the mouse,
// the wheel, the keyboard and the floating controls.
FocusScope {
    id: root

    property bool fullscreen: false

    signal toggleFullscreen()
    signal closeRequested()

    // Requested slot (the latest) and its viewer.
    property int wantedIdx: 0
    readonly property var wantedSlot: wantedIdx === 0 ? slotA : slotB
    readonly property var viewer: wantedSlot.viewer
    readonly property bool onVideo: wantedSlot.isVideo && viewer !== null
    readonly property bool onPhoto: !wantedSlot.isVideo && viewer !== null && viewer.zoomAt !== undefined

    // The volume indicator is showing (wheel, ↑/↓, M on a video).
    property bool osd: false
    // Controls showing.
    property bool hot: true
    // Hidden on request (click on empty space): moving the mouse or pressing a
    // key does not bring them back; another click does, or taking the mouse to an
    // edge, where the buttons are (Ferox 2026-11-10).
    property bool stashed: false
    readonly property real wakeBand: Theme.hitTarget + Theme.space.xl
    property bool magnifierMouse: false
    property bool magnifierKey: false
    property bool magnifierIpc: false
    property real cursorX: width * 0.5
    property real cursorY: height * 0.5
    readonly property bool magnifierReady: onPhoto && wantedSlot.ready && !wantedSlot.failed && !menu.open
    readonly property bool magnifierOpen: magnifierReady && (magnifierMouse || magnifierKey || magnifierIpc)
    readonly property bool cursorHidden: (!hot && !controls.hovered && !menu.open) || magnifierOpen

    // Changes the volume by `delta` and shows the indicator.
    function nudgeVolume(delta: real) {
        Viewer.setVolume(Math.round((Viewer.volume + delta) * 100) / 100);
        showOsd();
    }
    function showOsd() {
        osd = true;
        osdTimer.restart();
    }
    // Stops the videos and ends the process: otherwise the audio keeps playing.
    function shutdownAndQuit() {
        slotA.viewer?.shutdown?.();
        slotB.viewer?.shutdown?.();
        // Safety net: if the normal shutdown hangs (ffmpeg threads), this same
        // process is killed, by its pid, after 1.5 s.
        Quickshell.execDetached(["sh", "-c", "sleep 1.5; kill -KILL \"$1\" 2>/dev/null", "sh", String(Quickshell.processId)]);
        Qt.quit();
    }
    // A short toast at the top center (copied, an action failed).
    function showToast(message: string, iconName: string, isError: bool) {
        toast.text = message;
        toast.icon = iconName;
        toast.bad = isError;
        toast.show = true;
        toastTimer.restart();
    }
    function runAction(action: string, extra: string) {
        Viewer.action(action, wantedSlot.path, extra);
    }
    function poke() {
        if (stashed)
            return;
        hot = true;
        hideTimer.restart();
    }
    function wake() {
        stashed = false;
        poke();
    }
    function stash() {
        stashed = true;
        hideTimer.stop();
        hot = false;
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
    function openMenu(x: real, y: real) {
        if (wantedSlot.path === "")
            return;
        closeMagnifierView();
        menu.show(x, y, wantedSlot.path, wantedSlot.isVideo);
        wake();
    }
    function closeMagnifierView() {
        rightHoldTimer.stop();
        drag.rightPending = false;
        magnifierMouse = false;
        magnifierKey = false;
        magnifierIpc = false;
    }
    onOnPhotoChanged: {
        if (!onPhoto)
            closeMagnifierView();
    }
    // Dragging outwards drags out a copy (without zoom; zoomed in, dragging
    // moves the photo). What gets dragged is the file (text/uri-list).
    readonly property bool canDragOut: wantedSlot.path !== "" && (onVideo || (onPhoto && viewer.zoom <= 1))
    function go(delta: int) {
        Viewer.go(delta);
        poke();
    }

    Connections {
        target: Viewer

        function onPathChanged() {
            root.show(Viewer.path);
        }
    }
    Component.onCompleted: {
        show(Viewer.path);
        hideTimer.start();
        forceActiveFocus();
    }
    // The keyboard always stays on the scene: on open, when the window gets focus
    // and after using a control with the mouse, with no click needed first.
    Window.onActiveChanged: {
        if (Window.active)
            forceActiveFocus();
        else if (magnifierKey)
            magnifierKey = false;
    }
    onActiveFocusChanged: {
        if (!activeFocus && Window.active)
            forceActiveFocus();
    }

    Timer {
        id: hideTimer

        interval: Motion.viewerHoldMs
        onTriggered: {
            if (controls.hovered || controls.busy || drag.pressed || menu.open || root.magnifierOpen)
                restart();
            else
                root.hot = false;
        }
    }

    Timer {
        id: rightHoldTimer

        interval: Motion.submenuDelayMs
        onTriggered: {
            if (drag.rightPending && root.magnifierReady) {
                drag.rightPending = false;
                root.magnifierMouse = true;
            }
        }
    }

    Timer {
        id: osdTimer

        interval: Motion.osdHoldMs
        onTriggered: root.osd = false
    }

    Timer {
        id: toastTimer

        interval: Motion.osdHoldMs
        onTriggered: toast.show = false
    }

    Connections {
        target: Viewer

        function onActed(action: string, ok: bool, detail: string) {
            if (!ok) {
                root.showToast(detail !== "" ? I18n.tr("Failed: {detail}", { detail: detail }) : I18n.tr("Failed"), "error", true);
                return;
            }
            const messages = {
                "copy-image": I18n.tr("Image copied"),
                "copy-file": I18n.tr("File copied"),
                "copy-path": I18n.tr("Path copied"),
                "trash": I18n.tr("Moved to trash")
            };
            if (messages[action])
                root.showToast(messages[action], action === "trash" ? "delete" : "check", false);
            if (action === "trash" && Viewer.total === 0)
                root.closeRequested();
        }
    }

    WheelNotches {
        id: notches
    }

    // The same gestures over IPC (`qs -p viewer/ --pid PID ipc call viewer ...`):
    // useful for testing without a real keyboard or mouse.
    IpcHandler {
        id: mainIpc
        target: "viewer"

        function next(): void {
            root.go(1);
        }
        function prev(): void {
            root.go(-1);
        }
        function play(): void {
            if (root.onVideo)
                root.viewer.togglePlay();
            root.poke();
        }
        function seek(ms: int): void {
            if (root.onVideo)
                root.viewer.seekBy(ms);
            root.poke();
        }
        function fullscreen(): void {
            root.toggleFullscreen();
        }
        function controls(): void {
            root.poke();
        }
        function wheel(notches: int): void {
            // Same as the mouse wheel (up = positive): magnification if the magnifier
            // is open, volume on a video, zoom to center on a photo.
            if (root.magnifierOpen)
                magnifier.nudgeZoom(notches * 120);
            else if (root.onVideo)
                root.nudgeVolume(notches * 0.05);
            else if (root.onPhoto)
                root.viewer.zoomCenter(Math.exp(notches * 120 * 0.0015));
        }
        function openMagnifier(x: real, y: real): string {
            if (!root.onPhoto)
                return "no-photo"; // i18n: no
            root.cursorX = x;
            root.cursorY = y;
            root.magnifierIpc = true;
            return `magnifier=1 x=${Math.round(x)} y=${Math.round(y)} magnification=${magnifier.zoom.toFixed(2)}`; // i18n: no
        }
        function closeMagnifier(): void {
            root.closeMagnifierView();
        }
        function magnifierZoom(factor: real): string {
            magnifier.setZoom(factor);
            return `magnification=${magnifier.zoom.toFixed(2)}`; // i18n: no
        }
        function close(): void {
            root.closeRequested();
        }
        function zoom(factor: real): void {
            if (root.onPhoto)
                root.viewer.zoomCenter(factor);
        }
        function openMenu(x: real, y: real): string {
            root.openMenu(x, y);
            return menu.describe();
        }
        function menuKey(name: string): string {
            // lang-check: legacy-start
            const legacy = { arriba: "up", abajo: "down", derecha: "right", izquierda: "left" };
            // lang-check: legacy-end
            menu.key(legacy[name] ?? name);
            return menu.describe();
        }
        function status(): string {
            const v = root.onVideo ? ` pos=${root.viewer.position} dur=${root.viewer.duration} playing=${root.viewer.playing}` : ""; // i18n: no
            const z = root.onPhoto ? ` zoom=${root.viewer.zoom.toFixed(2)}` : "";
            const l = root.magnifierOpen ? ` magnifier=${magnifier.zoom.toFixed(2)}` : ""; // i18n: no
            const f = ` focus=${root.activeFocus} focusRequested=${root.focus} windowActive=${root.Window.active} vol=${Viewer.volume.toFixed(2)}`; // i18n: no
            return `${Viewer.index + 1}/${Viewer.total} ${Viewer.name} fullscreen=${root.fullscreen}${f}${v}${z}${l}`; // i18n: no
        }
    }
    // lang-check: legacy-start
    IpcHandler {
        target: "visor"

        function siguiente(): void { mainIpc.next(); }
        function anterior(): void { mainIpc.prev(); }
        function play(): void { mainIpc.play(); }
        function buscar(ms: int): void { mainIpc.seek(ms); }
        function pantalla(): void { mainIpc.fullscreen(); }
        function controles(): void { mainIpc.controls(); }
        function rueda(muescas: int): void { mainIpc.wheel(muescas); }
        function abrirLupa(x: real, y: real): string { return mainIpc.openMagnifier(x, y); }
        function cerrarLupa(): void { mainIpc.closeMagnifier(); }
        function lupaAumento(factor: real): string { return mainIpc.magnifierZoom(factor); }
        function cerrar(): void { mainIpc.close(); }
        function zoom(factor: real): void { mainIpc.zoom(factor); }
        function abrirMenu(x: real, y: real): string { return mainIpc.openMenu(x, y); }
        function menuTecla(nombre: string): string { return mainIpc.menuKey(nombre); }
        function estado(): string { return mainIpc.status(); }
    }
    // lang-check: legacy-end

    Item {
        id: stage

        anchors.fill: parent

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
    }

    // The neighbors already decoded: the wheel never waits for the disk.
    Repeater {
        model: [Viewer.files[Viewer.index - 1] ?? "", Viewer.files[Viewer.index + 1] ?? ""]

        Image {
            required property string modelData

            width: 1
            height: 1
            visible: false
            source: Viewer.kindOf(modelData) === "photo" ? Viewer.fileUrl(modelData) : ""
            asynchronous: true
            autoTransform: true
            cache: true
        }
    }

    // Mouse: moving shows the controls, dragging pans the zoomed photo,
    // double click is fullscreen.
    MouseArea {
        id: drag

        property real lastX: 0
        property real lastY: 0
        property real startX: 0
        property real startY: 0
        property real rightStartX: 0
        property real rightStartY: 0
        // A short right click opens the menu on release; holding or moving opens the magnifier.
        property bool rightPending: false
        // This press may end up dragging outwards.
        property bool mayDragOut: false

        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: root.cursorHidden ? Qt.BlankCursor : (pressed && root.onPhoto && root.viewer.zoom > 1 ? Qt.ClosedHandCursor : Qt.ArrowCursor)
        onPressed: mouse => {
            root.forceActiveFocus();
            root.cursorX = mouse.x;
            root.cursorY = mouse.y;
            if (mouse.button === Qt.RightButton) {
                if (!root.magnifierReady) {
                    root.openMenu(mouse.x, mouse.y);
                } else {
                    rightStartX = mouse.x;
                    rightStartY = mouse.y;
                    rightPending = true;
                    rightHoldTimer.restart();
                }
                return;
            }
            lastX = startX = mouse.x;
            lastY = startY = mouse.y;
            mayDragOut = root.canDragOut;
        }
        onPositionChanged: mouse => {
            root.cursorX = mouse.x;
            root.cursorY = mouse.y;
            if (rightPending && (pressedButtons & Qt.RightButton) && Math.hypot(mouse.x - rightStartX, mouse.y - rightStartY) >= Qt.styleHints.startDragDistance) {
                rightHoldTimer.stop();
                rightPending = false;
                if (root.magnifierReady)
                    root.magnifierMouse = true;
            }
            if (root.magnifierOpen)
                return;
            if (root.stashed && !pressed && (mouse.x < root.wakeBand || mouse.y < root.wakeBand || mouse.x > width - root.wakeBand || mouse.y > height - root.wakeBand))
                root.wake();
            root.poke();
            if (pressed && mayDragOut && (pressedButtons & Qt.LeftButton) && Math.hypot(mouse.x - startX, mouse.y - startY) >= Qt.styleHints.startDragDistance) {
                mayDragOut = false;
                dragOut.start();
                return;
            }
            if (pressed && root.onPhoto && (pressedButtons & Qt.LeftButton))
                root.viewer.dragBy(mouse.x - lastX, mouse.y - lastY);
            lastX = mouse.x;
            lastY = mouse.y;
        }
        onReleased: mouse => {
            if (mouse.button !== Qt.RightButton)
                return;
            rightHoldTimer.stop();
            if (root.magnifierMouse) {
                root.magnifierMouse = false;
            } else if (rightPending) {
                rightPending = false;
                root.openMenu(mouse.x, mouse.y);
            }
        }
        onCanceled: {
            rightHoldTimer.stop();
            rightPending = false;
            root.magnifierMouse = false;
        }
        // A click on empty space (without dragging) hides the controls until another
        // click or until going to an edge. The second click of a double click does not
        // get here: fullscreen does not toggle them again.
        onClicked: mouse => {
            if (mouse.button !== Qt.LeftButton || Math.hypot(mouse.x - startX, mouse.y - startY) >= Qt.styleHints.startDragDistance)
                return;
            if (root.stashed)
                root.wake();
            else
                root.stash();
        }
        onDoubleClicked: mouse => {
            if (mouse.button === Qt.LeftButton)
                root.toggleFullscreen();
        }
        // Wheel: with the magnifier open it changes its magnification (1.3 to 4); on a
        // photo, zoom with the cursor fixed (accumulates the delta, continuous, with or
        // without Ctrl); on a video, volume (notches, not events). It lives here and not
        // in a WheelHandler: with the real wheel the MouseArea keeps the event.
        onWheel: wheel => {
            if (root.magnifierOpen) {
                magnifier.nudgeZoom(wheel.angleDelta.y);
                return;
            }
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

    // Keeps the cursor up to date even when it passes over Controls.
    HoverHandler {
        onPointChanged: {
            if (hovered) {
                root.cursorX = point.position.x;
                root.cursorY = point.position.y;
            }
        }
    }

    // What gets dragged outwards: the file, with a thumbnail.
    Item {
        id: dragOut

        function start() {
            Drag.mimeData = {
                "text/uri-list": String(Viewer.fileUrl(root.wantedSlot.path)) + "\r\n"
            };
            Drag.imageSource = root.onPhoto ? root.wantedSlot.source : "";
            Drag.active = true;
        }

        width: 1
        height: 1
        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.CopyAction
        Drag.proposedAction: Qt.CopyAction
        Drag.imageSourceSize: Qt.size(Theme.space.xxl * 4, Theme.space.xxl * 4)
        Drag.onDragFinished: Drag.active = false
    }

    VolumeToast {
        show: root.osd
    }

    TextToast {
        id: toast
    }

    Controls {
        id: controls

        anchors.fill: parent
        video: root.onVideo ? root.viewer : null
        show: root.hot && !root.magnifierOpen
        fullscreen: root.fullscreen
        onToggleFullscreen: root.toggleFullscreen()
        onPrevious: root.go(-1)
        onNext: root.go(1)
    }

    Magnifier {
        id: magnifier

        anchors.fill: parent
        stage: stage
        open: root.magnifierOpen
        cursorX: root.cursorX
        cursorY: root.cursorY
    }

    ViewerMenu {
        id: menu

        anchors.fill: parent
        onTriggered: (action, extra) => root.runAction(action, extra)
    }

    focus: true
    Keys.onPressed: event => {
        if (menu.open) {
            const names = {
                [Qt.Key_Up]: "up",
                [Qt.Key_Down]: "down",
                [Qt.Key_Left]: "left",
                [Qt.Key_Right]: "right",
                [Qt.Key_Return]: "enter",
                [Qt.Key_Enter]: "enter",
                [Qt.Key_Space]: "enter",
                [Qt.Key_Escape]: "esc"
            };
            if (names[event.key] !== undefined)
                menu.key(names[event.key]);
            event.accepted = true;
            return;
        }
        const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
        switch (event.key) {
        case Qt.Key_Escape:
            if (root.magnifierOpen)
                root.closeMagnifierView();
            else if (root.fullscreen)
                root.toggleFullscreen();
            else
                root.closeRequested();
            break;
        case Qt.Key_Z:
            if (!ctrl && !(event.modifiers & Qt.AltModifier) && root.magnifierReady) {
                if (!event.isAutoRepeat)
                    root.magnifierKey = true;
            } else {
                return;
            }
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
            Viewer.goTo(0);
            root.poke();
            break;
        case Qt.Key_End:
            Viewer.goTo(Viewer.total - 1);
            root.poke();
            break;
        case Qt.Key_Up:
            root.nudgeVolume(0.05);
            break;
        case Qt.Key_Down:
            root.nudgeVolume(-0.05);
            break;
        case Qt.Key_M:
            Viewer.toggleMuted();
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
        case Qt.Key_Menu:
            root.openMenu(drag.mouseX, drag.mouseY);
            break;
        case Qt.Key_C:
            if (ctrl)
                root.runAction(root.onPhoto ? "copy-image" : "copy-file", "");
            else
                return;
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
    Keys.onReleased: event => {
        if (event.key === Qt.Key_Z && !event.isAutoRepeat && root.magnifierKey) {
            root.magnifierKey = false;
            event.accepted = true;
        }
    }
}
