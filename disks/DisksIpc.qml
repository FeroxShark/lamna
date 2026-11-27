import QtQuick
import Quickshell
import Quickshell.Io
import qs.i18n
import qs.services as Services

// IPC of the Disks window (what `shell-disks` calls, and the "Disks" entry
// of the launcher):
//
//     qs -p /path/to/this/repo ipc call disks open  opens and rereads; if open, focuses it
//     ./run.sh ipc call disks toggle | close        toggle closes only if it was focused
//     ./run.sh ipc call disks refresh               rereads this PC and the server
//     ./run.sh ipc call disks status                window state and the disks read
//
// To test the "not responding" line without touching the server:
//
//     ./run.sh ipc call disks host NAME             queries another machine (until restart)
Scope {
    IpcHandler {
        id: mainIpc
        target: "disks"

        function toggle(): string {
            Disks.toggle();
            return Disks.describe();
        }
        function open(): string {
            Disks.show();
            return Disks.describe();
        }
        function close(): string {
            Disks.hide();
            return Disks.describe();
        }
        function refresh(): string {
            Services.Disks.refresh();
            return Services.Disks.describe();
        }
        function host(name: string): string {
            Services.Disks.host = name;
            Services.Disks.refreshRemote();
            return Services.Disks.describe();
        }
        function status(): string {
            return `${Disks.describe()} window=${Services.Windows.own(I18n.tr("Disks")) || "-"} ${Services.Disks.describe()}`;
        }
    }
    // lang-check: legacy-start
    // Names from before the rename.
    IpcHandler {
        target: "discos"

        function toggle(): string {
            return mainIpc.toggle();
        }
        function open(): string {
            return mainIpc.open();
        }
        function close(): string {
            return mainIpc.close();
        }
        function refrescar(): string {
            return mainIpc.refresh();
        }
        function host(name: string): string {
            return mainIpc.host(name);
        }
        function status(): string {
            return mainIpc.status();
        }
    }
    // lang-check: legacy-end
}
