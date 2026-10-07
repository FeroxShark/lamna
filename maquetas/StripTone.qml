import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.debug
import qs.motion
import qs.theme

// El color de la rayita (modo flotante de la pastilla, ver Barra): sólido, y
// el que contraste con lo que tiene detrás. Oscuro (Theme.stripDark) sobre
// una ventana clara, claro (Theme.stripLight) sobre una oscura, con una
// transición `gentle` entre los dos.
//
// Cómo mira qué hay detrás, mientras `active`:
//
//   1. ScreencopyView captura UN frame del monitor (no en vivo: en vivo el
//      compositor copiaría la pantalla a 200 Hz).
//   2. ShaderEffectSource recorta la franja `band` (la pastilla en reposo,
//      debajo de la rayita) con mipmaps.
//   3. grabToImage la reduce a `probeW` × `probeH` píxeles: con mipmaps cada
//      uno es un promedio de su zona.
//   4. Un Canvas de ese tamaño lee los píxeles y saca la luminancia media.
//
// Todo eso cada Motion.stripSampleMs (2 Hz), y de nuevo cuando cambian las
// ventanas (`resample()`). Con la pastilla desplegada no se muestrea nada:
// `active` lo pone en false. Los pasos van separados por un frame o dos
// (`stepMs`) porque la captura, la textura y la lectura son asíncronas y no
// avisan: entre captureFrame y el frame siguiente no hay señal.
//
// Histéresis: pasa a clara cuando la luminancia baja de Theme.stripLumaLow y
// a oscura cuando sube de Theme.stripLumaHigh. En el medio se queda como
// está: un fondo gris no la hace parpadear.
Item {
    id: root

    required property ShellScreen screen
    // Franja a muestrear, en coordenadas del monitor.
    property rect band
    // Muestrea (la pastilla está replegada).
    property bool active: false

    // true = rayita clara (fondo oscuro).
    property bool light: true
    // Última luminancia medida, 0..1 (-1 = todavía ninguna).
    property real luma: -1
    // Muestras tomadas, y lo que tardó la última de punta a punta (ms, de
    // captureFrame a la lectura).
    property int samples: 0
    property int lastMs: 0
    readonly property color color: Qt.rgba(root.mix(Theme.stripDark.r, Theme.stripLight.r), root.mix(Theme.stripDark.g, Theme.stripLight.g), root.mix(Theme.stripDark.b, Theme.stripLight.b), 1)
    readonly property bool animating: tone.running

    // Píxeles de la lectura: pocos, que ya vienen promediados.
    readonly property int probeW: 8
    readonly property int probeH: 2
    // Entre un paso y el siguiente: un par de frames a 60 Hz. No sigue a
    // speedScale (microMs, no micro): es espera, no movimiento.
    readonly property int stepMs: Motion.microMs

    function mix(a: real, b: real): real {
        return a + (b - a) * Math.max(0, Math.min(1, tone.value));
    }

    // Vuelve a muestrear ya (las ventanas cambiaron). Si no está activo no
    // hace nada.
    function resample() {
        if (active)
            ticker.restart();
    }

    function describe(): string {
        return `rayita=${light ? "clara" : "oscura"} luminancia=${luma < 0 ? "-" : luma.toFixed(3)} muestras=${samples} muestreoMs=${lastMs} paso=${_step} captura=${shot.hasContent ? shot.sourceSize.width + "x" + shot.sourceSize.height : "no"}`;
    }

    width: 0
    height: 0

    Spring {
        id: tone
        objectName: "rayita.tono"
        token: Motion.gentle
        to: root.light ? 1 : 0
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
            band.scheduleUpdate();
            stepTimer.restart();
        } else if (_step === 2) {
            // Sin ventana (una instancia vieja, al recargar) grabToImage
            // solo deja un warning.
            _step = 3;
            if (!band.Window.window || !band.grabToImage(result => root._read(result), Qt.size(probeW, probeH)))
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
        const t0 = Debug.desde();
        const ctx = probe.getContext("2d");
        ctx.drawImage(_grab.url, 0, 0, probe.width, probe.height);
        const d = ctx.getImageData(0, 0, probe.width, probe.height).data;
        let sum = 0;
        for (let i = 0; i < d.length; i += 4)
            sum += 0.2126 * d[i] + 0.7152 * d[i + 1] + 0.0722 * d[i + 2];
        const l = sum / (d.length / 4) / 255;
        luma = l;
        if (l < Theme.stripLumaLow)
            light = true;
        else if (l > Theme.stripLumaHigh)
            light = false;
        // La primera vez no hay nada que transicionar: arranca en el color
        // que corresponde.
        if (samples === 0)
            tone.jump(light ? 1 : 0);
        samples += 1;
        lastMs = Date.now() - _t0;
        Debug.hasta("rayita.leer", t0, "");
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

    // La franja, con mipmaps. Afuera de la ventana (y = alto): grabToImage
    // necesita un item visible, y acá no se ve.
    ShaderEffectSource {
        id: band
        y: root.parent ? root.parent.height : 0
        width: root.band.width
        height: root.band.height
        sourceItem: shot
        sourceRect: root.band
        live: false
        hideSource: true
        mipmap: true
        smooth: true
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
