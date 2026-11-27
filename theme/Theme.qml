pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.glass

// The single place for color, shape, spacing, typography and materials
// (SMOOTHNESS §6). Components use these tokens, never loose values.
// The glass material (tint, material, border, shadow, `liquid`) comes from
// qs.glass (glass/Glass.qml and glass/tokens.json), the module shared with
// other Quickshell configs: here it is only re-exposed.
//
// What Ferox tunes (transparencies, opacities, density, font) comes from
// tokens.json, which reloads on save: no restart needed.
Singleton {
    id: root

    // tokens.json has been read and the chosen font is loaded. The shell's
    // entrance waits for this so no frame shows the fallback values.
    readonly property bool ready: file.loaded && Glass.ready && fontFile.status !== FontLoader.Loading

    // --- Color (§6.4) -----------------------------------------------------

    // Glass tint.
    readonly property color surface: Glass.surface
    // The `onSurface` of §6.4. QML reserves names starting with "on" for
    // signal handlers, hence `text`.
    readonly property color text: alpha("#ffffff", tuning.text.primary)
    readonly property color textMuted: alpha("#ffffff", tuning.text.secondary)
    readonly property color textDisabled: alpha("#ffffff", tuning.text.disabled)
    // Provisional and neutral: the definitive accent comes from the wallpaper.
    // The one picked in Settings (services/Settings) overrides it.
    readonly property color accentDefault: "#d3d7de"
    property color accent: accentDefault
    // Text on the accent: dark, unless the chosen accent is dark (one taken
    // from the screen can be).
    readonly property color accentText: luma(accent) < 0.45 ? stripLight : surface
    // The accents to pick from in Settings, besides the screen one
    // (provisional, until Ferox sees them): the neutral and light tones that
    // read well with dark text on top.
    readonly property list<color> accentSwatches: [accentDefault, "#8fb5f0", "#7fd1c7", "#9ad48a", "#f0c27a", "#f0a08a", "#eaa0c8", "#b9a3f0"]
    readonly property color warning: "#f2c35a"
    readonly property color critical: "#f26d6d"
    readonly property color success: "#7ad69b"
    // Inner light border: lighter at the top, fainter at the bottom.
    readonly property color edgeTop: Glass.edgeTop
    readonly property color edgeBottom: Glass.edgeBottom
    readonly property color shadow: Glass.shadow
    // Dimming of what is not selected (the screenshot selector).
    readonly property color scrim: alpha("#000000", tuning.scrim)
    // The workspace view (Super held, `overview/`): a glass strip under the
    // pill with one live thumbnail per workspace. Height of each thumbnail;
    // the width follows the monitor's aspect ratio.
    readonly property int wsTileHeight: 100
    // The smallest they shrink to if not all fit (many workspaces).
    readonly property int wsTileMinHeight: 56
    // How much of the monitor width the whole strip may take.
    readonly property real wsStripMaxWidth: 0.9
    // The active one in the Super view has to be visible at a glance (Ferox
    // 2026-11-11): an accent ring thicker than the usual focus, and the other
    // thumbnails under a `scrim` veil with this opacity.
    readonly property int wsActiveRing: 3
    readonly property real wsInactiveDim: 0.5
    // Pressable's feedback layers (§4). They add up: pressed = hover + press.
    readonly property color hoverTint: alpha("#ffffff", tuning.feedback.hover)
    readonly property color pressTint: alpha("#ffffff", tuning.feedback.press)
    // A Slider's track (the unfilled part).
    readonly property color track: alpha("#ffffff", tuning.feedback.track)
    // Opacity of a muted control (the volume slider and number while the
    // system is muted).
    readonly property real mutedOpacity: tuning.feedback.muted
    // Fill of the active workspace when it has windows: the accent, but
    // translucent, so the icons on top stay readable.
    readonly property color activeFill: alpha(accent, tuning.feedback.active)
    // The cards inside a panel (Settings): a veil barely lighter than the
    // glass, the line between its rows and the background of a standalone
    // icon (the tile of a symbol).
    readonly property color card: alpha("#ffffff", tuning.feedback.hover * 0.6)
    readonly property color divider: alpha("#ffffff", tuning.feedback.hover * 0.8)
    readonly property color tile: alpha("#ffffff", tuning.feedback.hover * 1.2)
    // The color of the volume level (the volume OSD, Ferox 2026-10-07: "I
    // don't see it change color with the level"). Continuous, by stops
    // (levelColor): cool when low, the accent at half, warm near 100 %, past
    // 100 % the warning color and at 150 % the critical one; gray when muted.
    readonly property color levelLow: "#7fa9dc"
    readonly property color levelHigh: "#e9b47f"
    readonly property color levelMuted: "#8a8f99"
    // Where the level is fully a warning: the over-100 % stretch of the OSD
    // bar starts at this color (bar/VolumeOsd).
    readonly property real levelWarnAt: 1.1
    // Where each color falls, in level (1 = 100 %).
    readonly property var levelStops: [
        { at: 0, color: levelLow },
        { at: 0.5, color: accent },
        { at: 1, color: levelHigh },
        { at: levelWarnAt, color: warning },
        { at: 1.5, color: critical }
    ]
    // The volume OSD, while visible, takes the place of the pill (Ferox
    // 2026-10-07: double the size was "too much"): it grows downwards and
    // sideways, without moving what it covers (BarA). Its content is drawn at
    // this size and scaled down, so it comes out sharp.
    readonly property real osdScale: 1.3

    // The bar and its volume OSD stand out from the background (Ferox
    // 2026-10-07: "it's flat, sometimes it looks like nothing"):
    // The glass tint is dark: outline and sheen go on the light side.
    readonly property bool surfaceDark: luma(surface) < 0.5
    // The tone opposite to the glass tint: light if it is dark, dark if light.
    readonly property color surfaceContrary: surfaceDark ? stripLight : stripDark
    // Thin outline of the bar, in the opposite tone, on the outer edge. It has
    // the accent mixed in (outlineAccent): the one picked in Settings shows on
    // the pill (Ferox 2026-10-09: "I don't see it reflected anywhere"). With
    // the default neutral it barely changes.
    readonly property real outlineAccent: 0.75
    readonly property color outline: alpha(mix(surfaceContrary, accent, outlineAccent), 0.3)
    // Width of the bar outline (px).
    readonly property int outlineWidth: Glass.outlineWidth
    // Sheen at the top of the bar glass, fading downwards: gives it body.
    readonly property color sheen: alpha(surfaceContrary, 0.07)
    // The outline of a critical notification (notifs/), instead of `outline`.
    readonly property color criticalOutline: alpha(critical, 0.6)

    // Muted microphone (mute/ and the tab in bar/BarA): an inset red frame on
    // every screen and a glass tab hanging from the pill. Provisional, until
    // Ferox sees them.
    // The frame: distance from the edge and radius of its line; brackets up
    // to `muteFrameArm` from each corner and a half-width mark
    // `muteFrameMark` in the middle of each edge; the thin line goes at
    // `muteFrameThinAlpha`. The inward glow (reach and alpha) and how much it
    // is boosted in the corners (extra alpha and reach). On muting, the frame
    // shows at full strength and, after `Motion.muteHoldMs`, drops to
    // `muteFrameRest` (0..1 of that intensity): readable at a glance, not
    // annoying.
    readonly property int muteFrameInset: 10
    readonly property int muteFrameRadius: 14
    readonly property int muteFrameArm: 72
    readonly property int muteFrameMark: 16
    readonly property real muteFrameThick: 2.25
    readonly property real muteFrameThin: 1
    readonly property real muteFrameThinAlpha: 0.3
    readonly property int muteFrameGlowReach: 16
    readonly property real muteFrameGlowAlpha: 0.22
    readonly property real muteFrameCornerBoost: 0.6
    readonly property int muteFrameCornerReach: 90
    readonly property real muteFrameRest: 0.55
    // The tab: width, how far it hangs below the pill's bottom edge, bottom
    // radius and the concave fillet joining it to the pill (px); the glass is
    // `surface` with `critical` mixed in at `muteDropTint` and alpha
    // `muteDropAlpha`; the icon (scale over its 16 px box).
    readonly property int muteDropWidth: 44
    readonly property int muteDropDepth: 28
    readonly property int muteDropRadius: 14
    readonly property int muteDropFillet: 9
    readonly property real muteDropTint: 0.22
    readonly property real muteDropAlpha: 0.55
    readonly property real muteDropIconScale: 1.125
    // What the tab takes below the pill at its lowest drop (with the bounce):
    // what the pill window leaves free underneath.
    readonly property int muteDropReach: muteDropDepth + space.md

    // Cursor across monitors (cursorfx/; Ferox's request 2026-10-21).
    // Provisional, until Ferox sees them. The effect lives in a strip along
    // the edge that was crossed: `cursorFxDepth` deep.
    // Seam: half length of the light line, its thickness, the reach of the
    // glow and how much the center lights up (white). Membrane: how deep it is
    // drawn (inside, so the curve shows), how far it sinks on crossing, the
    // width of the curve and its length on each side. Ripple: the maximum
    // radii of the two rings. The echo on the exit edge is shorter and
    // fainter. The last two factors map the sliders (0..100) to the real size
    // and intensity.
    readonly property int cursorFxDepth: 96
    readonly property int cursorFxSeamHalf: 280
    readonly property real cursorFxSeamWidth: 3
    readonly property int cursorFxGlow: 16
    readonly property real cursorFxHot: 0.85
    readonly property int cursorFxMembInset: 12
    readonly property int cursorFxMembDip: 24
    readonly property int cursorFxMembSigma: 110
    readonly property int cursorFxMembHalf: 300
    readonly property real cursorFxMembWidth: 2
    readonly property int cursorFxWaveRadius: 22
    readonly property real cursorFxWaveInner: 0.7
    readonly property real cursorFxEchoAlpha: 0.45
    readonly property real cursorFxEchoLength: 0.5
    readonly property real cursorFxSizeMin: 0.5
    readonly property real cursorFxAlphaMin: 0.3
    // How close to the shared edge the cursor has to be, when we learn of the
    // monitor change, for it to count as a crossing.
    readonly property int cursorFxReach: 64

    // The pill with gamer mode on (services/Gamer; Ferox's request
    // 2026-10-10: without blur the glass "looks ugly and the text is hard to
    // read"). It is not the glass without blur: it is an opaque, almost black
    // solid, with full white text and more weight (`type.*Strong`). Over a
    // light game the solid sets it apart; over a dark one, the outline,
    // stronger than `outline`. No sheen or shadow: there is nothing to blend
    // with what is behind. Provisional, until Ferox sees them.
    readonly property color gamerSurface: "#07080b"
    readonly property color gamerText: "#ffffff"
    // The data labels ("GPU", "Ping").
    readonly property color gamerTextMuted: alpha("#ffffff", 0.72)
    readonly property color gamerOutline: alpha(mix(stripLight, accent, outlineAccent), 0.65)
    // The temperature backgrounds (GamerStats, Ferox 2026-11-22): from cold to
    // very hot, blended between stops. Solid (Ferox: "stronger color"), with
    // the number in dark on top: white doesn't read over these light tones.
    readonly property var gamerHeat: [levelLow, success, warning, critical]
    readonly property real gamerHeatAlpha: 1
    readonly property color gamerHeatText: gamerSurface

    // --- Materials (§6.1) -------------------------------------------------

    // More opacity = more separation from the background. Hyprland does the blur.
    readonly property QtObject material: Glass.material

    // --- Shape (§6.2) -----------------------------------------------------

    readonly property QtObject radius: QtObject {
        readonly property int xs: 6
        readonly property int sm: 10
        readonly property int md: 14
        readonly property int lg: 20
        readonly property int xl: 28
    }

    // 4 px grid, multiplied by the density and rounded to the pixel.
    readonly property QtObject space: QtObject {
        readonly property int xs: root.dense(4)
        readonly property int sm: root.dense(8)
        readonly property int md: root.dense(12)
        readonly property int lg: root.dense(16)
        readonly property int xl: root.dense(24)
        readonly property int xxl: root.dense(32)
    }

    // Minimum click area in the bar (§4).
    readonly property int hitTarget: 32

    // The pill's "notch" mode (bar/Bar): what separates it from the top edge
    // and from the first window. One pixel: attached, not resting on it.
    readonly property int notchGap: 1
    // Side pill (DP-1, DP-2): the gap above and below it is this fraction of
    // gaps_out (Ferox 2026-10-07: with the whole gaps_out it is "too much",
    // half on each side).
    readonly property real lateralGap: 0.5
    // "Floating" mode: height of the line the pill collapses into when a
    // window crosses it. Ferox asked for it bigger (2026-10-07; it was
    // space.xs): odd, to sit pixel-centered in the 11 px strip between the
    // edge and the windows (gaps_out 10 + border 1), 2 on each side.
    readonly property int strip: 7
    // The line is a solid color: a gray between stripDark and stripLight, the
    // continuous inverse of the luminance of what is behind it (sampled by
    // bar/StripTone): white over black, dark over white, and over a gray
    // whichever contrasts.
    readonly property color stripDark: surface
    readonly property color stripLight: "#f4f5f7"
    // Background luminance (0..1) below which the line goes to the light side
    // and above which it goes to the dark side. In between it stays on its
    // current side: hysteresis, so a gray background doesn't make it jump
    // sides.
    readonly property real stripLumaLow: 0.45
    readonly property real stripLumaHigh: 0.55
    // Minimum distance (in luminance, 0..1) between the line and the
    // background: the inverse (1 - luminance) is pushed to the end of its side
    // until it is met, so over a mid gray it is never invisible.
    readonly property real stripContrast: 0.5
    // The least the gray has to change from one sample to the next for the
    // line to change color (about 5 of 255): less is noise.
    readonly property real stripGrayStep: 0.02
    // What is sampled around the line (px, to the sides and below): what is
    // right behind it, without the line itself, which shows in the capture.
    readonly property int stripSampleMargin: 2
    // Percentile of the extremes (0..0.5) of what is behind: the gray is
    // pushed until it contrasts with the lightest 10 % (light line) or the
    // darkest 10 % (dark line), so a mixed area doesn't leave it invisible.
    readonly property real stripPercentile: 0.1
    // 1 px border (edgeWidth) in the tone opposite to the line's, on the
    // inside: how much of the opposite is mixed over the line color (0..1).
    // 0 = no border. Whole (Ferox, 2026-10-07: at 0.25 it didn't show).
    readonly property real stripBorder: 1

    // Lock screen (lock/LockView), provisional until Ferox sees it. Hyprland
    // doesn't blur the lock surfaces (they are not layers: there is no
    // layerrule), so the whole background is blurred in QML: lockBlur (0..1)
    // of lockBlurMax px, and lockDim darkens it so the clock reads over a
    // light background. Both come in with the view and leave on unlock: the
    // sharp background remains, the same as the desktop's.
    readonly property real lockBlur: 1.0
    readonly property int lockBlurMax: 48
    readonly property color lockDim: alpha("#000000", 0.3)
    // Ghost (no blur): a soft round shadow behind the clock and the info, so
    // they read over a light background without covering it.
    readonly property color lockShade: alpha("#000000", 0.3)
    // How far that shadow reaches, in monitor widths (the radius where it is
    // already transparent).
    readonly property real lockShadeReach: 0.42
    // The info pills of the lock screen (battery, notifications, weather): the
    // height of the bar pill.
    readonly property int lockChipHeight: hitTarget + space.xs
    // Width of the field and of the music card, stacked in a column.
    readonly property int lockFieldWidth: space.xxl * 11
    // The giant lock screen clock (Ferox 2026-11-15, direction A "Depth":
    // behind the wallpaper's character, wallpaper/Cutout). In Inter Display
    // Bold, with tight letters; size and position in fractions of the monitor
    // height: lockHeroSize is the font size, lockHeroTop the top edge of the
    // numbers. Awake it shrinks to lockHeroAwake and moves up lockHeroLift.
    readonly property string lockHeroFamily: "Inter Display" // i18n: no
    readonly property real lockHeroSize: 0.37
    readonly property real lockHeroTop: 0.137
    // Letter spacing, in em.
    readonly property real lockHeroTracking: -0.035
    readonly property real lockHeroAwake: 0.62
    readonly property int lockHeroLift: space.xxl + space.sm
    function lockHeroFont(screenHeight: real): font {
        const px = Math.max(1, Math.round(screenHeight * lockHeroSize));
        return Qt.font({
            family: lockHeroFamily,
            pixelSize: px,
            weight: weight.bold,
            letterSpacing: px * lockHeroTracking,
            variableAxes: { "wght": weight.bold },
            features: { "tnum": 1 }
        });
    }
    // Over a light background (Ferox 2026-11-15) the lock screen clock and
    // date drop the white and take the background accent, darkened until it
    // contrasts lockInkContrast with what is behind them (lockInk). Light =
    // the mean relative luminance behind the numbers (wallpaper/cutout.py)
    // reaches lockInkFrom.
    readonly property real lockInkFrom: 0.35
    readonly property real lockInkContrast: 4.5
    function lockInk(base: color, bgLuma: real): color {
        const target = (bgLuma + 0.05) / lockInkContrast - 0.05;
        const h = Math.max(0, base.hslHue);
        const s = base.hslHue < 0 ? 0 : base.hslSaturation;
        let lo = 0;
        let hi = base.hslLightness;
        if (relLuma(Qt.hsla(h, s, hi, 1)) <= target)
            return Qt.hsla(h, s, hi, 1);
        // The highest lightness (the most vivid tone) that still contrasts.
        for (let i = 0; i < 14; i++) {
            const mid = (lo + hi) / 2;
            if (relLuma(Qt.hsla(h, s, mid, 1)) <= target)
                lo = mid;
            else
                hi = mid;
        }
        return Qt.hsla(h, s, lo, 1);
    }
    // Password field dots: diameter and spacing.
    readonly property int lockDot: space.sm
    readonly property int lockDotGap: space.sm
    // Scale a new dot is born from (and returns to when deleted).
    readonly property real lockDotFrom: 0.2

    // Recording dot (recording/) at the left end of the pill or the line:
    // color, diameter (on the line, what fits) and the opacity it drops to in
    // the pulse.
    readonly property color recording: critical
    readonly property int recordingDot: 6
    readonly property real recordingPulseMin: 0.4

    // Inner light border of the glass and keyboard focus ring.
    readonly property int edgeWidth: Glass.edgeWidth
    readonly property int focusWidth: 2

    // Glass shadow (§6.1): large, soft and downwards. Its maximum alpha outside
    // the glass is half of `shadow` (glass/tokens.json), right at the bottom
    // edge; Hyprland's ignore_alpha comes from there (CLAUDE.md §8).
    readonly property int shadowBlur: Glass.shadowBlur
    readonly property int shadowOffset: Glass.shadowOffset
    // How far the shadow extends past the glass: the window has to leave this
    // margin free around each elevated Surface.
    readonly property int shadowMargin: Glass.shadowMargin

    // Liquid glass (qs.glass/Surface, docs/vidrio-liquido.md): the tokens live
    // in glass/tokens.json (`liquid`).
    readonly property QtObject liquid: Glass.liquid

    // --- Typography (§6.3) ------------------------------------------------

    // Comes from tokens.json. Ferox picks it with the font tester
    // (debug/FontLab.qml), which changes it live with setFont() and saves it
    // with saveFont().
    readonly property string fontFamily: tuning.font.family
    // Folder of the fonts that are not installed on the system.
    readonly property string fontDir: Quickshell.shellPath("fonts/candidates")
    // On low-density 1080p, small text needs native hinting.
    readonly property int textRenderType: Text.NativeRendering

    readonly property QtObject weight: QtObject {
        readonly property int regular: Font.Normal
        readonly property int medium: Font.Medium
        readonly property int semibold: Font.DemiBold
        readonly property int bold: Font.Bold
    }

    // For `font: Theme.type.body`. All of them have tabular digits.
    readonly property QtObject type: QtObject {
        readonly property font caption: root.font(11, root.weight.regular)
        readonly property font label: root.font(12, root.weight.medium)
        readonly property font body: root.font(13, root.weight.regular)
        // Heavier, for gamer mode (the date and the pill data over the solid,
        // `gamerSurface`).
        readonly property font labelStrong: root.font(12, root.weight.semibold)
        readonly property font bodyStrong: root.font(13, root.weight.semibold)
        readonly property font title: root.font(16, root.weight.semibold)
        readonly property font display: root.font(32, root.weight.semibold)
        // The one for monitors without a field: small, there the background is
        // what shows.
        readonly property font heroSmall: root.font(48, root.weight.medium)
        // The lock screen date, above the giant clock (lockHeroFont).
        readonly property font lockDate: root.font(28, root.weight.semibold)
    }

    // Settings icons (settings/SymbolIcon): Material Symbols Rounded, by
    // ligature name ("palette", "memory"...). Rounder than Outlined, like the
    // rest of the shell.
    readonly property string symbolFamily: "Material Symbols Rounded" // i18n: no

    // --- Helpers ----------------------------------------------------------

    // Relative luminance (0..1), ignoring transparency.
    function luma(c: color): real {
        return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b;
    }

    function alpha(c: color, a: real): color {
        return Qt.rgba(c.r, c.g, c.b, a);
    }

    // True relative luminance (linearized sRGB, the WCAG one), to compute
    // contrast.
    function relLuma(c: color): real {
        const f = v => v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
        return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b);
    }

    // From `a` to `b` (t from 0 to 1), channel by channel.
    function mix(a: color, b: color, t: real): color {
        const k = Math.max(0, Math.min(1, t));
        return Qt.rgba(a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k, a.a + (b.a - a.a) * k);
    }

    // The color of a volume level (levelStops), interpolated between the two
    // stops around it; `muted` (0..1, spring-driven) takes it to gray.
    function levelColor(level: real, muted: real): color {
        const stops = levelStops;
        let c = stops[stops.length - 1].color;
        if (level <= stops[0].at) {
            c = stops[0].color;
        } else {
            for (let i = 1; i < stops.length; i++) {
                if (level <= stops[i].at) {
                    const a = stops[i - 1];
                    const b = stops[i];
                    c = mix(a.color, b.color, (level - a.at) / (b.at - a.at));
                    break;
                }
            }
        }
        return mix(c, levelMuted, muted);
    }

    function dense(px: real): int {
        return Math.round(px * tuning.density);
    }

    function font(px: int, weight: int): font {
        return fontFor(fontFamily, px, weight);
    }

    // Same with another family: to show a font other than the shell's.
    function fontFor(family: string, px: int, weight: int): font {
        return Qt.font({
            family: family,
            pixelSize: px,
            weight: weight,
            // A variable font loaded with FontLoader doesn't take the weight from
            // `weight`: it stays at the file's default. It has to be asked for on the
            // axis. It changes nothing for a font with one file per weight.
            variableAxes: { "wght": weight },
            features: { "tnum": 1 }
        });
    }

    // `font` with another family, same size and weight.
    function restyle(font: font, family: string): font {
        return fontFor(family, font.pixelSize, font.weight);
    }

    // URL of a file in fontDir. The names have brackets ("[wght]").
    function fontUrl(file: string): url {
        return "file://" + fontDir.split("/").map(encodeURIComponent).join("/") + "/" + encodeURIComponent(file);
    }

    // Concentric radius: inner = outer − padding.
    function innerRadius(outer: real, padding: real): real {
        return Math.max(0, outer - padding);
    }

    // --- Live font ---------------------------------------------------------

    // Changes the font of the whole shell. `file` is its file inside fontDir,
    // or "" if installed on the system. Doesn't touch tokens.json: saveFont()
    // does that.
    function setFont(family: string, file: string) {
        tuning.font.file = file;
        tuning.font.family = family;
    }

    // Goes back to the saved one.
    function resetFont() {
        setFont(savedFont.family, savedFont.file);
    }

    // Writes the current font to tokens.json without blocking the UI thread.
    // Reports with fontSaved() or fontSaveFailed().
    function saveFont() {
        _writing = snapshot();
        file.setText(JSON.stringify(_writing, null, 2) + "\n");
    }

    signal fontSaved()
    signal fontSaveFailed(string reason)

    // The one in the file, and whether the running one differs.
    property var savedFont: ({ family: "Inter", file: "" }) // i18n: no
    readonly property bool fontDirty: tuning.font.family !== savedFont.family || tuning.font.file !== savedFont.file

    property var _writing: null

    // All values as a plain object, shaped like tokens.json.
    function snapshot(): var {
        const t = tuning;
        return {
            scrim: t.scrim,
            feedback: { hover: t.feedback.hover, press: t.feedback.press, track: t.feedback.track, active: t.feedback.active },
            text: { primary: t.text.primary, secondary: t.text.secondary, disabled: t.text.disabled },
            density: t.density,
            font: { family: t.font.family, file: t.font.file }
        };
    }

    // The chosen font, if it is not a system one. Loading a local file is
    // immediate, and one the tester already loaded is not read again.
    FontLoader {
        id: fontFile
    }
    // When going back to a system font, FontLoader keeps the last file:
    // emptying its `source` makes it try to load "", which gives a warning and
    // stalls the UI thread for about 16 ms.
    function _loadFontFile() {
        if (tuning.font.file !== "")
            fontFile.source = fontUrl(tuning.font.file);
    }
    Connections {
        target: root.tuning.font

        function onFileChanged() {
            root._loadFontFile();
        }
    }
    Component.onCompleted: _loadFontFile()

    // --- Live-tunable values ----------------------------------------------

    // The ones below are only the fallback if tokens.json is missing or broken.
    readonly property JsonAdapter tuning: JsonAdapter {
        property real scrim: 0.55
        property JsonObject feedback: JsonObject {
            property real hover: 0.08
            property real press: 0.08
            property real track: 0.16
            property real active: 0.22
            property real muted: 0.4
        }
        property JsonObject text: JsonObject {
            property real primary: 0.95
            property real secondary: 0.64
            property real disabled: 0.36
        }
        // 1.0 = grid spacing as is; less = tighter.
        property real density: 1.0
        property JsonObject font: JsonObject {
            property string family: "Inter" // i18n: no
            // File inside fontDir; "" = installed on the system.
            property string file: ""
        }
    }

    FileView {
        id: file
        path: Quickshell.shellPath("theme/tokens.json")
        adapter: root.tuning
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.savedFont = root.snapshot().font
        onLoadFailed: error => console.warn("Theme: could not read tokens.json:", FileViewError.toString(error)) // i18n: no
        onSaved: {
            root.savedFont = root._writing.font;
            root.fontSaved();
        }
        onSaveFailed: error => {
            console.warn("Theme: could not save tokens.json:", FileViewError.toString(error));
            root.fontSaveFailed(FileViewError.toString(error));
        }
    }
}
