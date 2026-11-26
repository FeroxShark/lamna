pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import qs.services as Services

// El personaje del fondo, recortado, para el bloqueo (Ferox 2026-11-15,
// dirección A "Profundidad"): el reloj gigante del bloqueo va detrás del
// personaje. fondo/recorte.py saca la máscara en otro proceso (rembg en la
// CPU, con nice, ~1,5 s por fondo, una vez: queda en el caché) y mide cuánto
// del reloj taparía. Mira el fondo del principal (el del campo del bloqueo),
// solo si es una imagen: con un video el reloj va adelante. Sin rembg
// instalado (wallpaper/cutout-install.sh) no hace nada y el reloj va adelante.
//
//     Recorte.mascara(ruta, w, h)   la máscara (PNG con alfa, al tamaño con
//                                   que Qt carga el fondo) si el reloj va
//                                   detrás; "" si va adelante
//     Recorte.luz(ruta, w, h)       qué tan claro es el fondo detrás de los
//                                   números que se ven (0..1), o -1 si no se
//                                   sabe: decide el color del reloj
//     Recorte.describe()            estado para el IPC (fondos recorte)
Singleton {
    id: root

    readonly property string source: {
        const p = Wallpaper.fileOf(Services.Settings.mainScreenName);
        return p && !Wallpaper.isVideo(p) ? p : "";
    }
    readonly property ShellScreen screen: Quickshell.screens.find(s => s.name === Services.Settings.mainScreenName) ?? null
    readonly property string size: screen ? `${screen.width}x${screen.height}` : ""
    // Dónde va el reloj, para medir cuánto lo tapa el personaje: los mismos
    // tokens que usa BloqueoVista.
    readonly property string clock: `${Theme.lockHeroTop},${Theme.lockHeroSize},${Theme.lockHeroTracking}`
    // El reloj va detrás si el personaje tapa entre esto y esto de los
    // números: con menos es ruido del recorte (manchitas sobre el reloj); con
    // más no se leería la hora (la caja: el personaje ocupa todo el cuadro).
    readonly property real tapaMin: 0.03
    readonly property real tapaMax: 0.6
    readonly property string cacheDir: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/shell/recorte"

    // "ruta|WxH" → { mascara, tapa, sujeto } o { sin } o { error }.
    property var entries: ({})
    property string lastError: ""
    property int runs: 0
    property bool unavailable: false

    function mask(path: string, w: int, h: int): string {
        const e = entries[`${path}|${w}x${h}`];
        if (!e || !e.mascara)
            return "";
        return e.tapa >= tapaMin && e.tapa <= tapaMax ? e.mascara : "";
    }
    function light(path: string, w: int, h: int): real {
        const e = entries[`${path}|${w}x${h}`];
        if (!e || e.luz === undefined)
            return -1;
        // Con el reloj detrás, lo que tapa el personaje no cuenta.
        return mask(path, w, h) !== "" ? e.luz : e.luzTodo;
    }
    function describe(): string {
        const e = entries[`${source}|${size}`];
        const what = !source ? "sin fondo (o es un video)" : !e ? (proc.running ? "recortando" : "pendiente") : e.sin ? "sin rembg (wallpaper/cutout-install.sh)" : e.error ? `error ${e.error}` : `tapa=${e.tapa} sujeto=${e.sujeto} luz=${light(source, screen?.width ?? 0, screen?.height ?? 0)} reloj=${e.tapa >= tapaMin && e.tapa <= tapaMax ? "detrás" : "adelante"}${light(source, screen?.width ?? 0, screen?.height ?? 0) >= Theme.lockInkFrom ? " tinta=acento" : ""}`; // i18n: no
        return `recorte fondo=${source || "-"} tam=${size || "-"} ${what} corridas=${runs}`;
    }

    onSourceChanged: _run()
    onSizeChanged: _run()
    onClockChanged: {
        entries = {};
        _run();
    }
    Component.onCompleted: _run()

    function _run() {
        if (source === "" || size === "" || `${source}|${size}` in entries)
            return;
        // Si hay uno andando, al terminar vuelve acá y ve lo que falta.
        if (proc.running)
            return;
        runs++;
        proc.exec(["nice", "-n", "19", "python3", "-I", Quickshell.shellPath("wallpaper/cutout.py"), "--tam", size, "--reloj", clock, "--cache", cacheDir, source]);
    }

    Process {
        id: proc

        property string tam: ""
        property string target: ""

        onStarted: {
            tam = root.size;
            target = root.source;
        }
        // Sin respuesta (se cayó): queda anotado, así no se reintenta en
        // bucle; vuelve a probar con el próximo cambio de fondo.
        onExited: {
            const k = `${target}|${tam}`;
            if (!(k in root.entries)) {
                const c = Object.assign({}, root.entries);
                c[k] = { error: "salió sin respuesta" }; // i18n: no
                root.entries = c;
                root.lastError = c[k].error;
            }
            Qt.callLater(root._run);
        }
        stdout: SplitParser {
            onRead: line => {
                let d;
                try {
                    d = JSON.parse(line);
                } catch (e) {
                    root.lastError = `línea rara: ${line}`; // i18n: no
                    return;
                }
                if (!d.path)
                    return;
                const c = Object.assign({}, root.entries);
                c[`${d.path}|${proc.tam}`] = d;
                root.entries = c;
                root.unavailable = !!d.sin;
                root.lastError = d.error ?? "";
            }
        }
    }
}
