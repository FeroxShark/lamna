import QtQuick
import qs.i18n
import qs.notifs
import qs.theme
import qs.services as Services

// The data shown by the split pills (Proposal): the real data of the
// services, or with `demo` fixed fake data to take screenshots that are
// always equal (rain, 21°, headset and mouse, three notifications). With
// `demo` none of this touches the system: volume, mute and caffeine are
// local.
//
//     ProposalData { demo: true }
QtObject {
    id: root

    property bool demo: false

    // --- Weather
    // -------------------------------------------------------------
    readonly property bool weatherReady: demo ? true : Services.Weather.ready
    readonly property int degrees: demo ? 21 : Services.Weather.degrees
    readonly property string symbol: demo ? "rainy" : Services.Weather.symbol
    readonly property string weatherText: demo ? I18n.tr("Rain") : Services.Weather.text
    readonly property var hours: demo ? [
        { hour: "15:00", degrees: 21, symbol: "rainy", rain: 70 },
        { hour: "16:00", degrees: 20, symbol: "rainy", rain: 85 },
        { hour: "17:00", degrees: 19, symbol: "thunderstorm", rain: 60 },
        { hour: "18:00", degrees: 18, symbol: "cloud", rain: 30 },
        { hour: "19:00", degrees: 17, symbol: "partly_cloudy_day", rain: 10 },
        { hour: "20:00", degrees: 16, symbol: "clear_night", rain: 0 }
    ] : Services.Weather.hours

    // The icon tint for each condition, with the shell level colors: wet
    // things in blue, sun in the warm one and the rest in gray.
    function tintOf(symbol: string): color {
        if (/rain|snow|thunder/.test(symbol))
            return Theme.levelLow;
        if (/sunny|partly_cloudy_day/.test(symbol))
            return Theme.levelHigh;
        if (/night/.test(symbol))
            return Theme.mix(Theme.levelLow, Theme.textMuted, 0.5);
        return Theme.textMuted;
    }

    // --- Batteries (headset and mouse)
    // -----------------------------------------
    readonly property var batteries: demo ? [
        { name: "HyperX Cloud Flight S", kind: "headset", level: 0.82, charging: false, off: false, hours: 14 }, // i18n: no
        { name: "Logitech PRO X", kind: "mouse", level: 0.46, charging: false, off: false, hours: 30 } // i18n: no
    ] : Services.Batteries.devices.slice(0, 2)

    // --- Notifications
    // -----------------------------------------------------------
    readonly property int unread: demo ? 3 : Notifs.unread
    readonly property bool quiet: demo ? false : Notifs.quiet

    // --- Right side
    // --------------------------------------------------------------
    property bool demoCaptions: true
    property bool demoCaffeine: false
    property real demoVolume: 0.62
    property bool demoMute: false
    readonly property bool captions: demo ? demoCaptions : Services.Captions.on
    readonly property bool caffeine: demo ? demoCaffeine : Services.Caffeine.active
    readonly property string caffeineText: demo ? "47 min" : Services.Caffeine.label()
    readonly property real volume: demo ? demoVolume : Services.Audio.volume
    readonly property real volumeMax: demo ? 1.5 : Services.Audio.volumeMax
    readonly property bool mute: demo ? demoMute : Services.Audio.muted

    function setVolume(v: real) {
        if (demo)
            demoVolume = v;
        else
            Services.Audio.setVolume(v);
    }
    function toggleMute() {
        if (demo)
            demoMute = !demoMute;
        else
            Services.Audio.toggleMuted();
    }
    function toggleCaptions() {
        if (demo)
            demoCaptions = !demoCaptions;
        else
            Services.Captions.toggle();
    }
    function toggleCaffeine() {
        if (demo)
            demoCaffeine = !demoCaffeine;
        else
            Services.Caffeine.toggle();
    }

    // --- Workspaces
    // --------------------------------------------------------------
    readonly property var workspaces: demo ? [
        { id: 1, windows: [{ class: "firefox", address: "0x1" }, { class: "kitty", address: "0x2" }] },
        { id: 2, windows: [{ class: "steam", address: "0x3" }] },
        { id: 3, windows: [] },
        { id: 4, windows: [{ class: "spotify", address: "0x4" }] }
    ] : null
    readonly property int activeWorkspace: demo ? 1 : -1
}
