import QtQuick
import qs.i18n
import qs.notifs
import qs.theme
import qs.services as Services

// Los datos que muestran las pastillas divididas (Propuesta): los reales de
// los servicios, o con `demo` unos de mentira fijos para sacar capturas
// siempre iguales (lluvia, 21°, auriculares y mouse, tres notificaciones).
// Con `demo` nada de esto toca el sistema: el volumen, el mute y la cafeína
// son locales.
//
//     PropuestaDatos { demo: true }
QtObject {
    id: root

    property bool demo: false

    // --- Clima ---------------------------------------------------------------
    readonly property bool climaListo: demo ? true : Services.Clima.listo
    readonly property int grados: demo ? 21 : Services.Clima.grados
    readonly property string simbolo: demo ? "rainy" : Services.Clima.simbolo
    readonly property string climaTexto: demo ? I18n.tr("Rain") : Services.Clima.texto
    readonly property var horas: demo ? [
        { hora: "15:00", grados: 21, simbolo: "rainy", lluvia: 70 },
        { hora: "16:00", grados: 20, simbolo: "rainy", lluvia: 85 },
        { hora: "17:00", grados: 19, simbolo: "thunderstorm", lluvia: 60 },
        { hora: "18:00", grados: 18, simbolo: "cloud", lluvia: 30 },
        { hora: "19:00", grados: 17, simbolo: "partly_cloudy_day", lluvia: 10 },
        { hora: "20:00", grados: 16, simbolo: "clear_night", lluvia: 0 }
    ] : Services.Clima.horas

    // El tono del ícono de cada tiempo, con los colores del nivel del shell:
    // lo mojado en el azul, el sol en el cálido y el resto en el gris.
    function tinte(simbolo: string): color {
        if (/rain|snow|thunder/.test(simbolo))
            return Theme.levelLow;
        if (/sunny|partly_cloudy_day/.test(simbolo))
            return Theme.levelHigh;
        if (/night/.test(simbolo))
            return Theme.mix(Theme.levelLow, Theme.textMuted, 0.5);
        return Theme.textMuted;
    }

    // --- Baterías (auriculares y mouse) ----------------------------------------
    readonly property var baterias: demo ? [
        { name: "HyperX Cloud Flight S", kind: "headset", level: 0.82, charging: false, off: false, hours: 14 }, // i18n: no
        { name: "Logitech PRO X", kind: "mouse", level: 0.46, charging: false, off: false, hours: 30 } // i18n: no
    ] : Services.Bateria.devices.slice(0, 2)

    // --- Notificaciones ----------------------------------------------------------
    readonly property int sinLeer: demo ? 3 : Notifs.unread
    readonly property bool noMolestar: demo ? false : Notifs.quiet

    // --- Derecha -----------------------------------------------------------------
    property bool demoSubtitulos: true
    property bool demoCafeina: false
    property real demoVolumen: 0.62
    property bool demoMute: false
    readonly property bool subtitulos: demo ? demoSubtitulos : Services.Subtitulos.on
    readonly property bool cafeina: demo ? demoCafeina : Services.Cafeina.activa
    readonly property string cafeinaTexto: demo ? "47 min" : Services.Cafeina.etiqueta()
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
            Services.Subtitulos.toggle();
    }
    function alternarCafeina() {
        if (demo)
            demoCafeina = !demoCafeina;
        else
            Services.Cafeina.alternar();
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
