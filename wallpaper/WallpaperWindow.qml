pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.motion
import qs.debug

// El fondo de pantalla de un monitor: una capa background (namespace
// fondo-shell, que a propósito no matchea ^shell-.*$: el blur de Hyprland
// sobre una capa opaca de fondo sería trabajo de GPU en cada frame para
// nada). Muestra Fondo.pathOf(salida) y, cuando cambia, hace la
// transición: la imagen nueva entra por crossfade acercándose
// (Motion.zoomAt, 1,04 → 1) con `gentle`, y la vieja queda quieta debajo
// hasta que la nueva la tapa del todo; recién ahí se suelta (source vacío),
// así en reposo hay una sola textura por monitor.
//
// Tres ranuras de imagen: una muestra, una entra, y queda una libre para que
// un cambio que llega en medio de la transición entre encima sin esperar
// (§3.2). Si llegan más, el último pendiente espera a que una ranura se
// libere (los del medio se saltean: lo que se ve es siempre el último).
// Cada imagen se decodifica ya a la resolución del monitor (sourceSize) en
// el hilo de carga de Qt: un jpg de 5568×3712 queda en 1920×1080×4 = 8 MB.
PanelWindow {
    id: root

    readonly property string output: screen.name
    readonly property string wanted: Wallpaper.pathOf(output)
    // La que se pidió por último (mostrándose o entrando).
    property string current: ""
    property string pending: ""
    property int order: 0
    // Cuántas transiciones hubo, y la última que se mostró (status).
    property int changes: 0
    readonly property bool animating: slots.some(s => s.fade.running)
    // Lo que de verdad se ve: la ranura más alta con algo dibujado. Si no
    // coincide con `wanted`, la vista quedó trabada (fondo status lo marca).
    readonly property string showing: {
        let top = null;
        for (const s of slots) {
            if (s.path !== "" && s.fade.value > 0 && (!top || s.order > top.order))
                top = s;
        }
        return top ? top.path : "";
    }
    readonly property string slotsText: slots.map(s => s.path === "" ? "-" : `${s.order}:${s.path.substring(s.path.lastIndexOf("/") + 1)}@${s.fade.value.toFixed(2)}`).join(",")
    onShowingChanged: report()
    onSlotsTextChanged: report()
    onPendingChanged: report()
    onAnimatingChanged: report()
    function report() {
        Wallpaper._setDrawn(output, { showing: showing, slots: slotsText, pending: pending, animating: animating });
    }

    // Transparente: el negro de abajo es el `base` de más abajo, que se
    // apaga cuando un video (mpvpaper, en la capa background, debajo de esta)
    // asoma por una ranura revelada.
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "fondo-shell"
    // Una capa más arriba que mpvpaper (background): una imagen que llega
    // entra por crossfade sobre el video en vez de aparecer de golpe cuando
    // el video muere.
    WlrLayershell.layer: WlrLayer.Bottom
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    // Un cambio a «todos» llega a los tres monitores en el mismo instante,
    // y subir tres texturas de 8 MB en el mismo frame lo pasa de largo
    // (medido: 11 ms). Cada monitor espera su lugar × staggerMs (§3.5), así
    // las subidas caen en frames distintos; en el primero no se espera.
    readonly property int place: Math.max(0, Quickshell.screens.indexOf(screen))
    onWantedChanged: {
        if (place === 0)
            request(wanted);
        else
            stagger.restart();
    }
    Component.onCompleted: request(wanted)

    Timer {
        id: stagger
        interval: root.place * Motion.staggerMs
        onTriggered: root.request(root.wanted)
    }

    function request(path: string) {
        if (path === current)
            return;
        const slot = slots.find(s => s.path === "");
        if (!slot) {
            pending = path;
            return;
        }
        pending = "";
        current = path;
        order += 1;
        slot.take(path, order);
    }

    // La ranura de arriba ya tapa todo: las de abajo se sueltan, y el
    // archivo ya dice lo que mostraba el preview, así que ese se suelta.
    function settled(top: var) {
        Debug.measure("fondo.soltar", () => {
            for (const s of slots) {
                if (s !== top && s.path !== "")
                    s.release();
            }
        });
        changes += 1;
        if (pending !== "")
            request(pending);
    }

    readonly property list<Item> slots: [slotA, slotB, slotC]

    Rectangle {
        id: base
        anchors.fill: parent
        color: "black"
        // Si alguna ranura está revelada, se ve el video de abajo.
        opacity: 1 - Math.max(slotA.reveal.value, slotB.reveal.value, slotC.reveal.value)
    }

    component Slot: Item {
        id: slot

        property string path: ""
        property int order: 0
        readonly property Spring fade: fadeSpring
        readonly property Spring reveal: revealSpring
        // Su video ya está andando en esta salida: el frame se desvanece y
        // deja ver mpvpaper, que está debajo.
        readonly property bool videoUp: path !== "" && WallpaperVideo.readyPath(root.output) === path
        readonly property bool onTop: order === root.order

        function take(p: string, o: int) {
            order = o;
            revealSpring.jump(0);
            fadeSpring.to = 0;
            fadeSpring.jump(0);
            // La fuente va al final: si la imagen ya está en el caché de Qt
            // (otro monitor la mostró, o es a la que se vuelve con Esc), el
            // status pasa a Ready en el acto, dentro de esta asignación, y
            // onStatusChanged ya pone el resorte a 1. Con la fuente primero
            // el jump(0) de abajo lo pisaba y la ranura quedaba en 0 para
            // siempre: tapada, sin asentarse, sin soltar las de abajo ni
            // procesar `pending` (el bug de 2026-10-07: después de unos
            // previews, DP-1 y DP-2 no cambiaban más).
            path = p;
        }
        function release() {
            path = "";
            revealSpring.jump(0);
            fadeSpring.to = 0;
            fadeSpring.jump(0);
        }

        anchors.fill: parent
        z: order
        visible: path !== "" && fadeSpring.value > 0
        opacity: Math.min(1, fadeSpring.value) * (1 - revealSpring.value)
        scale: Motion.zoomAt(fadeSpring.value)

        Spring {
            id: revealSpring
            objectName: "fondo.video." + root.output
            token: Motion.gentle
            fade: true
            to: slot.videoUp ? 1 : 0
        }

        Spring {
            id: fadeSpring
            objectName: "fondo." + root.output
            token: Motion.gentle
            fade: true
            onSettled: {
                if (slot.onTop && slot.path !== "" && value >= 1 - precision)
                    root.settled(slot);
            }
        }

        Image {
            anchors.fill: parent
            source: slot.path ? "file://" + Wallpaper.imageOf(slot.path) : ""
            sourceSize: Qt.size(root.screen.width, root.screen.height)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            // Compartido entre los tres monitores: una sola decodificación
            // por archivo (misma url y sourceSize); la textura es de cada uno.
            cache: true
            smooth: true
            mipmap: false
            onStatusChanged: {
                if (status === Image.Ready) {
                    // La primera imagen (arranque) no hace transición: no hay
                    // nada de dónde venir, salvo el negro.
                    fadeSpring.to = 1;
                    if (root.changes === 0 && slot.order === 1) {
                        fadeSpring.jump(1);
                        root.settled(slot);
                    }
                } else if (status === Image.Error) {
                    console.warn(`Fondo ${root.output}: no se pudo cargar ${slot.path}`);
                    if (slot.onTop) {
                        root.current = "";
                        slot.release();
                        if (root.pending !== "")
                            root.request(root.pending);
                    } else {
                        slot.release();
                    }
                }
            }
        }
    }

    Slot { id: slotA }
    Slot { id: slotB }
    Slot { id: slotC }

    // El archivo ya dice lo mismo que el preview: el preview sobra.
    readonly property string fileWanted: Wallpaper.fileOf(output)
    onFileWantedChanged: {
        if (Wallpaper.previews[output] === fileWanted)
            Wallpaper.clearPreview(output);
    }
}
