pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Quickshell
import qs.motion
import qs.theme
import qs.ui
import qs.fondo
import qs.maquetas
import qs.services as Services

// Lo que se ve en un monitor bloqueado: el fondo de escritorio de ese
// monitor (Fondo.pathOf), un velo (Theme.lockDim), el reloj grande con la
// fecha y, solo en el monitor del campo (Bloqueo.fieldScreen), el campo de
// contraseña: una pastilla de vidrio con puntos y un mensaje debajo. La usan
// BloqueoLock (una por superficie del lock) y BloqueoDemo.
//
// Entra cuando el fondo terminó de decodificarse: el fondo llega
// acercándose desde negro (Motion.zoomAt, `gentle`) y el resto con él
// (fade + scaleAt + offsetAt). Al desbloquear sale todo menos el fondo
// (`smoothExit`), que es el mismo del escritorio, y recién ahí se suelta el
// lock (Bloqueo._finish). Un rechazo sacude el campo (Motion.shakeSteps
// sobre un `snappy`); con reducedMotion no hay sacudida, queda el mensaje.
//
// Teclado: cualquier monitor que tenga el foco escribe en Bloqueo.buffer.
// Enter verifica, Esc vacía el campo, Backspace borra (Ctrl+Backspace, todo).
// El vidrio desenfoca el fondo en QML (MultiEffect, una vez por imagen):
// Hyprland no le pone blur a las superficies del lock.
Item {
    id: root

    required property ShellScreen screen
    // `screen` vuelve null cuando el compositor suelta la superficie del
    // lock: los ?. evitan los TypeError del desarmado.
    readonly property bool withField: screen?.name === Bloqueo.fieldScreen
    readonly property string wallpaper: screen ? Fondo.pathOf(screen.name) : ""
    // Fondo listo para entrar (o no hay: entra el tinte solo).
    readonly property bool loaded: wallpaper === "" || wall.status === Image.Ready || wall.status === Image.Error

    readonly property int fieldW: Theme.space.xxl * 10
    readonly property int fieldH: Theme.hitTarget + Theme.space.lg
    readonly property int fieldPad: Theme.space.xl
    readonly property int maxDots: Math.floor((fieldW - fieldPad * 2 + Theme.lockDotGap) / (Theme.lockDot + Theme.lockDotGap))
    // Puntos prendidos. Uno nuevo entra con un pop (Theme.lockDotFrom → 1,
    // `bouncy`) y el borrado sale al revés (`snappyExit`); el grupo se
    // recentra con `smooth`. Si se van varios juntos (rechazo, Esc) salen en
    // barrido de izquierda a derecha (Motion.stagger), mientras el campo se
    // sacude.
    readonly property int dotCount: Math.min(Bloqueo.buffer.length, maxDots)
    property int _dotsOn: 0
    onDotCountChanged: {
        const n = dotCount;
        const swept = _dotsOn - n > 1;
        for (let i = Math.min(n, _dotsOn); i < Math.max(n, _dotsOn); i++)
            dots.itemAt(i)?.show(i < n, swept ? Motion.stagger(i - n) : 0);
        _dotsOn = n;
    }

    // Entrada del fondo y del resto; el resto también sale al desbloquear.
    Spring {
        id: bgIn
        objectName: "bloqueo.fondo"
        token: Motion.gentle
        fade: true
        to: root.loaded ? 1 : 0
    }
    Spring {
        id: ui
        objectName: "bloqueo.ui"
        token: Bloqueo.unlocking ? Motion.smoothExit : Motion.gentle
        fade: true
        to: root.loaded && !Bloqueo.unlocking ? 1 : 0
        onSettled: {
            if (Bloqueo.unlocking && value === 0)
                Bloqueo._finish();
        }
    }
    // Sacudida del campo, en píxeles.
    Spring {
        id: shake
        objectName: "bloqueo.sacudida"
        token: Motion.snappy
    }
    Timer {
        id: shaker
        property int step: 0
        interval: Motion.shakeStep
        repeat: true
        onTriggered: {
            shake.to = Motion.shakeSteps[step] * Motion.shakeOffset;
            step += 1;
            if (step >= Motion.shakeSteps.length)
                stop();
        }
    }
    Connections {
        target: Bloqueo

        function onRejected() {
            if (!root.withField || Motion.reducedMotion)
                return;
            shaker.step = 0;
            shaker.restart();
            shaker.triggered();
        }
    }

    // --- Teclado ---------------------------------------------------------

    focus: true
    Keys.onPressed: event => {
        event.accepted = true;
        switch (event.key) {
        case Qt.Key_Escape:
            Bloqueo.limpiar();
            return;
        case Qt.Key_Return:
        case Qt.Key_Enter:
            Bloqueo.enviar();
            return;
        case Qt.Key_Backspace:
            if (event.modifiers & Qt.ControlModifier)
                Bloqueo.limpiar();
            else
                Bloqueo.borrar();
            return;
        }
        // Lo imprimible, sin atajos de Ctrl ni Alt.
        if (event.text !== "" && event.text.charCodeAt(0) >= 32 && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier)))
            Bloqueo.escribir(event.text);
        else
            event.accepted = false;
    }

    // --- Fondo -----------------------------------------------------------

    Rectangle {
        anchors.fill: parent
        color: Theme.surface
    }

    Item {
        id: bg

        anchors.fill: parent
        opacity: bgIn.value
        scale: Motion.zoomAt(bgIn.value)

        Image {
            id: wall

            anchors.fill: parent
            source: root.wallpaper === "" ? "" : "file://" + root.wallpaper
            fillMode: Image.PreserveAspectCrop
            // El mismo tamaño que FondoWindow: con el fondo del shell la
            // imagen ya está decodificada en el caché.
            sourceSize: Qt.size(root.screen?.width ?? 0, root.screen?.height ?? 0)
            asynchronous: true
            cache: true
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.lockDim
        opacity: ui.value
    }

    // El fondo desenfocado, recortado a la forma del campo: el blur que en
    // las capas pone Hyprland. Se calcula una vez; la sacudida y la entrada
    // solo mueven la máscara.
    MultiEffect {
        anchors.fill: parent
        source: wall
        visible: root.withField && root.wallpaper !== "" && wall.status === Image.Ready
        opacity: ui.value
        blurEnabled: true
        blur: Theme.lockBlur
        blurMax: Theme.lockBlurMax
        autoPaddingEnabled: false
        maskEnabled: true
        maskSource: fieldMask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1.0
    }
    Item {
        id: fieldMask

        anchors.fill: parent
        layer.enabled: true
        visible: false

        Rectangle {
            x: field.x
            y: field.y
            width: field.width
            height: field.height
            scale: field.scale
            radius: height / 2
            antialiasing: true
        }
    }

    // --- Reloj -----------------------------------------------------------

    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.verticalCenter
        anchors.bottomMargin: Theme.space.xxl
        spacing: Theme.space.xs
        opacity: ui.value
        scale: Motion.scaleAt(ui.value)
        transform: Translate {
            y: -Motion.offsetAt(ui.value)
        }

        SwapText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Services.Time.time
            font: Theme.type.hero
        }
        SwapText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Services.Time.date
            font: Theme.type.title
            color: Theme.textMuted
        }
    }

    // --- Campo -----------------------------------------------------------

    Surface {
        id: field

        visible: root.withField
        x: Math.round((root.width - width) / 2) + shake.value
        y: Math.round(root.height / 2) + Theme.space.xl + Motion.offsetAt(ui.value)
        width: root.fieldW
        height: root.fieldH
        opacity: ui.value
        scale: Motion.scaleAt(ui.value)
        material: Theme.material.thick
        radius: Theme.radius.xl

        Spring {
            id: placeholder
            token: Bloqueo.buffer === "" ? Motion.snappy : Motion.snappyExit
            fade: true
            to: Bloqueo.buffer === "" ? 1 : 0
        }
        Spring {
            id: verifying
            token: Motion.snappy
            fade: true
            to: Bloqueo.busy ? 1 : 0
        }

        Text {
            x: root.fieldPad
            anchors.verticalCenter: parent.verticalCenter
            text: "Contraseña"
            font: Theme.type.body
            color: Theme.textMuted
            renderType: Theme.textRenderType
            opacity: placeholder.value
        }

        // Los puntos: uno por letra, centrados en el campo. Están creados
        // desde el arranque (uno por lugar) y se prenden y apagan: así el
        // que se borra puede salir animado. Ver dotCount.
        Spring {
            id: dotGroup
            objectName: "bloqueo.puntos"
            token: Motion.smooth
            to: root.dotCount
        }
        Repeater {
            id: dots
            model: root.withField ? root.maxDots : 0

            Rectangle {
                id: dot
                required property int index
                property bool on: false

                // Prende o apaga; un apagado con demora es parte del barrido.
                function show(v: bool, delay: int) {
                    sweep.stop();
                    if (!v && delay > 0) {
                        sweep.interval = delay;
                        sweep.start();
                    } else {
                        on = v;
                    }
                }

                x: root.fieldW / 2 + (index - (dotGroup.value - 1) / 2) * (Theme.lockDot + Theme.lockDotGap) - width / 2
                anchors.verticalCenter: parent.verticalCenter
                width: Theme.lockDot
                height: Theme.lockDot
                radius: width / 2
                color: Theme.text
                opacity: Math.max(0, Math.min(1, dotIn.value)) * (1 - verifying.value * (1 - Theme.mutedOpacity))
                scale: Motion.reducedMotion ? 1 : Theme.lockDotFrom + (1 - Theme.lockDotFrom) * Math.max(0, dotIn.value)

                Spring {
                    id: dotIn
                    token: dot.on ? Motion.bouncy : Motion.snappyExit
                    fade: true
                    to: dot.on ? 1 : 0
                }
                Timer {
                    id: sweep
                    onTriggered: dot.on = false
                }
                // Si el campo aparece con algo escrito (cambió el monitor
                // del campo), los puntos que ya estaban entran juntos.
                Component.onCompleted: on = index < root._dotsOn
            }
        }
    }

    // Mensaje: se desvanece con el último texto puesto.
    Text {
        id: message

        property string shown: ""

        anchors.horizontalCenter: parent.horizontalCenter
        y: field.y + field.height + Theme.space.md
        visible: root.withField
        text: shown
        font: Theme.type.body
        color: Bloqueo.messageIsError ? Theme.critical : Theme.textMuted
        renderType: Theme.textRenderType
        opacity: messageIn.value * ui.value

        Spring {
            id: messageIn
            token: Bloqueo.message !== "" ? Motion.snappy : Motion.snappyExit
            fade: true
            to: Bloqueo.message !== "" ? 1 : 0
        }
        Connections {
            target: Bloqueo

            function onMessageChanged() {
                if (Bloqueo.message !== "")
                    message.shown = Bloqueo.message;
            }
        }
    }
}
