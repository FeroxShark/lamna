import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.debug
import qs.motion
import qs.theme

// El color de la rayita (modo flotante de la pastilla, ver Barra): sólido, y
// el inverso continuo de lo que tiene detrás, como la barra de inicio del
// iPhone (pedido de Ferox 2026-10-07): un gris entre Theme.stripDark y
// Theme.stripLight, blanco sobre negro, oscuro sobre blanco, y sobre un gris
// el que más contraste. Hay un lado (`light`, con histéresis) y adentro del
// lado el gris sigue a la luminancia con una transición `gentle`. Además un
// borde de 1 px del tono contrario, por adentro (Theme.stripBorder, 0 lo
// apaga).
//
// Cómo mira qué hay detrás, mientras `active`:
//
//   1. ScreencopyView captura UN frame del monitor (no en vivo: en vivo el
//      compositor copiaría la pantalla a 200 Hz).
//   2. ShaderEffectSource recorta `band`: el rect de la rayita (`strip`)
//      agrandado Theme.stripSampleMargin a los costados y abajo, en píxeles
//      del monitor, sin escalar.
//   3. grabToImage lo baja a una imagen del mismo tamaño (unos 300 × 6).
//   4. Un Canvas de ese tamaño lee los píxeles, salvo los de la rayita
//      misma (la captura la incluye: mirarla sería mirarse), y arma el
//      histograma de luminancia: la mediana y los percentiles
//      Theme.stripPercentile y 1 - Theme.stripPercentile (`lo`, `hi`).
//
// Antes se promediaba la pastilla en reposo entera (36 px por debajo de la
// rayita): sobre un fondo negro con una zona blanca justo detrás de la
// rayita ganaba el negro de abajo y la rayita salía blanca sobre blanco.
//
// Todo eso cada Motion.stripSampleMs (2 Hz), y de nuevo cuando cambian las
// ventanas (`resample()`). Con la pastilla desplegada no se muestrea nada:
// `active` lo pone en false. Los pasos van separados por un frame o dos
// (`stepMs`) porque la captura, la textura y la lectura son asíncronas y no
// avisan: entre captureFrame y el frame siguiente no hay señal.
//
// El lado (`sideFor`): la clara sirve si lo más claro de atrás (`hi`) queda
// por debajo de Theme.stripLumaLow, la oscura si lo más oscuro (`lo`) queda
// por encima de Theme.stripLumaHigh; para quedarse del lado en que está
// alcanza con el otro umbral (histéresis: un fondo gris no la hace saltar).
// Si sirve uno solo, ese. Si no sirve ninguno (zona mixta, negro y blanco
// detrás) gana la oscura, salvo que la clara contraste claramente más: la
// oscura contra lo blanco se ve, y contra lo negro la dibuja su borde
// claro; la clara sobre lo blanco desaparece. El gris, adentro del lado, es
// `grayFor`: 1 - la mediana, empujado hacia el extremo del lado hasta
// quedar a Theme.stripContrast del percentil que lo limita (`hi` para la
// clara, `lo` para la oscura): sobre un gris medio da casi el extremo.
Item {
    id: root

    required property ShellScreen screen
    // La rayita, en coordenadas del monitor.
    property rect strip
    // Lo que se muestrea: la rayita agrandada Theme.stripSampleMargin, en
    // píxeles enteros y adentro del monitor.
    readonly property rect band: {
        const m = Theme.stripSampleMargin;
        const x0 = Math.max(0, Math.floor(strip.x) - m);
        const y0 = Math.max(0, Math.floor(strip.y) - m);
        const x1 = Math.min(screen.width, Math.ceil(strip.x + strip.width) + m);
        const y1 = Math.min(screen.height, Math.ceil(strip.y + strip.height) + m);
        return Qt.rect(x0, y0, Math.max(1, x1 - x0), Math.max(1, y1 - y0));
    }
    // Muestrea (la pastilla está replegada).
    property bool active: false

    // true = del lado claro (fondo oscuro).
    property bool light: true
    // Última luminancia medida (la mediana), 0..1 (-1 = todavía ninguna),
    // y sus percentiles de los extremos.
    property real luma: -1
    property real lumaLo: -1
    property real lumaHi: -1
    // Píxeles de la última muestra (sin los de la rayita).
    property int pixels: 0
    // Gris destino de la rayita, 0 = stripDark, 1 = stripLight. Se mueve
    // solo si la muestra nueva lo corre más de Theme.stripGrayStep: el ruido
    // de una muestra a otra no pone el resorte a andar.
    property real gray: 1
    // Muestras tomadas, y lo que tardó la última de punta a punta (ms, de
    // captureFrame a la lectura).
    property int samples: 0
    property int lastMs: 0
    readonly property color color: Qt.rgba(root.mix(Theme.stripDark.r, Theme.stripLight.r), root.mix(Theme.stripDark.g, Theme.stripLight.g), root.mix(Theme.stripDark.b, Theme.stripLight.b), 1)
    // El borde: el tono contrario mezclado sobre el de la rayita con el alfa
    // de Theme.stripBorder, ya resuelto y opaco (un borde translúcido de
    // Rectangle deja ver lo de atrás, no el relleno).
    readonly property color borderColor: Qt.rgba(root.over(color.r, Theme.stripDark.r + Theme.stripLight.r - color.r), root.over(color.g, Theme.stripDark.g + Theme.stripLight.g - color.g), root.over(color.b, Theme.stripDark.b + Theme.stripLight.b - color.b), 1)
    readonly property int borderWidth: Theme.stripBorder > 0 ? Theme.edgeWidth : 0
    readonly property bool animating: tone.running

    // Píxeles de la lectura: las filas de `band` una a una (la rayita mide
    // Theme.strip), y de las columnas una de cada `probeStep` (sin mezclar: la franja
    // va sin suavizado). getImageData crea un objeto por valor: con la
    // franja entera (unos 1500 píxeles) la lectura llegaba a 5 ms.
    readonly property int probeStep: 8
    readonly property int probeW: Math.ceil(band.width / probeStep)
    readonly property int probeH: band.height
    // Entre un paso y el siguiente: un par de frames a 60 Hz. No sigue a
    // speedScale (microMs, no micro): es espera, no movimiento.
    readonly property int stepMs: Motion.microMs

    function mix(a: real, b: real): real {
        return a + (b - a) * Math.max(0, Math.min(1, tone.value));
    }

    // Mezcla `top` sobre `base` con el alfa del borde.
    function over(base: real, top: real): real {
        return base + (top - base) * Theme.stripBorder;
    }

    // El lado para una muestra con percentiles `lo` y `hi`, estando ahora
    // del lado `lightNow` (ver arriba).
    function sideFor(lo: real, hi: real, lightNow: bool): bool {
        const canLight = hi < (lightNow ? Theme.stripLumaHigh : Theme.stripLumaLow);
        const canDark = lo > (lightNow ? Theme.stripLumaHigh : Theme.stripLumaLow);
        if (canLight !== canDark)
            return canLight;
        if (canLight)
            return lightNow;
        return 1 - hi > lo + Theme.stripLumaHigh - Theme.stripLumaLow;
    }

    // El gris (0..1) para la mediana `mid` del lado `lightSide`: el inverso,
    // y nunca a menos de Theme.stripContrast del percentil que lo limita.
    function grayFor(mid: real, lo: real, hi: real, lightSide: bool): real {
        const inv = 1 - mid;
        const g = lightSide ? Math.max(inv, hi + Theme.stripContrast) : Math.min(inv, lo - Theme.stripContrast);
        return Math.max(0, Math.min(1, g));
    }

    // Vuelve a muestrear ya (las ventanas cambiaron). Si no está activo no
    // hace nada.
    function resample() {
        if (active)
            ticker.restart();
    }

    function describe(): string {
        return `rayita=${light ? "clara" : "oscura"} gris=${gray.toFixed(3)} borde=${Theme.stripBorder} luminancia=${luma < 0 ? "-" : luma.toFixed(3)} lo=${lumaLo < 0 ? "-" : lumaLo.toFixed(3)} hi=${lumaHi < 0 ? "-" : lumaHi.toFixed(3)} franja=${band.x},${band.y},${band.width}x${band.height} pixeles=${pixels} muestras=${samples} muestreoMs=${lastMs} paso=${_step} captura=${shot.hasContent ? shot.sourceSize.width + "x" + shot.sourceSize.height : "no"}`;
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

    // --- La secuencia ----------------------------------------------------------

    // 0 = quieto, 1 = esperando la captura, 2 = esperando la textura, 3 =
    // esperando la lectura.
    property int _step: 0
    property real _t0: 0
    property var _grab: null
    // El histograma de luminancia (0..255), reusado de muestra en muestra.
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
                // La captura no llegó (o el compositor no la da): se suelta,
                // y el próximo tick vuelve a intentar.
                _step = 0;
                return;
            }
            _step = 2;
            bandSource.scheduleUpdate();
            stepTimer.restart();
        } else if (_step === 2) {
            // Sin ventana (una instancia vieja, al recargar) grabToImage
            // solo deja un warning.
            _step = 3;
            if (!bandSource.Window.window || !bandSource.grabToImage(result => root._read(result), Qt.size(probeW, probeH)))
                _step = 0;
        }
    }

    // Un Canvas es lo único de QML que lee píxeles. Si la imagen ya está
    // (grabToImage la deja en memoria: carga sincrónica) `imageLoaded` no
    // sale, así que se lee acá mismo; si no, al llegar.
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
        // La rayita, en píxeles de la lectura: esos son ella misma. Se leen
        // solo los rects de alrededor.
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
        // La primera vez no hay nada que transicionar: arranca en el color
        // que corresponde.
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

    // Captura del monitor. Oculta por `hideSource` del ShaderEffectSource:
    // se dibuja solo adentro de la textura de la franja.
    ScreencopyView {
        id: shot
        captureSource: root.screen
        live: false
        paintCursor: false
        // Sin esto el item mide -1: la textura de la franja saldría de 0×0.
        width: sourceSize.width
        height: sourceSize.height
    }

    // La franja, píxel a píxel. Afuera de la ventana (y = alto): grabToImage
    // necesita un item visible, y acá no se ve.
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
