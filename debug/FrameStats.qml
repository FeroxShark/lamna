// i18n: no
import QtQuick
import qs.motion

// Measures the time between UI thread frames (SMOOTHNESS §8). It only works
// while `active` is true. It publishes the numbers every bucketSeconds so the
// overlay text does not change on every frame.
QtObject {
    id: root

    property bool active: false
    // Refresh rate of the monitor being measured.
    property real targetHz: 200
    readonly property real budgetMs: 1000 / targetHz
    // A frame counts as dropped if it took longer than this. The margin absorbs
    // the normal jitter around the budget.
    readonly property real lateMs: budgetMs * 1.5

    // Window over which dropped frames and the worst frame are counted.
    readonly property real windowSeconds: bucketSeconds * bucketCount
    readonly property real bucketSeconds: 0.25
    readonly property int bucketCount: 20
    // Buckets that go into the fps and frame time average (1 s).
    readonly property int recentBuckets: 4

    property real fps: 0
    property real avgMs: 0
    property real worstMs: 0
    property int dropped: 0

    // The last animation (while Motion.busy).
    property int animFrames: 0
    property int animDropped: 0
    property real animWorstMs: 0

    // A session: from beginSession(). The checklist uses it to count what was
    // dropped during each test.
    property int sessionFrames: 0
    property int sessionDropped: 0
    property real sessionWorstMs: 0

    function beginSession() {
        sessionFrames = 0;
        sessionDropped = 0;
        sessionWorstMs = 0;
    }

    // They change on every frame: they keep the window redrawing, which is what
    // makes the measurement one of real frames.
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
            console.warn(`animation with ${_animDropped} frames dropped of ${_animFrames}; worst frame ${_animWorst.toFixed(2)} ms`);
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
        // The first frame carries the time since measuring started, not an interval
        // between frames.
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
            // Newest to oldest.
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
