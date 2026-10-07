pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Apagar, reiniciar y cerrar la sesión. Solo esas tres: suspender e hibernar
// no existen acá a propósito (Ferox, 2026-10-06). La vista (power/) nunca
// ejecuta nada: le pide a este servicio una acción por nombre.
//
//     Power.run("apagar")        systemctl poweroff
//     Power.run("reiniciar")     systemctl reboot
//     Power.run("salir")         uwsm stop
//
// Modo seco (`dry`): el comando se registra en `lastCommand` y en el log,
// pero no corre. Arranca prendido con SHELL_POWER_DRY=1 (run.sh) y se cambia
// en vivo con `ipc call power seco`. Toda prueba automatizada va en seco.
Singleton {
    id: root

    readonly property var commands: ({
        apagar: ["systemctl", "poweroff"],
        reiniciar: ["systemctl", "reboot"],
        salir: ["uwsm", "stop"]
    })
    readonly property list<string> actions: Object.keys(commands)

    property bool dry: Quickshell.env("SHELL_POWER_DRY") === "1"
    // Último comando pedido (corrido o en seco), para `status`.
    property string lastCommand: ""
    // Veces que se pidió algo, corrido o en seco.
    property int runs: 0

    signal ran(string action, bool executed)

    function commandFor(action: string): var {
        return commands[action] ?? null;
    }

    function run(action: string): bool {
        const cmd = commandFor(action);
        if (!cmd) {
            console.warn(`Power: acción desconocida "${action}"`);
            return false;
        }
        lastCommand = cmd.join(" ");
        runs += 1;
        if (dry) {
            console.log(`Power (seco): ${lastCommand}`);
        } else {
            console.log(`Power: ${lastCommand}`);
            proc.command = cmd;
            proc.running = true;
        }
        ran(action, !dry);
        return true;
    }

    // Asíncrono: el shell no espera a que el sistema conteste.
    Process {
        id: proc
    }
}
