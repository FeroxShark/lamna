pragma ComponentBehavior: Bound

import QtQuick
import qs.debug
import qs.i18n
import qs.motion
import qs.theme
import qs.ui

// El menú de click derecho de los íconos de las ventanas (Workspaces),
// pedido de Ferox 2026-10-11: "Finalizar tarea", para una app colgada. El
// mismo vidrio y las mismas filas que el menú de la bandeja (TrayMenuPanel),
// en un solo nivel: cuelga debajo de la pastilla, centrado en el ícono y sin
// salirse de la pantalla. Cubre la ventana de la pastilla y está siempre en
// la escena (cerrado es opacidad 0): abrir crea solo las filas.
//
// Un ícono es una ventana: su título arriba, en texto secundario (decisión
// de Ferox 2026-10-11: con dos ventanas de la misma app no se sabía cuál se
// iba), y una fila, "Finalizar tarea". El "+N" resume varias: una fila por
// ventana con su título, para no matar la equivocada. Sin título, la app
// (lo resuelve quien arma `entries`).
//
// No mata nada: pide `killRequested(address)` y cierra. Cerrar (`close()`)
// lo decide la ventana (click afuera, otro popup, la pastilla que se
// repliega); se cierra solo si las ventanas de ese ícono cambian.
//
// Teclado: ↑ ↓ recorren las filas, Enter o Espacio activan la elegida (sin
// fila elegida no hacen nada: un Enter suelto no mata), Esc cierra.
//
//     WindowMenu { anchors.fill: parent; under: ...; onKillRequested: a => ... }
//     menu.toggle(zona, [{ address, title }])   // la zona de Workspaces
Item {
    id: root

    // Donde arranca: debajo de la pastilla.
    property real under: 0
    // Mientras la pastilla se mueve, sigue al ícono cuadro a cuadro.
    property bool tracking: false
    // Registrar el spam test en Debug (solo una pastilla por proceso).
    property bool spammable: false
    // Cuánto del sólido del modo gamer (0..1; ui/Surface).
    property real solid: 0

    // La zona del ícono de la que nació (Workspaces: tiene `key`, las
    // direcciones de sus ventanas) y la `key` que tenía al abrir.
    property Item origin: null
    property string originKey: ""
    property bool open: false
    // [{ address, title }]: una fila por ventana.
    property var entries: []
    // La fila iluminada (-1 = ninguna): la del mouse o la del teclado.
    property int current: -1

    signal killRequested(string address)

    // Margen con los bordes de la pantalla.
    readonly property real margin: Theme.space.sm
    readonly property real padding: Theme.space.xs
    readonly property real rowH: Theme.hitTarget - Theme.space.xs
    // El título de la ventana, arriba de la fila cuando es una sola: no es
    // una fila (ni el mouse ni el teclado lo eligen).
    readonly property real headerH: rowH - Theme.space.xs
    readonly property string header: entries.length === 1 ? (entries[0].title !== "" ? entries[0].title : I18n.tr("Untitled window")) : ""
    readonly property real headH: header !== "" ? headerH : 0
    readonly property real minW: Theme.space.xxl * 5
    readonly property real maxW: Theme.space.xxl * 11

    // De qué nace, en coordenadas propias, y la separación con eso.
    property rect anchorRect
    property real gap: Theme.space.xs
    property real naturalW: minW

    // Tamaño y lugar finales (sin resortes): lo que hay, hasta lo que entra.
    readonly property real targetW: Math.ceil(Math.max(minW, Math.min(maxW, naturalW, width - margin * 2)))
    readonly property real targetX: Math.round(Math.max(margin, Math.min(anchorRect.x + anchorRect.width / 2 - targetW / 2, width - targetW - margin)))
    readonly property real targetY: Math.round(anchorRect.y + anchorRect.height + gap)
    readonly property real maxH: Math.max(rowH + padding * 2, height - Theme.shadowMargin - margin - targetY)
    readonly property real targetH: Math.round(Math.min(headH + entries.length * rowH + padding * 2, maxH))

    readonly property real progress: reveal.value
    readonly property bool busy: reveal.running || widthSpring.running || heightSpring.running
    // El rectángulo de input, para la máscara de la ventana.
    readonly property rect zone: open ? Qt.rect(targetX, targetY, targetW, targetH) : Qt.rect(0, 0, 0, 0)

    // Veces que se abrió y tareas que se pidió finalizar, para verificar sin
    // mirar.
    property int opens: 0
    property int triggers: 0

    function label(index: int): string {
        const e = entries[index];
        if (!e)
            return "";
        if (entries.length === 1)
            return I18n.tr("End task");
        return I18n.tr("End {title}", { title: e.title !== "" ? `“${e.title}”` : I18n.tr("untitled window") });
    }

    function place() {
        if (!origin)
            return;
        const p = origin.mapToItem(root, 0, 0);
        anchorRect = Qt.rect(p.x, p.y, origin.width, origin.height);
        gap = Math.max(0, under - p.y - origin.height);
    }

    // Abre el menú de `zone` o, si ya es el abierto, lo cierra.
    function toggle(zone: Item, list: var) {
        if (open && origin === zone)
            close();
        else
            show(zone, list);
    }
    function show(zone: Item, list: var) {
        if (!zone || !list || list.length === 0)
            return;
        origin = zone;
        originKey = zone.key;
        entries = list;
        current = -1;
        flick.contentY = 0;
        // Las filas ya están (el Repeater las arma al asignar): el ancho
        // sale bien desde el primer frame, no el del menú anterior.
        measure();
        place();
        if (reveal.value <= 0) {
            widthSpring.jump(targetW);
            heightSpring.jump(targetH);
        }
        open = true;
        opens += 1;
        forceActiveFocus();
    }
    function close() {
        open = false;
        current = -1;
    }

    function activate(index: int) {
        const e = entries[index];
        if (!open || !e)
            return;
        triggers += 1;
        killRequested(e.address);
        close();
    }

    // Una tecla: "arriba", "abajo", "enter" o "esc". Devuelve si la usó.
    function key(name: string): bool {
        if (!open)
            return false;
        const n = entries.length;
        switch (name) {
        case "arriba":
        case "abajo":
            {
                const step = name === "abajo" ? 1 : -1;
                const from = current >= 0 ? current : (step > 0 ? -1 : 0);
                current = (((from + step) % n) + n) % n;
                showRow(current);
                return true;
            }
        case "enter":
            if (current >= 0)
                activate(current);
            return true;
        case "esc":
            close();
            return true;
        }
        return false;
    }

    Keys.onPressed: event => {
        const names = {
            [Qt.Key_Up]: "arriba",
            [Qt.Key_Down]: "abajo",
            [Qt.Key_Return]: "enter",
            [Qt.Key_Enter]: "enter",
            [Qt.Key_Space]: "enter",
            [Qt.Key_Escape]: "esc"
        };
        const name = names[event.key];
        if (name !== undefined)
            event.accepted = key(name);
    }

    // Las ventanas del ícono cambiaron (una se cerró, entró otra): las filas
    // ya no son las de ese ícono.
    readonly property bool lost: open && (!origin || origin.key !== originKey)
    onLostChanged: {
        if (lost)
            close();
    }
    onUnderChanged: {
        if (open)
            place();
    }
    FrameAnimation {
        running: root.open && root.tracking
        onTriggered: root.place()
    }

    // La fila `index` a la vista (el teclado).
    function showRow(index: int) {
        const top = headH + index * rowH;
        const bottom = top + rowH;
        let target = flick.contentY;
        if (top < target)
            target = top;
        else if (bottom > target + flick.height)
            target = bottom - flick.height;
        if (target === flick.contentY)
            return;
        wheel.spring.jump(flick.contentY);
        wheel.spring.to = Math.max(0, Math.min(target, flick.contentHeight - flick.height));
    }

    Spring {
        id: reveal
        objectName: "ventanas.menu"
        token: root.open ? Motion.smooth : Motion.smoothExit
        to: root.open ? 1 : 0
        fade: true
    }
    Spring {
        id: widthSpring
        objectName: "ventanas.menu.ancho"
        token: Motion.smooth
        to: root.targetW
    }
    Spring {
        id: heightSpring
        objectName: "ventanas.menu.alto"
        token: Motion.smooth
        to: root.targetH
    }

    Item {
        id: panel

        x: root.targetX
        y: root.targetY
        width: widthSpring.value
        height: heightSpring.value
        opacity: Math.max(0, Math.min(1, root.progress))
        enabled: root.open
        visible: opacity > 0

        // Crece desde el centro del ícono y arranca corrido hacia él.
        transform: [
            Scale {
                origin.x: root.anchorRect.x + root.anchorRect.width / 2 - panel.x
                origin.y: 0
                xScale: Motion.scaleAt(root.progress)
                yScale: xScale
            },
            Translate {
                y: -Motion.offsetAt(root.progress)
            }
        ]

        // La ruedita sobre el menú no llega al volumen de la pastilla.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            onWheel: wheel => wheel.accepted = true
        }

        Surface {
            anchors.fill: parent
            material: Theme.material.thick
            radius: Theme.radius.md
            outline: Theme.outline
            sheen: Theme.sheen
            solid: root.solid
        }

        Flickable {
            id: flick

            x: root.padding
            y: root.padding
            width: panel.width - root.padding * 2
            height: Math.max(0, panel.height - root.padding * 2)
            contentWidth: width
            contentHeight: column.height
            interactive: contentHeight > height + 1
            clip: true
            boundsBehavior: Flickable.DragOverBounds

            WheelScroll {
                id: wheel
                flickable: flick
            }

            Column {
                id: column

                width: flick.width

                Item {
                    id: head

                    readonly property real naturalW: Theme.space.sm * 2 + Math.ceil(headText.implicitWidth)

                    visible: root.headH > 0
                    width: column.width
                    height: root.headH

                    onNaturalWChanged: Qt.callLater(root.measure)

                    Text {
                        id: headText

                        x: Theme.space.sm
                        width: parent.width - Theme.space.sm * 2
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.header
                        font: Theme.type.label
                        color: Theme.textMuted
                        renderType: Theme.textRenderType
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                }

                Repeater {
                    id: rows

                    model: root.entries
                    onCountChanged: Qt.callLater(root.measure)

                    Item {
                        id: row

                        required property int index
                        readonly property bool lit: root.current === index
                        readonly property real naturalW: Theme.space.sm * 2 + Math.ceil(text.implicitWidth)

                        width: column.width
                        height: root.rowH

                        onNaturalWChanged: Qt.callLater(root.measure)

                        Spring {
                            id: lightSpring
                            token: row.lit ? Motion.snappy : Motion.hoverLeave
                            to: row.lit ? 1 : 0
                            fade: true
                        }
                        Spring {
                            id: pressSpring
                            token: area.pressed ? Motion.snappy : Motion.snappyExit
                            to: area.pressed ? 1 : 0
                            fade: true
                        }

                        Item {
                            anchors.fill: parent
                            scale: Motion.pressAt(pressSpring.value)

                            Rectangle {
                                anchors.fill: parent
                                radius: Theme.radius.sm
                                color: Theme.hoverTint
                                opacity: lightSpring.value
                            }
                            Rectangle {
                                anchors.fill: parent
                                radius: Theme.radius.sm
                                color: Theme.pressTint
                                opacity: pressSpring.value
                            }
                            Text {
                                id: text

                                x: Theme.space.sm
                                width: parent.width - Theme.space.sm * 2
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.label(row.index)
                                font: Theme.type.body
                                color: Theme.text
                                renderType: Theme.textRenderType
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }
                        }

                        // Solo el izquierdo: el derecho es el que abre el
                        // menú, y un segundo click derecho no mata nada.
                        MouseArea {
                            id: area

                            anchors.fill: parent
                            hoverEnabled: true
                            onEntered: root.current = row.index
                            onExited: {
                                if (root.current === row.index)
                                    root.current = -1;
                            }
                            onClicked: root.activate(row.index)
                        }
                    }
                }
            }
        }
    }

    // El ancho que piden el título y las filas.
    function measure() {
        let w = root.headH > 0 ? head.naturalW : 0;
        for (let i = 0; i < rows.count; i++) {
            const item = rows.itemAt(i);
            if (item)
                w = Math.max(w, item.naturalW);
        }
        naturalW = w + padding * 2;
    }

    // --- Spam test (debug/Checklist) --------------------------------------

    readonly property string spamName: "ventanas.menu"
    property int spamLeft: 0
    readonly property bool spamQuiet: !open && !busy
    property real maxStep: 0
    // De dónde saca la zona el spam: la primera con ventanas de su pastilla
    // (la pone MaquetaA), o null si no hay ninguna.
    property var spamSource: null
    property var spamTarget: null

    // Abre y cierra el menú del primer ícono `perSecond` veces por segundo
    // durante `seconds`. No finaliza nada.
    function spamTest(perSecond: real, seconds: real): string {
        spamTarget = spamSource ? spamSource() : null;
        if (!spamTarget)
            return "no windows on this pill's workspaces"; // i18n: no
        maxStep = 0;
        spamLeft = Math.max(1, Math.round(perSecond * seconds));
        spammer.interval = Math.max(1, Math.round(1000 / Math.max(1, perSecond)));
        spammer.start();
        return `ok: ${spamLeft} toques`;
    }
    Timer {
        id: spammer
        repeat: true
        onTriggered: {
            root.toggle(root.spamTarget.anchor, root.spamTarget.entries);
            root.spamLeft -= 1;
            if (root.spamLeft <= 0) {
                stop();
                root.close();
            }
        }
    }
    // El salto más grande de un cuadro a otro, para ver si se quiebra.
    FrameAnimation {
        property real last: 0
        running: root.spamLeft > 0 || root.busy
        onTriggered: {
            root.maxStep = Math.max(root.maxStep, Math.abs(root.progress - last));
            last = root.progress;
        }
    }
    Component.onCompleted: {
        if (spammable)
            Debug.register(root);
    }
    Component.onDestruction: {
        if (spammable)
            Debug.unregister(root);
    }

    // Para el IPC: el estado en una línea.
    function describe(): string {
        if (!open)
            return "cerrado";
        return `${entries.length} rows ${targetW}x${targetH} at ${targetX},${targetY} ${header !== "" ? `title=${JSON.stringify(header)} (${Math.ceil(headText.implicitWidth)} px in ${Math.floor(headText.width)}) ` : ""}[${current >= 0 ? label(current) : "-"}] ${entries.map(e => e.address).join(",")}`; // i18n: no
    }
}
