pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Los programas de afuera que faltan en esta máquina (Ferox 2026-11-15: en la
// laptop la captura fallaba callada porque no estaba magick). La lista es
// dependencias.sh, en la raíz, la misma que mira instalar.sh. Se revisa una
// vez, un rato después de arrancar (que el demonio de notificaciones, que es
// el propio shell, ya esté), y si falta algo avisa con una notificación con
// el comando para instalarlo, además de un WARN por programa en el log.
//
//     Dependencias.faltan          [{ programa, paquete, para }]
//     Dependencias.paqueteDe(p)    el paquete de un programa que falta, o ""
//
//     ./run.sh ipc call dependencias status | revisar
Singleton {
    id: root

    property var faltan: []
    property bool revisado: false

    function paqueteDe(programa: string): string {
        return faltan.find(f => f.programa === programa)?.paquete ?? "";
    }

    function revisar() {
        if (!proc.running)
            proc.running = true;
    }

    property bool _avisar: true
    Process {
        id: proc
        command: [Quickshell.shellPath("dependencias.sh")]
        stdout: StdioCollector {
            id: out
        }
        onExited: code => {
            const lista = [];
            for (const linea of out.text.split("\n")) {
                const c = linea.split("\t");
                if (c.length >= 3)
                    lista.push({ programa: c[0], paquete: c[1], para: c[2] });
            }
            root.faltan = lista;
            root.revisado = true;
            if (code !== 0 && lista.length === 0)
                console.warn(`Dependencias: dependencias.sh salió con ${code}`);
            for (const f of lista)
                console.warn(`Dependencias: falta ${f.programa} (paquete ${f.paquete}): ${f.para}`);
            if (lista.length > 0 && root._avisar)
                root._notificar(lista);
            root._avisar = false;
        }
    }

    function _notificar(lista: var) {
        const paqs = [...new Set(lista.map(f => f.paquete))].join(" ");
        const cuerpo = lista.map(f => `${f.programa}: ${f.para}`).join("\n") + `\n\nsudo pacman -S --needed ${paqs}`;
        Quickshell.execDetached(["notify-send", "-a", "Shell", "-u", "critical", "-i", "dialog-warning", lista.length === 1 ? "Falta un programa del shell" : `Faltan ${lista.length} programas del shell`, cuerpo]);
    }

    // Un rato después de arrancar, como Clima: que no compita con el inicio.
    Timer {
        interval: 8000
        running: true
        onTriggered: root.revisar()
    }

    IpcHandler {
        target: "dependencias"

        function status(): string {
            return root.describe();
        }
        // Revisa de nuevo ahora (sin notificación; el resultado, en status).
        function revisar(): string {
            root._avisar = false;
            root.revisar();
            return "revisando";
        }
    }

    function describe(): string {
        if (!revisado)
            return "dependencias=sin revisar";
        return faltan.length === 0 ? "dependencias=ok" : `dependencias=faltan ${faltan.map(f => `${f.programa}(${f.paquete})`).join(" ")}`;
    }
}
