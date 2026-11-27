import QtQuick
import qs.i18n
import qs.motion
import qs.theme
import qs.ui

// The floating volume indicator (wheel, ↑/↓ and M on a video): a capsule at the
// top center with the icon, a rail and the percentage. It enters and leaves with
// a spring (fade + 8 px); the scene hides it after `Motion.osdHoldMs`.
Surface {
    id: root

    property bool show: false

    readonly property real level: Viewer.muted ? 0 : Viewer.volume

    width: Theme.space.xxl * 7
    height: Theme.hitTarget + Theme.space.sm
    anchors.horizontalCenter: parent.horizontalCenter
    y: Theme.space.xl - Motion.offsetAt(vis.value)
    material: Theme.material.opaque
    radius: height / 2
    outline: Theme.outline
    sheen: Theme.sheen
    opacity: vis.value
    visible: opacity > 0

    Spring {
        id: vis
        token: root.show ? Motion.smooth : Motion.smoothExit
        to: root.show ? 1 : 0
        fade: true
    }
    // The bar travels with the value, it does not jump.
    Spring {
        id: fill
        token: Motion.snappy
        to: root.level
    }

    Icon {
        id: icon

        x: Theme.space.lg
        anchors.verticalCenter: parent.verticalCenter
        name: Viewer.muted || Viewer.volume === 0 ? "volume_off" : Viewer.volume < 0.5 ? "volume_down" : "volume_up"
        size: Theme.space.xl - Theme.space.xs
        color: Viewer.muted ? Theme.textDisabled : Theme.text
    }
    Item {
        id: rail

        anchors.left: icon.right
        anchors.leftMargin: Theme.space.md
        anchors.right: pct.left
        anchors.rightMargin: Theme.space.md
        anchors.verticalCenter: parent.verticalCenter
        height: Theme.space.xs

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: Theme.track
        }
        Rectangle {
            width: parent.width * Math.max(0, Math.min(1, fill.value))
            height: parent.height
            radius: height / 2
            color: Theme.accent
        }
    }
    Text {
        id: pct

        anchors.right: parent.right
        anchors.rightMargin: Theme.space.lg
        anchors.verticalCenter: parent.verticalCenter
        width: pctMetrics.width
        horizontalAlignment: Text.AlignRight
        text: Viewer.muted ? I18n.tr("Muted") : Math.round(Viewer.volume * 100) + " %"
        font: Theme.type.label
        color: Viewer.muted ? Theme.textMuted : Theme.text
        renderType: Theme.textRenderType
    }
    TextMetrics {
        id: pctMetrics

        font: Theme.type.label
        text: "100 %"
    }
}
