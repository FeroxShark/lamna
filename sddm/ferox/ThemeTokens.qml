import QtQuick

// The shell tokens (theme/Theme.qml, motion/Motion.qml) the login uses. The
// greeter runs as the sddm user, without Quickshell or ~: the values Ferox
// tunes arrive through theme.conf (written by sddm/install.sh); the fallbacks
// and the fixed ones live here, copied from the shell.
QtObject {
    id: root

    // SDDM's `config`: everything arrives as text.
    property var conf: ({})
    function num(key: string, fallback: real): real {
        const v = parseFloat(conf[key]);
        return isNaN(v) ? fallback : v;
    }
    function str(key: string, fallback: string): string {
        const v = conf[key];
        return v === undefined || v === null || String(v) === "" ? fallback : String(v);
    }

    function alpha(c: color, a: real): color {
        return Qt.rgba(c.r, c.g, c.b, a);
    }
    function mix(a: color, b: color, t: real): color {
        const k = Math.max(0, Math.min(1, t));
        return Qt.rgba(a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k, a.a + (b.a - a.a) * k);
    }
    function luma(c: color): real {
        return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b;
    }

    // --- Color ------------------------------------------------------------

    readonly property color surface: "#101217"
    readonly property color stripLight: "#f4f5f7"
    readonly property color text: alpha("#ffffff", num("textPrimary", 0.95))
    readonly property color textMuted: alpha("#ffffff", num("textSecondary", 0.64))
    readonly property color accent: str("accent", "#d3d7de")
    readonly property color accentText: luma(accent) < 0.45 ? stripLight : surface
    readonly property color warning: "#f2c35a"
    readonly property color critical: "#f26d6d"
    readonly property color criticalOutline: alpha(critical, 0.6)
    readonly property color edgeTop: alpha("#ffffff", num("edgeTop", 0.2))
    readonly property color edgeBottom: alpha("#ffffff", num("edgeBottom", 0.12))
    readonly property color shadow: alpha("#000000", num("shadow", 0.16))
    readonly property real mutedOpacity: num("muted", 0.4)
    readonly property color hoverTint: alpha("#ffffff", num("hover", 0.08))
    readonly property color pressTint: alpha("#ffffff", num("press", 0.08))
    // The glass tint is dark: its contrary is the light one.
    readonly property color surfaceContrary: stripLight
    readonly property color outline: alpha(mix(surfaceContrary, accent, 0.75), 0.3)
    readonly property int outlineWidth: 1
    readonly property color sheen: alpha(surfaceContrary, 0.07)
    readonly property color materialRegular: alpha(surface, num("materialRegular", 0.32))
    readonly property color materialThick: alpha(surface, num("materialThick", 0.4))

    // --- Shape ------------------------------------------------------------

    readonly property QtObject space: QtObject {
        readonly property int xs: 4
        readonly property int sm: 8
        readonly property int md: 12
        readonly property int lg: 16
        readonly property int xl: 24
        readonly property int xxl: 32
    }
    readonly property int hitTarget: 32
    readonly property int edgeWidth: 1
    readonly property int focusWidth: 2
    readonly property int shadowBlur: 32
    readonly property int shadowOffset: 8
    readonly property int shadowMargin: shadowBlur / 2

    // --- Lock -------------------------------------------------------------

    // The wallpaper comes already blurred from install.sh; the scrim goes here.
    readonly property color lockDim: alpha("#000000", 0.3)
    readonly property int lockFieldWidth: space.xxl * 11
    readonly property int lockDot: space.sm
    readonly property int lockDotGap: space.sm
    readonly property real lockDotFrom: 0.2

    // --- Typography -------------------------------------------------------

    readonly property string fontFamily: str("font", "Inter") // i18n: no
    readonly property string symbolFamily: "Material Symbols Rounded" // i18n: no
    readonly property int textRenderType: Text.NativeRendering
    function font(px: int, weight: int): font {
        return Qt.font({
            family: fontFamily,
            pixelSize: px,
            weight: weight,
            variableAxes: { "wght": weight },
            features: { "tnum": 1 }
        });
    }
    readonly property font body: font(13, Font.Normal)
    readonly property font title: font(16, Font.DemiBold)
    readonly property font hero: font(96, Font.Medium)
    readonly property font heroSmall: font(48, Font.Medium)

    // --- Motion -----------------------------------------------------------

    function token(name: string, r: real, z: real): var {
        return { response: num(name + "Response", r), dampingRatio: num(name + "Damping", z) }; // i18n: no
    }
    readonly property real exitFactor: 0.7
    readonly property var snappy: token("snappy", 0.14, 0.82)
    readonly property var smooth: token("smooth", 0.2, 0.8)
    readonly property var gentle: token("gentle", 0.29, 0.77)
    readonly property var bouncy: token("bouncy", 0.23, 0.7)
    readonly property var snappyExit: ({ response: snappy.response * exitFactor, dampingRatio: 1 })
    readonly property var smoothExit: ({ response: smooth.response * exitFactor, dampingRatio: 1 })

    readonly property real enterScale: 0.96
    readonly property real enterOffset: 8
    readonly property int staggerMs: 20
    readonly property int staggerMax: 6
    readonly property real shakeOffset: 12
    readonly property var shakeSteps: [1, -0.8, 0.5, -0.25, 0]
    readonly property int shakeStepMs: 45
    readonly property int lockBusyDelayMs: 150
    // How long a power button stays armed waiting for the second click.
    readonly property int powerArmMs: 4000
    readonly property real pressScale: 0.97
    readonly property var hoverLeave: ({ response: smooth.response, dampingRatio: 1 })

    function scaleAt(p: real): real {
        return enterScale + (1 - enterScale) * p;
    }
    function offsetAt(p: real): real {
        return enterOffset * (1 - p);
    }
    function zoomAt(p: real): real {
        return 2 - scaleAt(p);
    }
    function pressAt(p: real): real {
        return 1 - (1 - pressScale) * p;
    }
    function stagger(i: int): int {
        return Math.min(Math.max(i, 0), staggerMax) * staggerMs;
    }
}
