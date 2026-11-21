import QtQuick
import Quickshell
import qs.motion
import qs.theme
import qs.services as Services

// Vidrio (SMOOTHNESS §6.1): tinte parejo del material, borde interno de luz
// (más claro arriba, más tenue abajo) y sombra grande y difusa. Sin grano: el
// esmerilado lo pone el blur de Hyprland.
//
//     Surface {
//         material: Theme.material.thick
//         radius: Theme.radius.lg
//         Text { ... }
//     }
//
// El blur no se hace acá: lo pone Hyprland por layerrule del namespace de la
// ventana (CLAUDE.md §8). Encima va lo líquido (docs/vidrio-liquido.md):
// en una PanelWindow, si no hay una ventana debajo, refracta el fondo de
// pantalla (Liquido.wallOf) como una lente; si hay una, funde al vidrio de
// siempre. El brillo del borde sigue al cursor encima, si no a una luz fija
// de la pantalla (se corre al moverse o crecer la forma). Nada corre en
// loop: la posición en pantalla se relee solo en los frames que la ventana
// ya dibuja (afterAnimating). La sombra sobresale Theme.shadowMargin del item, así
// que la ventana tiene que dejarle ese lugar.
Item {
    id: root

    // Uno de Theme.material: thin, regular, thick u opaque.
    property color material: Theme.material.regular
    property real radius: Theme.radius.lg
    // false para un vidrio apoyado sobre otro: sin sombra.
    property bool elevated: true
    // Cuánto de la sombra se ve (0..1): para apagarla de a poco antes de
    // sacarla con `elevated`.
    property real shadowStrength: 1
    // Contorno del tono contrario al tinte y brillo de arriba (la barra y su
    // aviso de volumen: Theme.outline, Theme.sheen). Transparentes = el
    // vidrio de siempre.
    property color outline: "transparent"
    property color sheen: "transparent"
    // Cuánto del sólido del modo gamer (0..1, por resorte; services/Gamer):
    // sin blur el vidrio no se lee, así que el tinte pasa a
    // Theme.gamerSurface, opaco, con `solidOutline` de contorno y sin brillo
    // ni sombra. 0 = el vidrio de siempre.
    property real solid: 0
    property color solidOutline: Theme.gamerOutline

    // false = sin refracción (el brillo queda).
    property bool refraction: true
    // Solo para pruebas: un cursor falso encima (px del vidrio), sin mover
    // el mouse. NaN = el de verdad.
    property point testCursor: Qt.point(NaN, NaN)

    readonly property real _solid: Math.max(0, Math.min(1, solid))

    // --- Vidrio líquido ---------------------------------------------------

    readonly property var _win: QsWindow.window
    readonly property var _screen: _win?.screen ?? null
    // La ventana en coordenadas del monitor. Solo las PanelWindow (capas):
    // de una ventana normal o una superficie de bloqueo no se sabe dónde
    // está, y ahí no se refracta.
    readonly property point _winOrigin: {
        const w = _win, sc = _screen;
        if (!w || !sc || w.anchors === undefined || w.margins === undefined)
            return Qt.point(NaN, NaN);
        const a = w.anchors, m = w.margins;
        const x = a.left ? m.left : a.right ? sc.width - w.width - m.right : (sc.width - w.width) / 2;
        const y = a.top ? m.top : a.bottom ? sc.height - w.height - m.bottom : (sc.height - w.height) / 2;
        return Qt.point(x, y);
    }
    readonly property string _wallUrl: refraction && _screen && !isNaN(_winOrigin.x) && root.material.a < Theme.liquid.opaqueAbove ? Liquido.wallOf(_screen.name) : ""
    // El vidrio en la ventana: lo escribe _track() (mapToItem no avisa
    // cuando se mueve un ancestro).
    property point _inWindow: Qt.point(0, 0)
    property real _scale: 1
    function _track() {
        const a = root.mapToItem(null, 0, 0);
        const b = root.mapToItem(null, root.width, root.height);
        if (a.x !== _inWindow.x || a.y !== _inWindow.y)
            _inWindow = a;
        const k = root.width > 0 ? (b.x - a.x) / root.width : 1;
        if (k !== _scale)
            _scale = k;
    }
    onXChanged: _track()
    onYChanged: _track()
    onWidthChanged: _track()
    onHeightChanged: _track()
    Component.onCompleted: _track()
    Connections {
        target: root.visible ? root.Window.window : null

        function onAfterAnimating() {
            root._track();
        }
    }
    // El vidrio en el monitor.
    readonly property rect _onScreen: Qt.rect(_winOrigin.x + _inWindow.x, _winOrigin.y + _inWindow.y, width * _scale, height * _scale)
    // Hay una ventana debajo: lo de atrás no es el fondo.
    readonly property bool _moving: _wallUrl !== "" && Liquido.movingOn(_screen.name)
    readonly property bool _covered: _wallUrl !== "" && !Liquido.forced && Services.Clients.covers(_screen.name, _onScreen)

    Spring {
        id: refractSpring
        token: Motion.smooth
        to: wallImage.status === Image.Ready && !root._covered ? 1 : 0
        fade: true
    }
    // Cursor encima: la luz pasa de la fija al cursor.
    HoverHandler {
        id: hover
        enabled: root._solid < 1
    }
    Spring {
        id: cursorLight
        readonly property bool on: hover.hovered || !isNaN(root.testCursor.x)
        token: on ? Motion.smooth : Motion.smoothExit
        to: on ? 1 : 0
        fade: true
    }

    Image {
        id: wallImage

        visible: false
        source: root._wallUrl
        // Al tamaño del monitor (Theme.liquid.resolution 1) es la misma
        // entrada de la caché de Qt que usa FondoWindow: no se decodifica de
        // nuevo; la textura (~8 MB más mipmaps) es de cada ventana y solo
        // existe mientras el vidrio se ve. Más chica, el centro sale borroso.
        sourceSize: root._screen ? Qt.size(Math.round(root._screen.width * Theme.liquid.resolution), Math.round(root._screen.height * Theme.liquid.resolution)) : Qt.size(1, 1)
        asynchronous: true
        cache: true
        smooth: true
        mipmap: true
    }
    readonly property bool _shadow: elevated && _solid < 1
    readonly property color _outline: _solid > 0 ? Theme.mix(outline, solidOutline, _solid) : outline

    default property alias content: holder.data

    ShaderEffect {
        readonly property real margin: root._shadow ? Theme.shadowMargin : 0
        readonly property size itemSize: Qt.size(width, height)
        readonly property real radius: Math.min(root.radius, root.width / 2, root.height / 2)
        readonly property real edgeWidth: Theme.edgeWidth
        readonly property real shadowBlur: Theme.shadowBlur
        readonly property real shadowOffset: Theme.shadowOffset
        readonly property color tint: root._solid > 0 ? Theme.mix(root.material, Theme.gamerSurface, root._solid) : root.material
        readonly property color edgeTop: Theme.edgeTop
        readonly property color edgeBottom: Theme.edgeBottom
        readonly property color shadowColor: Theme.alpha(Theme.shadow, root._shadow ? Theme.shadow.a * Math.max(0, Math.min(1, root.shadowStrength)) * (1 - root._solid) : 0)
        readonly property color outline: root._outline
        readonly property real outlineWidth: root._outline.a > 0 ? Theme.outlineWidth : 0
        readonly property color sheen: Theme.alpha(root.sheen, root.sheen.a * (1 - root._solid))

        readonly property real lensMix: refractSpring.value * (1 - root._solid)
        readonly property real rimOnly: root._moving ? 1 : 0
        // La curva crece con el vidrio (una fracción del lado corto) hasta el
        // token; el corrimiento nunca pasa de una parte de la curva: más
        // comprimido, el detalle del fondo se vuelve ruido.
        readonly property real bezel: Math.min(Theme.liquid.bezel, Theme.liquid.bezelRatio * Math.min(root.width, root.height))
        readonly property real lensRefraction: Math.min(Theme.liquid.refraction, bezel * Theme.liquid.refractionRatio)
        readonly property real aberration: Theme.liquid.aberration
        readonly property real frost: Theme.liquid.frost
        readonly property real zoom: Theme.liquid.zoom
        readonly property real specular: Theme.liquid.specular * (1 - root._solid)
        readonly property real shininess: Theme.liquid.shininess
        readonly property real specularWidth: Theme.liquid.specularWidth
        readonly property point screenOrigin: Qt.point(root._onScreen.x - margin * root._scale, root._onScreen.y - margin * root._scale)
        readonly property real screenScale: root._scale
        readonly property size screenSize: root._screen ? Qt.size(root._screen.width, root._screen.height) : Qt.size(1, 1)
        readonly property size wallSize: wallImage.implicitWidth > 0 ? Qt.size(wallImage.implicitWidth, wallImage.implicitHeight) : Qt.size(1, 1)
        readonly property var wall: wallImage
        // La luz fija de la pantalla y el cursor, en px del quad.
        readonly property point _fixed: {
            const sc = root._screen;
            if (!sc || isNaN(root._winOrigin.x))
                return Qt.point(-root.width * 0.5, -root.height * 4);
            const lx = sc.width * Theme.liquid.light.x, ly = sc.height * Theme.liquid.light.y;
            return Qt.point((lx - root._onScreen.x) / root._scale + margin, (ly - root._onScreen.y) / root._scale + margin);
        }
        readonly property point lightPos: {
            const t = cursorLight.value;
            const fake = !isNaN(root.testCursor.x);
            const cx = (fake ? root.testCursor.x : hover.point.position.x) + margin, cy = (fake ? root.testCursor.y : hover.point.position.y) + margin;
            return t <= 0 ? _fixed : Qt.point(_fixed.x + (cx - _fixed.x) * t, _fixed.y + (cy - _fixed.y) * t);
        }

        x: -margin
        y: -margin
        width: root.width + margin * 2
        height: root.height + margin * 2
        fragmentShader: Qt.resolvedUrl("shaders/glass.frag.qsb")
    }

    Item {
        id: holder

        anchors.fill: parent
    }
}
