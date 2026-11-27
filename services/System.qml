pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.i18n

// The machine's profile for Settings' "System" section (like Windows'
// "About"): host, CPU, GPU, RAM, disks, monitors and software.
// services/system.py reads it in another process, at startup and every time
// Settings opens (refresh): RAM, disks and uptime change. Read only.
Singleton {
    id: root

    // { host, cpu, gpu: [...], memory, disks: [...], monitors: [...],
    // software }; empty until the first read.
    property var info: ({})
    readonly property bool loaded: info.software !== undefined
    readonly property bool loading: reader.running
    property string lastError: ""
    property int reads: 0
    // When it was read (ms): uptime is counted from here.
    property real readAt: 0

    readonly property string script: Quickshell.shellPath("services/system.py")

    function refresh() {
        if (!reader.running)
            reader.running = true;
    }

    // 1536 MiB → "1.5 GB" (by 1024, like the rest of the desktop).
    function bytes(n: real): string {
        const units = ["B", "KB", "MB", "GB", "TB"];
        let i = 0;
        while (n >= 1024 && i < units.length - 1) {
            n /= 1024;
            i++;
        }
        const digits = n >= 100 || i === 0 ? 0 : 1;
        // I18n.number sets the decimal separator (comma in Spanish, point in English).
        return `${I18n.number(n, digits).replace(/[.,]0$/, "")} ${units[i]}`;
    }
    // 135332 s → "1 d 13 h"; under a day, "13 h 35 min".
    function duration(s: real): string {
        const d = Math.floor(s / 86400);
        const h = Math.floor(s % 86400 / 3600);
        const m = Math.floor(s % 3600 / 60);
        if (d > 0)
            return `${d} d ${h} h`;
        if (h > 0)
            return `${h} h ${m} min`;
        return `${m} min`;
    }

    function describe(): string {
        if (!loaded)
            return `system: not read loading=${loading} error=${lastError || "-"}`;
        const i = info;
        return `host=${i.host.name} cpu=${i.cpu.model} gpu=${(i.gpu[0] ?? {}).model ?? "-"} ram=${bytes(i.memory.used)}/${bytes(i.memory.total)} disks=${i.disks.length} monitors=${i.monitors.length} os=${i.software.os} reads=${reads} error=${lastError || "-"}`;
    }

    Process {
        id: reader

        command: ["python3", root.script]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.info = JSON.parse(text);
                    root.readAt = Date.now();
                    root.reads += 1;
                    root.lastError = "";
                } catch (e) {
                    root.lastError = `sistema.py: ${e}`;  // i18n: no
                    console.warn("sistema:", root.lastError);
                }
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim() !== "")
                    console.warn("sistema.py:", text.trim());
            }
        }
    }

    Component.onCompleted: refresh()
}
