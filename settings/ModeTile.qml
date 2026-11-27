pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import qs.motion
import qs.theme
import qs.ui
import qs.services as Services

// A cursor effect mode tile (CursorCard): the effect's drawing and its name.
// The chosen one fills with the accent, like an Options option; drawing and
// text crossfade to accentText with it.
//
//     ModeTile { mode: "seam" }
Pressable {
    id: tile

    property string mode
    readonly property bool selected: Services.Settings.cursorMode === mode
    readonly property color ink: Theme.mix(Theme.text, Theme.accentText, sel.value)
    readonly property real art: Theme.space.xxl

    objectName: `cursor.mode.${mode}`
    height: Theme.hitTarget * 2 + Theme.space.md
    radius: Theme.radius.sm
    padding: 0
    onClicked: Services.Settings.setCursorMode(mode)

    Spring {
        id: sel
        token: Motion.snappy
        to: tile.selected ? 1 : 0
        fade: true
    }
    Rectangle {
        anchors.fill: parent
        radius: tile.radius
        color: Theme.tile
    }
    Rectangle {
        anchors.fill: parent
        radius: tile.radius
        color: Theme.accent
        opacity: sel.value
    }
    Column {
        anchors.centerIn: parent
        width: parent.width - Theme.space.sm * 2
        spacing: Theme.space.xs

        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width: tile.art
            height: tile.art

            // Seam: a line of light fading at the ends, with its glow.
            Rectangle {
                visible: tile.mode === "seam" || tile.mode === "mixed"
                anchors.centerIn: parent
                width: Theme.space.md
                height: parent.height
                opacity: tile.mode === "mixed" ? 0.5 : 1
                gradient: Gradient {
                    orientation: Gradient.Vertical
                    GradientStop { position: 0; color: Qt.alpha(tile.ink, 0) }
                    GradientStop { position: 0.5; color: Qt.alpha(tile.ink, 0.28) }
                    GradientStop { position: 1; color: Qt.alpha(tile.ink, 0) }
                }
            }
            Rectangle {
                visible: tile.mode === "seam" || tile.mode === "mixed"
                anchors.centerIn: parent
                width: Theme.focusWidth
                height: parent.height
                opacity: tile.mode === "mixed" ? 0.6 : 1
                gradient: Gradient {
                    orientation: Gradient.Vertical
                    GradientStop { position: 0; color: Qt.alpha(tile.ink, 0) }
                    GradientStop { position: 0.5; color: tile.ink }
                    GradientStop { position: 1; color: Qt.alpha(tile.ink, 0) }
                }
            }
            // Membrane: the edge bent like a fabric.
            Shape {
                visible: tile.mode === "membrane" || tile.mode === "mixed"
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    strokeWidth: Theme.focusWidth
                    strokeColor: tile.ink
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    startX: tile.art / 2 - Theme.space.xs
                    startY: 0

                    PathQuad {
                        x: tile.art / 2 - Theme.space.xs
                        y: tile.art
                        controlX: tile.art / 2 + Theme.space.lg
                        controlY: tile.art / 2
                    }
                }
            }
            // Ripple: two rings from the entry point.
            Rectangle {
                visible: tile.mode === "ripple"
                anchors.centerIn: parent
                width: tile.art
                height: width
                radius: width / 2
                color: "transparent"
                border.width: Theme.outlineWidth
                border.color: Qt.alpha(tile.ink, 0.45)
            }
            Rectangle {
                visible: tile.mode === "ripple"
                anchors.centerIn: parent
                width: tile.art * 0.6
                height: width
                radius: width / 2
                color: "transparent"
                border.width: Theme.focusWidth
                border.color: tile.ink
            }
            // Off: no effect.
            SymbolIcon {
                visible: tile.mode === "off"
                anchors.centerIn: parent
                name: "block"
                size: Theme.space.xl
                color: tile.ink
            }
        }
        Text {
            width: parent.width
            text: Services.Settings.cursorModeLabels[tile.mode] ?? tile.mode
            font: Theme.type.label
            color: tile.ink
            renderType: Theme.textRenderType
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            maximumLineCount: 2
        }
    }
}
