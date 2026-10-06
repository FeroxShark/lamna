pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Único lugar donde viven color, forma, espaciado, tipografía y materiales
// (SMOOTHNESS §6). Los componentes usan estos tokens, nunca valores sueltos.
//
// Lo que ajusta Ferox (transparencias, opacidades, densidad) sale de
// tokens.json, que se recarga solo al guardarlo: no hace falta reiniciar.
Singleton {
    id: root

    // tokens.json ya se leyó. La entrada del shell espera a esto para no
    // mostrar un frame con los valores de respaldo.
    readonly property bool ready: file.loaded

    // --- Color (§6.4) -----------------------------------------------------

    // Tinte del vidrio.
    readonly property color surface: "#101217"
    // El `onSurface` de §6.4. QML reserva los nombres que empiezan con "on"
    // para handlers de señales, por eso se llama `text`.
    readonly property color text: alpha("#ffffff", tuning.text.primary)
    readonly property color textMuted: alpha("#ffffff", tuning.text.secondary)
    readonly property color textDisabled: alpha("#ffffff", tuning.text.disabled)
    // Provisorio y neutro: el acento definitivo sale del wallpaper.
    property color accent: "#d3d7de"
    readonly property color accentText: "#101217"
    readonly property color warning: "#f2c35a"
    readonly property color critical: "#f26d6d"
    readonly property color success: "#7ad69b"
    // Borde interno de luz: más claro arriba, más tenue abajo.
    readonly property color edgeTop: alpha("#ffffff", tuning.edge.top)
    readonly property color edgeBottom: alpha("#ffffff", tuning.edge.bottom)
    readonly property color shadow: alpha("#000000", tuning.shadow)
    // Capas de feedback de Pressable (§4). Se suman: presionado = hover + press.
    readonly property color hoverTint: alpha("#ffffff", tuning.feedback.hover)
    readonly property color pressTint: alpha("#ffffff", tuning.feedback.press)
    // Riel de un Slider (la parte sin llenar).
    readonly property color track: alpha("#ffffff", tuning.feedback.track)

    // --- Materiales (§6.1) ------------------------------------------------

    // Más opacidad = más separación del fondo. El blur lo pone Hyprland.
    readonly property QtObject material: QtObject {
        readonly property color thin: root.alpha(root.surface, root.tuning.material.thin)
        readonly property color regular: root.alpha(root.surface, root.tuning.material.regular)
        readonly property color thick: root.alpha(root.surface, root.tuning.material.thick)
        // Para legibilidad crítica.
        readonly property color opaque: root.alpha(root.surface, root.tuning.material.opaque)
    }

    // --- Forma (§6.2) -----------------------------------------------------

    readonly property QtObject radius: QtObject {
        readonly property int xs: 6
        readonly property int sm: 10
        readonly property int md: 14
        readonly property int lg: 20
        readonly property int xl: 28
    }

    // Grilla de 4 px, multiplicada por la densidad y redondeada al píxel.
    readonly property QtObject space: QtObject {
        readonly property int xs: root.dense(4)
        readonly property int sm: root.dense(8)
        readonly property int md: root.dense(12)
        readonly property int lg: root.dense(16)
        readonly property int xl: root.dense(24)
        readonly property int xxl: root.dense(32)
    }

    // Zona de click mínima en la barra (§4).
    readonly property int hitTarget: 32

    // Borde interno de luz del vidrio y anillo de foco de teclado.
    readonly property int edgeWidth: 1
    readonly property int focusWidth: 2

    // Sombra del vidrio (§6.1): grande, suave y hacia abajo. Su alfa máximo
    // fuera del vidrio es la mitad de `tuning.shadow`, justo en el borde de
    // abajo; de ahí sale el ignore_alpha de Hyprland (CLAUDE.md §8).
    readonly property int shadowBlur: 32
    readonly property int shadowOffset: 8
    // Lo que la sombra sobresale del vidrio: la ventana tiene que dejar este
    // margen libre alrededor de cada Surface elevada.
    readonly property int shadowMargin: shadowBlur / 2

    // --- Tipografía (§6.3) ------------------------------------------------

    // Provisoria: la definitiva se elige con el probador de fuentes (Fase 2).
    property string fontFamily: "Inter"
    // En 1080p de baja densidad el texto chico necesita el hinting nativo.
    readonly property int textRenderType: Text.NativeRendering

    readonly property QtObject weight: QtObject {
        readonly property int regular: Font.Normal
        readonly property int medium: Font.Medium
        readonly property int semibold: Font.DemiBold
    }

    // Para `font: Theme.type.body`. Todas traen dígitos tabulares.
    readonly property QtObject type: QtObject {
        readonly property font caption: root.font(11, root.weight.regular)
        readonly property font label: root.font(12, root.weight.medium)
        readonly property font body: root.font(13, root.weight.regular)
        readonly property font title: root.font(16, root.weight.semibold)
        readonly property font display: root.font(32, root.weight.semibold)
    }

    // --- Helpers ----------------------------------------------------------

    function alpha(c: color, a: real): color {
        return Qt.rgba(c.r, c.g, c.b, a);
    }

    function dense(px: real): int {
        return Math.round(px * tuning.density);
    }

    function font(px: int, weight: int): font {
        return Qt.font({
            family: fontFamily,
            pixelSize: px,
            weight: weight,
            features: { "tnum": 1 }
        });
    }

    // Radio concéntrico: interno = externo − padding.
    function innerRadius(outer: real, padding: real): real {
        return Math.max(0, outer - padding);
    }

    // --- Valores ajustables en vivo ---------------------------------------

    // Los de acá abajo son solo el respaldo si tokens.json falta o está roto.
    readonly property JsonAdapter tuning: JsonAdapter {
        property JsonObject material: JsonObject {
            property real thin: 0.28
            property real regular: 0.46
            property real thick: 0.66
            property real opaque: 0.94
        }
        property JsonObject edge: JsonObject {
            property real top: 0.22
            property real bottom: 0.06
        }
        property real shadow: 0.4
        property JsonObject feedback: JsonObject {
            property real hover: 0.08
            property real press: 0.08
            property real track: 0.16
        }
        property JsonObject text: JsonObject {
            property real primary: 0.95
            property real secondary: 0.64
            property real disabled: 0.36
        }
        // 1.0 = espaciado de la grilla tal cual; menos = más apretado.
        property real density: 1.0
    }

    FileView {
        id: file
        path: Quickshell.shellPath("theme/tokens.json")
        adapter: root.tuning
        watchChanges: true
        onFileChanged: reload()
        onLoadFailed: error => console.warn("Theme: no se pudo leer tokens.json:", FileViewError.toString(error))
    }
}
