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
    property int duracion: 60

    property bool activa: false
    // Cuándo vence (ms de Date.now()); 0 = hasta apagarlo.
    property double hasta: 0
    property double ahora: Date.now()
    readonly property int restante: !activa ? 0 : hasta <= 0 ? -1 : Math.max(0, Math.ceil((hasta - ahora) / 1000))

    property int activaciones: 0
    property int vencidas: 0

    function activar(min: int): bool {
        if (!Number.isFinite(min) || min < 0 || min > 24 * 60)
            return false;
        duracion = min;
        ahora = Date.now();
        hasta = min > 0 ? ahora + min * 60000 : 0;
        if (!activa)
            activaciones += 1;
        activa = true;
        console.log(`cafeina: prendida ${min > 0 ? `por ${min} min` : "hasta apagarla"}`);
        return true;
    }
    function apagar() {
        if (!activa)
            return;
        activa = false;
        hasta = 0;
        console.log("cafeina: apagada");
    }
    function alternar() {
        if (activa)
            apagar();
        else
            activar(duracion);
    }

    // "47 min", "1 h 20", "∞"; menos de un minuto, en segundos.
    // El siguiente tiempo de `steps` después de `duracion` (30 min, 1 h, 2 h,
    // hasta apagarlo, y vuelta): lo prende así (click derecho del botón de la
    // pastilla). Uno libre, de Configuración o `ipc call cafeina on N`, cae
    // en el primero.
    function siguiente() {
        const i = steps.indexOf(duracion);
        activar(steps[(i + 1) % steps.length]);
    }
    // "30 min", "1 h", "2 h" o "hasta apagarlo".
    function duracionTexto(): string {
        if (duracion <= 0)
            return I18n.tr("until turned off");
        return duracion % 60 === 0 ? `${duracion / 60} h` : `${duracion} min`;
    }
    // Lo que dice el cartel del botón de la pastilla.
    function cartel(): string {
        if (!activa)
            return duracion <= 0
            ? I18n.tr("Caffeine mode: click to turn it on until you turn it off · right click changes the duration")
            : I18n.tr("Caffeine mode: click to turn it on for {time} · right click changes the duration", { time: duracionTexto() });
        return restante < 0
            ? I18n.tr("Caffeine on until you turn it off · click to turn it off · right click changes the duration")
            : I18n.tr("Caffeine · {time} left · click to turn it off · right click changes the duration", { time: etiqueta() });
    }

    function etiqueta(): string {
        if (!activa)
            return "";
        const s = restante;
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
    function parsear(text: string): var {
        const m = /^\s*(\d+(?:[.,]\d+)?)\s*(m|min|h|hs)?\s*$/i.exec(text);
        if (!m)
            return null;
        const n = parseFloat(m[1].replace(",", "."));
        const min = Math.round(/^h/i.test(m[2] ?? "") ? n * 60 : n);
        return min;
    }

    function describe(): string {
        return `cafeina=${activa ? "on" : "off"} restante=${restante} duracion=${duracion} activaciones=${activaciones} vencidas=${vencidas} reposo=${Reposo.activo ? "cuenta" : "frenado"}`;
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.activa && root.hasta > 0
        onTriggered: {
            root.ahora = Date.now();
            if (root.ahora >= root.hasta) {
                root.vencidas += 1;
                console.log("cafeina: venció");
                root.apagar();
            }
        }
    }
}
