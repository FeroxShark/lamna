import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.motion
import qs.theme
import qs.ui

// Laboratorio de movimiento (CLAUDE.md §6, Fase 1): acá Ferox siente cada
// resorte y fija sus valores.
//
//     SHELL_LAB=1 ./run.sh                   arranca con el laboratorio abierto
//     ./run.sh ipc call lab toggle           lo abre o lo cierra
//     ./run.sh ipc call lab token smooth     elige el token que se ajusta
//     ./run.sh ipc call lab set a 0.35 0.88  response y dampingRatio de A o de B
//     ./run.sh ipc call lab popup            abre o cierra los popups de demo
//     ./run.sh ipc call lab move             mueve los objetos de demo
//     ./run.sh ipc call lab spam 20 3        20 cambios de popup por segundo, 3 s
//     ./run.sh ipc call lab save | reset | status
//
// A es el token de verdad: sus sliders cambian Motion en vivo, en todo el
// shell. B es un juego de valores aparte, solo para comparar. Los demos de los
// dos lados se disparan juntos. Guardar escribe A en motion/tokens.json.
//
// Está siempre instanciado y su ventana siempre mapeada (cerrado es
// transparente y sin input): mapear una ventana cuesta unos 40 ms, y así
// abrirlo es solo mover un resorte.
Scope {
    id: root

    required property ShellScreen screen
    // Para prender y apagar el overlay de frames desde acá.
    required property DebugOverlay overlay
    property bool shown: Quickshell.env("SHELL_LAB") === "1"
    // Token que se está ajustando.
    property string selected: "smooth"
    // Juego B: un par de valores por token. Arranca igual a lo guardado.
    property var b: Motion.defaults
    property bool bLoaded: false

    // Estado de los demos, compartido por los dos lados.
    property bool moved: false
    property bool popupOpen: false

    property bool justSaved: false
    property bool saveFailed: false

    property int spamLeft: 0
    property real maxStep: 0
    property real lastA: 0
    property real lastB: 0

    // Para el checklist de §11 (ver Debug.spamTargets).
    readonly property string spamName: "lab"
    readonly property bool spamQuiet: !popupOpen && !sideA.animating && !sideB.animating

    function spamTest(perSecond: real, seconds: real) {
        maxStep = 0;
        spamLeft = Math.round(perSecond * seconds);
        spammer.interval = Math.round(1000 / perSecond);
        spammer.restart();
    }

    // Cambia el token real: todo el shell reevalúa sus resortes.
    function setA(response: real, dampingRatio: real) {
        Debug.mide("lab.setToken", () => Motion.setToken(selected, response, dampingRatio));
    }

    function setB(name: string, response: real, dampingRatio: real) {
        const next = Object.assign({}, b);
        next[name] = {
            response: Motion.clampResponse(response),
            dampingRatio: Motion.clampDamping(dampingRatio)
        };
        b = next;
    }

    function loadB() {
        if (bLoaded || !Motion.ready)
            return;
        b = Motion.snapshot();
        bLoaded = true;
    }

    function describe(): string {
        const a = Motion.token(selected);
        const other = b[selected];
        return `lab=${shown ? "on" : "off"} token=${selected} A=${a.response}/${a.dampingRatio} B=${other.response}/${other.dampingRatio} sinGuardar=${Motion.dirty} popup=${popupOpen} progreso=${sideA.progress.toFixed(3)} saltoMax=${maxStep.toFixed(4)} spam=${spamLeft} hoverDemo=${sideA.hovers + sideB.hovers} pressDemo=${sideA.presses + sideB.presses}`;
    }

    Component.onCompleted: {
        loadB();
        Debug.registrar(root);
    }
    Component.onDestruction: Debug.quitar(root)

    Connections {
        target: Motion

        function onSavedChanged() {
            root.loadB();
        }
        function onDirtyChanged() {
            if (Motion.dirty)
                root.justSaved = false;
        }
        function onTokensSaved() {
            root.justSaved = true;
            root.saveFailed = false;
        }
        function onTokensSaveFailed() {
            root.saveFailed = true;
        }
    }

    IpcHandler {
        target: "lab"

        function toggle(): string {
            root.shown = !root.shown;
            return root.describe();
        }
        function token(name: string): string {
            if (Motion.tokenNames.indexOf(name) < 0)
                return `tokens: ${Motion.tokenNames.join(", ")}`;
            root.selected = name;
            return root.describe();
        }
        function set(side: string, response: real, dampingRatio: real): string {
            if (side === "a")
                root.setA(response, dampingRatio);
            else if (side === "b")
                root.setB(root.selected, response, dampingRatio);
            else
                return "uso: set <a|b> <response> <dampingRatio>";
            return root.describe();
        }
        function popup(): string {
            root.maxStep = 0;
            root.popupOpen = !root.popupOpen;
            return root.describe();
        }
        function move(): string {
            root.moved = !root.moved;
            return root.describe();
        }
        function spam(perSecond: real, seconds: real): string {
            if (perSecond <= 0 || seconds <= 0)
                return "uso: spam <cambios por segundo> <segundos>";
            root.spamTest(perSecond, seconds);
            return root.describe();
        }
        function save(): string {
            Debug.mide("lab.guardar", () => Motion.saveTokens());
            return root.describe();
        }
        function reset(): string {
            Debug.mide("lab.restablecer", () => Motion.resetTokens());
            return root.describe();
        }
        function status(): string {
            return root.describe();
        }
    }

    Timer {
        id: spammer

        repeat: true
        onTriggered: Debug.mide("lab.spam", () => {
            root.popupOpen = !root.popupOpen;
            root.spamLeft -= 1;
            if (root.spamLeft > 0)
                return;
            stop();
            root.popupOpen = false;
        })
    }

    // Salto más grande de progreso entre dos frames, en cualquiera de los dos
    // popups: una interrupción que hiciera saltar la animación se ve acá.
    FrameAnimation {
        running: sideA.animating || sideB.animating
        onTriggered: {
            root.maxStep = Math.max(root.maxStep, Math.abs(sideA.progress - root.lastA), Math.abs(sideB.progress - root.lastB));
            root.lastA = sideA.progress;
            root.lastB = sideB.progress;
        }
    }

    Spring {
        id: reveal
        objectName: "lab"
        token: root.shown ? Motion.gentle : Motion.gentleExit
        to: root.shown ? 1 : 0
        fade: true
    }
    Spring {
        id: dirtyMark
        token: Motion.snappy
        to: Motion.dirty && !root.saveFailed ? 1 : 0
        fade: true
    }
    Spring {
        id: savedMark
        token: Motion.snappy
        to: root.justSaved && !Motion.dirty && !root.saveFailed ? 1 : 0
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
            item: root.shown ? panel : null
        }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "shell-lab"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: root.shown ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

        // Sin anclas: queda centrado en el monitor. El alto incluye el
        // recorrido de la entrada.
        implicitWidth: panel.width + Theme.shadowMargin * 2
        implicitHeight: panel.height + Theme.shadowMargin * 2 + Motion.enterOffset

        Surface {
            id: panel

            readonly property int pad: Theme.space.xl
            readonly property int sideWidth: Theme.space.xxl * 11

            x: Theme.shadowMargin
            y: Theme.shadowMargin + Motion.offsetAt(reveal.value)
            width: pad * 2 + sideWidth * 2 + Theme.space.lg
            height: body.height + pad * 2
            opacity: Math.max(0, Math.min(1, reveal.value))
            scale: Motion.scaleAt(reveal.value)
            enabled: root.shown
            focus: true
            material: Theme.material.thick
            radius: Theme.radius.xl

            Keys.onEscapePressed: root.shown = false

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
                            text: "Laboratorio de movimiento"
                            font: Theme.type.title
                        }
                        Label {
                            text: "Elegí un resorte, mové los sliders y probalo. A y B se mueven juntos, para comparar."
                            color: Theme.textMuted
                        }
                    }
                    Chip {
                        anchors.right: parent.right
                        label: "Cerrar"
                        onClicked: root.shown = false
                    }
                }

                // Qué token se ajusta.
                Row {
                    id: tokens

                    readonly property var uses: ({
                        snappy: "hover, press, toggles",
                        smooth: "popups, paneles, menús",
                        gentle: "transiciones grandes",
                        bouncy: "momentos de deleite"
                    })

                    spacing: Theme.space.sm

                    Repeater {
                        model: Motion.tokenNames

                        Chip {
                            required property string modelData

                            width: Math.floor((body.width - tokens.spacing * (Motion.tokenNames.length - 1)) / Motion.tokenNames.length)
                            label: modelData
                            caption: tokens.uses[modelData]
                            selected: root.selected === modelData
                            onClicked: root.selected = modelData
                        }
                    }
                }

                // Los dos juegos de valores, lado a lado.
                Row {
                    spacing: Theme.space.lg

                    Side {
                        id: sideA

                        width: panel.sideWidth
                        radius: Theme.innerRadius(panel.radius, Theme.space.sm)
                        title: "A"
                        caption: "el que usa el shell"
                        copyLabel: "Copiar a B"
                        response: Motion.token(root.selected).response
                        dampingRatio: Motion.token(root.selected).dampingRatio
                        moved: root.moved
                        popupOpen: root.popupOpen
                        onEdited: (response, dampingRatio) => root.setA(response, dampingRatio)
                        onCopyRequested: root.setB(root.selected, response, dampingRatio)
                        onMoveRequested: root.moved = !root.moved
                        onPopupRequested: root.popupOpen = !root.popupOpen
                    }
                    Side {
                        id: sideB

                        width: panel.sideWidth
                        radius: Theme.innerRadius(panel.radius, Theme.space.sm)
                        title: "B"
                        caption: "para comparar"
                        copyLabel: "Copiar a A"
                        response: root.b[root.selected].response
                        dampingRatio: root.b[root.selected].dampingRatio
                        moved: root.moved
                        popupOpen: root.popupOpen
                        onEdited: (response, dampingRatio) => root.setB(root.selected, response, dampingRatio)
                        onCopyRequested: root.setA(response, dampingRatio)
                        onMoveRequested: root.moved = !root.moved
                        onPopupRequested: root.popupOpen = !root.popupOpen
                    }
                }

                // Cámara lenta, menos movimiento y overlay de frames.
                Item {
                    width: parent.width
                    height: speeds.height

                    Row {
                        id: speeds

                        spacing: Theme.space.sm

                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Velocidad"
                            color: Theme.textMuted
                        }
                        Repeater {
                            model: Motion.speedSteps

                            Chip {
                                required property real modelData

                                label: `${modelData}×`
                                selected: Motion.speedScale === modelData
                                onClicked: Motion.speedScale = modelData
                            }
                        }
                    }
                    Row {
                        anchors.right: parent.right
                        spacing: Theme.space.sm

                        Chip {
                            label: "Menos movimiento"
                            selected: Motion.reducedMotion
                            onClicked: Motion.reducedMotion = !Motion.reducedMotion
                        }
                        Chip {
                            label: "Medir frames"
                            selected: root.overlay.shown
                            onClicked: root.overlay.shown = !root.overlay.shown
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
                        text: "Guardado"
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
                            label: "Restablecer"
                            onClicked: Debug.mide("lab.restablecer", () => Motion.resetTokens())
                        }
                        Chip {
                            label: "Guardar"
                            selected: Motion.dirty
                            onClicked: Debug.mide("lab.guardar", () => Motion.saveTokens())
                        }
                    }
                }
            }
        }
    }

    component Label: Text {
        font: Theme.type.body
        color: Theme.text
        renderType: Theme.textRenderType
    }

    // Texto que pasa del color normal al que va sobre el acento, sin swap.
    component Ink: Item {
        property string text
        property font font: Theme.type.label
        property color color: Theme.text
        // 0 = color normal, 1 = sobre el acento.
        property real mix: 0

        implicitWidth: base.implicitWidth
        implicitHeight: base.implicitHeight

        Label {
            id: base

            text: parent.text
            font: parent.font
            color: parent.color
            opacity: 1 - parent.mix
        }
        Label {
            text: parent.text
            font: parent.font
            color: Theme.accentText
            opacity: parent.mix
        }
    }

    // Botón del laboratorio: un Pressable con fondo. `selected` lo pinta del
    // acento, para los que son una opción elegida o un toggle prendido.
    component Chip: Pressable {
        id: chip

        property string label
        property string caption: ""
        property bool selected: false

        implicitWidth: Math.max(Theme.hitTarget, texts.width + Theme.space.md * 2)
        implicitHeight: Math.max(Theme.hitTarget, texts.height + Theme.space.sm * 2)

        Spring {
            id: pick
            token: chip.selected ? Motion.snappy : Motion.snappyExit
            to: chip.selected ? 1 : 0
            fade: true
        }

        Rectangle {
            anchors.fill: parent
            radius: chip.radius
            color: Theme.hoverTint
        }
        Rectangle {
            anchors.fill: parent
            radius: chip.radius
            color: Theme.accent
            opacity: Math.max(0, Math.min(1, pick.value))
        }
        Column {
            id: texts

            anchors.centerIn: parent

            Ink {
                anchors.horizontalCenter: parent.horizontalCenter
                text: chip.label
                mix: pick.value
            }
            Ink {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: chip.caption !== ""
                text: chip.caption
                font: Theme.type.caption
                color: Theme.textMuted
                mix: pick.value
            }
        }
    }

    // Un slider con su nombre, su valor y qué significa cada punta.
    component Param: Item {
        id: param

        property string label
        property string unit: ""
        property string low
        property string high
        property alias from: slider.from
        property alias to: slider.to
        property alias value: slider.value
        property alias warnBelow: slider.warnBelow

        signal moved(real value)

        width: parent.width
        height: ends.y + ends.height

        Spring {
            id: warn
            token: Motion.snappy
            to: slider.warned ? 1 : 0
            fade: true
        }

        Label {
            id: name

            text: param.label
            font: Theme.type.label
        }
        Label {
            id: number

            anchors.right: parent.right
            text: slider.shownValue.toFixed(slider.decimals) + param.unit
            font: Theme.type.label
            opacity: 1 - warn.value
        }
        Label {
            anchors.right: parent.right
            text: number.text
            font: Theme.type.label
            color: Theme.warning
            opacity: warn.value
        }
        Label {
            anchors.right: number.left
            anchors.rightMargin: Theme.space.sm
            anchors.baseline: number.baseline
            text: "fuera de regla"
            font: Theme.type.caption
            color: Theme.warning
            opacity: warn.value
        }
        Slider {
            id: slider

            y: name.height
            width: parent.width
            step: Motion.tokenStep
            onMoved: value => param.moved(value)
        }
        Item {
            id: ends

            y: slider.y + slider.height - Theme.space.sm
            width: parent.width
            height: lowText.height

            Label {
                id: lowText

                text: param.low
                font: Theme.type.caption
                color: Theme.textMuted
            }
            Label {
                anchors.right: parent.right
                text: param.high
                font: Theme.type.caption
                color: Theme.textMuted
            }
        }
    }

    // Un juego de valores con sus sliders y sus tres demos: el objeto que va y
    // viene, el popup que nace de su botón y un botón para sentir hover y press.
    component Side: Surface {
        id: side

        property string title
        property string caption
        property string copyLabel
        property real response
        property real dampingRatio
        property bool moved: false
        property bool popupOpen: false

        readonly property real progress: popup.progress
        readonly property bool animating: popup.animating
        // Veces que el botón de demo recibió hover y press del mouse real.
        // Salen en `status`: distinguen "no llega el input" de "no se nota".
        property int hovers: 0
        property int presses: 0

        signal edited(real response, real dampingRatio)
        signal copyRequested()
        signal moveRequested()
        signal popupRequested()

        // El resorte de este lado y su salida (§3.4).
        readonly property SpringToken token: SpringToken {
            response: Motion.clampResponse(side.response)
            dampingRatio: Motion.clampDamping(side.dampingRatio)
        }
        readonly property SpringToken exitToken: SpringToken {
            response: side.token.response * Motion.exitFactor
        }

        readonly property int pad: Theme.space.lg
        // Lugar para el popup abierto, debajo de su botón.
        readonly property int popupRoom: Theme.space.xxl * 2

        height: stack.height + pad * 2 + popupRoom
        material: Theme.material.thin
        elevated: false

        Column {
            id: stack

            x: side.pad
            y: side.pad
            width: side.width - side.pad * 2
            spacing: Theme.space.md

            Item {
                width: parent.width
                height: copy.height

                Label {
                    id: letter

                    anchors.verticalCenter: parent.verticalCenter
                    text: side.title
                    font: Theme.type.title
                }
                Label {
                    anchors.left: letter.right
                    anchors.leftMargin: Theme.space.sm
                    anchors.baseline: letter.baseline
                    text: side.caption
                    font: Theme.type.caption
                    color: Theme.textMuted
                }
                Chip {
                    id: copy

                    anchors.right: parent.right
                    label: side.copyLabel
                    onClicked: side.copyRequested()
                }
            }

            Param {
                label: "Respuesta"
                unit: " s"
                low: "veloz"
                high: "lento"
                from: Motion.responseMin
                to: Motion.responseMax
                value: side.response
                onMoved: value => side.edited(value, side.dampingRatio)
            }
            Param {
                label: "Amortiguación"
                low: "con vida"
                high: "firme"
                from: Motion.dampingMin
                to: Motion.dampingMax
                warnBelow: Motion.dampingRule
                value: side.dampingRatio
                onMoved: value => side.edited(side.response, value)
            }

            // El objeto que va y viene: acá se siente el rebote al llegar.
            Pressable {
                id: lane

                // El riel deja lugar a los costados para que se vea el rebote.
                readonly property real inset: Theme.space.xxl + Theme.space.sm
                readonly property real travel: width - inset * 2

                width: parent.width
                height: Theme.space.xxl + Theme.space.lg
                onClicked: side.moveRequested()

                Spring {
                    id: slide
                    token: side.token
                    to: side.moved ? 1 : 0
                }

                Rectangle {
                    width: lane.width
                    height: lane.height
                    radius: lane.radius
                    color: Theme.hoverTint
                }
                Rectangle {
                    x: lane.inset
                    width: lane.travel
                    height: Theme.space.xs
                    anchors.verticalCenter: parent.verticalCenter
                    radius: height / 2
                    color: Theme.track
                }
                Rectangle {
                    readonly property real rest: lane.inset - width / 2 + slide.value * lane.travel

                    x: slide.running ? rest : Math.round(rest)
                    width: Theme.space.xl
                    height: width
                    anchors.verticalCenter: parent.verticalCenter
                    radius: width / 2
                    color: Theme.accent
                }
            }

            Row {
                spacing: Theme.space.sm

                Chip {
                    id: opener

                    width: Math.floor((stack.width - parent.spacing) / 2)
                    label: "Abrir popup"
                    token: side.token
                    exitToken: side.exitToken
                    onClicked: side.popupRequested()
                }
                Chip {
                    width: opener.width
                    label: "Pasá y apretá"
                    token: side.token
                    exitToken: side.exitToken
                    onHoveredChanged: {
                        if (hovered)
                            side.hovers += 1;
                    }
                    onPressedChanged: {
                        if (pressed)
                            side.presses += 1;
                    }
                }
            }
        }

        Popup {
            id: popup

            origin: opener
            open: side.popupOpen
            token: side.token
            exitToken: side.exitToken

            Column {
                spacing: Theme.space.xs

                Label {
                    text: "Nace del botón"
                    font: Theme.type.label
                }
                Label {
                    text: "y vuelve a él."
                    font: Theme.type.caption
                    color: Theme.textMuted
                }
            }
        }
    }
}
