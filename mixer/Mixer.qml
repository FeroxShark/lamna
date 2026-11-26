pragma Singleton

import QtQuick
import Quickshell
import qs.theme

// Mixer state (audio-diseno.md §2 B). The view is MixerWindow, a normal window
// (class shell-mixer, title "Mixer") that stays open until Ferox closes it; the
// IPC is in MixerIpc.
//
//     Mixer.toggle() / show() / hide()
//
// v1 (decided by Ferox 2026-10-07): volume and mute per app (cap 150 %, amber
// range above 100 %, double click returns to 100 %), main output (volume and
// choosing the output) and microphone (volume, mute and choosing the input).
// No per-app routing, no combos, no DeepFilter, no VU. The data comes from
// services/Audio; there are no commands here.
Singleton {
    id: root

    property bool open: false
    // Instantiated app rows (fixed, recycled slots): more apps than this are
    // counted in a "+N" at the foot.
    readonly property int maxRows: 8
    readonly property int rowH: Theme.hitTarget + Theme.space.sm
    readonly property int panelW: Theme.space.xxl * 13

    // Set by the view: the window has keyboard focus.
    property bool focused: false

    // For `status`.
    property int opens: 0
    property int focuses: 0

    // show() with the window already open focuses it (MixerWindow) instead of
    // opening another. toggle() closes only if it was already focused.
    signal focusRequested

    function show() {
        if (open) {
            focuses += 1;
            focusRequested();
            return;
        }
        opens += 1;
        open = true;
    }
    function hide() {
        open = false;
    }
    function toggle() {
        if (open && focused)
            hide();
        else
            show();
    }

    function describe(): string {
        return `mixer=${open ? "on" : "off"} focused=${focused} opens=${opens} focuses=${focuses}`;
    }
}
