import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.motion
import qs.theme
import qs.ui as Ui
import qs.services as Services

// Window of a mockup of the always visible element (CLAUDE.md §6, Phase 3).
// The three variants inherit from here: the window, the area that receives
// the mouse, the volume wheel and the two springs (reveal and presence).
//
// The three are instantiated and mapped from startup. The one not chosen is
// transparent, with an empty input mask and no exclusive zone: switching
// variant and revealing are only springs, nothing is created on hover.
//
// The variant puts its content as children and defines `restZone` and
// `openZone`: the rectangle (in window coordinates) that receives the mouse
// at rest and revealed. The rest zone has to reach the screen edge, so
// throwing the mouse against the edge also reveals.
PanelWindow {
    id: root

    required property FakeData fake
    // It is the chosen variant.
    property bool shown: false
    // Revealed even without the mouse: to test by IPC.
    property bool pinned: false
    // Revealed as with the mouse over it, without a mouse: Super held
    // (Bar.peeking). It is the same state as hover, not a separate
    // one.
    property bool peeked: false
    // Reserves the strip of the element at rest so windows do not cover it.
    property bool reserve: true
    // The same, but said by the variant: false = this element does not
    // reserve even if `reserve` is on (the floating pill of Bar).
    property bool reservable: true
    // Discount Hyprland's gaps_out from the reservation (see
    // `reservation`). false = reserve exactly edgeGap + height + windowGap
    // (the notch).
    property bool subtractGaps: true
    // false = not revealed by the mouse: stays at rest (the side
    // monitors of A).
    property bool expands: true
    // Screen edge where it lives: Qt.TopEdge or Qt.BottomEdge.
    property int edge: Qt.TopEdge
    // What the element takes at rest and revealed, measured from its edge
    // of the window (from edgeGap inwards).
    property real restExtent: 0
    property real openExtent: restExtent
    property rect restZone
    property rect openZone
    // Something else took the element (the launcher grew out of the pill):
    // not revealed by the mouse, the input zone is `heldZone` and the window
    // asks for the keyboard on demand (OnDemand; the focus is given by the
    // variant's HyprlandFocusGrab). It goes back to None on release, so
    // closed it steals no focus.
    //
    // It is not Exclusive on purpose: Hyprland 0.56 treats an exclusive
    // layer as if it were under the pointer across the whole screen
    // (InputManager mouseMoveUnified, "forced above all": if the cursor is
    // not over its input region, foundSurface becomes the layer anyway), so
    // a focus grab never sees an "outside" click and does not clear.
    // Besides, switching to Exclusive clears any existing grab
    // (LayerSurface, "if now exclusive and not previously":
    // setGrab(nullptr)).
    property bool held: false
    property rect heldZone
    // The element is collapsed (the floating pill, when a window crosses it):
    // not revealed by the mouse until it enters `collapsedZone`, which is
    // small so as not to cover clicks along the rest of the edge.
    property bool collapsed: false
    property rect collapsedZone
    // A popup born from the revealed pill is open (the output picker): it
    // stays revealed even if the mouse goes to the popup, the input zone is
    // the pill (`openZone`) plus `pickZone` (the popup rect, alone) and the
    // window asks for the keyboard on demand, as with `held`. They are two
    // rectangles, not their bounding box: the transparent area between the
    // popup and the rest of the pill does not belong to this window, so a
    // click there falls on whatever is below and the HyprlandFocusGrab sees
    // it as "click outside" (Ferox, 2026-10-07). A click on the pill itself
    // outside the popup, on something that does not take it (the clock, the
    // glass), comes out through `pressedOutsidePick`: the variant closes the
    // popup.
    property bool picking: false
    property rect pickZone
    // More popup rectangles (up to three, loose: the tray menu submenus),
    // which count the same as `pickZone`.
    property var pickExtra: []
    // A popup that opens just with the mouse over it (the volume slider):
    // adds its rect to the mask while `hoverZoneOn`, without asking for
    // keyboard or grab (it is not `picking`).
    property bool hoverZoneOn: false
    property rect hoverZone

    // Caffeine mode (Services.Caffeine): besides holding back the shell's
    // screen off and lock, a Wayland idle inhibitor (this window is always
    // mapped) for external things that respect it, like hypridle.
    IdleInhibitor {
        enabled: root.shown && Services.Caffeine.active
        window: root
    }
    signal pressedOutsidePick()
    // The mouse left the pill and the popup Motion.lingerMs ago (the grace
    // to cross the gap between the two): the variant closes it. Only counts
    // if the mouse was inside since it opened (opened by IPC with the mouse
    // elsewhere, it does not close by itself). The position is checked and
    // not only `hovered`: with the HyprlandFocusGrab active the window has
    // the pointer focus and `hovered` can stay true with the cursor far away
    // (see Tray in BarA).
    signal pickLeft()
    readonly property bool pointerInPick: picking && hover.hovered && (inRect(hover.point.position, openZone) || inPick(hover.point.position))
    property bool _pickArmed: false
    onPickingChanged: _pickArmed = picking && pointerInPick
    onPointerInPickChanged: {
        if (pointerInPick)
            _pickArmed = true;
    }
    // Springs of the variant that also count as animation (to snap to
    // pixels only when everything is still).
    property bool extraAnimating: false

    // The mouse is in the zone, or left less than Motion.lingerMs ago.
    property bool linger: false
    // The reveal also waits for the linger (the variant asks for it when, as
    // the mouse leaves, it is also going to collapse: the covered floating
    // pill). So closing and collapsing start on the same tick and are a
    // single motion, like the opening, and not "shrinks and then goes in" in
    // two phases (Ferox, 2026-10-07). If it is not going to collapse, it
    // closes as soon as the mouse leaves, as usual.
    property bool lingers: false
    // Mouse over reveals it (Settings.hoverReveal: the variant turns it
    // off on the main one). Off, only Super, a popup or a pin.
    property bool hoverReveals: true
    readonly property bool revealed: shown && expands && !held && ((hoverReveals && (hover.hovered || (lingers && linger))) || pinned || picking || peeked)
    // 0 = rest, 1 = revealed. It may overshoot 1 a bit because of the bounce.
    readonly property real progress: reveal.value
    // The same progress for opacities and colors. With reducedMotion what
    // moves jumps and this does a short fade.
    readonly property real fadeProgress: Math.max(0, Math.min(1, Motion.reducedMotion ? revealFade.value : progress))
    // Revealed things that are not glass (controls) appear once the glass
    // has made room for them: the square of the progress is slow to start.
    readonly property real contentFade: fadeProgress * fadeProgress
    // 0 = variant not chosen, 1 = visible.
    readonly property real presence: presenceSpring.value
    readonly property bool animating: reveal.running || revealFade.running || presenceSpring.running || extraAnimating
    // Times the real mouse entered the zone: if it stays 0, input is not
    // arriving.
    property int hovers: 0
    // The mouse is in the zone.
    readonly property alias hovered: hover.hovered

    readonly property bool top: edge === Qt.TopEdge
    // Gap between the element and the screen edge. Small: every pixel the
    // element does not use is gained by windows in height. The variant may
    // change it (the notch uses Theme.notchGap).
    property int edgeGap: Theme.space.xs
    // Gap between the element and the windows: the same as with the edge,
    // so the element is centered in its strip (Ferox, 2026-10-06).
    property int windowGap: edgeGap
    // How much the revealed zone stretches around the glass, so that leaving
    // by a hair does not close it.
    readonly property int slack: Theme.space.lg

    default property alias content: stage.data

    // y of something of height `h` that is `d` away from the edge.
    function fromEdge(d: real, h: real): real {
        return top ? d : height - d - h;
    }
    // Zone of width `w` centered, going from the screen edge to `depth`
    // inwards.
    function edgeRect(w: real, depth: real): rect {
        return edgeRectAt((width - w) / 2, w, depth);
    }
    // The same zone, with the left edge at `x` (for one that is not
    // centered: the pill that reveals to one side only).
    function edgeRectAt(x: real, w: real, depth: real): rect {
        return Qt.rect(Math.round(x), top ? 0 : height - depth, Math.round(w), Math.ceil(depth));
    }
    function inRect(p: point, r: rect): bool {
        return p.x >= r.x && p.x < r.x + r.width && p.y >= r.y && p.y < r.y + r.height;
    }
    // Inside the popup: `pickZone` or any of `pickExtra`.
    function inPick(p: point): bool {
        if (inRect(p, pickZone))
            return true;
        for (let i = 0; i < pickExtra.length; i++) {
            if (inRect(p, pickExtra[i]))
                return true;
        }
        return false;
    }
    function lerp(a: real, b: real, t: real): real {
        return a + (b - a) * t;
    }
    function mix(a: color, b: color, t: real): color {
        const k = Math.max(0, Math.min(1, t));
        return Qt.rgba(lerp(a.r, b.r, k), lerp(a.g, b.g, k), lerp(a.b, b.b, k), lerp(a.a, b.a, k));
    }
    // For captures (`ipc call bar capture PATH`): what the window draws,
    // with a transparent background.
    function capture(path: string) {
        stage.grabToImage(r => r.saveToFile(path));
    }
    // Pixel aligned only when still (SMOOTHNESS §5).
    function px(v: real): real {
        return animating ? v : Math.round(v);
    }

    // Hyprland adds its gaps_out to what is reserved, so they are
    // discounted. If gaps_out is already bigger than edgeGap + height +
    // windowGap, the exclusive zone cannot be negative: it stays 0 and the
    // gap below is decided by Hyprland (comes out bigger than windowGap).
    readonly property int reservation: Math.max(0, Math.ceil(edgeGap + restExtent + windowGap - (subtractGaps ? HyprlandGaps.at(edge) : 0)))

    color: "transparent"
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: !shown || !reserve ? 0 : reservable && (HyprlandGaps.ready || !subtractGaps) ? reservation : 0
    mask: Region {
        item: root.shown ? zone : null
        regions: [
            Region {
                item: root.shown && root.picking ? pickItem : null
            },
            Region {
                item: root.shown && root.picking && root.pickExtra.length > 0 ? pickExtra0 : null
            },
            Region {
                item: root.shown && root.picking && root.pickExtra.length > 1 ? pickExtra1 : null
            },
            Region {
                item: root.shown && root.picking && root.pickExtra.length > 2 ? pickExtra2 : null
            },
            Region {
                item: root.shown && root.hoverZoneOn ? hoverItem : null
            }
        ]
    }
    WlrLayershell.namespace: "shell-maqueta"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: held || picking ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    anchors.top: top
    anchors.bottom: !top

    Spring {
        id: reveal
        token: root.revealed ? Motion.smooth : Motion.smoothExit
        to: root.revealed ? 1 : 0
    }
    Spring {
        id: revealFade
        token: reveal.token
        to: reveal.to
        fade: true
    }
    Spring {
        id: presenceSpring
        token: root.shown ? Motion.gentle : Motion.gentleExit
        to: root.shown ? 1 : 0
        fade: true
    }

    Item {
        id: body

        anchors.fill: parent

        // The mask lets the mouse in only in the zone, so this is "the
        // mouse is in the zone". The zone grows as soon as it reveals and
        // shrinks as soon as it closes: it does not depend on how the
        // animation goes.
        HoverHandler {
            id: hover
            onHoveredChanged: {
                if (hovered) {
                    root.hovers += 1;
                    lingerTimer.stop();
                    root.linger = true;
                } else {
                    lingerTimer.restart();
                }
            }
        }
        Timer {
            id: lingerTimer
            interval: Motion.lingerMs
            onTriggered: root.linger = false
        }
        // The signature gesture: the wheel over the shell moves the volume
        // (turned off in Settings, Settings.wheelVolume). One step per notch
        // even if it arrives in little pieces (ui/WheelNotches).
        WheelHandler {
            enabled: !root.held && Services.Settings.wheelVolume
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => {
                const steps = volumeNotches.feed(event.angleDelta.y);
                if (steps !== 0)
                    Services.Audio.nudgeVolume(steps);
            }
        }
        Ui.WheelNotches {
            id: volumeNotches
        }

        Item {
            id: zone

            readonly property rect r: root.held ? root.heldZone : root.revealed ? root.openZone : root.collapsed ? root.collapsedZone : root.restZone

            x: r.x
            y: r.y
            width: r.width
            height: r.height
        }
        // The open popup, added to the mask while `picking`.
        Item {
            id: pickItem

            x: root.pickZone.x
            y: root.pickZone.y
            width: root.pickZone.width
            height: root.pickZone.height
        }
        Item {
            id: hoverItem

            x: root.hoverZone.x
            y: root.hoverZone.y
            width: root.hoverZone.width
            height: root.hoverZone.height
        }
        PickRect {
            id: pickExtra0
            index: 0
        }
        PickRect {
            id: pickExtra1
            index: 1
        }
        PickRect {
            id: pickExtra2
            index: 2
        }
        // Below all content: a press no control took (clock, glass) with
        // the popup open. Inside the popup it does not count.
        MouseArea {
            anchors.fill: parent
            enabled: root.picking
            acceptedButtons: Qt.AllButtons
            onPressed: mouse => {
                if (root.inPick(Qt.point(mouse.x, mouse.y))) {
                    mouse.accepted = false;
                    return;
                }
                root.pressedOutsidePick();
            }
        }
        Timer {
            interval: Motion.lingerMs
            running: root.picking && root._pickArmed && !root.pointerInPick && !root.pinned
            onTriggered: root.pickLeft()
        }

        // When chosen it enters from its edge; when left it returns to it.
        Item {
            id: stage

            anchors.fill: parent
            opacity: Math.max(0, Math.min(1, root.presence))

            transform: Translate {
                y: (root.top ? -1 : 1) * Motion.offsetAt(root.presence)
            }
        }
    }

    // One of `pickExtra`, for the mask.
    component PickRect: Item {
        property int index
        readonly property rect r: root.pickExtra[index] ?? Qt.rect(0, 0, 0, 0)

        x: r.x
        y: r.y
        width: r.width
        height: r.height
    }
}
