pragma ComponentBehavior: Bound

import QtQuick
import qs.debug
import qs.motion
import qs.theme
import qs.ui

// Calendario (pedido de Ferox 2026-10-07): un popup que nace del reloj de la
// pastilla (click) y cuelga debajo. El mes en grilla, la semana empieza el
// lunes, nombres en español, el día de hoy lleno con el acento. Sin eventos.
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
        height: root.headerH + root.weekdayH + root.gridH

        // La ruedita cambia de mes (y no llega al volumen de la pastilla).
        // Acumula para el touchpad: un mes cada 120 de delta.
        MouseArea {
            property real acc: 0

            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            onWheel: wheel => {
                acc += wheel.angleDelta.y;
                const steps = acc > 0 ? Math.floor(acc / 120) : Math.ceil(acc / 120);
                if (steps !== 0) {
                    acc -= steps * 120;
                    // Ruedita arriba = el mes anterior.
                    root.flip(-steps);
                }
                wheel.accepted = true;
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
    }
}
