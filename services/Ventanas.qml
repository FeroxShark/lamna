pragma Singleton

import QtQuick
import QtQml
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Lo que se le hace a una ventana de Hyprland desde la pastilla: hoy,
// finalizar su proceso (el menú de click derecho de los íconos de los
// workspaces, maquetas/WindowMenu; pedido de Ferox 2026-10-11, para una app
// colgada).
//
//     Ventanas.titleOf("0x5585…")      "Mozilla Firefox" ("" si no está)
//     Ventanas.nameOf("0x5585…")       el título o, si no tiene, la app
//     Ventanas.finalizar("0x5585…")    SIGTERM a su pid; a los 2 s, SIGKILL
//
// Finalizar corre services/finalizar.py en otro proceso (nada de esto pasa
// en el hilo de UI): ahí se resuelve dirección -> pid con `hyprctl -j
// clients` en el momento, se manda SIGTERM a ESE pid y, si a los 2 s sigue
// vivo, SIGKILL. Nunca por nombre ni por patrón, nunca pid <= 1 ni el del
// shell (el script los rechaza; el porqué de cada chequeo está ahí).
//
// Ojo: se mata el proceso, no la ventana. Si la app tiene varias ventanas en
// un solo proceso (un navegador, kitty con --single-instance), se van todas.
Singleton {
    id: root

    readonly property string script: Quickshell.shellPath("services/finalizar.py")
    // Segundos entre SIGTERM y SIGKILL.
    readonly property real grace: 2
    // Cuántas a la vez; las que sobran esperan su turno.
    readonly property int slots: 4

    // Direcciones en curso (con SIGTERM mandado o por mandar) y en espera.
    property var running: []
    property var queued: []
    // Lo último que contestó el script y cuántas se pidieron, para `status`.
    property string lastResult: ""
    property int requests: 0

    // Terminó un pedido: `ok` si el proceso ya no está; `line` es lo que dijo
    // el script (`ok term pid=N`, `ok kill pid=N` o `error: motivo`).
    signal finished(string address, bool ok, string line)

    function hex(address: string): string {
        return address.startsWith("0x") ? address : "0x" + address;
    }

    // El título de la ventana, leído en el momento. Es una función y no un
    // dato del modelo a propósito: los títulos cambian todo el tiempo (una
    // terminal, un navegador) y no tienen que rearmar los workspaces.
    function titleOf(address: string): string {
        return find(address)?.title ?? "";
    }

    // Cómo se la nombra en el menú: el título o, si no tiene, el nombre de
    // la app (el de su .desktop, o la clase). "" si no está. Desde un
    // handler, nunca desde un binding (Applications.nameForClass).
    function nameOf(address: string): string {
        const tl = find(address);
        if (!tl)
            return "";
        const title = (tl.title ?? "").trim();
        if (title !== "")
            return title;
        const info = tl.lastIpcObject ?? {};
        return Applications.nameForClass(info.class || info.initialClass || tl.wayland?.appId || "");
    }

    // La ventana propia del shell con ese título (la del mezclador, la de
    // Discos): su dirección, o "" si Hyprland todavía no la informó. Por pid
    // y título: las dos comparten clase, y otra app puede llamarse igual.
    function own(title: string): string {
        const list = Hyprland.toplevels.values;
        for (let i = 0; i < list.length; i++) {
            if (list[i].title === title && (list[i].lastIpcObject?.pid ?? -1) === Quickshell.processId)
                return list[i].address;
        }
        return "";
    }
    // La ventana propia con ese título está en un workspace que se está
    // mostrando en su monitor. Mientras Hyprland no la informó, se la da por
    // visible. Sirve en un binding: cambia sola cuando la ventana o el
    // workspace cambian.
    function ownOnScreen(title: string): bool {
        const list = Hyprland.toplevels.values;
        for (let i = 0; i < list.length; i++) {
            if (list[i].title === title && (list[i].lastIpcObject?.pid ?? -1) === Quickshell.processId)
                return list[i].workspace?.active ?? true;
        }
        return true;
    }
    // Una ventana propia tomó el foco: se le piden a Hyprland los datos de
    // las ventanas. Los de una nueva (pid, clase) no vienen con ella, y sin
    // el pid `own` no la encuentra.
    function track() {
        Qt.callLater(Hyprland.refreshToplevels);
    }

    // La enfoca. Sin dirección todavía, por pid: alcanza mientras haya una
    // sola.
    function focusOwn(title: string) {
        const address = own(title);
        if (address !== "") {
            Hyprland.dispatch(`hl.dsp.focus({ window = "address:${hex(address)}" })`); // i18n: no
            return;
        }
        Hyprland.refreshToplevels();
        Hyprland.dispatch(`hl.dsp.focus({ window = "pid:${Quickshell.processId}" })`); // i18n: no
    }

    function find(address: string): var {
        const want = hex(address);
        const list = Hyprland.toplevels.values;
        for (let i = 0; i < list.length; i++) {
            if (hex(list[i].address) === want)
                return list[i];
        }
        return null;
    }

    function busy(address: string): bool {
        return running.indexOf(address) >= 0 || queued.indexOf(address) >= 0;
    }

    // Finaliza el proceso de la ventana `address`. Devuelve si lo pidió (una
    // dirección vacía o una que ya está en curso, no).
    function finalizar(address: string): bool {
        if (address === "")
            return false;
        const want = hex(address);
        if (busy(want))
            return false;
        requests += 1;
        queued = queued.concat([want]);
        pump();
        return true;
    }

    function pump() {
        for (let i = 0; i < pool.count && queued.length > 0; i++) {
            const proc = pool.objectAt(i);
            if (!proc || proc.running)
                continue;
            const address = queued[0];
            queued = queued.slice(1);
            running = running.concat([address]);
            proc.address = address;
            proc.command = ["python3", root.script, address, String(Quickshell.processId), String(root.grace)];
            console.log(`Ventanas: finalizar ${address}`);
            proc.running = true;
        }
    }

    function describe(): string {
        return `enCurso=${JSON.stringify(running)} enEspera=${JSON.stringify(queued)} pedidas=${requests} ultimo=${lastResult || "-"}`;
    }

    Instantiator {
        id: pool

        model: root.slots

        Process {
            id: proc

            property string address: ""
            property string line: ""

            stdout: StdioCollector {
                onStreamFinished: proc.line = text.trim()
            }
            onExited: code => {
                const address = proc.address;
                const line = proc.line || `error: finalizar.py terminó con código ${code}`; // i18n: no
                proc.line = "";
                root.running = root.running.filter(a => a !== address);
                root.lastResult = `${address} ${line}`;
                if (code === 0)
                    console.log(`Ventanas: ${address}: ${line}`);
                else
                    console.warn(`Ventanas: ${address}: ${line}`);
                root.finished(address, code === 0, line);
                root.pump();
            }
        }
    }
}
