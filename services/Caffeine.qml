pragma Singleton

import QtQuick
import Quickshell
import qs.i18n

// Modo cafeína (Ferox 2026-11-19): pausa a mano, por un rato, el apagado de la
// pantalla sin uso (Services.Reposo) y el bloqueo automático (Bloqueo). Nunca
// suspende nada: no hay suspensión en el shell, y esto solo frena dos
// temporizadores.
//
//     Cafeina.activa       está prendido
//     Cafeina.restante     segundos que faltan; -1 = hasta apagarlo
//     Cafeina.duracion     los minutos de "prender" (0 = hasta apagarlo)
//     Cafeina.activar(min) prende por `min` minutos (0 = hasta apagarlo); si ya
//                          estaba, cambia el plazo
//     Cafeina.apagar()
//     Cafeina.alternar()   prende con `duracion` o apaga
//     Cafeina.etiqueta()   "47 min", "1 h 20" o "∞" (el chip de la pastilla)
//
// No se guarda: al reiniciar el shell vuelve apagado (un modo "despierto"
// olvidado a la mañana siguiente no es lo que se quiere). Al vencer se apaga
// solo y los IdleMonitor de Reposo y Bloqueo vuelven a contar desde cero.
// Además de frenar esos dos, un IdleInhibitor de Wayland (maquetas/
// MaquetaWindow) cubre a lo externo que respeta el protocolo (hypridle).
// IPC: ipc call cafeina on <min>|off|toggle|status.
Singleton {
    id: root

    readonly property var steps: [30, 60, 120, 0]
    // Los minutos con que prende `alternar()`: la última elección.
    property int duration: 60

    property bool active: false
    // Cuándo vence (ms de Date.now()); 0 = hasta apagarlo.
    property double until: 0
    property double now: Date.now()
    readonly property int remaining: !active ? 0 : until <= 0 ? -1 : Math.max(0, Math.ceil((until - now) / 1000))

    property int activations: 0
    property int expirations: 0

    function start(min: int): bool {
        if (!Number.isFinite(min) || min < 0 || min > 24 * 60)
            return false;
        duration = min;
        now = Date.now();
        until = min > 0 ? now + min * 60000 : 0;
        if (!active)
            activations += 1;
        active = true;
        console.log(`caffeine: on ${min > 0 ? `for ${min} min` : "until turned off"}`);
        return true;
    }
    function stop() {
        if (!active)
            return;
        active = false;
        until = 0;
        console.log("caffeine: off");
    }
    function toggle() {
        if (active)
            stop();
        else
            start(duration);
    }

    // "47 min", "1 h 20", "∞"; menos de un minuto, en segundos.
    // El siguiente tiempo de `steps` después de `duracion` (30 min, 1 h, 2 h,
    // hasta apagarlo, y vuelta): lo prende así (click derecho del botón de la
    // pastilla). Uno libre, de Configuración o `ipc call cafeina on N`, cae
    // en el primero.
    function next() {
        const i = steps.indexOf(duration);
        start(steps[(i + 1) % steps.length]);
    }
    // "30 min", "1 h", "2 h" o "hasta apagarlo".
    function durationText(): string {
        if (duration <= 0)
            return I18n.tr("until turned off");
        return duration % 60 === 0 ? `${duration / 60} h` : `${duration} min`;
    }
    // Lo que dice el cartel del botón de la pastilla.
    function notice(): string {
        if (!active)
            return duration <= 0
            ? I18n.tr("Caffeine mode: click to turn it on until you turn it off · right click changes the duration")
            : I18n.tr("Caffeine mode: click to turn it on for {time} · right click changes the duration", { time: durationText() });
        return remaining < 0
            ? I18n.tr("Caffeine on until you turn it off · click to turn it off · right click changes the duration")
            : I18n.tr("Caffeine · {time} left · click to turn it off · right click changes the duration", { time: label() });
    }

    function label(): string {
        if (!active)
            return "";
        const s = remaining;
        if (s < 0)
            return "∞";
        if (s >= 3600) {
            const total = Math.ceil(s / 60);
            return `${Math.floor(total / 60)} h ${String(total % 60).padStart(2, "0")}`;
        }
        if (s >= 60)
            return `${Math.ceil(s / 60)} min`;
        return `${s} s`;
    }

    // "30", "90m", "2h", "1.5h" → minutos (null si no se entiende).
    function parse(text: string): var {
        const m = /^\s*(\d+(?:[.,]\d+)?)\s*(m|min|h|hs)?\s*$/i.exec(text);
        if (!m)
            return null;
        const n = parseFloat(m[1].replace(",", "."));
        const min = Math.round(/^h/i.test(m[2] ?? "") ? n * 60 : n);
        return min;
    }

    function describe(): string {
        return `caffeine=${active ? "on" : "off"} remaining=${remaining} duration=${duration} activations=${activations} expirations=${expirations} idle=${Idle.active ? "counting" : "held"}`;
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.active && root.until > 0
        onTriggered: {
            root.now = Date.now();
            if (root.now >= root.until) {
                root.expirations += 1;
                console.log("caffeine: expired");
                root.stop();
            }
        }
    }
}
