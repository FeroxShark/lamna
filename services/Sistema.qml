pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.i18n

// La ficha del equipo para la sección "Sistema" de la Configuración (como
// el "Acerca de" de Windows): equipo, CPU, GPU, RAM, discos, monitores y
// software. La lee services/sistema.py en otro proceso, al arrancar y cada
// vez que se abre la Configuración (refresh): la RAM, los discos y el
// tiempo encendido cambian. Solo lectura.
Singleton {
    id: root

    // { equipo, cpu, gpu: [...], memoria, discos: [...], monitores: [...],
    // software }; vacío hasta la primera lectura.
    property var info: ({})
    readonly property bool loaded: info.software !== undefined
    readonly property bool loading: reader.running
    property string lastError: ""
    property int reads: 0
    // Cuándo se leyó (ms): el tiempo encendido se cuenta desde acá.
    property real readAt: 0

    readonly property string script: Quickshell.shellPath("services/sistema.py")

    function refresh() {
        if (!reader.running)
            reader.running = true;
    }

    // 1536 MiB → "1,5 GB" (de a 1024, como el resto del escritorio).
    function bytes(n: real): string {
        const units = ["B", "KB", "MB", "GB", "TB"];
        let i = 0;
        while (n >= 1024 && i < units.length - 1) {
            n /= 1024;
            i++;
        }
        const digits = n >= 100 || i === 0 ? 0 : 1;
        // El separador decimal lo pone I18n.number (coma en español, punto en inglés).
        return `${I18n.number(n, digits).replace(/[.,]0$/, "")} ${units[i]}`;
    }
    // 135332 s → "1 d 13 h"; menos de un día, "13 h 35 min".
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
            return `sistema: sin leer leyendo=${loading} error=${lastError || "-"}`;
        const i = info;
        return `equipo=${i.equipo.nombre} cpu=${i.cpu.modelo} gpu=${(i.gpu[0] ?? {}).modelo ?? "-"} ram=${bytes(i.memoria.usada)}/${bytes(i.memoria.total)} discos=${i.discos.length} monitores=${i.monitores.length} so=${i.software.so} lecturas=${reads} error=${lastError || "-"}`;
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
