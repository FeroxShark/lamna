import QtQuick
import Quickshell
import Quickshell.Wayland

// Glass (the shell's SMOOTHNESS §6.1): even tint of the material, inner edge
// of light (brighter at the top, fainter at the bottom) and a large, diffuse
// shadow. No grain: Hyprland's blur does the frosting.
//
//     import qs.glass
//
//     Surface {
//         material: Glass.material.thick
//         radius: Glass.radius
//         outline: Glass.outline; sheen: Glass.sheen       // like the pill
//         Text { ... }
//     }
//
// The blur is not done here: Hyprland does it through a layerrule on the
// window's namespace. On top goes the liquid part (the shell's
// docs/vidrio-liquido.md): in a PanelWindow, if there is no window underneath,
// it refracts the wallpaper (Glass.wallOf) like a lens; if there is one, it
// fades to the usual glass. On a layer handled by HyprGlass
// (`compositorGlass`) with a translucent material, the compositor does lens,
// rim and shadow, and all that is left here is a faint BLACK fill
// (Glass.compositorFill, alpha >= 0.06 because of the plugin's mask
// threshold) and, if Glass.compositorSheen > 0, a faint white sheen at the top
// (currently off at 0): no edge, no cursor light, no shadow or shader. The edge
// highlight follows the cursor when over it, otherwise a fixed screen light
// (it shifts as the shape moves or grows). Nothing runs in a loop: the on
// screen position is re-read only on frames the window already draws
// (afterAnimating). The shadow sticks out Glass.shadowMargin from the item, so
// the window has to leave room for it.
Item {
    id: root

    // One of Glass.material: thin, regular, thick or opaque.
    property color material: Glass.material.regular
    property real radius: Glass.radius
    // false for glass resting on other glass: no shadow.
    property bool elevated: true
    // How much of the shadow shows (0..1): to fade it out gradually before
    // removing it with `elevated`.
    property real shadowStrength: 1
    // Outline in the tone opposite to the tint, and top sheen (the bar and its
    // volume popup: Glass.outline, Glass.sheen). Transparent = the usual
    // glass.
    property color outline: "transparent"
    property color sheen: "transparent"
    // How much of the solid (0..1; the shell's gamer mode): without blur the
    // glass is unreadable, so the tint turns into `solidColor`, opaque, with
    // `solidOutline` as outline and no sheen or shadow. 0 = the usual glass.
    property real solid: 0
    property color solidColor: Glass.solidColor
    property color solidOutline: Glass.outline
    // Floor of the solid (0..1) set by whoever embeds the module to turn off
    // ALL the glass at once (the shell: Gamer.solid): `solid` never goes below
    // it, so no Surface in the process keeps a shader, wallpaper texture or
    // HoverHandler while it is 1.
    property real solidFloor: 0

    // false = no refraction (the highlight stays).
    property bool refraction: true
    // The compositor does the lens (HyprGlass, Glass.compositor): no own
    // refraction and the tint at Glass.compositorTint. By default, on the
    // layers in Glass.compositorLayers.
    property bool compositorGlass: Glass.compositor && !!_win?.WlrLayershell && Glass.compositorLayers.indexOf(_win.WlrLayershell.namespace) >= 0
    // The fade of the refraction and the cursor light (spring: seconds per
    // oscillation and damping; those of the shell's Motion.smooth).
    property real fadeResponse: 0.35
    property real fadeDamping: 0.88
    property real fadeExitFactor: 0.7
    // Tests only: a fake cursor over it (glass px), without moving the mouse.
    // NaN = the real one.
    property point testCursor: Qt.point(NaN, NaN)

    readonly property real _solid: Math.max(0, Math.min(1, Math.max(solid, solidFloor)))
    // Compositor mode with translucent glass: only fill + sheen, flat.
    readonly property bool _plain: compositorGlass && _solid <= 0 && root.material.a < Glass.liquid.opaqueAbove

    // --- Liquid glass -----------------------------------------------------

    readonly property var _win: QsWindow.window
    readonly property var _screen: _win?.screen ?? null
    // The window in monitor coordinates. Only PanelWindows (layers): for a
    // normal window or a lock surface the position is unknown, and nothing is
    // refracted there.
    readonly property point _winOrigin: {
        const w = _win, sc = _screen;
        if (!w || !sc || w.anchors === undefined || w.margins === undefined)
            return Qt.point(NaN, NaN);
        const a = w.anchors, m = w.margins;
        const x = a.left ? m.left : a.right ? sc.width - w.width - m.right : (sc.width - w.width) / 2;
        const y = a.top ? m.top : a.bottom ? sc.height - w.height - m.bottom : (sc.height - w.height) / 2;
        return Qt.point(x, y);
    }
    readonly property string _wallUrl: _solid < 1 && refraction && !compositorGlass && _screen && !isNaN(_winOrigin.x) && root.material.a < Glass.liquid.opaqueAbove ? Glass.wallOf(_screen.name) : ""
    // The glass within the window: written by _track() (mapToItem does not
    // notify when an ancestor moves).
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
    // The glass on the monitor.
    readonly property rect _onScreen: Qt.rect(_winOrigin.x + _inWindow.x, _winOrigin.y + _inWindow.y, width * _scale, height * _scale)
    // There is a window underneath: what is behind is not the wallpaper.
    readonly property bool _moving: _wallUrl !== "" && Glass.movingOn(_screen.name)
    readonly property bool _covered: _wallUrl !== "" && !Glass.forced && Glass.covers(_screen.name, _onScreen)

    GlassSpring {
        id: refractSpring
        response: root.fadeResponse
        dampingRatio: root.fadeDamping
        to: wallImage.status === Image.Ready && !root._covered ? 1 : 0
    }
    // Cursor over it: the light moves from the fixed one to the cursor. The
    // HoverHandler only exists with the glass in view: in the solid (gamer
    // mode) it is not loaded.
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
    GlassSpring {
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
        // At monitor size (Glass.liquid.resolution 1) it is the same Qt cache
        // entry the shell's WallpaperWindow uses: not decoded again; the
        // texture (~8 MB plus mipmaps) belongs to each window and only exists
        // while the glass is visible. Smaller, the center comes out blurry.
        sourceSize: root._screen ? Qt.size(Math.round(root._screen.width * Glass.liquid.resolution), Math.round(root._screen.height * Glass.liquid.resolution)) : Qt.size(1, 1)
        asynchronous: true
        cache: true
        smooth: true
        mipmap: true
    }
    readonly property bool _shadow: elevated && _solid < 1
    readonly property color _outline: _solid > 0 ? Glass.mix(outline, solidOutline, _solid) : outline

    default property alias content: holder.data

    // With the full solid (gamer mode) there is no shader: two flat
    // rectangles (the solid and its outline) and nothing else
    // (docs/modo-gamer.md). The ShaderEffect only exists while there is glass
    // or a transition.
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
                border.width: root._outline.a > 0 ? Glass.outlineWidth : 0
                border.color: root._outline
            }
        }
    }
    // Compositor mode: faint black fill (compositorFill) and white top sheen
    // if compositorSheen > 0 (currently 0, off), clipped to the shape. Nothing
    // outside it (HyprGlass does the shadow and the rim).
    Component {
        id: plainComp

        Item {
            readonly property real _r: Math.min(root.radius, root.width / 2, root.height / 2)

            Rectangle {
                width: root.width
                height: root.height
                radius: parent._r
                color: Qt.rgba(0, 0, 0, Glass.compositorFill)
            }
            Rectangle {
                // Top sheen: off with compositorSheen 0 (white lightens the glass).
                visible: Glass.compositorSheen > 0
                width: root.width
                height: root.height
                radius: parent._r
                gradient: Gradient {
                    GradientStop {
                        position: 0.0
                        color: Qt.rgba(1, 1, 1, Glass.compositorSheen)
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
            readonly property real margin: root._shadow ? Glass.shadowMargin : 0
            readonly property size itemSize: Qt.size(width, height)
            readonly property real radius: Math.min(root.radius, root.width / 2, root.height / 2)
            readonly property real edgeWidth: Glass.edgeWidth
            readonly property real shadowBlur: Glass.shadowBlur
            readonly property real shadowOffset: Glass.shadowOffset
            // With HyprGlass the tint drops to compositorTint (except for an
            // opaque material): any higher hides the compositor's lens.
            readonly property color _glass: root.compositorGlass && root.material.a < Glass.liquid.opaqueAbove ? Glass.alpha(root.material, Math.min(root.material.a, Glass.compositorTint)) : root.material
            readonly property color tint: root._solid > 0 ? Glass.mix(_glass, root.solidColor, root._solid) : _glass
            readonly property color edgeTop: Glass.edgeTop
            readonly property color edgeBottom: Glass.edgeBottom
            readonly property color shadowColor: Glass.alpha(Glass.shadow, root._shadow ? Glass.shadow.a * Math.max(0, Math.min(1, root.shadowStrength)) * (1 - root._solid) : 0)
            readonly property color outline: root._outline
            readonly property real outlineWidth: root._outline.a > 0 ? Glass.outlineWidth : 0
            readonly property color sheen: Glass.alpha(root.sheen, root.sheen.a * (1 - root._solid))

            readonly property real lensMix: refractSpring.value * (1 - root._solid)
            readonly property real rimOnly: root._moving ? 1 : 0
            // The curve grows with the glass (a fraction of the short side) up
            // to the token; the shift never exceeds a part of the curve: any
            // more compressed and the background detail turns into noise.
            readonly property real bezel: Math.min(Glass.liquid.bezel, Glass.liquid.bezelRatio * Math.min(root.width, root.height))
            readonly property real lensRefraction: Math.min(Glass.liquid.refraction, bezel * Glass.liquid.refractionRatio)
            readonly property real aberration: Glass.liquid.aberration
            readonly property real frost: Glass.liquid.frost
            readonly property real zoom: Glass.liquid.zoom
            readonly property real specular: Glass.liquid.specular * (1 - root._solid)
            readonly property real shininess: Glass.liquid.shininess
            readonly property real specularWidth: Glass.liquid.specularWidth
            readonly property point screenOrigin: Qt.point(root._onScreen.x - margin * root._scale, root._onScreen.y - margin * root._scale)
            readonly property real screenScale: root._scale
            readonly property size screenSize: root._screen ? Qt.size(root._screen.width, root._screen.height) : Qt.size(1, 1)
            readonly property size wallSize: wallImage.implicitWidth > 0 ? Qt.size(wallImage.implicitWidth, wallImage.implicitHeight) : Qt.size(1, 1)
            readonly property var wall: wallImage
            // The screen's fixed light and the cursor, in quad px.
            readonly property point _fixed: {
                const sc = root._screen;
                if (!sc || isNaN(root._winOrigin.x))
                    return Qt.point(-root.width * 0.5, -root.height * 4);
                const lx = sc.width * Glass.liquid.light.x, ly = sc.height * Glass.liquid.light.y;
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
