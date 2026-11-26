import QtQuick
import Quickshell.Services.Pipewire
import Quickshell.Widgets
import qs.bar
import qs.motion
import qs.theme
import qs.ui
import qs.services as Services

// A mixer app slot: [icon, which is the mute] [name] [slider 0..150 %, with the
// range above 100 in amber; double click returns to 100 %; the wheel lands on
// the grid of 5] [%]. It shows the app of its index or fades out if there is
// none; while it fades out it keeps the last one, so it doesn't turn empty
// halfway through the fade.
Item {
    id: root

    property PwNode node: null
    property real radius: Theme.radius.md
    readonly property int iconSize: Theme.space.xl

    // The last app there was.
    property PwNode shown: null
    onNodeChanged: {
        if (node) {
            shown = node;
            label = Services.Audio.appLabel(node);
            // Resolved here and not in a binding: the first time it walks the
            // theme on disk and writes the cache.
            icon.source = Services.Audio.appIcon(node);
        }
        pull();
    }
    property string label: ""

    // Local copy of the volume (optimistic UI).
    property real volume: 0
    property bool muted: false
    Connections {
        target: root.node?.audio ?? null
        function onVolumeChanged() { root.pull(); }
        function onMutedChanged() { root.pull(); }
    }
    function pull() {
        if (!node?.audio)
            return;
        volume = Math.max(0, Math.min(Services.Audio.appMax, node.audio.volume));
        muted = node.audio.muted;
    }
    function set(v: real) {
        volume = v;
        Services.Audio.setNodeVolume(node, v, Services.Audio.appMax);
    }

    opacity: Math.max(0, Math.min(1, presence.value))
    visible: opacity > 0
    enabled: node !== null

    Spring {
        id: presence
        objectName: "mixer.fila"
        token: root.node ? Motion.snappy : Motion.snappyExit
        to: root.node ? 1 : 0
        fade: true
    }
    Spring {
        id: iconFade
        token: Motion.snappy
        to: icon.status === Image.Ready ? 1 : 0
        fade: true
    }
    Spring {
        id: muteFade
        token: Motion.snappy
        to: root.muted ? 1 : 0
        fade: true
    }

    // The icon is the mute: off it looks gray with a crossed-out speaker on top.
    Pressable {
        id: muteButton

        objectName: "mixer.app.mute." + root.label
        x: 0
        width: Theme.hitTarget
        height: Theme.hitTarget
        anchors.verticalCenter: parent.verticalCenter
        radius: Theme.hitTarget / 2
        padding: 0
        onClicked: {
            root.muted = !root.muted;
            Services.Audio.setNodeMuted(root.node, root.muted);
        }

        Item {
            anchors.fill: parent

            IconImage {
                id: icon

                anchors.centerIn: parent
                implicitSize: root.iconSize
                asynchronous: true
                opacity: iconFade.value * (1 - muteFade.value * (1 - Theme.tuning.text.disabled))
            }
            // No icon in the theme: a speaker.
            Icon {
                anchors.centerIn: parent
                name: "speaker"
                opacity: 1 - iconFade.value
            }
            Icon {
                x: parent.width - width + Theme.space.xs
                y: parent.height - height + Theme.space.xs
                name: "volumeOff"
                color: Theme.warning
                opacity: muteFade.value
                scale: Motion.scaleAt(muteFade.value)
            }
        }
    }

    Text {
        id: name

        x: muteButton.width + Theme.space.sm
        width: Theme.space.xxl * 3
        anchors.verticalCenter: parent.verticalCenter
        text: root.label
        font: Theme.type.body
        color: Theme.text
        opacity: 1 - muteFade.value * (1 - Theme.tuning.text.secondary)
        renderType: Theme.textRenderType
        elide: Text.ElideRight
    }

    Slider {
        id: slider

        objectName: "mixer.app.slider." + root.label
        x: name.x + name.width + Theme.space.sm
        width: percent.x - x - Theme.space.sm
        anchors.verticalCenter: parent.verticalCenter
        from: 0
        to: Services.Audio.appMax
        step: 0.01
        warnAbove: Services.Audio.deviceMax
        value: root.volume
        opacity: 1 - muteFade.value * (1 - Theme.tuning.text.disabled)
        onMoved: v => root.set(v)
        onDoubleClicked: root.set(Services.Audio.deviceMax)

        WheelHandler {
            onWheel: event => {
                const steps = notches.feed(event.angleDelta.y);
                if (steps === 0)
                    return;
                const n = root.volume / Services.Audio.volumeStep;
                const target = steps > 0 ? (Math.floor(n + 1e-6) + steps) * Services.Audio.volumeStep : (Math.ceil(n - 1e-6) + steps) * Services.Audio.volumeStep;
                root.set(Math.max(0, Math.min(Services.Audio.appMax, Math.round(target * 100) / 100)));
            }
        }
        WheelNotches {
            id: notches
        }
    }

    Text {
        id: percent

        x: parent.width - width
        width: Math.ceil(widest.advanceWidth)
        height: parent.height
        horizontalAlignment: Text.AlignRight
        verticalAlignment: Text.AlignVCenter
        text: Math.round(slider.shownValue * 100)
        font: Theme.type.label
        color: slider.shownValue > Services.Audio.deviceMax + 1e-6 ? Theme.warning : Theme.textMuted
        renderType: Theme.textRenderType

        TextMetrics {
            id: widest
            font: Theme.type.label
            text: "150"
        }
    }
}
