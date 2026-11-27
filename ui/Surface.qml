import QtQuick
import qs.motion
import qs.services as Services
import qs.theme
import qs.glass as V

// The shell's glass: qs.glass/Surface (glass/, the module other Quickshell
// configs share; see CLAUDE.md) with the theme colors and Motion's springs.
// Same API:
//
//     Surface {
//         material: Theme.material.thick
//         radius: Theme.radius.lg
//         Text { ... }
//     }
//
// material, radius, elevated, shadowStrength, outline, sheen, solid,
// solidOutline, refraction, compositorGlass and testCursor: see
// glass/Surface.qml. `solidFloor` is set by the shell with Gamer.solid: in
// gamer mode every Surface goes solid, with no shader or texture. The shadow
// sticks out Theme.shadowMargin from the item, so the window has to leave room
// for it.
V.Surface {
    material: Theme.material.regular
    radius: Theme.radius.lg
    solidColor: Theme.gamerSurface
    solidOutline: Theme.gamerOutline
    // Gamer mode: all the shell's glass goes solid (no shader).
    solidFloor: Services.Gamer.solid
    fadeResponse: Motion.reducedMotion ? Motion.reduced.response : Motion.smooth.response
    fadeDamping: Motion.reducedMotion ? Motion.reduced.dampingRatio : Motion.smooth.dampingRatio
    fadeExitFactor: Motion.reducedMotion ? 1 : Motion.exitFactor
}
