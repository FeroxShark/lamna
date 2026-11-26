import QtQuick
import Quickshell
import Quickshell.Io
import qs.services as Services

// Power menu IPC:
//
//     qs -p /path/to/this/repo ipc call power toggle
//     ./run.sh ipc call power open | close       on the focused monitor's pill
//     ./run.sh ipc call power at DP-2            opens on that monitor's pill
//     ./run.sh ipc call power status
//
// To test without keyboard or mouse (injected input doesn't go through the
// compositor's focus: real keys are tested by Ferox):
//
//     ./run.sh ipc call power dry                toggles dry mode:
//                                                 in dry mode the command is logged and doesn't run
//     ./run.sh ipc call power down | up          moves the selection
//     ./run.sh ipc call power enter              runs the chosen one (dry, to test!)
//     ./run.sh ipc call power spam 10 3          10 toggles per second, 3 s
Scope {
    IpcHandler {
        target: "power"

        function toggle(): string {
            Power.toggle("");
            return Power.describe();
        }
        function open(): string {
            Power.show("");
            return Power.describe();
        }
        function close(): string {
            Power.hide();
            return Power.describe();
        }
        function at(screen: string): string {
            Power.hide();
            Power.show(screen);
            return Power.describe();
        }
        function up(): string {
            Power.up();
            return Power.describe();
        }
        function down(): string {
            Power.down();
            return Power.describe();
        }
        function enter(): string {
            Power.activate(-1);
            return Power.describe();
        }
        function dry(): string {
            Services.Power.dry = !Services.Power.dry;
            return Power.describe();
        }
        function spam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "usage: spam <changes per second> <seconds>"; // i18n: no
            Power.spamTest(perSecond, seconds);
            return Power.describe();
        }
        function status(): string {
            return Power.describe();
        }
        // lang-check: legacy-start
        function en(screen: string): string { return at(screen); }
        function seco(): string { return dry(); }
        // lang-check: legacy-end
    }
}
