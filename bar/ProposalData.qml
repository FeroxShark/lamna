import QtQuick
import qs.i18n
import qs.notifs
import qs.theme
import qs.services as Services

// Los datos que muestran las pastillas divididas (Propuesta): los reales de
// los servicios, o con `demo` unos de mentira fijos para sacar capturas
// siempre iguales (rain, 21°, auriculares y mouse, tres notificaciones).
// Con `demo` nada de esto toca el sistema: el volumen, el mute y la cafeína
// son locales.
//
//     PropuestaDatos { demo: true }
QtObject {
    id: root

    property bool demo: false

    // --- Clima ---------------------------------------------------------------
    readonly property bool climaListo: demo ? true : Services.Weather.ready
    readonly property int degrees: demo ? 21 : Services.Weather.degrees
    readonly property string symbol: demo ? "rainy" : Services.Weather.symbol
    readonly property string climaTexto: demo ? I18n.tr("Rain") : Services.Weather.text
    readonly property var hours: demo ? [
        { hour: "15:00", degrees: 21, symbol: "rainy", rain: 70 },
        { hour: "16:00", degrees: 20, symbol: "rainy", rain: 85 },
        { hour: "17:00", degrees: 19, symbol: "thunderstorm", rain: 60 },
        { hour: "18:00", degrees: 18, symbol: "cloud", rain: 30 },
        { hour: "19:00", degrees: 17, symbol: "partly_cloudy_day", rain: 10 },
        { hour: "20:00", degrees: 16, symbol: "clear_night", rain: 0 }
    ] : Services.Weather.hours

    // El tono del ícono de cada tiempo, con los colores del nivel del shell:
    // lo mojado en el azul, el sol en el cálido y el resto en el gris.
    function tinte(symbol: string): color {
        if (/rain|snow|thunder/.test(symbol))
            return Theme.levelLow;
        if (/sunny|partly_cloudy_day/.test(symbol))
            return Theme.levelHigh;
        if (/night/.test(symbol))
            return Theme.mix(Theme.levelLow, Theme.textMuted, 0.5);
        return Theme.textMuted;
    }

    // --- Baterías (auriculares y mouse) ----------------------------------------
    readonly property var baterias: demo ? [
        { name: "HyperX Cloud Flight S", kind: "headset", level: 0.82, charging: false, off: false, hours: 14 }, // i18n: no
        { name: "Logitech PRO X", kind: "mouse", level: 0.46, charging: false, off: false, hours: 30 } // i18n: no
    ] : Services.Batteries.devices.slice(0, 2)

    // --- Notificaciones ----------------------------------------------------------
    readonly property int sinLeer: demo ? 3 : Notifs.unread
    readonly property bool noMolestar: demo ? false : Notifs.quiet

    // --- Derecha -----------------------------------------------------------------
    property bool demoSubtitulos: true
    property bool demoCafeina: false
    property real demoVolumen: 0.62
    property bool demoMute: false
    readonly property bool subtitulos: demo ? demoSubtitulos : Services.Captions.on
    readonly property bool cafeina: demo ? demoCafeina : Services.Caffeine.active
    readonly property string cafeinaTexto: demo ? "47 min" : Services.Caffeine.label()
    readonly property real volumen: demo ? demoVolumen : Services.Audio.volume
    readonly property real volumenMax: demo ? 1.5 : Services.Audio.volumeMax
    readonly property bool mute: demo ? demoMute : Services.Audio.muted

    function setVolumen(v: real) {
        if (demo)
            demoVolumen = v;
        else
            Services.Audio.setVolume(v);
    }
    function alternarMute() {
        if (demo)
            demoMute = !demoMute;
        else
            Services.Audio.toggleMuted();
    }
    function alternarSubtitulos() {
        if (demo)
            demoSubtitulos = !demoSubtitulos;
        else
            Services.Captions.toggle();
    }
    function alternarCafeina() {
        if (demo)
            demoCafeina = !demoCafeina;
        else
            Services.Caffeine.toggle();
    }

    // --- Workspaces --------------------------------------------------------------
    readonly property var workspaces: demo ? [
        { id: 1, windows: [{ class: "firefox", address: "0x1" }, { class: "kitty", address: "0x2" }] },
        { id: 2, windows: [{ class: "steam", address: "0x3" }] },
        { id: 3, windows: [] },
        { id: 4, windows: [{ class: "spotify", address: "0x4" }] }
    ] : null
    readonly property int workspaceActivo: demo ? 1 : -1
}
