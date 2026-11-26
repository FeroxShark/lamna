pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs.debug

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
        if (testSource)
            testSourceNode = Array.from(all).find(n => n.name === testSource && !n.isStream && !n.isSink && !!n.audio) ?? null;
        rebuildMixer(all);
        const src = [];
        for (let i = 0; i < all.length; i++) {
            const n = all[i];
            if (!n.isStream && !n.isSink && !!n.audio && !!n.name)
                src.push(n);
        }
        sourceNodes = src;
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
    Component.onCompleted: {
        rebuild();
        readDefault();
        readDefaultSource();
    }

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

    // Solo para probar en una instancia aparte: la salida que esta instancia
    // toma como la de defecto, sin tocar la del sistema (run.sh,
    // SHELL_AUDIO_SINK). Vacía = la real.
    readonly property string testSink: Quickshell.env("SHELL_AUDIO_SINK") ?? ""
    readonly property string defaultName: testSink || forced || pactlDefault || (Pipewire.defaultAudioSink?.name ?? "")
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
        // Envuelto: el hijo muere con el shell (ver services/pactl_subscribe.py).
        command: ["python3", "-I", Quickshell.shellPath("services/pactl_subscribe.py")]
        running: true
        stdout: SplitParser {
            onRead: line => {
                if (line.indexOf("on server") >= 0) { // i18n: no
                    root.readDefault();
                    root.readDefaultSource();
                }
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
        lastCommand = `pactl set-default-sink ${name}`; // i18n: no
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
        return app.includes("winepulse") || media.includes("device refresh"); // i18n: no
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

    // De 0 a volumeMax. Copia local: cambia en el acto al pedirlo (UI
    // optimista) y sigue al nodo cuando este avisa.
    property real volume: 0
    property bool muted: false
    // El volumen del nodo sin recortar: otra app puede pasar de volumeMax.
    property real level: 0
    // Tope de la salida por defecto desde el shell (Ferox 2026-10-07: hasta
    // 150 %). La ruedita, el slider de la pastilla y el del mixer llegan
    // hasta acá; pasando 1 se pinta de advertencia (Slider.warnAbove,
    // VolumeOsd). Las teclas de Hyprland van con `wpctl -l 1.5`.
    readonly property real volumeMax: 1.5
    // Lo que mueve un paso de ruedita.
    readonly property real volumeStep: 0.05
    readonly property PwNodeAudio audio: defaultSink?.audio ?? null

    // Cambió el volumen o el mute de la salida por defecto, venga de donde
    // venga (el teclado con wpctl, la ruedita, el slider, el mixer, otra
    // app): la barra muestra el aviso de volumen (maquetas/VolumeOsd). No
    // sale al cambiar de salida ni al arrancar: lo que el nodo nuevo trae no
    // es un cambio, y durante `settleMs` después de cambiar de nodo lo que
    // llegue tarde tampoco.
    signal adjusted()
    // Veces que salió `adjusted` (para `status`).
    property int adjustments: 0
    readonly property int settleMs: 1000
    property PwNodeAudio _seenAudio: null
    property real _seenVolume: 0
    property bool _seenMuted: false

    onAudioChanged: {
        pull();
        _seenAudio = audio;
        _seenVolume = audio?.volume ?? 0;
        _seenMuted = audio?.muted ?? false;
        settling.restart();
    }
    Timer {
        id: settling
        interval: root.settleMs
    }
    Connections {
        target: root.audio
        function onVolumeChanged() { root.pull(); root.notice(); }
        function onMutedChanged() { root.pull(); root.notice(); }
    }
    function pull() {
        if (!audio)
            return;
        level = Math.max(0, audio.volume);
        volume = Math.min(volumeMax, level);
        muted = audio.muted;
    }
    // Compara con lo último que dijo el mismo nodo: el valor optimista de
    // setVolume no cuenta, la confirmación del nodo sí.
    function notice() {
        if (!audio || audio !== _seenAudio)
            return;
        const changed = Math.abs(audio.volume - _seenVolume) > 1e-4 || audio.muted !== _seenMuted;
        _seenVolume = audio.volume;
        _seenMuted = audio.muted;
        if (!changed || settling.running)
            return;
        adjustments += 1;
        adjusted();
    }

    function setVolume(v: real) {
        const clamped = Math.max(0, Math.min(volumeMax, v));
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
    // Pasos enteros: las muescas las cuenta la vista (ui/WheelNotches).
    function nudgeVolume(whole: int) {
        if (whole === 0)
            return;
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
        onSaveFailed: error => console.warn("Audio: no se pudo guardar audio.json:", FileViewError.toString(error)) // i18n: no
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

    // --- Mixer: apps y micrófonos (audio-diseno.md §2 B) -----------------------

    // Los streams de las apps que suenan (isStream && isSink), sin las sondas
    // de Wine ni las patas de un combo, ORDENADOS POR NOMBRE: ordenados por
    // volumen las filas saltaban de lugar al mover una barra (mixer viejo).
    property list<PwNode> apps: []
    // Los micrófonos de verdad: entradas ALSA o Bluetooth, sin monitores
    // (los monitores de los sinks son streams de captura, no entradas).
    property list<PwNode> mics: []
    // Tope del volumen de una app (150 %) y de una placa (100 %).
    readonly property real appMax: 1.5
    readonly property real deviceMax: 1.0

    function isMic(node: PwNode): bool {
        return !node.isStream && !node.isSink && !!node.audio && !!node.name && (node.name.startsWith("alsa_input") || node.name.startsWith("bluez_input"));
    }
    function isApp(node: PwNode): bool {
        if (!node.isStream || !node.isSink || !node.audio || !node.name)
            return false;
        const props = node.properties ?? {};
        const name = node.name.toLowerCase();
        return !isProbe(props) && !isComboLeg(props) && !name.startsWith("winepulse") && !name.includes("device refresh") && !name.startsWith("pata__") && !name.startsWith("output.combo_") && !name.startsWith("output.loopback-"); // i18n: no
    }

    // El nombre de una app: lo que declara el stream, o la descripción.
    function appLabel(node: PwNode): string {
        const props = node.properties ?? {};
        return props["application.name"] || node.description || node.name || "?";
    }
    function appKey(node: PwNode): string {
        return (appLabel(node) + " " + node.name).toLowerCase();
    }

    // Ruta del ícono de una app: el que declara el stream, después el
    // binario (Spotify no declara icon-name pero el tema tiene "spotify"),
    // después el nombre en minúscula; si el tema no tiene ninguno, el
    // .desktop que Applications le adivina al binario. Caché por candidatos:
    // un ícono frío recorre el tema en disco (2 a 15 ms), se resuelve desde
    // un handler, nunca desde un binding.
    property var _appIcons: ({})
    function appIcon(node: PwNode): string {
        const props = node.properties ?? {};
        const binary = props["application.process.binary"] ?? "";
        const candidates = [props["application.icon-name"] ?? "", binary, appLabel(node).toLowerCase()].filter(c => c !== "");
        const key = candidates.join("|");
        if (_appIcons[key] === undefined) {
            _appIcons[key] = Debug.measure("audio.iconoApp", () => {
                for (const c of candidates) {
                    const path = Quickshell.iconPath(c, true);
                    if (path)
                        return path;
                }
                return Applications.iconForClass(binary || appLabel(node));
            });
        }
        return _appIcons[key];
    }

    function rebuildMixer(all: var) {
        const a = [];
        const m = [];
        for (let i = 0; i < all.length; i++) {
            const n = all[i];
            if (isApp(n))
                a.push(n);
            else if (isMic(n))
                m.push(n);
        }
        a.sort((x, y) => appKey(x).localeCompare(appKey(y)));
        m.sort((x, y) => sortKey(x).localeCompare(sortKey(y)));
        apps = a;
        mics = m;
    }

    // Sin esto el volumen y el mute de las apps y los micrófonos no se
    // actualizan. Se podría prender solo con el mixer abierto (mixerTracking)
    // pero entonces al abrir los valores llegan un instante después y cada
    // barra viaja desde 0: se rastrean siempre, son pocos nodos.
    property bool mixerTracking: true
    PwObjectTracker {
        objects: root.mixerTracking ? [...root.apps, ...root.mics] : []
    }

    // Volumen de un nodo cualquiera (app o placa), 0..max. UI optimista: el
    // nodo avisa después y la vista ya está ahí.
    function volumeOf(node: PwNode): real {
        return node?.audio ? Math.max(0, node.audio.volume) : 0;
    }
    function setNodeVolume(node: PwNode, v: real, max: real) {
        if (!node?.audio)
            return;
        node.audio.volume = Math.max(0, Math.min(max, v));
    }
    function setNodeMuted(node: PwNode, on: bool) {
        if (node?.audio)
            node.audio.muted = on;
    }
    function toggleNodeMuted(node: PwNode) {
        if (node?.audio)
            node.audio.muted = !node.audio.muted;
    }
    // La ruedita sobre una barra: a la siguiente marca de la grilla de
    // volumeStep (72 → 75 → 80), como nudgeVolume pero sobre cualquier nodo.
    function nudgeNode(node: PwNode, steps: int, max: real) {
        if (!node?.audio || steps === 0)
            return;
        const n = volumeOf(node) / volumeStep;
        const target = steps > 0 ? (Math.floor(n + 1e-6) + steps) * volumeStep : (Math.ceil(n - 1e-6) + steps) * volumeStep;
        setNodeVolume(node, Math.round(target * 100) / 100, max);
    }

    // --- Micrófono por defecto ------------------------------------------------

    // Misma mecánica que la salida: pactl manda, optimista que vence.
    property string pactlSource: ""
    property string forcedSource: ""
    property real forcedSourceAt: 0
    readonly property string defaultSourceName: forcedSource || pactlSource || (Pipewire.defaultAudioSource?.name ?? "")
    readonly property PwNode defaultSource: findMic(defaultSourceName)
    property int sourceSets: 0

    // Todas las fuentes de audio (no solo las placas de `mics`): el micrófono por
    // defecto puede ser virtual (deepfilter_mic, un filter-chain de PipeWire) y
    // sin ese respaldo el mute del micrófono por defecto nunca se enteraba
    // (el marco rojo no salía, 2026-11-16).
    property list<PwNode> sourceNodes: []

    function findMic(name: string): PwNode {
        for (let i = 0; i < mics.length; i++) {
            if (mics[i].name === name)
                return mics[i];
        }
        for (let i = 0; i < sourceNodes.length; i++) {
            if (sourceNodes[i].name === name)
                return sourceNodes[i];
        }
        return null;
    }

    function readDefaultSource() {
        if (sourceReader.running)
            return;
        sourceReader.startedAt = Date.now();
        sourceReader.running = true;
    }
    Process {
        id: sourceReader
        property real startedAt: 0
        command: ["pactl", "get-default-source"]
        stdout: StdioCollector {
            onStreamFinished: {
                const name = text.trim();
                if (name)
                    root.pactlSource = name;
                if (root.forcedSource && (name === root.forcedSource || sourceReader.startedAt > root.forcedSourceAt + root.forcedTtlMs))
                    root.forcedSource = "";
            }
        }
    }
    Connections {
        target: Pipewire
        function onDefaultAudioSourceChanged() {
            root.readDefaultSource();
        }
    }

    function setDefaultSource(name: string): bool {
        if (!name || name === defaultSourceName && !forcedSource)
            return false;
        forcedSource = name;
        forcedSourceAt = Date.now();
        sourceSets += 1;
        lastCommand = `pactl set-default-source ${name}`; // i18n: no
        console.log(`Audio: ${lastCommand}`);
        sourceSetter.running = false;
        sourceSetter.command = ["pactl", "set-default-source", name];
        sourceSetter.running = true;
        expireSource.restart();
        return true;
    }
    Process {
        id: sourceSetter
        onExited: code => {
            if (code !== 0) {
                console.warn(`Audio: ${command.join(" ")} falló (${code})`);
                root.forcedSource = "";
                return;
            }
            root.readDefaultSource();
        }
    }
    Timer {
        id: expireSource
        interval: root.forcedTtlMs + 50
        onTriggered: root.readDefaultSource()
    }

    // --- Mute del micrófono por defecto ----------------------------------------

    // Solo para probar en una instancia aparte, como SHELL_AUDIO_SINK: la
    // fuente que esta instancia toma como el micrófono (run.sh,
    // SHELL_AUDIO_SOURCE). Vacía = el de verdad.
    readonly property string testSource: Quickshell.env("SHELL_AUDIO_SOURCE") ?? ""
    property PwNode testSourceNode: null
    readonly property PwNode micNode: testSource ? testSourceNode : defaultSource
    readonly property PwNodeAudio micAudio: micNode?.audio ?? null
    // Copias del nodo (sin optimismo: acá nadie lo cambia).
    property bool micMuted: false
    property real micLevel: 0

    // Cambió el mute del micrófono por defecto, venga de donde venga: la
    // barra muestra el aviso de micrófono (maquetas/VolumeOsd, pedido de
    // Ferox 2026-10-07). Misma regla que `adjusted`: no sale al cambiar de
    // micrófono ni al arrancar, ni durante `settleMs` después. El volumen
    // del micrófono no avisa.
    signal micAdjusted()
    property int micAdjustments: 0
    property PwNodeAudio _seenMicAudio: null
    property bool _seenMicMuted: false

    PwObjectTracker {
        objects: root.micNode ? [root.micNode] : []
    }
    onMicAudioChanged: {
        pullMic();
        _seenMicAudio = micAudio;
        _seenMicMuted = micAudio?.muted ?? false;
        micSettling.restart();
    }
    Timer {
        id: micSettling
        interval: root.settleMs
    }
    Connections {
        target: root.micAudio
        function onVolumeChanged() { root.pullMic(); }
        function onMutedChanged() { root.pullMic(); root.noticeMic(); }
    }
    function pullMic() {
        if (!micAudio)
            return;
        micLevel = Math.max(0, micAudio.volume);
        micMuted = micAudio.muted;
    }
    function noticeMic() {
        if (!micAudio || micAudio !== _seenMicAudio)
            return;
        const changed = micAudio.muted !== _seenMicMuted;
        _seenMicMuted = micAudio.muted;
        if (!changed || micSettling.running)
            return;
        micAdjustments += 1;
        micAdjusted();
    }

    // El siguiente de la lista (para los cicladores del mixer): entre las
    // salidas fijadas y enchufadas, o entre los micrófonos.
    function nextSink(): string {
        const list = entries.filter(e => e.live && e.pinned && !e.hidden).map(e => e.name);
        if (list.length === 0)
            return "";
        const i = list.indexOf(defaultName);
        return list[(i + 1) % list.length];
    }
    function nextMic(): string {
        if (mics.length === 0)
            return "";
        const i = mics.findIndex(m => m.name === defaultSourceName);
        return mics[(i + 1) % mics.length].name;
    }

    function describeMixer(): string {
        const a = apps.map(n => `${appLabel(n)}:${Math.round(volumeOf(n) * 100)}${n.audio.muted ? "m" : ""}`).join(" ");
        const m = mics.map(n => `${n.name === defaultSourceName ? "*" : ""}${labelOf(n)}:${Math.round(volumeOf(n) * 100)}${n.audio.muted ? "m" : ""}`).join(" ");
        return `apps=${apps.length} mics=${mics.length} mic=${defaultSourceName || "-"} pactlMic=${pactlSource || "-"} forzadoMic=${forcedSource || "-"} cambiosMic=${sourceSets} listaApps=[${a}] listaMics=[${m}]`;
    }

    function describe(): string {
        const list = sinks.map(s => `${s.name === defaultName ? "*" : ""}${s.name}(${labelOf(s)})`).join(" ");
        return `salidas=${sinks.length} default=${defaultName || "-"} pactl=${pactlDefault || "-"} forzado=${forced || "-"} volumen=${volume.toFixed(2)} nivel=${level.toFixed(2)} mute=${muted} mutes=${mutes} ajustes=${adjustments}${testSink ? " prueba=" + testSink : ""} micMute=${micMuted} ajustesMic=${micAdjustments}${testSource ? " pruebaMic=" + testSource + (micAudio ? "" : "(sin nodo)") : ""} fijadas=${pinned.length} ocultas=${hidden.length} config=${configured} guardadas=${saves} cambios=${sets} ultimo=${lastCommand || "-"} lista=[${list}]`; // i18n: no
    }
}
