import QtQuick
import qs.motion
import qs.theme
import qs.services as Services

// A strip stuck to one screen edge with the crossing effect
// (cursor_edge.frag). `fire` turns it on at an edge and a height; four springs
// move it and, when done, it stays hidden (zero cost).
//
//     EdgeEffect { areaWidth: win.width; areaHeight: win.height }
//     strip.fire(0, 320, false)      left edge, 320 px from the top
//
// `echo` is the exit edge's echo: shorter and fainter, without sinking.
// The duration (Services.CursorFx.durationFactor) stretches the `response` of the
// four springs and keeps the damping: the membrane's bounce lasts longer but keeps its shape.
// reducedMotion: no movement, just the fade (the line stays in place,
// the wave at its radius).
ShaderEffect {
    id: root

    property real areaWidth
    property real areaHeight
    property int edgeIndex: 0
    property real along: 0
    property bool echo: false
    // The mode it started with: changing it in Settings doesn't cut off one that's still playing.
    property string playMode: "seam"

    readonly property bool busy: life.running || grow.running || sink.running || wave.running
    readonly property real fresh: life.value

    function fire(edge: int, alongPx: real, isEcho: bool) {
        playMode = Services.Settings.cursorMode;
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

    // Fades out slowly (no bounce).
    Spring {
        id: life
        token: lifeToken
        to: 0
        fade: true
        precision: 0.01
    }
    // The seam is born at the crossing point and opens along the edge.
    Spring {
        id: grow
        token: growToken
        to: 1
    }
    // The membrane sinks on crossing and comes back with the rebound of `bouncy`.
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

    readonly property bool seam: playMode === "seam" || playMode === "mixed"
    readonly property bool membrane: playMode === "membrane"
    readonly property bool cloth: membrane || (playMode === "mixed" && !echo)
    readonly property real sizeK: Services.CursorFx.sizeFactor
    readonly property real alphaK: Services.CursorFx.alphaFactor * (echo ? Theme.cursorFxEchoAlpha : 1)
    readonly property real sunk: Math.min(1, Math.abs(sink.value))

    // The strip: centered on the crossing along the edge, stuck to it.
    readonly property bool vertical: edgeIndex < 2
    readonly property real stripLength: 2 * (Math.max(Theme.cursorFxSeamHalf, Theme.cursorFxMembHalf) * sizeK + glow * 3)
    // Deep enough for the glow to die before the strip's edge, with size and intensity at max (the shader closes it too).
    readonly property real stripDepth: Math.max(Theme.cursorFxDepth * sizeK, (Theme.cursorFxMembInset + Theme.cursorFxMembDip) * sizeK + glow * 4)
    width: Math.round(vertical ? stripDepth : stripLength)
    height: Math.round(vertical ? stripLength : stripDepth)
    x: vertical ? (edgeIndex === 0 ? 0 : areaWidth - width) : Math.round(along - width / 2)
    y: vertical ? Math.round(along - height / 2) : (edgeIndex === 2 ? 0 : areaHeight - height)
    visible: busy

    // Uniforms of cursor_edge.frag.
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
    readonly property real hot: membrane || echo ? 0 : Theme.cursorFxHot * (playMode === "mixed" ? 1 - sunk : 1)
    readonly property real glow: Theme.cursorFxGlow * Services.CursorFx.glowFactor
    readonly property real waveAmt: playMode === "ripple" && !echo ? life.value * alphaK : 0
    readonly property real waveT: Math.max(0, Math.min(1, wave.value))
    readonly property real waveR: Theme.cursorFxWaveRadius * sizeK
    readonly property real waveInner: Theme.cursorFxWaveInner

    fragmentShader: Qt.resolvedUrl("cursor_edge.frag.qsb")
}
