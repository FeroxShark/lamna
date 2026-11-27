import QtQuick
import qs.motion
import qs.theme
import qs.ui

// The floating controls: at the bottom a glass capsule with play, the seek bar,
// the volume and the counter (on a photo, only the counter); at the top the
// file name. They show up with the mouse and hide by themselves.
//
// The capsule size is animated (spring) but its content has a fixed size,
// centered and clipped: it never relayouts per frame.
Item {
    id: root

    // The active video viewer (Vid) or null on a photo.
    property var video: null
    property bool show: false
    property bool fullscreen: false

    readonly property bool hovered: barHover.hovered || chipHover.hovered || prevHover.hovered || nextHover.hovered
    readonly property bool busy: timeSlider.pressed || volSlider.pressed

    signal toggleFullscreen()
    signal previous()
    signal next()

    readonly property bool isVideo: video !== null
    // Previous/next arrows on the sides: only with more than one file.
    readonly property bool arrows: Viewer.total > 1
    readonly property int arrowSize: Theme.hitTarget + Theme.space.sm
    readonly property int barH: Theme.hitTarget + Theme.space.lg
    readonly property real fullW: Math.min(width - Theme.space.xl * 2, Theme.space.xxl * 24)
    readonly property real compactW: counterMetrics.width + Theme.space.xl * 2
    readonly property real targetW: isVideo ? fullW : compactW

    function fmt(ms: real): string {
        const s = Math.max(0, Math.floor(ms / 1000));
        const h = Math.floor(s / 3600);
        const m = Math.floor((s % 3600) / 60);
        const ss = s % 60;
        const two = n => (n < 10 ? "0" : "") + n;
        return h > 0 ? `${h}:${two(m)}:${two(ss)}` : `${m}:${two(ss)}`;
    }

    Spring {
        id: vis
        token: root.show ? Motion.smooth : Motion.smoothExit
        to: root.show ? 1 : 0
        fade: true
    }
    Spring {
        id: width_
        token: Motion.smooth
        precision: 0.5
        to: root.targetW
    }

    // --- Bottom bar -----------------------------------------------------

    Surface {
        id: bar

        readonly property real grow: root.fullW > root.compactW ? Math.max(0, Math.min(1, (width_.value - root.compactW) / (root.fullW - root.compactW))) : 1

        width: Math.round(width_.value)
        height: root.barH
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height - height - Theme.space.xl + Motion.offsetAt(vis.value)
        material: Theme.material.opaque
        radius: height / 2
        outline: Theme.outline
        sheen: Theme.sheen
        opacity: vis.value
        visible: opacity > 0
        enabled: root.show

        HoverHandler {
            id: barHover
        }

        Item {
            anchors.fill: parent
            clip: true

            Item {
                width: root.targetW
                height: parent.height
                anchors.centerIn: parent

                Row {
                    id: vrow

                    opacity: bar.grow * bar.grow
                    visible: opacity > 0
                    anchors.left: parent.left
                    anchors.leftMargin: Theme.space.md
                    anchors.right: counter.left
                    anchors.rightMargin: Theme.space.md
                    height: parent.height
                    spacing: Theme.space.sm

                    readonly property real fixed: playBtn.width + timeNow.width + timeLen.width + muteBtn.width + volSlider.width + fsBtn.width + spacing * 7

                    Pressable {
                        id: playBtn

                        width: Theme.hitTarget
                        height: width
                        anchors.verticalCenter: parent.verticalCenter
                        radius: width / 2
                        padding: 0
                        onClicked: root.video?.togglePlay()
                        Icon {
                            anchors.centerIn: parent
                            name: root.video?.playing ? "pause" : "play_arrow"
                            size: Theme.space.xl
                        }
                    }
                    Text {
                        id: timeNow

                        width: timeMetrics.width
                        anchors.verticalCenter: parent.verticalCenter
                        horizontalAlignment: Text.AlignRight
                        text: root.fmt(root.video?.position ?? 0)
                        font: Theme.type.label
                        color: Theme.text
                        renderType: Theme.textRenderType
                    }
                    Slider {
                        id: timeSlider

                        width: Math.max(Theme.space.xxl * 2, vrow.width - vrow.fixed)
                        anchors.verticalCenter: parent.verticalCenter
                        from: 0
                        to: 1
                        step: 0.0005
                        decimals: 4
                        value: (root.video?.duration ?? 0) > 0 ? root.video.position / root.video.duration : 0
                        onMoved: v => root.video?.seekTo(v * root.video.duration)
                    }
                    Text {
                        id: timeLen

                        width: timeMetrics.width
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.fmt(root.video?.duration ?? 0)
                        font: Theme.type.label
                        color: Theme.textMuted
                        renderType: Theme.textRenderType
                    }
                    Pressable {
                        id: muteBtn

                        width: Theme.hitTarget
                        height: width
                        anchors.verticalCenter: parent.verticalCenter
                        radius: width / 2
                        padding: 0
                        onClicked: Viewer.toggleMuted()
                        Icon {
                            anchors.centerIn: parent
                            name: Viewer.muted || Viewer.volume === 0 ? "volume_off" : Viewer.volume < 0.5 ? "volume_down" : "volume_up"
                            size: Theme.space.xl - Theme.space.xs
                            color: Viewer.muted ? Theme.textDisabled : Theme.text
                        }
                    }
                    Slider {
                        id: volSlider

                        width: Theme.space.xxl * 2 + Theme.space.lg
                        anchors.verticalCenter: parent.verticalCenter
                        opacity: Viewer.muted ? Theme.mutedOpacity : 1
                        from: 0
                        to: 1
                        step: 0.05
                        decimals: 2
                        value: Viewer.muted ? 0 : Viewer.volume
                        onMoved: v => Viewer.setVolume(v)
                    }
                    Pressable {
                        id: fsBtn

                        width: Theme.hitTarget
                        height: width
                        anchors.verticalCenter: parent.verticalCenter
                        radius: width / 2
                        padding: 0
                        onClicked: root.toggleFullscreen()
                        Icon {
                            anchors.centerIn: parent
                            name: root.fullscreen ? "fullscreen_exit" : "fullscreen"
                            size: Theme.space.xl - Theme.space.xs
                        }
                    }
                }

                // The counter: width reserved for the largest one ("43 / 43").
                Text {
                    id: counter

                    anchors.right: parent.right
                    anchors.rightMargin: Theme.space.xl
                    anchors.verticalCenter: parent.verticalCenter
                    width: counterMetrics.width
                    horizontalAlignment: Text.AlignRight
                    text: `${Viewer.index + 1} / ${Viewer.total}`
                    font: Theme.type.label
                    color: Theme.textMuted
                    renderType: Theme.textRenderType
                }
            }
        }
    }

    // --- Arrows, on the sides ---------------------------------------------
    // They come out of the edge they point to (same offset as the bar and the
    // name) and go back into it. The glass is the name chip's; Pressable provides
    // hover and press.

    Surface {
        id: prevArrow

        width: root.arrowSize
        height: width
        x: Theme.space.xl - Motion.offsetAt(vis.value)
        y: Math.round((root.height - height) / 2)
        material: Theme.material.opaque
        radius: height / 2
        outline: Theme.outline
        sheen: Theme.sheen
        opacity: root.arrows ? vis.value : 0
        visible: opacity > 0
        enabled: root.show && root.arrows

        HoverHandler {
            id: prevHover
        }
        Pressable {
            anchors.fill: parent
            radius: height / 2
            padding: 0
            onClicked: root.previous()
            Icon {
                anchors.centerIn: parent
                name: "chevron_left"
                size: Theme.space.xl
            }
        }
    }
    Surface {
        id: nextArrow

        width: root.arrowSize
        height: width
        x: root.width - width - Theme.space.xl + Motion.offsetAt(vis.value)
        y: Math.round((root.height - height) / 2)
        material: Theme.material.opaque
        radius: height / 2
        outline: Theme.outline
        sheen: Theme.sheen
        opacity: root.arrows ? vis.value : 0
        visible: opacity > 0
        enabled: root.show && root.arrows

        HoverHandler {
            id: nextHover
        }
        Pressable {
            anchors.fill: parent
            radius: height / 2
            padding: 0
            onClicked: root.next()
            Icon {
                anchors.centerIn: parent
                name: "chevron_right"
                size: Theme.space.xl
            }
        }
    }

    // --- Name, top left ---------------------------------------------------

    Surface {
        id: chip

        width: Math.min(nameText.implicitWidth + Theme.space.lg * 2, root.width - Theme.space.xl * 2)
        height: Theme.hitTarget + Theme.space.sm
        x: Theme.space.xl
        y: Theme.space.xl - Motion.offsetAt(vis.value)
        material: Theme.material.opaque
        radius: height / 2
        outline: Theme.outline
        sheen: Theme.sheen
        opacity: vis.value
        visible: opacity > 0

        HoverHandler {
            id: chipHover
        }
        Text {
            id: nameText

            anchors.fill: parent
            anchors.leftMargin: Theme.space.lg
            anchors.rightMargin: Theme.space.lg
            verticalAlignment: Text.AlignVCenter
            text: Viewer.name
            elide: Text.ElideMiddle
            font: Theme.type.label
            color: Theme.text
            renderType: Theme.textRenderType
        }
    }

    TextMetrics {
        id: timeMetrics

        font: Theme.type.label
        text: "0:00:00"
    }
    TextMetrics {
        id: counterMetrics

        font: Theme.type.label
        text: `${Viewer.total} / ${Viewer.total}`
    }
}
