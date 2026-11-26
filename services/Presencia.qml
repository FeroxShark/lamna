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
// Se cambia solo esa clave y se escribe atómico (tmp + rename, en un python3
// aparte que relee el archivo justo antes: no pisa lo que presencia cambió), con el resto
// del archivo intacto. Sin archivo se muestra 45 y no se crea hasta que se
// cambia el valor (entonces, solo con esa clave). Si el archivo está roto o
// no se puede leer, no se escribe: se perderían las otras claves.
Singleton {
    id: root

    readonly property string _presenceEnv: Quickshell.env("SHELL_PRESENCE_CONFIG") || Quickshell.env("SHELL_PRESENCIA_CONFIG") || "" // lang-check: no
    readonly property string path: _presenceEnv || (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/presencia/config"

    readonly property int def: 45
    readonly property int min: 5
    readonly property int max: 240
    readonly property var steps: [5, 10, 15, 20, 30, 45, 60, 90, 120, 240]

    property int ausenteMin: def
    // El archivo existe y es un JSON que se puede reescribir.
    property bool _loaded: false
    property bool _missing: true
    property string lastError: ""
    // Ya se miró el archivo (esté o no) y si existe: con presencia, el
    // apagado de pantalla lo cumple su modo ausente (services/Reposo).
    property bool leido: false
    readonly property bool existe: leido && !_missing

    function setAusente(value: int): bool {
        if (!Number.isInteger(value) || value < min || value > max) {
            lastError = `ausente_min: un entero de ${min} a ${max}`; // i18n: no
            return false;
        }
        if (!_loaded && !_missing) {
            lastError = `${path} no se pudo leer: no se escribe`; // i18n: no
            return false;
        }
        lastError = "";
        ausenteMin = value;
        // Se relee al escribir (en otro proceso): lo que presencia cambió
        // recién no se pisa. Cambios seguidos se encolan: va el último.
        _pending = value;
        if (!writer.running)
            _write();
        return true;
    }
    function step(dir: int): bool {
        const v = ausenteMin;
        const list = dir > 0 ? steps.filter(s => s > v) : steps.filter(s => s < v).reverse();
        return list.length > 0 && setAusente(list[0]);
    }

    property int _pending: 0
    property int _written: 0
    function _write() {
        _written = _pending;
        writer.exec(["python3", "-c", writer.script, path, String(_written)]);
    }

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
        _loaded = true;
        _missing = false;
        const v = data.ausente_min;
        ausenteMin = Number.isInteger(v) && v >= min && v <= max ? v : def;
    }

    Process {
        id: writer

        readonly property string script: "import json,os,sys,tempfile\n" + "p,v=sys.argv[1],int(sys.argv[2])\n" + "try:\n d=json.load(open(p))\nexcept FileNotFoundError:\n d={}\n" + "if not isinstance(d,dict): sys.exit('no es un objeto JSON')\n" + "d['ausente_min']=v\n" + "os.makedirs(os.path.dirname(p) or '/',exist_ok=True)\n" + "f,t=tempfile.mkstemp(dir=os.path.dirname(p) or '/',prefix='.config.')\n" + "with os.fdopen(f,'w') as o: json.dump(d,o,indent=2,ensure_ascii=False); o.write('\\n')\n" + "try: os.chmod(t,os.stat(p).st_mode&0o777)\nexcept FileNotFoundError: os.chmod(t,0o644)\n" + "os.replace(t,p)\n" // i18n: no

        stderr: StdioCollector {
            id: writerErr
        }
        onExited: code => {
            if (code !== 0) {
                root.lastError = writerErr.text.trim() || `python3 salió con ${code}`; // i18n: no
                console.warn("Presencia: no se pudo guardar", root.path, root.lastError);
                file.reload();
                return;
            }
            if (root._pending !== root._written)
                root._write();
            else
                file.reload();
        }
    }
    FileView {
        id: file

        path: root.path
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            root.parse(text());
            root.leido = true;
        }
        onLoadFailed: error => {
            root._loaded = false;
            root._missing = error === FileViewError.FileNotFound;
            root.ausenteMin = root.def;
            root.leido = true;
            if (!root._missing)
                console.warn("Presencia: no se pudo leer", root.path, FileViewError.toString(error));
        }
    }
}
