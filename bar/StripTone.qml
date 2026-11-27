import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.debug
import qs.motion
import qs.theme

// The color of the line (floating mode of the pill, see Bar): solid, and the
// continuous inverse of what is behind it, like the iPhone home bar (Ferox's
// request 2026-10-07): a gray between Theme.stripDark and Theme.stripLight,
// white over black, dark over white, and over a gray the one with most
// contrast. There is a side (`light`, with hysteresis) and within the side
// the gray follows the luminance with a `gentle` transition. Plus a 1 px
// border of the opposite tone, inside (Theme.stripBorder, 0 turns it off).
//
// How it looks at what is behind, while `active`:
//
//   1. ScreencopyView captures ONE frame of the monitor (not live: live the
//      compositor would copy the screen at 200 Hz).
//   2. ShaderEffectSource crops `band`: the rect of the line (`strip`)
//      enlarged by Theme.stripSampleMargin to the sides and below, in monitor
//      pixels, unscaled.
//   3. grabToImage lowers it into an image of the same size (about 300 × 6).
//   4. A Canvas of that size reads the pixels, except those of the line
//      itself (the capture includes it: looking at it would be looking at
//      itself), and builds the luminance histogram: the median and the
//      percentiles Theme.stripPercentile and 1 - Theme.stripPercentile
//      (`lo`, `hi`).
//
// Before, the whole resting pill was averaged (36 px below the line): over a
// black wallpaper with a white area right behind the line, the black below
// won and the line came out white on white.
//
// All that every Motion.stripSampleMs (2 Hz), and again when the windows
// change (`resample()`). With the pill unfolded nothing is sampled: `active`
// sets it to false. The steps are separated by a frame or two (`stepMs`)
// because capture, texture and read are asynchronous and give no notice:
// between captureFrame and the next frame there is no signal.
//
// The side (`sideFor`): the light one works if the lightest behind (`hi`)
// stays below Theme.stripLumaLow, the dark one if the darkest (`lo`) stays
// above Theme.stripLumaHigh; to stay on the current side the other threshold
// is enough (hysteresis: a gray wallpaper does not make it jump). If only
// one works, that one. If neither (mixed area, black and white behind) the
// dark one wins, unless the light one contrasts clearly more: dark over
// white is visible, and over black its light border draws it; light over
// white disappears. The gray, within the side, is `grayFor`: 1 - the median,
// pushed to the end of the side until it is Theme.stripContrast away from
// the limiting percentile (`hi` for the light one, `lo` for the dark one):
// over a middle gray it gives almost the end.
Item {
    id: root

    required property ShellScreen screen
    // The line, in monitor coordinates.
    property rect strip
    // What is sampled: the line enlarged by Theme.stripSampleMargin, in
    // whole pixels and inside the monitor.
    readonly property rect band: {
        const m = Theme.stripSampleMargin;
        const x0 = Math.max(0, Math.floor(strip.x) - m);
        const y0 = Math.max(0, Math.floor(strip.y) - m);
        const x1 = Math.min(screen.width, Math.ceil(strip.x + strip.width) + m);
        const y1 = Math.min(screen.height, Math.ceil(strip.y + strip.height) + m);
        return Qt.rect(x0, y0, Math.max(1, x1 - x0), Math.max(1, y1 - y0));
    }
    // Samples (the pill is collapsed).
    property bool active: false

    // true = light side (dark background).
    property bool light: true
    // Last measured luminance (the median), 0..1 (-1 = none yet), and its
    // end percentiles.
    property real luma: -1
    property real lumaLo: -1
    property real lumaHi: -1
    // Pixels of the last sample (without those of the line).
    property int pixels: 0
    // Target gray of the line, 0 = stripDark, 1 = stripLight. It moves only
    // if the new sample shifts it more than Theme.stripGrayStep: the noise
    // between samples does not set the spring going.
    property real gray: 1
    // Samples taken, and how long the last one took end to end (ms, from
    // captureFrame to the read).
    property int samples: 0
    property int lastMs: 0
    readonly property color color: Qt.rgba(root.mix(Theme.stripDark.r, Theme.stripLight.r), root.mix(Theme.stripDark.g, Theme.stripLight.g), root.mix(Theme.stripDark.b, Theme.stripLight.b), 1)
    // The border: the opposite tone mixed over that of the line with the
    // alpha of Theme.stripBorder, already resolved and opaque (a translucent
    // Rectangle border shows what is behind, not the fill).
    readonly property color borderColor: Qt.rgba(root.over(color.r, Theme.stripDark.r + Theme.stripLight.r - color.r), root.over(color.g, Theme.stripDark.g + Theme.stripLight.g - color.g), root.over(color.b, Theme.stripDark.b + Theme.stripLight.b - color.b), 1)
    readonly property int borderWidth: Theme.stripBorder > 0 ? Theme.edgeWidth : 0
    readonly property bool animating: tone.running

    // Pixels of the read: the rows of `band` one by one (the line is
    // Theme.strip tall), and of the columns one every `probeStep` (no mixing:
    // the band goes without smoothing). getImageData creates one object per
    // value: with the whole band (about 1500 pixels) the read reached 5 ms.
    readonly property int probeStep: 8
    readonly property int probeW: Math.ceil(band.width / probeStep)
    readonly property int probeH: band.height
    // Between one step and the next: a couple of frames at 60 Hz. Does
    // not follow speedScale (microMs, not micro): it is waiting, not
    // motion.
    readonly property int stepMs: Motion.microMs

    function mix(a: real, b: real): real {
        return a + (b - a) * Math.max(0, Math.min(1, tone.value));
    }

    // Mixes `top` over `base` with the border alpha.
    function over(base: real, top: real): real {
        return base + (top - base) * Theme.stripBorder;
    }

    // The side for a sample with percentiles `lo` and `hi`, being now on
    // side `lightNow` (see above).
    function sideFor(lo: real, hi: real, lightNow: bool): bool {
        const canLight = hi < (lightNow ? Theme.stripLumaHigh : Theme.stripLumaLow);
        const canDark = lo > (lightNow ? Theme.stripLumaHigh : Theme.stripLumaLow);
        if (canLight !== canDark)
            return canLight;
        if (canLight)
            return lightNow;
        return 1 - hi > lo + Theme.stripLumaHigh - Theme.stripLumaLow;
    }

    // The gray (0..1) for median `mid` of side `lightSide`: the inverse, and
    // never closer than Theme.stripContrast to the limiting percentile.
    function grayFor(mid: real, lo: real, hi: real, lightSide: bool): real {
        const inv = 1 - mid;
        const g = lightSide ? Math.max(inv, hi + Theme.stripContrast) : Math.min(inv, lo - Theme.stripContrast);
        return Math.max(0, Math.min(1, g));
    }

    // Samples again now (the windows changed). If not active it does
    // nothing.
    function resample() {
        if (active)
            ticker.restart();
    }

    function describe(): string {
        return `line=${light ? "light" : "dark"} gray=${gray.toFixed(3)} border=${Theme.stripBorder} luma=${luma < 0 ? "-" : luma.toFixed(3)} lo=${lumaLo < 0 ? "-" : lumaLo.toFixed(3)} hi=${lumaHi < 0 ? "-" : lumaHi.toFixed(3)} franja=${band.x},${band.y},${band.width}x${band.height} pixels=${pixels} samples=${samples} sampleMs=${lastMs} step=${_step} capture=${shot.hasContent ? shot.sourceSize.width + "x" + shot.sourceSize.height : "no"}`;
    }

    width: 0
    height: 0

    Spring {
        id: tone
        objectName: "rayita.tono"
        token: Motion.gentle
        to: root.gray
        fade: true
    }

    Timer {
        id: ticker
        interval: Motion.stripSampleMs
        repeat: true
        running: root.active
        triggeredOnStart: true
        onTriggered: root._start()
    }

    // --- The sequence
    // ----------------------------------------------------------

    // 0 = idle, 1 = waiting for the capture, 2 = waiting for the texture,
    // 3 = waiting for the read.
    property int _step: 0
    property real _t0: 0
    property var _grab: null
    // The luminance histogram (0..255), reused from sample to sample.
    readonly property var _hist: new Uint32Array(256)

    function _start() {
        if (_step !== 0)
            return;
        _t0 = Date.now();
        _step = 1;
        shot.captureFrame();
        stepTimer.restart();
    }

    Timer {
        id: stepTimer
        interval: root.stepMs
        onTriggered: root._next()
    }

    function _next() {
        if (_step === 1) {
            if (!shot.hasContent) {
                // The capture did not arrive (or the compositor does not
                // give it): it is dropped, and the next tick tries again.
                _step = 0;
                return;
            }
            _step = 2;
            bandSource.scheduleUpdate();
            stepTimer.restart();
        } else if (_step === 2) {
            // Without a window (an old instance, on reload) grabToImage
            // only leaves a warning.
            _step = 3;
            if (!bandSource.Window.window || !bandSource.grabToImage(result => root._read(result), Qt.size(probeW, probeH)))
                _step = 0;
        }
    }

    // A Canvas is the only thing in QML that reads pixels. If the image
    // is already there (grabToImage leaves it in memory: synchronous
    // load) `imageLoaded` is not emitted, so it is read right here;
    // otherwise, when it arrives.
    function _read(result: var) {
        _grab = result;
        probe.loadImage(result.url);
        if (probe.isImageLoaded(result.url))
            _measure();
        else if (probe.isImageError(result.url))
            _finish();
    }

    function _measure() {
        if (!_grab)
            return;
        const t0 = Debug.mark();
        const ctx = probe.getContext("2d");
        ctx.drawImage(_grab.url, 0, 0, probe.width, probe.height);
        const w = probe.width;
        const h = probe.height;
        // The line, in read pixels: those are itself. Only the rects around
        // are read.
        const k = w / band.width;
        const sx0 = Math.max(0, Math.min(w, Math.floor((strip.x - band.x) * k)));
        const sy0 = Math.max(0, Math.min(h, Math.floor(strip.y) - band.y));
        const sx1 = Math.max(sx0, Math.min(w, Math.ceil((strip.x + strip.width - band.x) * k)));
        const sy1 = Math.max(sy0, Math.min(h, Math.ceil(strip.y + strip.height) - band.y));
        const parts = [[0, 0, w, sy0], [0, sy1, w, h - sy1], [0, sy0, sx0, sy1 - sy0], [sx1, sy0, w - sx1, sy1 - sy0]];
        const hist = _hist;
        hist.fill(0);
        let n = 0;
        for (const [px, py, pw, ph] of parts) {
            if (pw <= 0 || ph <= 0)
                continue;
            const d = ctx.getImageData(px, py, pw, ph).data;
            for (let i = 0; i < d.length; i += 4)
                hist[Math.round(0.2126 * d[i] + 0.7152 * d[i + 1] + 0.0722 * d[i + 2])] += 1;
            n += pw * ph;
        }
        pixels = n;
        if (n === 0) {
            _finish();
            return;
        }
        const pct = p => {
            const target = p * (n - 1);
            let acc = 0;
            for (let v = 0; v < 256; v++) {
                acc += hist[v];
                if (acc > target)
                    return v / 255;
            }
            return 1;
        };
        const lo = pct(Theme.stripPercentile);
        const mid = pct(0.5);
        const hi = pct(1 - Theme.stripPercentile);
        luma = mid;
        lumaLo = lo;
        lumaHi = hi;
        light = sideFor(lo, hi, light);
        const g = grayFor(mid, lo, hi, light);
        if (samples === 0 || Math.abs(g - gray) > Theme.stripGrayStep)
            gray = g;
        // The first time there is nothing to transition: it starts at the
        // color it should.
        if (samples === 0)
            tone.jump(gray);
        samples += 1;
        lastMs = Date.now() - _t0;
        Debug.elapsed("rayita.leer", t0, "");
        _finish();
    }

    function _finish() {
        if (_grab) {
            probe.unloadImage(_grab.url);
            _grab = null;
        }
        _step = 0;
    }

    // Monitor capture. Hidden by `hideSource` of the ShaderEffectSource:
    // it is drawn only inside the band texture.
    ScreencopyView {
        id: shot
        captureSource: root.screen
        live: false
        paintCursor: false
        // Without this the item measures -1: the band texture would come out
        // 0×0.
        width: sourceSize.width
        height: sourceSize.height
    }

    // The band, pixel by pixel. Outside the window (y = height): grabToImage
    // needs a visible item, and here it is not seen.
    ShaderEffectSource {
        id: bandSource
        y: root.parent ? root.parent.height : 0
        width: root.band.width
        height: root.band.height
        sourceItem: shot
        sourceRect: root.band
        live: false
        hideSource: true
        smooth: false
    }

    Canvas {
        id: probe
        y: root.parent ? root.parent.height : 0
        width: root.probeW
        height: root.probeH
        renderStrategy: Canvas.Immediate
        renderTarget: Canvas.Image
        onImageLoaded: root._measure()
    }
}
