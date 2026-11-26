import QtQuick
import qs.i18n
import qs.motion
import qs.theme
import qs.services as Services

// The mixer content: the header with the main output and the microphone, and
// the apps in fixed slots that get recycled (AppRow): the rows are instantiated
// in advance, each one shows the app of its index or fades out. Fixed size:
// width `Mixer.panelW`, height that of the slots.
Item {
    id: root

    property real radius: Theme.radius.xl
    readonly property int pad: Theme.space.lg
    readonly property real rowRadius: Theme.innerRadius(radius, pad)
    readonly property int rowH: Mixer.rowH
    readonly property int apps: Services.Audio.apps.length
    readonly property int overflow: Math.max(0, apps - Mixer.maxRows)

    width: Mixer.panelW
    height: header.height + Theme.space.md + list.height + Theme.space.sm + foot.height

    Column {
        id: header

        width: parent.width
        spacing: 0

        Text {
            height: root.rowH
            verticalAlignment: Text.AlignVCenter
            text: I18n.tr("Mixer")
            font: Theme.type.title
            color: Theme.text
            renderType: Theme.textRenderType
        }
        // Main output: the icon and name cycle through the pinned ones; the
        // volume is that of the default sink (services/Audio).
        DeviceRow {
            objectName: "mixer.salida"
            width: parent.width
            height: root.rowH
            radius: root.rowRadius
            icon: Services.Audio.iconFor(Services.Audio.defaultName)
            label: Services.Audio.defaultSink ? Services.Audio.labelOf(Services.Audio.defaultSink) : I18n.tr("No output")
            value: Services.Audio.volume
            max: Services.Audio.volumeMax
            muted: Services.Audio.muted
            onMoved: v => Services.Audio.setVolume(v)
            onWheel: steps => Services.Audio.nudgeVolume(steps)
            onMuteToggled: Services.Audio.setMuted(!Services.Audio.muted)
            onCycle: Services.Audio.setDefault(Services.Audio.nextSink())
        }
        DeviceRow {
            objectName: "mixer.mic"
            width: parent.width
            height: root.rowH
            radius: root.rowRadius
            icon: "mic"
            label: Services.Audio.defaultSource ? Services.Audio.labelOf(Services.Audio.defaultSource) : I18n.tr("No microphone")
            node: Services.Audio.defaultSource
            onMoved: v => Services.Audio.setNodeVolume(node, v, Services.Audio.deviceMax)
            onWheel: steps => Services.Audio.nudgeNode(node, steps, Services.Audio.deviceMax)
            onMuteToggled: Services.Audio.toggleNodeMuted(node)
            onCycle: Services.Audio.setDefaultSource(Services.Audio.nextMic())
        }
    }

    // The apps.
    Item {
        id: list

        y: header.height + Theme.space.md
        width: parent.width
        height: root.rowH * Mixer.maxRows

        Text {
            height: root.rowH
            verticalAlignment: Text.AlignVCenter
            x: Theme.space.sm
            text: I18n.tr("Nothing is playing")
            font: Theme.type.body
            color: Theme.textMuted
            renderType: Theme.textRenderType
            opacity: emptyFade.value
            visible: opacity > 0

            Spring {
                id: emptyFade
                token: root.apps === 0 ? Motion.snappy : Motion.snappyExit
                to: root.apps === 0 ? 1 : 0
                fade: true
            }
        }

        Repeater {
            model: Mixer.maxRows

            AppRow {
                required property int index

                y: root.rowH * index
                width: list.width
                height: root.rowH
                radius: root.rowRadius
                node: Services.Audio.apps[index] ?? null
            }
        }
    }

    // Foot: the apps that didn't fit.
    Text {
        id: foot

        y: list.y + list.height + Theme.space.sm
        x: Theme.space.sm
        height: Theme.space.lg
        verticalAlignment: Text.AlignVCenter
        text: I18n.tr("+{n} more", { n: root.overflow })
        font: Theme.type.caption
        color: Theme.textMuted
        renderType: Theme.textRenderType
        opacity: overflowFade.value
        visible: opacity > 0

        Spring {
            id: overflowFade
            token: root.overflow > 0 ? Motion.snappy : Motion.snappyExit
            to: root.overflow > 0 ? 1 : 0
            fade: true
        }
    }
}
