pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Widgets
import qs.motion
import qs.theme
import qs.ui
import qs.fondo
import qs.i18n
import qs.maquetas
import qs.notifs
import qs.configuracion
import qs.services as Services

// Lo que se ve en un monitor bloqueado: el bloqueo Fantasma (Ferox
// 2026-11-15, dirección A "Profundidad"). Bloqueada y quieta
// (Bloqueo.despierto en falso), el fondo de escritorio de ese monitor
// (Fondo.pathOf) nítido, y si es un video, andando (BloqueoVideo). En el
// monitor del campo (Bloqueo.fieldScreen), arriba, el reloj gigante
// (Theme.lockHeroFont) detrás del personaje del fondo: encima del reloj va
// el mismo fondo enmascarado con el recorte del personaje (fondo/Recorte),
// así el personaje queda adelante. Si no hay recorte (un video, rembg sin
// instalar, sin personaje, o uno que taparía la hora) el reloj va adelante,
// con una sombra redonda y suave detrás (Theme.lockShade). La fecha larga va
// arriba del reloj y abajo, una fila de pastillas de info: la batería de la
// notebook, las notificaciones sin leer agrupadas por app (ícono y cuántas,
// nunca el contenido) y el clima (Services.Clima). En los otros monitores,
// el reloj chico y la fecha, en el centro.
//
// Despierta (una tecla, un click, mover el mouse) entra el desenfoque con el
// velo (Theme.lockBlur, Theme.lockDim), el personaje se funde (el reloj
// queda adelante), el reloj se achica (Theme.lockHeroAwake) y sube, la fecha
// y la info se van, y aparecen: el campo de contraseña, una pastilla de vidrio con la inicial (o
// ~/.face) de quien bloqueó y los puntos; debajo, el estado (contraseña
// incorrecta, verificando, Bloq Mayús); abajo, la música que suena con sus
// tres botones; abajo a la derecha, apagar y reiniciar (con confirmación:
// ver "Apagado"). Sin input Motion.lockGhostMs vuelve a fantasma (Bloqueo).
// La usan BloqueoLock (una por superficie del lock) y BloqueoDemo.
//
// Entra cuando el fondo terminó de decodificarse: el fondo llega
// acercándose desde el tinte (Motion.zoomAt, `gentle`), el reloj vuela desde
// el de la pastilla (traslado y escala, `gentle`) y la fecha y la info
// llegan con él (fade + offsetAt). Despertar y dormir van con `smooth` /
// `smoothExit`. Al desbloquear sale todo (`smoothExit`), el fondo queda
// nítido y el reloj vuelve volando a la pastilla; recién cuando los dos
// llegaron se suelta el lock (Bloqueo._finish) y aparece la pastilla de
// verdad en el mismo lugar. Un rechazo sacude el campo (Motion.shakeSteps
// sobre un `snappy`) y le enciende el contorno en `critical`; con
// reducedMotion no hay sacudida, vuelo ni desplazamientos, quedan los fades
// y el mensaje.
//
// Teclado: cualquier monitor que tenga el foco escribe en Bloqueo.buffer;
// toda tecla despierta (y la letra se escribe igual). Enter verifica, Esc
// vacía el campo, Backspace borra (Ctrl+Backspace, todo). Bloq Mayús le pide
// a Bloqueo que mire el estado del teclado. Tab lleva a los botones de
// apagado; escribir con el foco ahí lo devuelve al campo.
// El blur se hace en QML (MultiEffect, una vez por imagen; entrar y salir
// solo cambia cuánto; el video se pausa despierto, así el desenfoque no se
// rehace por cuadro): Hyprland no le pone blur a las superficies del lock.
Item {
    id: root

    required property ShellScreen screen
    // Mostrar lo de un monitor sin campo aunque este sea el del campo (la
    // demo de un lateral).
    property bool lateral: false
    // `screen` vuelve null cuando el compositor suelta la superficie del
    // lock: los ?. evitan los TypeError del desarmado.
    readonly property bool withField: !lateral && screen?.name === Bloqueo.fieldScreen
    readonly property string wallpaper: screen ? Fondo.pathOf(screen.name) : ""
    readonly property bool isVideo: Fondo.isVideo(wallpaper)
    // Fondo listo para entrar (o no hay: entra el tinte solo). De un video,
    // su póster (el cuadro que sacó miniaturas.sh) hasta que arranca.
    // Recién después del primer frame: con la imagen ya en el caché, el
    // Image está listo al crearse y los resortes nacerían en su destino (sin
    // entrada ni vuelo del reloj).
    // La primera entrada también espera la máscara del personaje (si hay),
    // así el reloj nace detrás; una que llega después (cambió el fondo con
    // el lock puesto) entra con su fundido, sin rehacer la entrada.
    readonly property bool loaded: _born && (wallpaper === "" || wall.status === Image.Ready || wall.status === Image.Error) && (_entered || mask.status !== Image.Loading)
    property bool _born: false
    property bool _entered: false
    // Fuera del cambio de `loaded` (si no, es un binding loop).
    onLoadedChanged: if (loaded) Qt.callLater(() => root._entered = true)
    Component.onCompleted: Qt.callLater(() => _born = true)

    // Profundidad: la máscara del personaje de este fondo (fondo/Recorte), o
    // "" si el reloj va adelante.
    readonly property string depthMask: withField && !isVideo && wallpaper !== "" ? Recorte.mascara(Fondo.imageOf(wallpaper), screen?.width ?? 0, screen?.height ?? 0) : ""
    Spring {
        id: depthIn
        objectName: "bloqueo.profundidad"
        token: Motion.smooth
        fade: true
        to: root.depthMask !== "" && mask.status === Image.Ready ? 1 : 0
    }
    readonly property real depthShown: Math.max(0, Math.min(1, depthIn.value))

    // Tinta: sobre un fondo claro (lo que se ve detrás de los números llega
    // a Theme.lockInkFrom) el reloj y la fecha toman el acento del fondo
    // oscurecido hasta contrastar (Theme.lockInk), sin sombra; si no, el
    // blanco con sombra. Cruza con `smooth` si cambia el fondo con el lock
    // puesto.
    readonly property real behindLuma: withField && !isVideo && wallpaper !== "" ? Recorte.luz(Fondo.imageOf(wallpaper), screen?.width ?? 0, screen?.height ?? 0) : -1
    readonly property bool inkOn: behindLuma >= Theme.lockInkFrom
    onInkOnChanged: if (!_entered) inkIn.jump(inkOn ? 1 : 0)
    Spring {
        id: inkIn
        objectName: "bloqueo.tinta"
        token: Motion.smooth
        fade: true
        to: root.inkOn ? 1 : 0
    }
    readonly property real inkShown: Math.max(0, Math.min(1, inkIn.value))
    readonly property color inkBase: Services.Ajustes.validAccent(Services.Ajustes.wallAccent) ? Services.Ajustes.wallAccent : Theme.surface
    readonly property color clockColor: Theme.mix(Theme.text, Theme.lockInk(inkBase, Math.max(0, behindLuma)), inkShown)

    // Despierta: el desenfoque, el velo y lo que se toca. Al desbloquear se
    // va con el resto.
    readonly property bool awake: Bloqueo.despierto && !Bloqueo.unlocking
    Spring {
        id: wake
        objectName: "bloqueo.despierto"
        token: root.awake ? Motion.smooth : Motion.smoothExit
        fade: true
        to: root.loaded && root.awake ? 1 : 0
    }
    readonly property real awakeShown: Math.max(0, Math.min(1, wake.value))
    // Lo que solo está despierta: el campo, el estado, la música, apagar.
    readonly property real controlsShown: uiShown * awakeShown

    readonly property int fieldW: Theme.lockFieldWidth
    readonly property int fieldH: Theme.hitTarget + Theme.space.lg
    readonly property int fieldPad: Theme.space.xl
    // La inicial va adentro de la pastilla, concéntrica.
    readonly property int avatarInset: Theme.space.sm
    readonly property int avatarSize: fieldH - avatarInset * 2
    // Los puntos se centran en lo que queda a la derecha de la inicial.
    readonly property int dotsLeft: avatarInset + avatarSize + Theme.space.md
    readonly property real dotsCenter: (dotsLeft + fieldW - fieldPad) / 2
    readonly property int maxDots: Math.floor((fieldW - fieldPad - dotsLeft + Theme.lockDotGap) / (Theme.lockDot + Theme.lockDotGap))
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

    // Lo que dice debajo del campo, de más a menos importante: el error, que
    // PAM está tardando, Bloq Mayús. Vacío = nada.
    readonly property string status: Bloqueo.message !== "" ? "error" : busyShown ? "busy" : Bloqueo.capsLock ? "caps" : ""
    // "Verificando…" solo si PAM tarda (Motion.lockBusyDelayMs).
    property bool busyShown: false
    Timer {
        interval: Motion.lockBusyDelayMs
        running: Bloqueo.busy
        onTriggered: root.busyShown = true
    }
    Connections {
        target: Bloqueo

        function onBusyChanged() {
            if (!Bloqueo.busy)
                root.busyShown = false;
        }
        function onBufferChanged() {
            root.armed = "";
        }
        function onUnlockingChanged() {
            root.armed = "";
        }
        // Dormida, los botones de apagado se deshabilitan: si uno tenía el
        // foco de Tab, el foco vuelve a la vista (si no, las teclas no
        // llegarían a ningún lado y no la despertarían).
        function onDespiertoChanged() {
            if (!Bloqueo.despierto)
                root._toField();
        }
    }

    // Entrada del fondo y del resto; el resto (y el blur) también sale al
    // desbloquear.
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
        onSettled: root._maybeFinish()
    }
    readonly property real uiShown: Math.max(0, Math.min(1, ui.value))
    // El vuelo del reloj: 0 = en la pastilla, 1 = en su lugar.
    Spring {
        id: fly
        objectName: "bloqueo.reloj"
        token: Bloqueo.unlocking ? Motion.smoothExit : Motion.gentle
        to: root.loaded && !Bloqueo.unlocking ? 1 : 0
        onSettled: root._maybeFinish()
    }
    // El lock se suelta cuando salió todo y el reloj llegó a la pastilla.
    function _maybeFinish() {
        if (Bloqueo.unlocking && !ui.running && ui.value === 0 && !fly.running && fly.value === 0)
            Bloqueo._finish();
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
    // El contorno del campo en `critical` mientras está el error.
    Spring {
        id: errorTint
        token: Bloqueo.messageIsError && Bloqueo.message !== "" ? Motion.snappy : Motion.smoothExit
        fade: true
        to: Bloqueo.messageIsError && Bloqueo.message !== "" ? 1 : 0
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
    // Tab da la vuelta: el campo, apagar, reiniciar y otra vez el campo.
    activeFocusOnTab: true
    // Las teclas que no toma un botón de apagado (todas menos Espacio y
    // Enter) suben hasta acá: el foco vuelve al campo y el botón se desarma.
    function _toField() {
        armed = "";
        if (!activeFocus)
            forceActiveFocus();
    }
    Keys.onPressed: event => {
        // Toda tecla despierta; la primera, dormida, se escribe igual.
        const wasAwake = Bloqueo.despierto;
        Bloqueo.despertar();
        event.accepted = true;
        switch (event.key) {
        case Qt.Key_Escape:
            _toField();
            if (wasAwake)
                Bloqueo.limpiar();
            return;
        case Qt.Key_Return:
        case Qt.Key_Enter:
            _toField();
            Bloqueo.enviar();
            return;
        case Qt.Key_Backspace:
            _toField();
            if (event.modifiers & Qt.ControlModifier)
                Bloqueo.limpiar();
            else
                Bloqueo.borrar();
            return;
        case Qt.Key_CapsLock:
            return;
        }
        // Lo imprimible, sin atajos de Ctrl ni Alt.
        if (event.text !== "" && event.text.charCodeAt(0) >= 32 && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier))) {
            _toField();
            Bloqueo.escribir(event.text);
        } else {
            event.accepted = false;
        }
    }
    // Al soltarla el teclado ya cambió de estado.
    Keys.onReleased: event => {
        if (event.key === Qt.Key_CapsLock) {
            event.accepted = true;
            Bloqueo.revisarMayus();
        }
    }

    // --- Fondo -----------------------------------------------------------

    Rectangle {
        anchors.fill: parent
        color: Theme.surface
    }
    // Tocar cualquier otra cosa desarma el botón de apagado; tocar
    // despierta.
    MouseArea {
        anchors.fill: parent
        onPressed: {
            root.armed = "";
            Bloqueo.despertar();
        }
    }
    // Mover el mouse despierta (y la mantiene despierta). El primer evento
    // es la superficie apareciendo debajo del cursor, no un movimiento; los
    // que siguen cuentan desde Theme.space.sm, por el temblor de un sensor.
    HoverHandler {
        property point last: Qt.point(-1, -1)

        onPointChanged: {
            const p = point.position;
            if (!hovered)
                return;
            if (last.x < 0) {
                last = p;
                return;
            }
            if (Math.abs(p.x - last.x) + Math.abs(p.y - last.y) < Theme.space.sm)
                return;
            last = p;
            Bloqueo.despertar();
        }
        onHoveredChanged: if (!hovered) last = Qt.point(-1, -1)
    }

    Item {
        id: bg

        anchors.fill: parent
        opacity: bgIn.value
        scale: Motion.zoomAt(bgIn.value)

        // El fondo nítido: la imagen (o el póster del video) y el video
        // encima. Sin desenfoque se dibuja tal cual; con desenfoque lo
        // dibuja el MultiEffect de abajo y este se esconde.
        Item {
            id: media

            anchors.fill: parent
            visible: !blurOn.visible

            Image {
                id: wall

                anchors.fill: parent
                source: root.wallpaper === "" ? "" : "file://" + Fondo.imageOf(root.wallpaper)
                fillMode: Image.PreserveAspectCrop
                // El mismo tamaño que FondoWindow: con el fondo del shell la
                // imagen ya está decodificada en el caché.
                sourceSize: Qt.size(root.screen?.width ?? 0, root.screen?.height ?? 0)
                asynchronous: true
                cache: true
            }
            Loader {
                anchors.fill: parent
                active: root.isVideo
                asynchronous: true
                sourceComponent: BloqueoVideo {
                    path: root.wallpaper
                    // Despierta se pausa: el desenfoque va sobre un cuadro
                    // quieto.
                    playing: !root.awake && !Bloqueo.unlocking
                }
            }
        }
        // El desenfoque sigue a despierta: entra con ella y se va al dormir o
        // al desbloquear, así lo último que se ve es el fondo del escritorio.
        MultiEffect {
            id: blurOn

            anchors.fill: parent
            source: media
            visible: wall.status === Image.Ready && root.awakeShown > 0.001
            blurEnabled: true
            blur: Theme.lockBlur * root.awakeShown
            blurMax: Theme.lockBlurMax
            autoPaddingEnabled: false
        }
    }

    // Fantasma: una sombra redonda y suave detrás del reloj y la info, para
    // que se lean sobre un fondo claro sin tapar el fondo. Despierta la
    // reemplaza el velo.
    Shape {
        anchors.fill: parent
        // Con el personaje adelante no va (le marcaría el borde), ni con la
        // tinta (oscurecería lo que tiene que contrastar).
        opacity: root.uiShown * (1 - root.awakeShown) * (1 - root.depthShown) * (1 - root.inkShown)
        visible: opacity > 0

        ShapePath {
            strokeWidth: -1
            fillGradient: RadialGradient {
                centerX: root.width / 2
                centerY: root.withField ? root.digitTop + root.digitH / 2 : root.height / 2
                centerRadius: root.width * Theme.lockShadeReach
                focalX: centerX
                focalY: centerY

                GradientStop {
                    position: 0
                    color: Theme.lockShade
                }
                GradientStop {
                    position: 1
                    color: Theme.alpha(Theme.lockShade, 0)
                }
            }
            startX: 0
            startY: 0
            PathLine {
                x: root.width
                y: 0
            }
            PathLine {
                x: root.width
                y: root.height
            }
            PathLine {
                x: 0
                y: root.height
            }
            PathLine {
                x: 0
                y: 0
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.lockDim
        opacity: root.awakeShown
    }

    // --- Reloj, fecha e info ---------------------------------------------

    // En el monitor del campo, el reloj gigante arriba (el borde de arriba
    // de los números en Theme.lockHeroTop), la fecha encima y la info abajo
    // de todo. En los otros, el reloj chico y la fecha en un bloque
    // centrado.
    readonly property font heroFont: withField ? Theme.lockHeroFont(height) : Theme.type.heroSmall
    TextMetrics {
        id: digit
        font: root.heroFont
        text: "0"
    }
    // Del borde de arriba de la caja del reloj al de los números.
    readonly property real heroInk: hero.baselineOffset + digit.tightBoundingRect.y
    readonly property real digitH: -digit.tightBoundingRect.y
    readonly property real blockH: digitH + Theme.space.lg + date.height
    readonly property real digitTop: withField ? Math.round(height * Theme.lockHeroTop) : Math.round((height - blockH) / 2)
    // Despierta (en el del campo) el reloj se achica y sube.
    readonly property real heroAwake: withField && !Motion.reducedMotion ? awakeShown : 0

    // De dónde nace el reloj: la hora de la pastilla (Theme.type.title, en
    // reposo centrada con la fecha al lado), arriba en el centro del monitor.
    TextMetrics {
        id: pillTime
        font: Theme.type.title
        text: Services.Time.time
    }
    TextMetrics {
        id: pillDate
        font: Theme.type.body
        text: Services.Time.date
    }
    readonly property real pillCx: (width - pillTime.advanceWidth - Theme.space.sm - pillDate.advanceWidth) / 2 + pillTime.advanceWidth / 2
    readonly property real pillCy: Math.round(HyprlandGaps.top * Theme.lateralGap) + Theme.lockChipHeight / 2
    readonly property real flyShown: Motion.reducedMotion ? 1 : fly.value
    readonly property real flyScale: Theme.type.title.pixelSize / heroFont.pixelSize

    SwapText {
        id: hero

        x: Math.round((root.width - width) / 2)
        y: Math.round(root.digitTop - root.heroInk)
        width: implicitWidth
        height: implicitHeight
        text: Services.Time.time
        font: root.heroFont
        color: root.clockColor
        // Con reducedMotion no vuela: entra y sale con un fade.
        opacity: Motion.reducedMotion ? root.uiShown : 1
        transform: [
            Scale {
                origin.x: hero.width / 2
                origin.y: hero.height / 2
                xScale: (root.flyScale + (1 - root.flyScale) * root.flyShown) * (1 - (1 - Theme.lockHeroAwake) * root.heroAwake)
                yScale: xScale
            },
            Translate {
                x: (1 - root.flyShown) * (root.pillCx - (hero.x + hero.width / 2))
                y: (1 - root.flyShown) * (root.pillCy - (hero.y + hero.height / 2)) - Theme.lockHeroLift * root.heroAwake
            }
        ]
        // Una sombra suave detrás de los números: sin desenfoque el fondo
        // puede ser claro. Se rehace al cambiar la hora, no por frame. Con
        // la tinta no va.
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Theme.shadow
            shadowOpacity: 1 - root.inkShown
            shadowBlur: 1.0
            shadowVerticalOffset: Theme.shadowOffset / 2
            autoPaddingEnabled: true
        }
    }

    // El personaje adelante del reloj: el mismo fondo (wall) enmascarado con
    // su recorte, con el movimiento del fondo para que calce. La máscara se
    // carga igual que el fondo (sourceSize y PreserveAspectCrop), así
    // coinciden píxel por píxel. Despierta se funde y el reloj queda
    // adelante, sobre el desenfoque. Entra con la vista (uiShown y el fondo
    // usan el mismo resorte) y al desbloquear no vuelve: el reloj regresa a
    // la pastilla por delante.
    Item {
        anchors.fill: parent
        opacity: root.uiShown * root.depthShown * (1 - root.awakeShown)
        scale: bg.scale
        visible: opacity > 0.001

        Image {
            id: mask

            anchors.fill: parent
            visible: false
            source: root.depthMask === "" ? "" : "file://" + root.depthMask
            fillMode: Image.PreserveAspectCrop
            sourceSize: wall.sourceSize
            asynchronous: true
            // Lista antes de entrar: nace en su lugar, sin fundido.
            onStatusChanged: if (status === Image.Ready && !root._entered) depthIn.jump(1)
        }
        MultiEffect {
            anchors.fill: parent
            source: wall
            maskEnabled: true
            maskSource: mask
            // El borde suave del recorte: con el umbral en 0,5 y el
            // derrame en 1 el alfa pasa por un smoothstep(0, 1), sin cortar.
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
            autoPaddingEnabled: false
        }
    }

    SwapText {
        id: date

        x: Math.round((root.width - width) / 2)
        // En el del campo, arriba del reloj; en los otros, debajo.
        y: (root.withField ? Math.round(root.digitTop - Theme.space.xxl * 2 - height) : Math.round(root.digitTop + root.digitH + Theme.space.lg)) + Motion.offsetAt(root.uiShown)
        width: implicitWidth
        height: implicitHeight
        text: root.withField ? Services.Time.longDate : Services.Time.date
        font: root.withField ? Theme.type.lockDate : Theme.type.body
        // Sin desenfoque el fondo puede ser claro: el tono pleno, con sombra
        // (o la tinta del reloj, sin sombra).
        color: root.withField ? root.clockColor : Theme.text
        // Despierta se va (en el del campo): queda el reloj solo.
        opacity: root.uiShown * (root.withField ? 1 - root.awakeShown : 1)
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Theme.shadow
            shadowOpacity: root.withField ? 1 - root.inkShown : 1
            shadowBlur: 1.0
            shadowVerticalOffset: Theme.shadowOffset / 4
            autoPaddingEnabled: true
        }
    }

    // La info: pastillas de vidrio en fila, centradas abajo. Cada una entra y
    // sale con su ancho (resorte, recortada), así las otras se corren de a
    // poco. Despierta se va: abajo aparece la música.
    Row {
        id: info

        visible: root.withField && opacity > 0
        x: Math.round((root.width - width) / 2)
        y: root.height - Theme.space.xxl * 2 - Theme.lockChipHeight + Motion.offsetAt(root.uiShown)
        opacity: root.uiShown * (1 - root.awakeShown)

        // La batería de la notebook: la pila con su nivel y el porcentaje
        // (la misma de la barra, sin el click) y cuánto queda.
        BloqueoChip {
            active: Services.BateriaPropia.presente && Services.BateriaPropia.listo

            Row {
                spacing: Theme.space.xs

                NotebookBattery {
                    anchors.verticalCenter: parent.verticalCenter
                    enabled: false
                    baseColor: Theme.text
                }
                SwapText {
                    anchors.verticalCenter: parent.verticalCenter
                    readonly property var bp: Services.BateriaPropia
                    readonly property string t: bp.duracion(bp.minutosRestantes)
                    visible: text !== ""
                    text: bp.cargando ? (t ? I18n.tr("full in {time}", { time: t }) : "") : bp.enchufada ? "" : t
                    font: Theme.type.body
                    color: Theme.textMuted
                }
            }
        }

        // Las notificaciones sin leer, por app: el ícono y cuántas, nunca
        // de quién ni qué dicen. Hasta tres apps; el resto, "+N".
        BloqueoChip {
            active: Notifs.unread > 0

            Row {
                spacing: Theme.space.sm

                Repeater {
                    model: Math.min(3, Notifs.unreadApps.length)

                    Row {
                        id: app

                        required property int index
                        readonly property var entry: Notifs.unreadApps[index] ?? ({})

                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Theme.space.xs
                        opacity: appIn.value

                        Spring {
                            id: appIn
                            token: Motion.smooth
                            fade: true
                        }
                        Component.onCompleted: appIn.to = 1

                        NotifArt {
                            anchors.verticalCenter: parent.verticalCenter
                            size: Theme.space.lg + Theme.space.xs
                            radius: Theme.radius.xs
                            image: ""
                            icon: app.entry.icon ?? ""
                            system: app.entry.system ?? false
                            appName: app.entry.app ?? ""
                        }
                        SwapText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: String(app.entry.count ?? "")
                            font: Theme.type.bodyStrong
                        }
                    }
                }
                SwapText {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: Notifs.unreadApps.length > 3
                    text: `+${Notifs.unreadApps.length - 3}`
                    font: Theme.type.body
                    color: Theme.textMuted
                }
            }
        }

        // El clima de ahora (Open-Meteo, Services.Clima).
        BloqueoChip {
            active: Services.Clima.listo

            Row {
                spacing: Theme.space.sm

                Simbolo {
                    anchors.verticalCenter: parent.verticalCenter
                    name: Services.Clima.simbolo
                    size: Theme.space.lg + Theme.space.xs
                }
                SwapText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: `${Services.Clima.grados}°`
                    font: Theme.type.body
                }
                SwapText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Services.Clima.texto
                    font: Theme.type.body
                    color: Theme.textMuted
                }
            }
        }
    }

    // --- Campo -----------------------------------------------------------

    Surface {
        id: field

        visible: root.withField && opacity > 0
        x: Math.round((root.width - width) / 2) + shake.value
        y: Math.round(root.height / 2 + Theme.space.xxl * 2) + Motion.offsetAt(root.controlsShown)
        width: root.fieldW
        height: root.fieldH
        opacity: root.controlsShown
        scale: Motion.scaleAt(root.controlsShown)
        material: Theme.material.thick
        radius: height / 2
        outline: Theme.mix(Theme.outline, Theme.criticalOutline, errorTint.value)
        sheen: Theme.sheen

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

        // Quién bloqueó: ~/.face si hay, si no la inicial sobre el acento.
        ClippingRectangle {
            x: root.avatarInset
            anchors.verticalCenter: parent.verticalCenter
            width: root.avatarSize
            height: root.avatarSize
            radius: width / 2
            color: Theme.accent

            Text {
                anchors.centerIn: parent
                visible: face.status !== Image.Ready
                text: Bloqueo.userInitial
                font: Theme.type.title
                color: Theme.accentText
                renderType: Theme.textRenderType
            }
            Image {
                id: face

                anchors.fill: parent
                source: Bloqueo.hasFace ? Bloqueo.faceUrl : ""
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(root.avatarSize * 2, root.avatarSize * 2)
                asynchronous: true
            }
        }

        Text {
            x: root.dotsLeft
            anchors.verticalCenter: parent.verticalCenter
            text: Bloqueo.userName !== "" ? I18n.tr("Password for {user}", { user: Bloqueo.userName }) : I18n.tr("Password")
            font: Theme.type.body
            color: Theme.textMuted
            renderType: Theme.textRenderType
            opacity: placeholder.value
        }

        // Los puntos: uno por letra, centrados a la derecha de la inicial.
        // Están creados desde el arranque (uno por lugar) y se prenden y
        // apagan: así el que se borra puede salir animado. Ver dotCount.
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

                x: root.dotsCenter + (index - (dotGroup.value - 1) / 2) * (Theme.lockDot + Theme.lockDotGap) - width / 2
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

    // --- Estado ----------------------------------------------------------

    // Una línea por estado, en el mismo lugar: al cambiar se cruzan.
    Item {
        id: statusLine

        visible: root.withField && opacity > 0
        anchors.horizontalCenter: parent.horizontalCenter
        y: field.y + field.height + Theme.space.md
        width: root.fieldW
        height: Theme.hitTarget
        opacity: root.controlsShown

        StatusRow {
            id: errorRow

            kind: "error"
            symbol: "error"
            label: _message
            tone: Bloqueo.messageIsError ? Theme.critical : Theme.textMuted

            // El último mensaje: la salida lo deja quieto.
            property string _message: ""
            Connections {
                target: Bloqueo

                function onMessageChanged() {
                    if (Bloqueo.message !== "")
                        errorRow._message = Bloqueo.message;
                }
            }
        }
        StatusRow {
            kind: "busy"
            symbol: "key"
            label: I18n.tr("Verifying…")
            tone: Theme.textMuted
        }
        StatusRow {
            kind: "caps"
            symbol: "keyboard_capslock"
            label: I18n.tr("Caps Lock on")
            tone: Theme.warning
        }
    }

    // --- Música ----------------------------------------------------------

    // Lo que suena, abajo: tapa, título, artista y los tres botones. Solo en
    // el monitor del campo y solo si hay un tema.
    Spring {
        id: musicIn
        token: Services.Musica.hasTrack ? Motion.smooth : Motion.smoothExit
        fade: true
        to: Services.Musica.hasTrack ? 1 : 0
    }
    Surface {
        id: music

        readonly property real shown: root.controlsShown * Math.max(0, Math.min(1, musicIn.value))
        readonly property int artSize: Theme.hitTarget + Theme.space.lg
        readonly property int pad: Theme.space.sm
        // El reproductor mientras está; al irse, la salida usa el último.
        property var player: null

        visible: root.withField && opacity > 0
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.height - Theme.space.xxl * 2 - height + Motion.offsetAt(shown)
        width: root.fieldW
        height: artSize + pad * 2
        radius: Theme.radius.xl
        material: Theme.material.regular
        outline: Theme.outline
        sheen: Theme.sheen
        opacity: shown
        scale: Motion.scaleAt(shown)

        Binding on player {
            when: Services.Musica.hasTrack
            restoreMode: Binding.RestoreNone
            value: Services.Musica.player
        }

        ClippingRectangle {
            id: art

            x: music.pad
            anchors.verticalCenter: parent.verticalCenter
            width: music.artSize
            height: music.artSize
            radius: music.radius - music.pad
            color: Theme.tile

            Simbolo {
                anchors.centerIn: parent
                visible: cover.status !== Image.Ready
                name: "music_note"
                color: Theme.textMuted
            }
            Image {
                id: cover

                anchors.fill: parent
                source: music.player?.trackArtUrl ?? ""
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(music.artSize * 2, music.artSize * 2)
                asynchronous: true
                cache: true
                opacity: coverIn.value

                Spring {
                    id: coverIn
                    token: Motion.smooth
                    fade: true
                    to: cover.status === Image.Ready ? 1 : 0
                }
            }
        }

        Column {
            anchors.left: art.right
            anchors.leftMargin: Theme.space.md
            anchors.right: controls.left
            anchors.rightMargin: Theme.space.sm
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.space.xs / 2

            SwapText {
                width: parent.width
                elide: Text.ElideRight
                text: music.player?.trackTitle ?? ""
                font: Theme.type.label
            }
            SwapText {
                width: parent.width
                elide: Text.ElideRight
                text: music.player?.trackArtist ?? ""
                font: Theme.type.caption
                color: Theme.textMuted
            }
        }

        Row {
            id: controls

            anchors.right: parent.right
            anchors.rightMargin: music.pad
            anchors.verticalCenter: parent.verticalCenter

            MusicButton {
                symbol: "skip_previous"
                enabled: music.player?.canGoPrevious ?? false
                onClicked: Services.Musica.anterior()
            }
            MusicButton {
                id: playPause

                enabled: music.player?.canTogglePlaying ?? false
                onClicked: Services.Musica.alternar()

                Spring {
                    id: playing
                    token: Motion.snappy
                    fade: true
                    to: music.player?.isPlaying ? 1 : 0
                }
                Simbolo {
                    anchors.centerIn: parent
                    name: "play_arrow"
                    filled: true
                    opacity: 1 - Math.max(0, Math.min(1, playing.value))
                }
                Simbolo {
                    anchors.centerIn: parent
                    name: "pause"
                    filled: true
                    opacity: Math.max(0, Math.min(1, playing.value))
                }
            }
            MusicButton {
                symbol: "skip_next"
                enabled: music.player?.canGoNext ?? false
                onClicked: Services.Musica.siguiente()
            }
        }
    }

    // --- Apagado ----------------------------------------------------------

    // Abajo a la derecha, chico: apagar y reiniciar, nunca suspender. El
    // primer click (o Espacio / Enter con el foco de Tab) arma el botón: se
    // tiñe de `critical` y la pastilla crece hacia la izquierda con "Tocá de
    // nuevo para apagar"; el segundo lo pide (Bloqueo.energia). Se desarma
    // solo a los Motion.powerArmMs, al escribir, al tocar otra cosa o al
    // desbloquear. Solo en el monitor del campo.
    property string armed: ""
    // El último armado: la salida deja quieto el texto.
    property string _armedLast: "apagar"
    onArmedChanged: {
        if (armed !== "")
            _armedLast = armed;
    }
    function tocarEnergia(action: string) {
        if (Bloqueo.unlocking)
            return;
        if (armed === action) {
            armed = "";
            disarm.stop();
            Bloqueo.energia(action);
            return;
        }
        armed = action;
        disarm.restart();
    }
    Timer {
        id: disarm
        interval: Motion.powerArmMs
        onTriggered: root.armed = ""
    }
    Spring {
        id: armedIn
        objectName: "bloqueo.apagado"
        token: root.armed !== "" ? Motion.smooth : Motion.smoothExit
        fade: true
        to: root.armed !== "" ? 1 : 0
    }

    Surface {
        id: power

        readonly property int pad: Theme.space.xs
        readonly property real armedShown: Math.max(0, armedIn.value)

        visible: root.withField && opacity > 0
        anchors.right: parent.right
        anchors.rightMargin: Theme.space.xxl
        y: root.height - Theme.space.xxl - height + Motion.offsetAt(root.controlsShown)
        // Crece hacia la izquierda con el aviso: un ancho explícito, fuera
        // de cualquier Layout, y el aviso recortado adentro.
        width: powerButtons.width + pad * 2 + (armedLabel.implicitWidth + Theme.space.md) * armedShown
        height: Theme.hitTarget + pad * 2
        radius: height / 2
        material: Theme.material.regular
        outline: Theme.mix(Theme.outline, Theme.criticalOutline, armedShown)
        sheen: Theme.sheen
        opacity: root.controlsShown
        scale: Motion.scaleAt(root.controlsShown)

        Item {
            anchors.left: parent.left
            anchors.leftMargin: Theme.space.md
            anchors.right: powerButtons.left
            anchors.verticalCenter: parent.verticalCenter
            height: armedLabel.implicitHeight
            clip: true

            Text {
                id: armedLabel

                text: root._armedLast === "reiniciar" ? I18n.tr("Tap again to restart") : I18n.tr("Tap again to power off")
                font: Theme.type.body
                color: Theme.critical
                renderType: Theme.textRenderType
                opacity: Math.min(1, power.armedShown)
            }
        }

        Row {
            id: powerButtons

            anchors.right: parent.right
            anchors.rightMargin: power.pad
            anchors.verticalCenter: parent.verticalCenter

            PowerButton {
                action: "apagar"
                symbol: "power_settings_new"
            }
            PowerButton {
                action: "reiniciar"
                symbol: "restart_alt"
            }
        }
    }

    // Un botón de apagado: con foco de Tab (el anillo del acento), y
    // Espacio / Enter lo tocan como un click.
    component PowerButton: Pressable {
        id: powerButton

        property string action
        property string symbol

        objectName: "bloqueo." + action
        width: Theme.hitTarget
        height: Theme.hitTarget
        radius: width / 2
        // Dormida no se ve: tampoco se toca ni toma el foco.
        enabled: !Bloqueo.unlocking && root.awake
        onClicked: root.tocarEnergia(action)

        Spring {
            id: buttonArmed
            token: root.armed === powerButton.action ? Motion.snappy : Motion.snappyExit
            fade: true
            to: root.armed === powerButton.action ? 1 : 0
        }
        Simbolo {
            anchors.centerIn: parent
            name: powerButton.symbol
            size: Theme.space.lg + Theme.space.xs
            filled: root.armed === powerButton.action
            color: Theme.mix(Theme.textMuted, Theme.critical, buttonArmed.value)
        }
    }

    // Un botón de la música: el tamaño de click de la barra, sin tomar el
    // foco (Tab y Espacio escriben la contraseña, no tocan la música).
    component MusicButton: Pressable {
        id: button

        property string symbol: ""

        width: Theme.hitTarget + Theme.space.xs
        height: Theme.hitTarget + Theme.space.xs
        radius: width / 2
        activeFocusOnTab: false
        opacity: enabled ? 1 : Theme.mutedOpacity

        Simbolo {
            anchors.centerIn: parent
            visible: button.symbol !== ""
            name: button.symbol
            filled: true
        }
    }

    // Una línea del estado debajo del campo: símbolo y texto de un color,
    // que se ve mientras root.status es la suya.
    component StatusRow: Row {
        id: row

        property string kind
        property string symbol
        property string label
        property color tone

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.space.xs
        opacity: Math.max(0, Math.min(1, rowIn.value))
        visible: opacity > 0

        Spring {
            id: rowIn
            token: root.status === row.kind ? Motion.snappy : Motion.snappyExit
            fade: true
            to: root.status === row.kind ? 1 : 0
        }
        Simbolo {
            anchors.verticalCenter: parent.verticalCenter
            name: row.symbol
            size: Theme.space.lg + Theme.space.xs
            filled: true
            color: row.tone
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: row.label
            font: Theme.type.body
            color: row.tone
            renderType: Theme.textRenderType
        }
    }
}
