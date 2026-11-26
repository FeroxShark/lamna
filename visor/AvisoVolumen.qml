import QtQuick
import qs.i18n
import qs.motion
import qs.theme
import qs.ui

// El indicador flotante del volumen (rueda, ↑/↓ y M en un video): una cápsula
// arriba al centro con el ícono, un riel y el porcentaje. Entra y sale con un
// resorte (fade + 8 px); lo esconde la escena a los `Motion.osdHoldMs`.
Surface {
    id: root

    property bool show: false

    readonly property real level: Visor.muted ? 0 : Visor.volume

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
    // La barra viaja con el valor, no salta.
    Spring {
        id: fill
        token: Motion.snappy
        to: root.level
    }

    Icono {
        id: icon

        x: Theme.space.lg
        anchors.verticalCenter: parent.verticalCenter
        name: Visor.muted || Visor.volume === 0 ? "volume_off" : Visor.volume < 0.5 ? "volume_down" : "volume_up"
        size: Theme.space.xl - Theme.space.xs
        color: Visor.muted ? Theme.textDisabled : Theme.text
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
        text: Visor.muted ? I18n.tr("Muted") : Math.round(Visor.volume * 100) + " %"
        font: Theme.type.label
        color: Visor.muted ? Theme.textMuted : Theme.text
        renderType: Theme.textRenderType
    }
    TextMetrics {
        id: pctMetrics

        font: Theme.type.label
        text: "100 %"
    }
}
