pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.i18n

// El clima de ahora, para la pantalla de bloqueo (Ferox 2026-11-15: "clima
// sí"). Sale de Open-Meteo (gratis, sin cuenta ni clave) para el lugar de
// `SHELL_CLIMA` ("lat,lon", en ~/.config/shell/entorno); sin él no se pide
// nada y el clima no se muestra. Se pide con curl en otro proceso al
// arrancar y cada `cadaMin`; si falla, se reintenta a los `reintentoMin` y
// queda lo último que se supo mientras tenga menos de `vigenciaMin`.
//
//     Clima.listo        hay un dato vigente
//     Clima.degrees       la temperatura, redondeada
//     Clima.texto        "Nublado", "Lluvia leve"…
//     Clima.symbol      un nombre de Material Symbols ("cloud", "rainy"…)
//     Clima.horas        las próximas horas: [{hour: "14:00", grados, simbolo,
//                        lluvia (% de probabilidad)}], `horasN` como mucho
//                        (las del popup del reloj; vienen en el mismo pedido)
//     Clima.describe()
//
//     ./run.sh ipc call weather status | now
Singleton {
    id: root

    readonly property string _weatherEnv: Quickshell.env("SHELL_WEATHER") || Quickshell.env("SHELL_CLIMA") || "" // lang-check: no
    readonly property string place: _weatherEnv
    readonly property int everyMin: 30
    readonly property int retryMin: 5
    readonly property int validMin: 180

    property bool _has: false
    property real _at: 0
    property int degrees: 0
    property int weatherCode: -1
    property bool isDay: true
    property string error: ""
    readonly property int hourCount: 6
    property var hours: []
    // Se reevalúa con cada pedido (y con el reloj de afuera, si hace falta).
    property real _now: Date.now()
    readonly property bool ready: _has && _now - _at < validMin * 60000

    readonly property string text: _text(weatherCode)
    readonly property string symbol: _symbol(weatherCode, isDay)

    function _text(c: int): string {
        if (c === 0)
            return I18n.tr("Clear");
        if (c === 1)
            return I18n.tr("Mostly clear");
        if (c === 2)
            return I18n.tr("Partly cloudy");
        if (c === 3)
            return I18n.tr("Cloudy");
        if (c === 45 || c === 48)
            return I18n.tr("Fog");
        if (c >= 51 && c <= 57)
            return I18n.tr("Drizzle");
        if (c === 61 || c === 80)
            return I18n.tr("Light rain");
        if (c === 63 || c === 81)
            return I18n.tr("Rain");
        if (c === 65 || c === 82)
            return I18n.tr("Heavy rain");
        if (c === 66 || c === 67)
            return I18n.tr("Freezing rain");
        if (c >= 71 && c <= 77 || c === 85 || c === 86)
            return I18n.tr("Snow");
        if (c === 95)
            return I18n.tr("Thunderstorm");
        if (c === 96 || c === 99)
            return I18n.tr("Thunderstorm with hail");
        return "";
    }
    function _symbol(c: int, d: bool): string {
        if (c === 0 || c === 1)
            return d ? "sunny" : "clear_night";
        if (c === 2)
            return d ? "partly_cloudy_day" : "partly_cloudy_night";
        if (c === 45 || c === 48)
            return "foggy";
        if (c >= 51 && c <= 67 || c >= 80 && c <= 82)
            return "rainy";
        if (c >= 71 && c <= 77 || c === 85 || c === 86)
            return "weather_snowy";
        if (c >= 95)
            return "thunderstorm";
        return "cloud";
    }

    // Las horas que vienen: la primera es la de ahora (se saltea), con la hora
    // en "HH:00" tal como la manda Open-Meteo (ya en la zona del lugar).
    function _hours(h): var {
        const t = h?.time;
        if (!Array.isArray(t))
            return [];
        const r = [];
        for (let i = 1; i < t.length && r.length < hourCount; i++) {
            const cod = h.weather_code?.[i] ?? -1;
            r.push({
                hour: String(t[i]).slice(11, 16),
                degrees: Math.round(h.temperature_2m?.[i] ?? 0),
                symbol: _symbol(cod, (h.is_day?.[i] ?? 1) !== 0),
                rain: Math.round(h.precipitation_probability?.[i] ?? 0)
            });
        }
        return r;
    }

    function refresh() {
        if (proc.running || place === "")
            return;
        const ll = place.split(",");
        const url = `https://api.open-meteo.com/v1/forecast?latitude=${encodeURIComponent(ll[0])}&longitude=${encodeURIComponent(ll[1] ?? "")}&current=temperature_2m,weather_code,is_day&hourly=temperature_2m,weather_code,is_day,precipitation_probability&forecast_hours=${hourCount + 1}&timezone=auto`;
        proc.exec(["curl", "-sf", "--max-time", "15", url]);
    }

    Process {
        id: proc

        stdout: StdioCollector {
            id: out
        }
        onExited: code => {
            root._now = Date.now();
            let d = null;
            try {
                d = code === 0 ? JSON.parse(out.text) : null;
            } catch (e) {
                d = null;
            }
            const c = d?.current;
            if (!c || typeof c.temperature_2m !== "number") {
                root.error = code === 0 ? "unexpected response" : `curl exited with ${code}`;  // i18n: no
                nextFetch.interval = root.retryMin * 60000;
                nextFetch.restart();
                return;
            }
            root.error = "";
            root.degrees = Math.round(c.temperature_2m);
            root.weatherCode = typeof c.weather_code === "number" ? c.weather_code : -1;
            root.isDay = c.is_day !== 0;
            root.hours = root._hours(d.hourly);
            root._at = root._now;
            root._has = true;
            nextFetch.interval = root.everyMin * 60000;
            nextFetch.restart();
        }
    }
    Timer {
        id: nextFetch
        interval: root.everyMin * 60000
        onTriggered: root.refresh()
    }
    // Al arrancar, un rato después: que no compita con el inicio del shell.
    Timer {
        interval: 5000
        running: true
        onTriggered: root.refresh()
    }

    IpcHandler {
        id: mainIpc
        target: "weather"

        function status(): string {
            return root.describe();
        }
        // Lo pide de nuevo ahora (la respuesta llega en unos segundos).
        function now(): string {
            root.refresh();
            return root.describe();
        }
    }
    // lang-check: legacy-start
    IpcHandler {
        target: "clima"

        function status(): string { return mainIpc.status(); }
        function ya(): string { return mainIpc.now(); }
    }
    // lang-check: legacy-end

    function describe(): string {
        const age = _has ? Math.round((Date.now() - _at) / 60000) : -1;
        return `weather=${_has ? `${degrees}° ${text} (${symbol}, ${age} min ago)` : "no data"} place=${place || "not configured"}${error ? " error=" + error : ""} hours=${hours.length}`;  // i18n: no
    }
}
