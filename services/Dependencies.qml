pragma Singleton

import QtQuick
import Quickshell
import qs.i18n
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

    function packageOf(program: string): string {
        return missing.find(f => f.program === program)?.pkg ?? "";
    }

    function check() {
        if (!proc.running)
            proc.running = true;
    }

    property bool _notify: true
    Process {
        id: proc
        command: [Quickshell.shellPath("dependencies.sh")]
        stdout: StdioCollector {
            id: out
        }
        onExited: code => {
            const found = [];
            for (const line of out.text.split("\n")) {
                const c = line.split("\t");
                if (c.length >= 3)
                    found.push({ program: c[0], pkg: c[1], purpose: c[2] });
            }
            const before = root.missing.map(f => f.program);
            const current = found.map(f => f.program);
            // Asignar solo si cambió: cada minuto se revisa de nuevo y
            // faltanChanged es lo que hace reintentar a FondoVideo.
            if (before.join(" ") !== current.join(" "))
                root.missing = found;
            root.checked = true;
            if (code !== 0 && found.length === 0)
                console.warn(`Dependencies: dependencies.sh exited with ${code}`);
            for (const f of found)
                if (before.indexOf(f.program) < 0)
                    console.warn(`Dependencies: ${f.program} missing (package ${f.pkg}): ${f.purpose}`);
            for (const a of before)
                if (current.indexOf(a) < 0)
                    console.info(`Dependencies: ${a} is installed now`);
            if (found.length > 0 && root._notify)
                root._sendNotice(found);
            root._notify = false;
        }
    }

    function _sendNotice(found: var) {
        const pkgs = [...new Set(found.map(f => f.pkg))].join(" ");
        const body = found.map(f => `${f.program}: ${f.purpose}`).join("\n") + `\n\nsudo pacman -S --needed ${pkgs}`; // i18n: no
        Quickshell.execDetached(["notify-send", "-a", "Shell", "-u", "critical", "-i", "dialog-warning", I18n.trn("A program the shell needs is missing", "{n} programs the shell needs are missing", found.length), body]);
    }

    // Un rato después de arrancar, como Clima: que no compita con el inicio.
    Timer {
        interval: 8000
        running: true
        onTriggered: root.check()
    }

    // Mientras falte algo se revisa de nuevo cada tanto, callado: lo que se
    // instala con el shell andando (mpvpaper, Ferox 2026-11-15) deja de
    // figurar como faltante y FondoVideo reintenta sin reiniciar el shell.
    Timer {
        interval: 60000
        repeat: true
        running: root.missing.length > 0
        onTriggered: root.check()
    }

    IpcHandler {
        id: mainIpc
        target: "dependencies"

        function status(): string {
            return root.describe();
        }
        // Revisa de nuevo ahora (sin notificación; el resultado, en status).
        function check(): string {
            root._notify = false;
            root.check();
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
        return missing.length === 0 ? "dependencies=ok" : `dependencies=missing ${missing.map(f => `${f.program}(${f.pkg})`).join(" ")}`; // i18n: no
    }
}
