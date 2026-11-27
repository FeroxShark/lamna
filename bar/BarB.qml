import QtQuick
import qs.motion
import qs.theme
import qs.ui

// Mockup B: capsules at the bottom.
//
// At rest, a thin glass pill with the time and date, floating at the bottom
// center. On mouse over it thickens and two capsules come out from behind
// it, one on each side: workspaces and apps on the left, volume and power on
// the right. There is no bar: it is three pieces with air between them. The
// time does not move.
BarWindow {
    id: root

    edge: Qt.BottomEdge

    // Padding of each capsule around its controls.
    readonly property int pad: Theme.space.xs
    // Air between the time pill and each capsule.
    readonly property int gap: Theme.space.sm

    // What is measured goes through a spring: if the font or the date
    // changes, the pieces settle instead of jumping.
    Spring {
        id: clockW
        token: Motion.smooth
        to: clock.implicitWidth
    }
    Spring {
        id: leftW
        token: Motion.smooth
        to: left.implicitWidth
    }
    Spring {
        id: rightW
        token: Motion.smooth
        to: right.implicitWidth
    }

    readonly property real capH: Theme.hitTarget + pad * 2
    readonly property real pillW: clockW.value + Theme.space.lg * 2
    readonly property real leftCapW: leftW.value + pad * 2
    readonly property real rightCapW: rightW.value + pad * 2
    // What everything takes when open, symmetric around the center.
    readonly property real openW: pillW + (Math.max(leftCapW, rightCapW) + gap) * 2
    readonly property real center: width / 2

    restExtent: capH
    restZone: edgeRect(pillW, edgeGap + capH)
    openZone: edgeRect(openW + slack * 2, edgeGap + capH + slack)

    implicitWidth: Math.ceil(openW + (Theme.shadowMargin + slack) * 2)
    implicitHeight: Math.ceil(edgeGap + capH + Theme.shadowMargin + slack)

    // Each capsule is born from the side of the pill facing it: it starts a
    // bit smaller and shifted towards it. They do not pass behind the pill
    // because two stacked glasses get darker.
    Capsule {
        id: leftCap

        width: root.leftCapW
        x: root.px(root.center - root.pillW / 2 - root.gap - width + Motion.offsetAt(root.progress))
        // The side facing the pill.
        innerX: width

        LeftControls {
            id: left

            fake: root.fake
            output: root.screen.name
            x: root.pad
            y: root.pad
        }
    }
    Capsule {
        id: rightCap

        width: root.rightCapW
        x: root.px(root.center + root.pillW / 2 + root.gap - Motion.offsetAt(root.progress))
        innerX: 0

        RightControls {
            id: right

            x: root.pad
            y: root.pad
        }
    }

    Surface {
        id: pill

        width: root.pillW
        height: root.capH
        x: root.px(root.center - width / 2)
        y: root.fromEdge(root.edgeGap, height)
        radius: height / 2
        material: root.mix(Theme.material.thin, Theme.material.regular, root.fadeProgress)

        Clock {
            id: clock

            fake: root.fake
            width: implicitWidth
            height: implicitHeight
            x: Math.round((pill.width - width) / 2)
            y: Math.round((pill.height - height) / 2)
        }
    }

    component Capsule: Surface {
        id: capsule

        // x (in the capsule) of the end facing the pill: it grows from there.
        property real innerX: 0

        height: root.capH
        y: root.fromEdge(root.edgeGap, height)
        radius: height / 2
        material: Theme.material.regular
        opacity: root.fadeProgress
        enabled: root.revealed

        transform: Scale {
            origin.x: capsule.innerX
            origin.y: capsule.height / 2
            xScale: Motion.scaleAt(root.progress)
            yScale: xScale
        }
    }
}
