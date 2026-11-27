pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.motion
import qs.debug

// One monitor's wallpaper: a background layer (namespace fondo-shell, which on
// purpose does not match ^shell-.*$: Hyprland's blur over an opaque wallpaper
// layer would be GPU work on every frame for nothing). Shows
// Wallpaper.pathOf(output) and, when it changes, runs the transition: the new
// image crossfades in while moving closer (Motion.zoomAt, 1.04 → 1) with
// `gentle`, and the old one stays still underneath until the new one covers it
// completely; only then is it released (empty source), so at rest there is a
// single texture per monitor.
//
// Three image slots: one shows, one comes in, and one stays free so that a
// change arriving mid-transition enters on top without waiting (§3.2). If more
// arrive, the last pending one waits for a slot to free up (the ones in between
// are skipped: what you see is always the latest).
// Each image is decoded already at the monitor's resolution (sourceSize) on
// Qt's loading thread: a 5568×3712 jpg ends up 1920×1080×4 = 8 MB.
PanelWindow {
    id: root

    readonly property string output: screen.name
    readonly property string wanted: Wallpaper.pathOf(output)
    // The one requested last (showing or coming in).
    property string current: ""
    property string pending: ""
    property int order: 0
    // How many transitions there were, and the last one shown (status).
    property int changes: 0
    readonly property bool animating: slots.some(s => s.fade.running)
    // What is really visible: the highest slot with something drawn. If it does not
    // match `wanted`, the view got stuck (wallpaper status flags it).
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

    // Transparent: the black below is the `base` further down, which turns off when
    // a video (mpvpaper, in the background layer, under this one) shows through a
    // revealed slot.
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "fondo-shell"
    // One layer above mpvpaper (background): an incoming image crossfades over the
    // video instead of popping up when the video dies.
    WlrLayershell.layer: WlrLayer.Bottom
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    // A change to "todos" reaches the three monitors at the same instant, and
    // uploading three 8 MB textures in the same frame overruns it (measured:
    // 11 ms). Each monitor waits its place × staggerMs (§3.5), so the uploads land
    // on different frames; the first one does not wait.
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

    // The top slot already covers everything: the ones below are released, and the
    // file already says what the preview was showing, so that one is dropped.
    function settled(top: var) {
        Debug.measure("wallpaper.release", () => {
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
        // If any slot is revealed, the video below is visible.
        opacity: 1 - Math.max(slotA.reveal.value, slotB.reveal.value, slotC.reveal.value)
    }

    component Slot: Item {
        id: slot

        property string path: ""
        property int order: 0
        readonly property Spring fade: fadeSpring
        readonly property Spring reveal: revealSpring
        // Its video is already running on this output: the frame fades out and lets
        // mpvpaper, which is underneath, show.
        readonly property bool videoUp: path !== "" && WallpaperVideo.readyPath(root.output) === path
        readonly property bool onTop: order === root.order

        function take(p: string, o: int) {
            order = o;
            revealSpring.jump(0);
            fadeSpring.to = 0;
            fadeSpring.jump(0);
            // The source goes last: if the image is already in Qt's cache (another monitor
            // showed it, or it is the one returned to with Esc), status goes to Ready at
            // once, inside this assignment, and onStatusChanged already sets the spring to
            // 1. With the source first, the jump(0) below overwrote it and the slot stayed
            // at 0 forever: covered, never settling, never releasing the ones below nor
            // processing `pending` (the 2026-10-07 bug: after a few previews, DP-1 and
            // DP-2 stopped changing).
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
            objectName: "wallpaper.video." + root.output
            token: Motion.gentle
            fade: true
            to: slot.videoUp ? 1 : 0
        }

        Spring {
            id: fadeSpring
            objectName: "wallpaper." + root.output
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
            // Shared between the three monitors: a single decode per file (same url and
            // sourceSize); each one has its own texture.
            cache: true
            smooth: true
            mipmap: false
            onStatusChanged: {
                if (status === Image.Ready) {
                    // The first image (startup) has no transition: there is nothing to come from,
                    // except black.
                    fadeSpring.to = 1;
                    if (root.changes === 0 && slot.order === 1) {
                        fadeSpring.jump(1);
                        root.settled(slot);
                    }
                } else if (status === Image.Error) {
                    console.warn(`Wallpaper ${root.output}: could not load ${slot.path}`);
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

    // The file already says the same as the preview: the preview is redundant.
    readonly property string fileWanted: Wallpaper.fileOf(output)
    onFileWantedChanged: {
        if (Wallpaper.previews[output] === fileWanted)
            Wallpaper.clearPreview(output);
    }
}
