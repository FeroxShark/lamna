pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The away mode of the presencia project (turns off the screens and frees the
// GPU): presencia reads the idle minutes from ~/.config/presencia/config
// (JSON, key "ausente_min", integer from 5 to 240), not from settings.json.
// SHELL_PRESENCE_CONFIG points to another file: a test instance does not
// overwrite Ferox's.
//
// Only that key is changed and it is written atomically (tmp + rename, in a
// separate python3 that re-reads the file right before: it does not overwrite
// what presencia changed), leaving the rest of the file intact. Without a file
// 45 is shown and it is not created until the value changes (then, with only
// that key). If the file is broken or unreadable, nothing is written: the
// other keys would be lost.
Singleton {
    id: root

    readonly property string _presenceEnv: Quickshell.env("SHELL_PRESENCE_CONFIG") || Quickshell.env("SHELL_PRESENCIA_CONFIG") || "" // lang-check: no
    readonly property string path: _presenceEnv || (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/presencia/config"

    readonly property int def: 45
    readonly property int min: 5
    readonly property int max: 240
    readonly property var steps: [5, 10, 15, 20, 30, 45, 60, 90, 120, 240]

    property int awayMin: def
    // The file exists and is a JSON that can be rewritten.
    property bool _loaded: false
    property bool _missing: true
    property string lastError: ""
    // The file has been checked (present or not) and whether it exists: with
    // presence, its away mode turns the screen off (services/Idle).
    property bool loaded: false
    readonly property bool exists: loaded && !_missing

    function setAway(value: int): bool {
        if (!Number.isInteger(value) || value < min || value > max) {
            lastError = `ausente_min: an integer from ${min} to ${max}`; // i18n: no
            return false;
        }
        if (!_loaded && !_missing) {
            lastError = `${path} could not be read: not writing`; // i18n: no
            return false;
        }
        lastError = "";
        awayMin = value;
        // Re-read on writing (in another process): what presencia just changed is not
        // overwritten. Consecutive changes are queued: the last one goes.
        _pending = value;
        if (!writer.running)
            _write();
        return true;
    }
    function step(dir: int): bool {
        const v = awayMin;
        const list = dir > 0 ? steps.filter(s => s > v) : steps.filter(s => s < v).reverse();
        return list.length > 0 && setAway(list[0]);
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
            console.warn("Presence: broken config, leaving it alone:", path);
            _loaded = false;
            _missing = false;
            awayMin = def;
            return;
        }
        _loaded = true;
        _missing = false;
        const v = data.ausente_min;
        awayMin = Number.isInteger(v) && v >= min && v <= max ? v : def;
    }

    Process {
        id: writer

        readonly property string script: "import json,os,sys,tempfile\n" + "p,v=sys.argv[1],int(sys.argv[2])\n" + "try:\n d=json.load(open(p))\nexcept FileNotFoundError:\n d={}\n" + "if not isinstance(d,dict): sys.exit('not a JSON object')\n" + "d['ausente_min']=v\n" + "os.makedirs(os.path.dirname(p) or '/',exist_ok=True)\n" + "f,t=tempfile.mkstemp(dir=os.path.dirname(p) or '/',prefix='.config.')\n" + "with os.fdopen(f,'w') as o: json.dump(d,o,indent=2,ensure_ascii=False); o.write('\\n')\n" + "try: os.chmod(t,os.stat(p).st_mode&0o777)\nexcept FileNotFoundError: os.chmod(t,0o644)\n" + "os.replace(t,p)\n" // i18n: no

        stderr: StdioCollector {
            id: writerErr
        }
        onExited: code => {
            if (code !== 0) {
                root.lastError = writerErr.text.trim() || `python3 exited with ${code}`; // i18n: no
                console.warn("Presence: could not save", root.path, root.lastError);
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
            root.loaded = true;
        }
        onLoadFailed: error => {
            root._loaded = false;
            root._missing = error === FileViewError.FileNotFound;
            root.awayMin = root.def;
            root.loaded = true;
            if (!root._missing)
                console.warn("Presence: could not read", root.path, FileViewError.toString(error));
        }
    }
}
