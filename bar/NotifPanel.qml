pragma ComponentBehavior: Bound

import QtQuick
import qs.i18n
import qs.motion
import qs.theme
import qs.ui
import qs.notifs

// Panel de notificaciones (pedido de Ferox 2026-10-07): un popup que nace de
// la campanita de la pastilla (click) y cuelga debajo, con la misma mecánica
// que el calendario y el selector de salida (los tres no conviven).
//
// Muestra las no leídas (NotifEntry, la más nueva arriba): app, hora
// relativa, título, cuerpo, botones de acción, una cruz para descartar cada
// una y "Borrar todo". En la cabecera, el botón de historial (la flecha en
// círculo con el reloj) pasa a mostrar todo el historial, leídas incluidas,
// y otro click vuelve; al lado, no molestar. El cambio es una transición: lo
// que sobra sale, lo que falta entra en su lugar y el resto se corre, todo
// con `smooth`, y el alto del panel lo sigue por resorte. Abrir el panel no
// marca nada como leído.
//
// Las de una misma app se juntan en una pila (las críticas no): la más nueva
// adelante, con el chip "+N" junto al nombre de la app, y detrás asoman las
// otras como placas. Un click en la pila la despliega (`expanded`) y "Contraer"
// la vuelve a cerrar; todo con resortes (ver NotifEntry). Las pilas se arman
// con lo que se ve (sin leer o historial).
//
// Descartar en "sin leer" la deja leída (y la cierra); en el historial, la
// saca. "Borrar todo" (sin leer) descarta las no leídas, que quedan en el
// historial (Ferox 2026-10-09: no tiene que vaciarlo); el historial se vacía
// solo con "Vaciar historial", en su vista y con confirmación.
//
// Cierra con Esc, click afuera, otro click en la campanita, `notifs panel`
// o al abrir el launcher, el apagado, el calendario o el selector. Irse con
// el mouse no lo cierra. El estado vive en Notifs (panelOpen, panelScreen):
// la pastilla de ese monitor lo abre.
//
//     NotifPanel { origin: bell; open: Notifs.panelOpen && aca }
Popup {
    id: root

    objectName: "notifs.panel"
    edge: Qt.BottomEdge
    material: Theme.material.thick
    radius: Theme.radius.lg
    padding: Theme.space.sm

    // Todo el historial (true) o solo las no leídas.
    property bool showAll: false

    readonly property int panelW: Theme.space.xxl * 13
    readonly property int headerH: Theme.hitTarget
    readonly property int headerGap: Theme.space.xs
    readonly property int rowGap: Theme.space.xs
    readonly property int maxListH: Theme.space.xxl * 14
    readonly property int emptyH: Theme.space.xxl * 2
    // El alto más grande que puede tener (la ventana lo deja desde el arranque).
    readonly property real maxHeight: padding * 2 + headerH + headerGap + maxListH
    readonly property bool busy: animating || listH.running

    // Hora de referencia para las edades: se refresca mientras está abierto.
    property real now: Date.now()

    // key → su lugar en la lista: { y, rank, count, stacked, first, frontH }
    // (como NotifsWindow.slots), el alto de lo que se ve y cuántas.
    property var slots: ({})
    readonly property var noSlot: ({ y: 0, rank: 0, count: 1, stacked: false, first: false, frontH: 0 })
    // Lo que asoma cada entrada de atrás por debajo de la de adelante.
    readonly property int peek: Theme.space.sm
    // Pilas desplegadas (Notifs.panelStacks): app → true.
    readonly property var expanded: Notifs.panelStacks
    property real listTarget: 0
    property int inViewCount: 0

    function inViewFor(read: bool, gone: bool): bool {
        return !gone && (showAll || !read);
    }

    function relayout() {
        // Las pilas, en el orden de su entrada más nueva (la lista va de la
        // más nueva a la más vieja).
        const groups = [];
        const byGroup = {};
        for (let i = 0; i < entries.count; i++) {
            const e = entries.itemAt(i);
            if (!e || !e.inView)
                continue;
            const g = Notifs.groupKey(e.appName, e.urgency, e.key);
            if (!byGroup[g]) {
                byGroup[g] = { name: g, members: [] };
                groups.push(byGroup[g]);
            }
            byGroup[g].members.push(e);
        }
        const next = {};
        let y = 0;
        let n = 0;
        for (const g of groups) {
            const count = g.members.length;
            const stacked = count > 1 && !expanded[g.name];
            const frontH = g.members[0].implicitHeight;
            for (let r = 0; r < count; r++) {
                const e = g.members[r];
                if (stacked) {
                    next[e.key] = { y: y + Math.min(r, Motion.stackPeek) * peek, rank: r, count: count, stacked: true, first: r === 0, frontH: frontH };
                } else {
                    next[e.key] = { y: y, rank: 0, count: count, stacked: false, first: count > 1 && r === 0, frontH: e.implicitHeight };
                    y += e.implicitHeight + rowGap;
                }
                n += 1;
            }
            if (stacked)
                y += frontH + Math.min(count - 1, Motion.stackPeek) * peek + rowGap;
        }
        // Lo que sale se queda donde está; lo que no se ve, al final de la
        // lista (si entra, entra ahí y se acomoda).
        for (let i = 0; i < entries.count; i++) {
            const e = entries.itemAt(i);
            if (!e || e.inView)
                continue;
            next[e.key] = slots[e.key] !== undefined && e.showing ? slots[e.key] : Object.assign({}, noSlot, { y: y });
        }
        slots = next;
        listTarget = Math.max(0, y - rowGap);
        inViewCount = n;
    }
    onShowAllChanged: {
        confirmingClear = false;
        Notifs.panelStacks = ({});
        Qt.callLater(root.relayout);
    }

    function discard(key: int) {
        if (showAll)
            Notifs.remove(key);
        else
            Notifs.dismiss(key);
    }
    // "Vaciar historial" pide confirmación (como "Vaciar todo" del
    // portapapeles); cambiar de vista, Esc o cerrar la sueltan.
    property bool confirmingClear: false

    onOpenChanged: {
        if (open) {
            resetSoon.stop();
            forceActiveFocus();
        } else {
            confirmingClear = false;
            resetSoon.restart();
        }
    }
    // Al cerrarse, ya invisible, vuelve a las no leídas.
    Timer {
        id: resetSoon
        interval: Motion.lingerMs
        onTriggered: {
            if (!root.open) {
                root.showAll = false;
                Notifs.panelStacks = ({});
            }
        }
    }
    Timer {
        interval: Motion.notifAgeMs
        running: root.open
        repeat: true
        triggeredOnStart: true
        onTriggered: root.now = Date.now()
    }

    Keys.onPressed: event => {
        if (event.key !== Qt.Key_Escape)
            return;
        if (confirmingClear)
            confirmingClear = false;
        else
            Notifs.hidePanel();
        event.accepted = true;
    }

    Component.onCompleted: Notifs.views += 1
    Component.onDestruction: Notifs.views -= 1

    Connections {
        target: Notifs

        function onPanelStacksChanged() { Qt.callLater(root.relayout); }
    }
    Connections {
        target: Notifs.history

        function onRowsInserted() { Qt.callLater(root.relayout); }
        function onRowsRemoved() { Qt.callLater(root.relayout); }
        function onRowsMoved() { Qt.callLater(root.relayout); }
        function onDataChanged() { Qt.callLater(root.relayout); }
    }

    Spring {
        id: listH
        objectName: "notifs.panel.alto"
        token: Motion.smooth
        to: Math.min(root.maxListH, Math.max(root.emptyH, root.listTarget))
    }

    function describe(): string {
        return `panel=${open ? "on" : "off"} vista=${showAll ? "historial" : "sinLeer"} entradas=${inViewCount} alto=${listH.value.toFixed(1)}/${listTarget.toFixed(1)} animando=${busy}`;
    }

    // --- Contenido ---------------------------------------------------------------

    Item {
        id: content

        width: root.panelW - root.padding * 2
        height: root.headerH + root.headerGap + listH.value

        // Cabecera: el título, y a la derecha borrar todo (o vaciar el
        // historial), historial y no molestar.
        SwapText {
            x: Theme.space.sm
            y: Math.round((root.headerH - height) / 2)
            width: implicitWidth
            height: implicitHeight
            text: root.showAll ? I18n.tr("History") : I18n.tr("Unread")
            font: Theme.type.label
        }
        // Los botones y la pregunta de "Vaciar historial" ocupan el mismo
        // lugar, en crossfade.
        Row {
            x: content.width - width
            height: root.headerH
            spacing: Theme.space.xs
            opacity: 1 - confirmFade.value
            visible: opacity > 0
            enabled: !root.confirmingClear

            // "Borrar todo" (sin leer) y "Vaciar historial" (historial), en
            // el mismo lugar: el ancho es el del más largo.
            Item {
                width: Math.max(clear.width, wipe.width)
                height: Theme.hitTarget

                TextChip {
                    id: clear

                    objectName: "notifs.panel.borrarTodo"
                    anchors.right: parent.right
                    label: I18n.trc("notifications", "Clear all")
                    shown: 1 - viewFade.value
                    enabled: !root.showAll && Notifs.unread > 0
                    onClicked: Notifs.dismissUnread()
                }
                TextChip {
                    id: wipe

                    objectName: "notifs.panel.vaciar"
                    anchors.right: parent.right
                    label: I18n.tr("Clear history")
                    shown: viewFade.value
                    enabled: root.showAll && Notifs.kept > 0
                    onClicked: root.confirmingClear = true
                }
            }
            IconButton {
                objectName: "notifs.panel.historial"
                icon: "history"
                checked: root.showAll
                onClicked: root.showAll = !root.showAll
            }
            IconButton {
                objectName: "notifs.panel.noMolestar"
                icon: "bellOff"
                checked: Notifs.dnd
                onClicked: Notifs.setDnd(!Notifs.dnd)
            }
        }
        Row {
            x: content.width - width
            height: root.headerH
            spacing: Theme.space.xs
            opacity: confirmFade.value
            visible: opacity > 0
            enabled: root.confirmingClear

            Text {
                anchors.verticalCenter: parent.verticalCenter
                rightPadding: Theme.space.xs
                text: I18n.tr("Clear history?")
                font: Theme.type.label
                color: Theme.text
                renderType: Theme.textRenderType
            }
            TextChip {
                objectName: "notifs.panel.confirmar"
                label: I18n.trc("notifications", "Clear")
                tone: Theme.critical
                onClicked: {
                    root.confirmingClear = false;
                    Notifs.clearHistory();
                }
            }
            TextChip {
                objectName: "notifs.panel.cancelar"
                label: I18n.tr("Cancel")
                tone: Theme.textMuted
                onClicked: root.confirmingClear = false
            }
        }
        Spring {
            id: viewFade
            token: Motion.snappy
            to: root.showAll ? 1 : 0
            fade: true
        }
        Spring {
            id: confirmFade
            token: root.confirmingClear ? Motion.snappy : Motion.snappyExit
            to: root.confirmingClear ? 1 : 0
            fade: true
        }

        Item {
            id: listBox

            y: root.headerH + root.headerGap
            width: content.width
            height: listH.value
            clip: true

            // La ruedita no llega al volumen de la pastilla aunque la lista
            // no tenga para dónde ir.
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.NoButton
                onWheel: wheel => wheel.accepted = true
            }

            // Estado vacío: la campana y qué falta. Sin nada en el historial
            // (la campanita lo abre igual revelada), "Sin notificaciones".
            Column {
                anchors.centerIn: parent
                spacing: Theme.space.xs
                opacity: emptyOn.value
                visible: opacity > 0

                Icon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    name: "bell"
                    color: Theme.textMuted
                }
                SwapText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: implicitWidth
                    height: implicitHeight
                    text: Notifs.kept === 0 ? I18n.tr("No notifications") : root.showAll ? I18n.tr("History is empty") : I18n.tr("Nothing unread")
                    font: Theme.type.body
                    color: Theme.textMuted
                }
            }
            Spring {
                id: emptyOn
                token: root.inViewCount === 0 ? Motion.smooth : Motion.smoothExit
                to: root.inViewCount === 0 ? 1 : 0
                fade: true
            }

            Flickable {
                id: listFlick

                anchors.fill: parent
                contentWidth: width
                contentHeight: root.listTarget
                interactive: contentHeight > height
                boundsBehavior: Flickable.DragOverBounds

                // La ruedita cruda, una muesca = unas tres filas.
                WheelScroll {
                    flickable: listFlick
                }

                Repeater {
                    id: entries

                    model: Notifs.history
                    onItemAdded: Qt.callLater(root.relayout)
                    onItemRemoved: Qt.callLater(root.relayout)

                    NotifEntry {
                        width: listBox.width
                        inView: root.inViewFor(read, gone)
                        slot: root.slots[key] ?? root.noSlot
                        peek: root.peek
                        onToggleStack: group => Notifs.togglePanelStack(group)
                        now: root.now
                        onDiscard: root.discard(key)
                        onImplicitHeightChanged: Qt.callLater(root.relayout)
                        onInViewChanged: Qt.callLater(root.relayout)
                        onShowingChanged: Qt.callLater(root.relayout)
                    }
                }
            }
        }
    }

    // Un botón de texto: la pastilla de hover de Pressable con la etiqueta.
    // `shown` lo cruza con otro en el mismo lugar.
    component TextChip: Pressable {
        id: chip

        property string label
        property color tone: Theme.text
        property real shown: 1

        width: chipText.implicitWidth + Theme.space.md * 2
        height: Theme.hitTarget
        radius: height / 2
        padding: 0
        opacity: shown * (chipOn.value * (1 - Theme.mutedOpacity) + Theme.mutedOpacity)
        visible: opacity > 0

        Spring {
            id: chipOn
            token: Motion.snappy
            to: chip.enabled ? 1 : 0
            fade: true
        }
        Text {
            id: chipText

            anchors.centerIn: parent
            text: chip.label
            font: Theme.type.label
            color: chip.tone
            renderType: Theme.textRenderType
        }
    }
}
