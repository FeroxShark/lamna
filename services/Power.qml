pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Shut down, restart and log out. Only those three: suspend and hibernate do
// not exist here on purpose (Ferox, 2026-10-06). The view (power/) never runs
// anything: it asks this service for an action by name.
//
//     Power.run("apagar")        systemctl poweroff
//     Power.run("reiniciar")     systemctl reboot
//     Power.run("salir")         uwsm stop
//
// Dry mode (`dry`): the command is recorded in `lastCommand` and in the log,
// but does not run. It starts on with SHELL_POWER_DRY=1 (run.sh) and is
// changed live with `ipc call power dry`. Every automated test runs dry.
Singleton {
    id: root

    readonly property var commands: ({
        apagar: ["systemctl", "poweroff"],
        reiniciar: ["systemctl", "reboot"],
        salir: ["uwsm", "stop"]
    })
    readonly property list<string> actions: Object.keys(commands)

    property bool dry: Quickshell.env("SHELL_POWER_DRY") === "1"
    // Last command requested (run or dry), for `status`.
    property string lastCommand: ""
    // Times something was requested, run or dry.
    property int runs: 0

    signal ran(string action, bool executed)

    function commandFor(action: string): var {
        return commands[action] ?? null;
    }

    function run(action: string): bool {
        const cmd = commandFor(action);
        if (!cmd) {
            console.warn(`Power: unknown action "${action}"`);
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

    // Asynchronous: the shell does not wait for the system to answer.
    Process {
        id: proc
    }
}
