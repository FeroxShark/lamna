pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// El modo ausente del proyecto presencia (apaga las pantallas y libera la
// GPU): los minutos sin input los lee presencia de ~/.config/presencia/config
// (JSON, clave "ausente_min", entero de 5 a 240), no ajustes.json.
// SHELL_PRESENCIA_CONFIG apunta a otro archivo: una instancia de prueba no
// pisa lo de Ferox.
//
// Se cambia solo esa clave y se escribe atómico (tmp + rename), con el resto
// del archivo intacto. Sin archivo se muestra 45 y no se crea hasta que se
// cambia el valor (entonces, solo con esa clave). Si el archivo está roto o
// no se puede leer, no se escribe: se perderían las otras claves.
Singleton {
    id: root

    readonly property string path: Quickshell.env("SHELL_PRESENCIA_CONFIG") || (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/presencia/config"

    readonly property int def: 45
    readonly property int min: 5
    readonly property int max: 240
    readonly property var steps: [5, 10, 15, 20, 30, 45, 60, 90, 120, 240]

    property int ausenteMin: def
    // El archivo existe y es un JSON que se puede reescribir.
    property bool _loaded: false
    property bool _missing: true
    property var _data: ({})
    property string lastError: ""

    function setAusente(value: int): bool {
        if (!Number.isInteger(value) || value < min || value > max) {
            lastError = `ausente_min: un entero de ${min} a ${max}`;
            return false;
        }
        if (!_loaded && !_missing) {
            lastError = `${path} no se pudo leer: no se escribe`;
            return false;
        }
        lastError = "";
        const next = Object.assign({}, _loaded ? _data : {});
        next.ausente_min = value;
        _data = next;
        ausenteMin = value;
        _pending = JSON.stringify(next, null, 2) + "\n";
        if (_missing)
            mkdir.running = true;
        else
            file.setText(_pending);
        return true;
    }
    function step(dir: int): bool {
        const v = ausenteMin;
        const list = dir > 0 ? steps.filter(s => s > v) : steps.filter(s => s < v).reverse();
        return list.length > 0 && setAusente(list[0]);
    }

    property string _pending: ""

    function parse(text: string) {
        let data = null;
        try {
            data = JSON.parse(text);
        } catch (e) {
            data = null;
        }
        if (!data || typeof data !== "object" || Array.isArray(data)) {
            console.warn("Presencia: config roto, no se toca:", path);
            _loaded = false;
            _missing = false;
            ausenteMin = def;
            return;
        }
        _data = data;
        _loaded = true;
        _missing = false;
        const v = data.ausente_min;
        ausenteMin = Number.isInteger(v) && v >= min && v <= max ? v : def;
    }

    // La carpeta puede no existir todavía: se crea antes del primer guardado.
    Process {
        id: mkdir

        command: ["mkdir", "-p", root.path.slice(0, root.path.lastIndexOf("/")) || "/"]
        onExited: file.setText(root._pending)
    }
    FileView {
        id: file

        path: root.path
        watchChanges: true
        atomicWrites: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.parse(text())
        onLoadFailed: error => {
            root._loaded = false;
            root._missing = error === FileViewError.FileNotFound;
            root.ausenteMin = root.def;
            if (!root._missing)
                console.warn("Presencia: no se pudo leer", root.path, FileViewError.toString(error));
        }
        onSaved: {
            root._missing = false;
            root._loaded = true;
        }
        onSaveFailed: error => {
            root.lastError = FileViewError.toString(error);
            console.warn("Presencia: no se pudo guardar", root.path, root.lastError);
        }
    }
}
