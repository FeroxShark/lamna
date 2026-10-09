pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import QtQuick.Window

// El login de SDDM con la cara de la pantalla de bloqueo del shell
// (bloqueo/BloqueoVista.qml): fondo desenfocado con un velo, reloj grande
// con la fecha larga y el campo de vidrio con el avatar, los puntos y la
// línea de estado (contraseña incorrecta, verificando, Bloq Mayús). SDDM
// carga este archivo una vez por monitor; el campo va en el principal
// (theme.conf `salidas`, si no el primario de SDDM) y en el que tenga el
// teclado; los otros, solo el fondo y el reloj chico.
//
// Lo que da SDDM: sddm.login, userModel, sessionModel, keyboard.capsLock,
// config (theme.conf), primaryScreen. Nada más: sin Quickshell ni ~.
//
// Entrada como el bloqueo: el fondo llega acercándose desde el tinte
// (`gentle`) y el resto entra con él (fade + escala + desplazamiento). Al
// aceptar la contraseña todo sale (`smoothExit`) mientras arranca la sesión.
Rectangle {
    id: root

    width: Screen.width
    height: Screen.height
    color: tema.surface

    Tema {
        id: tema
        conf: config
    }

    // --- Monitor ---------------------------------------------------------

    // El primero de `salidas` que exista; si no hay ninguno, el primario.
    readonly property string formOutput: {
        const names = Qt.application.screens.map(s => s.name);
        const wanted = tema.str("salidas", "").split(",").map(s => s.trim()).filter(s => s !== "");
        return wanted.find(n => names.includes(n)) ?? "";
    }
    readonly property bool isForm: formOutput !== "" ? Screen.name === formOutput : primaryScreen
    readonly property bool withField: isForm || Window.active

    // --- Usuario y sesión ------------------------------------------------

    readonly property string user: tema.str("usuario", "") || userModel.lastUser || (users.count > 0 ? users.objectAt(0).name : "")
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

    // La sesión de theme.conf (`sesion`, la de uwsm); si no está, la última.
    readonly property int sessionIndex: {
        const want = tema.str("sesion", "hyprland-uwsm.desktop");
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

    // --- Estado ----------------------------------------------------------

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
            root.message = "Contraseña incorrecta";
            pw.text = "";
            root.shakeNow();
        }
        function onLoginSucceeded() {
            root.busy = false;
            root.accepted = true;
        }
    }

    // Lo que dice debajo del campo: el error, que PAM tarda, Bloq Mayús.
    readonly property string status: message !== "" ? "error" : busyShown ? "busy" : capsLock ? "caps" : ""
    property bool busyShown: false
    onBusyChanged: if (!busy) busyShown = false
    Timer {
        interval: tema.lockBusyDelayMs
        running: root.busy
        onTriggered: root.busyShown = true
    }

    // --- Movimiento ------------------------------------------------------

    readonly property bool loaded: wall.status === Image.Ready || wall.status === Image.Error || wall.status === Image.Null
    Spring {
        id: bgIn
        token: tema.gentle
        to: root.loaded ? 1 : 0
    }
    Spring {
        id: ui
        token: root.accepted ? tema.smoothExit : tema.gentle
        to: root.loaded && !root.accepted ? 1 : 0
    }
    readonly property real uiShown: Math.max(0, Math.min(1, ui.value))

    Spring {
        id: shake
        token: tema.snappy
    }
    Timer {
        id: shaker
        property int step: 0
        interval: tema.shakeStepMs
        repeat: true
        onTriggered: {
            shake.to = tema.shakeSteps[step] * tema.shakeOffset;
            step += 1;
            if (step >= tema.shakeSteps.length)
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
        token: root.message !== "" ? tema.snappy : tema.smoothExit
        to: root.message !== "" ? 1 : 0
    }

    // --- Teclado ---------------------------------------------------------

    // La contraseña vive en un TextInput invisible: los puntos son la vista.
    TextInput {
        id: pw

        visible: false
        focus: true
        echoMode: TextInput.Password
        maximumLength: 256
        readOnly: root.busy || root.accepted
        onTextChanged: if (text !== "") root.message = ""
        Keys.onPressed: event => {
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
    // Un click en cualquier lado devuelve el teclado al campo.
    MouseArea {
        anchors.fill: parent
        onPressed: pw.forceActiveFocus()
    }
    Component.onCompleted: pw.forceActiveFocus()

    // --- Fondo -----------------------------------------------------------

    Item {
        anchors.fill: parent
        opacity: Math.max(0, Math.min(1, bgIn.value))
        scale: tema.zoomAt(bgIn.value)

        Image {
            id: wall

            anchors.fill: parent
            source: tema.str("fondo", "") === "" ? "" : Qt.resolvedUrl(tema.str("fondo", ""))
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(root.width, root.height)
            asynchronous: true
            cache: true
        }
    }
    Rectangle {
        anchors.fill: parent
        color: tema.lockDim
        opacity: root.uiShown
    }

    // --- Reloj -----------------------------------------------------------

    property date now: new Date()
    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.now = new Date()
    }
    readonly property var locale: Qt.locale("es_AR")

    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.withField ? Math.round(root.height / 2) - tema.space.xxl * 2 - height : Math.round((root.height - height) / 2)
        spacing: root.withField ? tema.space.xs : 0
        opacity: root.uiShown
        scale: tema.scaleAt(root.uiShown)
        transform: Translate {
            y: -tema.offsetAt(root.uiShown)
        }
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: tema.shadow
            shadowBlur: 1.0
            shadowVerticalOffset: tema.shadowOffset / 2
            autoPaddingEnabled: true
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDateTime(root.now, "HH:mm")
            font: root.withField ? tema.hero : tema.heroSmall
            color: tema.text
            renderType: tema.textRenderType
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.locale.toString(root.now, root.withField ? "dddd d 'de' MMMM" : "dddd d")
            font: root.withField ? tema.title : tema.body
            color: tema.textMuted
            renderType: tema.textRenderType
        }
    }

    // --- Campo -----------------------------------------------------------

    readonly property int fieldW: tema.lockFieldWidth
    readonly property int fieldH: tema.hitTarget + tema.space.lg
    readonly property int fieldPad: tema.space.xl
    readonly property int avatarInset: tema.space.sm
    readonly property int avatarSize: fieldH - avatarInset * 2
    readonly property int dotsLeft: avatarInset + avatarSize + tema.space.md
    readonly property real dotsCenter: (dotsLeft + fieldW - fieldPad) / 2
    readonly property int maxDots: Math.floor((fieldW - fieldPad - dotsLeft + tema.lockDotGap) / (tema.lockDot + tema.lockDotGap))
    readonly property int dotCount: Math.min(pw.length, maxDots)
    property int _dotsOn: 0
    onDotCountChanged: {
        const n = dotCount;
        const swept = _dotsOn - n > 1;
        for (let i = Math.min(n, _dotsOn); i < Math.max(n, _dotsOn); i++)
            dots.itemAt(i)?.show(i < n, swept ? tema.stagger(i - n) : 0);
        _dotsOn = n;
    }

    Glass {
        id: field

        tema: tema
        visible: root.withField
        x: Math.round((root.width - width) / 2) + shake.value
        y: Math.round(root.height / 2) + tema.space.xl + tema.offsetAt(root.uiShown)
        width: root.fieldW
        height: root.fieldH
        opacity: root.uiShown
        scale: tema.scaleAt(root.uiShown)
        material: tema.materialThick
        outline: tema.mix(tema.outline, tema.criticalOutline, errorTint.value)
        sheen: tema.sheen

        Spring {
            id: placeholder
            token: pw.length === 0 ? tema.snappy : tema.snappyExit
            to: pw.length === 0 ? 1 : 0
        }
        Spring {
            id: verifying
            token: tema.snappy
            to: root.busy ? 1 : 0
        }

        // El avatar que instalar.sh copió; si no hay, la inicial sobre el
        // acento.
        Rectangle {
            id: avatar

            x: root.avatarInset
            anchors.verticalCenter: parent.verticalCenter
            width: root.avatarSize
            height: root.avatarSize
            radius: width / 2
            color: tema.accent

            Text {
                anchors.centerIn: parent
                visible: face.status !== Image.Ready
                text: root.initial
                font: tema.title
                color: tema.accentText
                renderType: tema.textRenderType
            }
            Image {
                id: face

                anchors.fill: parent
                visible: false
                source: tema.str("avatar", "") === "" ? "" : Qt.resolvedUrl(tema.str("avatar", ""))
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
            text: root.realName !== "" ? `Contraseña de ${root.realName}` : "Contraseña"
            font: tema.body
            color: tema.textMuted
            renderType: tema.textRenderType
            opacity: Math.max(0, Math.min(1, placeholder.value))
        }

        Spring {
            id: dotGroup
            token: tema.smooth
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

                x: root.dotsCenter + (index - (dotGroup.value - 1) / 2) * (tema.lockDot + tema.lockDotGap) - width / 2
                anchors.verticalCenter: parent.verticalCenter
                width: tema.lockDot
                height: tema.lockDot
                radius: width / 2
                color: tema.text
                opacity: Math.max(0, Math.min(1, dotIn.value)) * (1 - verifying.value * (1 - tema.mutedOpacity))
                scale: tema.lockDotFrom + (1 - tema.lockDotFrom) * Math.max(0, dotIn.value)

                Spring {
                    id: dotIn
                    token: dot.on ? tema.bouncy : tema.snappyExit
                    to: dot.on ? 1 : 0
                }
                Timer {
                    id: sweep
                    onTriggered: dot.on = false
                }
            }
        }
    }

    // --- Estado ----------------------------------------------------------

    Item {
        visible: root.withField
        anchors.horizontalCenter: parent.horizontalCenter
        y: field.y + field.height + tema.space.md
        width: root.fieldW
        height: tema.hitTarget
        opacity: root.uiShown

        StatusRow {
            id: errorRow

            kind: "error"
            symbol: "error"
            label: _message
            tone: tema.critical

            // El último mensaje: la salida lo deja quieto.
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
            label: "Verificando…"
            tone: tema.textMuted
        }
        StatusRow {
            kind: "caps"
            symbol: "keyboard_capslock"
            label: "Bloq Mayús activado"
            tone: tema.warning
        }
    }

    component StatusRow: Row {
        id: row

        property string kind
        property string symbol
        property string label
        property color tone

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        spacing: tema.space.xs
        opacity: Math.max(0, Math.min(1, rowIn.value))
        visible: opacity > 0

        Spring {
            id: rowIn
            token: root.status === row.kind ? tema.snappy : tema.snappyExit
            to: root.status === row.kind ? 1 : 0
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: row.symbol
            color: row.tone
            renderType: Text.CurveRendering
            font.family: tema.symbolFamily
            font.pixelSize: tema.space.lg + tema.space.xs
            font.variableAxes: ({ "FILL": 1, "wght": 400, "opsz": 20 })
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: row.label
            font: tema.body
            color: row.tone
            renderType: tema.textRenderType
        }
    }
}
