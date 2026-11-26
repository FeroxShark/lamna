import QtQuick
import Quickshell
import Quickshell.Io

// IPC of the clipboard history. The Super+V bind calls it:
//
//     qs -p /path/to/this/repo ipc call clipboard toggle   on the focused monitor
//     ./run.sh ipc call clipboard open | close
//     ./run.sh ipc call clipboard at DP-2                   opens on that monitor
//     ./run.sh ipc call clipboard status | list
//
// To test without a keyboard (injected input does not go through the
// compositor's focus; Ferox tests the real keys):
//
//     ./run.sh ipc call clipboard search text      types the query
//     ./run.sh ipc call clipboard down | up        moves the selection
//     ./run.sh ipc call clipboard wheel -1         one wheel notch down
//     ./run.sh ipc call clipboard enter            copies the selected one and closes
//     ./run.sh ipc call clipboard wipe           asks for confirmation
//     ./run.sh ipc call clipboard confirm        empties (after the confirmation)
//     ./run.sh ipc call clipboard esc
//     ./run.sh ipc call clipboard menu             the menu of the selected one (like right click)
//     ./run.sh ipc call clipboard pin            pins the selected one (unpin: drops it)
//     ./run.sh ipc call clipboard spam 10 3        10 toggles per second, 3 s
Scope {
    IpcHandler {
        id: mainIpc
        target: "clipboard"

        function toggle(): string {
            Clipboard.toggle("");
            return Clipboard.describe();
        }
        function open(): string {
            Clipboard.show("");
            return Clipboard.describe();
        }
        function at(screen: string): string {
            Clipboard.hide();
            Clipboard.show(screen);
            return Clipboard.describe();
        }
        function close(): string {
            Clipboard.hide();
            return Clipboard.describe();
        }
        function search(text: string): string {
            Clipboard.query = text;
            return Clipboard.describe();
        }
        function down(): string {
            Clipboard.down();
            return Clipboard.describe();
        }
        function up(): string {
            Clipboard.up();
            return Clipboard.describe();
        }
        function wheel(notches: real): string {
            Clipboard.wheel(notches);
            return Clipboard.describe();
        }
        function enter(): string {
            Clipboard.enter();
            return Clipboard.describe();
        }
        function wipe(): string {
            Clipboard.askWipe();
            return Clipboard.describe();
        }
        function confirm(): string {
            Clipboard.wipe();
            return Clipboard.describe();
        }
        function esc(): string {
            Clipboard.back();
            return Clipboard.describe();
        }
        function menu(): string {
            Clipboard.openMenu(-1, -1);
            return Clipboard.describe();
        }
        function pin(): string {
            Clipboard.pin(-1);
            return Clipboard.describe();
        }
        function unpin(): string {
            Clipboard.unpin(-1);
            return Clipboard.describe();
        }
        function spam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "usage: spam <toggles per second> <seconds>";
            Clipboard.spamTest(perSecond, seconds);
            return Clipboard.describe();
        }
        function status(): string {
            return Clipboard.describe();
        }
        function list(): string {
            return Clipboard.list();
        }
    }
    // lang-check: legacy-start
    IpcHandler {
        target: "portapapeles"

        function alternar(): string { return mainIpc.toggle(); }
        function abrir(): string { return mainIpc.open(); }
        function en(screen: string): string { return mainIpc.at(screen); }
        function cerrar(): string { return mainIpc.close(); }
        function buscar(text: string): string { return mainIpc.search(text); }
        function down(): string { return mainIpc.down(); }
        function up(): string { return mainIpc.up(); }
        function wheel(notches: real): string { return mainIpc.wheel(notches); }
        function enter(): string { return mainIpc.enter(); }
        function vaciar(): string { return mainIpc.wipe(); }
        function confirmar(): string { return mainIpc.confirm(); }
        function esc(): string { return mainIpc.esc(); }
        function menu(): string { return mainIpc.menu(); }
        function fijar(): string { return mainIpc.pin(); }
        function desfijar(): string { return mainIpc.unpin(); }
        function spam(perSecond: real, seconds: real): string { return mainIpc.spam(perSecond, seconds); }
        function status(): string { return mainIpc.status(); }
        function lista(): string { return mainIpc.list(); }
    }
    // lang-check: legacy-end
}
