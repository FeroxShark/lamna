import QtQuick
import qs.theme

// A screen's red frame: a quad with mute_edge.frag. `amount` arrives
// already spring-driven.
ShaderEffect {
    id: root

    property real amount: 0

    readonly property size size: Qt.size(width, height)
    readonly property color color: Theme.critical
    readonly property real inset: Theme.muteFrameInset
    readonly property real radius: Theme.muteFrameRadius
    readonly property real arm: Theme.muteFrameArm
    readonly property real mark: Theme.muteFrameMark
    readonly property real thick: Theme.muteFrameThick
    readonly property real thin: Theme.muteFrameThin
    readonly property real thinAlpha: Theme.muteFrameThinAlpha
    readonly property real glowReach: Theme.muteFrameGlowReach
    readonly property real glowAlpha: Theme.muteFrameGlowAlpha
    readonly property real cornerBoost: Theme.muteFrameCornerBoost
    readonly property real cornerReach: Theme.muteFrameCornerReach

    visible: amount > 0.001
    fragmentShader: Qt.resolvedUrl("mute_edge.frag.qsb")
}
