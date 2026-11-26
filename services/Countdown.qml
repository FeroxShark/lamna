pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Temporizador rápido (Ferox 2026-11-19). Se crea desde el popup del reloj
// (maquetas/Calendar) o por IPC; mientras corre, la pastilla muestra la
// cuenta regresiva junto a la fecha (maquetas/Clock). Al vencer avisa con
// una notificación y con el sonido `alarm-clock-elapsed` del tema de sonidos
// freedesktop del sistema (sin sintetizar nada).
//
// Uno solo a la vez: crear otro reemplaza al que corre. Vive en el shell:
// si el shell se recarga, se pierde.
//
//     Temporizador.activo      está corriendo
//     Temporizador.texto       lo que falta: "14:32", "1:02:10"
//     Temporizador.progreso    0..1 de lo ya transcurrido
//     Temporizador.start("15m")  "90s", "1h30m", "1:30" (min:seg), "15" (minutos)
//     Temporizador.stop()
//
//     ./run.sh ipc call timer start 15m | stop | status
Singleton {
    id: root

    readonly property string sonido: "/usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga"
    // El tope (un día): más que eso no es un temporizador rápido.
    readonly property int maxSec: 24 * 3600

    property bool active: false
    property real fin: 0
    property int totalSec: 0
    // Se reevalúa cada segundo mientras corre.
    property real _ahora: Date.now()
    readonly property int restanteSeg: active ? Math.max(0, Math.ceil((fin - _ahora) / 1000)) : 0
    readonly property real progress: active && totalSec > 0 ? Math.max(0, Math.min(1, 1 - (fin - _ahora) / (totalSec * 1000))) : 0
    readonly property string text: active ? format(restanteSeg) : ""
    // Cuánto duró el último que venció, para la notificación y el status.
    property string ultimo: ""

    function format(seg: int): string {
        const h = Math.floor(seg / 3600);
        const m = Math.floor(seg % 3600 / 60);
        const s = seg % 60;
        const ss = String(s).padStart(2, "0");
        return h > 0 ? `${h}:${String(m).padStart(2, "0")}:${ss}` : `${String(m).padStart(2, "0")}:${ss}`;
    }

    // "15m", "90s", "1h30m", "1h", "1:30" (minutos:segundos), "15" (minutos).
    // Devuelve los segundos, o 0 si no se entiende.
    function parse(txt: string): int {
        const t = String(txt).trim().toLowerCase().replace(",", ".");
        if (t === "")
            return 0;
        let m = t.match(/^(\d+):(\d{1,2})$/);
        if (m)
            return parseInt(m[1]) * 60 + parseInt(m[2]);
        m = t.match(/^(\d+(?:\.\d+)?)$/);
        if (m)
            return Math.round(parseFloat(m[1]) * 60);
        m = t.match(/^(?:(\d+(?:\.\d+)?)\s*h)?\s*(?:(\d+(?:\.\d+)?)\s*m(?:in)?)?\s*(?:(\d+(?:\.\d+)?)\s*s(?:eg)?)?$/);
        if (!m || (m[1] === undefined && m[2] === undefined && m[3] === undefined))
            return 0;
        return Math.round((parseFloat(m[1] ?? 0) * 3600) + (parseFloat(m[2] ?? 0) * 60) + parseFloat(m[3] ?? 0));
    }

    // Arranca (o reemplaza) con `seg` segundos. Devuelve si se pudo.
    function startSeconds(seg: int): bool {
        if (seg < 1 || seg > maxSec)
            return false;
        _ahora = Date.now();
        totalSec = seg;
        fin = _ahora + seg * 1000;
        active = true;
        return true;
    }
    function start(txt: string): bool {
        return startSeconds(parse(txt));
    }
    function stop() {
        active = false;
    }

    function _vencio() {
        active = false;
        ultimo = format(totalSec);
        const cuanto = totalSec >= 3600 ? `${Math.round(totalSec / 360) / 10} h` : totalSec >= 60 ? `${Math.round(totalSec / 6) / 10} min` : `${totalSec} s`;
        aviso.exec(["notify-send", "-a", "temporizador", "-u", "normal", "Temporizador", `Pasaron ${cuanto}.`]);
        // paplay (libpulse, ya es dependencia del shell); pw-play si no anda.
        suena.exec(["sh", "-c", `paplay "$1" || pw-play "$1"`, "sh", root.sonido]);
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.active
        onTriggered: {
            root._ahora = Date.now();
            if (root._ahora >= root.fin)
                root._vencio();
        }
    }
    Process {
        id: aviso
    }
    Process {
        id: suena
    }

    IpcHandler {
        id: mainIpc
        target: "timer"

        function start(duration: string): string {
            if (!root.start(duration))
                return `timer: can't parse "${duration}" (15m, 90s, 1h30m, 1:30; up to 24 h)`; // i18n: no
            return root.describe();
        }
        function stop(): string {
            root.stop();
            return root.describe();
        }
        function status(): string {
            return root.describe();
        }
    }
    // lang-check: legacy-start
    IpcHandler {
        target: "temporizador"

        function start(duracion: string): string { return mainIpc.start(duracion); }
        function stop(): string { return mainIpc.stop(); }
        function status(): string { return mainIpc.status(); }
    }
    // lang-check: legacy-end

    function describe(): string {
        return `timer=${active ? `${text} of ${format(totalSec)}` : "off"}${ultimo ? ` last=${ultimo}` : ""}`; // i18n: no
    }
}
