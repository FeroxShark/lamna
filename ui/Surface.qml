import QtQuick
import qs.motion
import qs.services as Services
import qs.theme
import qs.vidrio as V

// El vidrio del shell: es qs.vidrio/Surface (vidrio/, el módulo que comparten
// otras configs de Quickshell; ver CLAUDE.md) con los colores del tema y los
// resortes de Motion. Misma API:
//
//     Surface {
//         material: Theme.material.thick
//         radius: Theme.radius.lg
//         Text { ... }
//     }
//
// material, radius, elevated, shadowStrength, outline, sheen, solid,
// solidOutline, refraction, compositorGlass y testCursor: ver
// vidrio/Surface.qml. `solidFloor` lo fija el shell con Gamer.solid: en modo
// gamer toda Surface pasa al sólido, sin shader ni textura. La sombra sobresale Theme.shadowMargin del item, así
// que la ventana tiene que dejarle ese lugar.
V.Surface {
    material: Theme.material.regular
    radius: Theme.radius.lg
    solidColor: Theme.gamerSurface
    solidOutline: Theme.gamerOutline
    // Modo gamer: todo el vidrio del shell pasa al sólido (sin shader).
    solidFloor: Services.Gamer.solid
    fadeResponse: Motion.reducedMotion ? Motion.reduced.response : Motion.smooth.response
    fadeDamping: Motion.reducedMotion ? Motion.reduced.dampingRatio : Motion.smooth.dampingRatio
    fadeExitFactor: Motion.reducedMotion ? 1 : Motion.exitFactor
}
