pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Fondo aleatorio: cada tanto elige al azar uno de los de Fondos.items
// (imágenes y videos, distinto de los que están puestos) y lo aplica igual
// en todos los monitores, por el mismo camino que Enter en el selector
// (Fondo.poner(ruta, "todos")). El intervalo dura entre reinicios: vive en
// ~/.config/fondo/aleatorio (Fondo.dir), una línea con "5m", "15m", "30m",
// "1h", "3h" u "off", al lado de los archivos que ya usa el fondo.
//
//     Aleatorio.poner("15m")    prende con ese intervalo (y lo guarda)
//     Aleatorio.poner("off")    lo apaga
//     Aleatorio.sortear()       cambia el fondo ya, sin esperar
//
// Si el selector está abierto, el turno se saltea (no se le cambia el fondo
// bajo los dedos); el próximo llega a su hora.
Singleton {
    id: root

    readonly property var modos: ["5m", "15m", "30m", "1h", "3h", "off"]
    readonly property var duraciones: ({
            "5m": 5 * 60000,
            "15m": 15 * 60000,
            "30m": 30 * 60000,
            "1h": 60 * 60000,
            "3h": 3 * 60 * 60000
        })

    property string modo: "off"
    readonly property bool activo: modo in duraciones
    // Cuándo toca el próximo (ms de Date.now()), 0 si está apagado.
    property real proximoEn: 0

    // Para `status`.
    property int sorteos: 0
    property string ultimo: ""
    property string lastError: ""

    function esModo(m: string): bool {
        return modos.indexOf(m) >= 0;
    }

    // Prende o apaga. Devuelve false si el modo no existe.
    function poner(m: string): bool {
        if (!esModo(m))
            return false;
        _aplicar(m);
        _guardar(m);
        return true;
    }

    function _aplicar(m: string) {
        modo = m;
        timer.stop();
        if (activo) {
            timer.interval = duraciones[m];
            proximoEn = Date.now() + timer.interval;
            timer.start();
        } else {
            proximoEn = 0;
        }
    }

    // Elige y aplica uno. Devuelve la ruta puesta, o "" si no había con qué
    // (lista vacía, un solo fondo, selector abierto).
    function sortear(): string {
        if (Fondos.open || Fondos.count < 2)
            return "";
        const puestos = new Set([Fondo.todos].concat(Quickshell.screens.map(s => Fondo.fileOf(s.name))).map(f => Fondo.imageOf(f)));
        const candidatos = Fondos.items.filter(it => !puestos.has(it.path));
        if (candidatos.length === 0)
            return "";
        const elegido = candidatos[Math.floor(Math.random() * candidatos.length)];
        Fondo.poner(elegido.path, "todos");
        sorteos += 1;
        ultimo = elegido.name;
        return elegido.path;
    }

    function describe(): string {
        const falta = activo ? Math.max(0, Math.round((proximoEn - Date.now()) / 1000)) : 0;
        return `aleatorio=${modo}${activo ? ` proximo=${falta}s` : ""} sorteos=${sorteos} ultimo=${ultimo || "-"}${lastError ? " error=" + lastError : ""}`;
    }

    Timer {
        id: timer

        repeat: true
        onTriggered: {
            root.proximoEn = Date.now() + interval;
            root.sortear();
        }
    }

    // ~/.config/fondo/aleatorio: se lee al arrancar y cuando cambia por
    // fuera; se escribe con un proceso aparte, sin bloquear.
    FileView {
        path: Fondo.dir + "aleatorio"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const m = text().trim();
            if (root.esModo(m) && m !== root.modo)
                root._aplicar(m);
        }
        onLoadFailed: error => {
            if (error !== FileViewError.FileNotFound)
                console.warn("Aleatorio: no se pudo leer:", FileViewError.toString(error));
        }
    }

    function _guardar(m: string) {
        writer.command = ["bash", "-c", 'mkdir -p "$1" && printf "%s\\n" "$2" > "$1/aleatorio"', "aleatorio", Fondo.dir, m]; // i18n: no
        writer.running = true;
    }
    Process {
        id: writer

        stderr: StdioCollector {
            onStreamFinished: root.lastError = text.trim()
        }
        onExited: code => {
            if (code !== 0)
                console.warn(`Aleatorio: no se pudo guardar (${code}): ${root.lastError}`);
        }
    }
}
