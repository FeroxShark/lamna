pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.i18n
import qs.motion
import qs.theme
import qs.ui
import qs.bar
import qs.services as Services

// Settings on one monitor: a centered layer (namespace shell-configuracion,
// blurred glass via the ^shell-.*$ rule), mapped from startup, transparent and
// without input until SettingsPanel opens here (SettingsPanel.screenName). It
// is a layer and not a normal window: the shell has a single app id
// (shell-mixer, the mixer's) and a second toplevel would fall under its rules.
//
// Enters from the center with `smooth` (Motion.enterScale scale + fade +
// Motion.enterOffset upwards) and leaves with `smoothExit`, no bounce.
// Interrupted halfway, the spring continues from where it is.
//
// On the left the sections (SettingsPanel.sections), with a selection that
// travels with `snappy`; on the right the chosen one. All sections are
// instantiated from startup and crossfade with `snappy`: switching section
// creates nothing.
//
// Keyboard (OnDemand only while open; focus comes from the HyprlandFocusGrab):
// Esc closes, up and down arrows (or Ctrl+Tab) switch section, Tab walks the
// controls. Click outside closes.
PanelWindow {
    id: win

    readonly property bool here: SettingsPanel.screenName === screen.name
    readonly property bool on: SettingsPanel.open && here

    readonly property int pad: Theme.space.lg
    readonly property int panelW: Theme.space.xxl * 26
    readonly property int panelH: Theme.space.xxl * 19
    readonly property int sideW: Theme.space.xxl * 7
    readonly property int navH: Theme.hitTarget + Theme.space.md
    readonly property int navGap: Theme.space.xs
    readonly property real navRadius: Theme.innerRadius(Theme.radius.xl, win.pad)
    readonly property string user: Services.System.info.host?.user || Quickshell.env("USER") || ""

    Spring {
        id: reveal
        objectName: "settings.reveal"
        token: win.on ? Motion.smooth : Motion.smoothExit
        to: win.on ? 1 : 0
        // Once open, what starts with the session and the computer's info sheet are
        // reread (in another process): no work during the entrance.
        onSettled: {
            if (win.on) {
                Services.Autostart.refresh();
                Services.System.refresh();
            }
        }
    }
    readonly property real shown: Math.max(0, Math.min(1, reveal.value))
    onOnChanged: {
        if (on)
            keys.forceActiveFocus();
    }
    Connections {
        target: SettingsPanel

        function onKeysBack() {
            keys.forceActiveFocus();
        }
    }

    // The left selection, in pixels.
    Spring {
        id: navY
        token: Motion.snappy
        to: SettingsPanel.sectionIndex * (win.navH + win.navGap)
    }

    Binding {
        target: SettingsPanel
        property: "animating"
        value: reveal.running || navY.running
        when: win.here
    }
    FrameAnimation {
        property real last: 0
        running: win.here && reveal.running
        onTriggered: {
            SettingsPanel.maxStep = Math.max(SettingsPanel.maxStep, Math.abs(reveal.value - last));
            last = reveal.value;
        }
    }

    color: "transparent"
    mask: Region {
        item: win.on ? panel : null
    }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "shell-configuracion"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: win.on ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    implicitWidth: panel.width + Theme.shadowMargin * 2
    implicitHeight: panel.height + Theme.shadowMargin * 2 + Motion.enterOffset

    HyprlandFocusGrab {
        windows: [win]
        active: win.on
        onCleared: {
            if (win.on) {
                SettingsPanel.outsideClicks += 1;
                SettingsPanel.hide();
            }
        }
    }

    Surface {
        id: panel

        x: Theme.shadowMargin
        y: Theme.shadowMargin + Motion.offsetAt(win.shown)
        width: Math.min(win.panelW, win.screen.width - Theme.space.xxl * 2)
        height: Math.min(win.panelH, win.screen.height - Theme.space.xxl * 2)
        opacity: win.shown
        scale: Motion.scaleAt(win.shown)
        visible: opacity > 0
        enabled: win.on
        material: Theme.material.thick
        radius: Theme.radius.xl

        Item {
            id: keys

            focus: true
            Keys.onPressed: event => {
                switch (event.key) {
                case Qt.Key_Escape:
                    SettingsPanel.hide();
                    break;
                case Qt.Key_Up:
                    SettingsPanel.step(-1);
                    break;
                case Qt.Key_Down:
                    SettingsPanel.step(1);
                    break;
                case Qt.Key_Tab:
                    if (!(event.modifiers & Qt.ControlModifier))
                        return;
                    SettingsPanel.step(1);
                    break;
                case Qt.Key_Backtab:
                    if (!(event.modifiers & Qt.ControlModifier))
                        return;
                    SettingsPanel.step(-1);
                    break;
                default:
                    return;
                }
                event.accepted = true;
            }
        }

        // --- Sections -----------------------------------------------------

        Item {
            id: side

            x: win.pad
            y: win.pad
            width: win.sideW
            height: parent.height - win.pad * 2

            // Who: the initial in an accent circle, the user and the computer
            // (Services.System).
            Row {
                id: who

                x: Theme.space.sm
                spacing: Theme.space.md

                Rectangle {
                    width: Theme.hitTarget + Theme.space.sm
                    height: width
                    radius: width / 2
                    color: Theme.accent

                    Text {
                        anchors.centerIn: parent
                        text: win.user.charAt(0).toUpperCase()
                        font: Theme.type.title
                        color: Theme.accentText
                        renderType: Theme.textRenderType
                    }
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Theme.space.xs / 2

                    Text {
                        text: win.user.charAt(0).toUpperCase() + win.user.slice(1)
                        font: Theme.type.body
                        color: Theme.text
                        renderType: Theme.textRenderType
                    }
                    Text {
                        text: Services.System.info.host?.name ?? I18n.tr("Settings")
                        font: Theme.type.caption
                        color: Theme.textMuted
                        renderType: Theme.textRenderType
                    }
                }
            }

            Item {
                id: nav

                y: who.height + Theme.space.xl
                width: parent.width
                height: SettingsPanel.sections.length * (win.navH + win.navGap)

                // The selection: the translucent accent and a full line on the left, which
                // travel together with `snappy`.
                Item {
                    y: navY.running ? navY.value : Math.round(navY.value)
                    width: parent.width
                    height: win.navH

                    Rectangle {
                        anchors.fill: parent
                        radius: win.navRadius
                        color: Theme.activeFill
                    }
                    Rectangle {
                        x: Theme.space.xs
                        anchors.verticalCenter: parent.verticalCenter
                        width: Theme.space.xs - 1
                        height: Theme.space.lg
                        radius: width / 2
                        color: Theme.accent
                    }
                }

                Repeater {
                    model: SettingsPanel.sections

                    Pressable {
                        id: item

                        required property var modelData
                        required property int index
                        readonly property bool active: SettingsPanel.section === modelData.id

                        objectName: `settings.${modelData.id}`
                        y: index * (win.navH + win.navGap)
                        width: nav.width
                        height: win.navH
                        radius: win.navRadius
                        padding: 0
                        onClicked: SettingsPanel.go(item.modelData.id)

                        Row {
                            x: Theme.space.lg
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: Theme.space.md

                            SymbolIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: item.modelData.icon
                                filled: item.active
                                color: item.active ? Theme.accent : Theme.textMuted
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: item.modelData.label
                                font: Theme.type.body
                                color: item.active ? Theme.text : Theme.textMuted
                                renderType: Theme.textRenderType
                            }
                        }
                    }
                }
            }

            // The footer: shortcuts and "About" (the attribution LICENSE asks for, in two
            // lines because the column is narrow).
            Column {
                x: Theme.space.sm
                width: parent.width - x
                anchors.bottom: parent.bottom
                spacing: Theme.space.sm

                Text {
                    text: I18n.tr("↑ ↓ sections · Esc closes")
                    font: Theme.type.caption
                    color: Theme.textDisabled
                    renderType: Theme.textRenderType
                }
                Text {
                    width: parent.width
                    text: "Lamna · by Ferox (FeroxShark)\nGPL-3.0-or-later" // i18n: no
                    wrapMode: Text.WordWrap
                    font: Theme.type.caption
                    color: Theme.textDisabled
                    renderType: Theme.textRenderType
                }
            }
        }

        // Between the sidebar and the section.
        Rectangle {
            x: side.x + side.width + win.pad
            y: win.pad
            width: 1
            height: parent.height - win.pad * 2
            color: Theme.divider
        }

        // --- The chosen section -------------------------------------------

        Item {
            id: content

            x: side.x + side.width + win.pad * 2
            y: win.pad
            width: parent.width - x - win.pad * 2
            height: parent.height - win.pad * 2

            Item {
                id: body

                anchors.fill: parent

                SectionPage {
                    section: "startup"

                    StartupSection {
                        anchors.fill: parent
                    }
                }
                SectionPage {
                    section: "colors"

                    ColorsSection {
                        anchors.fill: parent
                    }
                }
                SectionPage {
                    section: "bar"

                    BarSection {
                        anchors.fill: parent
                    }
                }
                SectionPage {
                    section: "behavior"

                    BehaviorSection {
                        anchors.fill: parent
                    }
                }
                SectionPage {
                    section: "display"

                    DisplaySection {
                        anchors.fill: parent
                    }
                }
                SectionPage {
                    section: "system"

                    SystemSection {
                        anchors.fill: parent
                    }
                }
            }
        }
    }

    // A section with its title: always instantiated, crossfades with `snappy` (the
    // title too: nothing changes abruptly).
    component SectionPage: Item {
        id: page

        property string section
        readonly property var info: SettingsPanel.sections.find(s => s.id === section) ?? null
        readonly property bool active: SettingsPanel.section === section
        default property alias body: slot.data
        // The section, if it is a scrolling list (all but those that fit whole): the
        // wheel is handled by SmoothScroll, below.
        readonly property Flickable flick: {
            const c = slot.children[0] ?? null;
            return c && c.flickableDirection !== undefined ? c : null;
        }

        anchors.fill: parent
        opacity: fade.value
        visible: opacity > 0
        enabled: active

        Spring {
            id: fade
            token: page.active ? Motion.snappy : Motion.snappyExit
            to: page.active ? 1 : 0
            fade: true
        }

        // The header: the section's symbol in an accent tile, the title and what is
        // here.
        Rectangle {
            id: badge

            width: Theme.hitTarget + Theme.space.md
            height: width
            radius: Theme.radius.md
            color: Theme.activeFill

            SymbolIcon {
                anchors.centerIn: parent
                name: page.info?.icon ?? ""
                size: Theme.space.xl
                filled: true
                color: Theme.accent
            }
        }
        Column {
            anchors.left: badge.right
            anchors.leftMargin: Theme.space.md
            anchors.right: parent.right
            anchors.verticalCenter: badge.verticalCenter
            spacing: Theme.space.xs / 2

            Text {
                text: page.info?.label ?? ""
                font: Theme.type.title
                color: Theme.text
                renderType: Theme.textRenderType
            }
            Text {
                width: parent.width
                text: page.info?.detail ?? ""
                font: Theme.type.caption
                color: Theme.textMuted
                renderType: Theme.textRenderType
                elide: Text.ElideRight
            }
        }
        Item {
            id: slot

            y: badge.height + Theme.space.xl
            width: parent.width
            height: parent.height - y
        }

        // The wheel on the whole page (header included): ui/SmoothScroll, with inertia,
        // fading edges, no bar and the keyboard through the same target. The Flickable
        // lets it pass (not `interactive`: it can't be dragged with the mouse).
        Binding {
            target: page.flick
            property: "interactive"
            value: false
            when: page.flick !== null
        }
        SmoothScroll {
            id: smoothScroll

            anchors.fill: parent
            flickable: page.flick
        }
        Connections {
            target: SettingsPanel

            function onWheelRequested(delta) {
                if (page.active)
                    smoothScroll.scrollTo((smoothScroll.animating ? smoothScroll.target : (page.flick?.contentY ?? 0)) + delta);
            }
        }
    }
}
