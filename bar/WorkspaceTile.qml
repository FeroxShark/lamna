pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import qs.motion
import qs.theme

// The live thumbnail of a workspace: what the Super view strip shows
// (`overview/OverviewStrip`). The whole monitor shrunk to `width` x `height`
// (the monitor ratio, set by whoever uses it), with the workspace windows in
// their place and the number at top left. Each window is a ScreencopyView that
// captures only with `capturing`: with the view closed, `captureSource` is
// null and it costs nothing. Windows are one delegate per address (those of
// this workspace, not all), which always lives but invisible and without
// capture: opening creates nothing.
//
// No background or corners of its own: the round clip is provided by the host
// (a ClippingRectangle) and the ring of the active one, by the strip. The
// active one has the number over the accent.
//
//     WorkspaceTile {
//         wsId: 3; addresses: ["0x55…", "0x56…"]; active: true
//         screenName: "DP-1"; screenSize: Qt.size(1920, 1080); dpr: 1
//         width: 178; height: 100; capturing: true
//     }
Item {
    id: root

    property int wsId: 0
    // Addresses ("0x…") of the workspace windows.
    property var addresses: []
    property string screenName: ""
    // Logical size of the monitor and its density: scale and size of each
    // capture come from there.
    property size screenSize: Qt.size(0, 0)
    property real dpr: 1
    property bool active: false
    // With the view visible: live capture.
    property bool capturing: false

    // How much the screen is shrunk in the thumbnail.
    readonly property real k: screenSize.width > 0 ? width / screenSize.width : 0

    // The Hyprland window with that address ("0x…" in the service,
    // Quickshell gives it without the prefix), or null. Rebuilt when the
    // window list changes.
    function toplevelOf(address: string): var {
        const want = address.startsWith("0x") ? address.slice(2) : address;
        const list = Hyprland.toplevels.values;
        for (let i = 0; i < list.length; i++) {
            if (list[i].address === want)
                return list[i];
        }
        return null;
    }

    Spring {
        id: activeFade

        token: Motion.snappy
        to: root.active ? 1 : 0
        fade: true
    }

    // The monitor off: the background of the empty thumbnails and behind
    // the windows.
    Rectangle {
        anchors.fill: parent
        color: Theme.scrim
    }

    // The workspace windows, in their place.
    Repeater {
        model: root.addresses

        delegate: Item {
            id: tw

            required property string modelData

            readonly property var tl: root.toplevelOf(modelData)
            readonly property var info: tl ? tl.lastIpcObject : null
            readonly property var mon: tl ? tl.monitor : null
            readonly property bool placed: !!mon && mon.name === root.screenName && !!info && !!info.at && !!info.size

            // The window rectangle in the monitor, clipped to it (a floating
            // one may stick out).
            readonly property real rx: placed ? info.at[0] - mon.x : 0
            readonly property real ry: placed ? info.at[1] - mon.y : 0
            readonly property real rw: placed ? info.size[0] : 0
            readonly property real rh: placed ? info.size[1] : 0
            readonly property real cx0: Math.max(0, rx)
            readonly property real cy0: Math.max(0, ry)
            readonly property real cx1: Math.min(root.screenSize.width, rx + rw)
            readonly property real cy1: Math.min(root.screenSize.height, ry + rh)
            readonly property bool inside: placed && cx1 > cx0 && cy1 > cy0
            readonly property real offX: Math.round(cx0 * root.k)
            readonly property real offY: Math.round(cy0 * root.k)

            x: offX
            y: offY
            width: Math.max(1, Math.round(cx1 * root.k) - offX)
            height: Math.max(1, Math.round(cy1 * root.k) - offY)
            // Floating ones above the tiled ones, and among them the
            // most recent on top.
            z: (info && info.floating ? 1000 : 0) - (info ? info.focusHistoryID : 0)
            opacity: Math.max(0, Math.min(1, presence.value))
            visible: opacity > 0

            Spring {
                id: presence

                token: Motion.snappy
                to: tw.inside ? 1 : 0
                fade: true
            }

            ClippingRectangle {
                anchors.fill: parent
                radius: Theme.radius.xs
                color: Theme.tile

                ScreencopyView {
                    id: view

                    // Whole even if the window sticks out: the
                    // ClippingRectangle clips it.
                    x: Math.round((tw.rx - tw.cx0) * root.k)
                    y: Math.round((tw.ry - tw.cy0) * root.k)
                    width: Math.round(tw.rw * root.k)
                    height: Math.round(tw.rh * root.k)
                    captureSource: root.capturing && tw.inside && tw.tl ? tw.tl.wayland : null
                    live: true
                    paintCursor: false
                    constraintSize: Qt.size(Math.ceil(width * root.dpr), Math.ceil(height * root.dpr))
                    opacity: ready.value

                    Spring {
                        id: ready

                        token: Motion.snappy
                        to: view.hasContent ? 1 : 0
                        fade: true
                    }
                }
            }
        }
    }

    // The non active ones, dimmed: the active one stands out without looking
    // for it.
    Rectangle {
        anchors.fill: parent
        z: 2000
        color: Theme.scrim
        opacity: Theme.wsInactiveDim * (1 - Math.max(0, Math.min(1, activeFade.value)))
        visible: opacity > 0
    }

    // The workspace number; that of the active one, over the accent.
    Rectangle {
        z: 2001
        x: Theme.space.sm
        y: Theme.space.sm
        width: Math.max(height, label.implicitWidth + Theme.space.md)
        height: label.implicitHeight + Theme.space.xs * 2
        radius: height / 2
        color: Theme.mix(Theme.scrim, Theme.accent, Math.max(0, Math.min(1, activeFade.value)))

        Text {
            id: label

            anchors.centerIn: parent
            text: root.wsId
            font: Theme.type.labelStrong
            color: Theme.mix(Theme.text, Theme.accentText, Math.max(0, Math.min(1, activeFade.value)))
            renderType: Theme.textRenderType
        }
    }
}
