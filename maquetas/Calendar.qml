pragma ComponentBehavior: Bound

import QtQuick
import qs.configuracion
import qs.debug
import qs.motion
import qs.services as Services
import qs.theme
import qs.ui

// Calendario (pedido de Ferox 2026-10-07): un popup que nace del reloj de la
// pastilla (click) y cuelga debajo. El mes en grilla, la semana empieza el
// lunes, nombres en español, el día de hoy lleno con el acento. Sin eventos.
//
// Debajo del mes, el clima (Services.Clima: ahora y las próximas horas) y un
// temporizador rápido (Services.Temporizador: unos botones de minutos y un
// campo para otra duración; mientras corre muestra lo que falta y se cancela
// con la cruz; la pastilla muestra la cuenta junto a la fecha). Las dos
// zonas tienen alto fijo: el popup no cambia de tamaño al llegar el clima ni
// al arrancar el temporizador.
//
// Las flechas de la cabecera, la ruedita sobre el popup y ← → del teclado
// cambian de mes; click en el título vuelve al de hoy. El mes nuevo entra
// desde el lado hacia el que se va mientras el viejo sale por el otro: dos
// páginas que se cruzan (fade + corrimiento de Motion.offsetAt), nunca un
// swap seco. Las 42 celdas (6 semanas) están siempre: el alto no cambia.
//
// Cierra con Esc, con click afuera (el HyprlandFocusGrab de la pastilla,
// igual que el selector de salida), con otro click en el reloj o al abrir
// el launcher, el apagado o el selector. La ventana suma su rect a la
// máscara de input mientras está abierto (`pickZone` de MaquetaWindow).
// Irse con el mouse no lo cierra.
//
//     Calendar { origin: clock; today: datos.clock.date }
Popup {
    id: root

    objectName: "calendario"
    edge: Qt.BottomEdge
    material: Theme.material.regular
    radius: Theme.radius.lg
    padding: Theme.space.sm

    // Hoy (de un SystemClock: a la medianoche cambia solo).
    property date today: new Date()
    // Meses desde el de hoy que se están mostrando.
    property int offset: 0

    readonly property int cell: Theme.hitTarget
    readonly property int headerH: Theme.hitTarget
    readonly property int weekdayH: Theme.space.xl
    readonly property int gridW: cell * 7
    readonly property int gridH: cell * 6
    readonly property int gridTop: headerH + weekdayH
    // El clima del popup (la fila de ahora y la tira de horas). Las pastillas
    // divididas (Propuesta) lo sacan: ahí vive en su propio popup, el del clima
    // de la pastilla. Apagado, la sección no ocupa nada.
    property bool conClima: true
    // Clima: la fila de ahora y la tira de horas.
    readonly property int sectionGap: Theme.space.lg
    readonly property int nowH: Theme.hitTarget
    readonly property int hourW: Math.floor(gridW / Services.Clima.horasN)
    readonly property int hourH: Theme.space.xl * 3
    readonly property int climaTop: gridTop + gridH + sectionGap
    readonly property int climaH: conClima ? nowH + Theme.space.sm + hourH : 0
    // Temporizador: una fila de botones (o la cuenta) y una de campo (o la barra).
    readonly property int timerTop: conClima ? climaTop + climaH + sectionGap : climaTop
    readonly property int timerH: Theme.hitTarget * 2 + Theme.space.sm
    readonly property var presets: [5, 10, 15, 30]
    readonly property real cellRadius: cell / 2
    readonly property var weekdays: ["lu", "ma", "mi", "ju", "vi", "sá", "do"]
    readonly property var locale: Qt.locale("es_AR")

    readonly property int shownYear: _ym(offset).year
    readonly property int shownMonth: _ym(offset).month
    readonly property bool busy: animating || pagesMoving > 0
    property int pagesMoving: 0

    // Para `calendario status` y el checklist (Debug.spamTargets).
    readonly property string spamName: "calendario"
    // Anotarse en Debug.spamTargets (solo el del principal).
    property bool register: true
    property int spamLeft: 0
    property real maxStep: 0
    readonly property bool spamQuiet: !open && !busy
    property int opens: 0
    property int flips: 0

    function _ym(months: int): var {
        const d = new Date(today.getFullYear(), today.getMonth() + months, 1);
        return { year: d.getFullYear(), month: d.getMonth() };
    }

    // Avanza (o retrocede) `delta` meses.
    function flip(delta: int) {
        if (delta === 0)
            return;
        offset += delta;
        _turn(delta > 0 ? 1 : -1);
    }
    function goToday() {
        if (offset === 0)
            return;
        const dir = offset > 0 ? -1 : 1;
        offset = 0;
        _turn(dir);
    }
    // La página de atrás pasa a mostrar el mes nuevo y entra desde `dir`;
    // la de adelante sale hacia el otro lado.
    property bool _onB: false
    function _turn(dir: int) {
        flips += 1;
        const incoming = pages.itemAt(_onB ? 0 : 1);
        const outgoing = pages.itemAt(_onB ? 1 : 0);
        outgoing.side = -dir;
        incoming.year = shownYear;
        incoming.month = shownMonth;
        incoming.side = dir;
        incoming.enter();
        _onB = !_onB;
    }

    onOpenChanged: {
        if (open) {
            opens += 1;
            forceActiveFocus();
        } else {
            resetSoon.restart();
        }
    }
    // Al cerrarse, ya invisible, vuelve al mes de hoy.
    Timer {
        id: resetSoon
        interval: Motion.lingerMs
        onTriggered: {
            if (root.open || root.offset === 0)
                return;
            root.offset = 0;
            root._syncFront();
        }
    }
    // La página de adelante muestra el mes elegido: al arrancar, al volver
    // a hoy cerrado y a la medianoche (cambia `today`).
    function _syncFront() {
        const page = pages.itemAt(_onB ? 1 : 0);
        if (!page)
            return;
        page.year = shownYear;
        page.month = shownMonth;
    }
    onTodayChanged: _syncFront()

    Keys.onPressed: event => {
        switch (event.key) {
        case Qt.Key_Escape:
            root.open = false;
            break;
        case Qt.Key_Left:
        case Qt.Key_PageUp:
            root.flip(-1);
            break;
        case Qt.Key_Right:
        case Qt.Key_PageDown:
            root.flip(1);
            break;
        case Qt.Key_Home:
            root.goToday();
            break;
        default:
            return;
        }
        event.accepted = true;
    }

    Component.onCompleted: {
        if (register)
            Debug.registrar(root);
    }
    Component.onDestruction: Debug.quitar(root)

    // --- Spam test ---------------------------------------------------------------

    function spamTest(perSecond: real, seconds: real) {
        maxStep = 0;
        spamLeft = Math.round(perSecond * seconds);
        spammer.interval = Math.round(1000 / perSecond);
        spammer.restart();
    }
    Timer {
        id: spammer
        repeat: true
        onTriggered: {
            root.open = !root.open;
            root.spamLeft -= 1;
            if (root.spamLeft > 0)
                return;
            stop();
            root.open = false;
        }
    }
    FrameAnimation {
        property real last: 0
        running: root.animating
        onTriggered: {
            root.maxStep = Math.max(root.maxStep, Math.abs(root.progress - last));
            last = root.progress;
        }
    }

    function describe(): string {
        return `calendario=${open ? "on" : "off"} mes=${shownYear}-${String(shownMonth + 1).padStart(2, "0")} desplazamiento=${offset} hoy=${Qt.formatDate(today, "yyyy-MM-dd")} animando=${busy} saltoMax=${maxStep.toFixed(4)} spam=${spamLeft} aperturas=${opens} cambiosDeMes=${flips}`;
    }

    // --- Contenido ---------------------------------------------------------------

    Item {
        id: content

        width: root.gridW
        height: root.timerTop + root.timerH

        // La ruedita cambia de mes (y no llega al volumen de la pastilla).
        // Un mes por muesca, aunque llegue en pedacitos (ui/WheelNotches).
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            onWheel: wheel => {
                const steps = monthNotches.feed(wheel.angleDelta.y);
                // Ruedita arriba = el mes anterior.
                if (steps !== 0)
                    root.flip(-steps);
                wheel.accepted = true;
            }

            WheelNotches {
                id: monthNotches
            }
        }

        // Cabecera: ‹ mes año ›.
        IconButton {
            x: 0
            y: 0
            icon: "chevron"
            objectName: "calendario.anterior"
            rotation: -90
            onClicked: root.flip(-1)
        }
        Pressable {
            objectName: "calendario.hoy"
            x: Math.round((content.width - width) / 2)
            y: 0
            width: title.implicitWidth + Theme.space.lg * 2
            height: root.headerH
            radius: height / 2
            padding: 0
            onClicked: root.goToday()

            SwapText {
                id: title

                x: Math.round((parent.width - width) / 2)
                y: Math.round((parent.height - height) / 2)
                width: implicitWidth
                height: implicitHeight
                text: `${root.locale.standaloneMonthName(root.shownMonth, Locale.LongFormat)} ${root.shownYear}`
                font: Theme.type.label
            }
        }
        IconButton {
            x: content.width - width
            y: 0
            icon: "chevron"
            objectName: "calendario.siguiente"
            rotation: 90
            onClicked: root.flip(1)
        }

        // Los días de la semana.
        Row {
            y: root.headerH

            Repeater {
                model: root.weekdays

                Text {
                    required property string modelData

                    width: root.cell
                    height: root.weekdayH
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: modelData
                    font: Theme.type.caption
                    color: Theme.textMuted
                    renderType: Theme.textRenderType
                }
            }
        }

        Item {
            y: root.headerH + root.weekdayH
            width: root.gridW
            height: root.gridH
            clip: true

            // Un mes: 6 semanas de lunes a domingo. La de adelante se ve; la
            // otra sale hacia el lado contrario al que entró la nueva.
            Repeater {
                id: pages

                model: 2
                onItemAdded: root._syncFront()

                Item {
                    id: page

                    required property int index
                    readonly property bool front: index === (root._onB ? 1 : 0)
                    property int year: 0
                    property int month: 0
                    // Hacia dónde está corrida mientras no se ve del todo: -1 izquierda, 1 derecha.
                    property int side: 1
                    // Días del mes anterior que completan la primera semana.
                    readonly property int lead: (new Date(year, month, 1).getDay() + 6) % 7

                    // Entra de cero (lo que mostraba era otro mes).
                    function enter() {
                        presence.jump(0);
                    }

                    width: root.gridW
                    height: root.gridH
                    x: side * Motion.offsetAt(presence.value)
                    opacity: Math.max(0, Math.min(1, presence.value))
                    visible: opacity > 0
                    enabled: false

                    Spring {
                        id: presence
                        objectName: "calendario.mes"
                        onRunningChanged: root.pagesMoving += running ? 1 : -1
                        token: page.front ? Motion.smooth : Motion.smoothExit
                        to: page.front ? 1 : 0
                        fade: true
                    }

                    Grid {
                        columns: 7

                        Repeater {
                            model: 42

                            Item {
                                id: day

                                required property int index
                                readonly property date when: new Date(page.year, page.month, 1 - page.lead + index)
                                readonly property bool inMonth: when.getMonth() === page.month
                                readonly property bool isToday: inMonth && when.getFullYear() === root.today.getFullYear() && when.getMonth() === root.today.getMonth() && when.getDate() === root.today.getDate()

                                width: root.cell
                                height: root.cell

                                Rectangle {
                                    anchors.fill: parent
                                    radius: root.cellRadius
                                    color: Theme.accent
                                    visible: day.isToday
                                }
                                Text {
                                    anchors.fill: parent
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                    text: day.when.getDate()
                                    font: Theme.type.body
                                    color: day.isToday ? Theme.accentText : day.inMonth ? Theme.text : Theme.textDisabled
                                    renderType: Theme.textRenderType
                                }
                            }
                        }
                    }
                }
            }
        }

        // --- Clima ---------------------------------------------------------------

        Rectangle {
            x: 0
            y: root.climaTop - root.sectionGap / 2
            width: content.width
            height: 1
            color: Theme.divider
            visible: root.conClima
        }

        // Ahora: ícono, grados y cómo está.
        Row {
            id: climaNow

            y: root.climaTop
            height: root.nowH
            spacing: Theme.space.sm
            opacity: Math.max(0, Math.min(1, climaShow.value))
            visible: root.conClima && opacity > 0

            Spring {
                id: climaShow
                token: Motion.smooth
                to: Services.Clima.listo ? 1 : 0
                fade: true
            }

            Simbolo {
                anchors.verticalCenter: parent.verticalCenter
                name: Services.Clima.simbolo
                size: Theme.space.xl
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: `${Services.Clima.grados}°`
                font: Theme.type.title
                color: Theme.text
                renderType: Theme.textRenderType
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Services.Clima.texto
                font: Theme.type.body
                color: Theme.textMuted
                renderType: Theme.textRenderType
            }
        }
        Text {
            y: root.climaTop
            height: root.nowH
            verticalAlignment: Text.AlignVCenter
            text: "Sin datos del clima"
            font: Theme.type.body
            color: Theme.textMuted
            renderType: Theme.textRenderType
            visible: root.conClima && !Services.Clima.listo
        }

        // Las próximas horas: hora, ícono, grados y, si va a llover, la probabilidad.
        Row {
            y: root.climaTop + root.nowH + Theme.space.sm
            opacity: climaNow.opacity
            visible: root.conClima && opacity > 0

            Repeater {
                model: Services.Clima.horas

                Column {
                    id: hour

                    required property var modelData

                    width: root.hourW
                    height: root.hourH
                    spacing: Theme.space.xs

                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: `${parseInt(hour.modelData.hora)} h`
                        font: Theme.type.caption
                        color: Theme.textMuted
                        renderType: Theme.textRenderType
                    }
                    Simbolo {
                        anchors.horizontalCenter: parent.horizontalCenter
                        name: hour.modelData.simbolo
                        size: Theme.space.lg + Theme.space.xs
                    }
                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: `${hour.modelData.grados}°`
                        font: Theme.type.label
                        color: Theme.text
                        renderType: Theme.textRenderType
                    }
                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: hour.modelData.lluvia >= 20 ? `${hour.modelData.lluvia}%` : " "
                        font: Theme.type.caption
                        color: Theme.levelLow
                        renderType: Theme.textRenderType
                    }
                }
            }
        }

        // --- Temporizador --------------------------------------------------------

        Rectangle {
            x: 0
            y: root.timerTop - root.sectionGap / 2
            width: content.width
            height: 1
            color: Theme.divider
        }

        Item {
            id: timer

            readonly property bool running: Services.Temporizador.activo

            y: root.timerTop
            width: content.width
            height: root.timerH

            Spring {
                id: timerMix
                token: Motion.smooth
                to: timer.running ? 1 : 0
                fade: true
            }

            // Para crear uno: minutos hechos y un campo para otra duración.
            Item {
                id: creating

                width: parent.width
                height: parent.height
                opacity: 1 - Math.max(0, Math.min(1, timerMix.value))
                visible: opacity > 0
                enabled: !timer.running

                Row {
                    spacing: Theme.space.xs

                    Repeater {
                        model: root.presets

                        Pressable {
                            id: preset

                            required property int modelData

                            objectName: `calendario.temporizador.${modelData}`
                            width: Math.floor((creating.width - Theme.space.xs * (root.presets.length - 1)) / root.presets.length)
                            height: Theme.hitTarget
                            radius: height / 2
                            padding: 0
                            onClicked: Services.Temporizador.iniciar(modelData * 60)

                            Text {
                                anchors.centerIn: parent
                                text: `${preset.modelData} min`
                                font: Theme.type.label
                                color: Theme.text
                                renderType: Theme.textRenderType
                            }
                        }
                    }
                }
                Rectangle {
                    y: Theme.hitTarget + Theme.space.sm
                    width: creating.width
                    height: Theme.hitTarget
                    radius: height / 2
                    color: Theme.tile
                    border.width: field.activeFocus || field.bad ? Theme.focusWidth : 0
                    border.color: field.bad ? Theme.critical : Theme.accent

                    Simbolo {
                        id: fieldIcon

                        x: Theme.space.md
                        anchors.verticalCenter: parent.verticalCenter
                        name: "timer"
                        size: Theme.space.lg
                        color: Theme.textMuted
                    }
                    TextInput {
                        id: field

                        property bool bad: false

                        objectName: "calendario.temporizador.campo"
                        anchors.fill: parent
                        anchors.leftMargin: fieldIcon.x + fieldIcon.width + Theme.space.sm
                        anchors.rightMargin: Theme.space.md
                        verticalAlignment: TextInput.AlignVCenter
                        font: Theme.type.body
                        color: Theme.text
                        selectionColor: Theme.activeFill
                        selectedTextColor: Theme.text
                        renderType: Theme.textRenderType
                        selectByMouse: true
                        maximumLength: 12
                        onTextChanged: bad = false
                        onAccepted: {
                            if (text.trim() === "")
                                return;
                            if (Services.Temporizador.start(text)) {
                                text = "";
                                root.forceActiveFocus();
                            } else {
                                bad = true;
                            }
                        }
                        // Esc borra lo escrito; sin nada, cierra el popup (sube a root).
                        Keys.onEscapePressed: event => {
                            event.accepted = text !== "";
                            text = "";
                        }

                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            visible: field.text === ""
                            text: "Otra: 20m, 1h30, 1:30"
                            font: Theme.type.body
                            color: Theme.textDisabled
                            renderType: Theme.textRenderType
                        }
                    }
                }
            }

            // Corriendo: lo que falta, de cuánto era y la cruz; abajo, lo transcurrido.
            Item {
                width: parent.width
                height: parent.height
                opacity: Math.max(0, Math.min(1, timerMix.value))
                visible: opacity > 0
                enabled: timer.running

                Text {
                    id: left

                    height: Theme.hitTarget
                    verticalAlignment: Text.AlignVCenter
                    text: Services.Temporizador.activo ? Services.Temporizador.texto : lastLeft
                    font: Theme.type.display
                    color: Theme.text
                    renderType: Theme.textRenderType

                    property string lastLeft: ""
                    onTextChanged: {
                        if (Services.Temporizador.activo)
                            lastLeft = Services.Temporizador.texto;
                    }
                }
                Text {
                    anchors.left: left.right
                    anchors.leftMargin: Theme.space.sm
                    y: left.y + left.baselineOffset - baselineOffset
                    text: `de ${Services.Temporizador.formato(Services.Temporizador.totalSeg)}`
                    font: Theme.type.body
                    color: Theme.textMuted
                    renderType: Theme.textRenderType
                }
                IconButton {
                    objectName: "calendario.temporizador.cancelar"
                    x: parent.width - width
                    icon: "close"
                    onClicked: Services.Temporizador.stop()
                }
                Rectangle {
                    y: Theme.hitTarget + Theme.space.sm + (Theme.hitTarget - height) / 2
                    width: parent.width
                    height: Theme.space.xs
                    radius: height / 2
                    color: Theme.track

                    Rectangle {
                        width: parent.width * Services.Temporizador.progreso
                        height: parent.height
                        radius: height / 2
                        color: Theme.accent
                    }
                }
            }
        }
    }
}
