pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs.debug

// The real audio: PipeWire's outputs (sinks), which one is the default, and
// its volume and mute. The view (VolumeControl, the wheel on MaquetaWindow,
// OutputPicker) only reads from here and asks for changes by function; it
// never runs commands.
//
// Where each thing comes from (old mixer traps, ~/.local/state/pa/ref/audio-diseno.md §1):
//   - Outputs and their volume: Quickshell.Services.Pipewire. A node's
//     volume and mute only update if the node is in a PwObjectTracker, so
//     every output is in one.
//   - The default output: `pactl get-default-sink`, re-read on every
//     "on server" event of `pactl subscribe`. Pipewire.defaultAudioSink
//     stays stuck after the first read; it is only a fallback until pactl
//     answers.
//   - Picking an output: `pactl set-default-sink`, then
//     `pactl move-sink-input` only the streams that were on the old default
//     (without that, whatever is already playing stays on the old one); the
//     ones deliberately sent to another output stay where they are. Until
//     pactl confirms, `forced` acts as the optimistic value: it expires
//     after one second.
//   - Pinned and hidden: ~/.config/shell/audio.json, by node.name, with the
//     label saved so an unplugged pinned output is still shown (grayed out,
//     see OutputPicker).
Singleton {
    id: root

    // --- Outputs -----------------------------------------------------------

    // The real outputs, sorted by label. No ghosts (see `ghost`).
    property list<PwNode> sinks: []
    // At least one output has already arrived from PipeWire.
    readonly property bool ready: sinks.length > 0

    // Nodes that are not real outputs: AudioRelay, Sunshine, combos and the
    // "Auris" silence sink.
    function ghost(name: string): bool {
        return name.startsWith("audiorelay") || name.startsWith("sink-sunshine") || name.startsWith("combo_") || name === "auris_silencio";
    }

    // The excess in the name ALSA gives: "HyperX Cloud Flight S Analog
    // Stereo" becomes "HyperX Cloud Flight S".
    function podar(text: string): string {
        return text.replace(/\b(Analog Stereo|Digital Stereo|High Definition Audio|Audio Controller|Controller|Stereo|Analog)\b/g, "").replace(/\([^)]*\)/g, "").replace(/\s+/g, " ").trim();
    }

    // The display name: the trimmed description if it fits, else the nickname.
    function labelOf(node: PwNode): string {
        const desc = podar(node.description ?? "");
        if (desc.length > 0 && desc.length <= 24)
            return desc;
        const nick = podar(node.nickname ?? "");
        return nick || desc || node.name;
    }

    // The icon of an output by its name: "monitor", "headphones" or "speaker".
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
            // Name and description may arrive a bit after the node.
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

    // Without this, the nodes' volume and mute don't update.
    PwObjectTracker {
        objects: root.sinks
    }

    // --- Default output -------------------------------------------------------

    // What pactl said last.
    property string pactlDefault: ""
    // Optimistic value after setDefault, until pactl confirms or one second
    // passes.
    property string forced: ""
    property real forcedAt: 0
    readonly property int forcedTtlMs: 1000

    // Only for testing in a separate instance: the output this instance takes
    // as the default, without touching the system one (run.sh,
    // SHELL_AUDIO_SINK). Empty = the real one.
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
                // The optimistic value is released when pactl confirms, or when the read
                // started after it had already expired.
                if (root.forced && (name === root.forced || defaultReader.startedAt > root.forcedAt + root.forcedTtlMs))
                    root.forced = "";
            }
        }
    }

    // Every server change (default, new sink...) re-reads the default.
    Process {
        id: subscriber
        // Wrapped: the child dies with the shell (see services/pactl_subscribe.py).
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
            console.warn("Audio: pactl subscribe exited, retrying in 5 s");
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

    // Times an output change was requested and the last command, for `status`.
    property int sets: 0
    property string lastCommand: ""

    // Changes the default output and moves to the new one what was playing on
    // the old one. If a move is still in progress (picking twice in a row), it
    // moves from all the outputs of the streak: some streams may not have
    // reached the middle one.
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
                console.warn(`Audio: set-default-sink ${target} failed (${code})`);
                root.forced = "";
                return;
            }
            sinksReader.running = false;
            sinksReader.running = true;
            root.readDefault();
        }
    }
    // When the optimistic value expires, another read releases it if pactl
    // did not confirm it.
    Timer {
        id: expire
        interval: root.forcedTtlMs + 50
        onTriggered: root.readDefault()
    }

    // Streams that are not moved: Wine probes and the legs of a combo.
    function isProbe(props: var): bool {
        const app = (props["application.name"] ?? "").toLowerCase();
        const media = (props["media.name"] ?? "").toLowerCase();
        return app.includes("winepulse") || media.includes("device refresh"); // i18n: no
    }
    function isComboLeg(props: var): bool {
        const node = props["node.name"] ?? "";
        return node.startsWith("pata__") || node.startsWith("output.combo_") || node.startsWith("output.loopback-");
    }

    // The outputs the streams are moving from (node.name) and their pulse
    // indexes, which is what each sink-input carries in `sink` (it is not the
    // PipeWire id, so they are looked up in `pactl list sinks`).
    property var moveFrom: []
    property var moveFromIndex: []
    function moving(): bool {
        return setter.running || sinksReader.running || inputsReader.running || moveProc.running || moveQueue.length > 0;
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
                    console.warn("Audio: could not read sinks:", e);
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
                    console.warn("Audio: could not read sink-inputs:", e);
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

    // The move-sink-input calls go one at a time, each in its own process.
    property var moveQueue: []
    function moveNext() {
        if (moveProc.running || moveQueue.length === 0)
            return;
        const index = moveQueue.shift();
        moveProc.command = ["pactl", "move-sink-input", String(index), setter.target];
        moveProc.running = true;
    }
    Process {
        id: moveProc
        onExited: code => {
            if (code !== 0)
                console.warn(`Audio: ${command.join(" ")} failed (${code})`);
            root.moveNext();
        }
    }

    // --- Volume and mute of the default output ------------------------------

    // From 0 to volumeMax. Local copy: it changes at once when requested
    // (optimistic UI) and follows the node when the node reports.
    property real volume: 0
    property bool muted: false
    // The node's volume without clipping: another app may exceed volumeMax.
    property real level: 0
    // Ceiling of the default output from the shell (Ferox 2026-10-07: up to
    // 150 %). The wheel, the pill's slider and the mixer's reach this far;
    // above 1 it is painted as a warning (Slider.warnAbove, VolumeOsd). The
    // Hyprland keys use `wpctl -l 1.5`.
    readonly property real volumeMax: 1.5
    // How much one wheel step moves.
    readonly property real volumeStep: 0.05
    readonly property PwNodeAudio audio: defaultSink?.audio ?? null

    // The default output's volume or mute changed, wherever it came from (the
    // keyboard with wpctl, the wheel, the slider, the mixer, another app): the
    // bar shows the volume notice (maquetas/VolumeOsd). It does not fire when
    // switching outputs or at startup: what the new node brings is not a
    // change, and during `settleMs` after switching nodes neither is whatever
    // arrives late.
    signal adjusted()
    // Times `adjusted` fired (for `status`).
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
    // Compares with the last thing the same node said: the optimistic value of
    // setVolume does not count, the node's confirmation does.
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
    // The click on the pill's speaker: mutes or restores EVERYTHING that is
    // playing (the default output). Optimistic: `muted` changes at once and
    // the node confirms through `pull()` when PipeWire reports.
    function toggleMuted() {
        setMuted(!muted);
    }
    // Times a mute or unmute was requested (for `status`).
    property int mutes: 0

    // The wheel: each step goes to the next mark of the volumeStep grid (like
    // the old mixer), so 0.47 goes up to 0.50 and not to 0.52. Whole steps:
    // the view counts the notches (ui/WheelNotches).
    function nudgeVolume(whole: int) {
        if (whole === 0)
            return;
        const n = volume / volumeStep;
        const target = whole > 0 ? (Math.floor(n + 1e-6) + whole) * volumeStep : (Math.ceil(n - 1e-6) + whole) * volumeStep;
        setVolume(Math.round(target * 100) / 100);
    }

    // --- Pinned and hidden (persisted) --------------------------------------

    readonly property string configDir: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/shell"
    readonly property string configPath: configDir + "/audio.json"
    // There is a file. Without a file, every plugged output counts as pinned;
    // the first change writes that plus the change.
    property bool configured: false
    property list<string> pinned: []
    property list<string> hidden: []
    // Label saved by name, for pinned outputs that are not present.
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
        // No file yet is not an error: it is reported below.
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.parseConfig(text())
        onLoadFailed: error => {
            if (error !== FileViewError.FileNotFound)
                console.warn("Audio: could not read audio.json:", FileViewError.toString(error));
        }
        onSaved: {
            root.saves += 1;
            root.saved();
        }
        onSaveFailed: error => console.warn("Audio: could not save audio.json:", FileViewError.toString(error)) // i18n: no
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

    // Before the first change: today's state (all pinned) becomes explicit.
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

    // Every output the picker can show: the plugged ones plus the pinned ones
    // that are absent (live: false), sorted by label.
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

    // --- Mixer: apps and microphones (audio-diseno.md §2 B) -------------------

    // The streams of the apps that are playing (isStream && isSink), without
    // Wine probes or the legs of a combo, SORTED BY NAME: sorted by volume,
    // rows jumped around when moving a bar (old mixer).
    property list<PwNode> apps: []
    // The real microphones: ALSA or Bluetooth inputs, without monitors (sink
    // monitors are capture streams, not inputs).
    property list<PwNode> mics: []
    // Volume ceiling of an app (150 %) and of a card (100 %).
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

    // The name of an app: what the stream declares, or the description.
    function appLabel(node: PwNode): string {
        const props = node.properties ?? {};
        return props["application.name"] || node.description || node.name || "?";
    }
    function appKey(node: PwNode): string {
        return (appLabel(node) + " " + node.name).toLowerCase();
    }

    // Icon path of an app: the one the stream declares, then the binary
    // (Spotify declares no icon-name but the theme has "spotify"), then the
    // lowercased name; if the theme has none, the .desktop that Applications
    // guesses for the binary. Cached by candidates: a cold icon walks the
    // theme on disk (2 to 15 ms), so it is resolved from a handler, never from
    // a binding.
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

    // Without this, the apps' and microphones' volume and mute don't update.
    // It could be turned on only with the mixer open (mixerTracking) but then
    // on opening the values arrive an instant later and every bar travels from
    // 0: they are always tracked, they are few nodes.
    property bool mixerTracking: true
    PwObjectTracker {
        objects: root.mixerTracking ? [...root.apps, ...root.mics] : []
    }

    // Volume of any node (app or card), 0..max. Optimistic UI: the node
    // reports later and the view is already there.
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
    // The wheel over a bar: to the next mark of the volumeStep grid
    // (72 → 75 → 80), like nudgeVolume but on any node.
    function nudgeNode(node: PwNode, steps: int, max: real) {
        if (!node?.audio || steps === 0)
            return;
        const n = volumeOf(node) / volumeStep;
        const target = steps > 0 ? (Math.floor(n + 1e-6) + steps) * volumeStep : (Math.ceil(n - 1e-6) + steps) * volumeStep;
        setNodeVolume(node, Math.round(target * 100) / 100, max);
    }

    // --- Default microphone -----------------------------------------------------

    // Same mechanics as the output: pactl rules, optimistic value that expires.
    property string pactlSource: ""
    property string forcedSource: ""
    property real forcedSourceAt: 0
    readonly property string defaultSourceName: forcedSource || pactlSource || (Pipewire.defaultAudioSource?.name ?? "")
    readonly property PwNode defaultSource: findMic(defaultSourceName)
    property int sourceSets: 0

    // All audio sources (not only the cards in `mics`): the default microphone
    // may be virtual (deepfilter_mic, a PipeWire filter-chain) and without
    // this fallback the default microphone's mute was never noticed (the red
    // frame did not show, 2026-11-16).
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
                console.warn(`Audio: ${command.join(" ")} failed (${code})`);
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

    // --- Mute of the default microphone -------------------------------------

    // Only for testing in a separate instance, like SHELL_AUDIO_SINK: the
    // source this instance takes as the microphone (run.sh,
    // SHELL_AUDIO_SOURCE). Empty = the real one.
    readonly property string testSource: Quickshell.env("SHELL_AUDIO_SOURCE") ?? ""
    property PwNode testSourceNode: null
    readonly property PwNode micNode: testSource ? testSourceNode : defaultSource
    readonly property PwNodeAudio micAudio: micNode?.audio ?? null
    // Copies of the node (no optimism: nobody changes it here).
    property bool micMuted: false
    property real micLevel: 0

    // The default microphone's mute changed, wherever it came from: the bar
    // shows the microphone notice (maquetas/VolumeOsd, requested by Ferox
    // 2026-10-07). Same rule as `adjusted`: it does not fire when switching
    // microphones or at startup, nor during `settleMs` after. The microphone
    // volume does not notify.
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

    // The next one in the list (for the mixer's cyclers): among the pinned and
    // plugged outputs, or among the microphones.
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
        return `apps=${apps.length} mics=${mics.length} mic=${defaultSourceName || "-"} pactlMic=${pactlSource || "-"} forcedMic=${forcedSource || "-"} micChanges=${sourceSets} appList=[${a}] micList=[${m}]`;
    }

    function describe(): string {
        const list = sinks.map(s => `${s.name === defaultName ? "*" : ""}${s.name}(${labelOf(s)})`).join(" ");
        return `outputs=${sinks.length} default=${defaultName || "-"} pactl=${pactlDefault || "-"} forced=${forced || "-"} volume=${volume.toFixed(2)} level=${level.toFixed(2)} mute=${muted} mutes=${mutes} adjustments=${adjustments}${testSink ? " test=" + testSink : ""} micMute=${micMuted} micAdjustments=${micAdjustments}${testSource ? " testMic=" + testSource + (micAudio ? "" : "(no node)") : ""} pinned=${pinned.length} hidden=${hidden.length} config=${configured} saves=${saves} changes=${sets} last=${lastCommand || "-"} list=[${list}]`; // i18n: no
    }
}
