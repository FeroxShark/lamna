pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// The glass material and what liquid glass needs to know about the system
// (docs/vidrio-liquido.md), with nothing from the shell: the shell uses it
// (theme/Theme takes material, edge, shadow and `liquid` from here), and so
// can any other Quickshell config that links this folder as `glass/` in its
// root (`import qs.glass`; see the shell's CLAUDE.md).
//
//     Glass.material.regular             the tint (thin, regular, thick, opaque)
//     Glass.outline, Glass.sheen         outline and top sheen, like the pill
//     Glass.wallOf("DP-2")               "file:///…jpg" to refract, or ""
//     Glass.movingOn("DP-2")             the wallpaper is a video (rim only)
//     Glass.covers("DP-2", rect)         a window in view intersects rect
//
// Each monitor's wallpaper comes from ~/.config/fondo/<output> or, if that is
// missing, ~/.config/fondo/todos (one line with the path, the format of
// fondo-poner and of the shell's wallpaper/). The shell puts its
// wallpaper/Wallpaper in `wallpaper` so the glass also follows the picker's
// previews; meanwhile (and in other configs) the files are read here.
//
// The tunable values live in tokens.json, next to this file; it reloads by
// itself on save.
Singleton {
    id: root

    // tokens.json has been read.
    readonly property bool ready: tokensFile.loaded

    // --- Material ---------------------------------------------------------

    // Glass tint.
    readonly property color surface: "#101217"
    // More opacity = more separation from the background. Hyprland does the
    // blur (one layerrule per layer namespace).
    readonly property QtObject material: QtObject {
        readonly property color thin: root.alpha(root.surface, root.tuning.material.thin)
        readonly property color regular: root.alpha(root.surface, root.tuning.material.regular)
        readonly property color thick: root.alpha(root.surface, root.tuning.material.thick)
        // For critical legibility.
        readonly property color opaque: root.alpha(root.surface, root.tuning.material.opaque)
    }
    // The usual radius (the shell's Theme.radius.lg).
    readonly property int radius: 20

    // Inner edge of light: brighter at the top, fainter at the bottom.
    readonly property color edgeTop: alpha("#ffffff", tuning.edge.top)
    readonly property color edgeBottom: alpha("#ffffff", tuning.edge.bottom)
    readonly property int edgeWidth: 1
    // Thin outline in the tone opposite to the tint, and top sheen (the pill's
    // with the neutral accent; the shell uses its own, with the chosen
    // accent). Surface leaves them transparent if none are passed.
    readonly property color outline: alpha(mix("#f4f5f7", "#d3d7de", 0.75), 0.3)
    readonly property int outlineWidth: 1
    readonly property color sheen: alpha("#f4f5f7", 0.07)

    // Shadow: large, soft and downward. Its peak alpha outside the glass is
    // half of `tuning.shadow`, right at the bottom edge.
    readonly property color shadow: alpha("#000000", tuning.shadow)
    readonly property int shadowBlur: 32
    readonly property int shadowOffset: 8
    // How far the shadow sticks out of the glass: the window has to leave this
    // margin free around each elevated Surface.
    readonly property int shadowMargin: shadowBlur / 2

    // The opaque solid of Surface.solid (the shell's gamer mode).
    readonly property color solidColor: "#07080b"

    // Liquid glass: the glass refracts the wallpaper like a lens (strong at
    // the edge, nothing in the center), splits the colors a little at the edge
    // and carries a highlight that follows a light (the cursor over it,
    // otherwise a fixed light at the top left of the screen).
    readonly property QtObject liquid: QtObject {
        // How many px the background shifts right at the edge.
        readonly property real refraction: root.tuning.liquid.refraction
        // Width of the lens curve from the edge inward (px): further in, the
        // background looks straight.
        readonly property real bezel: root.tuning.liquid.bezel
        // Separation of R and B from G at the edge (fraction of the shift).
        readonly property real aberration: root.tuning.liquid.aberration
        // Intensity of the edge specular highlight (0..1).
        readonly property real specular: root.tuning.liquid.specular
        // Frosting of the refracted background (mipmap bias: 0 = sharp).
        readonly property real frost: root.tuning.liquid.frost
        // The curve as a fraction of the glass's short side (cap: bezel).
        readonly property real bezelRatio: 0.22
        // The shift as a fraction of the curve (cap: refraction).
        readonly property real refractionRatio: 0.6
        // Center magnification, like a magnifying glass (1 = none).
        readonly property real zoom: root.tuning.liquid.zoom
        // Resolution of the background texture relative to the monitor.
        readonly property real resolution: root.tuning.liquid.resolution
        // The fixed light, as a fraction of the monitor (may fall outside).
        readonly property point light: Qt.point(-0.1, -0.6)
        // Highlight exponent: higher is narrower.
        readonly property real shininess: 3
        // Width of the highlight line hugging the edge (px).
        readonly property real specularWidth: 2.5
        // With a material more opaque than this there is nothing to refract.
        readonly property real opaqueAbove: 0.9
    }

    function alpha(c: color, a: real): color {
        return Qt.rgba(c.r, c.g, c.b, a);
    }
    // From `a` to `b` (t from 0 to 1), channel by channel.
    function mix(a: color, b: color, t: real): color {
        const k = Math.max(0, Math.min(1, t));
        return Qt.rgba(a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k, a.a + (b.a - a.a) * k);
    }

    // --- What is behind -----------------------------------------------------

    // SHELL_LIQUID=0 turns refraction off (the highlight stays);
    // SHELL_LIQUID=force refracts even with a window underneath (only for
    // screenshots and tests).
    readonly property string _liquidEnv: Quickshell.env("SHELL_LIQUID") || Quickshell.env("SHELL_LIQUIDO") || "" // lang-check: no
    readonly property bool enabled: _liquidEnv !== "0"
    readonly property bool forced: _liquidEnv === "force" || _liquidEnv === "forzar" // lang-check: no

    // --- Compositor glass (HyprGlass) ---------------------------------------

    // With the HyprGlass plugin active, Hyprland really refracts what is
    // behind the layers it has registered (hg.layer(namespace) in
    // ~/.config/hypr/hyprland.lua) and replaces the blur there. On those
    // layers Surface draws neither its lens nor its edge nor its shadow: only
    // the `compositorFill` fill, the `compositorSheen` highlight and the
    // content (see below). Checked at startup and on every reload of the
    // Hyprland config (`hyprctl -j hyprglass status`: active and
    // layers.active). GLASS_COMPOSITOR=1 or 0 forces it by hand.
    readonly property string _compositorEnv: Quickshell.env("GLASS_COMPOSITOR") || Quickshell.env("VIDRIO_COMPOSITOR") || "" // lang-check: no
    readonly property bool compositor: _compositorEnv === "1" ? true : _compositorEnv === "0" ? false : _hyprglass
    // The layers HyprGlass handles (copy of the list in hyprland.lua; the
    // plugin does not expose it). A config whose layer is registered there and
    // not here sets `compositorGlass: Glass.compositor` on its Surface.
    readonly property list<string> compositorLayers: ["shell-maqueta", "shell-notifs", "shell-overview", "shell-configuracion", "shell-fondos", "portapapeles-shell", "atajos-shell"]
    // In compositor mode (HyprGlass draws lens, rim and shadow) a translucent
    // Surface paints only a very faint BLACK fill (alpha `compositorFill`)
    // and, if `compositorSheen` > 0, a faint white sheen at the top. No edge,
    // no cursor light and no shadow. Careful: the fill alpha cannot go below
    // 0.06, because the plugin cuts the shape with mask_threshold 0.03 and a
    // fainter shadow or fill would turn into glass. The white sheen is 0 (off)
    // because it lightens the glass and looks gray on a dark background.
    readonly property real compositorFill: 0.06
    readonly property real compositorSheen: 0.0
    // Only used by compositor glass in non-plain mode (opaque material).
    readonly property real compositorTint: 0.18

    property bool _hyprglass: false
    Process {
        id: hyprglassCheck

        command: ["hyprctl", "-j", "hyprglass", "status"]
        running: root._compositorEnv === ""
        stdout: StdioCollector {
            onStreamFinished: {
                let on = false;
                try {
                    const s = JSON.parse(text);
                    on = !!s.active && !!s.features?.layers?.active;
                } catch (e) {
                    // Without the plugin hyprctl answers with text, not JSON.
                }
                root._hyprglass = on;
            }
        }
    }
    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent) {
            if (event.name === "configreloaded" && root._compositorEnv === "")
                hyprglassCheck.running = true;
        }
    }

    // Whoever knows which wallpaper each monitor has: an object with
    // pathOf(output), imageOf(path) and isVideo(path) (the shell's
    // wallpaper/Wallpaper). null = read the files here.
    property var wallpaper: null

    readonly property string home: Quickshell.env("HOME")
    // SHELL_WALLPAPER_CONFIG: another directory (test instances), like wallpaper/.
    readonly property string _wallpaperDirEnv: Quickshell.env("SHELL_WALLPAPER_CONFIG") || Quickshell.env("SHELL_FONDO_CONFIG") || "" // lang-check: no
    readonly property string wallpaperDir: _wallpaperDirEnv || (home + "/.config/fondo/")
    // Where the shell's wallpaper/thumbnails.sh leaves each video's still frame.
    readonly property string videoFrames: (Quickshell.env("XDG_CACHE_HOME") || (home + "/.cache")) + "/shell/fondos/videos/"
    readonly property list<string> videoExts: ["mp4", "webm", "mkv", "mov", "m4v"]

    function isVideo(path: string): bool {
        if (wallpaper)
            return wallpaper.isVideo(path);
        const dot = path.lastIndexOf(".");
        return dot > 0 && videoExts.indexOf(path.substring(dot + 1).toLowerCase()) >= 0;
    }
    function imageOf(path: string): string {
        if (wallpaper)
            return wallpaper.imageOf(path);
        return isVideo(path) ? videoFrames + Qt.md5(path) + ".jpg" : path;
    }
    function pathOf(output: string): string {
        if (wallpaper)
            return wallpaper.pathOf(output);
        return _files[output] || _files.todos || "";
    }

    function wallOf(output: string): string {
        if (!enabled || !output)
            return "";
        const path = pathOf(output);
        return path ? "file://" + imageOf(path) : "";
    }
    // The wallpaper moves (video): the image is a still frame, so only the
    // rim is refracted (where frosting and curve hide the difference) and the
    // center keeps Hyprland's blur, which does see the video.
    function movingOn(output: string): bool {
        if (!output)
            return false;
        const path = pathOf(output);
        return !!path && isVideo(path);
    }

    // Some window in view on `output` intersects `r` (monitor coordinates):
    // what is behind is not the wallpaper.
    function covers(output: string, r: rect): bool {
        return VisibleWindows.covers(output, r);
    }

    // What the files say: { todos: path, <output>: path }. // lang-check: no
    property var _files: ({})
    function _setFile(name: string, path: string) {
        if ((_files[name] || "") === path)
            return;
        const f = Object.assign({}, _files);
        f[name] = path;
        _files = f;
    }

    Instantiator {
        active: root.wallpaper === null && root.enabled
        model: ["todos"].concat(Quickshell.screens.map(s => s.name))

        delegate: FileView {
            id: reader

            required property string modelData

            path: root.wallpaperDir + modelData
            watchChanges: true
            printErrors: false
            onFileChanged: reload()
            onLoaded: root._setFile(modelData, text().split("\n")[0].trim())
            onLoadFailed: root._setFile(modelData, "")
        }
    }

    // --- tokens.json --------------------------------------------------------

    // The ones below are only the fallback if tokens.json is missing or broken.
    readonly property JsonAdapter tuning: JsonAdapter {
        property JsonObject material: JsonObject {
            property real thin: 0.26
            property real regular: 0.32
            property real thick: 0.4
            property real opaque: 0.94
        }
        property JsonObject edge: JsonObject {
            property real top: 0.2
            property real bottom: 0.12
        }
        property real shadow: 0.16
        property JsonObject liquid: JsonObject {
            property real refraction: 26
            property real bezel: 44
            property real aberration: 0.06
            property real specular: 1.0
            property real frost: 1.0
            property real zoom: 1.04
            property real resolution: 1.0
        }
    }

    FileView {
        id: tokensFile

        path: decodeURIComponent(Qt.resolvedUrl("tokens.json").toString().replace(/^file:\/\//, ""))
        adapter: root.tuning
        watchChanges: true
        onFileChanged: reload()
        onLoadFailed: error => console.warn("Glass: could not read tokens.json:", FileViewError.toString(error)) // i18n: no
    }
}
