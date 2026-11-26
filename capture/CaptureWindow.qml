import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.i18n
import qs.motion
import qs.theme
import qs.services as Services
import qs.ui

// The screenshot selector's layer on one monitor: that monitor's frozen frame, the
// dimming around the highlight and the highlight's frame. The state (highlight,
// pointer, windows) lives in Capture; here it is only drawn and given input in
// global coordinates.
//
// Mapped from startup, transparent, without input or keyboard focus until the
// selector is active (CLAUDE.md §8).
PanelWindow {
    id: root

    required property Capture capture

    readonly property bool on: capture.active
    // A global rect in this window's coordinates, as the shader's vector4d.
    function local(r: rect): vector4d {
        return Qt.vector4d(r.x - screen.x, r.y - screen.y, r.width, r.height);
    }

    // The output name, kept apart: reading `screen` inside `visible` is a binding
    // loop (the window renotifies `screen` when it maps).
    readonly property string outputName: screen?.name ?? ""
    // With a fullscreen on this monitor it unmaps until the selector opens
    // (Clients.fullscreenOn): mapped, it blocks the game's direct scanout.
    visible: on || !Services.Clients.fullscreenOn(outputName)
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    // Outside ^shell-.*$ on purpose: the glass layerrule would blur it, and while
    // fading out the desktop behind the frozen frame would show blurred.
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
        // The frozen frame is identical to what is below: it comes in without a fade;
        // what is seen coming in is the dimming. On exit everything goes together, fast.
        opacity: root.capture.exitFade
        visible: root.capture.frozen

        Image {
            id: frozen

            anchors.fill: parent
            source: root.capture.frozen ? "file://" + root.capture.frozenPath(root.screen.name) : ""
            // In physical pixels: with scale != 1 the frozen frame does not look blurry.
            sourceSize.width: Math.round(root.screen.width * root.screen.devicePixelRatio)
            sourceSize.height: Math.round(root.screen.height * root.screen.devicePixelRatio)
            asynchronous: true
            cache: false
            smooth: false
            onStatusChanged: {
                if (status === Image.Ready)
                    root.capture.imageReady(true);
                else if (status === Image.Error)
                    root.capture.imageReady(false);
            }
        }

        // Dimming with the rounded holes (the traveling highlight and the windows
        // in crossfade) and their light border, in a single shader
        // (capture/shaders/scrim.frag): Theme.scrim outside, clean inside.
        ShaderEffect {
            readonly property size itemSize: Qt.size(width, height)
            readonly property vector4d travel: root.local(root.capture.hole)
            readonly property vector4d hole0: root.local(root.capture.slots[0])
            readonly property vector4d hole1: root.local(root.capture.slots[1])
            readonly property vector4d hole2: root.local(root.capture.slots[2])
            readonly property vector4d lights: root.capture.lights
            readonly property real radius: root.capture.rounding
            readonly property real edgeSoft: Theme.focusWidth
            readonly property color scrim: Theme.scrim
            readonly property color edge: Theme.edgeTop

            anchors.fill: parent
            opacity: root.capture.dim
            fragmentShader: Qt.resolvedUrl("shaders/scrim.frag.qsb")
        }
    }

    // The hint, bottom center: only when capturing (not when reading text or on
    // the recording's right click) and it leaves while dragging, so it does not cover.
    Spring {
        id: hintFade
        token: Motion.snappy
        to: root.capture.purpose === "capture" && root.capture.active && !root.capture.dragging ? 1 : 0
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
        opacity: hintFade.value * root.capture.exitFade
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
            root.capture.hovers += 1;
            root.capture.pointerMoved(mouse.x + root.screen.x, mouse.y + root.screen.y);
        }
        onPressed: mouse => root.capture.pointerPressed(mouse.x + root.screen.x, mouse.y + root.screen.y, mouse.button)
        onReleased: mouse => root.capture.pointerReleased(mouse.x + root.screen.x, mouse.y + root.screen.y, mouse.button)
        Keys.onEscapePressed: root.capture.cancel()
    }
}
