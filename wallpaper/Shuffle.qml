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

    readonly property var modes: ["5m", "15m", "30m", "1h", "3h", "off"]
    readonly property var duraciones: ({
            "5m": 5 * 60000,
            "15m": 15 * 60000,
            "30m": 30 * 60000,
            "1h": 60 * 60000,
            "3h": 3 * 60 * 60000
        })

    property string mode: "off"
    readonly property bool active: mode in duraciones
    // Cuándo toca el próximo (ms de Date.now()), 0 si está apagado.
    property real proximoEn: 0

    // Para `status`.
    property int sorteos: 0
    property string ultimo: ""
    property string lastError: ""

    function esModo(m: string): bool {
        return modes.indexOf(m) >= 0;
    }

    // Prende o apaga. Devuelve false si el modo no existe.
    function apply(m: string): bool {
        if (!esModo(m))
            return false;
        _aplicar(m);
        _guardar(m);
        return true;
    }

    function _aplicar(m: string) {
        mode = m;
        timer.stop();
        if (active) {
            timer.interval = duraciones[m];
            proximoEn = Date.now() + timer.interval;
            timer.start();
        } else {
            proximoEn = 0;
        }
    }

    // Elige y aplica uno. Devuelve la ruta puesta, o "" si no había con qué
    // (lista vacía, un solo fondo, selector abierto).
    function roll(): string {
        if (WallpaperPicker.open || WallpaperPicker.count < 2)
            return "";
        const puestos = new Set([Wallpaper.all].concat(Quickshell.screens.map(s => Wallpaper.fileOf(s.name))).map(f => Wallpaper.imageOf(f)));
        const candidatos = WallpaperPicker.items.filter(it => !puestos.has(it.path));
        if (candidatos.length === 0)
            return "";
        const elegido = candidatos[Math.floor(Math.random() * candidatos.length)];
        Wallpaper.set(elegido.path, "todos");
        sorteos += 1;
        ultimo = elegido.name;
        return elegido.path;
    }

    function describe(): string {
        const falta = active ? Math.max(0, Math.round((proximoEn - Date.now()) / 1000)) : 0;
        return `aleatorio=${mode}${active ? ` proximo=${falta}s` : ""} sorteos=${sorteos} ultimo=${ultimo || "-"}${lastError ? " error=" + lastError : ""}`;
    }

    Timer {
        id: timer

        repeat: true
        onTriggered: {
            root.proximoEn = Date.now() + interval;
            root.roll();
        }
    }

    // ~/.config/fondo/aleatorio: se lee al arrancar y cuando cambia por
    // fuera; se escribe con un proceso aparte, sin bloquear.
    FileView {
        path: Wallpaper.dir + "aleatorio"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const m = text().trim();
            if (root.esModo(m) && m !== root.mode)
                root._aplicar(m);
        }
        onLoadFailed: error => {
            if (error !== FileViewError.FileNotFound)
                console.warn("Aleatorio: no se pudo leer:", FileViewError.toString(error));
        }
    }

    function _guardar(m: string) {
        writer.command = ["bash", "-c", 'mkdir -p "$1" && printf "%s\\n" "$2" > "$1/aleatorio"', "aleatorio", Wallpaper.dir, m]; // i18n: no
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
