pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The connected disks, for the Disks window (disks/; Ferox request
// 2026-10-11: tell which one is a USB stick and whether it is plugged in).
// Read only: nothing is mounted, unmounted or ejected here.
//
//     Disks.local        this PC's, removable ones first
//     Disks.remote       the server's (`host`), read over ssh
//     Disks.refresh()    re-reads both (what the window does on opening)
//     Disks.watching     the window is visible: the server re-reads by itself
//
// Each disk is what services/disks.py builds (the format is there):
// `{ id, name, connection, removable, size, state, detail, partitions }`.
//
// This PC's are followed by a disks.py that stays running: it reports only
// when udev sees a plug or the mount table changes (no polling), and a line
// on its stdin asks it to re-read (used space does not report). It is always
// on so the window opens with the data in place. The server's are one run
// per read (`ssh -o BatchMode=yes -o ConnectTimeout=5`), never two at once:
// on request (`refreshRemote`) and, while the window is visible
// (`watching`), one every `remoteEvery` and another when it regains focus
// (`pollRemote`). Those go quiet: they do not say "Checking…" and, if the
// server answered the same, they do not touch the list. With the window
// closed or hidden nothing runs, and a read in flight is cut.
Singleton {
    id: root

    readonly property string script: Quickshell.shellPath("services/disks.py")
    // The machine of the "Server" section: a Host from ~/.ssh/config that can be
    // entered without a password (SHELL_DISKS_SERVER, in ~/.config/shell/env).
    // Empty = no server: no ssh runs and the window does not show the column.
    readonly property string _serverEnv: Quickshell.env("SHELL_DISKS_SERVER") || Quickshell.env("SHELL_DISCOS_SERVIDOR") || "" // lang-check: no
    property string host: _serverEnv
    readonly property bool hasRemote: host !== ""

    property var local: []
    property string localError: ""
    property int localReads: 0
    // The first read has arrived.
    property bool localLoaded: false

    property var remote: []
    // Why it did not answer, in one sentence ("" if it answered).
    property string remoteError: ""
    // It answered at some point, well or badly.
    property bool remoteLoaded: false
    // A requested read is in progress (automatic ones are not announced).
    readonly property bool remoteLoading: remoteReader.running && !remoteReader.quiet
    property int remoteReads: 0
    // When it last answered well (ms), to say the time of the read; a failed
    // one does not move it.
    property real remoteAt: 0
    // When the last read finished (ms), good or bad.
    property real remoteTried: 0

    // Set by the view: the Disks window is open and visible.
    property bool watching: false
    // How often the server is re-read with the window visible (ms), and the
    // minimum between a read and the next automatic one (focus going back and
    // forth does not build a burst of ssh).
    readonly property int remoteEvery: 20000
    readonly property int remoteGap: 3000
    // How long a read in flight is awaited when the window leaves, before
    // cutting it (opening and closing repeatedly does not launch and kill an ssh
    // each time).
    readonly property int remoteLinger: 1000

    onWatchingChanged: {
        if (watching) {
            linger.stop();
            pollRemote();
        } else if (remoteReader.running) {
            linger.restart();
        }
    }

    function refresh() {
        refreshLocal();
        refreshRemote();
    }
    function refreshLocal() {
        if (watcher.running)
            watcher.write("\n");
    }
    function refreshRemote() {
        if (!hasRemote)
            return;
        remoteReader.quiet = false;
        // A request in the middle of a read is not lost: re-read on finishing.
        if (remoteReader.running)
            remoteReader.again = true;
        else
            remoteReader.running = true;
    }
    // The automatic read: quiet, and only if none is in progress nor just
    // finished. The cycle counts again from here.
    function pollRemote() {
        if (!hasRemote || !watching || remoteReader.running || Date.now() - remoteTried < remoteGap)
            return;
        cycle.restart();
        remoteReader.quiet = true;
        remoteReader.running = true;
    }

    function usb(list: var): int {
        return list.filter(d => d.removable).length;
    }
    function brief(list: var): string {
        return "[" + list.map(d => `${d.id}:${d.name || "?"}:${d.removable ? "ext" : "int"}:${d.state}:${d.partitions.length}`).join(", ") + "]";
    }
    function describe(): string {
        return `local=${local.length} removable=${usb(local)} reads=${localReads} localError=${localError || "-"} watcher=${watcher.running}`
            + ` server=${host || "-"} serverDisks=${remote.length} loading=${remoteReader.running} serverReads=${remoteReads} serverError=${remoteError || "-"}`
            + ` watching=${watching} cycle=${cycle.running} readAt=${remoteAt > 0 ? Qt.formatTime(new Date(remoteAt), "HH:mm:ss") : "-"}`
            + ` localList=${brief(local)} remoteList=${brief(remote)}`;
    }

    Process {
        id: watcher

        property string last: ""

        command: ["python3", root.script]
        running: true
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                root.localReads += 1;
                // What did not change does not rebuild the view.
                if (line === watcher.last)
                    return;
                watcher.last = line;
                try {
                    const data = JSON.parse(line);
                    root.localError = data.ok ? "" : data.error;
                    root.local = data.ok ? data.disks : [];
                } catch (e) {
                    root.localError = `discos.py: ${e}`; // i18n: no
                }
                root.localLoaded = true;
                if (root.localError !== "")
                    console.warn("Discos:", root.localError);
            }
        }
        stderr: SplitParser {
            onRead: line => console.warn("discos.py:", line)
        }
        onExited: {
            console.warn("Disks: disks.py exited, retrying in 5 s");
            watcher.last = "";
            rewatch.restart();
        }
    }
    Timer {
        id: rewatch
        interval: 5000
        onTriggered: watcher.running = true
    }
    Component.onDestruction: {
        watcher.running = false;
        remoteReader.running = false;
    }

    Timer {
        id: cycle
        interval: root.remoteEvery
        repeat: true
        running: root.watching && root.hasRemote
        onTriggered: root.pollRemote()
    }
    // The window left with a read in flight: it is cut (disks.py takes its ssh
    // with it).
    Timer {
        id: linger
        interval: root.remoteLinger
        onTriggered: {
            remoteReader.again = false;
            remoteReader.running = false;
        }
    }

    Process {
        id: remoteReader

        property bool again: false
        // Automatic read: not announced.
        property bool quiet: false
        // The last response, as is: an unchanged one does not rebuild the view.
        property string last: ""

        command: ["python3", root.script, "--servidor", root.host]
        stdout: StdioCollector {
            onStreamFinished: {
                // disks.py always answers one line: with none, it is a cut read (the window
                // left), not a response.
                if (text.trim() === "")
                    return;
                root.remoteTried = Date.now();
                root.remoteReads += 1;
                if (text !== remoteReader.last) {
                    remoteReader.last = text;
                    let data = null;
                    try {
                        data = JSON.parse(text);
                    } catch (e) {
                        data = { ok: false, error: "no se entendió la respuesta" }; // i18n: no
                    }
                    // Without a response the previous disks are not kept: there is no way to
                    // know if they are still there.
                    root.remoteError = data.ok ? "" : data.error;
                    root.remote = data.ok ? data.disks : [];
                }
                if (root.remoteError === "")
                    root.remoteAt = root.remoteTried;
                root.remoteLoaded = true;
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim() !== "")
                    console.warn("discos.py (servidor):", text.trim());
            }
        }
        onExited: {
            linger.stop();
            if (!again)
                return;
            again = false;
            running = true;
        }
    }
}
