import QtQuick
import qs.motion
import qs.theme
import qs.services as Services

// Una franja pegada a un borde de la pantalla con el efecto del cruce
// (cursor_edge.frag). `fire` lo enciende en un borde y a una altura; lo
// mueven cuatro resortes y, al terminar, queda oculto (cero costo).
//
//     Efecto { areaWidth: win.width; areaHeight: win.height }
//     efecto.fire(0, 320, false)     borde izquierdo, a 320 px de arriba
//
// `echo` es el eco del borde de salida: más corto y tenue, sin hundirse.
// La duración (Services.CursorFx.durationFactor) estira el `response` de los
// cuatro resortes y deja el amortiguamiento: el rebote de la membrana dura
// más pero conserva su forma.
// reducedMotion: sin movimiento, solo el fade (la línea queda en su sitio,
// la onda en su radio).
ShaderEffect {
    id: root

    property real areaWidth
    property real areaHeight
    property int edgeIndex: 0
    property real along: 0
    property bool echo: false
    // El modo con que arrancó: cambiarlo en la Configuración no corta uno
    // que está sonando.
    property string playMode: "costura"

    readonly property bool busy: life.running || grow.running || sink.running || wave.running
    readonly property real fresh: life.value

    function fire(edge: int, alongPx: real, isEcho: bool) {
        playMode = Services.Ajustes.cursorMode;
        edgeIndex = edge;
        along = alongPx;
        echo = isEcho;
        life.jump(1);
        grow.jump(0);
        wave.jump(0);
        sink.jump(isEcho ? 0 : 1);
    }

    SpringToken {
        id: lifeToken

        response: Motion.cursorFade.response * Services.CursorFx.durationFactor
        dampingRatio: Motion.cursorFade.dampingRatio
    }
    SpringToken {
        id: growToken

        response: Motion.smooth.response * Services.CursorFx.durationFactor
        dampingRatio: Motion.smooth.dampingRatio
    }
    SpringToken {
        id: sinkToken

        response: Motion.bouncy.response * Services.CursorFx.durationFactor
        dampingRatio: Motion.bouncy.dampingRatio
    }

    // Se apaga lento (sin rebote).
    Spring {
        id: life
        token: lifeToken
        to: 0
        fade: true
        precision: 0.01
    }
    // La costura nace en el punto de cruce y se abre a lo largo del borde.
    Spring {
        id: grow
        token: growToken
        to: 1
    }
    // La membrana se hunde al cruzar y vuelve con el rebote de `bouncy`.
    Spring {
        id: sink
        token: sinkToken
        to: 0
        precision: 0.005
    }
    Spring {
        id: wave
        token: growToken
        to: 1
    }

    readonly property bool seam: playMode === "costura" || playMode === "mixto"
    readonly property bool membrane: playMode === "membrana"
    readonly property bool cloth: membrane || (playMode === "mixto" && !echo)
    readonly property real sizeK: Services.CursorFx.sizeFactor
    readonly property real alphaK: Services.CursorFx.alphaFactor * (echo ? Theme.cursorFxEchoAlpha : 1)
    readonly property real sunk: Math.min(1, Math.abs(sink.value))

    // La franja: centrada en el cruce a lo largo del borde, pegada a él.
    readonly property bool vertical: edgeIndex < 2
    readonly property real stripLength: 2 * (Math.max(Theme.cursorFxSeamHalf, Theme.cursorFxMembHalf) * sizeK + glow * 3)
    // Hondo como para que el resplandor muera antes del borde de la franja,
    // con tamaño e intensidad al máximo (el shader además lo cierra).
    readonly property real stripDepth: Math.max(Theme.cursorFxDepth * sizeK, (Theme.cursorFxMembInset + Theme.cursorFxMembDip) * sizeK + glow * 4)
    width: Math.round(vertical ? stripDepth : stripLength)
    height: Math.round(vertical ? stripLength : stripDepth)
    x: vertical ? (edgeIndex === 0 ? 0 : areaWidth - width) : Math.round(along - width / 2)
    y: vertical ? Math.round(along - height / 2) : (edgeIndex === 2 ? 0 : areaHeight - height)
    visible: busy

    // Uniforms de cursor_edge.frag.
    readonly property size size: Qt.size(width, height)
    readonly property color color: Services.CursorFx.color
    readonly property real edge: edgeIndex
    readonly property real lineAmt: {
        if (seam)
            return life.value * alphaK;
        if (membrane && !echo)
            return alphaK * (Motion.reducedMotion ? life.value : Math.min(1, sunk * 1.4));
        return 0;
    }
    readonly property real inset: membrane ? Theme.cursorFxMembInset * sizeK : 0
    readonly property real dip: cloth ? sink.value * Theme.cursorFxMembDip * sizeK : 0
    readonly property real sigma: Theme.cursorFxMembSigma * sizeK
    readonly property real reach: membrane ? Theme.cursorFxMembHalf * sizeK : Math.max(1, Theme.cursorFxSeamHalf * sizeK * grow.value * (echo ? Theme.cursorFxEchoLength : 1))
    readonly property real thick: membrane ? Theme.cursorFxMembWidth : Theme.cursorFxSeamWidth
    readonly property real hot: membrane || echo ? 0 : Theme.cursorFxHot * (playMode === "mixto" ? 1 - sunk : 1)
    readonly property real glow: Theme.cursorFxGlow * Services.CursorFx.glowFactor
    readonly property real waveAmt: playMode === "onda" && !echo ? life.value * alphaK : 0
    readonly property real waveT: Math.max(0, Math.min(1, wave.value))
    readonly property real waveR: Theme.cursorFxWaveRadius * sizeK
    readonly property real waveInner: Theme.cursorFxWaveInner

    fragmentShader: Qt.resolvedUrl("cursor_edge.frag.qsb")
}
