import QtQuick
import qs.motion
import qs.theme

// Una foto con zoom y desplazamiento. Zoom 1 = ajustada a la ventana (o a su
// tamaño si es más chica: nunca se agranda sola). Los tres destinos (zoom y
// pan) los siguen resortes `smooth`; al arrastrar el pan va 1:1.
Item {
    id: root

    property url source
    property bool animated: false

    readonly property var pic: loader.item
    readonly property bool ready: pic !== null && pic.status === Image.Ready
    readonly property bool failed: pic !== null && pic.status === Image.Error
    readonly property real zoom: zoomT
    readonly property real maxZoom: 16

    // Destinos.
    property real zoomT: 1
    property real panXT: 0
    property real panYT: 0

    function _limit(span: real, view: real): real {
        return Math.max(0, (span * zoomT - view) / 2);
    }
    function _clampPan() {
        const w = pic ? pic.paintedWidth : 0;
        const h = pic ? pic.paintedHeight : 0;
        const mx = _limit(w, width);
        const my = _limit(h, height);
        panXT = Math.max(-mx, Math.min(mx, panXT));
        panYT = Math.max(-my, Math.min(my, panYT));
    }

    // Zoom por `factor` alrededor del punto (cx, cy) de la ventana: la parte
    // de la foto que está bajo el cursor se queda bajo el cursor.
    function zoomAt(factor: real, cx: real, cy: real) {
        const next = Math.max(1, Math.min(maxZoom, zoomT * factor));
        const k = next / zoomT;
        const rx = cx - width / 2;
        const ry = cy - height / 2;
        panXT = rx - (rx - panXT) * k;
        panYT = ry - (ry - panYT) * k;
        zoomT = next;
        _clampPan();
    }
    function zoomCenter(factor: real) {
        zoomAt(factor, width / 2, height / 2);
    }
    function reset() {
        zoomT = 1;
        panXT = 0;
        panYT = 0;
    }
    // Arrastre 1:1 (sólo con zoom).
    function dragBy(dx: real, dy: real) {
        if (zoomT <= 1)
            return;
        panXT += dx;
        panYT += dy;
        _clampPan();
        px.jump(panXT);
        py.jump(panYT);
    }

    onWidthChanged: _clampPan()
    onHeightChanged: _clampPan()

    Spring {
        id: zoomS
        token: Motion.smooth
        to: root.zoomT
    }
    Spring {
        id: px
        token: Motion.smooth
        precision: 0.1
        to: root.panXT
    }
    Spring {
        id: py
        token: Motion.smooth
        precision: 0.1
        to: root.panYT
    }

    Item {
        width: root.width
        height: root.height
        x: px.value
        y: py.value
        scale: zoomS.value

        Loader {
            id: loader

            anchors.fill: parent
            sourceComponent: root.animated ? animC : stillC
        }
    }

    Component {
        id: stillC

        Image {
            anchors.centerIn: parent
            width: Math.min(parent.width, implicitWidth)
            height: Math.min(parent.height, implicitHeight)
            source: root.source
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            autoTransform: true
            cache: true
            smooth: true
            mipmap: true
        }
    }
    Component {
        id: animC

        AnimatedImage {
            anchors.centerIn: parent
            width: Math.min(parent.width, implicitWidth)
            height: Math.min(parent.height, implicitHeight)
            source: root.source
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            autoTransform: true
            smooth: true
            mipmap: true
            playing: true
        }
    }
}
