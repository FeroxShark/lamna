pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.i18n

// The current weather, for the lock screen (Ferox 2026-11-15: "weather
// yes"). It comes from Open-Meteo (free, no account or key) for the place in
// `SHELL_WEATHER` ("lat,lon", in ~/.config/shell/env); without it nothing is
// requested and the weather is not shown. It is fetched with curl in another
// process at startup and every `everyMin`; if it fails, it retries after
// `retryMin` and the last known value stays while it is younger than
// `validMin`.
//
//     Weather.ready      there is current data
//     Weather.degrees    the temperature, rounded
//     Weather.text       "Cloudy", "Light rain"…
//     Weather.symbol     a Material Symbols name ("cloud", "rainy"…)
//     Weather.hours      the next hours: [{hour: "14:00", degrees, symbol,
//                        rain (% probability)}], `hourCount` at most (for the
//                        clock popup; they come in the same request)
//     Weather.describe()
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
    // Re-evaluated on every request (and with the outside clock, if needed).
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

    // The coming hours: the first is the current one (skipped), with the time as
    // "HH:00" just as Open-Meteo sends it (already in the place's zone).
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
    // At startup, a while later: so it does not compete with the shell's start.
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
        // Requests it again now (the answer arrives in a few seconds).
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
