import QtQuick
import qs.motion
import qs.theme
import qs.ui

// A pill of the lock screen info (LockView): glass as tall as the bar pill
// (Theme.lockChipHeight), with whatever it holds. It enters and leaves with its
// width (which includes the gap to the next one, clipped) and a fade, so the
// others in the row slide over gradually; if what is inside changes, the width
// follows.
//
//     LockChip { active: hasData; Row { ... } }
Item {
    id: chip

    property bool active: false
    default property alias content: inside.data
    readonly property real shown: Math.max(0, Math.min(1, chipIn.value))

    width: Math.max(0, chipW.value)
    height: Theme.lockChipHeight
    visible: shown > 0
    clip: chipW.running

    Spring {
        id: chipIn
        token: chip.active ? Motion.smooth : Motion.smoothExit
        fade: true
        to: chip.active ? 1 : 0
    }
    Spring {
        id: chipW
        token: Motion.smooth
        to: chip.active ? inside.childrenRect.width + Theme.space.md * 2 + Theme.space.sm : 0
    }

    Surface {
        x: Theme.space.sm / 2
        width: inside.childrenRect.width + Theme.space.md * 2
        height: parent.height
        radius: height / 2
        material: Theme.material.thick
        outline: Theme.outline
        sheen: Theme.sheen
        opacity: chip.shown
        scale: Motion.scaleAt(chip.shown)

        Item {
            id: inside

            x: Theme.space.md
            y: Math.round((parent.height - childrenRect.height) / 2)
            width: childrenRect.width
            height: childrenRect.height
        }
    }
}
