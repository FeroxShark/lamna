// i18n: no
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.motion
import qs.theme
import qs.ui

// Motion lab (CLAUDE.md §6, Phase 1): here Ferox feels each spring and sets
// its values.
//
//     SHELL_LAB=1 ./run.sh                   starts with the lab open
//     ./run.sh ipc call lab toggle           opens or closes it
//     ./run.sh ipc call lab token smooth     chooses the token being tuned
//     ./run.sh ipc call lab set a 0.35 0.88  response and dampingRatio of A or B
//     ./run.sh ipc call lab popup            opens or closes the demo popups
//     ./run.sh ipc call lab move             moves the demo objects
//     ./run.sh ipc call lab spam 20 3        20 popup changes per second, 3 s
//     ./run.sh ipc call lab save | reset | status
//
// A is the real token: its sliders change Motion live, across the whole shell.
// B is a separate set of values, only to compare. The demos on both sides fire
// together. Saving writes A to motion/tokens.json.
//
// It is always instantiated and its window always mapped (closed it is
// transparent and takes no input): mapping a window costs some 40 ms, and this
// way opening it is just moving a spring.
Scope {
    id: root

    required property ShellScreen screen
    // To turn the frame overlay on and off from here.
    required property DebugOverlay overlay
    property bool shown: Quickshell.env("SHELL_LAB") === "1"
    // Token being tuned.
    property string selected: "smooth"
    // Set B: a pair of values per token. Starts equal to what is saved.
    property var b: Motion.defaults
    property bool bLoaded: false

    // Demo state, shared by both sides.
    property bool moved: false
    property bool popupOpen: false

    property bool justSaved: false
    property bool saveFailed: false

    property int spamLeft: 0
    property real maxStep: 0
    property real lastA: 0
    property real lastB: 0

    // For the §11 checklist (see Debug.spamTargets).
    readonly property string spamName: "lab"
    readonly property bool spamQuiet: !popupOpen && !sideA.animating && !sideB.animating

    function spamTest(perSecond: real, seconds: real) {
        maxStep = 0;
        spamLeft = Math.round(perSecond * seconds);
        spammer.interval = Math.round(1000 / perSecond);
        spammer.restart();
    }

    // Changes the real token: the whole shell re-evaluates its springs.
    function setA(response: real, dampingRatio: real) {
        Debug.measure("lab.setToken", () => Motion.setToken(selected, response, dampingRatio));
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
        return `lab=${shown ? "on" : "off"} token=${selected} A=${a.response}/${a.dampingRatio} B=${other.response}/${other.dampingRatio} unsaved=${Motion.dirty} popup=${popupOpen} progress=${sideA.progress.toFixed(3)} maxStep=${maxStep.toFixed(4)} spam=${spamLeft} hoverDemo=${sideA.hovers + sideB.hovers} pressDemo=${sideA.presses + sideB.presses}`;
    }

    Component.onCompleted: {
        loadB();
        Debug.register(root);
    }
    Component.onDestruction: Debug.unregister(root)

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
                return "usage: set <a|b> <response> <dampingRatio>";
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
                return "usage: spam <changes per second> <seconds>";
            root.spamTest(perSecond, seconds);
            return root.describe();
        }
        function save(): string {
            Debug.measure("lab.save", () => Motion.saveTokens());
            return root.describe();
        }
        function reset(): string {
            Debug.measure("lab.reset", () => Motion.resetTokens());
            return root.describe();
        }
        function status(): string {
            return root.describe();
        }
    }

    Timer {
        id: spammer

        repeat: true
        onTriggered: Debug.measure("lab.spam", () => {
            root.popupOpen = !root.popupOpen;
            root.spamLeft -= 1;
            if (root.spamLeft > 0)
                return;
            stop();
            root.popupOpen = false;
        })
    }

    // Largest progress jump between two frames, in either of the two popups: an
    // interruption that made the animation jump shows up here.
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
        // The shadow margin lets clicks through, and closed it receives nothing.
        mask: Region {
            item: root.shown ? panel : null
        }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "shell-lab"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: root.shown ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

        // No anchors: it stays centered on the monitor. The height includes the
        // travel of the entrance.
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

                // Title.
                Item {
                    width: parent.width
                    height: heading.height

                    Column {
                        id: heading

                        spacing: Theme.space.xs

                        Label {
                            text: "Motion lab"
                            font: Theme.type.title
                        }
                        Label {
                            text: "Pick a spring, move the sliders and try it. A and B move together, to compare."
                            color: Theme.textMuted
                        }
                    }
                    Chip {
                        anchors.right: parent.right
                        label: "Close"
                        onClicked: root.shown = false
                    }
                }

                // Which token is tuned.
                Row {
                    id: tokens

                    readonly property var uses: ({
                        snappy: "hover, press, toggles",
                        smooth: "popups, panels, menus",
                        gentle: "large transitions",
                        bouncy: "moments of delight"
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

                // The two sets of values, side by side.
                Row {
                    spacing: Theme.space.lg

                    Side {
                        id: sideA

                        width: panel.sideWidth
                        radius: Theme.innerRadius(panel.radius, Theme.space.sm)
                        title: "A"
                        caption: "the one the shell uses"
                        copyLabel: "Copy to B"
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
                        caption: "to compare"
                        copyLabel: "Copy to A"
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

                // Slow motion, reduced motion and frame overlay.
                Item {
                    width: parent.width
                    height: speeds.height

                    Row {
                        id: speeds

                        spacing: Theme.space.sm

                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Speed"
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
                            label: "Reduce motion"
                            selected: Motion.reducedMotion
                            onClicked: Motion.reducedMotion = !Motion.reducedMotion
                        }
                        Chip {
                            label: "Measure frames"
                            selected: root.overlay.shown
                            onClicked: root.overlay.shown = !root.overlay.shown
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
                            label: "Reset"
                            onClicked: Debug.measure("lab.reset", () => Motion.resetTokens())
                        }
                        Chip {
                            label: "Save"
                            selected: Motion.dirty
                            onClicked: Debug.measure("lab.save", () => Motion.saveTokens())
                        }
                    }
                }
            }
        }
    }

    // A slider with its name, its value and what each end means.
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
            text: "outside the rule"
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

    // A set of values with its sliders and three demos: the object that goes back
    // and forth, the popup that grows from its button and a button to feel hover
    // and press.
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
        // Times the demo button got hover and press from the real mouse. They show in
        // `status`: they tell "the input does not arrive" from "it is not noticeable".
        property int hovers: 0
        property int presses: 0

        signal edited(real response, real dampingRatio)
        signal copyRequested()
        signal moveRequested()
        signal popupRequested()

        // This side's spring and its exit (§3.4).
        readonly property SpringToken token: SpringToken {
            response: Motion.clampResponse(side.response)
            dampingRatio: Motion.clampDamping(side.dampingRatio)
        }
        readonly property SpringToken exitToken: SpringToken {
            response: side.token.response * Motion.exitFactor
        }

        readonly property int pad: Theme.space.lg
        // Room for the open popup, below its button.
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
                label: "Response"
                unit: " s"
                low: "fast"
                high: "slow"
                from: Motion.responseMin
                to: Motion.responseMax
                value: side.response
                onMoved: value => side.edited(value, side.dampingRatio)
            }
            Param {
                label: "Damping"
                low: "lively"
                high: "firm"
                from: Motion.dampingMin
                to: Motion.dampingMax
                warnBelow: Motion.dampingRule
                value: side.dampingRatio
                onMoved: value => side.edited(side.response, value)
            }

            // The object that goes back and forth: here you feel the bounce on arrival.
            Pressable {
                id: lane

                // The rail leaves room at the sides so the bounce is visible.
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
                    label: "Open popup"
                    token: side.token
                    exitToken: side.exitToken
                    onClicked: side.popupRequested()
                }
                Chip {
                    width: opener.width
                    label: "Hover and press"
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
                    text: "Grows from the button"
                    font: Theme.type.label
                }
                Label {
                    text: "and returns to it."
                    font: Theme.type.caption
                    color: Theme.textMuted
                }
            }
        }
    }
}
