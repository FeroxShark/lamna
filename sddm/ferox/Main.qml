pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import QtQuick.Window
import "Strings.js" as Strings

// The SDDM login with the look of the shell's lock screen
// (lock/LockView.qml): blurred wallpaper under a scrim, large clock with the
// long date and the glass field with the avatar, the dots and the status line
// (wrong password, verifying, Caps Lock). SDDM loads this file once per
// monitor; the field goes on the main one (theme.conf `outputs`, otherwise
// SDDM's primary) and on the one holding the keyboard; the others only get
// the wallpaper and the small clock. Bottom right, power off and restart with
// the lock screen's confirmation (see "Power").
//
// What SDDM provides: sddm.login, sddm.powerOff, sddm.reboot (and
// canPowerOff, canReboot), userModel, sessionModel, keyboard.capsLock, config
// (theme.conf), primaryScreen. Nothing else: no Quickshell, no ~.
//
// Enters like the lock screen: the wallpaper zooms in from the tint
// (`gentle`) and the rest comes with it (fade + scale + offset). Once the
// password is accepted everything leaves (`smoothExit`) while the session
// starts.
Rectangle {
    id: root

    width: Screen.width
    height: Screen.height
    color: tokens.surface

    ThemeTokens {
        id: tokens
        conf: config
    }

    // --- Monitor ---------------------------------------------------------

    // The first of `outputs` that exists; if there is none, the primary.
    readonly property string formOutput: {
        const names = Qt.application.screens.map(s => s.name);
        const wanted = tokens.str("outputs", "").split(",").map(s => s.trim()).filter(s => s !== "");
        return wanted.find(n => names.includes(n)) ?? "";
    }
    readonly property bool isForm: formOutput !== "" ? Screen.name === formOutput : primaryScreen
    readonly property bool withField: isForm || Window.active

    // --- User and session ------------------------------------------------

    readonly property string user: tokens.str("user", "") || userModel.lastUser || (users.count > 0 ? users.objectAt(0).name : "")
    readonly property string realName: {
        for (let i = 0; i < users.count; i++) {
            const u = users.objectAt(i);
            if (u?.name === user)
                return u.realName || u.name;
        }
        return user;
    }
    readonly property string initial: realName.charAt(0).toUpperCase()

    Instantiator {
        id: users
        model: userModel
        delegate: QtObject {
            required property string name
            required property string realName
        }
    }

    // The theme.conf session (`session`, the uwsm one); if missing, the last one.
    readonly property int sessionIndex: {
        const want = tokens.str("session", "hyprland-uwsm.desktop");
        for (let i = 0; i < sessions.count; i++) {
            const file = sessions.objectAt(i)?.file ?? "";
            if (file === want || file.endsWith("/" + want))
                return i;
        }
        return sessionModel.lastIndex;
    }
    Instantiator {
        id: sessions
        model: sessionModel
        delegate: QtObject {
            required property string file
        }
    }

    // --- State -----------------------------------------------------------

    property bool busy: false
    property bool accepted: false
    property string message: ""
    readonly property bool capsLock: keyboard.capsLock

    function send() {
        if (busy || accepted)
            return;
        if (pw.text === "") {
            shakeNow();
            return;
        }
        message = "";
        busy = true;
        sddm.login(user, pw.text, sessionIndex);
    }

    Connections {
        target: sddm

        function onLoginFailed() {
            root.busy = false;
            root.message = Strings.tr("Incorrect password"); // i18n: no
            pw.text = "";
            root.shakeNow();
        }
        function onLoginSucceeded() {
            root.busy = false;
            root.accepted = true;
        }
    }

    // What the line under the field says: the error, PAM being slow, Caps Lock.
    readonly property string status: message !== "" ? "error" : busyShown ? "busy" : capsLock ? "caps" : ""
    property bool busyShown: false
    onBusyChanged: if (!busy) busyShown = false
    Timer {
        interval: tokens.lockBusyDelayMs
        running: root.busy
        onTriggered: root.busyShown = true
    }

    // --- Motion ----------------------------------------------------------

    readonly property bool loaded: wall.status === Image.Ready || wall.status === Image.Error || wall.status === Image.Null
    Spring {
        id: bgIn
        token: tokens.gentle
        to: root.loaded ? 1 : 0
    }
    Spring {
        id: ui
        token: root.accepted ? tokens.smoothExit : tokens.gentle
        to: root.loaded && !root.accepted ? 1 : 0
    }
    readonly property real uiShown: Math.max(0, Math.min(1, ui.value))

    Spring {
        id: shake
        token: tokens.snappy
    }
    Timer {
        id: shaker
        property int step: 0
        interval: tokens.shakeStepMs
        repeat: true
        onTriggered: {
            shake.to = tokens.shakeSteps[step] * tokens.shakeOffset;
            step += 1;
            if (step >= tokens.shakeSteps.length)
                stop();
        }
    }
    function shakeNow() {
        if (!withField)
            return;
        shaker.step = 0;
        shaker.restart();
        shaker.triggered();
    }
    Spring {
        id: errorTint
        token: root.message !== "" ? tokens.snappy : tokens.smoothExit
        to: root.message !== "" ? 1 : 0
    }

    // --- Keyboard --------------------------------------------------------

    // The password lives in an invisible TextInput: the dots are the view.
    // Transparent rather than `visible: false`, so it stays in the Tab cycle
    // (field, power off, restart and the field again).
    TextInput {
        id: pw

        width: 1
        height: 1
        opacity: 0
        focus: true
        activeFocusOnTab: true
        echoMode: TextInput.Password
        maximumLength: 256
        readOnly: root.busy || root.accepted
        onTextChanged: {
            root.armed = "";
            if (text !== "")
                root.message = "";
        }
        Keys.onPressed: event => {
            if (event.key !== Qt.Key_Tab && event.key !== Qt.Key_Backtab)
                root.armed = "";
            switch (event.key) {
            case Qt.Key_Return:
            case Qt.Key_Enter:
                root.send();
                event.accepted = true;
                return;
            case Qt.Key_Escape:
                if (!readOnly)
                    text = "";
                event.accepted = true;
                return;
            case Qt.Key_Backspace:
                if (event.modifiers & Qt.ControlModifier && !readOnly) {
                    text = "";
                    event.accepted = true;
                }
                return;
            }
        }
    }
    // A click anywhere gives the keyboard back to the field and disarms the
    // power button.
    MouseArea {
        anchors.fill: parent
        onPressed: {
            root.armed = "";
            pw.forceActiveFocus();
        }
    }
    // Keys a power button does not take (all but Space and Enter, and Tab,
    // which keeps cycling) go back to the field and disarm.
    function fromButton(event) {
        if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)
            return;
        const printable = event.text !== "" && event.text.charCodeAt(0) >= 32 && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier));
        if (event.key !== Qt.Key_Escape && event.key !== Qt.Key_Backspace && !printable)
            return;
        event.accepted = true;
        armed = "";
        pw.forceActiveFocus();
        if (pw.readOnly)
            return;
        if (event.key === Qt.Key_Escape || (event.key === Qt.Key_Backspace && event.modifiers & Qt.ControlModifier))
            pw.text = "";
        else if (event.key === Qt.Key_Backspace)
            pw.remove(pw.length - 1, pw.length);
        else
            pw.insert(pw.length, event.text);
    }
    Component.onCompleted: pw.forceActiveFocus()

    // --- Wallpaper -------------------------------------------------------

    Item {
        anchors.fill: parent
        opacity: Math.max(0, Math.min(1, bgIn.value))
        scale: tokens.zoomAt(bgIn.value)

        Image {
            id: wall

            anchors.fill: parent
            source: tokens.str("wallpaper", "") === "" ? "" : Qt.resolvedUrl(tokens.str("wallpaper", ""))
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(root.width, root.height)
            asynchronous: true
            cache: true
        }
    }
    Rectangle {
        anchors.fill: parent
        color: tokens.lockDim
        opacity: root.uiShown
    }

    // --- Clock -----------------------------------------------------------

    property date now: new Date()
    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.now = new Date()
    }
    readonly property var locale: Qt.locale(Strings.isSpanish() ? "es_AR" : "en_US")

    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.withField ? Math.round(root.height / 2) - tokens.space.xxl * 2 - height : Math.round((root.height - height) / 2)
        spacing: root.withField ? tokens.space.xs : 0
        opacity: root.uiShown
        scale: tokens.scaleAt(root.uiShown)
        transform: Translate {
            y: -tokens.offsetAt(root.uiShown)
        }
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: tokens.shadow
            shadowBlur: 1.0
            shadowVerticalOffset: tokens.shadowOffset / 2
            autoPaddingEnabled: true
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDateTime(root.now, "HH:mm")
            font: root.withField ? tokens.hero : tokens.heroSmall
            color: tokens.text
            renderType: tokens.textRenderType
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.locale.toString(root.now, root.withField ? Strings.tr("dddd, MMMM d") : Strings.tr("dddd d"))
            font: root.withField ? tokens.title : tokens.body
            color: tokens.textMuted
            renderType: tokens.textRenderType
        }
    }

    // --- Field -----------------------------------------------------------

    readonly property int fieldW: tokens.lockFieldWidth
    readonly property int fieldH: tokens.hitTarget + tokens.space.lg
    readonly property int fieldPad: tokens.space.xl
    readonly property int avatarInset: tokens.space.sm
    readonly property int avatarSize: fieldH - avatarInset * 2
    readonly property int dotsLeft: avatarInset + avatarSize + tokens.space.md
    readonly property real dotsCenter: (dotsLeft + fieldW - fieldPad) / 2
    readonly property int maxDots: Math.floor((fieldW - fieldPad - dotsLeft + tokens.lockDotGap) / (tokens.lockDot + tokens.lockDotGap))
    readonly property int dotCount: Math.min(pw.length, maxDots)
    property int _dotsOn: 0
    onDotCountChanged: {
        const n = dotCount;
        const swept = _dotsOn - n > 1;
        for (let i = Math.min(n, _dotsOn); i < Math.max(n, _dotsOn); i++)
            dots.itemAt(i)?.show(i < n, swept ? tokens.stagger(i - n) : 0);
        _dotsOn = n;
    }

    Glass {
        id: field

        theme: tokens
        visible: root.withField
        x: Math.round((root.width - width) / 2) + shake.value
        y: Math.round(root.height / 2) + tokens.space.xl + tokens.offsetAt(root.uiShown)
        width: root.fieldW
        height: root.fieldH
        opacity: root.uiShown
        scale: tokens.scaleAt(root.uiShown)
        material: tokens.materialThick
        outline: tokens.mix(tokens.outline, tokens.criticalOutline, errorTint.value)
        sheen: tokens.sheen

        Spring {
            id: placeholder
            token: pw.length === 0 ? tokens.snappy : tokens.snappyExit
            to: pw.length === 0 ? 1 : 0
        }
        Spring {
            id: verifying
            token: tokens.snappy
            to: root.busy ? 1 : 0
        }

        // The avatar install.sh copied; if there is none, the initial on the
        // accent.
        Rectangle {
            id: avatar

            x: root.avatarInset
            anchors.verticalCenter: parent.verticalCenter
            width: root.avatarSize
            height: root.avatarSize
            radius: width / 2
            color: tokens.accent

            Text {
                anchors.centerIn: parent
                visible: face.status !== Image.Ready
                text: root.initial
                font: tokens.title
                color: tokens.accentText
                renderType: tokens.textRenderType
            }
            Image {
                id: face

                anchors.fill: parent
                visible: false
                source: tokens.str("avatar", "") === "" ? "" : Qt.resolvedUrl(tokens.str("avatar", ""))
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(root.avatarSize * 2, root.avatarSize * 2)
                asynchronous: true
            }
            MultiEffect {
                anchors.fill: parent
                visible: face.status === Image.Ready
                source: face
                maskEnabled: true
                maskSource: faceMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
            }
            Item {
                id: faceMask

                anchors.fill: parent
                visible: false
                layer.enabled: true
                layer.smooth: true

                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: "black"
                }
            }
        }

        Text {
            x: root.dotsLeft
            anchors.verticalCenter: parent.verticalCenter
            text: root.realName !== "" ? Strings.tr("Password for {name}", { name: root.realName }) : Strings.tr("Password") // i18n: no
            font: tokens.body
            color: tokens.textMuted
            renderType: tokens.textRenderType
            opacity: Math.max(0, Math.min(1, placeholder.value))
        }

        Spring {
            id: dotGroup
            token: tokens.smooth
            to: root.dotCount
        }
        Repeater {
            id: dots
            model: root.maxDots

            Rectangle {
                id: dot
                required property int index
                property bool on: false

                function show(v: bool, delay: int) {
                    sweep.stop();
                    if (!v && delay > 0) {
                        sweep.interval = delay;
                        sweep.start();
                    } else {
                        on = v;
                    }
                }

                x: root.dotsCenter + (index - (dotGroup.value - 1) / 2) * (tokens.lockDot + tokens.lockDotGap) - width / 2
                anchors.verticalCenter: parent.verticalCenter
                width: tokens.lockDot
                height: tokens.lockDot
                radius: width / 2
                color: tokens.text
                opacity: Math.max(0, Math.min(1, dotIn.value)) * (1 - verifying.value * (1 - tokens.mutedOpacity))
                scale: tokens.lockDotFrom + (1 - tokens.lockDotFrom) * Math.max(0, dotIn.value)

                Spring {
                    id: dotIn
                    token: dot.on ? tokens.bouncy : tokens.snappyExit
                    to: dot.on ? 1 : 0
                }
                Timer {
                    id: sweep
                    onTriggered: dot.on = false
                }
            }
        }
    }

    // --- Status ----------------------------------------------------------

    Item {
        visible: root.withField
        anchors.horizontalCenter: parent.horizontalCenter
        y: field.y + field.height + tokens.space.md
        width: root.fieldW
        height: tokens.hitTarget
        opacity: root.uiShown

        StatusRow {
            id: errorRow

            kind: "error"
            symbol: "error"
            label: _message
            tone: tokens.critical

            // The last message: it stays put while the row leaves.
            property string _message: ""
            Connections {
                target: root

                function onMessageChanged() {
                    if (root.message !== "")
                        errorRow._message = root.message;
                }
            }
        }
        StatusRow {
            kind: "busy"
            symbol: "key"
            label: Strings.tr("Verifying…") // i18n: no
            tone: tokens.textMuted
        }
        StatusRow {
            kind: "caps"
            symbol: "keyboard_capslock"
            label: Strings.tr("Caps Lock on") // i18n: no
            tone: tokens.warning
        }
    }

    // --- Power -------------------------------------------------------------

    // Same as the lock screen (lock/LockView.qml): bottom right, power off and
    // restart, never suspend, each only if SDDM says it can. The first click (or
    // Space / Enter with Tab focus) arms the button: it turns `critical` and the
    // pill grows leftwards with "Tap again to power off"; the second one calls
    // sddm.powerOff() or sddm.reboot(). It disarms on its own after powerArmMs,
    // on typing or on touching anything else. `test` in theme.conf (only
    // `install.sh --test`) shows them even if SDDM does not offer them and calls
    // nothing.
    readonly property bool testing: tokens.str("test", "") === "1"
    readonly property bool canPowerOff: testing || sddm.canPowerOff
    readonly property bool canReboot: testing || sddm.canReboot
    property string armed: ""
    property string _armedLast: "poweroff"
    onArmedChanged: if (armed !== "") _armedLast = armed
    function pressPower(action: string) {
        if (accepted)
            return;
        if (armed !== action) {
            armed = action;
            disarm.restart();
            return;
        }
        armed = "";
        disarm.stop();
        if (testing)
            console.log(`ferox: ${action} (test, sddm not called)`);
        else if (action === "poweroff")
            sddm.powerOff();
        else if (action === "reboot")
            sddm.reboot();
    }
    onAcceptedChanged: armed = ""
    Timer {
        id: disarm
        interval: tokens.powerArmMs
        onTriggered: root.armed = ""
    }
    Spring {
        id: armedIn
        token: root.armed !== "" ? tokens.smooth : tokens.smoothExit
        to: root.armed !== "" ? 1 : 0
    }

    Glass {
        id: power

        readonly property int pad: tokens.space.xs
        readonly property real armedShown: Math.max(0, armedIn.value)

        theme: tokens
        visible: root.withField && (root.canPowerOff || root.canReboot)
        anchors.right: parent.right
        anchors.rightMargin: tokens.space.xxl
        y: root.height - tokens.space.xxl - height + tokens.offsetAt(root.uiShown)
        width: powerButtons.width + pad * 2 + (armedLabel.implicitWidth + tokens.space.md) * armedShown
        height: tokens.hitTarget + pad * 2
        material: tokens.materialRegular
        outline: tokens.mix(tokens.outline, tokens.criticalOutline, armedShown)
        sheen: tokens.sheen
        opacity: root.uiShown
        scale: tokens.scaleAt(root.uiShown)

        Item {
            anchors.left: parent.left
            anchors.leftMargin: tokens.space.md
            anchors.right: powerButtons.left
            anchors.verticalCenter: parent.verticalCenter
            height: armedLabel.implicitHeight
            clip: true

            Text {
                id: armedLabel

                text: root._armedLast === "reboot" ? Strings.tr("Tap again to restart") : Strings.tr("Tap again to power off") // i18n: no
                font: tokens.body
                color: tokens.critical
                renderType: tokens.textRenderType
                opacity: Math.min(1, power.armedShown)
            }
        }

        Row {
            id: powerButtons

            anchors.right: parent.right
            anchors.rightMargin: power.pad
            anchors.verticalCenter: parent.verticalCenter

            PowerButton {
                visible: root.canPowerOff
                action: "poweroff"
                symbol: "power_settings_new"
            }
            PowerButton {
                visible: root.canReboot
                action: "reboot"
                symbol: "restart_alt"
            }
        }
    }

    // A power button, like ui/Pressable: hover and press on the next frame, the
    // action on release, the accent ring with Tab focus, and Space / Enter work
    // like a click.
    component PowerButton: Item {
        id: button

        property string action
        property string symbol
        property bool keyDown: false
        readonly property bool armedHere: root.armed === action
        readonly property bool pressed: area.containsPress || keyDown

        width: tokens.hitTarget
        height: tokens.hitTarget
        activeFocusOnTab: true
        enabled: !root.accepted

        function isActionKey(key: int): bool {
            return key === Qt.Key_Space || key === Qt.Key_Return || key === Qt.Key_Enter;
        }
        Keys.onPressed: event => {
            if (!isActionKey(event.key)) {
                root.fromButton(event);
                return;
            }
            if (!event.isAutoRepeat)
                keyDown = true;
            event.accepted = true;
        }
        Keys.onReleased: event => {
            if (!keyDown || event.isAutoRepeat || !isActionKey(event.key))
                return;
            keyDown = false;
            event.accepted = true;
            root.pressPower(action);
        }
        onActiveFocusChanged: if (!activeFocus) keyDown = false

        Spring {
            id: hover
            token: area.containsMouse ? tokens.snappy : tokens.hoverLeave
            to: area.containsMouse ? 1 : 0
        }
        Spring {
            id: press
            token: button.pressed ? tokens.snappy : tokens.snappyExit
            to: button.pressed ? 1 : 0
        }
        Spring {
            id: ring
            token: tokens.snappy
            to: button.activeFocus ? 1 : 0
        }
        Spring {
            id: armedTint
            token: button.armedHere ? tokens.snappy : tokens.snappyExit
            to: button.armedHere ? 1 : 0
        }

        MouseArea {
            id: area

            anchors.fill: parent
            hoverEnabled: true
            onClicked: root.pressPower(button.action)
        }

        Item {
            anchors.fill: parent
            scale: tokens.pressAt(Math.max(0, press.value))

            // The fill cross-fades, like SymbolIcon in the shell.
            PowerGlyph {
                symbol: button.symbol
                tint: armedTint.value
                fill: 0
                opacity: 1 - Math.max(0, Math.min(1, armedTint.value))
            }
            PowerGlyph {
                symbol: button.symbol
                tint: armedTint.value
                fill: 1
                opacity: Math.max(0, Math.min(1, armedTint.value))
            }
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: tokens.hoverTint
                opacity: Math.max(0, Math.min(1, hover.value))
            }
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: tokens.pressTint
                opacity: Math.max(0, Math.min(1, press.value))
            }
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: "transparent"
                border.width: tokens.focusWidth
                border.color: tokens.accent
                opacity: Math.max(0, Math.min(1, ring.value))
            }
        }
    }

    component PowerGlyph: Text {
        property string symbol
        property real tint
        property int fill

        anchors.centerIn: parent
        text: symbol
        color: tokens.mix(tokens.textMuted, tokens.critical, tint)
        renderType: Text.CurveRendering
        font.family: tokens.symbolFamily
        font.pixelSize: tokens.space.lg + tokens.space.xs
        font.variableAxes: ({ "FILL": fill, "wght": 400, "opsz": 20 })
    }

    component StatusRow: Row {
        id: row

        property string kind
        property string symbol
        property string label
        property color tone

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        spacing: tokens.space.xs
        opacity: Math.max(0, Math.min(1, rowIn.value))
        visible: opacity > 0

        Spring {
            id: rowIn
            token: root.status === row.kind ? tokens.snappy : tokens.snappyExit
            to: root.status === row.kind ? 1 : 0
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: row.symbol
            color: row.tone
            renderType: Text.CurveRendering
            font.family: tokens.symbolFamily
            font.pixelSize: tokens.space.lg + tokens.space.xs
            font.variableAxes: ({ "FILL": 1, "wght": 400, "opsz": 20 })
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: row.label
            font: tokens.body
            color: row.tone
            renderType: tokens.textRenderType
        }
    }
}
