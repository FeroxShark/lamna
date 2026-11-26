// i18n: no
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.motion
import qs.theme
import qs.ui

// Probador de fuentes (CLAUDE.md §6, Fase 2): acá Ferox pasa de una fuente
// candidata a otra y todo el shell cambia en vivo.
//
//     SHELL_FONTS=1 ./run.sh                  arranca con el probador abierto
//     ./run.sh ipc call fonts toggle          lo abre o lo cierra
//     ./run.sh ipc call fonts next | prev     pasa a la candidata siguiente o anterior
//     ./run.sh ipc call fonts pick Geist      elige una por nombre
//     ./run.sh ipc call fonts compare Inter   la que queda del lado B
//     ./run.sh ipc call fonts spam 10 3       10 cambios de fuente por segundo, 3 s
//     ./run.sh ipc call fonts choose | reset  guarda la actual, o vuelve a la guardada
//     ./run.sh ipc call fonts status | list
//
// A es la fuente de verdad: la que tiene el Theme, o sea todo el shell. B es
// otra candidata, solo para comparar. Elegir escribe A en theme/tokens.json.
//
// Las candidatas salen de fonts/candidatas/indice.json, que escribe
// fonts/bajar.sh; Inter, la referencia, es la del sistema. Si los dígitos de
// una son tabulares y si tiene los tres pesos se mide acá, no se le cree a la
// ficha.
//
// Como el laboratorio, está siempre instanciado y con la ventana mapeada.
// Además cada candidata tiene su tabla de ejemplos ya armada y ya dibujada
// una vez: cambiar de fuente es un crossfade entre dos tablas que existen, sin
// cargar nada en el click.
Scope {
    id: root

    required property ShellScreen screen
    // Para prender y apagar el overlay de frames desde acá.
    required property DebugOverlay overlay
    property bool shown: Quickshell.env("SHELL_FONTS") === "1"

    // Inter no se baja: es la del sistema, y va siempre primera.
    readonly property var reference: ({
        nombre: "Inter",
        familia: "Inter",
        archivo: "",
        licencia: "OFL-1.1",
        nota: "la referencia"
    })
    // De dónde salen las candidatas: la referencia más las de indice.json.
    property var entries: []
    // Las candidatas ya cargadas y medidas.
    property var candidates: []
    // No hay ninguna bajada: falta correr fonts/bajar.sh.
    property bool missing: false
    readonly property bool ready: candidates.length > 0 && !warming

    // A: la elegida acá, que pasa al Theme. B: la de comparación. Son índices
    // de `candidates`.
    property int picked: -1
    property int compare: 0

    // Cambiarle la fuente al shell entero es rehacer todos sus textos: unos
    // 10 ms de hilo de UI, dos frames. Por eso no va en el click: la tabla de
    // A cambia en el momento (ya está armada) y el Theme la sigue cuando no
    // queda nada moviéndose (SMOOTHNESS §2). Girando rápido la ruedita, el
    // shell cambia una sola vez, al frenar.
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

    // --- Reloj y contador de las tablas -----------------------------------

    readonly property date now: clock.date
    // Décimas de segundo desde que se abrió: pasa por todos los dígitos
    // rápido, que es donde se ve si los números bailan.
    property int tenths: 0
    readonly property int tenthMs: 100
    readonly property var spanish: Qt.locale("es_AR")

    function two(n: int): string {
        return n < 10 ? "0" + n : "" + n;
    }
    function stopwatch(t: int): string {
        return `${two(Math.floor(t / 600) % 100)}:${two(Math.floor(t / 10) % 60)},${t % 10}`;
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

    // --- Candidatas ---------------------------------------------------------

    // Los estilos de la escala del Theme, con el nombre que llevan en la tabla.
    readonly property var weightNames: ({
        [Theme.weight.regular]: "Regular",
        [Theme.weight.medium]: "Medium",
        [Theme.weight.semibold]: "Semibold"
    })
    readonly property var scale: [Theme.type.caption, Theme.type.label, Theme.type.body, Theme.type.title, Theme.type.display]
    // Diferencia de ancho, en px, que ya cuenta como "no mide lo mismo".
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
    // Guarda la de A en theme/tokens.json.
    function choose() {
        commit();
        Theme.saveFont();
    }
    // Vuelve a la guardada.
    function reset() {
        const saved = indexOfFamily(Theme.savedFont.family);
        if (saved >= 0)
            select(saved);
        else
            Theme.resetFont();
    }

    // Mide de verdad, con la misma fuente que después se dibuja: los diez
    // dígitos tienen que ocupar lo mismo en cada estilo de la escala, y una
    // misma palabra tiene que cambiar de ancho con cada peso (si no cambia,
    // la fuente no tiene ese peso y Qt está repitiendo otro).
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

    // Arma las candidatas a partir del texto de indice.json. Pasa al arrancar
    // y cada vez que bajar.sh reescribe el índice, nunca en un click.
    function load(text: string) {
        let list = [];
        try {
            list = JSON.parse(text);
        } catch (error) {
            console.warn("FontLab: indice.json no se pudo leer:", error);
        }
        const keep = compare >= 0 && compare < candidates.length ? candidates[compare].label : "";

        // Primero se sueltan las de antes: las tablas no pueden quedar
        // mirando una candidata que se está por destruir.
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
        readonly property string label: modelData.nombre
        readonly property string file: modelData.archivo ?? ""
        readonly property string note: modelData.nota ?? ""
        readonly property string license: modelData.licencia ?? ""
        // Cargar un archivo local es inmediato: al crearse ya está lista.
        readonly property FontLoader loader: FontLoader {
            source: candidate.file !== "" ? Theme.fontUrl(candidate.file) : ""
        }
        readonly property bool usable: file === "" || loader.status === FontLoader.Ready
        readonly property string family: file === "" ? modelData.familia : loader.name

        // Lo que dio la medición.
        property bool tabular: false
        property bool weights: false
        readonly property bool passes: tabular && weights
        readonly property string verdict: !tabular ? "no tabular" : !weights ? "le faltan pesos" : "tabular"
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

    FileView {
        path: `${Theme.fontDir}/indice.json`
        watchChanges: true
        // Que no esté es un estado normal: todavía no se corrió bajar.sh.
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.load(text())
        onLoadFailed: root.load("[]")
    }

    // --- Precalentado -------------------------------------------------------

    // Qt dibuja cada letra la primera vez que la muestra, y eso en el click
    // de una fuente nueva son varios frames perdidos. Por eso, apenas hay
    // candidatas, todas las tablas se dibujan unos frames casi transparentes:
    // después ya están en la caché de glifos.
    readonly property bool warming: warmed < warmFrames
    property int warmed: 0
    readonly property int warmFrames: 4
    // Qt no dibuja nada que tenga menos de 0,001 de opacidad; con esto dibuja,
    // y en pantalla sigue sin verse.
    readonly property real warmOpacity: 0.0015

    FrameAnimation {
        running: root.warming && root.candidates.length > 0 && win.backingWindowVisible
        onTriggered: root.warmed += 1
    }

    // --- Estado e IPC -------------------------------------------------------

    function nameAt(index: int): string {
        return index >= 0 && index < candidates.length ? candidates[index].label : "ninguna";
    }

    function describe(): string {
        return `fuentes=${shown ? "on" : "off"} A=${nameAt(picked)} B=${nameAt(compare)} shell=${Theme.fontFamily} guardada=${Theme.savedFont.family} sinGuardar=${dirty} candidatas=${candidates.length} precalentado=${!warming} saltosDeAncho=A:${stackA.jitter()} B:${stackB.jitter()} spam=${spamLeft}`;
    }

    onDirtyChanged: if (dirty) justSaved = false

    Connections {
        target: Theme

        // Si la fuente cambia por otro lado (tokens.json editado a mano), A
        // la sigue.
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
                return `candidatas: ${root.candidates.map(c => c.label).join(", ")}`;
            root.select(index);
            return root.describe();
        }
        function compare(name: string): string {
            const index = root.indexOfLabel(name);
            if (index < 0)
                return `candidatas: ${root.candidates.map(c => c.label).join(", ")}`;
            root.compare = index;
            return root.describe();
        }
        function spam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "uso: spam <cambios por segundo> <segundos>";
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
            return root.candidates.map(c => `${c.label}: familia="${c.family}" tabular=${c.tabular} tresPesos=${c.weights} licencia=${c.license} archivo=${c.file || "(sistema)"}`).join("\n");
        }
    }

    // Recorre las candidatas de ida y vuelta.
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
        // El margen de la sombra deja pasar los clicks, y cerrado no recibe nada.
        mask: Region {
            item: root.shown && root.ready ? panel : null
        }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "shell-fonts"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: root.shown ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

        // Sin anclas: queda centrado en el monitor. El alto incluye el
        // recorrido de la entrada.
        implicitWidth: panel.width + Theme.shadowMargin * 2
        implicitHeight: panel.height + Theme.shadowMargin * 2 + Motion.enterOffset

        Surface {
            id: panel

            readonly property int pad: Theme.space.xl
            readonly property int listWidth: Theme.space.xxl * 8
            readonly property int cardWidth: Theme.space.xxl * 14
            readonly property int cardPad: Theme.space.lg
            // Cada fila de la lista y cada tabla miden siempre lo mismo: al
            // cambiar de fuente cambian las letras, y nada se mueve de lugar.
            readonly property int rowHeight: Theme.space.xxl + Theme.space.lg
            readonly property int tableWidth: cardWidth - cardPad * 2
            // La suma de los altos de las filas de Table.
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

            // La ruedita, en cualquier parte del panel, pasa de fuente.
            WheelHandler {
                // Lo que Qt informa por cada muesca de la ruedita.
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

                // Título.
                Item {
                    width: parent.width
                    height: heading.height

                    Column {
                        id: heading

                        spacing: Theme.space.xs

                        Label {
                            text: "Probador de fuentes"
                            font: Theme.type.title
                        }
                        Label {
                            text: "Girá la ruedita o tocá una fuente. La de A es la que usa todo el shell."
                            color: Theme.textMuted
                        }
                    }
                    Chip {
                        anchors.right: parent.right
                        label: "Cerrar"
                        onClicked: root.shown = false
                    }
                }

                Row {
                    spacing: Theme.space.lg

                    // Las candidatas, cada una escrita con su propia fuente.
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
                            // Sin height propio: atarlo a implicitHeight con
                            // wrapMode hace un binding loop.
                            width: parent.width
                            visible: root.missing
                            // Ruta absoluta y con bash: se puede pegar desde
                            // cualquier carpeta y en cualquier shell (fish incluido).
                            text: `Faltan las candidatas. Corré bash ${Quickshell.shellPath("fonts/download.sh")} y aparecen acá.`
                            color: Theme.warning
                            wrapMode: Text.Wrap
                        }
                    }

                    Card {
                        id: cardA

                        title: "A"
                        caption: "la que usa el shell"
                        copyLabel: "Copiar a B"
                        onCopyRequested: root.compare = root.picked

                        Stack {
                            id: stackA

                            current: root.picked
                        }
                    }
                    Card {
                        title: "B"
                        caption: "para comparar"
                        copyLabel: "Copiar a A"
                        onCopyRequested: root.select(root.compare)

                        Stack {
                            id: stackB

                            current: root.compare
                        }
                    }
                }

                // Guardar y restablecer.
                Item {
                    width: parent.width
                    height: actions.height

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Hay cambios sin guardar"
                        color: Theme.textMuted
                        opacity: dirtyMark.value
                    }
                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Guardada"
                        color: Theme.success
                        opacity: savedMark.value
                    }
                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "No se pudo guardar"
                        color: Theme.critical
                        opacity: failedMark.value
                    }
                    Row {
                        id: actions

                        anchors.right: parent.right
                        spacing: Theme.space.sm

                        Chip {
                            label: "Medir frames"
                            selected: root.overlay.shown
                            onClicked: root.overlay.shown = !root.overlay.shown
                        }
                        Chip {
                            label: "Restablecer"
                            onClicked: root.reset()
                        }
                        Chip {
                            label: "Elegir esta fuente"
                            selected: root.dirty
                            onClicked: root.choose()
                        }
                    }
                }
            }
        }
    }

    // Una candidata en la lista: su nombre y su nota con su propia fuente, y
    // a la derecha lo que dio la medición.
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

    // Un lado de la comparación: vidrio fino con su letra y, adentro, la pila
    // de tablas.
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

    // Una tabla por candidata, todas en el mismo lugar. Se ve la de `current`
    // y el cambio es un crossfade: las dos ya están armadas.
    component Stack: Item {
        id: stack

        property int current: 0

        // Veces que un número cambió de ancho al cambiar de valor, en la
        // tabla que se ve. Con dígitos tabulares queda en 0.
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

    // La tabla de ejemplos de una candidata, toda con su fuente: reloj, fecha,
    // labels, números y los tamaños de la escala.
    component Table: Item {
        id: table

        required property Candidate candidate
        // Solo la que se ve sigue al reloj; las demás quedan como estaban.
        property bool live: false
        property int jitter: 0

        // Sin binding: se copian en follow().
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

            // Qué fuente es y qué dio la medición.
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
                    text: table.candidate.tabular ? `Dígitos tabulares, medidos · ${table.candidate.weights ? "pesos 400, 500 y 600" : "no tiene los tres pesos"} · ${table.candidate.license}` : `Sus dígitos no son tabulares: los números bailan · ${table.candidate.license}`
                    font: table.caption
                    color: table.candidate.passes ? Theme.textMuted : table.candidate.verdictColor
                    elide: Text.ElideRight
                }
            }

            Line {
                name: "Reloj"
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
                name: "Hora chica"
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
                name: "Fecha"
                nameFont: table.caption
                height: Theme.space.xxl

                Label {
                    id: longDate

                    anchors.verticalCenter: parent.verticalCenter
                    text: root.spanish.toString(table.now, "dddd d 'de' MMMM")
                    font: table.title
                }
                Label {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.spanish.toString(table.now, "ddd d")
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
                        model: ["Volumen", "Workspaces", "Segundo plano", "Apagar"]

                        Label {
                            required property string modelData

                            text: modelData
                            font: table.label
                        }
                    }
                }
            }
            Line {
                name: "Números"
                nameFont: table.caption
                height: Theme.space.xxl * 2

                // Uno abajo del otro: con dígitos tabulares quedan en columna.
                Column {
                    anchors.verticalCenter: parent.verticalCenter

                    Repeater {
                        model: ["1.111.111,11", "8.888.888,88", "4.070.932,65"]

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
                    text: "Vidrio quieto, mundo que se mueve"
                    font: table.title
                }
            }
            Line {
                name: root.styleName(table.display)
                nameFont: table.caption
                height: Theme.space.xxl + Theme.space.lg

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Fantasma 0123"
                    font: table.display
                }
            }
        }
    }

    // Una fila de la tabla: a la izquierda qué se muestra, a la derecha el
    // ejemplo. El alto lo fija quien la usa.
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

    // Un número que cambia solo. Avisa con jumped() cuando un valor nuevo
    // ocupa otro ancho que el anterior: eso es lo que se ve como un salto.
    // Hay que comparar el ancho de verdad: mientras nadie lo lee, Qt emite
    // implicitWidthChanged en cada cambio de texto, haya cambiado o no.
    component Ticking: Label {
        // 0 = todavía no tuvo texto.
        property real lastWidth: 0

        signal jumped()

        onImplicitWidthChanged: {
            const width = implicitWidth;
            if (lastWidth > 0 && Math.abs(width - lastWidth) > root.widthTolerance)
                jumped();
            lastWidth = width;
        }
    }

    // Texto corrido en dos renglones, para ver también el interlineado.
    component Paragraph: Label {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        wrapMode: Text.WordWrap
        maximumLineCount: 2
        elide: Text.ElideRight
    }
}
