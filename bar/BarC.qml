import QtQuick
import QtQuick.Effects
import qs.motion
import qs.theme
import qs.ui

// Mockup C: loose clock.
//
// At rest there is no glass nor bar: only the big time and the date, at the
// top center, over the wallpaper with a soft shadow to stay readable. When
// the mouse comes close the glass condenses around the time and stretches
// down into a card; the controls go down with its bottom edge. The time does
// not move.
BarWindow {
    id: root

    edge: Qt.TopEdge

    // Card padding.
    readonly property int pad: Theme.space.lg
    // Between the date and the controls.
    readonly property int gap: Theme.space.md

    // What is measured goes through a spring: if the font or the date
    // changes, the card settles instead of jumping.
    Spring {
        id: clockW
        token: Motion.smooth
        to: clock.implicitWidth
    }
    Spring {
        id: clockH
        token: Motion.smooth
        to: clock.implicitHeight
    }
    Spring {
        id: rowW
        token: Motion.smooth
        to: controls.implicitWidth
    }

    readonly property real restW: clockW.value + pad * 2
    readonly property real restH: clockH.value + pad * 2
    readonly property real openW: Math.max(clockW.value, rowW.value) + pad * 2
    readonly property real openH: clockH.value + gap + Theme.hitTarget + pad * 2

    // The reserved strip reaches the date: the clock rests on the
    // wallpaper and not on a window.
    restExtent: pad + clockH.value
    restZone: edgeRect(restW + slack * 2, edgeGap + restH)
    openZone: edgeRect(openW + slack * 2, edgeGap + openH + slack)

    implicitWidth: Math.ceil(openW + (Theme.shadowMargin + slack) * 2)
    implicitHeight: Math.ceil(edgeGap + openH + Theme.shadowMargin + slack)

    // Born from the time rectangle and grows down and to the sides.
    Surface {
        id: card

        width: root.lerp(root.restW, root.openW, root.progress)
        height: root.lerp(root.restH, root.openH, root.progress)
        x: root.px((root.width - width) / 2)
        y: root.edgeGap
        radius: Theme.radius.xl
        material: Theme.material.regular
        opacity: root.fadeProgress
    }

    Clock {
        id: clock

        fake: root.fake
        stacked: true
        // With no glass behind, the dimmed date is unreadable on a light
        // wallpaper.
        dateColor: Theme.text
        width: implicitWidth
        height: implicitHeight
        x: Math.round((root.width - width) / 2)
        y: root.edgeGap + root.pad

        // Without glass, the shadow is what lifts it off the wallpaper. It
        // goes away when the glass arrives.
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Theme.shadow
            shadowBlur: 1
            // Tighter than the glass one: it has to outline the letters.
            blurMax: Theme.shadowMargin
            shadowVerticalOffset: 0
            shadowHorizontalOffset: 0
            shadowOpacity: 1 - root.fadeProgress
        }
    }

    // The controls stick to the bottom edge of the card: they go down with it
    // from below the time. What does not fit in the card yet is not visible.
    Item {
        x: card.x
        y: card.y
        width: card.width
        height: card.height
        clip: true
        opacity: root.contentFade
        enabled: root.revealed

        Row {
            id: controls

            x: Math.round((root.width - width) / 2) - parent.x
            y: root.px(parent.height - root.pad - height)
            spacing: Theme.space.md

            LeftControls {
                fake: root.fake
                output: root.screen.name
            }
            RightControls {}
        }
    }
}
