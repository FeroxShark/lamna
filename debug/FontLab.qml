// i18n: no
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.motion
import qs.theme
import qs.ui

// Font tester (CLAUDE.md §6, Phase 2): here Ferox goes from one candidate font
// to another and the whole shell changes live.
//
//     SHELL_FONTS=1 ./run.sh                  starts with the tester open
//     ./run.sh ipc call fonts toggle          opens or closes it
//     ./run.sh ipc call fonts next | prev     goes to the next or previous candidate
//     ./run.sh ipc call fonts pick Geist      picks one by name
//     ./run.sh ipc call fonts compare Inter   the one that stays on side B
//     ./run.sh ipc call fonts spam 10 3       10 font changes per second, 3 s
//     ./run.sh ipc call fonts choose | reset  saves the current one, or goes back to the saved one
//     ./run.sh ipc call fonts status | list
//
// A is the source of truth: the one the Theme has, meaning the whole shell. B
// is another candidate, only to compare. Choosing writes A to theme/tokens.json.
//
// The candidates come from fonts/candidates/index.json, written by
// fonts/download.sh; Inter, the reference, is the system one. Whether a font's
// digits are tabular and whether it has the three weights is measured here, the
// spec sheet is not trusted.
//
// Like the lab, it is always instantiated with its window mapped. Each
// candidate also has its sample table already built and drawn once: changing
// font is a crossfade between two tables that exist, loading nothing on click.
Scope {
    id: root

    required property ShellScreen screen
    // To turn the frame overlay on and off from here.
    required property DebugOverlay overlay
    property bool shown: Quickshell.env("SHELL_FONTS") === "1"

    // Inter is not downloaded: it is the system one, and always goes first.
    readonly property var reference: ({
        name: "Inter",
        family: "Inter",
        file: "",
        license: "OFL-1.1",
        note: "the reference"
    })
    // Where the candidates come from: the reference plus those in index.json.
    property var entries: []
    // The candidates already loaded and measured.
    property var candidates: []
    // None downloaded: fonts/download.sh still has to be run.
    property bool missing: false
    readonly property bool ready: candidates.length > 0 && !warming

    // A: the one picked here, which goes to the Theme. B: the comparison one. They
    // are indices into `candidates`.
    property int picked: -1
    property int compare: 0

    // Changing the font of the whole shell means redoing all its text: some 10 ms
    // of UI thread, two frames. So it does not happen on click: table A changes at
    // once (it is already built) and the Theme follows when nothing is moving
    // (SMOOTHNESS §2). Spinning the wheel fast, the shell changes only once, on
    // stopping.
    readonly property bool pending: picked >= 0 && picked < candidates.length && candidates[picked].family !== Theme.fontFamily
    readonly property bool idle: !Motion.busy
    readonly property bool dirty: picked >= 0 && picked < candidates.length ? candidates[picked].family !== Theme.savedFont.family : Theme.fontDirty

    onIdleChanged: if (idle) commit()

    function commit() {
        if (pending)
            Theme.setFont(candidates[picked].family, candidates[picked].file);
    }

    property bool justSaved: false
    property bool saveFailed: false
    property int spamLeft: 0

    // --- Clock and counter of the tables -----------------------------------

    readonly property date now: clock.date
    // Tenths of a second since it was opened: it goes through all the digits
    // fast, which is where you see whether the numbers wobble.
    property int tenths: 0
    readonly property int tenthMs: 100
    readonly property var english: Qt.locale("en_US")

    function two(n: int): string {
        return n < 10 ? "0" + n : "" + n;
    }
    function stopwatch(t: int): string {
        return `${two(Math.floor(t / 600) % 100)}:${two(Math.floor(t / 10) % 60)}.${t % 10}`;
    }

    SystemClock {
        id: clock
        enabled: root.shown
        precision: SystemClock.Seconds
    }
    Timer {
        interval: root.tenthMs
        repeat: true
        running: root.shown && root.ready
        onTriggered: root.tenths += 1
    }

    // --- Candidates ---------------------------------------------------------

    // The styles of the Theme scale, with the name they get in the table.
    readonly property var weightNames: ({
        [Theme.weight.regular]: "Regular",
        [Theme.weight.medium]: "Medium",
        [Theme.weight.semibold]: "Semibold"
    })
    readonly property var scale: [Theme.type.caption, Theme.type.label, Theme.type.body, Theme.type.title, Theme.type.display]
    // Width difference, in px, that already counts as "not the same width".
    readonly property real widthTolerance: 0.01

    function styleName(font: font): string {
        return `${font.pixelSize} px · ${weightNames[font.weight]}`;
    }

    function indexOfFamily(family: string): int {
        for (let i = 0; i < candidates.length; i++) {
            if (candidates[i].family === family)
                return i;
        }
        return -1;
    }
    function indexOfLabel(label: string): int {
        const wanted = label.toLowerCase();
        for (let i = 0; i < candidates.length; i++) {
            if (candidates[i].label.toLowerCase() === wanted)
                return i;
        }
        return -1;
    }

    function select(index: int) {
        if (index < 0 || index >= candidates.length || index === picked)
            return;
        picked = index;
        if (idle)
            commit();
    }
    function step(by: int) {
        select(Math.max(0, Math.min(candidates.length - 1, Math.max(0, picked) + by)));
    }
    // Saves A in theme/tokens.json.
    function choose() {
        commit();
        Theme.saveFont();
    }
    // Goes back to the saved one.
    function reset() {
        const saved = indexOfFamily(Theme.savedFont.family);
        if (saved >= 0)
            select(saved);
        else
            Theme.resetFont();
    }

    // Measures for real, with the same font that is drawn later: the ten digits
    // must take the same width in every style of the scale, and a given word must
    // change width with each weight (if it does not, the font lacks that weight
    // and Qt is repeating another).
    function measure(candidate: Candidate) {
        let tabular = true;
        for (const style of scale) {
            probe.font = Theme.restyle(style, candidate.family);
            probe.text = "0";
            const zero = probe.advanceWidth;
            for (const digit of "123456789") {
                probe.text = digit;
                if (Math.abs(probe.advanceWidth - zero) > widthTolerance)
                    tabular = false;
            }
        }
        const widths = [];
        for (const weight of [Theme.weight.regular, Theme.weight.medium, Theme.weight.semibold]) {
            probe.font = Theme.fontFor(candidate.family, Theme.type.display.pixelSize, weight);
            probe.text = "Hamburgefonstiv";
            widths.push(probe.advanceWidth + probe.tightBoundingRect.width);
        }
        candidate.tabular = tabular;
        candidate.weights = widths[0] !== widths[1] && widths[1] !== widths[2];
    }

    // Builds the candidates from the text of index.json. Happens at startup and
    // every time download.sh rewrites the index, never on a click.
    function load(text: string) {
        let list = [];
        try {
            list = JSON.parse(text);
        } catch (error) {
            console.warn("FontLab: could not read the candidate index:", error);
        }
        const keep = compare >= 0 && compare < candidates.length ? candidates[compare].label : "";

        // The old ones are released first: the tables cannot be left looking at a
        // candidate that is about to be destroyed.
        candidates = [];
        entries = [reference].concat(list);
        const next = [];
        for (let i = 0; i < catalog.count; i++) {
            const candidate = catalog.objectAt(i);
            if (!candidate.usable)
                continue;
            measure(candidate);
            next.push(candidate);
        }
        missing = list.length === 0;
        warmed = 0;
        candidates = next;
        picked = indexOfFamily(Theme.fontFamily);
        compare = Math.max(0, indexOfLabel(keep));
    }

    component Candidate: QtObject {
        id: candidate

        required property var modelData
        // The second name of each key is the one an index written before the
        // rename has.
        // lang-check: legacy-start
        readonly property string label: modelData.name ?? modelData.nombre
        readonly property string file: modelData.file ?? modelData.archivo ?? ""
        readonly property string note: modelData.note ?? modelData.nota ?? ""
        readonly property string license: modelData.license ?? modelData.licencia ?? ""
        // lang-check: legacy-end
        // Loading a local file is immediate: it is ready as soon as it is created.
        readonly property FontLoader loader: FontLoader {
            source: candidate.file !== "" ? Theme.fontUrl(candidate.file) : ""
        }
        readonly property bool usable: file === "" || loader.status === FontLoader.Ready
        readonly property string family: file === "" ? modelData.family : loader.name

        // What the measurement gave.
        property bool tabular: false
        property bool weights: false
        readonly property bool passes: tabular && weights
        readonly property string verdict: !tabular ? "not tabular" : !weights ? "missing weights" : "tabular"
        readonly property color verdictColor: !tabular ? Theme.critical : !weights ? Theme.warning : Theme.success
    }

    Instantiator {
        id: catalog

        model: root.entries
        delegate: Candidate {}
    }

    TextMetrics {
        id: probe
    }

    // An index downloaded before the rename is still read until download.sh
    // writes the new one.
    property bool legacyIndex: false

    FileView {
        path: `${Theme.fontDir}/${root.legacyIndex ? "indice.json" : "index.json"}` // lang-check: no
        watchChanges: true
        // Missing is a normal state: download.sh has not been run yet.
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.load(text())
        onLoadFailed: {
            if (root.legacyIndex)
                root.load("[]");
            else
                // Changing the path from inside the handler is dropped.
                Qt.callLater(() => root.legacyIndex = true);
        }
    }

    // --- Warm-up -------------------------------------------------------------

    // Qt rasterizes each letter the first time it shows it, and on the click of a
    // new font that is several dropped frames. So as soon as there are candidates,
    // all the tables are drawn for a few frames almost transparent: afterwards
    // they are already in the glyph cache.
    readonly property bool warming: warmed < warmFrames
    property int warmed: 0
    readonly property int warmFrames: 4
    // Qt draws nothing with less than 0.001 opacity; with this it draws, and on
    // screen it still cannot be seen.
    readonly property real warmOpacity: 0.0015

    FrameAnimation {
        running: root.warming && root.candidates.length > 0 && win.backingWindowVisible
        onTriggered: root.warmed += 1
    }

    // --- State and IPC -------------------------------------------------------

    function nameAt(index: int): string {
        return index >= 0 && index < candidates.length ? candidates[index].label : "none";
    }

    function describe(): string {
        return `fonts=${shown ? "on" : "off"} A=${nameAt(picked)} B=${nameAt(compare)} shell=${Theme.fontFamily} saved=${Theme.savedFont.family} unsaved=${dirty} candidates=${candidates.length} warmed=${!warming} widthJumps=A:${stackA.jitter()} B:${stackB.jitter()} spam=${spamLeft}`;
    }

    onDirtyChanged: if (dirty) justSaved = false

    Connections {
        target: Theme

        // If the font changes elsewhere (tokens.json edited by hand), A follows it.
        function onFontFamilyChanged() {
            if (!root.pending)
                root.picked = root.indexOfFamily(Theme.fontFamily);
        }
        function onFontSaved() {
            root.justSaved = true;
            root.saveFailed = false;
        }
        function onFontSaveFailed() {
            root.saveFailed = true;
        }
    }

    IpcHandler {
        target: "fonts"

        function toggle(): string {
            root.shown = !root.shown;
            return root.describe();
        }
        function next(): string {
            root.step(1);
            return root.describe();
        }
        function prev(): string {
            root.step(-1);
            return root.describe();
        }
        function pick(name: string): string {
            const index = root.indexOfLabel(name);
            if (index < 0)
                return `candidates: ${root.candidates.map(c => c.label).join(", ")}`;
            root.select(index);
            return root.describe();
        }
        function compare(name: string): string {
            const index = root.indexOfLabel(name);
            if (index < 0)
                return `candidates: ${root.candidates.map(c => c.label).join(", ")}`;
            root.compare = index;
            return root.describe();
        }
        function spam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "usage: spam <changes per second> <seconds>";
            root.spamLeft = Math.round(perSecond * seconds);
            spammer.interval = Math.round(1000 / perSecond);
            spammer.restart();
            return root.describe();
        }
        function choose(): string {
            root.choose();
            return root.describe();
        }
        function reset(): string {
            root.reset();
            return root.describe();
        }
        function status(): string {
            return root.describe();
        }
        function list(): string {
            return root.candidates.map(c => `${c.label}: family="${c.family}" tabular=${c.tabular} threeWeights=${c.weights} license=${c.license} file=${c.file || "(system)"}`).join("\n");
        }
    }

    // Goes through the candidates back and forth.
    Timer {
        id: spammer

        property int direction: 1

        repeat: true
        onTriggered: {
            if (root.picked + direction < 0 || root.picked + direction >= root.candidates.length)
                direction = -direction;
            root.step(direction);
            root.spamLeft -= 1;
            if (root.spamLeft <= 0)
                stop();
        }
    }

    Spring {
        id: reveal
        token: root.shown ? Motion.gentle : Motion.gentleExit
        to: root.shown && root.ready ? 1 : 0
        fade: true
    }
    Spring {
        id: dirtyMark
        token: Motion.snappy
        to: root.dirty && !root.saveFailed ? 1 : 0
        fade: true
    }
    Spring {
        id: savedMark
        token: Motion.snappy
        to: root.justSaved && !root.dirty && !root.saveFailed ? 1 : 0
        fade: true
    }
    Spring {
        id: failedMark
        token: Motion.snappy
        to: root.saveFailed ? 1 : 0
        fade: true
    }

    PanelWindow {
        id: win

        screen: root.screen
        color: "transparent"
        // The shadow margin lets clicks through, and closed it receives nothing.
        mask: Region {
            item: root.shown && root.ready ? panel : null
        }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "shell-fonts"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: root.shown ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

        // No anchors: it stays centered on the monitor. The height includes the
        // travel of the entrance.
        implicitWidth: panel.width + Theme.shadowMargin * 2
        implicitHeight: panel.height + Theme.shadowMargin * 2 + Motion.enterOffset

        Surface {
            id: panel

            readonly property int pad: Theme.space.xl
            readonly property int listWidth: Theme.space.xxl * 8
            readonly property int cardWidth: Theme.space.xxl * 14
            readonly property int cardPad: Theme.space.lg
            // Every list row and every table always measures the same: changing font
            // changes the letters, and nothing moves around.
            readonly property int rowHeight: Theme.space.xxl + Theme.space.lg
            readonly property int tableWidth: cardWidth - cardPad * 2
            // The sum of the heights of the Table rows.
            readonly property int tableHeight: Theme.space.xxl * 12 + Theme.space.lg * 3 + Theme.space.xl

            x: Theme.shadowMargin
            y: Theme.shadowMargin + Motion.offsetAt(reveal.value)
            width: pad * 2 + listWidth + (cardWidth + Theme.space.lg) * 2
            height: body.height + pad * 2
            opacity: Math.max(root.warming ? root.warmOpacity : 0, Math.min(1, reveal.value))
            scale: Motion.scaleAt(reveal.value)
            enabled: root.shown
            focus: true
            material: Theme.material.thick
            radius: Theme.radius.xl

            Keys.onEscapePressed: root.shown = false
            Keys.onUpPressed: root.step(-1)
            Keys.onDownPressed: root.step(1)

            // The wheel, anywhere on the panel, moves between fonts.
            WheelHandler {
                // What Qt reports per wheel notch.
                readonly property int notch: 120
                property real travel: 0

                onWheel: event => {
                    travel += event.angleDelta.y;
                    const notches = Math.trunc(travel / notch);
                    if (notches === 0)
                        return;
                    travel -= notches * notch;
                    root.step(-notches);
                }
            }

            Column {
                id: body

                x: panel.pad
                y: panel.pad
                width: panel.width - panel.pad * 2
                spacing: Theme.space.lg

                // Title.
                Item {
                    width: parent.width
                    height: heading.height

                    Column {
                        id: heading

                        spacing: Theme.space.xs

                        Label {
                            text: "Font tester"
                            font: Theme.type.title
                        }
                        Label {
                            text: "Spin the wheel or click a font. The one in A is what the whole shell uses."
                            color: Theme.textMuted
                        }
                    }
                    Chip {
                        anchors.right: parent.right
                        label: "Close"
                        onClicked: root.shown = false
                    }
                }

                Row {
                    spacing: Theme.space.lg

                    // The candidates, each written in its own font.
                    Item {
                        width: panel.listWidth
                        height: Math.max(list.height + (root.missing ? Theme.space.md + hint.height : 0), cardA.height)

                        Column {
                            id: list

                            width: parent.width
                            spacing: Theme.space.xs

                            Repeater {
                                model: root.candidates

                                FontRow {
                                    required property int index
                                    required property Candidate modelData

                                    width: list.width
                                    height: panel.rowHeight
                                    candidate: modelData
                                    selected: index === root.picked
                                    onClicked: root.select(index)
                                }
                            }
                        }
                        Label {
                            id: hint

                            y: list.height + Theme.space.md
                            // No height of its own: binding it to implicitHeight with wrapMode makes a
                            // binding loop.
                            width: parent.width
                            visible: root.missing
                            // Absolute path and with bash: it can be pasted from any folder and in any
                            // shell (fish included).
                            text: `No candidates yet. Run bash ${Quickshell.shellPath("fonts/download.sh")} and they show up here.`
                            color: Theme.warning
                            wrapMode: Text.Wrap
                        }
                    }

                    Card {
                        id: cardA

                        title: "A"
                        caption: "the one the shell uses"
                        copyLabel: "Copy to B"
                        onCopyRequested: root.compare = root.picked

                        Stack {
                            id: stackA

                            current: root.picked
                        }
                    }
                    Card {
                        title: "B"
                        caption: "to compare"
                        copyLabel: "Copy to A"
                        onCopyRequested: root.select(root.compare)

                        Stack {
                            id: stackB

                            current: root.compare
                        }
                    }
                }

                // Save and reset.
                Item {
                    width: parent.width
                    height: actions.height

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Unsaved changes"
                        color: Theme.textMuted
                        opacity: dirtyMark.value
                    }
                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Saved"
                        color: Theme.success
                        opacity: savedMark.value
                    }
                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Could not save"
                        color: Theme.critical
                        opacity: failedMark.value
                    }
                    Row {
                        id: actions

                        anchors.right: parent.right
                        spacing: Theme.space.sm

                        Chip {
                            label: "Measure frames"
                            selected: root.overlay.shown
                            onClicked: root.overlay.shown = !root.overlay.shown
                        }
                        Chip {
                            label: "Reset"
                            onClicked: root.reset()
                        }
                        Chip {
                            label: "Use this font"
                            selected: root.dirty
                            onClicked: root.choose()
                        }
                    }
                }
            }
        }
    }

    // A candidate in the list: its name and note in its own font, and on the right
    // what the measurement gave.
    component FontRow: Pressable {
        id: row

        required property Candidate candidate
        property bool selected: false

        readonly property font nameFont: Theme.restyle(Theme.type.title, candidate.family)
        readonly property font noteFont: Theme.restyle(Theme.type.caption, candidate.family)

        Spring {
            id: pick
            token: row.selected ? Motion.snappy : Motion.snappyExit
            to: row.selected ? 1 : 0
            fade: true
        }

        Rectangle {
            anchors.fill: parent
            radius: row.radius
            color: Theme.accent
            opacity: Math.max(0, Math.min(1, pick.value))
        }
        Column {
            x: Theme.space.md
            anchors.verticalCenter: parent.verticalCenter

            Ink {
                text: row.candidate.label
                font: row.nameFont
                mix: pick.value
            }
            Ink {
                text: row.candidate.note
                font: row.noteFont
                color: Theme.textMuted
                mix: pick.value
            }
        }
        Ink {
            anchors.right: parent.right
            anchors.rightMargin: Theme.space.md
            anchors.verticalCenter: parent.verticalCenter
            text: row.candidate.verdict
            font: row.noteFont
            color: row.candidate.verdictColor
            mix: pick.value
        }
    }

    // One side of the comparison: thin glass with its letter and, inside, the
    // stack of tables.
    component Card: Surface {
        id: card

        property string title
        property string caption
        property string copyLabel
        default property alias stack: slot.data

        signal copyRequested()

        width: panel.cardWidth
        height: panel.cardPad * 2 + head.height + Theme.space.md + panel.tableHeight
        radius: Theme.innerRadius(panel.radius, Theme.space.sm)
        material: Theme.material.thin
        elevated: false

        Item {
            id: head

            x: panel.cardPad
            y: panel.cardPad
            width: panel.tableWidth
            height: copy.height

            Label {
                id: letter

                anchors.verticalCenter: parent.verticalCenter
                text: card.title
                font: Theme.type.title
            }
            Label {
                anchors.left: letter.right
                anchors.leftMargin: Theme.space.sm
                anchors.verticalCenter: parent.verticalCenter
                text: card.caption
                font: Theme.type.caption
                color: Theme.textMuted
            }
            Chip {
                id: copy

                anchors.right: parent.right
                label: card.copyLabel
                onClicked: card.copyRequested()
            }
        }
        Item {
            id: slot

            x: panel.cardPad
            y: head.y + head.height + Theme.space.md
            width: panel.tableWidth
            height: panel.tableHeight
        }
    }

    // One table per candidate, all in the same place. The `current` one shows and
    // the change is a crossfade: both are already built.
    component Stack: Item {
        id: stack

        property int current: 0

        // Times a number changed width when changing value, in the table on screen.
        // With tabular digits it stays at 0.
        function jitter(): int {
            const table = tables.itemAt(current);
            return table ? table.jitter : 0;
        }

        anchors.fill: parent

        Repeater {
            id: tables

            model: root.candidates

            Table {
                id: table

                required property int index
                required property Candidate modelData
                readonly property bool picked: index === stack.current

                candidate: modelData
                live: picked && root.shown && root.ready
                opacity: root.warming ? 1 : Math.max(0, Math.min(1, fade.value))

                Spring {
                    id: fade
                    token: table.picked ? Motion.snappy : Motion.snappyExit
                    to: table.picked ? 1 : 0
                    fade: true
                }
            }
        }
    }

    // A candidate's sample table, all in its font: clock, date, labels, numbers
    // and the sizes of the scale.
    component Table: Item {
        id: table

        required property Candidate candidate
        // Only the one on screen follows the clock; the rest stay as they were.
        property bool live: false
        property int jitter: 0

        // No binding: they are copied in follow().
        property date now
        property int tenths

        readonly property string family: candidate.family
        readonly property font caption: Theme.restyle(Theme.type.caption, family)
        readonly property font label: Theme.restyle(Theme.type.label, family)
        readonly property font body: Theme.restyle(Theme.type.body, family)
        readonly property font title: Theme.restyle(Theme.type.title, family)
        readonly property font display: Theme.restyle(Theme.type.display, family)

        readonly property string pangram: "Jovencillo emponzoñado de whisky, ¡qué figurota exhibe! 0123456789"

        function follow() {
            now = root.now;
            tenths = root.tenths;
        }

        anchors.fill: parent
        onLiveChanged: if (live) follow()
        Component.onCompleted: follow()

        Connections {
            target: root

            function onNowChanged() {
                if (table.live)
                    table.follow();
            }
            function onTenthsChanged() {
                if (table.live)
                    table.follow();
            }
        }

        Column {
            width: parent.width

            // Which font it is and what the measurement gave.
            Item {
                width: parent.width
                height: Theme.space.xxl + Theme.space.lg

                Label {
                    id: name

                    text: table.candidate.label
                    font: table.title
                }
                Label {
                    y: name.height
                    width: parent.width
                    text: table.candidate.tabular ? `Tabular digits, measured · ${table.candidate.weights ? "weights 400, 500 and 600" : "lacks the three weights"} · ${table.candidate.license}` : `Its digits are not tabular: numbers wobble · ${table.candidate.license}`
                    font: table.caption
                    color: table.candidate.passes ? Theme.textMuted : table.candidate.verdictColor
                    elide: Text.ElideRight
                }
            }

            Line {
                name: "Clock"
                nameFont: table.caption
                height: Theme.space.xxl + Theme.space.lg

                Ticking {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Qt.formatTime(table.now, "HH:mm:ss")
                    font: table.display
                    onJumped: table.jitter += 1
                }
            }
            Line {
                name: "Small time"
                nameFont: table.caption
                height: Theme.space.xxl

                Ticking {
                    id: smallClock

                    anchors.verticalCenter: parent.verticalCenter
                    text: Qt.formatTime(table.now, "HH:mm:ss")
                    font: table.body
                    onJumped: table.jitter += 1
                }
                Label {
                    id: smallerClock

                    x: smallClock.width + Theme.space.lg
                    anchors.verticalCenter: parent.verticalCenter
                    text: Qt.formatTime(table.now, "HH:mm")
                    font: table.label
                }
                Label {
                    x: smallerClock.x + smallerClock.width + Theme.space.lg
                    anchors.verticalCenter: parent.verticalCenter
                    text: Qt.formatTime(table.now, "HH:mm")
                    font: table.caption
                    color: Theme.textMuted
                }
            }
            Line {
                name: "Date"
                nameFont: table.caption
                height: Theme.space.xxl

                Label {
                    id: longDate

                    anchors.verticalCenter: parent.verticalCenter
                    text: root.english.toString(table.now, "dddd, MMMM d")
                    font: table.title
                }
                Label {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.english.toString(table.now, "ddd d")
                    font: table.label
                    color: Theme.textMuted
                }
            }
            Line {
                name: "Labels"
                nameFont: table.caption
                height: Theme.space.xxl

                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Theme.space.lg

                    Repeater {
                        model: ["Volume", "Workspaces", "Background", "Power off"]

                        Label {
                            required property string modelData

                            text: modelData
                            font: table.label
                        }
                    }
                }
            }
            Line {
                name: "Numbers"
                nameFont: table.caption
                height: Theme.space.xxl * 2

                // One below the other: with tabular digits they line up in a column.
                Column {
                    anchors.verticalCenter: parent.verticalCenter

                    Repeater {
                        model: ["1,111,111.11", "8,888,888.88", "4,070,932.65"]

                        Label {
                            required property string modelData

                            text: modelData
                            font: table.body
                        }
                    }
                }
                Ticking {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.stopwatch(table.tenths)
                    font: table.title
                    onJumped: table.jitter += 1
                }
            }
            Line {
                name: root.styleName(table.caption)
                nameFont: table.caption
                height: Theme.space.xxl + Theme.space.xs

                Paragraph {
                    text: table.pangram
                    font: table.caption
                }
            }
            Line {
                name: root.styleName(table.label)
                nameFont: table.caption
                height: Theme.space.xxl + Theme.space.sm

                Paragraph {
                    text: table.pangram
                    font: table.label
                }
            }
            Line {
                name: root.styleName(table.body)
                nameFont: table.caption
                height: Theme.space.xxl + Theme.space.md

                Paragraph {
                    text: table.pangram
                    font: table.body
                }
            }
            Line {
                name: root.styleName(table.title)
                nameFont: table.caption
                height: Theme.space.xxl

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Still glass, moving world"
                    font: table.title
                }
            }
            Line {
                name: root.styleName(table.display)
                nameFont: table.caption
                height: Theme.space.xxl + Theme.space.lg

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Phantom 0123"
                    font: table.display
                }
            }
        }
    }

    // A table row: on the left what is shown, on the right the example. The height
    // is set by whoever uses it.
    component Line: Item {
        property string name
        property font nameFont
        default property alias example: slot.data

        readonly property int nameWidth: Theme.space.xxl * 3

        width: parent.width

        Label {
            anchors.verticalCenter: parent.verticalCenter
            text: parent.name
            font: parent.nameFont
            color: Theme.textMuted
        }
        Item {
            id: slot

            x: parent.nameWidth
            width: parent.width - x
            height: parent.height
        }
    }

    // A number that changes by itself. It signals jumped() when a new value takes
    // a different width than the previous one: that is what shows as a jump. The
    // real width has to be compared: while nobody reads it, Qt emits
    // implicitWidthChanged on every text change, whether it changed or not.
    component Ticking: Label {
        // 0 = has not had text yet.
        property real lastWidth: 0

        signal jumped()

        onImplicitWidthChanged: {
            const width = implicitWidth;
            if (lastWidth > 0 && Math.abs(width - lastWidth) > root.widthTolerance)
                jumped();
            lastWidth = width;
        }
    }

    // Running text on two lines, to see the line spacing too.
    component Paragraph: Label {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        wrapMode: Text.WordWrap
        maximumLineCount: 2
        elide: Text.ElideRight
    }
}
