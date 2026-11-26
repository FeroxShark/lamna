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
//     ./run.sh ipc call temporizador start 15m | stop | status
Singleton {
    id: root

    readonly property string sonido: "/usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga"
    // El tope (un día): más que eso no es un temporizador rápido.
    readonly property int maxSeg: 24 * 3600

    property bool activo: false
    property real fin: 0
    property int totalSeg: 0
    // Se reevalúa cada segundo mientras corre.
    property real _ahora: Date.now()
    readonly property int restanteSeg: activo ? Math.max(0, Math.ceil((fin - _ahora) / 1000)) : 0
    readonly property real progreso: activo && totalSeg > 0 ? Math.max(0, Math.min(1, 1 - (fin - _ahora) / (totalSeg * 1000))) : 0
    readonly property string texto: activo ? formato(restanteSeg) : ""
    // Cuánto duró el último que venció, para la notificación y el status.
    property string ultimo: ""

    function formato(seg: int): string {
        const h = Math.floor(seg / 3600);
        const m = Math.floor(seg % 3600 / 60);
        const s = seg % 60;
        const ss = String(s).padStart(2, "0");
        return h > 0 ? `${h}:${String(m).padStart(2, "0")}:${ss}` : `${String(m).padStart(2, "0")}:${ss}`;
    }

    // "15m", "90s", "1h30m", "1h", "1:30" (minutos:segundos), "15" (minutos).
    // Devuelve los segundos, o 0 si no se entiende.
    function parsear(txt: string): int {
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
    function iniciar(seg: int): bool {
        if (seg < 1 || seg > maxSeg)
            return false;
        _ahora = Date.now();
        totalSeg = seg;
        fin = _ahora + seg * 1000;
        activo = true;
        return true;
    }
    function start(txt: string): bool {
        return iniciar(parsear(txt));
    }
    function stop() {
        activo = false;
    }

    function _vencio() {
        activo = false;
        ultimo = formato(totalSeg);
        const cuanto = totalSeg >= 3600 ? `${Math.round(totalSeg / 360) / 10} h` : totalSeg >= 60 ? `${Math.round(totalSeg / 6) / 10} min` : `${totalSeg} s`;
        aviso.exec(["notify-send", "-a", "temporizador", "-u", "normal", "Temporizador", `Pasaron ${cuanto}.`]);
        // paplay (libpulse, ya es dependencia del shell); pw-play si no anda.
        suena.exec(["sh", "-c", `paplay "$1" || pw-play "$1"`, "sh", root.sonido]);
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.activo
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
        target: "temporizador"

        function start(duracion: string): string {
            if (!root.start(duracion))
                return `temporizador: no entiendo "${duracion}" (15m, 90s, 1h30m, 1:30; hasta 24 h)`; // i18n: no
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

    function describe(): string {
        return `temporizador=${activo ? `${texto} de ${formato(totalSeg)}` : "apagado"}${ultimo ? ` ultimo=${ultimo}` : ""}`; // i18n: no
    }
}
