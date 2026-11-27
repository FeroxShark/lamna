pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.i18n
import qs.debug
import qs.colorpicker
import qs.services as Services

// The shell's Settings (Super+I, like Win+I). The view is SettingsWindow (one
// layer per monitor, mapped from startup, which opens on the focused one); the
// IPC is SettingsIpc.
//
//     SettingsPanel.toggle("")        opens on the focused monitor, or closes
//     SettingsPanel.go("colors")      switches section
//     SettingsPanel.pickAccent()      closes, picks the accent from the screen
//                                     (hyprpicker) and reopens
//
// Sections are in `sections` (`icon`: a Material Symbols name): a new one is an
// entry here and its view in SettingsWindow. What gets chosen is saved by the
// services (Services.Settings, Services.Autostart): the view runs no commands.
Singleton {
    id: root

    property bool open: false
    // Monitor where it is (or was) open; kept on close so the exit shows there.
    property string screenName: ""
    property string section: sections[0].id
    // The pill edited in Bar ("main" or "side"): one for all windows, so opening on
    // another monitor stays on the same one.
    property string barProfile: "main"

    readonly property var sections: [
        {
            id: "inicio",
            label: I18n.tr("Startup apps"),
            icon: "rocket_launch",
            detail: I18n.tr("What starts with the session. Changes apply from the next login.")
        },
        {
            id: "colores",
            label: I18n.tr("Colors"),
            icon: "palette",
            detail: I18n.tr("The shell's accent color, unless it comes from the wallpaper.")
        },
        {
            id: "barra",
            label: I18n.tr("Bar"),
            icon: "toolbar",
            detail: I18n.tr("What each pill shows, in what order and how it unfolds.")
        },
        {
            id: "behavior",
            label: I18n.tr("Behavior"),
            icon: "tune",
            detail: I18n.tr("What the shell does on its own: language, glances, alerts, notifications and locking.")
        },
        {
            id: "pantalla",
            label: I18n.tr("Display and power"),
            icon: "brightness_medium",
            detail: I18n.tr("When the screen turns off, the power profile and color.")
        },
        {
            id: "sistema",
            label: I18n.tr("System"),
            icon: "info",
            detail: I18n.tr("This computer, as the shell sees it. Read only.")
        }
    ]
    readonly property int sectionIndex: Math.max(0, sections.findIndex(s => s.id === section))
    readonly property var current: sections[sectionIndex]

    // For `status` and the checklist (Debug.spamTargets).
    readonly property string spamName: "configuracion"
    property int opens: 0
    property int outsideClicks: 0
    property int spamLeft: 0
    property real maxStep: 0
    property bool animating: false
    readonly property bool spamQuiet: !open && !animating
    property bool shown: false
    onShownChanged: {
        if (shown !== open) {
            if (shown)
                show("");
            else
                hide();
        }
    }
    onOpenChanged: shown = open

    // Waiting for the hyprpicker accent to reopen.
    property bool pickingAccent: false

    function focusedOutput(): string {
        return Hyprland.focusedMonitor?.name ?? (Quickshell.env("SHELL_MAIN_OUTPUT") || (Quickshell.screens[0]?.name ?? ""));
    }

    function show(screen: string) {
        if (open)
            return;
        screenName = screen || focusedOutput();
        // An error from last time doesn't stay hanging on return.
        Services.Autostart.lastError = "";
        opens += 1;
        open = true;
    }
    function hide() {
        open = false;
    }
    function toggle(screen: string) {
        if (open)
            hide();
        else
            show(screen);
    }
    function go(id: string): bool {
        // lang-check: legacy-start
        if (id === "comportamiento")
            id = "behavior";
        // lang-check: legacy-end
        if (!sections.some(s => s.id === id))
            return false;
        section = id;
        return true;
    }
    function step(delta: int) {
        const n = sections.length;
        section = sections[(sectionIndex + delta + n) % n].id;
    }

    // A text field that releases the keyboard (the wheel's code, with Enter or Esc)
    // gives it back to the window: ↑ ↓ and Esc work again.
    signal keysBack()
    // A test wheel (ipc `wheel`): delta px (positive = down) to the active section's list, through the same path as the wheel.
    signal wheelRequested(real delta)
    property real scrollObjetivo: -1

    function pickAccent() {
        if (ColorPicker.picking)
            return;
        pickingAccent = true;
        hide();
        if (!ColorPicker.pickQuiet())
            pickingAccent = false;
    }
    Connections {
        target: ColorPicker

        function onPicked(hex: string) {
            if (ColorPicker.quiet)
                Services.Settings.setAccent(hex);
        }
        function onPickingChanged() {
            if (ColorPicker.picking || !root.pickingAccent)
                return;
            root.pickingAccent = false;
            root.section = "colores";
            root.show(root.screenName);
        }
    }

    function spamTest(perSecond: real, seconds: real) {
        maxStep = 0;
        spamLeft = Math.round(perSecond * seconds);
        spammer.interval = Math.round(1000 / perSecond);
        spammer.restart();
    }

    function describe(): string {
        return `configuracion=${open ? "on" : "off"} monitor=${screenName || "-"} enfocado=${focusedOutput()} seccion=${section} perfil=${barProfile} animando=${animating} saltoMax=${maxStep.toFixed(4)} spam=${spamLeft} aperturas=${opens} clicksAfuera=${outsideClicks} eligiendoAcento=${pickingAccent}`;
    }

    property Timer spammer: Timer {
        repeat: true
        onTriggered: {
            root.toggle(root.screenName);
            root.spamLeft -= 1;
            if (root.spamLeft > 0)
                return;
            stop();
            root.hide();
        }
    }

    Component.onCompleted: Debug.register(root)
}
