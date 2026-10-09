pragma ComponentBehavior: Bound

import QtQuick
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
// Descartar en "sin leer" la deja leída (y la cierra); en el historial, la
// saca. "Borrar todo", lo mismo con todas.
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

    // key → y en la lista, el alto de lo que se ve y cuántas.
    property var offsets: ({})
    property real listTarget: 0
    property int inViewCount: 0

    function inViewFor(read: bool, gone: bool): bool {
        return !gone && (showAll || !read);
    }

    function relayout() {
        const next = {};
        let y = 0;
        let n = 0;
        for (let i = 0; i < entries.count; i++) {
            const e = entries.itemAt(i);
            if (!e)
                continue;
            if (e.inView) {
                next[e.key] = y;
                y += e.implicitHeight + rowGap;
                n += 1;
            } else {
                // Lo que sale se queda donde está; lo que no se ve, en su
                // lugar de la lista entera (si entra, entra ahí).
                next[e.key] = offsets[e.key] !== undefined && e.showing ? offsets[e.key] : y;
            }
        }
        offsets = next;
        listTarget = Math.max(0, y - rowGap);
        inViewCount = n;
    }
    onShowAllChanged: Qt.callLater(root.relayout)

    function discard(key: int) {
        if (showAll)
            Notifs.remove(key);
        else
            Notifs.dismiss(key);
    }
    function clearAll() {
        if (showAll)
            Notifs.clearHistory();
        else
            Notifs.dismissUnread();
    }

    onOpenChanged: {
        if (open) {
            resetSoon.stop();
            forceActiveFocus();
        } else {
            resetSoon.restart();
        }
    }
    // Al cerrarse, ya invisible, vuelve a las no leídas.
    Timer {
        id: resetSoon
        interval: Motion.lingerMs
        onTriggered: {
            if (!root.open)
                root.showAll = false;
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
        Notifs.hidePanel();
        event.accepted = true;
    }

    Component.onCompleted: Notifs.views += 1
    Component.onDestruction: Notifs.views -= 1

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

        // Cabecera: el título, y a la derecha historial, no molestar y
        // borrar todo.
        SwapText {
            x: Theme.space.sm
            y: Math.round((root.headerH - height) / 2)
            width: implicitWidth
            height: implicitHeight
            text: root.showAll ? "Historial" : "Sin leer"
            font: Theme.type.label
        }
        Row {
            x: content.width - width
            height: root.headerH
            spacing: Theme.space.xs

            Pressable {
                id: clear

                objectName: "notifs.panel.borrarTodo"
                width: clearText.implicitWidth + Theme.space.md * 2
                height: Theme.hitTarget
                radius: height / 2
                padding: 0
                enabled: root.inViewCount > 0
                opacity: clearOn.value * (1 - Theme.mutedOpacity) + Theme.mutedOpacity
                onClicked: root.clearAll()

                Spring {
                    id: clearOn
                    token: Motion.snappy
                    to: clear.enabled ? 1 : 0
                    fade: true
                }
                Text {
                    id: clearText

                    anchors.centerIn: parent
                    text: "Borrar todo"
                    font: Theme.type.label
                    color: Theme.text
                    renderType: Theme.textRenderType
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
                    text: Notifs.kept === 0 ? "Sin notificaciones" : root.showAll ? "El historial está vacío" : "Nada sin leer"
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
                        targetY: root.offsets[key] ?? 0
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
}
