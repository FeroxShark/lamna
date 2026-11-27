pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Widgets
import qs.motion
import qs.theme
import qs.ui
import qs.wallpaper
import qs.i18n
import qs.bar
import qs.notifs
import qs.settings
import qs.services as Services

// What is seen on a locked monitor: the Ghost lock screen (Ferox 2026-11-15,
// direction A "Depth"). Locked and idle (Lock.awake false), that monitor's
// desktop wallpaper (Wallpaper.pathOf) sharp, and if it is a video, playing
// (LockVideo). On the field monitor (Lock.fieldScreen), at the top, the giant
// clock (Theme.lockHeroFont) behind the wallpaper's character: on top of the
// clock goes the same wallpaper masked with the character cutout
// (wallpaper/Cutout), so the character stays in front. If there is no cutout (a
// video, rembg not installed, no character, or one that would cover the time)
// the clock goes in front, with a round soft shadow behind (Theme.lockShade).
// The long date goes above the clock and at the bottom a row of info pills: the
// notebook battery, the unread notifications grouped by app (icon and how many,
// never the content) and the weather (Services.Weather). On the other monitors,
// the small clock and the date, in the center.
//
// Awake (a key, a click, moving the mouse) the blur comes in with the veil
// (Theme.lockBlur, Theme.lockDim), the character fades (the clock stays in
// front), the clock shrinks (Theme.lockHeroAwake) and rises, the date and the
// info leave, and these appear: the password field, a glass pill with the
// initial (or ~/.face) of whoever locked and the dots; below, the status (wrong
// password, verifying, Caps Lock); at the bottom, the playing music with its
// three buttons; bottom right, power off and restart (with confirmation: see
// "Power"). Without input for Motion.lockGhostMs it goes back to ghost (Lock).
// Used by LockSession (one per lock surface) and LockDemo.
//
// It enters when the wallpaper has finished decoding: the wallpaper arrives
// zooming in from the tint (Motion.zoomAt, `gentle`), the clock flies from the
// pill one (translate and scale, `gentle`) and the date and info arrive with it
// (fade + offsetAt). Waking and sleeping use `smooth` / `smoothExit`. On unlock
// everything leaves (`smoothExit`), the wallpaper stays sharp and the clock
// flies back to the pill; only when both have arrived is the lock released
// (Lock._finish) and the real pill appears in the same place. A rejection shakes
// the field (Motion.shakeSteps over a `snappy`) and lights its outline in
// `critical`; with reducedMotion there is no shake, flight or displacement, only
// the fades and the message remain.
//
// Keyboard: any monitor that has focus writes into Lock.buffer; every key wakes
// (and the letter is typed all the same). Enter verifies, Esc empties the
// field, Backspace deletes (Ctrl+Backspace, everything). Caps Lock asks Lock to
// look at the keyboard state. Tab moves to the power buttons; typing with focus
// there sends it back to the field.
// The blur is done in QML (MultiEffect, once per image; entering and leaving
// only changes how much; the video pauses while awake, so the blur is not
// redone every frame): Hyprland does not blur the lock surfaces.
Item {
    id: root

    required property ShellScreen screen
    // Show what a monitor without a field shows, even if this is the field one (the
    // side demo).
    property bool lateral: false
    // `screen` becomes null again when the compositor releases the lock surface:
    // the ?. avoid the TypeErrors of the teardown.
    readonly property bool withField: !lateral && screen?.name === Lock.fieldScreen
    readonly property string wallpaper: screen ? Wallpaper.pathOf(screen.name) : ""
    readonly property bool isVideo: Wallpaper.isVideo(wallpaper)
    // Wallpaper ready to enter (or there is none: only the tint enters). For a
    // video, its poster (the frame thumbnails.sh took) until it starts.
    // Only after the first frame: with the image already cached, Image is ready on
    // creation and the springs would be born at their destination (no entrance and
    // no clock flight).
    // The first entrance also waits for the character mask (if any), so the clock
    // is born behind it; one that arrives later (the wallpaper changed with the
    // lock on) enters with its fade, without redoing the entrance.
    readonly property bool loaded: _born && (wallpaper === "" || wall.status === Image.Ready || wall.status === Image.Error) && (_entered || mask.status !== Image.Loading)
    property bool _born: false
    property bool _entered: false
    // Outside the `loaded` change (otherwise it is a binding loop).
    onLoadedChanged: if (loaded) Qt.callLater(() => root._entered = true)
    Component.onCompleted: Qt.callLater(() => _born = true)

    // Depth: the character mask of this wallpaper (wallpaper/Cutout), or "" if the
    // clock goes in front.
    readonly property string depthMask: withField && !isVideo && wallpaper !== "" ? Cutout.mask(Wallpaper.imageOf(wallpaper), screen?.width ?? 0, screen?.height ?? 0) : ""
    Spring {
        id: depthIn
        objectName: "lock.depth"
        token: Motion.smooth
        fade: true
        to: root.depthMask !== "" && mask.status === Image.Ready ? 1 : 0
    }
    readonly property real depthShown: Math.max(0, Math.min(1, depthIn.value))

    // Ink: over a light wallpaper (what shows behind the digits reaches
    // Theme.lockInkFrom) the clock and the date take the wallpaper accent darkened
    // until it contrasts (Theme.lockInk), without shadow; otherwise, white with
    // shadow. Crosses with `smooth` if the wallpaper changes with the lock on.
    readonly property real behindLuma: withField && !isVideo && wallpaper !== "" ? Cutout.light(Wallpaper.imageOf(wallpaper), screen?.width ?? 0, screen?.height ?? 0) : -1
    readonly property bool inkOn: behindLuma >= Theme.lockInkFrom
    onInkOnChanged: if (!_entered) inkIn.jump(inkOn ? 1 : 0)
    Spring {
        id: inkIn
        objectName: "lock.ink"
        token: Motion.smooth
        fade: true
        to: root.inkOn ? 1 : 0
    }
    readonly property real inkShown: Math.max(0, Math.min(1, inkIn.value))
    readonly property color inkBase: Services.Settings.validAccent(Services.Settings.wallAccent) ? Services.Settings.wallAccent : Theme.surface
    readonly property color clockColor: Theme.mix(Theme.text, Theme.lockInk(inkBase, Math.max(0, behindLuma)), inkShown)

    // Awake: the blur, the veil and what can be touched. On unlock it leaves with
    // the rest.
    readonly property bool awake: Lock.awake && !Lock.unlocking
    Spring {
        id: wake
        objectName: "lock.awake"
        token: root.awake ? Motion.smooth : Motion.smoothExit
        fade: true
        to: root.loaded && root.awake ? 1 : 0
    }
    readonly property real awakeShown: Math.max(0, Math.min(1, wake.value))
    // What exists only while awake: the field, the status, the music, power.
    readonly property real controlsShown: uiShown * awakeShown

    readonly property int fieldW: Theme.lockFieldWidth
    readonly property int fieldH: Theme.hitTarget + Theme.space.lg
    readonly property int fieldPad: Theme.space.xl
    // The initial goes inside the pill, concentric.
    readonly property int avatarInset: Theme.space.sm
    readonly property int avatarSize: fieldH - avatarInset * 2
    // The dots are centered in what is left to the right of the initial.
    readonly property int dotsLeft: avatarInset + avatarSize + Theme.space.md
    readonly property real dotsCenter: (dotsLeft + fieldW - fieldPad) / 2
    readonly property int maxDots: Math.floor((fieldW - fieldPad - dotsLeft + Theme.lockDotGap) / (Theme.lockDot + Theme.lockDotGap))
    // Lit dots. A new one enters with a pop (Theme.lockDotFrom → 1, `bouncy`) and
    // deletion leaves in reverse (`snappyExit`); the group recenters with `smooth`.
    // If several leave at once (rejection, Esc) they leave in a left-to-right sweep
    // (Motion.stagger), while the field shakes.
    readonly property int dotCount: Math.min(Lock.buffer.length, maxDots)
    property int _dotsOn: 0
    onDotCountChanged: {
        const n = dotCount;
        const swept = _dotsOn - n > 1;
        for (let i = Math.min(n, _dotsOn); i < Math.max(n, _dotsOn); i++)
            dots.itemAt(i)?.show(i < n, swept ? Motion.stagger(i - n) : 0);
        _dotsOn = n;
    }

    // What is said below the field, from most to least important: the error, that
    // PAM is taking long, Caps Lock. Empty = nothing.
    readonly property string status: Lock.message !== "" ? "error" : busyShown ? "busy" : Lock.capsLock ? "caps" : ""
    // "Verifying…" only if PAM takes long (Motion.lockBusyDelayMs).
    property bool busyShown: false
    Timer {
        interval: Motion.lockBusyDelayMs
        running: Lock.busy
        onTriggered: root.busyShown = true
    }
    Connections {
        target: Lock

        function onBusyChanged() {
            if (!Lock.busy)
                root.busyShown = false;
        }
        function onBufferChanged() {
            root.armed = "";
        }
        function onUnlockingChanged() {
            root.armed = "";
        }
        // Asleep, the power buttons are disabled: if one had the Tab focus, the focus
        // goes back to the view (otherwise the keys would not reach anywhere and would
        // not wake it).
        function onAwakeChanged() {
            if (!Lock.awake)
                root._toField();
        }
    }

    // Entrance of the wallpaper and the rest; the rest (and the blur) also leaves
    // on unlock.
    Spring {
        id: bgIn
        objectName: "lock.wallpaper"
        token: Motion.gentle
        fade: true
        to: root.loaded ? 1 : 0
    }
    Spring {
        id: ui
        objectName: "lock.ui"
        token: Lock.unlocking ? Motion.smoothExit : Motion.gentle
        fade: true
        to: root.loaded && !Lock.unlocking ? 1 : 0
        onSettled: root._maybeFinish()
    }
    readonly property real uiShown: Math.max(0, Math.min(1, ui.value))
    // The clock flight: 0 = in the pill, 1 = in its place.
    Spring {
        id: fly
        objectName: "lock.clock"
        token: Lock.unlocking ? Motion.smoothExit : Motion.gentle
        to: root.loaded && !Lock.unlocking ? 1 : 0
        onSettled: root._maybeFinish()
    }
    // The lock is released when everything has left and the clock reached the pill.
    function _maybeFinish() {
        if (Lock.unlocking && !ui.running && ui.value === 0 && !fly.running && fly.value === 0)
            Lock._finish();
    }
    // Field shake, in pixels.
    Spring {
        id: shake
        objectName: "lock.shake"
        token: Motion.snappy
    }
    Timer {
        id: shaker
        property int step: 0
        interval: Motion.shakeStep
        repeat: true
        onTriggered: {
            shake.to = Motion.shakeSteps[step] * Motion.shakeOffset;
            step += 1;
            if (step >= Motion.shakeSteps.length)
                stop();
        }
    }
    // The field outline in `critical` while there is an error.
    Spring {
        id: errorTint
        token: Lock.messageIsError && Lock.message !== "" ? Motion.snappy : Motion.smoothExit
        fade: true
        to: Lock.messageIsError && Lock.message !== "" ? 1 : 0
    }
    Connections {
        target: Lock

        function onRejected() {
            if (!root.withField || Motion.reducedMotion)
                return;
            shaker.step = 0;
            shaker.restart();
            shaker.triggered();
        }
    }

    // --- Keyboard --------------------------------------------------------

    focus: true
    // Tab goes around: the field, power off, restart and the field again.
    activeFocusOnTab: true
    // Keys a power button does not take (all but Space and Enter) bubble up to
    // here: focus goes back to the field and the button is disarmed.
    function _toField() {
        armed = "";
        if (!activeFocus)
            forceActiveFocus();
    }
    Keys.onPressed: event => {
        // Every key wakes; the first one, asleep, is typed all the same.
        const wasAwake = Lock.awake;
        Lock.wake();
        event.accepted = true;
        switch (event.key) {
        case Qt.Key_Escape:
            _toField();
            if (wasAwake)
                Lock.clear();
            return;
        case Qt.Key_Return:
        case Qt.Key_Enter:
            _toField();
            Lock.submit();
            return;
        case Qt.Key_Backspace:
            _toField();
            if (event.modifiers & Qt.ControlModifier)
                Lock.clear();
            else
                Lock.backspace();
            return;
        case Qt.Key_CapsLock:
            return;
        }
        // Printable text, without Ctrl or Alt shortcuts.
        if (event.text !== "" && event.text.charCodeAt(0) >= 32 && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier))) {
            _toField();
            Lock.type(event.text);
        } else {
            event.accepted = false;
        }
    }
    // On release the keyboard has already changed state.
    Keys.onReleased: event => {
        if (event.key === Qt.Key_CapsLock) {
            event.accepted = true;
            Lock.checkCaps();
        }
    }

    // --- Wallpaper -------------------------------------------------------

    Rectangle {
        anchors.fill: parent
        color: Theme.surface
    }
    // Touching anything else disarms the power button; touching wakes.
    MouseArea {
        anchors.fill: parent
        onPressed: {
            root.armed = "";
            Lock.wake();
        }
    }
    // Moving the mouse wakes (and keeps it awake). The first event is the surface
    // appearing under the cursor, not a movement; the following ones count from
    // Theme.space.sm, because of sensor jitter.
    HoverHandler {
        property point last: Qt.point(-1, -1)

        onPointChanged: {
            const p = point.position;
            if (!hovered)
                return;
            if (last.x < 0) {
                last = p;
                return;
            }
            if (Math.abs(p.x - last.x) + Math.abs(p.y - last.y) < Theme.space.sm)
                return;
            last = p;
            Lock.wake();
        }
        onHoveredChanged: if (!hovered) last = Qt.point(-1, -1)
    }

    Item {
        id: bg

        anchors.fill: parent
        opacity: bgIn.value
        scale: Motion.zoomAt(bgIn.value)

        // The sharp wallpaper: the image (or the video poster) and the video on top.
        // Without blur it is drawn as is; with blur the MultiEffect below draws it and
        // this one hides.
        Item {
            id: media

            anchors.fill: parent
            visible: !blurOn.visible

            Image {
                id: wall

                anchors.fill: parent
                source: root.wallpaper === "" ? "" : "file://" + Wallpaper.imageOf(root.wallpaper)
                fillMode: Image.PreserveAspectCrop
                // Same size as WallpaperWindow: with the shell wallpaper the image is already
                // decoded in the cache.
                sourceSize: Qt.size(root.screen?.width ?? 0, root.screen?.height ?? 0)
                asynchronous: true
                cache: true
            }
            Loader {
                anchors.fill: parent
                active: root.isVideo
                asynchronous: true
                sourceComponent: LockVideo {
                    path: root.wallpaper
                    // Paused while awake: the blur goes over a still frame.
                    playing: !root.awake && !Lock.unlocking
                }
            }
        }
        // The blur follows awake: it enters with it and leaves on sleep or unlock, so
        // the last thing seen is the desktop wallpaper.
        MultiEffect {
            id: blurOn

            anchors.fill: parent
            source: media
            visible: wall.status === Image.Ready && root.awakeShown > 0.001
            blurEnabled: true
            blur: Theme.lockBlur * root.awakeShown
            blurMax: Theme.lockBlurMax
            autoPaddingEnabled: false
        }
    }

    // Ghost: a round soft shadow behind the clock and the info, so they read over a
    // light wallpaper without covering it. Awake, the veil replaces it.
    Shape {
        anchors.fill: parent
        // With the character in front it is not shown (it would mark its edge), nor
        // with the ink (it would darken what has to contrast).
        opacity: root.uiShown * (1 - root.awakeShown) * (1 - root.depthShown) * (1 - root.inkShown)
        visible: opacity > 0

        ShapePath {
            strokeWidth: -1
            fillGradient: RadialGradient {
                centerX: root.width / 2
                centerY: root.withField ? root.digitTop + root.digitH / 2 : root.height / 2
                centerRadius: root.width * Theme.lockShadeReach
                focalX: centerX
                focalY: centerY

                GradientStop {
                    position: 0
                    color: Theme.lockShade
                }
                GradientStop {
                    position: 1
                    color: Theme.alpha(Theme.lockShade, 0)
                }
            }
            startX: 0
            startY: 0
            PathLine {
                x: root.width
                y: 0
            }
            PathLine {
                x: root.width
                y: root.height
            }
            PathLine {
                x: 0
                y: root.height
            }
            PathLine {
                x: 0
                y: 0
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.lockDim
        opacity: root.awakeShown
    }

    // --- Clock, date and info --------------------------------------------

    // On the field monitor, the giant clock at the top (the top edge of the digits
    // at Theme.lockHeroTop), the date above and the info at the very bottom. On
    // the others, the small clock and the date in a centered block.
    readonly property font heroFont: withField ? Theme.lockHeroFont(height) : Theme.type.heroSmall
    TextMetrics {
        id: digit
        font: root.heroFont
        text: "0"
    }
    // From the top edge of the clock box to that of the digits.
    readonly property real heroInk: hero.baselineOffset + digit.tightBoundingRect.y
    readonly property real digitH: -digit.tightBoundingRect.y
    readonly property real blockH: digitH + Theme.space.lg + date.height
    readonly property real digitTop: withField ? Math.round(height * Theme.lockHeroTop) : Math.round((height - blockH) / 2)
    // Awake (on the field one) the clock shrinks and rises.
    readonly property real heroAwake: withField && !Motion.reducedMotion ? awakeShown : 0

    // Where the clock is born from: the pill time (Theme.type.title, at rest
    // centered with the date beside it), at the top center of the monitor.
    TextMetrics {
        id: pillTime
        font: Theme.type.title
        text: Services.Time.time
    }
    TextMetrics {
        id: pillDate
        font: Theme.type.body
        text: Services.Time.date
    }
    readonly property real pillCx: (width - pillTime.advanceWidth - Theme.space.sm - pillDate.advanceWidth) / 2 + pillTime.advanceWidth / 2
    readonly property real pillCy: Math.round(HyprlandGaps.top * Theme.lateralGap) + Theme.lockChipHeight / 2
    readonly property real flyShown: Motion.reducedMotion ? 1 : fly.value
    readonly property real flyScale: Theme.type.title.pixelSize / heroFont.pixelSize

    SwapText {
        id: hero

        x: Math.round((root.width - width) / 2)
        y: Math.round(root.digitTop - root.heroInk)
        width: implicitWidth
        height: implicitHeight
        text: Services.Time.time
        font: root.heroFont
        color: root.clockColor
        // With reducedMotion it does not fly: it enters and leaves with a fade.
        opacity: Motion.reducedMotion ? root.uiShown : 1
        transform: [
            Scale {
                origin.x: hero.width / 2
                origin.y: hero.height / 2
                xScale: (root.flyScale + (1 - root.flyScale) * root.flyShown) * (1 - (1 - Theme.lockHeroAwake) * root.heroAwake)
                yScale: xScale
            },
            Translate {
                x: (1 - root.flyShown) * (root.pillCx - (hero.x + hero.width / 2))
                y: (1 - root.flyShown) * (root.pillCy - (hero.y + hero.height / 2)) - Theme.lockHeroLift * root.heroAwake
            }
        ]
        // A soft shadow behind the digits: without blur the wallpaper may be light. It
        // is redone when the time changes, not per frame. Not with the ink.
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Theme.shadow
            shadowOpacity: 1 - root.inkShown
            shadowBlur: 1.0
            shadowVerticalOffset: Theme.shadowOffset / 2
            autoPaddingEnabled: true
        }
    }

    // The character in front of the clock: the same wallpaper (wall) masked with
    // its cutout, with the wallpaper motion so it lines up. The mask is loaded the
    // same way as the wallpaper (sourceSize and PreserveAspectCrop), so they match
    // pixel for pixel. Awake it fades and the clock stays in front, over the blur.
    // It enters with the view (uiShown and the wallpaper use the same spring) and on
    // unlock it does not come back: the clock returns to the pill in front.
    Item {
        anchors.fill: parent
        opacity: root.uiShown * root.depthShown * (1 - root.awakeShown)
        scale: bg.scale
        visible: opacity > 0.001

        Image {
            id: mask

            anchors.fill: parent
            visible: false
            source: root.depthMask === "" ? "" : "file://" + root.depthMask
            fillMode: Image.PreserveAspectCrop
            sourceSize: wall.sourceSize
            asynchronous: true
            // Ready before entering: born in place, without a fade.
            onStatusChanged: if (status === Image.Ready && !root._entered) depthIn.jump(1)
        }
        MultiEffect {
            anchors.fill: parent
            source: wall
            maskEnabled: true
            maskSource: mask
            // The soft edge of the cutout: with the threshold at 0.5 and the spread at 1
            // the alpha goes through a smoothstep(0, 1), without cutting.
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
            autoPaddingEnabled: false
        }
    }

    SwapText {
        id: date

        x: Math.round((root.width - width) / 2)
        // On the field one, above the clock; on the others, below.
        y: (root.withField ? Math.round(root.digitTop - Theme.space.xxl * 2 - height) : Math.round(root.digitTop + root.digitH + Theme.space.lg)) + Motion.offsetAt(root.uiShown)
        width: implicitWidth
        height: implicitHeight
        text: root.withField ? Services.Time.longDate : Services.Time.date
        font: root.withField ? Theme.type.lockDate : Theme.type.body
        // Without blur the wallpaper may be light: the full tone, with shadow (or the
        // clock ink, without shadow).
        color: root.withField ? root.clockColor : Theme.text
        // Awake it leaves (on the field one): only the clock remains.
        opacity: root.uiShown * (root.withField ? 1 - root.awakeShown : 1)
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Theme.shadow
            shadowOpacity: root.withField ? 1 - root.inkShown : 1
            shadowBlur: 1.0
            shadowVerticalOffset: Theme.shadowOffset / 4
            autoPaddingEnabled: true
        }
    }

    // The info: glass pills in a row, centered at the bottom. Each one enters and
    // leaves with its width (spring, clipped), so the others slide over gradually.
    // Awake it leaves: the music appears at the bottom.
    Row {
        id: info

        visible: root.withField && opacity > 0
        x: Math.round((root.width - width) / 2)
        y: root.height - Theme.space.xxl * 2 - Theme.lockChipHeight + Motion.offsetAt(root.uiShown)
        opacity: root.uiShown * (1 - root.awakeShown)

        // The notebook battery: the cell with its level and the percentage (the same as
        // the bar one, without the click) and how long is left.
        LockChip {
            active: Services.LaptopBattery.present && Services.LaptopBattery.ready

            Row {
                spacing: Theme.space.xs

                NotebookBattery {
                    anchors.verticalCenter: parent.verticalCenter
                    enabled: false
                    baseColor: Theme.text
                }
                SwapText {
                    anchors.verticalCenter: parent.verticalCenter
                    readonly property var bp: Services.LaptopBattery
                    readonly property string t: bp.formatDuration(bp.minutesLeft)
                    visible: text !== ""
                    text: bp.charging ? (t ? I18n.tr("full in {time}", { time: t }) : "") : bp.plugged ? "" : t
                    font: Theme.type.body
                    color: Theme.textMuted
                }
            }
        }

        // Unread notifications, by app: the icon and how many, never from whom or what
        // they say. Up to three apps; the rest, "+N".
        LockChip {
            active: Notifs.unread > 0

            Row {
                spacing: Theme.space.sm

                Repeater {
                    model: Math.min(3, Notifs.unreadApps.length)

                    Row {
                        id: app

                        required property int index
                        readonly property var entry: Notifs.unreadApps[index] ?? ({})

                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Theme.space.xs
                        opacity: appIn.value

                        Spring {
                            id: appIn
                            token: Motion.smooth
                            fade: true
                        }
                        Component.onCompleted: appIn.to = 1

                        NotifArt {
                            anchors.verticalCenter: parent.verticalCenter
                            size: Theme.space.lg + Theme.space.xs
                            radius: Theme.radius.xs
                            image: ""
                            icon: app.entry.icon ?? ""
                            system: app.entry.system ?? false
                            appName: app.entry.app ?? ""
                        }
                        SwapText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: String(app.entry.count ?? "")
                            font: Theme.type.bodyStrong
                        }
                    }
                }
                SwapText {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: Notifs.unreadApps.length > 3
                    text: `+${Notifs.unreadApps.length - 3}`
                    font: Theme.type.body
                    color: Theme.textMuted
                }
            }
        }

        // The current weather (Open-Meteo, Services.Weather).
        LockChip {
            active: Services.Weather.ready

            Row {
                spacing: Theme.space.sm

                SymbolIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: Services.Weather.symbol
                    size: Theme.space.lg + Theme.space.xs
                }
                SwapText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: `${Services.Weather.degrees}°`
                    font: Theme.type.body
                }
                SwapText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Services.Weather.text
                    font: Theme.type.body
                    color: Theme.textMuted
                }
            }
        }
    }

    // --- Field -----------------------------------------------------------

    Surface {
        id: field

        visible: root.withField && opacity > 0
        x: Math.round((root.width - width) / 2) + shake.value
        y: Math.round(root.height / 2 + Theme.space.xxl * 2) + Motion.offsetAt(root.controlsShown)
        width: root.fieldW
        height: root.fieldH
        opacity: root.controlsShown
        scale: Motion.scaleAt(root.controlsShown)
        material: Theme.material.thick
        radius: height / 2
        outline: Theme.mix(Theme.outline, Theme.criticalOutline, errorTint.value)
        sheen: Theme.sheen

        Spring {
            id: placeholder
            token: Lock.buffer === "" ? Motion.snappy : Motion.snappyExit
            fade: true
            to: Lock.buffer === "" ? 1 : 0
        }
        Spring {
            id: verifying
            token: Motion.snappy
            fade: true
            to: Lock.busy ? 1 : 0
        }

        // Who locked: ~/.face if there is one, otherwise the initial over the accent.
        ClippingRectangle {
            x: root.avatarInset
            anchors.verticalCenter: parent.verticalCenter
            width: root.avatarSize
            height: root.avatarSize
            radius: width / 2
            color: Theme.accent

            Text {
                anchors.centerIn: parent
                visible: face.status !== Image.Ready
                text: Lock.userInitial
                font: Theme.type.title
                color: Theme.accentText
                renderType: Theme.textRenderType
            }
            Image {
                id: face

                anchors.fill: parent
                source: Lock.hasFace ? Lock.faceUrl : ""
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(root.avatarSize * 2, root.avatarSize * 2)
                asynchronous: true
            }
        }

        Text {
            x: root.dotsLeft
            anchors.verticalCenter: parent.verticalCenter
            text: Lock.userName !== "" ? I18n.tr("Password for {user}", { user: Lock.userName }) : I18n.tr("Password")
            font: Theme.type.body
            color: Theme.textMuted
            renderType: Theme.textRenderType
            opacity: placeholder.value
        }

        // The dots: one per letter, centered to the right of the initial. They are
        // created from the start (one per slot) and are turned on and off: that way the
        // one being deleted can leave animated. See dotCount.
        Spring {
            id: dotGroup
            objectName: "lock.dots"
            token: Motion.smooth
            to: root.dotCount
        }
        Repeater {
            id: dots
            model: root.withField ? root.maxDots : 0

            Rectangle {
                id: dot
                required property int index
                property bool on: false

                // Turns on or off; a delayed turn-off is part of the sweep.
                function show(v: bool, delay: int) {
                    sweep.stop();
                    if (!v && delay > 0) {
                        sweep.interval = delay;
                        sweep.start();
                    } else {
                        on = v;
                    }
                }

                x: root.dotsCenter + (index - (dotGroup.value - 1) / 2) * (Theme.lockDot + Theme.lockDotGap) - width / 2
                anchors.verticalCenter: parent.verticalCenter
                width: Theme.lockDot
                height: Theme.lockDot
                radius: width / 2
                color: Theme.text
                opacity: Math.max(0, Math.min(1, dotIn.value)) * (1 - verifying.value * (1 - Theme.mutedOpacity))
                scale: Motion.reducedMotion ? 1 : Theme.lockDotFrom + (1 - Theme.lockDotFrom) * Math.max(0, dotIn.value)

                Spring {
                    id: dotIn
                    token: dot.on ? Motion.bouncy : Motion.snappyExit
                    fade: true
                    to: dot.on ? 1 : 0
                }
                Timer {
                    id: sweep
                    onTriggered: dot.on = false
                }
                // If the field appears with something typed (the field monitor changed), the
                // dots that were already there enter together.
                Component.onCompleted: on = index < root._dotsOn
            }
        }
    }

    // --- Status ----------------------------------------------------------

    // One line per status, in the same place: on change they cross.
    Item {
        id: statusLine

        visible: root.withField && opacity > 0
        anchors.horizontalCenter: parent.horizontalCenter
        y: field.y + field.height + Theme.space.md
        width: root.fieldW
        height: Theme.hitTarget
        opacity: root.controlsShown

        StatusRow {
            id: errorRow

            kind: "error"
            symbol: "error"
            label: _message
            tone: Lock.messageIsError ? Theme.critical : Theme.textMuted

            // The last message: the exit leaves it still.
            property string _message: ""
            Connections {
                target: Lock

                function onMessageChanged() {
                    if (Lock.message !== "")
                        errorRow._message = Lock.message;
                }
            }
        }
        StatusRow {
            kind: "busy"
            symbol: "key"
            label: I18n.tr("Verifying…")
            tone: Theme.textMuted
        }
        StatusRow {
            kind: "caps"
            symbol: "keyboard_capslock"
            label: I18n.tr("Caps Lock on")
            tone: Theme.warning
        }
    }

    // --- Music -----------------------------------------------------------

    // What is playing, at the bottom: cover, title, artist and the three buttons.
    // Only on the field monitor and only if there is a track.
    Spring {
        id: musicIn
        token: Services.Music.hasTrack ? Motion.smooth : Motion.smoothExit
        fade: true
        to: Services.Music.hasTrack ? 1 : 0
    }
    Surface {
        id: music

        readonly property real shown: root.controlsShown * Math.max(0, Math.min(1, musicIn.value))
        readonly property int artSize: Theme.hitTarget + Theme.space.lg
        readonly property int pad: Theme.space.sm
        // The player while it is there; when it goes, the exit uses the last one.
        property var player: null

        visible: root.withField && opacity > 0
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.height - Theme.space.xxl * 2 - height + Motion.offsetAt(shown)
        width: root.fieldW
        height: artSize + pad * 2
        radius: Theme.radius.xl
        material: Theme.material.regular
        outline: Theme.outline
        sheen: Theme.sheen
        opacity: shown
        scale: Motion.scaleAt(shown)

        Binding on player {
            when: Services.Music.hasTrack
            restoreMode: Binding.RestoreNone
            value: Services.Music.player
        }

        ClippingRectangle {
            id: art

            x: music.pad
            anchors.verticalCenter: parent.verticalCenter
            width: music.artSize
            height: music.artSize
            radius: music.radius - music.pad
            color: Theme.tile

            SymbolIcon {
                anchors.centerIn: parent
                visible: cover.status !== Image.Ready
                name: "music_note"
                color: Theme.textMuted
            }
            Image {
                id: cover

                anchors.fill: parent
                source: music.player?.trackArtUrl ?? ""
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(music.artSize * 2, music.artSize * 2)
                asynchronous: true
                cache: true
                opacity: coverIn.value

                Spring {
                    id: coverIn
                    token: Motion.smooth
                    fade: true
                    to: cover.status === Image.Ready ? 1 : 0
                }
            }
        }

        Column {
            anchors.left: art.right
            anchors.leftMargin: Theme.space.md
            anchors.right: controls.left
            anchors.rightMargin: Theme.space.sm
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.space.xs / 2

            SwapText {
                width: parent.width
                elide: Text.ElideRight
                text: music.player?.trackTitle ?? ""
                font: Theme.type.label
            }
            SwapText {
                width: parent.width
                elide: Text.ElideRight
                text: music.player?.trackArtist ?? ""
                font: Theme.type.caption
                color: Theme.textMuted
            }
        }

        Row {
            id: controls

            anchors.right: parent.right
            anchors.rightMargin: music.pad
            anchors.verticalCenter: parent.verticalCenter

            MusicButton {
                symbol: "skip_previous"
                enabled: music.player?.canGoPrevious ?? false
                onClicked: Services.Music.previous()
            }
            MusicButton {
                id: playPause

                enabled: music.player?.canTogglePlaying ?? false
                onClicked: Services.Music.toggle()

                Spring {
                    id: playing
                    token: Motion.snappy
                    fade: true
                    to: music.player?.isPlaying ? 1 : 0
                }
                SymbolIcon {
                    anchors.centerIn: parent
                    name: "play_arrow"
                    filled: true
                    opacity: 1 - Math.max(0, Math.min(1, playing.value))
                }
                SymbolIcon {
                    anchors.centerIn: parent
                    name: "pause"
                    filled: true
                    opacity: Math.max(0, Math.min(1, playing.value))
                }
            }
            MusicButton {
                symbol: "skip_next"
                enabled: music.player?.canGoNext ?? false
                onClicked: Services.Music.next()
            }
        }
    }

    // --- Power ------------------------------------------------------------

    // Bottom right, small: power off and restart, never suspend. The first click
    // (or Space / Enter with the Tab focus) arms the button: it tints `critical` and
    // the pill grows to the left with "Tap again to power off"; the second one
    // requests it (Lock.power). It disarms by itself after Motion.powerArmMs, on
    // typing, on touching something else or on unlock. Only on the field monitor.
    property string armed: ""
    // The last armed one: the exit leaves the text still.
    property string _armedLast: "apagar"
    onArmedChanged: {
        if (armed !== "")
            _armedLast = armed;
    }
    function tapPower(action: string) {
        if (Lock.unlocking)
            return;
        if (armed === action) {
            armed = "";
            disarm.stop();
            Lock.power(action);
            return;
        }
        armed = action;
        disarm.restart();
    }
    Timer {
        id: disarm
        interval: Motion.powerArmMs
        onTriggered: root.armed = ""
    }
    Spring {
        id: armedIn
        objectName: "lock.power"
        token: root.armed !== "" ? Motion.smooth : Motion.smoothExit
        fade: true
        to: root.armed !== "" ? 1 : 0
    }

    Surface {
        id: power

        readonly property int pad: Theme.space.xs
        readonly property real armedShown: Math.max(0, armedIn.value)

        visible: root.withField && opacity > 0
        anchors.right: parent.right
        anchors.rightMargin: Theme.space.xxl
        y: root.height - Theme.space.xxl - height + Motion.offsetAt(root.controlsShown)
        // Grows to the left with the notice: an explicit width, outside any Layout, and
        // the notice clipped inside.
        width: powerButtons.width + pad * 2 + (armedLabel.implicitWidth + Theme.space.md) * armedShown
        height: Theme.hitTarget + pad * 2
        radius: height / 2
        material: Theme.material.regular
        outline: Theme.mix(Theme.outline, Theme.criticalOutline, armedShown)
        sheen: Theme.sheen
        opacity: root.controlsShown
        scale: Motion.scaleAt(root.controlsShown)

        Item {
            anchors.left: parent.left
            anchors.leftMargin: Theme.space.md
            anchors.right: powerButtons.left
            anchors.verticalCenter: parent.verticalCenter
            height: armedLabel.implicitHeight
            clip: true

            Text {
                id: armedLabel

                text: root._armedLast === "reiniciar" ? I18n.tr("Tap again to restart") : I18n.tr("Tap again to power off")
                font: Theme.type.body
                color: Theme.critical
                renderType: Theme.textRenderType
                opacity: Math.min(1, power.armedShown)
            }
        }

        Row {
            id: powerButtons

            anchors.right: parent.right
            anchors.rightMargin: power.pad
            anchors.verticalCenter: parent.verticalCenter

            PowerButton {
                action: "apagar"
                symbol: "power_settings_new"
            }
            PowerButton {
                action: "reiniciar"
                symbol: "restart_alt"
            }
        }
    }

    // A power button: with Tab focus (the accent ring), and Space / Enter tap it
    // like a click.
    component PowerButton: Pressable {
        id: powerButton

        property string action
        property string symbol

        objectName: "lock." + action
        width: Theme.hitTarget
        height: Theme.hitTarget
        radius: width / 2
        // Asleep it is not visible: it is not touched nor takes focus either.
        enabled: !Lock.unlocking && root.awake
        onClicked: root.tapPower(action)

        Spring {
            id: buttonArmed
            token: root.armed === powerButton.action ? Motion.snappy : Motion.snappyExit
            fade: true
            to: root.armed === powerButton.action ? 1 : 0
        }
        SymbolIcon {
            anchors.centerIn: parent
            name: powerButton.symbol
            size: Theme.space.lg + Theme.space.xs
            filled: root.armed === powerButton.action
            color: Theme.mix(Theme.textMuted, Theme.critical, buttonArmed.value)
        }
    }

    // A music button: the bar click size, without taking focus (Tab and Space type
    // the password, they do not touch the music).
    component MusicButton: Pressable {
        id: button

        property string symbol: ""

        width: Theme.hitTarget + Theme.space.xs
        height: Theme.hitTarget + Theme.space.xs
        radius: width / 2
        activeFocusOnTab: false
        opacity: enabled ? 1 : Theme.mutedOpacity

        SymbolIcon {
            anchors.centerIn: parent
            visible: button.symbol !== ""
            name: button.symbol
            filled: true
        }
    }

    // A status line below the field: symbol and text of one color, shown while
    // root.status is its own.
    component StatusRow: Row {
        id: row

        property string kind
        property string symbol
        property string label
        property color tone

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.space.xs
        opacity: Math.max(0, Math.min(1, rowIn.value))
        visible: opacity > 0

        Spring {
            id: rowIn
            token: root.status === row.kind ? Motion.snappy : Motion.snappyExit
            fade: true
            to: root.status === row.kind ? 1 : 0
        }
        SymbolIcon {
            anchors.verticalCenter: parent.verticalCenter
            name: row.symbol
            size: Theme.space.lg + Theme.space.xs
            filled: true
            color: row.tone
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: row.label
            font: Theme.type.body
            color: row.tone
            renderType: Theme.textRenderType
        }
    }
}
