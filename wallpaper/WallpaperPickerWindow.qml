pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import qs.settings
import qs.i18n
import qs.motion
import qs.theme
import qs.ui

// The wallpaper picker's view on one monitor: a centered layer (namespace
// shell-fondos, with the ^shell-.*$ blur), mapped from startup, transparent and
// without input until WallpaperPicker opens here (WallpaperPicker.screenName).
// It enters with a fade plus scale 0.96 → 1 (`gentle`), leaves with
// `gentleExit`.
//
// The strip: a Repeater over WallpaperPicker.model, with all thumbnails
// instantiated (there are 25, light: the cache is already decoded), and a
// single `smooth` spring (`scroll`, in images) from which all the geometry
// comes: each thumbnail sizes, shifts and dims by its distance to the chosen
// one, so the large one transforms gradually as it travels, the gap between
// neighbours is kept at all times, and those reaching the edge fade out instead
// of being cut. Navigating is moving `to`: nothing gets queued.
//
// Keyboard (OnDemand only when open; focus comes from HyprlandFocusGrab):
// arrows, Home/End, Enter (to all), Shift+Enter (only here), Esc. Click outside
// closes with the same grab as the launcher; click on a thumbnail selects it,
// double click applies it to all. Wheel and touchpad navigate.
//
// Centered under the panel, a glass pill with the shuffle icon: the random
// wallpaper (Shuffle). Clicking unfolds it sideways into a row of chips 5m,
// 15m, 30m, 1h, 3h and Off; picking one changes the interval and folds it back.
// With shuffle on, the icon is filled and in the accent color. The window
// leaves room above and below so that the panel stays centered.
PanelWindow {
    id: win

    readonly property bool here: WallpaperPicker.screenName === screen.name
    readonly property bool on: WallpaperPicker.open && here
    readonly property real pad: Theme.space.md
    readonly property real captionH: Theme.space.xl

    // The shuffle pill: fixed height (the button plus its margin), circle width
    // folded and chip-row width unfolded.
    readonly property real pillPad: Theme.space.xs
    readonly property real pillH: Theme.hitTarget + pillPad * 2
    readonly property real pillOpenW: pillH + Shuffle.modes.length * (Theme.hitTarget + pillPad)
    readonly property real contentW: Math.max(panel.width, pillOpenW)
    readonly property real extraH: pillH + Theme.space.sm

    Spring {
        id: reveal
        objectName: "wallpapers." + win.screen.name
        token: win.on ? Motion.gentle : Motion.gentleExit
        to: win.on ? 1 : 0
        fade: true
    }
    // The strip position, in images: 0 = the first one centered.
    Spring {
        id: scroll
        objectName: "wallpapers.scroll"
        token: Motion.smooth
        to: WallpaperPicker.selected
    }
    // When opening here the strip is already on the chosen one: it does not come
    // scrolling from last time.
    Connections {
        target: WallpaperPicker

        function onOpenChanged() {
            if (WallpaperPicker.open && win.here)
                scroll.jump(WallpaperPicker.selected);
        }
    }

    // The shuffle pill, unfolded (1) or folded (0).
    Spring {
        id: pillOpen
        objectName: "wallpapers.shuffle"
        token: Motion.smooth
        to: pill.expanded ? 1 : 0
        fade: true
    }
    onOnChanged: {
        if (!on)
            pill.expanded = false;
    }

    Binding {
        target: WallpaperPicker
        property: "animating"
        value: reveal.running || scroll.running || pillOpen.running
        when: win.here
    }
    FrameAnimation {
        property real last: 0
        running: win.here && reveal.running
        onTriggered: {
            WallpaperPicker.maxStep = Math.max(WallpaperPicker.maxStep, Math.abs(reveal.value - last));
            last = reveal.value;
        }
    }

    color: "transparent"
    mask: Region {
        item: win.on ? panel : null

        Region {
            item: win.on ? pill : null
        }
    }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "shell-fondos"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: win.on ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    implicitWidth: contentW + Theme.shadowMargin * 2
    implicitHeight: panel.height + extraH * 2 + Theme.shadowMargin * 2 + Motion.enterOffset

    HyprlandFocusGrab {
        windows: [win]
        active: win.on
        onActiveChanged: console.log(`grab wallpapers ${win.screen.name}: ${active ? "active" : "inactive"}`) // i18n: no
        onCleared: {
            console.log(`grab wallpapers ${win.screen.name}: cleared (click outside or focus lost)`);
            if (win.on) {
                WallpaperPicker.outsideClicks += 1;
                WallpaperPicker.hide();
            }
        }
    }

    Surface {
        id: panel

        x: Theme.shadowMargin + (win.contentW - width) / 2
        y: Theme.shadowMargin + win.extraH + Motion.offsetAt(reveal.value)
        width: Math.min(WallpaperPicker.panelW, win.screen.width - Theme.space.xxl * 2)
        height: WallpaperPicker.bigH + win.pad * 2 + win.captionH
        opacity: Math.max(0, Math.min(1, reveal.value))
        scale: Motion.scaleAt(reveal.value)
        visible: opacity > 0
        enabled: win.on
        focus: true
        material: Theme.material.thick
        radius: Theme.radius.xl

        Keys.onPressed: event => {
            switch (event.key) {
            case Qt.Key_Right:
            case Qt.Key_Down:
            case Qt.Key_Tab:
                WallpaperPicker.next();
                break;
            case Qt.Key_Left:
            case Qt.Key_Up:
            case Qt.Key_Backtab:
                WallpaperPicker.prev();
                break;
            case Qt.Key_Home:
                WallpaperPicker.first();
                break;
            case Qt.Key_End:
                WallpaperPicker.last();
                break;
            case Qt.Key_Return:
            case Qt.Key_Enter:
                WallpaperPicker.apply((event.modifiers & Qt.ShiftModifier) !== 0);
                break;
            case Qt.Key_Escape:
                WallpaperPicker.hide();
                break;
            default:
                return;
            }
            event.accepted = true;
        }

        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => {
                if (event.pixelDelta.x !== 0 || event.pixelDelta.y !== 0)
                    WallpaperPicker.wheel((event.pixelDelta.y + event.pixelDelta.x) / WallpaperPicker.pitch);
                else
                    WallpaperPicker.wheel((event.angleDelta.y + event.angleDelta.x) / 120);
            }
        }

        Item {
            id: strip

            x: win.pad
            y: win.pad
            width: panel.width - win.pad * 2
            height: WallpaperPicker.bigH
            clip: true

            // How far a whole thumbnail reaches (in images from the center); beyond that it fades out within one image.
            readonly property real visibleHalf: (width / 2 - WallpaperPicker.bigW / 2) / WallpaperPicker.pitch
            readonly property real thumbRadius: Theme.innerRadius(panel.radius, win.pad)

            Repeater {
                model: WallpaperPicker.model

                delegate: Item {
                    id: thumb

                    required property int index
                    required property string path
                    required property string thumbPath
                    required property string name

                    // Distance to the chosen one (in images) and how chosen it is (1 in the center,
                    // 0 one image away).
                    readonly property real d: index - scroll.value
                    readonly property real near: Math.max(0, 1 - Math.abs(d))
                    readonly property real w: WallpaperPicker.thumbW + (WallpaperPicker.bigW - WallpaperPicker.thumbW) * near
                    readonly property real h: WallpaperPicker.thumbH + (WallpaperPicker.bigH - WallpaperPicker.thumbH) * near
                    readonly property real center: strip.width / 2 + d * WallpaperPicker.pitch + (WallpaperPicker.bigW - WallpaperPicker.thumbW) / 2 * Math.max(-1, Math.min(1, d))

                    x: center - w / 2
                    y: (strip.height - h) / 2
                    width: w
                    height: h
                    opacity: Math.max(0, Math.min(1, strip.visibleHalf - Math.abs(d)))
                    visible: opacity > 0

                    ClippingRectangle {
                        anchors.fill: parent
                        radius: strip.thumbRadius
                        color: Theme.track

                        Image {
                            id: image

                            anchors.fill: parent
                            // With a thumbnail, the cached one; without it, the original shrunk to the cache size.
                            source: thumb.thumbPath ? "file://" + thumb.thumbPath : (thumb.path ? "file://" + thumb.path : "")
                            sourceSize: Qt.size(WallpaperPicker.cacheW, WallpaperPicker.cacheH)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: true
                            smooth: true
                            mipmap: true
                            opacity: loadFade.value

                            Spring {
                                id: loadFade
                                token: Motion.snappy
                                to: image.status === Image.Ready ? 1 : 0
                                fade: true
                            }
                        }

                        Rectangle {
                            anchors.fill: parent
                            color: Theme.hoverTint
                            opacity: hoverFade.value
                        }
                    }

                    // The chosen one's ring follows the transformation.
                    Rectangle {
                        anchors.fill: parent
                        radius: strip.thumbRadius
                        color: "transparent"
                        border.color: Theme.accent
                        border.width: Theme.focusWidth
                        opacity: thumb.near
                    }

                    Spring {
                        id: hoverFade
                        token: hover.hovered ? Motion.snappy : Motion.hoverLeave
                        to: hover.hovered ? 1 : 0
                        fade: true
                    }
                    HoverHandler {
                        id: hover
                    }
                    TapHandler {
                        onTapped: WallpaperPicker.select(thumb.index)
                        onDoubleTapped: WallpaperPicker.apply(false)
                    }
                }
            }
        }

        // The chosen one's name and its place in the list, crossfading between two
        // texts: it never changes abruptly.
        Item {
            id: caption

            x: win.pad
            y: win.pad + strip.height
            width: strip.width
            height: win.captionH

            readonly property string text: WallpaperPicker.current ? `${WallpaperPicker.current.name}  ·  ${WallpaperPicker.selected + 1} / ${WallpaperPicker.count}` : (WallpaperPicker.scanning ? I18n.tr("Looking for wallpapers…") : I18n.tr("No wallpapers in {dir}", { dir: Wallpaper.wallpapersDir }))
            property bool flip: false
            onTextChanged: {
                if (flip)
                    capA.text = text;
                else
                    capB.text = text;
                flip = !flip;
            }

            component Caption: Text {
                id: cap

                anchors.centerIn: parent
                font: Theme.type.label
                color: Theme.textMuted
                renderType: Theme.textRenderType
                elide: Text.ElideMiddle
                width: Math.min(implicitWidth, parent.width)
                horizontalAlignment: Text.AlignHCenter
                opacity: fade.value
                property bool shown: false
                readonly property Spring fade: Spring {
                    token: Motion.snappy
                    to: cap.shown ? 1 : 0
                    fade: true
                }
            }
            Caption {
                id: capA
                shown: !caption.flip
            }
            Caption {
                id: capB
                shown: caption.flip
            }
            Component.onCompleted: {
                capA.text = text;
                flip = true;
            }
        }
    }

    // The random wallpaper: the pill centered under the panel. Folded it is a
    // circle with the icon; unfolded, a row of chips growing both ways. It has an
    // explicit size and clips (nothing relayouts per frame), and appears with the
    // same fade, scale and offset as the panel.
    Surface {
        id: pill

        property bool expanded: false

        x: panel.x + (panel.width - width) / 2
        y: panel.y + panel.height + Theme.space.sm
        width: win.pillH + (win.pillOpenW - win.pillH) * Math.max(0, Math.min(1, pillOpen.value))
        height: win.pillH
        opacity: panel.opacity
        scale: panel.scale
        visible: opacity > 0
        enabled: win.on
        material: Theme.material.thick
        radius: height / 2
        outline: Theme.outline
        sheen: Theme.sheen

        Item {
            anchors.fill: parent
            clip: true

            Pressable {
                id: shuffleButton

                objectName: "wallpapers.shuffle.button"
                x: win.pillPad
                y: win.pillPad
                width: Theme.hitTarget
                height: Theme.hitTarget
                radius: height / 2
                padding: 0
                onClicked: pill.expanded = !pill.expanded

                SymbolIcon {
                    anchors.centerIn: parent
                    name: "shuffle"
                    filled: Shuffle.active
                    color: Shuffle.active ? Theme.accent : Theme.text
                }
            }

            Repeater {
                model: Shuffle.modes

                delegate: Pressable {
                    id: chip

                    required property int index
                    required property string modelData
                    readonly property bool selected: Shuffle.mode === modelData

                    objectName: `wallpapers.shuffle.${modelData}`
                    x: win.pillH + index * (Theme.hitTarget + win.pillPad)
                    y: win.pillPad
                    width: Theme.hitTarget
                    height: Theme.hitTarget
                    radius: height / 2
                    padding: 0
                    opacity: Math.max(0, Math.min(1, pillOpen.value))
                    enabled: pill.expanded
                    onClicked: {
                        Shuffle.apply(modelData);
                        pill.expanded = false;
                    }

                    Spring {
                        id: sel
                        token: Motion.snappy
                        to: chip.selected ? 1 : 0
                        fade: true
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: chip.radius
                        color: Theme.tile
                    }
                    Rectangle {
                        anchors.fill: parent
                        radius: chip.radius
                        color: Theme.accent
                        opacity: sel.value
                    }
                    Text {
                        anchors.centerIn: parent
                        text: chip.modelData === "off" ? I18n.tr("Off") : chip.modelData
                        font: Theme.type.label
                        color: Theme.mix(Theme.text, Theme.accentText, sel.value)
                        renderType: Theme.textRenderType
                    }
                }
            }
        }
    }
}
