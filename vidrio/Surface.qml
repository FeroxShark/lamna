import QtQuick
import Quickshell
import Quickshell.Wayland

// Vidrio (SMOOTHNESS §6.1 del shell): tinte parejo del material, borde
// interno de luz (más claro arriba, más tenue abajo) y sombra grande y
// difusa. Sin grano: el esmerilado lo pone el blur de Hyprland.
//
//     import qs.vidrio
//
//     Surface {
//         material: Vidrio.material.thick
//         radius: Vidrio.radius
//         outline: Vidrio.outline; sheen: Vidrio.sheen     // como la pastilla
//         Text { ... }
//     }
//
// El blur no se hace acá: lo pone Hyprland por layerrule del namespace de la
// ventana. Encima va lo líquido (docs/vidrio-liquido.md del shell): en una
// PanelWindow, si no hay una ventana debajo, refracta el fondo de pantalla
// (Vidrio.wallOf) como una lente; si hay una, funde al vidrio de siempre.
// En una capa que maneja HyprGlass (`compositorGlass`) con un material
// translúcido, lente, canto y sombra los pone el compositor y acá queda solo
// un relleno NEGRO leve (Vidrio.compositorFill, alfa >= 0,06 por el umbral de
// la máscara del plugin) y, si Vidrio.compositorSheen > 0, un brillo blanco
// tenue de arriba (hoy apagado en 0): sin borde, sin luz del cursor, sin
// sombra ni shader. El brillo del borde sigue al cursor encima, si no a una luz fija
// de la pantalla (se corre al moverse o crecer la forma). Nada corre en
// loop: la posición en pantalla se relee solo en los frames que la ventana
// ya dibuja (afterAnimating). La sombra sobresale Vidrio.shadowMargin del item, así
// que la ventana tiene que dejarle ese lugar.
Item {
    id: root

    // Uno de Vidrio.material: thin, regular, thick u opaque.
    property color material: Vidrio.material.regular
    property real radius: Vidrio.radius
    // false para un vidrio apoyado sobre otro: sin sombra.
    property bool elevated: true
    // Cuánto de la sombra se ve (0..1): para apagarla de a poco antes de
    // sacarla con `elevated`.
    property real shadowStrength: 1
    // Contorno del tono contrario al tinte y brillo de arriba (la barra y su
    // aviso de volumen: Vidrio.outline, Vidrio.sheen). Transparentes = el
    // vidrio de siempre.
    property color outline: "transparent"
    property color sheen: "transparent"
    // Cuánto del sólido (0..1; el modo gamer del shell): sin blur el vidrio
    // no se lee, así que el tinte pasa a `solidColor`, opaco, con
    // `solidOutline` de contorno y sin brillo ni sombra. 0 = el vidrio de
    // siempre.
    property real solid: 0
    property color solidColor: Vidrio.solidColor
    property color solidOutline: Vidrio.outline
    // Piso del sólido (0..1) que pone quien embebe el módulo para apagar
    // TODO el vidrio de una (el shell: Gamer.solid): `solid` nunca baja de
    // acá, así que ninguna Surface del proceso conserva shader, textura del
    // fondo ni HoverHandler mientras vale 1.
    property real solidFloor: 0

    // false = sin refracción (el brillo queda).
    property bool refraction: true
    // La lente la pone el compositor (HyprGlass, Vidrio.compositor): sin
    // refracción propia y con el tinte en Vidrio.compositorTint. Por
    // defecto, en las capas de Vidrio.compositorLayers.
    property bool compositorGlass: Vidrio.compositor && !!_win?.WlrLayershell && Vidrio.compositorLayers.indexOf(_win.WlrLayershell.namespace) >= 0
    // El fundido de la refracción y de la luz del cursor (resorte: segundos
    // de una oscilación y amortiguación; los de Motion.smooth del shell).
    property real fadeResponse: 0.35
    property real fadeDamping: 0.88
    property real fadeExitFactor: 0.7
    // Solo para pruebas: un cursor falso encima (px del vidrio), sin mover
    // el mouse. NaN = el de verdad.
    property point testCursor: Qt.point(NaN, NaN)

    readonly property real _solid: Math.max(0, Math.min(1, Math.max(solid, solidFloor)))
    // Modo compositor con vidrio translúcido: solo relleno + brillo, planos.
    readonly property bool _plain: compositorGlass && _solid <= 0 && root.material.a < Vidrio.liquid.opaqueAbove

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
    readonly property string _wallUrl: _solid < 1 && refraction && !compositorGlass && _screen && !isNaN(_winOrigin.x) && root.material.a < Vidrio.liquid.opaqueAbove ? Vidrio.wallOf(_screen.name) : ""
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
    on_SolidChanged: if (_solid < 1)
        _track()
    on_PlainChanged: if (!_plain)
        _track()
    onXChanged: _track()
    onYChanged: _track()
    onWidthChanged: _track()
    onHeightChanged: _track()
    Component.onCompleted: _track()
    Connections {
        target: root.visible && root._solid < 1 && !root._plain ? root.Window.window : null

        function onAfterAnimating() {
            root._track();
        }
    }
    // El vidrio en el monitor.
    readonly property rect _onScreen: Qt.rect(_winOrigin.x + _inWindow.x, _winOrigin.y + _inWindow.y, width * _scale, height * _scale)
    // Hay una ventana debajo: lo de atrás no es el fondo.
    readonly property bool _moving: _wallUrl !== "" && Vidrio.movingOn(_screen.name)
    readonly property bool _covered: _wallUrl !== "" && !Vidrio.forced && Vidrio.covers(_screen.name, _onScreen)

    Resorte {
        id: refractSpring
        response: root.fadeResponse
        dampingRatio: root.fadeDamping
        to: wallImage.status === Image.Ready && !root._covered ? 1 : 0
    }
    // Cursor encima: la luz pasa de la fija al cursor. El HoverHandler solo
    // existe con el vidrio a la vista: en el sólido (modo gamer) no se carga.
    Loader {
        id: hoverLoader

        anchors.fill: parent
        active: root._solid < 1 && !root._plain
        sourceComponent: Item {
            readonly property bool hovered: handler.hovered
            readonly property point pos: handler.point.position

            HoverHandler {
                id: handler
            }
        }
    }
    Resorte {
        id: cursorLight
        readonly property bool on: (hoverLoader.item?.hovered ?? false) || !isNaN(root.testCursor.x)
        response: on ? root.fadeResponse : root.fadeResponse * root.fadeExitFactor
        dampingRatio: root.fadeDamping
        to: on ? 1 : 0
    }

    Image {
        id: wallImage

        visible: false
        source: root._wallUrl
        // Al tamaño del monitor (Vidrio.liquid.resolution 1) es la misma
        // entrada de la caché de Qt que usa FondoWindow del shell: no se decodifica de
        // nuevo; la textura (~8 MB más mipmaps) es de cada ventana y solo
        // existe mientras el vidrio se ve. Más chica, el centro sale borroso.
        sourceSize: root._screen ? Qt.size(Math.round(root._screen.width * Vidrio.liquid.resolution), Math.round(root._screen.height * Vidrio.liquid.resolution)) : Qt.size(1, 1)
        asynchronous: true
        cache: true
        smooth: true
        mipmap: true
    }
    readonly property bool _shadow: elevated && _solid < 1
    readonly property color _outline: _solid > 0 ? Vidrio.mix(outline, solidOutline, _solid) : outline

    default property alias content: holder.data

    // Con el sólido completo (modo gamer) no hay shader: dos rectángulos
    // planos (el sólido y su contorno) y nada más (docs/modo-gamer.md). El
    // ShaderEffect solo existe mientras hay vidrio o una transición.
    Loader {
        sourceComponent: root._solid >= 1 ? solidComp : root._plain ? plainComp : glassComp
    }
    Component {
        id: solidComp

        Item {
            readonly property real _r: Math.min(root.radius, root.width / 2, root.height / 2)

            Rectangle {
                width: root.width
                height: root.height
                radius: parent._r
                color: root.solidColor
            }
            Rectangle {
                width: root.width
                height: root.height
                radius: parent._r
                color: "transparent"
                border.width: root._outline.a > 0 ? Vidrio.outlineWidth : 0
                border.color: root._outline
            }
        }
    }
    // Modo compositor: relleno negro leve (compositorFill) y brillo blanco de
    // arriba si compositorSheen > 0 (hoy 0, apagado), recortados a la forma. Nada fuera de ella (la sombra y el canto los pone HyprGlass).
    Component {
        id: plainComp

        Item {
            readonly property real _r: Math.min(root.radius, root.width / 2, root.height / 2)

            Rectangle {
                width: root.width
                height: root.height
                radius: parent._r
                color: Qt.rgba(0, 0, 0, Vidrio.compositorFill)
            }
            Rectangle {
                // Brillo de arriba: apagado con compositorSheen 0 (el blanco aclara el vidrio).
                visible: Vidrio.compositorSheen > 0
                width: root.width
                height: root.height
                radius: parent._r
                gradient: Gradient {
                    GradientStop {
                        position: 0.0
                        color: Qt.rgba(1, 1, 1, Vidrio.compositorSheen)
                    }
                    GradientStop {
                        position: 0.55
                        color: Qt.rgba(1, 1, 1, 0)
                    }
                }
            }
        }
    }
    Component {
        id: glassComp

        ShaderEffect {
            readonly property real margin: root._shadow ? Vidrio.shadowMargin : 0
            readonly property size itemSize: Qt.size(width, height)
            readonly property real radius: Math.min(root.radius, root.width / 2, root.height / 2)
            readonly property real edgeWidth: Vidrio.edgeWidth
            readonly property real shadowBlur: Vidrio.shadowBlur
            readonly property real shadowOffset: Vidrio.shadowOffset
            // Con HyprGlass el tinte baja a compositorTint (salvo un material
            // opaco): más alto, tapa la lente del compositor.
            readonly property color _glass: root.compositorGlass && root.material.a < Vidrio.liquid.opaqueAbove ? Vidrio.alpha(root.material, Math.min(root.material.a, Vidrio.compositorTint)) : root.material
            readonly property color tint: root._solid > 0 ? Vidrio.mix(_glass, root.solidColor, root._solid) : _glass
            readonly property color edgeTop: Vidrio.edgeTop
            readonly property color edgeBottom: Vidrio.edgeBottom
            readonly property color shadowColor: Vidrio.alpha(Vidrio.shadow, root._shadow ? Vidrio.shadow.a * Math.max(0, Math.min(1, root.shadowStrength)) * (1 - root._solid) : 0)
            readonly property color outline: root._outline
            readonly property real outlineWidth: root._outline.a > 0 ? Vidrio.outlineWidth : 0
            readonly property color sheen: Vidrio.alpha(root.sheen, root.sheen.a * (1 - root._solid))

            readonly property real lensMix: refractSpring.value * (1 - root._solid)
            readonly property real rimOnly: root._moving ? 1 : 0
            // La curva crece con el vidrio (una fracción del lado corto) hasta el
            // token; el corrimiento nunca pasa de una parte de la curva: más
            // comprimido, el detalle del fondo se vuelve ruido.
            readonly property real bezel: Math.min(Vidrio.liquid.bezel, Vidrio.liquid.bezelRatio * Math.min(root.width, root.height))
            readonly property real lensRefraction: Math.min(Vidrio.liquid.refraction, bezel * Vidrio.liquid.refractionRatio)
            readonly property real aberration: Vidrio.liquid.aberration
            readonly property real frost: Vidrio.liquid.frost
            readonly property real zoom: Vidrio.liquid.zoom
            readonly property real specular: Vidrio.liquid.specular * (1 - root._solid)
            readonly property real shininess: Vidrio.liquid.shininess
            readonly property real specularWidth: Vidrio.liquid.specularWidth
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
                const lx = sc.width * Vidrio.liquid.light.x, ly = sc.height * Vidrio.liquid.light.y;
                return Qt.point((lx - root._onScreen.x) / root._scale + margin, (ly - root._onScreen.y) / root._scale + margin);
            }
            readonly property point lightPos: {
                const t = cursorLight.value;
                const fake = !isNaN(root.testCursor.x);
                const cx = (fake ? root.testCursor.x : (hoverLoader.item?.pos.x ?? 0)) + margin, cy = (fake ? root.testCursor.y : (hoverLoader.item?.pos.y ?? 0)) + margin;
                return t <= 0 ? _fixed : Qt.point(_fixed.x + (cx - _fixed.x) * t, _fixed.y + (cy - _fixed.y) * t);
            }

            x: -margin
            y: -margin
            width: root.width + margin * 2
            height: root.height + margin * 2
            fragmentShader: Qt.resolvedUrl("glass.frag.qsb")
        }
    }

    Item {
        id: holder

        anchors.fill: parent
    }
}
