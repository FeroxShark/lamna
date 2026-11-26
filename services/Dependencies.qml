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
// Mientras falte algo se vuelve a mirar cada minuto (sin avisar de nuevo).
//
//     Dependencias.faltan          [{ programa, paquete, para }]
//     Dependencias.paqueteDe(p)    el paquete de un programa que falta, o ""
//
//     ./run.sh ipc call dependencies status | check
Singleton {
    id: root

    property var missing: []
    property bool checked: false

    function packageOf(programa: string): string {
        return missing.find(f => f.programa === programa)?.paquete ?? "";
    }

    function revisar() {
        if (!proc.running)
            proc.running = true;
    }

    property bool _avisar: true
    Process {
        id: proc
        command: [Quickshell.shellPath("dependencies.sh")]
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
            const antes = root.missing.map(f => f.programa);
            const ahora = lista.map(f => f.programa);
            // Asignar solo si cambió: cada minuto se revisa de nuevo y
            // faltanChanged es lo que hace reintentar a FondoVideo.
            if (antes.join(" ") !== ahora.join(" "))
                root.missing = lista;
            root.checked = true;
            if (code !== 0 && lista.length === 0)
                console.warn(`Dependencias: dependencies.sh salió con ${code}`);
            for (const f of lista)
                if (antes.indexOf(f.programa) < 0)
                    console.warn(`Dependencias: falta ${f.programa} (paquete ${f.paquete}): ${f.para}`);
            for (const a of antes)
                if (ahora.indexOf(a) < 0)
                    console.info(`Dependencias: ${a} ya está`);
            if (lista.length > 0 && root._avisar)
                root._notificar(lista);
            root._avisar = false;
        }
    }

    function _notificar(lista: var) {
        const paqs = [...new Set(lista.map(f => f.paquete))].join(" ");
        const cuerpo = lista.map(f => `${f.programa}: ${f.para}`).join("\n") + `\n\nsudo pacman -S --needed ${paqs}`; // i18n: no
        Quickshell.execDetached(["notify-send", "-a", "Shell", "-u", "critical", "-i", "dialog-warning", lista.length === 1 ? "Falta un programa del shell" : `Faltan ${lista.length} programas del shell`, cuerpo]);
    }

    // Un rato después de arrancar, como Clima: que no compita con el inicio.
    Timer {
        interval: 8000
        running: true
        onTriggered: root.revisar()
    }

    // Mientras falte algo se revisa de nuevo cada tanto, callado: lo que se
    // instala con el shell andando (mpvpaper, Ferox 2026-11-15) deja de
    // figurar como faltante y FondoVideo reintenta sin reiniciar el shell.
    Timer {
        interval: 60000
        repeat: true
        running: root.missing.length > 0
        onTriggered: root.revisar()
    }

    IpcHandler {
        id: mainIpc
        target: "dependencies"

        function status(): string {
            return root.describe();
        }
        // Revisa de nuevo ahora (sin notificación; el resultado, en status).
        function check(): string {
            root._avisar = false;
            root.revisar();
            return "checking"; // i18n: no
        }
    }
    // lang-check: legacy-start
    IpcHandler {
        target: "dependencias"

        function status(): string { return mainIpc.status(); }
        function revisar(): string { return mainIpc.check(); }
    }
    // lang-check: legacy-end

    function describe(): string {
        if (!checked)
            return "dependencies=not checked"; // i18n: no
        return missing.length === 0 ? "dependencies=ok" : `dependencies=missing ${missing.map(f => `${f.programa}(${f.paquete})`).join(" ")}`; // i18n: no
    }
}
