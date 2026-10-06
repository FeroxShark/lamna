pragma Singleton

import QtQuick
import Quickshell

// Único lugar donde viven los números de movimiento (SMOOTHNESS §3).
// Fuera de este archivo no se escribe ninguna duración, curva ni resorte.
Singleton {
    id: root

    // --- Control global (§3.7) -------------------------------------------

    // 1.0 normal; slowScale = cámara lenta de debug. Afecta a todo: resortes,
    // duraciones y stagger.
    property real speedScale: 1.0
    readonly property real slowScale: 0.1
    // Reemplaza el movimiento por fades cortos.
    property bool reducedMotion: false

    // Hay al menos un resorte moviéndose. Sirve para encolar datos que llegan
    // en medio de una animación (§2) y para medir frames perdidos (§8).
    readonly property bool busy: activeSprings > 0
    property int activeSprings: 0

    // --- Resortes (§3.1) --------------------------------------------------

    // hover, press, toggles, chips
    readonly property SpringToken snappy: SpringToken { response: 0.25; dampingRatio: 0.90 }
    // popups, paneles, menús
    readonly property SpringToken smooth: SpringToken { response: 0.35; dampingRatio: 0.88 }
    // transiciones grandes, overlays
    readonly property SpringToken gentle: SpringToken { response: 0.50; dampingRatio: 0.85 }
    // deleite puntual; máximo uno visible a la vez
    readonly property SpringToken bouncy: SpringToken { response: 0.40; dampingRatio: 0.72 }

    // Salidas (§3.4): ~70 % del response de la entrada y sin rebote.
    readonly property real exitFactor: 0.7
    readonly property SpringToken snappyExit: SpringToken { response: root.snappy.response * root.exitFactor }
    readonly property SpringToken smoothExit: SpringToken { response: root.smooth.response * root.exitFactor }
    readonly property SpringToken gentleExit: SpringToken { response: root.gentle.response * root.exitFactor }

    // Hover (§4): el leave es un poco más lento que el enter y sin rebote.
    readonly property SpringToken hoverLeave: SpringToken { response: root.smooth.response }

    // Lo que usan los resortes de opacidad cuando reducedMotion está activo.
    readonly property SpringToken reduced: SpringToken { response: root.microMs / 1000 }

    // --- Curvas y duraciones para lo no interactivo (§3.1) ----------------

    // Para `easing.type: Easing.BezierSpline` + `easing.bezierCurve`.
    readonly property list<real> curveEnter: [0.2, 0, 0, 1, 1, 1]
    readonly property list<real> curveExit: [0.3, 0, 1, 1, 1, 1]

    // Valores base en ms, dentro de los rangos de §3.1.
    property int microMs: 120
    property int standardMs: 250
    property int largeMs: 400
    // Los que se usan en `duration:` (ya traen el speedScale).
    readonly property int micro: scaled(microMs)
    readonly property int standard: scaled(standardMs)
    readonly property int large: scaled(largeMs)

    // --- Geometría de entradas, salidas y feedback (§3.4, §3.5, §4) --------

    readonly property real enterScale: 0.96
    readonly property real exitScale: 0.97
    readonly property real enterOffset: 8
    readonly property real pressScale: 0.97
    // Stagger en listas: los primeros staggerMax items escalonados, el resto junto.
    property int staggerMs: 20
    readonly property int staggerMax: 6

    // --- Helpers ----------------------------------------------------------

    readonly property real timeScale: Math.max(0.01, speedScale)
    // Un frame más largo que esto se integra como si hubiera durado esto: ante
    // un tirón la animación se atrasa en vez de saltar.
    readonly property real maxFrameTime: 1 / 30

    function scaled(ms: real): int {
        return Math.round(ms / timeScale);
    }

    // Demora de entrada del item `index` de una lista.
    function stagger(index: int): int {
        return scaled(Math.min(index, staggerMax) * staggerMs);
    }

    // De progreso (0 = cerrado, 1 = abierto) a escala y desplazamiento de
    // entrada. Con reducedMotion no hay movimiento: queda solo el fade.
    function scaleAt(progress: real): real {
        return reducedMotion ? 1 : enterScale + (1 - enterScale) * progress;
    }
    function offsetAt(progress: real): real {
        return reducedMotion ? 0 : enterOffset * (1 - progress);
    }
    // De progreso de press (0 = suelto, 1 = presionado) a escala.
    function pressAt(progress: real): real {
        return reducedMotion ? 1 : 1 - (1 - pressScale) * progress;
    }
}
