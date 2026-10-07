pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

// El audio real: las salidas (sinks) de PipeWire, cuál es la de defecto, y el
// volumen y el mute de esa. La vista (VolumeControl, la ruedita de
// MaquetaWindow, OutputPicker) solo lee de acá y pide cambios por función;
// nunca corre comandos.
//
// Qué viene de dónde (trampas del mixer viejo, ~/.local/state/pa/ref/audio-diseno.md §1):
//   - Las salidas y su volumen: Quickshell.Services.Pipewire. El volumen y
//     el mute de un nodo solo se actualizan si el nodo está en un
//     PwObjectTracker, así que todas las salidas están en uno.
//   - La salida por defecto: `pactl get-default-sink`, releída con cada
//     evento "on server" de `pactl subscribe`. Pipewire.defaultAudioSink se
//     queda clavado después de la primera lectura; solo sirve de respaldo
//     hasta que pactl contesta.
//   - Elegir salida: `pactl set-default-sink` y mover con
//     `pactl move-sink-input` solo los streams que estaban en la salida por
//     defecto vieja (sin eso lo que ya suena sigue en la vieja); los que
//     estaban a propósito en otra salida se quedan donde están. Mientras pactl no confirme, `forced` hace de valor
//     optimista: vence al segundo.
//   - Fijadas y ocultas: ~/.config/shell/audio.json, por node.name, con la
//     etiqueta guardada para que una fijada desenchufada se siga mostrando
//     (en gris, ver OutputPicker).
Singleton {
    id: root

    // --- Salidas -----------------------------------------------------------

    // Las salidas reales, ordenadas por etiqueta. Sin fantasmas (ver `ghost`).
    property list<PwNode> sinks: []
    // Alguna salida ya llegó de PipeWire.
    readonly property bool ready: sinks.length > 0

    // Nodos que no son salidas de verdad: AudioRelay, Sunshine, combos y el
    // silencio de Auris.
    function ghost(name: string): bool {
        return name.startsWith("audiorelay") || name.startsWith("sink-sunshine") || name.startsWith("combo_") || name === "auris_silencio";
    }

    // Lo que sobra del nombre que pone ALSA: "HyperX Cloud Flight S Analog
    // Stereo" queda "HyperX Cloud Flight S".
    function podar(text: string): string {
        return text.replace(/\b(Analog Stereo|Digital Stereo|High Definition Audio|Audio Controller|Controller|Stereo|Analog)\b/g, "").replace(/\([^)]*\)/g, "").replace(/\s+/g, " ").trim();
    }

    // El nombre para mostrar: la descripción podada si entra, si no el apodo.
    function labelOf(node: PwNode): string {
        const desc = podar(node.description ?? "");
        if (desc.length > 0 && desc.length <= 24)
            return desc;
        const nick = podar(node.nickname ?? "");
        return nick || desc || node.name;
    }

    // El ícono de una salida por su nombre: "monitor", "headphones" o "speaker".
    function iconFor(name: string): string {
        const n = name.toLowerCase();
        if (n.includes("hdmi") || n.includes("displayport") || n.includes("dp-"))
            return "monitor";
        if (n.includes("usb") || n.includes("bluez") || n.includes("headset"))
            return "headphones";
        return "speaker";
    }

    function sortKey(node: PwNode): string {
        return (labelOf(node) + " " + node.name).toLowerCase();
    }

    function rebuild() {
        const all = Pipewire.nodes.values;
        const out = [];
        for (let i = 0; i < all.length; i++) {
            const n = all[i];
            if (!n.isSink || n.isStream || !n.audio || !n.name || ghost(n.name))
                continue;
            out.push(n);
        }
        out.sort((a, b) => sortKey(a).localeCompare(sortKey(b)));
        sinks = out;
        if (configured)
            rememberLabels();
    }

    Connections {
        target: Pipewire.nodes
        function onValuesChanged() {
            root.rebuild();
            // Nombre y descripción pueden llegar un poco después que el nodo.
            settle.restart();
        }
    }
    Timer {
        id: settle
        interval: 500
        onTriggered: root.rebuild()
    }
    Component.onCompleted: rebuild()

    // Sin esto el volumen y el mute de los nodos no se actualizan.
    PwObjectTracker {
        objects: root.sinks
    }

    // --- Salida por defecto ---------------------------------------------------

    // Lo que dijo pactl la última vez.
    property string pactlDefault: ""
    // Valor optimista después de setDefault, hasta que pactl confirme o pase
    // un segundo.
    property string forced: ""
    property real forcedAt: 0
    readonly property int forcedTtlMs: 1000

    readonly property string defaultName: forced || pactlDefault || (Pipewire.defaultAudioSink?.name ?? "")
    readonly property PwNode defaultSink: findSink(defaultName)

    function findSink(name: string): PwNode {
        for (let i = 0; i < sinks.length; i++) {
            if (sinks[i].name === name)
                return sinks[i];
        }
        return null;
    }

    function readDefault() {
        if (defaultReader.running)
            return;
        defaultReader.startedAt = Date.now();
        defaultReader.running = true;
    }

    Process {
        id: defaultReader
        property real startedAt: 0
        command: ["pactl", "get-default-sink"]
        stdout: StdioCollector {
            onStreamFinished: {
                const name = text.trim();
                if (name)
                    root.pactlDefault = name;
                // El optimista se suelta cuando pactl confirma, o cuando la
                // lectura ya arrancó después de que venció.
                if (root.forced && (name === root.forced || defaultReader.startedAt > root.forcedAt + root.forcedTtlMs))
                    root.forced = "";
            }
        }
    }

    // Cada cambio del servidor (default, nuevo sink...) relee el default.
    Process {
        id: subscriber
        command: ["pactl", "subscribe"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                if (line.indexOf("on server") >= 0)
                    root.readDefault();
            }
        }
        onExited: {
            console.warn("Audio: pactl subscribe terminó, se reintenta en 5 s");
            resubscribe.restart();
        }
    }
    Timer {
        id: resubscribe
        interval: 5000
        onTriggered: subscriber.running = true
    }
    Connections {
        target: Pipewire
        function onDefaultAudioSinkChanged() {
            root.readDefault();
        }
    }
    Component.onDestruction: subscriber.running = false

    // Veces que se pidió cambiar la salida y el último comando, para `status`.
    property int sets: 0
    property string lastCommand: ""

    // Cambia la salida por defecto y lleva a la nueva lo que sonaba en la
    // vieja. Si todavía hay una mudanza en curso (elegir dos veces seguidas),
    // se muda desde todas las de la racha: parte de los streams pudo no haber
    // llegado a la del medio.
    function setDefault(name: string): bool {
        if (!name || name === defaultName && !forced)
            return false;
        moveFrom = (moving() ? moveFrom : []).concat(defaultName ? [defaultName] : []);
        forced = name;
        forcedAt = Date.now();
        sets += 1;
        lastCommand = `pactl set-default-sink ${name}`;
        console.log(`Audio: ${lastCommand}`);
        setter.target = name;
        setter.running = false;
        setter.command = ["pactl", "set-default-sink", name];
        setter.running = true;
        expire.restart();
        return true;
    }

    Process {
        id: setter
        property string target: ""
        onExited: code => {
            if (code !== 0) {
                console.warn(`Audio: set-default-sink ${target} falló (${code})`);
                root.forced = "";
                return;
            }
            sinksReader.running = false;
            sinksReader.running = true;
            root.readDefault();
        }
    }
    // Al vencer el optimista, otra lectura lo suelta si pactl no lo confirmó.
    Timer {
        id: expire
        interval: root.forcedTtlMs + 50
        onTriggered: root.readDefault()
    }

    // Streams que no se mueven: las sondas de Wine y las patas de un combo.
    function isProbe(props: var): bool {
        const app = (props["application.name"] ?? "").toLowerCase();
        const media = (props["media.name"] ?? "").toLowerCase();
        return app.includes("winepulse") || media.includes("device refresh");
    }
    function isComboLeg(props: var): bool {
        const node = props["node.name"] ?? "";
        return node.startsWith("pata__") || node.startsWith("output.combo_") || node.startsWith("output.loopback-");
    }

    // Las salidas de las que se mudan los streams (node.name) y sus índices
    // de pulse, que es lo que trae cada sink-input en `sink` (no es el id de
    // PipeWire, así que se buscan en `pactl list sinks`).
    property var moveFrom: []
    property var moveFromIndex: []
    function moving(): bool {
        return setter.running || sinksReader.running || inputsReader.running || mover.running || moveQueue.length > 0;
    }

    Process {
        id: sinksReader
        command: ["pactl", "-f", "json", "list", "sinks"]
        stdout: StdioCollector {
            onStreamFinished: {
                let list = [];
                try {
                    list = JSON.parse(text);
                } catch (e) {
                    console.warn("Audio: no se pudo leer sinks:", e);
                    return;
                }
                root.moveFromIndex = list.filter(s => s.name !== setter.target && root.moveFrom.includes(s.name)).map(s => s.index);
                if (root.moveFromIndex.length === 0)
                    return;
                inputsReader.running = false;
                inputsReader.running = true;
            }
        }
    }

    Process {
        id: inputsReader
        command: ["pactl", "-f", "json", "list", "sink-inputs"]
        stdout: StdioCollector {
            onStreamFinished: {
                let list = [];
                try {
                    list = JSON.parse(text);
                } catch (e) {
                    console.warn("Audio: no se pudo leer sink-inputs:", e);
                    return;
                }
                for (const input of list) {
                    if (!root.moveFromIndex.includes(input.sink))
                        continue;
                    const props = input.properties ?? {};
                    if (root.isProbe(props) || root.isComboLeg(props))
                        continue;
                    root.moveQueue.push(input.index);
                }
                root.moveNext();
            }
        }
    }

    // Los move-sink-input van de a uno, cada uno en su proceso.
    property var moveQueue: []
    function moveNext() {
        if (mover.running || moveQueue.length === 0)
            return;
        const index = moveQueue.shift();
        mover.command = ["pactl", "move-sink-input", String(index), setter.target];
        mover.running = true;
    }
    Process {
        id: mover
        onExited: code => {
            if (code !== 0)
                console.warn(`Audio: ${command.join(" ")} falló (${code})`);
            root.moveNext();
        }
    }

    // --- Volumen y mute de la salida por defecto ----------------------------

    // De 0 a 1. Copia local: cambia en el acto al pedirlo (UI optimista) y
    // sigue al nodo cuando este avisa.
    property real volume: 0
    property bool muted: false
    // Lo que mueve un paso de ruedita.
    readonly property real volumeStep: 0.05
    readonly property PwNodeAudio audio: defaultSink?.audio ?? null

    onAudioChanged: pull()
    Connections {
        target: root.audio
        function onVolumeChanged() { root.pull(); }
        function onMutedChanged() { root.pull(); }
    }
    function pull() {
        if (!audio)
            return;
        volume = Math.max(0, Math.min(1, audio.volume));
        muted = audio.muted;
    }

    function setVolume(v: real) {
        const clamped = Math.max(0, Math.min(1, v));
        volume = clamped;
        if (audio)
            audio.volume = clamped;
    }
    function setMuted(on: bool) {
        muted = on;
        mutes += 1;
        if (audio)
            audio.muted = on;
    }
    // El click en el parlante de la pastilla: silencia o devuelve TODO lo que
    // suena (la salida por defecto). Optimista: `muted` cambia en el acto y
    // el nodo confirma por `pull()` cuando PipeWire avisa.
    function toggleMuted() {
        setMuted(!muted);
    }
    // Veces que se pidió un mute o unmute (para `status`).
    property int mutes: 0

    // La ruedita: cada paso lleva a la siguiente marca de la grilla de
    // volumeStep (como el mixer viejo), así 0,47 sube a 0,50 y no a 0,52.
    // El touchpad manda fracciones: se acumulan hasta un paso entero.
    property real _wheelAcc: 0
    function nudgeVolume(steps: real) {
        _wheelAcc += steps;
        const whole = Math.trunc(_wheelAcc);
        if (whole === 0)
            return;
        _wheelAcc -= whole;
        const n = volume / volumeStep;
        const target = whole > 0 ? (Math.floor(n + 1e-6) + whole) * volumeStep : (Math.ceil(n - 1e-6) + whole) * volumeStep;
        setVolume(Math.round(target * 100) / 100);
    }

    // --- Fijadas y ocultas (persistidas) -------------------------------------

    readonly property string configDir: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/shell"
    readonly property string configPath: configDir + "/audio.json"
    // Hay archivo. Sin archivo, todas las salidas enchufadas cuentan como
    // fijadas; el primer cambio escribe eso más el cambio.
    property bool configured: false
    property list<string> pinned: []
    property list<string> hidden: []
    // Etiqueta guardada por nombre, para las fijadas que no están.
    property var labels: ({})
    property int saves: 0
    signal saved()

    Process {
        id: mkdir
        command: ["mkdir", "-p", root.configDir]
        running: true
    }
    FileView {
        id: file
        path: root.configPath
        watchChanges: true
        // Sin archivo todavía no es un error: se avisa acá abajo.
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.parseConfig(text())
        onLoadFailed: error => {
            if (error !== FileViewError.FileNotFound)
                console.warn("Audio: no se pudo leer audio.json:", FileViewError.toString(error));
        }
        onSaved: {
            root.saves += 1;
            root.saved();
        }
        onSaveFailed: error => console.warn("Audio: no se pudo guardar audio.json:", FileViewError.toString(error))
    }

    function parseConfig(text: string) {
        let data = null;
        try {
            data = JSON.parse(text);
        } catch (e) {
            console.warn("Audio: audio.json roto:", e);
            return;
        }
        pinned = Array.isArray(data.pinned) ? data.pinned.filter(x => typeof x === "string") : [];
        hidden = Array.isArray(data.hidden) ? data.hidden.filter(x => typeof x === "string") : [];
        labels = data.labels && typeof data.labels === "object" ? data.labels : {};
        configured = true;
        rememberLabels();
    }

    function rememberLabels() {
        let changed = false;
        const next = Object.assign({}, labels);
        for (const s of sinks) {
            const l = labelOf(s);
            if (next[s.name] !== l) {
                next[s.name] = l;
                changed = true;
            }
        }
        if (changed)
            labels = next;
    }

    // Antes del primer cambio: lo de hoy (todas fijadas) pasa a ser explícito.
    function ensureConfigured() {
        if (configured)
            return;
        pinned = sinks.map(s => s.name);
        hidden = [];
        configured = true;
        rememberLabels();
    }

    function save() {
        file.setText(JSON.stringify({ pinned: pinned, hidden: hidden, labels: labels }, null, 2) + "\n");
    }

    function isPinned(name: string): bool {
        return configured ? pinned.indexOf(name) >= 0 : findSink(name) !== null;
    }
    function isHidden(name: string): bool {
        return hidden.indexOf(name) >= 0;
    }
    function setPinned(name: string, on: bool) {
        ensureConfigured();
        const list = pinned.filter(n => n !== name);
        if (on)
            list.push(name);
        pinned = list;
        save();
    }
    function setHidden(name: string, on: bool) {
        ensureConfigured();
        const list = hidden.filter(n => n !== name);
        if (on)
            list.push(name);
        hidden = list;
        save();
    }
    function togglePinned(name: string) {
        setPinned(name, !isPinned(name));
    }
    function toggleHidden(name: string) {
        setHidden(name, !isHidden(name));
    }

    // Todas las salidas que el selector puede mostrar: las enchufadas más
    // las fijadas que no están (live: false), ordenadas por etiqueta.
    //   { name, label, icon, live, pinned, hidden, active }
    readonly property var entries: {
        const out = [];
        const seen = new Set();
        for (const s of sinks) {
            seen.add(s.name);
            out.push({ name: s.name, label: labelOf(s), icon: iconFor(s.name), live: true, pinned: isPinned(s.name), hidden: isHidden(s.name), active: s.name === defaultName });
        }
        for (const name of pinned) {
            if (seen.has(name))
                continue;
            out.push({ name: name, label: labels[name] ?? name, icon: iconFor(name), live: false, pinned: true, hidden: isHidden(name), active: false });
        }
        out.sort((a, b) => (a.label + " " + a.name).toLowerCase().localeCompare((b.label + " " + b.name).toLowerCase()));
        return out;
    }

    function describe(): string {
        const list = sinks.map(s => `${s.name === defaultName ? "*" : ""}${s.name}(${labelOf(s)})`).join(" ");
        return `salidas=${sinks.length} default=${defaultName || "-"} pactl=${pactlDefault || "-"} forzado=${forced || "-"} volumen=${volume.toFixed(2)} mute=${muted} mutes=${mutes} fijadas=${pinned.length} ocultas=${hidden.length} config=${configured} guardadas=${saves} cambios=${sets} ultimo=${lastCommand || "-"} lista=[${list}]`;
    }
}
