import QtQuick
import Quickshell
import Quickshell.Io

// IPC of the workspaces view (test without a keyboard; the real Super is tested
// by Ferox). `./run.sh ipc call bar peek true` simulates Super held: at
// Motion.overviewHoldMs it opens by itself.
//
//     ./run.sh ipc call overview open             on the focused monitor
//     ./run.sh ipc call overview at DP-1          on that monitor
//     ./run.sh ipc call overview close
//     ./run.sh ipc call overview toggle
//     ./run.sh ipc call overview spam 10 3        10 opens per second, 3 s
//     ./run.sh ipc call overview status
Scope {
    IpcHandler {
        target: "overview"

        function open(): string {
            Overview.show("");
            return Overview.describe();
        }
        function at(screen: string): string {
            Overview.show(screen);
            return Overview.describe();
        }
        function close(): string {
            Overview.hide();
            return Overview.describe();
        }
        function toggle(): string {
            Overview.toggle("");
            return Overview.describe();
        }
        function spam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "usage: spam <opens per second> <seconds>"; // i18n: no
            Overview.spamTest(perSecond, seconds);
            return Overview.describe();
        }
        function status(): string {
            return Overview.describe();
        }
        // lang-check: legacy-start
        function abrir(): string { return open(); }
        function en(screen: string): string { return at(screen); }
        function cerrar(): string { return close(); }
        function alternar(): string { return toggle(); }
        // lang-check: legacy-end
    }
}
