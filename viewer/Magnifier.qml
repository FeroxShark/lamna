import QtQuick
import qs.motion
import qs.theme

// Liquid glass magnifier for the photo viewer: a round sphere (about 380 px)
// centered on the cursor that samples the photo scene below (`stage`) with
// ShaderEffectSource + ShaderEffect (viewer/shaders/magnifier.frag).
//
// It enters and leaves with a scale and opacity spring (`Motion.smooth` and
// `smoothExit`, `Motion.scaleAt`), honoring `speedScale` and `reducedMotion`.
// Closed, it neither updates the texture nor draws anything.
Item {
    id: root

    property Item stage: null
    property bool open: false
    property real cursorX: width * 0.5
    property real cursorY: height * 0.5
    property real zoom: 1.8

    readonly property real minZoom: 1.3
    readonly property real maxZoom: 4.0
    readonly property real activeZoom: zoomS.value
    readonly property real progress: vis.value
    readonly property bool activeVisible: vis.value > 0
    readonly property real diameter: Math.min(Theme.space.xxl * 12, Math.floor(Math.min(width, height) * 0.8))
    readonly property real margin: Theme.shadowBlur

    objectName: "viewerMagnifier"

    function setZoom(v: real) {
        zoom = Math.max(minZoom, Math.min(maxZoom, v));
    }
    function nudgeZoom(deltaY: real) {
        setZoom(zoom * Math.exp(deltaY * 0.0015));
    }

    // Center frozen on close so it folds back where it was, without jumping
    // if the cursor moves on release.
    property real _cx: width * 0.5
    property real _cy: height * 0.5

    onOpenChanged: {
        if (open) {
            _cx = cursorX;
            _cy = cursorY;
            if (stage)
                capture.scheduleUpdate();
        }
    }
    onCursorXChanged: {
        if (open)
            _cx = cursorX;
    }
    onCursorYChanged: {
        if (open)
            _cy = cursorY;
    }

    Spring {
        id: vis
        objectName: "magnifier.vis"
        token: root.open ? Motion.smooth : Motion.smoothExit
        to: root.open ? 1 : 0
        fade: true
    }
    Spring {
        id: zoomS
        objectName: "magnifier.zoom"
        token: Motion.snappy
        to: root.zoom
    }

    ShaderEffectSource {
        id: capture

        visible: false
        sourceItem: root.stage
        hideSource: false
        live: root.activeVisible
        smooth: true
        mipmap: true
        textureSize: root.stage && root.stage.width > 0 && root.stage.height > 0
            ? Qt.size(Math.min(3840, Math.round(root.stage.width * 2)), Math.min(2160, Math.round(root.stage.height * 2)))
            : Qt.size(1, 1)
    }

    ShaderEffect {
        id: lens

        readonly property real qx: Math.round(root._cx - width * 0.5)
        readonly property real qy: Math.round(root._cy - height * 0.5)

        readonly property size itemSize: Qt.size(width, height)
        readonly property real margin: root.margin
        readonly property size stageSize: root.stage ? Qt.size(root.stage.width, root.stage.height) : Qt.size(1, 1)
        readonly property point center: Qt.point(qx + width * 0.5, qy + height * 0.5)
        readonly property real mag: zoomS.value
        readonly property real aberration: Math.max(Theme.liquid.aberration, 0.065)
        readonly property real specular: Theme.liquid.specular
        readonly property color bgColor: Theme.surface
        readonly property color edgeTop: Theme.edgeTop
        readonly property color edgeBottom: Theme.edgeBottom
        readonly property real edgeWidth: Theme.edgeWidth
        readonly property color shadowColor: Theme.alpha(Theme.shadow, Math.min(0.42, Theme.shadow.a * 2.5))
        readonly property real shadowBlur: Theme.shadowBlur
        readonly property real shadowOffset: Theme.shadowOffset
        readonly property var photoTex: capture

        x: qx
        y: qy
        width: Math.max(1, root.diameter + root.margin * 2)
        height: width
        opacity: vis.value
        scale: Motion.scaleAt(vis.value)
        transformOrigin: Item.Center
        visible: root.activeVisible && root.stage !== null
        fragmentShader: Qt.resolvedUrl("shaders/magnifier.frag.qsb")
    }
}
