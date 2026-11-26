// i18n: no
import QtQuick
import qs.motion

// Mide el tiempo entre frames del hilo de UI (SMOOTHNESS §8). Solo trabaja
// mientras `active` es true. Publica los números cada bucketSeconds para que
// el texto del overlay no cambie en cada frame.
QtObject {
    id: root

    property bool active: false
    // Refresco del monitor donde se mide.
    property real targetHz: 200
    readonly property real budgetMs: 1000 / targetHz
    // Un frame cuenta como perdido si tardó más que esto. El margen absorbe
    // el jitter normal alrededor del presupuesto.
    readonly property real lateMs: budgetMs * 1.5

    // Ventana sobre la que se cuentan los perdidos y el peor frame.
    readonly property real windowSeconds: bucketSeconds * bucketCount
    readonly property real bucketSeconds: 0.25
    readonly property int bucketCount: 20
    // Buckets que entran en el promedio de fps y frame time (1 s).
    readonly property int recentBuckets: 4

    property real fps: 0
    property real avgMs: 0
    property real worstMs: 0
    property int dropped: 0

    // La última animación (mientras Motion.busy).
    property int animFrames: 0
    property int animDropped: 0
    property real animWorstMs: 0

    // Una sesión: desde beginSession(). La usa el checklist para contar lo
    // perdido durante cada prueba.
    property int sessionFrames: 0
    property int sessionDropped: 0
    property real sessionWorstMs: 0

    function beginSession() {
        sessionFrames = 0;
        sessionDropped = 0;
        sessionWorstMs = 0;
    }

    // Cambian en cada frame: mantienen la ventana redibujando, que es lo que
    // hace que la medición sea de frames reales.
    property int frame: 0
    property bool lastLate: false

    property var _frames: new Array(bucketCount).fill(0)
    property var _time: new Array(bucketCount).fill(0)
    property var _worst: new Array(bucketCount).fill(0)
    property var _dropped: new Array(bucketCount).fill(0)
    property int _index: 0
    property int _curFrames: 0
    property real _curTime: 0
    property real _curWorst: 0
    property int _curDropped: 0
    property bool _skip: true

    property int _animFrames: 0
    property int _animDropped: 0
    property real _animWorst: 0

    readonly property bool _busy: Motion.busy
    on_BusyChanged: {
        if (_busy) {
            _animFrames = 0;
            _animDropped = 0;
            _animWorst = 0;
            return;
        }
        animFrames = _animFrames;
        animDropped = _animDropped;
        animWorstMs = _animWorst;
        if (active && _animDropped > 0)
            console.warn(`animación con ${_animDropped} frames perdidos de ${_animFrames}; peor frame ${_animWorst.toFixed(2)} ms`);
    }

    onActiveChanged: {
        _frames.fill(0);
        _time.fill(0);
        _worst.fill(0);
        _dropped.fill(0);
        _curFrames = 0;
        _curTime = 0;
        _curWorst = 0;
        _curDropped = 0;
        _skip = true;
    }

    function _tick(frameTime: real) {
        // El primer frame trae el tiempo desde que arrancó la medición, no un
        // intervalo entre frames.
        if (_skip) {
            _skip = false;
            return;
        }
        const ms = frameTime * 1000;
        const late = ms > lateMs;
        const missed = late ? Math.round(ms / budgetMs) - 1 : 0;

        frame += 1;
        lastLate = late;

        _curFrames += 1;
        _curTime += frameTime;
        _curDropped += missed;
        if (ms > _curWorst)
            _curWorst = ms;

        sessionFrames += 1;
        sessionDropped += missed;
        if (ms > sessionWorstMs)
            sessionWorstMs = ms;

        if (_busy) {
            _animFrames += 1;
            _animDropped += missed;
            if (ms > _animWorst)
                _animWorst = ms;
        }

        if (_curTime >= bucketSeconds)
            _publish();
    }

    function _publish() {
        _frames[_index] = _curFrames;
        _time[_index] = _curTime;
        _worst[_index] = _curWorst;
        _dropped[_index] = _curDropped;
        _curFrames = 0;
        _curTime = 0;
        _curWorst = 0;
        _curDropped = 0;

        let frames = 0, time = 0, worst = 0, lost = 0;
        for (let i = 0; i < bucketCount; i++) {
            // Del más nuevo al más viejo.
            const b = (_index - i + bucketCount) % bucketCount;
            if (i < recentBuckets) {
                frames += _frames[b];
                time += _time[b];
            }
            lost += _dropped[b];
            if (_worst[b] > worst)
                worst = _worst[b];
        }
        _index = (_index + 1) % bucketCount;

        fps = time > 0 ? frames / time : 0;
        avgMs = frames > 0 ? time * 1000 / frames : 0;
        worstMs = worst;
        dropped = lost;
    }

    property FrameAnimation _ticker: FrameAnimation {
        running: root.active
        onTriggered: root._tick(frameTime)
    }
}
