import QtQuick
import Quickshell.Hyprland
import qs.i18n
import qs.motion
import qs.theme
import qs.ui
import qs.launcher
import qs.power
import qs.settings
import qs.recording
import qs.notifs
import qs.overview
import qs.services as Services

// Mockup A: a pill on top that grows into a bar, the same on every monitor
// (Ferox's request 2026-10-07: before, the side ones had only workspaces).
//
// At rest, a thin glass pill stuck to the top edge. Time and date go at the
// exact center of the monitor, always (it is the anchor: with free ordering,
// Ferox 2026-10-09, the time does not move). The other pieces follow the order
// and pieces of the profile (Services.Settings, "main" or "side"): those
// before the time on its left, those after on its right. By default, on the
// left the workspaces of that monitor (active and occupied, with the window
// icons of each; see services/Workspaces and Workspaces.qml) and on the right
// the system tray folded into a button (Tray, one view per monitor of the same
// service), the bell and, revealed, volume and power. On mouse over the same
// glass grows and thickens, and uncovers the controls, which are already in
// place. Each side measures what it has (no gaps, Ferox 2026-10-09): the empty
// workspaces of the monitor block are the balancer (Ferox 2026-10-07): if the
// other side is wider, the lowest numbered empty ones that fit are added, and
// if a side is short by less than a workspace, it is evened with air.
// Otherwise the pill is wider on one side. Without volume or power, revealing
// it shows all the empty ones of the block. The height is the same on all, so
// the reservation is equal and windows align across screens. `main` is only
// that of the main monitor: it writes the state to `Bar` and registers in the
// checklist.
//
// On any monitor, the pill is the launcher: on opening it (Launcher.open, on
// the monitor given by Launcher.screenName) the same glass grows down and to
// the sides into the search panel, and clock and workspaces fade out as field
// and list appear; on close it goes back to the pill. Same with the power menu
// (Power.open): the pill turns into the three options. The window already has
// the height of the tallest panel from startup, so opening is only moving
// springs. The two do not coexist: opening one closes the other.
//
// Each profile has its mode (Ferox 2026-10-09). By default the side ones
// reserve (pill always visible, with half of gaps_out above and below, Ferox
// 2026-10-07; no collapse nor glance; hover and Super reveal it all the same)
// and the main one floats:
//
// - floating: reserves nothing, windows go up to the top. If one of the active
// workspace crosses the pill (Services.Clients, by events), the pill collapses
// according to the profile: to the line, the same glass of the pill turned
// into a line, with its soft outline, centered between the top edge and the
// windows (`stripY`, default), or to the compact pill: the same glass, small,
// with the monitor workspaces and the time with short date ("05:08 Wed 7");
// the time stays at the center of the monitor and the workspaces on its side,
// so the compact one is not symmetric; or to nothing: the line without glass
// (the input zone stays). It comes back with the mouse over it (the input zone
// is just that), on opening the launcher or when nothing crosses it: expanding
// is the reveal and the return from collapse at once, a single motion. When
// the mouse leaves it stays revealed for Motion.lingerMs and then closes and
// collapses at once. The volume OSD (Bar.volumeShown, Ferox's request
// 2026-10-07): when volume or mute of the default output change, in the place
// the pill already has and without moving it. Unrevealed (at rest or compact),
// the content crossfades with VolumeOsd (speaker, small bar and number); the
// line comes out of collapse and turns into that same pill with VolumeOsd,
// above the windows, and when done goes back to a line (the glance, below);
// revealed, the volume control is highlighted. Unrevealed (pill or compact)
// the glass grows 30 % (Theme.osdScale) down and to the sides while it lasts:
// what it covers stays in place (its height comes from `bar.baseH`, without
// the growth), so the time does not move and returns to the same pixel. The
// fill takes the level color (Theme.levelColor).
//
// The glance (Ferox's request 2026-10-07): with the line, when the active
// workspace of a monitor changes or it gains focus, the pill of that monitor
// comes out of collapse above the windows, showing where you are, and goes
// back by itself Motion.glanceHoldMs after the last change. It is the same
// collapse reversed, not a separate state.
//
// Super held (Bar.peeking), without delay: on all three monitors the pill is
// revealed as with the mouse over it (`peeked`, the same `revealed` of hover:
// same content, size and springs), coming out of collapse if needed; on
// release it goes back, as when the mouse leaves (Ferox, 2026-10-07).
//
// The workspaces view (Overview, holding Super ~0.5 s, Ferox 2026-11-11): the
// pill does not change, stays revealed as with Super (`peeked`, `ovHere`) and
// below hangs the thumbnail strip, a separate window (overview/OverviewStrip).
// This pill only tells it where its glass ends (`ovBottom`, via
// Overview.bottoms) so the strip hangs from there.
//
// - reserved: always visible and reserves its strip (what the side ones do).
//
// - notch: stuck to the top at Theme.notchGap, with less air inside (text and
// icons measure the same) and reserves exactly its height + notchGap, without
// discounting gaps_out: that is set to 1 for this monitor in the Hyprland
// config.
BarWindow {
    id: root

    edge: Qt.TopEdge
    // The one of the main monitor: writes the state to `Bar` and registers
    // in the checklist. What it shows is the same on all.
    property bool main: true

    // --- Profile and mode
    // -------------------------------------------------------

    // Each pill follows its profile of Settings (Ferox 2026-10-09): the main
    // or the side one, each with its order, pieces, mode and collapse
    // (Services.Settings). By default, the main one floating with the line
    // and the side ones reserving: pill always visible, with half of gaps_out
    // above and below (Theme.lateralGap: the whole gaps_out was too much,
    // Ferox 2026-10-07).
    readonly property string profile: main ? "main" : "side"
    readonly property string mode: Services.Settings.barMode(profile)
    readonly property bool floating: mode === "floating"
    readonly property bool notched: mode === "notch"
    // The shape (Ferox 2026-11-19, variant A of the split pill): three glass
    // pills with air between them, or the single one from before (Bar.shape).
    // Split: left = batteries and workspaces; center = time and date, bell and
    // weather; right = tray, compact volume, captions, caffeine, settings and
    // power. A single engine: what is below (collapse, glance, volume OSD,
    // launcher, power, popups) is the same; the geometry changes (section "The
    // split pill") and the center is the `bar`.
    readonly property bool isSplit: Bar.split
    // The data of the new pieces (weather, compact volume): the real ones
    // from the services (with SHELL_PILL_DEMO=1, fake ones, for captures).
    readonly property ProposalData barData: ProposalData {
        demo: Bar.demo
    }
    // What it collapses to when floating: "line", "compact" or "none"
    // (the line that switches off: same geometry and same input zone).
    readonly property string collapseKind: Services.Settings.barCollapse(profile)

    edgeGap: floating ? Theme.space.xs : notched ? Theme.notchGap : Math.round(HyprlandGaps.at(edge) * Theme.lateralGap)
    windowGap: notched ? 0 : edgeGap
    subtractGaps: !notched
    reservable: !floating
    peeked: Bar.peeking || ovHere

    // The mode change moves the pill and changes its air: by spring, like
    // everything. What it reserves is not animated (it would be a
    // compositor reconfigure per frame): it uses the targets.
    readonly property int padVTarget: notched ? Theme.space.xs : Theme.space.sm
    // The air at the ends, the same as above and below a control (Ferox
    // 2026-11-15: "all edges equal"): the end button stays concentric with
    // the glass curve.
    readonly property real restPadTarget: (Math.max(clock.implicitHeight + padVTarget * 2, Theme.hitTarget) - Theme.hitTarget) / 2
    Spring {
        id: padVSpring
        token: Motion.smooth
        to: root.padVTarget
    }
    Spring {
        id: restPadSpring
        token: Motion.smooth
        to: root.restPadTarget
    }
    Spring {
        id: edgeGapSpring
        token: Motion.smooth
        to: root.edgeGap
    }

    // Bar padding at the sides of the controls.
    readonly property real pad: restPadTarget
    // Pill padding above and below the clock.
    readonly property real padV: padVSpring.value
    // Resting pill padding at the sides.
    readonly property real restPad: restPadSpring.value
    // Gap between the tray, the workspaces and the clock.
    readonly property int wsGap: Theme.space.sm
    // Minimum gap between the resting content and the revealed controls.
    readonly property int gap: Theme.space.xl

    // --- Collapse (floating mode)
    // --------------------------------------------

    // The resting pill, in monitor coordinates (the window goes edge to
    // edge and is stuck to the top). It is the target, not what is seen:
    // if it used what is drawn, collapsing would uncover it and it would
    // come out again.
    readonly property rect restRect: Qt.rect(restX, edgeGap, restW, barH)
    // Some window of the active workspace crosses the pill (with the gap
    // that should remain between the two). `Bar.coveredOverride` forces it
    // by IPC, to test the collapse and the line without moving windows.
    readonly property bool covered: floating && (Bar.coveredOverride >= 0 ? Bar.coveredOverride > 0 : Services.Clients.covers(screen.name, Qt.rect(restRect.x - windowGap, restRect.y - windowGap, restRect.width + windowGap * 2, restRect.height + windowGap * 2)))
    // Collapses when the mouse left more than Motion.lingerMs ago
    // (`linger`, from BarWindow). Covered, the reveal waits the same
    // (`lingers`): closing and collapsing start on the same tick and are a
    // single motion. Super held (Bar.peeking) reveals it and brings it out
    // of collapse.
    lingers: covered
    // The glance and the volume OSD (`glancing`) bring it out of the line.
    // With hover off on the main one (Settings.hoverReveal), the mouse
    // does not bring it out of the line either.
    hoverReveals: !main || Services.Settings.hoverReveal
    // The split one is already small at rest: with the "compact" collapse
    // there is nothing else to shrink (it keeps floating over the windows).
    readonly property bool collapsible: !isSplit || collapseKind !== "compact"
    collapsed: shown && covered && collapsible && !(linger && hoverReveals) && !holding && !pinned && !picking && !Bar.peeking && !ovHere && !glancing
    property int collapses: 0

    onCollapsedChanged: {
        if (collapsed)
            collapses += 1;
    }

    // 0 = pill, 1 = collapsed (compact or line). Collapsing is an exit
    // (no bounce); coming back, an entrance.
    Spring {
        id: collapseSpring
        objectName: "repliegue"
        token: root.collapsed ? Motion.smoothExit : Motion.smooth
        to: root.collapsed ? 1 : 0
    }
    Spring {
        id: collapseFade
        token: collapseSpring.token
        to: collapseSpring.to
        fade: true
    }
    readonly property real cProgress: collapseSpring.value
    readonly property real cFade: Math.max(0, Math.min(1, Motion.reducedMotion ? collapseFade.value : cProgress))
    // What it collapses to: 0 = the compact pill, 1 = the line (or
    // nothing, which is the line without glass), by profile. Changing it
    // live is a transition, not a jump.
    readonly property bool lineHere: collapseKind !== "compact"
    Spring {
        id: stripMix
        objectName: "rayitaMix"
        token: Motion.smooth
        to: root.lineHere ? 1 : 0
        fade: true
    }
    readonly property real stripOn: stripMix.value
    // "none": the line glass switches off.
    Spring {
        id: ghostMix
        token: Motion.smooth
        to: root.collapseKind === "none" ? 1 : 0
        fade: true
    }
    // How much of the collapsed one is the compact (not the line).
    readonly property real compactOn: 1 - stripOn
    // The compact pill: the workspaces and the small clock with their air.
    // The height is the minimum that the text and the workspace padding
    // allow.
    readonly property int compactPadV: Theme.space.xs
    readonly property int compactPadH: Theme.space.md
    Spring {
        id: compactClockW
        token: Motion.smooth
        to: compactClock.implicitWidth
    }
    Spring {
        id: compactClockH
        token: Motion.smooth
        to: compactClock.implicitHeight
    }
    // Centered on the monitor like the pill: the time and the workspaces on
    // their side (`wsSide`). Animated (what is seen) and target (zones and
    // `Bar`).
    readonly property real compactW: compactPadH * 2 + workspaces.implicitWidth + wsGapAnim + compactClockW.value
    readonly property real compactH: Math.max(compactClockH.value, workspaces.fillH) + compactPadV * 2
    readonly property real compactX: cx - compactW / 2
    readonly property real compactTargetW: compactPadH * 2 + wsBaseW + (wsOn ? wsGap : 0) + compactClock.implicitWidth
    readonly property real compactTargetH: Math.max(compactClock.implicitHeight, workspaces.fillH) + compactPadV * 2
    readonly property real compactTargetX: cx - compactTargetW / 2
    // The center of the time in the compact one, and the visible one:
    // between that of the pill and this one, with the collapse (the two
    // clocks cross there).
    readonly property real compactClockCx: wsSide < 0 ? compactX + compactW - compactPadH - compactClockW.value / 2 : compactX + compactPadH + compactClockW.value / 2
    readonly property real shownClockCx: lerp(clockCx, compactClockCx, cFade * compactOn)
    // The visible collapsed thing: between the compact one and the line.
    readonly property real collapsedW: lerp(compactW, restW, stripOn)
    readonly property real collapsedH: lerp(compactH, stripH, stripOn)
    readonly property real collapsedX: lerp(compactX, restX, stripOn)
    readonly property real collapsedY: lerp(fromEdge(edgeGapSpring.value, compactH), stripY, stripOn)
    // How much of the compact one is seen (0 with the line).
    readonly property real compactFade: cFade * compactOn
    collapsedZone: lineHere ? edgeRectAt(restX, restW, Math.max(stripY + stripH, HyprlandGaps.windowsAt(edge))) : edgeRectAt(compactTargetX, compactTargetW, edgeGap + compactTargetH)

    Binding {
        target: Bar
        property: "covered"
        value: root.covered
        when: root.main
    }
    Binding {
        target: Bar
        property: "collapsed"
        value: root.collapsed
        when: root.main
    }
    Binding {
        target: Bar
        property: "collapse"
        value: root.cProgress
        when: root.main
    }
    Binding {
        target: Bar
        property: "linger"
        value: root.linger
        when: root.main
    }
    Binding {
        target: Bar
        property: "exclusive"
        value: root.exclusiveZone
        when: root.main
    }
    Binding {
        target: Bar
        property: "pill"
        value: root.restRect
        when: root.main
    }
    Binding {
        target: Bar
        property: "compact"
        value: Qt.rect(root.compactTargetX, root.edgeGap, root.compactTargetW, root.compactTargetH)
        when: root.main
    }
    Binding {
        target: Bar
        property: "collapses"
        value: root.collapses
        when: root.main
    }

    // --- Glance (floating, with the line) -----------------------------------

    // When the active workspace of this monitor changes, or this monitor
    // gains focus, the line comes out of collapse: the resting pill above
    // the windows ("it is only to show anyway", Ferox 2026-10-07), and goes
    // back by itself Motion.glanceHoldMs after the last change. With the
    // volume OSD the same happens while it lasts, and the pill that comes
    // out is that of VolumeOsd: the line turns into the OSD. It is not a
    // separate state: it is `collapsed` false, so the morph is the same
    // collapse springs (smooth on the way out, smoothExit on the way back)
    // and the mouse or Super over it win (on leaving, the usual linger).
    // The compact one already shows the workspaces and the OSD: with it, it
    // does nothing.
    property bool glanceShown: false
    // Times the glance came out (a burst of changes counts as one).
    property int glances: 0
    readonly property bool glancing: floating && lineHere && (glanceShown || Bar.volumeShown)

    function glance() {
        if (!floating || !lineHere)
            return;
        if (!glanceShown)
            glances += 1;
        glanceShown = true;
        glanceHold.restart();
    }
    Timer {
        id: glanceHold
        interval: Motion.glanceHoldMs
        onTriggered: root.glanceShown = false
    }
    // The active workspace of this monitor. At startup (from -1 to the
    // real one) it does not count, nor does the wsspam of the mockups
    // (`wsOverride`).
    readonly property int wsActive: ws.active
    property int wsSeen: -1
    onWsActiveChanged: {
        if (wsOverride !== null || wsActive <= 0)
            return;
        if (wsSeen > 0 && wsActive !== wsSeen && Services.Settings.glance)
            glance();
        wsSeen = wsActive;
    }
    // Focus moved to this monitor from another (at startup it does not count).
    property string focusSeen: ""
    Connections {
        target: Hyprland

        function onFocusedMonitorChanged() {
            const name = Hyprland.focusedMonitor?.name ?? "";
            if (root.focusSeen !== "" && name !== root.focusSeen && name === root.screen.name && Services.Settings.glance)
                root.glance();
            if (name !== "")
                root.focusSeen = name;
        }
    }
    Binding {
        target: Bar
        property: "glancing"
        value: root.glancing
        when: root.main
    }
    Binding {
        target: Bar
        property: "glances"
        value: root.glances
        when: root.main
    }

    // Workspaces to show. `wsOverride` replaces the real ones (for the
    // wsspam of the mockups); null = those of Hyprland.
    property var wsOverride: null
    readonly property var ws: wsOverride ?? Services.Workspaces.of(root.screen.name)
    readonly property var wsSpare: wsOn ? (ws.spare ?? []) : []
    // The pieces that can be removed from the pill (Settings,
    // Services.Settings): without one, it takes no space and its gap goes
    // with it. Time and date are always there.
    readonly property bool wsOn: Services.Settings.barPiece(profile, "workspaces")
    // The workspaces view can hang from this pill: it is visible, without
    // launcher or power menu on top and without fake workspaces (`wsspam`).
    // `ovHere` = it is also open on this monitor: the pill is revealed even
    // if Super is not held (by IPC), like `peeked`, and comes out of the
    // line.
    readonly property bool ovAllowed: shown && !holding && wsOverride === null
    readonly property bool ovHere: ovAllowed && Overview.open && Overview.screenName === screen.name
    // Where the glass of the revealed pill ends (from the top edge of
    // the monitor), or -1 if the view cannot hang from it.
    readonly property real ovBottom: ovAllowed ? edgeGap + barH : -1
    onOvBottomChanged: Overview.setBottom(screen.name, ovBottom)
    // Where the glass ends now, also collapsed to line or compact (Ferox
    // 2026-11-19: with the pill collapsed the card came out lower): the
    // notifications detach from there (Bar.restBottomOf).
    readonly property real restBottom: shown ? Math.round(bar.y + bar.baseH) : -1
    onRestBottomChanged: Bar.setRestBottom(screen.name, restBottom)
    Component.onCompleted: {
        Overview.setBottom(screen.name, ovBottom);
        Bar.setRestBottom(screen.name, restBottom);
    }
    readonly property var wsList: wsOn ? ws.shown : []
    // The gap between the workspaces and the clock, at the pace of its width.
    readonly property real wsGapAnim: wsGap * Math.min(1, workspaces.implicitWidth / workspaces.slot)
    // Removed (Services.Settings), the active mark leaves with a fade:
    // without workspaces there is nowhere to leave it.
    Spring {
        id: wsShow
        token: root.wsOn ? Motion.snappy : Motion.snappyExit
        to: root.wsOn ? 1 : 0
        fade: true
    }

    // --- Volume OSD
    // ------------------------------------------------------------

    // With the microphone muted, the main one already says it with the droplet
    // (below): its microphone OSD does not come out (Ferox's request
    // 2026-10-21, "leave only the droplet"). The other monitors have no
    // droplet: they keep showing it.
    readonly property bool osdOn: Bar.volumeShown && !(root.main && Bar.micShown && Services.MicMute.muted)

    // 0 = nothing, 1 = visible (enters with smooth, leaves with smoothExit).
    Spring {
        id: osdSpring
        objectName: "avisoVolumen"
        token: root.osdOn ? Motion.smooth : Motion.smoothExit
        to: root.osdOn ? 1 : 0
        fade: true
    }
    // The level and mute it shows, by spring: with the shortcut repeating
    // the bar runs instead of jumping 5 % at a time.
    Spring {
        id: osdLevel
        token: Motion.snappy
        to: Bar.micShown ? Services.Audio.micLevel : Services.Audio.level
    }
    Spring {
        id: osdMuted
        token: Motion.snappy
        to: (Bar.micShown ? Services.Audio.micMuted : Services.Audio.muted) ? 1 : 0
        fade: true
    }
    // The microphone OSD (Bar.micShown): crossfades the content of VolumeOsd.
    Spring {
        id: osdMic
        token: Motion.snappy
        to: Bar.micShown ? 1 : 0
        fade: true
    }
    // The muted microphone droplet (Services.MicMute), only on the main one:
    // drops with `bouncy` and returns to the pill with `smoothExit`, no
    // bounce.
    Spring {
        id: dropSpring
        token: Services.MicMute.muted ? Motion.bouncy : Motion.smoothExit
        to: root.main && Services.MicMute.muted ? 1 : 0
        fade: true
    }
    readonly property real osd: Math.max(0, Math.min(1, osdSpring.value))
    // The glass grows (Theme.osdScale) while visible (Ferox 2026-10-07:
    // "barely visible"): it moves something, so it goes apart from the fade,
    // with its bounce on arrival. Revealed it does not grow: the mouse is on
    // the control.
    Spring {
        id: osdGrowSpring
        objectName: "avisoCrece"
        token: root.osdOn ? Motion.smooth : Motion.smoothExit
        to: root.osdOn ? 1 : 0
    }
    readonly property real osdGrow: osdGrowSpring.value * (1 - fadeProgress)
    // How many times the size of the pill (or the compact one).
    readonly property real grow: 1 + (Theme.osdScale - 1) * osdGrow
    // Distributed by what is visible: the unrevealed pill (resting, compact
    // or the one coming out of the line) or the revealed volume control. The
    // line does not show the level: it turns into the pill (glance).
    readonly property real osdPill: osd * (1 - fadeProgress) * (1 - cFade * (1 - compactOn))
    // What the OSD covers fades out as much as it fades in (crossfade). It
    // does not depend on the collapse: coming out of the line, time and
    // workspaces do not peek while the OSD enters.
    readonly property real osdOut: 1 - osd * (1 - fadeProgress)

    // --- Launcher and power menu (on any monitor) ---------------------------

    // The launcher is (or was) in this pill.
    readonly property bool launcherHere: Launcher.screenName === screen.name
    readonly property bool launcherOn: shown && Launcher.open && launcherHere
    readonly property int launcherW: Theme.space.xxl * 18
    // 0 = pill, 1 = launcher panel. It may overshoot 1 because of the bounce.
    readonly property real lProgress: launcherSpring.value
    readonly property real lFade: Math.max(0, Math.min(1, Motion.reducedMotion ? launcherFade.value : lProgress))
    readonly property bool launcherAnimating: launcherSpring.running || launcherFade.running || launcherPanel.animating

    Spring {
        id: launcherSpring
        objectName: "launcher"
        token: root.launcherOn ? Motion.smooth : Motion.smoothExit
        to: root.launcherOn ? 1 : 0
    }
    Spring {
        id: launcherFade
        token: launcherSpring.token
        to: launcherSpring.to
        fade: true
    }
    // The power menu is (or was) in this pill.
    readonly property bool powerHere: Power.screenName === screen.name
    readonly property bool powerOn: shown && Power.open && powerHere
    readonly property int powerW: Theme.space.xxl * 7
    // 0 = pill, 1 = power menu.
    readonly property real pProgress: powerSpring.value
    readonly property real pFade: Math.max(0, Math.min(1, Motion.reducedMotion ? powerFade.value : pProgress))
    readonly property bool powerAnimating: powerSpring.running || powerFade.running || powerPanel.animating

    Spring {
        id: powerSpring
        objectName: "power"
        token: root.powerOn ? Motion.smooth : Motion.smoothExit
        to: root.powerOn ? 1 : 0
    }
    Spring {
        id: powerFade
        token: powerSpring.token
        to: powerSpring.to
        fade: true
    }

    // Something took the pill (the launcher or the power menu).
    readonly property bool holding: launcherOn || powerOn
    // 0 = pill, 1 = some panel: what fades out of the pill and what
    // changes shape use this.
    readonly property real panelFade: Math.max(lFade, pFade)
    readonly property real restFade: (1 - lFade) * (1 - pFade)

    held: holding
    heldZone: launcherOn ? edgeRect(launcherW, edgeGap + launcherPanel.implicitHeight) : edgeRect(powerW, edgeGap + powerPanel.implicitHeight)
    extraAnimating: launcherAnimating || powerAnimating || collapseSpring.running || collapseFade.running || stripMix.running || compactClockW.running || compactClockH.running || padVSpring.running || restPadSpring.running || edgeGapSpring.running || tray.animating || picker.busy || calendar.busy || notifPanel.busy || trayMenu.busy || windowMenu.busy || bellW.running || bellFade.running || ghostMix.running || volW.running || powW.running || cfgW.running || gamerFade.running || statsW.running || statsRW.running || batW.running || battery.animating || nbW.running || nbFade.running || cafW.running || cafFade.running || spreadSpring.running || weatherShow.running || weatherPop.animating || volPop.animating

    // --- Output picker
    // -----------------------------------------------------------

    // The output picker (OutputPicker) is born from the volume slider of the
    // revealed pill and hangs below. While open the pill stays revealed, the
    // input zone is the pill plus the popup rect (two rectangles, see
    // BarWindow), and the same grab of the launcher closes it with a click
    // outside; a click on the pill that nobody takes (clock, glass) too, and
    // the mouse leaving both for more than Motion.lingerMs. Choosing an
    // output does not close it (Ferox tests which is which, 2026-10-07).
    // Opening the launcher or the power menu closes it. Each monitor has its
    // own; by IPC that of the focused monitor opens.
    readonly property alias picker: picker
    readonly property alias calendar: calendar
    readonly property bool pickerOn: shown && picker.open
    // The calendar (Calendar) is born from the clock with the same
    // mechanics; the two do not coexist. Moving the mouse away does not
    // close it.
    readonly property bool calendarOn: shown && calendar.open
    // The notifications panel (NotifPanel) is born from the bell, with the
    // same mechanics; its state lives in Notifs (by IPC). It does not
    // coexist with the other two either, nor closes when the mouse leaves.
    readonly property bool notifsHere: Notifs.panelScreen === screen.name
    readonly property bool notifsOn: shown && Notifs.panelOpen && notifsHere
    // The tray menu (TrayMenu) is born from the icon, with the same
    // mechanics and without coexisting with the others; its submenus add
    // rectangles to the mask (`pickExtra`). Moving the mouse away does not
    // close it.
    readonly property alias trayMenu: trayMenu
    readonly property bool trayMenuOn: shown && trayMenu.open
    // The menu of a window (WindowMenu, "End task") is born from the
    // workspace icon with right click; the same, in a single level.
    readonly property alias windowMenu: windowMenu
    readonly property alias workspaces: workspaces
    readonly property bool windowMenuOn: shown && windowMenu.open
    // The forecast (WeatherPopup, split only) is born from the weather chip
    // with the same mechanics as the calendar.
    readonly property bool weatherPopOn: shown && weatherPop.open
    picking: pickerOn || calendarOn || notifsOn || trayMenuOn || windowMenuOn || weatherPopOn
    pickExtra: trayMenuOn ? trayMenu.extraZones : []
    pickZone: windowMenuOn ? windowMenu.zone : trayMenuOn ? trayMenu.zone : notifsOn ? Qt.rect(notifPanel.x, notifPanel.y, notifPanel.width, notifPanel.height) : calendarOn ? Qt.rect(calendar.x, calendar.y, calendar.width, calendar.height) : weatherPopOn ? Qt.rect(weatherPop.x, weatherPop.y, weatherPop.width, weatherPop.height) : Qt.rect(picker.x, picker.y, picker.width, picker.height)
    function hideNotifs() {
        if (notifsHere)
            Notifs.hidePanel();
    }
    // The windows of a Workspaces zone, with their current title (or the
    // app, if there is none).
    function windowEntries(zone: Item): var {
        return zone ? zone.addresses.map(a => ({ address: a, title: Services.Windows.nameOf(a) })) : [];
    }
    onNotifsOnChanged: {
        if (notifsOn) {
            picker.open = false;
            calendar.open = false;
            weatherPop.open = false;
            trayMenu.close();
            windowMenu.close();
        }
    }
    onTrayMenuOnChanged: {
        if (trayMenuOn) {
            picker.open = false;
            calendar.open = false;
            weatherPop.open = false;
            windowMenu.close();
            hideNotifs();
        }
    }
    onWindowMenuOnChanged: {
        if (windowMenuOn) {
            picker.open = false;
            calendar.open = false;
            weatherPop.open = false;
            trayMenu.close();
            hideNotifs();
        }
    }
    onPressedOutsidePick: {
        picker.open = false;
        calendar.open = false;
        weatherPop.open = false;
        trayMenu.close();
        windowMenu.close();
        hideNotifs();
    }
    // The mouse left the pill and the popup (with the lingerMs grace).
    onPickLeft: picker.open = false
    onHoldingChanged: {
        if (holding) {
            picker.open = false;
            calendar.open = false;
            weatherPop.open = false;
            trayMenu.close();
            windowMenu.close();
            hideNotifs();
        }
    }

    // Click outside the open launcher or menu: closes it (besides Esc).
    // While open this window has the focus grabbed (the grab gives it the
    // keyboard and holds the pointer); pressing on any other surface, or on
    // nothing, releases it and that is `cleared`. The grab is activated in
    // the same frame it opens: the window asks for the keyboard OnDemand,
    // not Exclusive (see BarWindow), so Hyprland neither clears the grab on
    // opening nor swallows outside clicks. What happens with the grab goes
    // to the log (`grab <monitor>: ...`) and to `status` (`outsideClicks`),
    // to see it with the real mouse.
    HyprlandFocusGrab {
        id: grab
        windows: [root]
        active: root.holding || root.picking
        onActiveChanged: console.log(`grab ${root.screen.name}: ${active ? "active" : "inactive"} (launcher=${Launcher.open} power=${Power.open} outputs=${picker.open} calendar=${calendar.open} notifs=${root.notifsOn} trayMenu=${trayMenu.open} windowMenu=${windowMenu.open})`)
        onCleared: {
            console.log(`grab ${root.screen.name}: cleared (clicked outside or lost focus; launcher=${Launcher.open} power=${Power.open} outputs=${picker.open} calendar=${calendar.open} notifs=${root.notifsOn} trayMenu=${trayMenu.open} windowMenu=${windowMenu.open})`);
            if (Launcher.open)
                Launcher.outsideClicks += 1;
            if (Power.open)
                Power.outsideClicks += 1;
            if (picker.open)
                picker.outsideClicks += 1;
            Launcher.hide();
            Power.hide();
            picker.open = false;
            calendar.open = false;
            weatherPop.open = false;
            trayMenu.close();
            windowMenu.close();
            root.hideNotifs();
        }
    }

    // Tells the state whether something is moving and measures the biggest
    // progress jump between two frames (for `launcher status` and the
    // checklist). With reducedMotion the moving spring jumps to the target
    // on purpose: then what is seen is the fade, and that is what is
    // measured.
    Binding {
        target: Launcher
        property: "animating"
        value: root.launcherAnimating
        when: root.launcherHere
    }
    FrameAnimation {
        property real last: 0

        running: root.launcherHere && root.launcherAnimating
        onTriggered: {
            Launcher.maxStep = Math.max(Launcher.maxStep, Math.abs(root.lFade - last));
            last = root.lFade;
        }
    }
    Binding {
        target: Power
        property: "animating"
        value: root.powerAnimating
        when: root.powerHere
    }
    FrameAnimation {
        property real last: 0

        running: root.powerHere && root.powerAnimating
        onTriggered: {
            Power.maxStep = Math.max(Power.maxStep, Math.abs(root.pFade - last));
            last = root.pFade;
        }
    }

    // What is measured goes through a spring: if the font or date changes,
    // the pill settles instead of jumping. The workspaces width already
    // comes by spring.
    Spring {
        id: clockW
        token: Motion.smooth
        to: clock.implicitWidth
    }
    Spring {
        id: clockH
        token: Motion.smooth
        to: clock.implicitHeight
    }
    // The revealed part: volume and power, each with its full width (the
    // glass uncovers them as it grows; `progress` says how much).
    readonly property bool volumeOn: Services.Settings.barPiece(profile, "volume")
    readonly property bool powerButtonOn: Services.Settings.barPiece(profile, "power")
    readonly property bool settingsOn: Services.Settings.barPiece(profile, "settings")
    // Live captions: without the script installed (laptop) there is no button.
    readonly property bool subsOn: Services.Settings.barPiece(profile, "captions") && Services.Captions.present
    // The peripheral batteries (Services.Batteries): only if there is some.
    readonly property bool batteryOn: Services.Settings.barPiece(profile, "battery") && Services.Batteries.present
    Spring {
        id: batW
        token: Motion.smooth
        to: root.batteryOn ? battery.implicitWidth : 0
    }
    // The notebook battery (Services.LaptopBattery, NotebookBattery): next
    // to the date, at rest and revealed; without own battery it is not
    // there.
    readonly property bool notebookOn: Services.Settings.barPiece(profile, "notebook") && Services.LaptopBattery.present
    Spring {
        id: nbW
        objectName: "notebook"
        token: root.notebookOn ? Motion.smooth : Motion.smoothExit
        to: root.notebookOn ? notebook.implicitWidth : 0
    }
    Spring {
        id: nbFade
        token: nbW.token
        to: root.notebookOn ? 1 : 0
        fade: true
    }
    // Caffeine mode (CaffeineChip, Ferox 2026-11-19): a button with the cup
    // next to the right controls. On, also at rest (with the time left); off,
    // only with the pill revealed. It comes out with the same spring as the
    // battery chip.
    readonly property bool caffeinePiece: Services.Settings.barPiece(profile, "caffeine")
    readonly property bool caffeineOn: caffeinePiece && (Services.Caffeine.active || revealed)
    Spring {
        id: cafW
        objectName: "caffeine"
        token: root.caffeineOn ? Motion.smooth : Motion.smoothExit
        to: root.caffeineOn ? caffeine.implicitWidth : 0
    }
    Spring {
        id: cafFade
        token: cafW.token
        to: root.caffeineOn ? 1 : 0
        fade: true
    }
    Spring {
        id: volW
        token: Motion.smooth
        to: root.volumeOn ? (root.isSplit ? volChip.implicitWidth : volume.implicitWidth) : 0
    }
    Spring {
        id: powW
        token: Motion.smooth
        to: root.powerButtonOn ? Theme.hitTarget : 0
    }
    // Width with the pill revealed (whenever there is a button) and at
    // rest (only with captions on: it is the state indicator).
    Spring {
        id: subW
        token: Motion.smooth
        to: root.subsOn ? Theme.hitTarget : 0
    }
    Spring {
        id: subRestW
        token: Motion.smooth
        to: root.subsOn && Services.Captions.on ? Theme.hitTarget : 0
    }
    Spring {
        id: cfgW
        token: Motion.smooth
        to: root.settingsOn ? Theme.hitTarget : 0
    }

    // --- Gamer mode
    // -------------------------------------------------------------
    //
    // With gamer mode on (Services.Gamer: no blur in Hyprland) the glass
    // becomes an opaque solid designed for that (Theme.gamerSurface, with its
    // outline; no shine or shadow), time and date go in full white and
    // heavier, and revealed it adds the "stats" piece (GamerStats: fps, GPU,
    // CPU and ping) at the end of the side without the controls. The data is
    // read only while some pill shows it (`Gamer.viewers`). What hangs from
    // the pill (calendar, notifications, output picker, tray menu and tooltip)
    // goes to the same solid (`solid` of Surface). Outside gamer mode none of
    // this is there.
    readonly property bool gamer: Services.Gamer.active
    // The data goes on the main one revealed (as always) and, in the split
    // pill, on the secondary ones: fixed there, visible at rest and in
    // compact form (`stats.compact`), without hover or Super (Ferox's
    // request 2026-11-21: playing on the main one they will not press Super
    // to see GPU, CPU and ping from the other monitor). With the single
    // shape the side ones still have no data (it does not fit).
    readonly property bool statsPinned: gamer && !main && isSplit
    readonly property bool statsOn: gamer && (main || isSplit)
    // How much of the data is seen: fixed, all; on the main one, what
    // the reveal uncovers.
    readonly property real statsK: statsPinned ? 1 : progress
    // 0 = the usual glass, 1 = the solid.
    Spring {
        id: gamerFade
        objectName: "gamer"
        token: root.gamer ? Motion.smooth : Motion.smoothExit
        to: root.gamer ? 1 : 0
        fade: true
    }
    readonly property real gamerOn: Math.max(0, Math.min(1, gamerFade.value))
    Spring {
        id: statsW
        token: Motion.smooth
        to: root.statsOn ? stats.implicitWidth : 0
    }
    // With the split pill the data is shared (Ferox 2026-11-22): fps and GPU
    // on the left ("stats"), CPU, memory and ping at the right end
    // ("statsRight"), so the sides are even.
    Spring {
        id: statsRW
        token: Motion.smooth
        to: root.statsOn && root.isSplit ? statsR.implicitWidth : 0
    }
    readonly property bool statsShown: statsOn && (revealed || statsPinned)
    onStatsShownChanged: Services.Gamer.viewers += statsShown ? 1 : -1
    Component.onDestruction: {
        if (statsShown)
            Services.Gamer.viewers -= 1;
        Overview.setBottom(screen.name, -1);
        Bar.setRestBottom(screen.name, -1);
    }

    // --- Geometry: everything around the center
    // ------------------------------
    //
    // The pill is centered on the monitor (Ferox 2026-10-09: shrinking or
    // growing on one side only, no; symmetric) and the time at its center
    // (Ferox 2026-11-15: "always centered"). The profile pieces go in their
    // order around the time: the earlier ones on its left, the later ones
    // on its right. Both sides measure the same: the one with less is
    // balanced with empty workspaces on the workspaces side (the highest
    // numbered ones that fit) and the rest, shared among all its gaps,
    // without a hole at either end (`balance`). Only if the occupied
    // workspaces are already longer than the other side does the time shift
    // (half the excess).
    //
    // The targets (without springs) decide input zones, reservation and how
    // many empty ones the balancer adds; the springs, what is seen.

    readonly property real cx: width / 2
    readonly property real clockHalf: clock.implicitWidth / 2

    // The profile order, left to right; each side, from inside (next to
    // the time) outwards.
    readonly property var order: Services.Settings.barOrder(profile)
    readonly property int clockAt: Math.max(0, order.indexOf("clock"))
    // The gamer mode data does not belong to the profile: it goes at the
    // end of the side with fewer controls (left on a tie). Without gamer
    // mode it measures zero and does not count.
    readonly property bool statsLeft: order.slice(0, clockAt).filter(n => isControl(n)).length <= order.slice(clockAt + 1).filter(n => isControl(n)).length
    readonly property var leftPieces: order.slice(0, clockAt).reverse().concat(statsLeft ? ["stats"] : [])
    readonly property var rightPieces: order.slice(clockAt + 1).concat(statsLeft ? [] : ["stats"])
    // Which side the workspaces are on: -1 left, 1 right.
    readonly property int wsSide: rightPieces.indexOf("workspaces") >= 0 ? 1 : -1

    // Width of the workspaces to show (active and occupied), target.
    readonly property real wsBaseW: {
        let w = 0;
        const list = wsList;
        for (let i = 0; i < list.length; i++)
            w += workspaces.slotWidth(list[i].windows.length);
        return w;
    }
    readonly property real trayButtonW: tray.present ? tray.slot : 0
    readonly property real bellRestW: bellPinned ? bellSlot + bellCountW : 0
    readonly property real bellOpenW: bellOn ? bellSlot + bellCountW : 0
    readonly property real notebookW: notebookOn ? notebook.implicitWidth : 0
    readonly property real caffeineW: caffeinePiece && Services.Caffeine.active ? caffeine.implicitWidth : 0
    readonly property real caffeineOpenW: caffeinePiece ? caffeine.implicitWidth : 0

    function isControl(n: string): bool {
        return n === "battery" || n === "volume" || n === "captions" || n === "settings" || n === "power";
    }
    // The gap between a piece and the previous one (closer to the time):
    // that of workspaces and tray with the time, nothing between tray and
    // bell (they already have air inside), `gap` before and after the
    // controls and little between the two controls.
    function gapBetween(prev: string, n: string): real {
        const a = isControl(prev);
        const b = isControl(n);
        if (prev === "stats" || n === "stats")
            return gap;
        if (a && b)
            return Theme.space.xs;
        if (a || b)
            return gap;
        if (prev === "clock" || prev === "workspaces" || n === "workspaces")
            return wsGap;
        return 0;
    }
    // What a side takes: its pieces (`list`, from inside outwards) with their
    // gaps, measured from where it starts (the clock edge or the anchor).
    // `w(n)` is the width of each and `k(n)` how much it is there (0..1): the
    // gap enters with it, plus `extra` (the balance). Returns the total and
    // where each piece starts.
    function span(list: var, w: var, k: var, extra: real): var {
        let x = 0;
        let prev = "clock";
        const at = {};
        for (let i = 0; i < list.length; i++) {
            const n = list[i];
            const width = w(n);
            const on = k(n);
            if (on > 0)
                x += (gapBetween(prev, n) + extra) * on;
            at[n] = x;
            x += width;
            if (on > 0)
                prev = n;
        }
        return { total: x, at: at };
    }
    function shown(width: real): real {
        return width > 0 ? 1 : 0;
    }
    // Target widths: at rest (tray folded, bell only if fixed) and
    // revealed. `f` = empty ones of the balancer.
    function restWidth(n: string, f: int): real {
        return n === "workspaces" ? wsBaseW + f * workspaces.slot : n === "tray" ? trayButtonW : n === "bell" ? bellRestW : n === "notebook" ? notebookW : n === "caffeine" ? caffeineW : n === "captions" ? (subsOn && Services.Captions.on ? Theme.hitTarget : 0) : 0;
    }
    function openWidth(n: string, f: int): real {
        return n === "workspaces" ? wsBaseW + f * workspaces.slot : n === "tray" ? tray.targetWidth : n === "bell" ? bellOpenW : n === "notebook" ? notebookW : n === "caffeine" ? caffeineOpenW : n === "volume" ? (volumeOn ? volume.implicitWidth : 0) : n === "captions" ? (subsOn ? Theme.hitTarget : 0) : n === "settings" ? (settingsOn ? Theme.hitTarget : 0) : n === "power" ? (powerButtonOn ? Theme.hitTarget : 0) : n === "stats" ? (statsOn ? stats.implicitWidth : 0) : n === "battery" ? (batteryOn ? battery.implicitWidth : 0) : 0;
    }
    // Animated widths (what is seen).
    function animWidth(n: string): real {
        return n === "workspaces" ? workspaces.implicitWidth : n === "tray" ? tray.implicitWidth : n === "bell" ? bellW.value : n === "notebook" ? nbW.value : n === "caffeine" ? cafW.value : n === "volume" ? volW.value * progress : n === "captions" ? Math.max(subRestW.value, subW.value * progress) : n === "settings" ? cfgW.value * progress : n === "power" ? powW.value * progress : n === "stats" ? statsW.value * statsK : n === "battery" ? batW.value * progress : 0;
    }
    function animOn(n: string): real {
        const ref = n === "workspaces" ? workspaces.slot : Theme.hitTarget;
        const hidden = (isControl(n) && n !== "captions") || n === "stats" || n === "statsRight";
        const base = n === "volume" ? volW.value : n === "settings" ? cfgW.value : n === "power" ? powW.value : n === "stats" ? statsW.value : n === "statsRight" ? statsRW.value : n === "battery" ? batW.value : animWidth(n);
        return Math.max(0, Math.min(1, base / ref)) * (hidden ? Math.max(0, Math.min(1, progress)) : 1);
    }
    function restSpan(list: var, f: int): var {
        return span(list, n => restWidth(n, f), n => shown(restWidth(n, f)), 0);
    }
    function openSpan(list: var, f: int): var {
        return span(list, n => openWidth(n, f), n => shown(openWidth(n, f)), 0);
    }
    // Empty ones that fit whole in what the workspaces side lacks
    // (`diff`), out of those there are.
    function fillFor(diff: real): int {
        return Math.min(wsSpare.length, Math.max(0, Math.floor(diff / workspaces.slot)));
    }
    readonly property var wsPieces: wsSide < 0 ? leftPieces : rightPieces
    readonly property var otherPieces: wsSide < 0 ? rightPieces : leftPieces
    // How a state is balanced. `other` = what the side without workspaces
    // measures, `widthOf(n, f)` = the width of each piece with `f` empty
    // ones, `excess` = how much longer the workspaces side has to stay (how
    // much the time is shifted at rest, see below). Adds the empty ones
    // that fit whole and shares what is missing for the pixel among all the
    // gaps of that side (`per`: between pieces, the time and the workspace
    // slots), so there is no hole anywhere. `over` = what the workspaces
    // side has in excess.
    function balance(other: real, widthOf: var, excess: real): var {
        const tot = f => span(wsPieces, n => widthOf(n, f), n => shown(widthOf(n, f)), 0).total;
        const target = other + excess;
        const fill = fillFor(target - tot(0));
        const slack = target - tot(fill);
        const slots = wsOn ? wsList.length + fill : 0;
        const gaps = wsPieces.filter(n => widthOf(n, fill) > 0).length + Math.max(0, slots - 1);
        const room = Math.max(0, slack);
        return {
            fill: fill,
            per: gaps > 0 ? room / gaps : 0,
            // Without gaps (empty side), what is missing goes as air.
            air: gaps > 0 ? 0 : room,
            over: Math.max(0, -slack),
            ws: tot(fill) + room
        };
    }
    // --- At rest (target) If the occupied workspaces are already longer
    // than the other side, there is nothing to balance with without leaving
    // a hole: the time shifts half (`restExcess`) and the pill stays
    // centered.
    readonly property real restOther: restSpan(otherPieces, 0).total
    readonly property var restBal: balance(restOther, (n, f) => restWidth(n, f), 0)
    readonly property int restFill: restBal.fill
    readonly property real restExcess: restBal.over
    readonly property real restWsHalf: clockHalf + restBal.ws + restBal.air + restPadTarget
    readonly property real restOtherHalf: clockHalf + restOther + restPadTarget
    readonly property real restHalfL: wsSide < 0 ? restWsHalf : restOtherHalf
    readonly property real restHalfR: wsSide < 0 ? restOtherHalf : restWsHalf

    // --- Revealed (target) Revealing does not move what was already there
    // (Ferox 2026-11-10: on a side one the bell moved 42 px under the
    // mouse): the time stays where it was at rest and what grows on the
    // other side is balanced by the workspaces. If they still have excess
    // (the peripherals on their side), the other one lacks air: it goes at
    // its end.
    readonly property real openOther: openSpan(otherPieces, 0).total
    readonly property var openBal: balance(openOther, (n, f) => openWidth(n, f), collapsed ? 0 : restExcess)
    readonly property int openFill: openBal.fill
    readonly property real openWsHalf: clockHalf + openBal.ws + openBal.air + pad
    readonly property real openOtherHalf: clockHalf + openOther + (collapsed ? 0 : openBal.over) + pad
    readonly property real openHalfL: wsSide < 0 ? openWsHalf : openOtherHalf
    readonly property real openHalfR: wsSide < 0 ? openOtherHalf : openWsHalf

    // In the compact one there is nothing to balance: only the ones
    // to show.
    readonly property int fill: isSplit || (collapsed && !lineHere) ? 0 : revealed ? openFill : restFill
    // What each gap of the workspaces side adds (the balance): in the
    // view, by spring; between slots, Workspaces does it (`between`).
    readonly property real wsPer: isSplit || (collapsed && !lineHere) ? 0 : revealed ? openBal.per : restBal.per
    Spring {
        id: spreadSpring
        token: Motion.smooth
        to: root.wsPer
    }
    // What the workspaces view sees: the ones to show plus the empty
    // ones of the balancer, in numeric order.
    readonly property var wsItems: {
        const list = wsList;
        if (fill <= 0)
            return list;
        const out = list.slice();
        // Read halfway through a change, `shown` may be the new one
        // and `wsSpare` the old: an empty one already shown is not
        // repeated.
        const used = new Set(list.map(s => s.id));
        for (let i = 0; i < fill && i < wsSpare.length; i++) {
            if (!used.has(wsSpare[i]))
                out.push({ id: wsSpare[i], windows: [] });
        }
        return out.sort((a, b) => a.id - b.id);
    }
    readonly property real restW: isSplit ? dRestTotal : restHalfL + restHalfR
    readonly property real openW: isSplit ? dOpenTotal : openHalfL + openHalfR
    // Left edge of the resting pill.
    readonly property real restX: isSplit ? dRestX : cx - restW / 2
    readonly property real openX: isSplit ? dOpenX : cx - openW / 2

    // --- What is seen (springs)
    readonly property real sidePad: lerp(restPad, pad, progress)
    readonly property var spanL: span(leftPieces, n => animWidth(n), n => animOn(n), wsSide < 0 ? spreadSpring.value : 0)
    readonly property var spanR: span(rightPieces, n => animWidth(n), n => animOn(n), wsSide > 0 ? spreadSpring.value : 0)
    // Each side, from the center of the time to its edge. The air at
    // the ends (almost never: see `balance`), at the pace of the
    // reveal.
    readonly property real airWs: lerp(restBal.air, collapsed ? 0 : openBal.air, progress)
    readonly property real airOther: lerp(0, collapsed ? 0 : openBal.over, progress)
    readonly property real airL: wsSide < 0 ? airWs : airOther
    readonly property real airR: wsSide < 0 ? airOther : airWs
    readonly property real halfL: clockW.value / 2 + spanL.total + sidePad + airL
    readonly property real halfR: clockW.value / 2 + spanR.total + sidePad + airR
    readonly property real pillW: isSplit ? dCW : halfL + halfR
    // The center of the time: the pill centered on the monitor leaves the
    // left edge at `cx - pillW / 2` and the time `halfL` from there. With
    // balanced sides, the center of the monitor.
    readonly property real clockCx: cx + (halfL - halfR) / 2
    // Where each visible piece starts (from the center of the time).
    function pieceAt(n: string): real {
        const sp = leftPieces.indexOf(n) >= 0 ? spanL : spanR;
        return clockW.value / 2 + (sp.at[n] ?? 0);
    }
    // The left edge of a piece of width `w` (in the monitor).
    function pieceX(n: string, w: real): real {
        if (isSplit)
            return dX(n) + (dW(n) - w) / 2;
        return leftPieces.indexOf(n) >= 0 ? clockCx - pieceAt(n) - w : clockCx + pieceAt(n);
    }
    // --- The split pill (Ferox 2026-11-19, variant A)
    // -------------------------
    //
    // Three glass pills with air between them, each with its pieces in a row
    // (the usual pieces, with their springs: `dW` is the animated width of
    // each and `dOn` how much it is there). The center is the `bar`
    // (launcher, power menu, volume OSD, line and droplet are its own) and
    // is centered on the monitor; the sides hang from it. At rest each
    // measures what it holds; revealed, both sides are equalized to the
    // wider (content centered in its pill). The order is fixed (the Settings
    // one does not count in this shape); which pieces are on does count.
    readonly property var divL: ["rec", "stats", "notebook", "battery", "workspaces"]
    readonly property var divC: ["clock", "bell", "weather"]
    readonly property var divR: ["tray", "volume", "captions", "caffeine", "settings", "power", "statsRight"]
    // Between pieces of the same pill, the inner air of each side and of the
    // center, and between pills.
    readonly property real divGap: Theme.space.xs
    readonly property real phSide: Theme.space.xs + 2
    readonly property real phCenter: Theme.space.sm
    readonly property real sectionGap: Theme.space.sm
    // The gamer mode data, more separated from the other pieces (Ferox
    // 2026-11-22: stuck to the percentage, the workspaces got confused).
    readonly property real statsGap: Theme.space.md

    // The weather: the "weather" piece on and with data (the chip turns
    // off and on by spring, like the bell).
    readonly property bool weatherOn: isSplit && Services.Settings.barPiece(profile, "weather") && barData.weatherReady
    Spring {
        id: weatherShow
        objectName: "weather"
        token: root.weatherOn ? Motion.smooth : Motion.smoothExit
        to: root.weatherOn ? 1 : 0
        fade: true
    }
    readonly property real weatherK: unit(weatherShow.value)
    function unit(v: real): real {
        return Math.max(0, Math.min(1, v));
    }

    // Animated width of a piece (what is seen) and how much it is there
    // (0..1).
    function dW(n: string): real {
        if (n === "rec")
            return recDot.size * recDot.on;
        if (n === "stats")
            return statsW.value * statsK;
        if (n === "statsRight")
            return statsRW.value * statsK;
        if (n === "notebook")
            return nbW.value;
        if (n === "battery")
            return batW.value * progress;
        if (n === "workspaces")
            return workspaces.implicitWidth;
        if (n === "clock")
            return lerp(compactClockW.value, clockW.value, fadeProgress) + Theme.space.sm * 2;
        if (n === "bell")
            return bellW.value;
        if (n === "weather")
            return weatherChip.implicitWidth * weatherK;
        if (n === "tray")
            return tray.implicitWidth;
        if (n === "volume")
            return volW.value;
        if (n === "captions")
            return Math.max(subRestW.value, subW.value * progress);
        if (n === "caffeine")
            return cafW.value;
        if (n === "settings")
            return cfgW.value * progress;
        if (n === "power")
            return powW.value * progress;
        return 0;
    }
    function dOn(n: string): real {
        if (n === "clock")
            return 1;
        if (n === "weather")
            return weatherK;
        if (n === "rec")
            return recDot.on;
        if (n === "volume")
            return unit(volW.value / Theme.hitTarget);
        if (n === "workspaces")
            return unit(workspaces.implicitWidth / workspaces.slot);
        return animOn(n);
    }
    // Targets (without springs): for zones, reservation and `covered`.
    function dRestW(n: string): real {
        if (n === "rec")
            return recordingHere ? recDot.size : 0;
        if (n === "stats")
            return statsPinned ? stats.implicitWidth : 0;
        if (n === "statsRight")
            return statsPinned ? statsR.implicitWidth : 0;
        if (n === "notebook")
            return notebookW;
        if (n === "workspaces")
            return wsBaseW;
        if (n === "clock")
            return compactClock.implicitWidth + Theme.space.sm * 2;
        if (n === "bell")
            return bellRestW;
        if (n === "weather")
            return weatherOn ? weatherChip.narrowW : 0;
        if (n === "tray")
            return trayButtonW;
        if (n === "volume")
            return volumeOn ? volChip.implicitWidth : 0;
        if (n === "captions")
            return subsOn && Services.Captions.on ? Theme.hitTarget : 0;
        if (n === "caffeine")
            return caffeineW;
        return 0;
    }
    function dOpenW(n: string): real {
        if (n === "rec")
            return recordingHere ? recDot.size : 0;
        if (n === "stats")
            return statsOn ? stats.implicitWidth : 0;
        if (n === "statsRight")
            return statsOn ? statsR.implicitWidth : 0;
        if (n === "notebook")
            return notebookW;
        if (n === "battery")
            return batteryOn ? battery.implicitWidth : 0;
        if (n === "workspaces")
            return wsBaseW;
        if (n === "clock")
            return clock.implicitWidth + Theme.space.sm * 2;
        if (n === "bell")
            return bellOpenW;
        if (n === "weather")
            return weatherOn ? weatherChip.wideW : 0;
        if (n === "tray")
            return tray.targetWidth;
        if (n === "volume")
            return volumeOn ? volChip.implicitWidth : 0;
        if (n === "captions")
            return subsOn ? Theme.hitTarget : 0;
        if (n === "caffeine")
            return caffeineOpenW;
        if (n === "settings")
            return settingsOn ? Theme.hitTarget : 0;
        if (n === "power")
            return powerButtonOn ? Theme.hitTarget : 0;
        return 0;
    }
    // What a pill takes inside and where each piece starts.
    function dSpan(list: var, w: var, k: var): var {
        let x = 0;
        let last = 0;
        const at = {};
        for (let i = 0; i < list.length; i++) {
            const n = list[i];
            const width = w(n);
            const on = k(n);
            at[n] = x;
            if (width > 0) {
                x += width + divGap * on;
                last = divGap * on;
            }
        }
        return { total: Math.max(0, x - last), at: at };
    }
    function dTotal(list: var, w: var): real {
        let x = 0;
        let c = 0;
        for (let i = 0; i < list.length; i++) {
            const width = w(list[i]);
            if (width > 0) {
                x += width;
                c += 1;
            }
        }
        return c > 0 ? x + divGap * (c - 1) : 0;
    }
    // What is seen (springs).
    readonly property var dSpanL: dSpan(divL, n => dW(n), n => dOn(n))
    readonly property var dSpanC: dSpan(divC, n => dW(n), n => dOn(n))
    readonly property var dSpanR: dSpan(divR, n => dW(n), n => dOn(n))
    readonly property real dLNat: dSpanL.total
    readonly property real dCNat: dSpanC.total
    readonly property real dRNat: dSpanR.total
    readonly property real dSide: Math.max(dLNat, dRNat)
    readonly property real dLIn: dLNat + (dSide - dLNat) * unit(dLNat / Theme.hitTarget) * fadeProgress
    readonly property real dRIn: dRNat + (dSide - dRNat) * unit(dRNat / Theme.hitTarget) * fadeProgress
    // How much pill there is (an empty side leaves no oval with nothing).
    readonly property real dLK: unit(dLIn / Theme.hitTarget)
    readonly property real dRK: unit(dRIn / Theme.hitTarget)
    readonly property real dCK: unit(dCNat / Theme.hitTarget)
    readonly property real dLW: dLIn + phSide * 2 * dLK
    readonly property real dRW: dRIn + phSide * 2 * dRK
    readonly property real dCW: dCNat + phCenter * 2 * dCK
    readonly property real dCX: cx - dCW / 2
    readonly property real dLX: dCX - sectionGap * dLK - dLW
    readonly property real dRX: dCX + dCW + sectionGap * dRK
    // Where (in the monitor) each piece starts.
    function dX(n: string): real {
        if (divC.indexOf(n) >= 0)
            return dCX + phCenter * dCK + (dSpanC.at[n] ?? 0);
        if (divL.indexOf(n) >= 0)
            return dLX + phSide * dLK + (dLIn - dLNat) / 2 + (dSpanL.at[n] ?? 0);
        return dRX + phSide * dRK + (dRIn - dRNat) / 2 + (dSpanR.at[n] ?? 0);
    }
    // The targets: at rest and revealed.
    function dPill(nat: real, pad: real): real {
        return nat > 0 ? nat + pad * 2 : 0;
    }
    readonly property real dRestL: dTotal(divL, n => dRestW(n))
    readonly property real dRestC: dTotal(divC, n => dRestW(n))
    readonly property real dRestR: dTotal(divR, n => dRestW(n))
    readonly property real dRestLW: dPill(dRestL, phSide)
    readonly property real dRestRW: dPill(dRestR, phSide)
    readonly property real dRestCW: dPill(dRestC, phCenter)
    readonly property real dRestTotal: dRestLW + (dRestLW > 0 ? sectionGap : 0) + dRestCW + (dRestRW > 0 ? sectionGap : 0) + dRestRW
    readonly property real dRestX: cx - dRestCW / 2 - (dRestLW > 0 ? sectionGap : 0) - dRestLW
    readonly property real dOpenL: dTotal(divL, n => dOpenW(n))
    readonly property real dOpenC: dTotal(divC, n => dOpenW(n))
    readonly property real dOpenR: dTotal(divR, n => dOpenW(n))
    readonly property real dOpenSide: Math.max(dOpenL, dOpenR)
    readonly property real dOpenLW: dPill(dOpenL > 0 ? dOpenSide : 0, phSide)
    readonly property real dOpenRW: dPill(dOpenR > 0 ? dOpenSide : 0, phSide)
    readonly property real dOpenCW: dPill(dOpenC, phCenter)
    readonly property real dOpenTotal: dOpenLW + (dOpenLW > 0 ? sectionGap : 0) + dOpenCW + (dOpenRW > 0 ? sectionGap : 0) + dOpenRW
    readonly property real dOpenX: cx - dOpenCW / 2 - (dOpenLW > 0 ? sectionGap : 0) - dOpenLW

    // What is drawn: from the right edge of the glass to that of the tray
    // (at rest, the padding and nothing else) and from the left to the
    // workspaces.
    readonly property real trayToEdge: bar.x + bar.width - (tray.x + tray.width)
    // Where the arrow and the bell are drawn (to measure that they do
    // not move on reveal).
    readonly property real trayX: tray.x
    readonly property real bellX: bell.x
    readonly property real wsToEdge: workspaces.x - bar.x
    // Clock center in monitor coordinates, what is drawn: to measure that
    // it does not move.
    readonly property real clockCenter: clock.x + clock.width / 2
    // Glass center and what it measures on each side of the monitor
    // center: to measure that it grows and shrinks symmetrically.
    readonly property real pillCenter: bar.x + bar.width / 2
    readonly property real pillLeftHalf: cx - bar.x
    readonly property real pillRightHalf: bar.x + bar.width - cx
    // The unfolded tray (for `mockup tray` and `status`).
    property alias trayOpen: tray.open
    readonly property alias trayOpens: tray.opens
    // A single height, at rest and revealed, on all monitors: that of
    // the clock with its air, and never less than a control.
    readonly property real barH: Math.max(clockH.value + padV * 2, Theme.hitTarget)
    // The height of the line (Theme.strip) and its distance to the edge:
    // centered in the strip between the edge and the windows (without
    // reservation, they start at gaps_out + border_size).
    readonly property real stripH: Theme.strip
    readonly property int stripY: Math.max(0, Math.round((HyprlandGaps.windowsAt(edge) - stripH) / 2))

    // What is reserved comes from the targets, not from the springs.
    restExtent: Math.max(clock.implicitHeight + padVTarget * 2, Theme.hitTarget)
    openExtent: restExtent
    restZone: edgeRectAt(restX, restW, edgeGap + barH)
    openZone: edgeRectAt(openX - slack, openW + slack * 2, edgeGap + barH + slack)

    // Edge to edge: so the window does not change size every time a
    // workspace appears or goes (that is a compositor reconfigure per
    // frame). What gets input is decided by the mask.
    anchors.left: true
    anchors.right: true
    // Leaves room for the tallest panel (launcher or power) from startup:
    // changing the window size on opening would be a compositor
    // reconfigure. The output picker hangs below the pill: it fits too.
    // The grown volume OSD, the calendar and the notifications panel, too.
    implicitHeight: Math.ceil(edgeGap + Math.max(barH + slack, barH * Theme.osdScale, launcherPanel.maxHeight, powerPanel.maxHeight, barH + picker.gap + picker.maxHeight, barH + Theme.space.sm + calendar.implicitHeight, barH + Theme.space.sm + notifPanel.maxHeight, barH + Theme.muteDropReach) + Theme.shadowMargin)

    Surface {
        id: bar

        // The pill or the panel (centered), and from there to the
        // collapsed one. With the volume OSD the pill and the collapsed
        // one grow (`grow`) from their center, with the top edge still;
        // the panels do not.
        readonly property real openW: root.lerp(root.lerp(root.pillW * root.grow, root.launcherW, root.lProgress), root.powerW, root.pProgress)
        readonly property real pillX: root.cx - root.pillW * root.grow / 2
        readonly property real openX: root.lerp(root.lerp(pillX, root.cx - root.launcherW / 2, root.lProgress), root.cx - root.powerW / 2, root.pProgress)
        readonly property real openH: root.lerp(root.lerp(root.barH * root.grow, launcherPanel.implicitHeight, root.lProgress), powerPanel.implicitHeight, root.pProgress)
        // The height without the OSD: what goes inside is centered on this,
        // so the growth does not move it.
        readonly property real baseH: root.px(root.lerp(root.lerp(root.lerp(root.barH, launcherPanel.implicitHeight, root.lProgress), powerPanel.implicitHeight, root.pProgress), root.collapsedH, root.cProgress))
        width: root.lerp(openW, root.collapsedW * root.grow, root.cProgress)
        height: root.px(root.lerp(openH, root.collapsedH * root.grow, root.cProgress))
        x: root.px(root.lerp(openX, root.collapsedX - root.collapsedW * (root.grow - 1) / 2, root.cProgress))
        y: root.px(root.lerp(root.fromEdge(edgeGapSpring.value, openH), root.collapsedY, root.cProgress))
        // Pill: round. Panels: the large radius.
        radius: root.lerp(height / 2, Theme.radius.xl, root.panelFade)
        // The compact one and the line are the same thin glass of the pill
        // (Ferox, 2026-10-07: the solid line, black with white border, no).
        // In gamer mode, the solid (also the launcher and power menu, which
        // are this glass).
        material: root.mix(root.mix(root.mix(Theme.material.thin, Theme.material.regular, root.fadeProgress), Theme.material.thick, root.panelFade), Theme.gamerSurface, root.gamerOn)
        // So it can be located at a glance, over any wallpaper: soft outline
        // of the opposite tone and a shine on top. The volume OSD and the
        // line are this same glass: they carry the same.
        outline: root.mix(Theme.outline, Theme.gamerOutline, root.gamerOn)
        sheen: Theme.alpha(Theme.sheen, Theme.sheen.a * (1 - root.gamerOn))
        // The gamer mode solid casts no shadow: it fades with the change
        // and at the end its margin stops being drawn.
        shadowStrength: 1 - root.gamerOn
        elevated: root.gamerOn < 1
        // Collapsed to "none": the line switches off (still there for input).
        opacity: 1 - root.cFade * ghostMix.value
        visible: opacity > 0
    }
    // The side pills (split only): the same glass as the center, which fade
    // out with the launcher, power menu, volume OSD (the center takes it) and
    // the line.
    Repeater {
        model: root.isSplit ? [0, 1] : []

        Surface {
            required property int modelData

            x: root.px(modelData === 0 ? root.dLX : root.dRX)
            y: bar.y
            width: modelData === 0 ? root.dLW : root.dRW
            height: bar.baseH
            radius: height / 2
            material: root.mix(root.mix(Theme.material.thin, Theme.material.regular, root.fadeProgress), Theme.gamerSurface, root.gamerOn)
            outline: root.mix(Theme.outline, Theme.gamerOutline, root.gamerOn)
            sheen: Theme.alpha(Theme.sheen, Theme.sheen.a * (1 - root.gamerOn))
            shadowStrength: 1 - root.gamerOn
            elevated: root.gamerOn < 1
            opacity: root.restFade * (1 - root.cFade) * root.osdOut
            visible: opacity > 0 && width > 1
        }
    }
    // The droplet hangs from the bottom edge of the pill (and follows it:
    // grows with the OSD, collapses), in this window to receive its blur.
    Droplet {
        visible: progress > 0.001
        x: Math.round(bar.x + (bar.width - width) / 2)
        y: Math.round(bar.y + bar.height)
        width: Theme.muteDropWidth + Theme.muteDropFillet * 2 + 2
        height: Theme.muteDropReach
        opacity: bar.opacity
        progress: dropSpring.value
    }
    // The launcher, centered on the glass and clipped to it: the glass
    // uncovers it as it grows.
    Item {
        x: bar.x
        y: bar.y
        width: bar.width
        height: bar.height
        clip: true

        LauncherPanel {
            id: launcherPanel

            x: Math.round((parent.width - width) / 2)
            y: 0
            width: root.launcherW
            fieldHeight: root.barH
            radius: Theme.radius.xl
            opacity: root.lFade * root.lFade
            enabled: root.launcherOn
        }
    }

    // The power menu, same as the launcher.
    Item {
        x: bar.x
        y: bar.y
        width: bar.width
        height: bar.height
        clip: true

        PowerPanel {
            id: powerPanel

            x: Math.round((parent.width - width) / 2)
            y: 0
            width: root.powerW
            radius: Theme.radius.xl
            opacity: root.pFade * root.pFade
            enabled: root.powerOn
        }
    }

    // The controls stay still in their final place: the glass uncovers them
    // as it grows.
    Item {
        id: uncover

        // Split: the three pills (all the width they take).
        x: root.isSplit ? root.dLX : bar.x
        y: bar.y
        width: root.isSplit ? root.dRX + root.dRW - root.dLX : bar.width
        height: bar.height
        clip: true
        opacity: root.contentFade
        enabled: root.revealed

        // Each control in its place of the order, with the inner edge
        // (the one facing the time) still: the glass, growing outwards,
        // uncovers it.
        VolumeControl {
            id: volume

            visible: root.volumeOn && !root.isSplit
            x: Math.round(root.pieceX("volume", width)) - uncover.x
            y: Math.round((bar.baseH - height) / 2)
            width: implicitWidth
            height: implicitHeight
            value: Services.Audio.volume
            max: Services.Audio.volumeMax
            muted: Services.Audio.muted
            highlight: root.osd * (1 - osdMic.value)
            onMoved: value => Services.Audio.setVolume(value)
            // Right click: the output picker.
            onSecondary: picker.toggle()
            onMute: Services.Audio.toggleMuted()
            // The slider moves with the pill: the popup follows it.
            onXChanged: picker.place()
        }
        // The gear: opens Settings (the same as Super+I) on this monitor.
        IconButton {
            icon: "settings"
            objectName: "settings"
            visible: root.settingsOn
            x: Math.round(root.pieceX("settings", width)) - uncover.x
            y: Math.round((bar.baseH - height) / 2)
            onClicked: SettingsPanel.toggle(root.screen.name)
        }
        // The power menu opens in this same pill.
        IconButton {
            icon: "power"
            objectName: "power"
            visible: root.powerButtonOn
            x: Math.round(root.pieceX("power", width)) - uncover.x
            y: Math.round((bar.baseH - height) / 2)
            onClicked: Power.show(root.screen.name)
        }
        // The battery, same as the controls.
        BatteryChip {
            id: battery

            visible: batW.value > 0
            open: root.revealed
            growLeft: root.isSplit || root.leftPieces.indexOf("battery") >= 0
            opacity: root.isSplit ? Math.pow(Math.max(0, Math.min(1, root.dW("battery") / Math.max(1, implicitWidth))), 2) : 1
            x: Math.round(root.pieceX("battery", width)) - uncover.x
            y: Math.round((bar.baseH - height) / 2)
            width: implicitWidth
            height: implicitHeight
        }
        // The gamer mode data, same as the controls. Fixed on the
        // secondary ones, this one measures (compact) and `statsPin`
        // draws them.
        GamerStats {
            id: stats

            visible: statsW.value > 0 && !root.statsPinned
            part: root.isSplit ? "left" : "all"
            compact: root.statsPinned
            padEnd: root.isSplit ? root.statsGap : 0
            growLeft: root.isSplit || root.statsLeft
            x: Math.round(root.pieceX("stats", width)) - uncover.x
            y: Math.round((bar.baseH - height) / 2)
            width: implicitWidth
            height: implicitHeight
        }
        GamerStats {
            id: statsR

            visible: statsRW.value > 0 && !root.statsPinned
            part: "right"
            compact: root.statsPinned
            padStart: root.statsGap
            growLeft: false
            x: Math.round(root.pieceX("statsRight", width)) - uncover.x
            y: Math.round((bar.baseH - height) / 2)
            width: implicitWidth
            height: implicitHeight
        }

        onXChanged: picker.place()
    }

    // The fixed data of the secondary ones (compact): outside `uncover`,
    // which hides them at rest; always visible, like the captions button.
    Loader {
        id: statsPin

        active: root.statsPinned
        x: root.px(root.pieceX("stats", width))
        y: root.px(bar.y + (bar.baseH - height) / 2)
        width: item ? item.implicitWidth : 0
        height: item ? item.implicitHeight : 0
        opacity: root.unit(statsW.value / Math.max(1, width)) * root.restFade * (1 - root.cFade) * root.osdOut
        visible: opacity > 0
        sourceComponent: GamerStats {
            compact: true
            part: "left"
            padEnd: root.statsGap
            growLeft: true
        }
    }
    Loader {
        id: statsPinR

        active: root.statsPinned
        x: root.px(root.pieceX("statsRight", width))
        y: root.px(bar.y + (bar.baseH - height) / 2)
        width: item ? item.implicitWidth : 0
        height: item ? item.implicitHeight : 0
        opacity: root.unit(statsRW.value / Math.max(1, width)) * root.restFade * (1 - root.cFade) * root.osdOut
        visible: opacity > 0
        sourceComponent: GamerStats {
            compact: true
            part: "right"
            padStart: root.statsGap
            growLeft: false
        }
    }

    // The output picker, below the volume slider. It is always in the
    // scene (closed is opacity 0): opening is moving a spring.
    OutputPicker {
        id: picker

        origin: root.isSplit ? volChip : volume.sliderItem
        register: root.main
        solid: root.gamerOn
        onOpenChanged: {
            if (open) {
                calendar.open = false;
                weatherPop.open = false;
                trayMenu.close();
                windowMenu.close();
                root.hideNotifs();
            }
        }
    }

    // The system tray, to the right of the clock. It folds by itself when
    // the mouse leaves the pill (with the same Motion.lingerMs as the
    // collapse), so a click outside closes it too. It does not use
    // HyprlandFocusGrab like the launcher: the grab gives the pointer
    // focus to the window and the HoverHandler believes it revealed with
    // the mouse anywhere (measured: revealed=true with the cursor 1000 px
    // away).
    Tray {
        id: tray

        window: root
        hidden: !Services.Settings.barPiece(root.profile, "tray")
        opacity: root.restFade * (1 - root.cFade) * root.osdOut
        enabled: !root.holding && !root.collapsed
        blocked: root.holding || root.collapsed
        x: root.px(root.pieceX("tray", width))
        y: root.px(bar.y + (bar.baseH - height) / 2)
        width: implicitWidth
        height: implicitHeight
        onMenuRequested: cell => trayMenu.toggle(cell)
        onActivated: trayMenu.close()
        // Folded, the icons are not there: nor their menu.
        onOpenChanged: {
            if (!open)
                trayMenu.close();
        }
    }
    // It folds on the same tick the pill closes (the reveal already waits
    // the linger), not with its own timer: a single motion.
    onRevealedChanged: {
        if (!revealed)
            tray.open = false;
        else
            Services.Captions.refresh(false);
    }
    // The app name of the tray icon under the mouse, in a glass tooltip
    // hanging below the pill. Comes out after Motion.lingerMs still over
    // an icon; moving to another with the tooltip open moves it without
    // waiting. View only: adds nothing to the input mask.
    property bool trayTipReady: false
    Timer {
        id: trayTipDelay
        interval: Motion.scaled(Motion.lingerMs)
        onTriggered: root.trayTipReady = true
    }
    Connections {
        target: tray
        function onHintChanged() {
            if (tray.hint === null) {
                trayTipDelay.stop();
                root.trayTipReady = false;
            } else if (!root.trayTipReady) {
                trayTipDelay.restart();
            }
        }
    }
    Popup {
        id: trayTip

        objectName: "tray.name"
        origin: tray.hint ?? tray
        open: root.trayTipReady && tray.hint !== null && tray.open && !root.picking
        edge: Qt.BottomEdge
        material: Theme.material.regular
        radius: Theme.radius.md
        padding: Theme.space.sm
        solid: root.gamerOn
        gap: Math.round(bar.y + bar.baseH - tray.y - tray.height) + Theme.space.sm
        onOriginChanged: place()

        SwapText {
            text: tray.hintText
            font: Theme.type.label
        }
    }

    // Time and profile of the notebook battery, in a tooltip like the tray
    // one (Ferox 2026-11-15: nothing stacked in the pill). Comes out after
    // Motion.lingerMs with the mouse over the chip; a click changes the
    // profile and the tooltip crossfades it. View only.
    property bool nbTipReady: false
    Timer {
        id: nbTipDelay
        interval: Motion.scaled(Motion.lingerMs)
        onTriggered: root.nbTipReady = true
    }
    Connections {
        target: notebook
        function onHoveredChanged() {
            if (notebook.hovered) {
                nbTipDelay.restart();
            } else {
                nbTipDelay.stop();
                root.nbTipReady = false;
            }
        }
    }
    Popup {
        id: nbTip

        objectName: "notebook.cartel"
        origin: notebook
        open: root.nbTipReady && notebook.hovered && root.revealed && !root.picking
        edge: Qt.BottomEdge
        material: Theme.material.regular
        radius: Theme.radius.md
        padding: Theme.space.sm
        solid: root.gamerOn
        gap: Math.round(bar.y + bar.baseH - notebook.y - notebook.height) + Theme.space.sm

        SwapText {
            text: Services.LaptopBattery.caption
            font: Theme.type.label
        }
    }

    // Live captions (Alt+T): the CC, filled with the accent while on; a click
    // runs the same script as the key. Always visible with captions on (state
    // indicator) and, off, only with the pill revealed. Outside `uncover`:
    // drawn at rest too.
    IconButton {
        id: subs

        readonly property real shown: Math.max(0, Math.min(1, root.animWidth("captions") / Theme.hitTarget))

        icon: "captions"
        objectName: "captions"
        checked: Services.Captions.on
        x: root.px(root.pieceX("captions", root.animWidth("captions")) + (root.animWidth("captions") - width) / 2)
        y: root.px(bar.y + (bar.baseH - height) / 2)
        scale: Motion.scaleAt(shown)
        opacity: shown * root.restFade * (1 - root.cFade) * root.osdOut
        visible: opacity > 0
        enabled: root.subsOn && shown > 0.5 && !root.holding && !root.collapsed
        onClicked: Services.Captions.toggle()
    }

    // The captions button tooltip: the name and the key, with the mouse
    // still for Motion.lingerMs over it (same mechanism as the notebook
    // chip one).
    property bool subsTipReady: false
    Timer {
        id: subsTipDelay
        interval: Motion.scaled(Motion.lingerMs)
        onTriggered: root.subsTipReady = true
    }
    Connections {
        target: subs
        function onHoveredChanged() {
            if (subs.hovered) {
                subsTipDelay.restart();
            } else {
                subsTipDelay.stop();
                root.subsTipReady = false;
            }
        }
    }
    Popup {
        id: subsTip

        objectName: "subtitulos.cartel"
        origin: subs
        open: root.subsTipReady && subs.hovered && subs.enabled && !root.picking
        edge: Qt.BottomEdge
        material: Theme.material.regular
        radius: Theme.radius.md
        padding: Theme.space.sm
        solid: root.gamerOn
        gap: Math.round(bar.y + bar.baseH - subs.y - subs.height) + Theme.space.sm

        Text {
            text: I18n.tr("Live captions (Alt+T)")
            font: Theme.type.label
            color: Theme.text
            renderType: Theme.textRenderType
        }
    }

    // The workspaces, against the left edge of the pill. If this side is the
    // wider one, that is stuck to the clock at `wsGap`; otherwise the air
    // stays between them and the clock.
    Workspaces {
        id: workspaces

        items: root.wsItems
        between: root.wsPer
        current: root.ws.active
        focused: root.wsOverride ? (root.wsOverride.focused ?? "") : Services.Workspaces.focused
        onPicked: id => {
            windowMenu.close();
            Services.Workspaces.goTo(id);
        }
        onWindowPicked: address => {
            windowMenu.close();
            Services.Workspaces.focusWindow(address);
        }
        onWindowMenuRequested: zone => windowMenu.toggle(zone, root.windowEntries(zone))
        // Still visible in the compact one, not in the line.
        opacity: root.restFade * (1 - root.cFade * (1 - root.compactOn)) * root.osdOut * wsShow.value
        enabled: root.wsOn && !root.holding && !(root.collapsed && root.lineHere)
        x: root.px(root.lerp(root.pieceX("workspaces", width), root.wsSide < 0 ? root.compactX + root.compactPadH : root.compactClockCx + compactClockW.value / 2 + root.wsGapAnim, root.cFade * root.compactOn))
        y: root.px(bar.y + (bar.baseH - height) / 2)
        width: implicitWidth
        height: implicitHeight
    }

    // The clock, at the center of what it has on each side.
    Clock {
        id: clock

        fake: root.fake
        countdown: Services.Countdown.text
        strong: root.gamer
        timeColor: root.mix(Theme.text, Theme.gamerText, root.gamerOn)
        dateColor: root.mix(Theme.textMuted, Theme.gamerText, root.gamerOn)
        opacity: root.restFade * (1 - root.cFade) * root.osdOut * (root.isSplit ? root.fadeProgress : 1)
        width: implicitWidth
        height: implicitHeight
        x: root.isSplit ? root.px(root.dX("clock") + Theme.space.sm) : root.px(root.shownClockCx - clockW.value / 2)
        y: root.px(bar.y + (bar.baseH - height) / 2)
    }
    // Click on the clock: the calendar. Hover and press like any
    // Pressable, over the clock and with its air.
    Pressable {
        id: clockBtn

        objectName: "clock"
        x: clock.x - Theme.space.sm
        y: Math.round(bar.y + (bar.baseH - height) / 2)
        width: root.isSplit ? root.dW("clock") : clock.width + Theme.space.sm * 2
        height: Theme.hitTarget
        radius: height / 2
        padding: 0
        opacity: root.isSplit ? root.restFade * (1 - root.cFade) * root.osdOut : clock.opacity
        enabled: opacity > 0 && !root.holding && !root.collapsed
        onClicked: calendar.toggle()
    }
    // Hangs below the pill (not the clock: the air below the pill plus
    // `gap`).
    Calendar {
        id: calendar

        origin: root.isSplit ? clockBtn : clock
        today: root.fake.clock.date
        register: root.main
        solid: root.gamerOn
        gap: Math.round(bar.y + bar.baseH - clock.y - clock.height) + Theme.space.sm
        onOpenChanged: {
            if (open) {
                picker.open = false;
                weatherPop.open = false;
                trayMenu.close();
                windowMenu.close();
                root.hideNotifs();
            }
        }
    }

    // The weather (split only): the icon tinted by the outside and the
    // degrees, right of the bell; revealed it adds the condition name. Click:
    // the hourly forecast (WeatherPopup), which hangs below and closes like
    // the calendar (click outside, Esc).
    WeatherChip {
        id: weatherChip

        barData: root.barData
        wide: root.fadeProgress
        popupOpen: weatherPop.open
        objectName: "weather"
        x: root.px(root.dX("weather") + (root.dW("weather") - width) / 2)
        y: root.px(bar.y + (bar.baseH - height) / 2)
        width: implicitWidth
        height: implicitHeight
        scale: Motion.scaleAt(root.weatherK)
        opacity: root.weatherK * root.restFade * (1 - root.cFade) * root.osdOut
        visible: root.isSplit && opacity > 0
        enabled: root.weatherOn && !root.holding && !root.collapsed
        onClicked: weatherPop.toggle()
    }
    WeatherPopup {
        id: weatherPop

        origin: weatherChip
        barData: root.barData
        solid: root.gamerOn
        gap: Math.round(bar.y + bar.baseH - weatherChip.y - weatherChip.height) + Theme.space.sm
        onOpenChanged: {
            if (open) {
                picker.open = false;
                calendar.open = false;
                trayMenu.close();
                windowMenu.close();
                root.hideNotifs();
            }
        }
    }

    // The compact volume (split only, VolumeChip): speaker and value, always
    // visible. Click: mute; wheel: steps of 5; right click: the output
    // picker. The slider comes out in a popup while the mouse is over the
    // chip or the popup (`volOpen`, with the same Motion.lingerMs grace).
    property bool volOpen: false
    Timer {
        id: volTimer
        interval: Motion.lingerMs
        onTriggered: root.volOpen = false
    }
    VolumeChip {
        id: volChip

        readonly property real on: root.unit(volW.value / Theme.hitTarget)

        barData: root.barData
        objectName: "volume"
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        x: root.px(root.dX("volume") + (root.dW("volume") - width) / 2)
        y: root.px(bar.y + (bar.baseH - height) / 2)
        width: implicitWidth
        height: implicitHeight
        scale: Motion.scaleAt(on)
        opacity: on * root.restFade * (1 - root.cFade) * root.osdOut
        visible: root.isSplit && opacity > 0
        enabled: root.volumeOn && !root.holding && !root.collapsed
        onSecondaryClicked: picker.toggle()
        onOverChanged: {
            if (over) {
                volTimer.stop();
                root.volOpen = true;
            } else if (!volPop.over) {
                volTimer.restart();
            }
        }
    }
    VolumePopup {
        id: volPop

        origin: volChip
        barData: root.barData
        solid: root.gamerOn
        open: root.volOpen && root.isSplit && !root.picking && !root.holding && !root.collapsed
        gap: Math.round(bar.y + bar.baseH - volChip.y - volChip.height) + Theme.space.xs
        onOverChanged: {
            if (over) {
                volTimer.stop();
                root.volOpen = true;
            } else if (!volChip.over) {
                volTimer.restart();
            }
        }
    }
    hoverZoneOn: volPop.open
    hoverZone: Qt.rect(volPop.x, volPop.y, volPop.width, volPop.height)

    // Opens a pill popup by IPC (`bar open
    // weather|volume|calendar|close`), to test and take captures
    // without a mouse.
    function openPopup(name: string) {
        weatherPop.open = name === "weather";
        calendar.open = name === "calendar";
        volOpen = name === "volume";
        if (name !== "volume")
            volTimer.stop();
    }

    // The notebook battery, next to the date (Ferox 2026-11-15): at rest
    // and revealed, never in the collapsed one. Centered on its animated
    // place, grows from there like the bell. Click: the power profile.
    NotebookBattery {
        id: notebook

        readonly property real on: Math.max(0, Math.min(1, nbFade.value))

        objectName: "notebook"
        baseColor: clock.dateColor
        strong: root.gamer
        x: root.px(root.pieceX("notebook", nbW.value) + (nbW.value - width) / 2)
        y: root.px(bar.y + (bar.baseH - height) / 2)
        width: implicitWidth
        height: implicitHeight
        scale: Motion.scaleAt(on)
        opacity: on * root.restFade * (1 - root.cFade) * root.osdOut
        visible: opacity > 0
        enabled: root.notebookOn && !root.holding && !root.collapsed
    }
    // Caffeine mode (Ferox 2026-11-19): the cup button (CaffeineChip). Click:
    // toggles with the last time; right click: the next time.
    CaffeineChip {
        id: caffeine

        readonly property real on: Math.max(0, Math.min(1, cafFade.value))

        objectName: "caffeine"
        baseColor: clock.dateColor
        strong: root.gamer
        x: root.px(root.pieceX("caffeine", cafW.value) + (cafW.value - width) / 2)
        y: root.px(bar.y + (bar.baseH - height) / 2)
        width: implicitWidth
        height: implicitHeight
        scale: Motion.scaleAt(on)
        opacity: on * root.restFade * (1 - root.cFade) * root.osdOut
        visible: opacity > 0
        enabled: root.caffeineOn && !root.holding && !root.collapsed
    }
    // The button tooltip: the time left and what each click does.
    Popup {
        id: caffeineTip

        objectName: "cafeina.cartel"
        origin: caffeine
        open: caffeine.hovered && caffeine.enabled && !root.picking
        edge: Qt.BottomEdge
        material: Theme.material.regular
        radius: Theme.radius.md
        padding: Theme.space.sm
        solid: root.gamerOn
        gap: Math.round(bar.y + bar.baseH - caffeine.y - caffeine.height) + Theme.space.sm

        Text {
            text: Services.Caffeine.notice()
            font: Theme.type.label
            color: Theme.text
            renderType: Theme.textRenderType
        }
    }
    // The bell (Ferox's request 2026-10-07): right of the tray arrow, against
    // the right edge of the pill (Ferox 2026-10-08; revealed, the controls go
    // after). Ghost: with nothing to say it is not there (takes no space).
    // Comes out with unread ones (Notifs.unread, the accent bell), with do not
    // disturb (crossed out; manual or automatic, Notifs.quiet: gamer mode,
    // fullscreen or recording) or with the panel open; with the pill revealed
    // it always comes out, even with an empty history (Ferox 2026-10-08: the
    // panel opens anyway and says so). Enters and leaves with snappy, its
    // place grows at the same pace (like the tray button), and accent and
    // strikethrough crossfade. Fades with the rest of the pill. Click: the
    // panel (NotifPanel), on this monitor.
    readonly property int bellSlot: Theme.hitTarget
    readonly property bool bellOn: Services.Settings.barPiece(profile, "bell")
    readonly property bool bellPinned: bellOn && (Notifs.unread > 0 || Notifs.quiet || notifsOn)
    readonly property bool bellShown: bellPinned || (bellOn && revealed)
    Spring {
        id: bellW
        objectName: "bell"
        token: root.bellShown ? Motion.snappy : Motion.snappyExit
        to: root.bellShown ? root.bellSlot + root.bellCountW : 0
    }
    // The unread count, beside the bell (Ferox 2026-11-15: in the same row,
    // nothing stacked). Reserves the width of its digits (tabular): changes
    // only going from 9 to 10.
    TextMetrics {
        id: bellCountM
        font: Theme.type.labelStrong
        text: "0".repeat(String(Math.max(1, Notifs.unread)).length)
    }
    readonly property real bellCountW: Notifs.unread > 0 ? Math.ceil(bellCountM.advanceWidth) + Theme.space.xs : 0
    Spring {
        id: bellFade
        token: bellW.token
        to: root.bellShown ? 1 : 0
        fade: true
    }
    Spring {
        id: bellUnread
        token: Notifs.unread > 0 ? Motion.smooth : Motion.smoothExit
        to: Notifs.unread > 0 ? 1 : 0
        fade: true
    }
    Spring {
        id: bellDnd
        token: Motion.snappy
        to: Notifs.quiet ? 1 : 0
        fade: true
    }
    Pressable {
        id: bell

        readonly property real on: Math.max(0, Math.min(1, bellFade.value))
        readonly property real unread: Math.max(0, Math.min(1, bellUnread.value))
        readonly property real off: Math.max(0, Math.min(1, bellDnd.value))

        objectName: "bell"
        // What the last unread left, while it fades out.
        property int lastCount: Math.max(1, Notifs.unread)
        Connections {
            target: Notifs
            function onUnreadChanged() {
                if (Notifs.unread > 0)
                    bell.lastCount = Notifs.unread;
            }
        }

        // Centered on its animated place: grows from there.
        x: root.px(root.pieceX("bell", bellW.value) + (bellW.value - width) / 2)
        y: root.px(bar.y + (bar.baseH - height) / 2)
        width: Math.max(root.bellSlot, bellW.value)
        height: Theme.hitTarget
        radius: height / 2
        padding: 0
        scale: Motion.scaleAt(on)
        opacity: on * root.restFade * (1 - root.cFade) * root.osdOut
        visible: opacity > 0
        enabled: root.bellShown && !root.holding && !root.collapsed
        onClicked: {
            if (root.notifsOn)
                Notifs.hidePanel();
            else
                Notifs.showPanel(root.screen.name);
        }

        Icon {
            x: Math.round((root.bellSlot - width) / 2)
            anchors.verticalCenter: parent.verticalCenter
            name: "bell"
            opacity: (1 - bell.off) * (1 - bell.unread)
        }
        Icon {
            x: Math.round((root.bellSlot - width) / 2)
            anchors.verticalCenter: parent.verticalCenter
            name: "bell"
            color: Theme.accent
            opacity: (1 - bell.off) * bell.unread
        }
        Icon {
            x: Math.round((root.bellSlot - width) / 2)
            anchors.verticalCenter: parent.verticalCenter
            name: "bellOff"
            opacity: bell.off * (1 - bell.unread)
        }
        Icon {
            x: Math.round((root.bellSlot - width) / 2)
            anchors.verticalCenter: parent.verticalCenter
            name: "bellOff"
            color: Theme.accent
            opacity: bell.off * bell.unread
        }
        SwapText {
            x: root.bellSlot - Theme.space.xs
            anchors.verticalCenter: parent.verticalCenter
            width: implicitWidth
            height: implicitHeight
            text: String(bell.lastCount)
            font: Theme.type.labelStrong
            color: Theme.accent
            opacity: bell.unread
            visible: opacity > 0
        }
    }
    // Hangs below the pill, like the calendar.
    NotifPanel {
        id: notifPanel

        origin: bell
        open: root.notifsOn
        solid: root.gamerOn
        gap: Math.round(bar.y + bar.baseH - bell.y - bell.height) + Theme.space.sm
    }
    // The clock of the compact pill (time and short date), in the same
    // place: with the collapse the two crossfade.
    Clock {
        id: compactClock

        fake: root.fake
        countdown: Services.Countdown.text
        strong: root.gamer
        timeColor: clock.timeColor
        dateColor: clock.dateColor
        compact: true
        opacity: root.isSplit ? root.restFade * (1 - root.cFade) * root.osdOut * (1 - Math.max(0, Math.min(1, root.fadeProgress))) : root.compactFade * root.osdOut
        visible: opacity > 0
        width: implicitWidth
        height: implicitHeight
        x: root.isSplit ? root.px(root.dX("clock") + Theme.space.sm) : root.px(root.shownClockCx - compactClockW.value / 2)
        y: root.px(bar.y + (bar.baseH - height) / 2)
    }

    // The volume OSD in the unrevealed pill (resting or compact): takes the
    // glass there is, with the compact air at the sides. Drawn at
    // Theme.osdScale and shrunk to the visible glass: fully grown it ends at
    // scale 1, sharp.
    Item {
        id: osdBox

        readonly property real shrink: root.grow / Theme.osdScale

        x: bar.x
        y: bar.y
        width: bar.width / shrink
        height: bar.height / shrink
        opacity: root.osdPill * root.restFade
        visible: opacity > 0
        transform: Scale {
            xScale: osdBox.shrink
            yScale: osdBox.shrink
        }

        VolumeOsd {
            x: root.compactPadH * zoom
            width: Math.max(0, parent.width - x * 2)
            height: parent.height
            zoom: Theme.osdScale
            level: osdLevel.value
            max: Services.Audio.volumeMax
            muted: osdMuted.value
            mic: Math.max(0, Math.min(1, osdMic.value))
        }
    }

    // Recording this monitor (recording/): a red dot at the left end of the
    // glass, in the air before the workspaces; collapsed, in the round cap of
    // the line. Enters with snappy and breathes (Motion.recordingPulse, on the
    // render thread) while it lasts. Steps aside with the panels and the
    // volume OSD, like the rest of the content.
    readonly property bool recordingHere: Recording.recording && Recording.screenName === screen.name
    Spring {
        id: recSpring
        token: root.recordingHere ? Motion.snappy : Motion.snappyExit
        to: root.recordingHere ? 1 : 0
        fade: true
    }
    Item {
        id: recDot

        readonly property real on: Math.max(0, Math.min(1, recSpring.value))
        readonly property real leftPad: root.lerp(root.restPad, root.compactPadH, root.cFade * root.compactOn)
        readonly property real size: Math.min(Theme.recordingDot, bar.baseH - Theme.edgeWidth * 2)

        width: size
        height: size
        // Split: in its place of the left pill; collapsed, in the cap of the
        // line.
        x: root.px(root.isSplit ? root.lerp(root.dX("rec") + (root.dW("rec") - size) / 2, bar.x + Math.min(leftPad, bar.baseH) / 2 - size / 2, root.cFade) : bar.x + Math.min(leftPad, bar.baseH) / 2 - size / 2)
        y: root.px(bar.y + (bar.baseH - size) / 2)
        opacity: on * root.restFade * root.osdOut
        scale: root.lerp(Motion.enterScale, 1, on)
        visible: opacity > 0

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: Theme.recording

            SequentialAnimation on opacity {
                running: recDot.visible && !Motion.reducedMotion
                loops: Animation.Infinite
                alwaysRunToEnd: true

                OpacityAnimator {
                    from: 1
                    to: Theme.recordingPulseMin
                    duration: Motion.recordingPulse
                    easing.type: Motion.pulseEasing
                }
                OpacityAnimator {
                    from: Theme.recordingPulseMin
                    to: 1
                    duration: Motion.recordingPulse
                    easing.type: Motion.pulseEasing
                }
            }
        }
    }

    // The tray menu, on top of everything: hangs from the icon, below the
    // pill, with submenus to the side. Always in the scene (closed is
    // opacity 0).
    TrayMenu {
        id: trayMenu

        anchors.fill: parent
        under: Math.round(bar.y + bar.baseH) + Theme.space.sm
        tracking: root.animating
        spammable: root.main
        tray: tray
        solid: root.gamerOn
    }

    // The menu of a window ("End task"), same: hangs from the workspace
    // icon, below the pill.
    WindowMenu {
        id: windowMenu

        anchors.fill: parent
        under: Math.round(bar.y + bar.baseH) + Theme.space.sm
        tracking: root.animating
        spammable: root.main
        solid: root.gamerOn
        spamSource: () => {
            const zone = workspaces.firstMenuZone();
            return zone ? { anchor: zone, entries: root.windowEntries(zone) } : null;
        }
        onKillRequested: address => Services.Windows.endTask(address)
    }
}
