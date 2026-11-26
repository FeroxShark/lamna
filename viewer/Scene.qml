import QtQuick
import Quickshell
import Quickshell.Io
import qs.i18n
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
    // Escondidos a pedido (click en el vacío): mover el mouse o tocar una
    // tecla no los trae; vuelven con otro click o al llevar el mouse a un
    // borde, donde están los botones (Ferox 2026-11-10).
    property bool stashed: false
    readonly property real wakeBand: Theme.hitTarget + Theme.space.xl
    property bool lupaMouse: false
    property bool lupaKey: false
    property bool lupaIpc: false
    property real cursorX: width * 0.5
    property real cursorY: height * 0.5
    readonly property bool lupaReady: onPhoto && wantedSlot.ready && !wantedSlot.failed && !menu.open
    readonly property bool lupaOpen: lupaReady && (lupaMouse || lupaKey || lupaIpc)
    readonly property bool cursorHidden: (!hot && !controls.hovered && !menu.open) || lupaOpen

    // Cambia el volumen en `delta` y muestra el indicador.
    function nudgeVolume(delta: real) {
        Viewer.setVolume(Math.round((Viewer.volume + delta) * 100) / 100);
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
    // Un aviso corto arriba al centro (copiado, error de una acción).
    function avisar(texto: string, icono: string, malo: bool) {
        aviso.text = texto;
        aviso.icon = icono;
        aviso.bad = malo;
        aviso.show = true;
        avisoTimer.restart();
    }
    function onAccion(accion: string, extra: string) {
        Viewer.action(accion, wantedSlot.path, extra);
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
        closeLupa();
        menu.show(x, y, wantedSlot.path, wantedSlot.isVideo);
        wake();
    }
    function closeLupa() {
        rightHoldTimer.stop();
        drag.rightPending = false;
        lupaMouse = false;
        lupaKey = false;
        lupaIpc = false;
    }
    onOnPhotoChanged: {
        if (!onPhoto)
            closeLupa();
    }
    // Arrastrar hacia afuera saca una copia (sin zoom; con zoom arrastrar
    // mueve la foto). Lo arrastrado es el archivo (text/uri-list).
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
    // El teclado siempre en la escena: al abrir, al recibir el foco la ventana
    // y después de usar un control con el mouse, sin hacer click antes.
    Window.onActiveChanged: {
        if (Window.active)
            forceActiveFocus();
        else if (lupaKey)
            lupaKey = false;
    }
    onActiveFocusChanged: {
        if (!activeFocus && Window.active)
            forceActiveFocus();
    }

    Timer {
        id: hideTimer

        interval: Motion.viewerHoldMs
        onTriggered: {
            if (controls.hovered || controls.busy || drag.pressed || menu.open || root.lupaOpen)
                restart();
            else
                root.hot = false;
        }
    }

    Timer {
        id: rightHoldTimer

        interval: Motion.submenuDelayMs
        onTriggered: {
            if (drag.rightPending && root.lupaReady) {
                drag.rightPending = false;
                root.lupaMouse = true;
            }
        }
    }

    Timer {
        id: osdTimer

        interval: Motion.osdHoldMs
        onTriggered: root.osd = false
    }

    Timer {
        id: avisoTimer

        interval: Motion.osdHoldMs
        onTriggered: aviso.show = false
    }

    Connections {
        target: Viewer

        function onActed(accion: string, ok: bool, detalle: string) {
            if (!ok) {
                root.avisar(detalle !== "" ? I18n.tr("Failed: {detail}", { detail: detalle }) : I18n.tr("Failed"), "error", true);
                return;
            }
            const textos = {
                "copiar-imagen": I18n.tr("Image copied"),
                "copiar-archivo": I18n.tr("File copied"),
                "copiar-ruta": I18n.tr("Path copied"),
                "papelera": I18n.tr("Moved to trash")
            };
            if (textos[accion])
                root.avisar(textos[accion], accion === "papelera" ? "delete" : "check", false);
            if (accion === "papelera" && Viewer.total === 0)
                root.closeRequested();
        }
    }

    WheelNotches {
        id: notches
    }

    // Los mismos gestos por IPC (`qs -p visor/ --pid PID ipc call viewer ...`):
    // sirven para probar sin teclado ni mouse reales.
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
            // Lo mismo que la rueda del mouse (arriba = positivo): aumento de la
            // lupa si está abierta, volumen en un video, zoom al centro en una foto.
            if (root.lupaOpen)
                lupa.nudgeZoom(notches * 120);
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
            root.lupaIpc = true;
            return `magnifier=1 x=${Math.round(x)} y=${Math.round(y)} magnification=${lupa.zoom.toFixed(2)}`; // i18n: no
        }
        function closeMagnifier(): void {
            root.closeLupa();
        }
        function magnifierZoom(factor: real): string {
            lupa.setZoom(factor);
            return `magnification=${lupa.zoom.toFixed(2)}`; // i18n: no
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
            const internal = { up: "arriba", down: "abajo", right: "derecha", left: "izquierda" };
            // lang-check: legacy-end
            menu.key(internal[name] ?? name);
            return menu.describe();
        }
        function status(): string {
            const v = root.onVideo ? ` pos=${root.viewer.position} dur=${root.viewer.duration} playing=${root.viewer.playing}` : ""; // i18n: no
            const z = root.onPhoto ? ` zoom=${root.viewer.zoom.toFixed(2)}` : "";
            const l = root.lupaOpen ? ` magnifier=${lupa.zoom.toFixed(2)}` : ""; // i18n: no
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

    // El de al lado ya decodificado: la rueda no espera al disco.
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

    // Mouse: mover muestra los controles, arrastrar corre la foto con zoom,
    // doble click es pantalla completa.
    MouseArea {
        id: drag

        property real lastX: 0
        property real lastY: 0
        property real startX: 0
        property real startY: 0
        property real rightStartX: 0
        property real rightStartY: 0
        // Click derecho corto abre el menú al soltar; sostener o mover abre la lupa.
        property bool rightPending: false
        // Este press puede terminar en arrastrar hacia afuera.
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
                if (!root.lupaReady) {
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
                if (root.lupaReady)
                    root.lupaMouse = true;
            }
            if (root.lupaOpen)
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
            if (root.lupaMouse) {
                root.lupaMouse = false;
            } else if (rightPending) {
                rightPending = false;
                root.openMenu(mouse.x, mouse.y);
            }
        }
        onCanceled: {
            rightHoldTimer.stop();
            rightPending = false;
            root.lupaMouse = false;
        }
        // Click en el vacío (sin arrastrar) esconde los controles hasta otro
        // click o hasta ir a un borde. El segundo click de un doble click no
        // llega acá: la pantalla completa no los vuelve a alternar.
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
        // Rueda: con la lupa abierta cambia su aumento (1,3 a 4); en una foto,
        // zoom con el cursor fijo (acumula el delta, continuo, con o sin Ctrl);
        // en un video, volumen (muescas, no eventos). Va acá y no en un
        // WheelHandler: con la rueda real el MouseArea se queda con el evento.
        onWheel: wheel => {
            if (root.lupaOpen) {
                lupa.nudgeZoom(wheel.angleDelta.y);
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

    // Mantiene el cursor al día incluso cuando pasa por encima de Controles.
    HoverHandler {
        onPointChanged: {
            if (hovered) {
                root.cursorX = point.position.x;
                root.cursorY = point.position.y;
            }
        }
    }

    // Lo que se arrastra hacia afuera: el archivo, con una miniatura.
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
        id: aviso
    }

    Controls {
        id: controls

        anchors.fill: parent
        video: root.onVideo ? root.viewer : null
        show: root.hot && !root.lupaOpen
        fullscreen: root.fullscreen
        onToggleFullscreen: root.toggleFullscreen()
        onPrevious: root.go(-1)
        onNext: root.go(1)
    }

    Magnifier {
        id: lupa

        anchors.fill: parent
        stage: stage
        open: root.lupaOpen
        cursorX: root.cursorX
        cursorY: root.cursorY
    }

    ViewerMenu {
        id: menu

        anchors.fill: parent
        onTriggered: (accion, extra) => root.onAccion(accion, extra)
    }

    focus: true
    Keys.onPressed: event => {
        if (menu.open) {
            const names = {
                [Qt.Key_Up]: "arriba",
                [Qt.Key_Down]: "abajo",
                [Qt.Key_Left]: "izquierda",
                [Qt.Key_Right]: "derecha",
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
            if (root.lupaOpen)
                root.closeLupa();
            else if (root.fullscreen)
                root.toggleFullscreen();
            else
                root.closeRequested();
            break;
        case Qt.Key_Z:
            if (!ctrl && !(event.modifiers & Qt.AltModifier) && root.lupaReady) {
                if (!event.isAutoRepeat)
                    root.lupaKey = true;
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
                root.onAccion(root.onPhoto ? "copiar-imagen" : "copiar-archivo", "");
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
        if (event.key === Qt.Key_Z && !event.isAutoRepeat && root.lupaKey) {
            root.lupaKey = false;
            event.accepted = true;
        }
    }
}
