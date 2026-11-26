import QtQuick
import Quickshell
import Quickshell.Io
import qs.services as Services

// Launcher IPC. Called by the F19 bind (Super tap, via keyd):
//
//     qs -p /path/to/this/repo ipc call launcher toggle   on the focused monitor's pill
//     ./run.sh ipc call launcher open | close
//     ./run.sh ipc call launcher at DP-2                 opens on that monitor's pill
//     ./run.sh ipc call launcher status
//     ./run.sh ipc call launcher icons                   which apps were left without an icon and which came out of disk
//
// To test without a keyboard (injected input doesn't go through the
// compositor's focus: real keys are tested by Ferox):
//
//     ./run.sh ipc call launcher query firefox    writes the query
//     ./run.sh ipc call launcher down | up        moves the selection
//     ./run.sh ipc call launcher wheel 1          one wheel notch (−1 = down)
//     ./run.sh ipc call launcher scroll 4         the list starts at row 4
//     ./run.sh ipc call launcher enter            launches the selected one
//     ./run.sh ipc call launcher spam 10 3        10 toggles per second, 3 s
Scope {
    IpcHandler {
        target: "launcher"

        function toggle(): string {
            Launcher.toggle("");
            return Launcher.describe();
        }
        function open(): string {
            Launcher.show("");
            return Launcher.describe();
        }
        function at(screen: string): string {
            Launcher.hide();
            Launcher.show(screen);
            return Launcher.describe();
        }
        function close(): string {
            Launcher.hide();
            return Launcher.describe();
        }
        function query(text: string): string {
            Launcher.query = text;
            return Launcher.describe();
        }
        function up(): string {
            Launcher.up();
            return Launcher.describe();
        }
        function down(): string {
            Launcher.down();
            return Launcher.describe();
        }
        function wheel(notches: real): string {
            Launcher.wheel(notches);
            return Launcher.describe();
        }
        function scroll(rows: real): string {
            Launcher.scrollTo(rows);
            return Launcher.describe();
        }
        function enter(): string {
            Launcher.activate(-1);
            return Launcher.describe();
        }
        function spam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "usage: spam <changes per second> <seconds>"; // i18n: no
            Launcher.spamTest(perSecond, seconds);
            return Launcher.describe();
        }
        function status(): string {
            return Launcher.describe();
        }
        function icons(): string {
            return Services.Applications.describeIcons();
        }
        // lang-check: legacy-start
        function en(screen: string): string { return at(screen); }
        function iconos(): string { return icons(); }
        // lang-check: legacy-end
    }
}
