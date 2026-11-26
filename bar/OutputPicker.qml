pragma ComponentBehavior: Bound

import QtQuick
import qs.debug
import qs.i18n
import qs.motion
import qs.theme
import qs.ui
import qs.services as Services
import qs.mixer

// Selector de salida de audio (audio-diseno.md §2 A): un popup que nace del
// slider de volumen de la pastilla revelada (click derecho) y crece hacia
// abajo. Una fila por salida: ícono, nombre podado y un tilde en la activa.
// Click en una fila la hace la salida por defecto (services/Audio mueve lo
// que suena); el popup sigue abierto, con el tilde en la nueva.
//
// Se ven solo las fijadas; abajo, "+ otras (N)" muestra las demás enchufadas.
// El lápiz entra en modo edición: aparecen todas, y cada fila tiene un pin
// (fijarla) y un ojo (ocultarla); se guarda en ~/.config/shell/audio.json.
// Una fijada que no está enchufada se muestra en gris y no se puede elegir.
//
// Las filas son un espejo de Services.Audio.entries en un ListModel, con un
// resorte por fila (y, presencia): aparecer, irse o cambiar de modo es un
// fade más un corrimiento, nunca un salto. El alto va por resorte también.
//
// Cierra con Esc, con click afuera (el HyprlandFocusGrab de la pastilla,
// igual que el launcher) o cuando el mouse deja la pastilla y el popup por
// más de Motion.lingerMs. La ventana suma su rect a la máscara de input
// mientras está abierto (`pickZone` de MaquetaWindow).
//
//     OutputPicker { origin: right.slider }
Popup {
    id: root

    objectName: "salidas"
    edge: Qt.BottomEdge
    material: Theme.material.regular
    radius: Theme.radius.lg
    padding: Theme.space.sm
    gap: Theme.space.sm

    // Modo edición: todas las salidas, con pin y ojo por fila.
    property bool editing: false
    // Las no fijadas a la vista (el "+ otras").
    property bool showOthers: false

    readonly property int rowH: Theme.hitTarget
    readonly property int pickerW: Theme.space.xxl * 8
    readonly property real rowRadius: Theme.innerRadius(radius, padding)
    readonly property int pad: Theme.space.sm
    readonly property int iconSize: Theme.space.xl
    // Filas a la vista, las "otras" (enchufadas y no fijadas) y el alto destino.
    property int shownCount: 0
    property int othersCount: 0
    readonly property bool footer: !editing && othersCount > 0
    property real contentHeight: rowH
    // El alto más grande que puede tener, para que la ventana le deje lugar
    // desde el arranque (header, todas las filas y el pie).
    readonly property real maxHeight: padding * 2 + rowH * (Services.Audio.entries.length + 3)
    readonly property bool busy: animating || heightSpring.running || rowsMoving > 0
    property int rowsMoving: 0

    // Para `status` y el checklist (Debug.spamTargets).
    readonly property string spamName: "salidas"
    // Anotarse en Debug.spamTargets (solo el del principal: los laterales
    // tienen el suyo instanciado pero nunca abre).
    property bool register: true
    property int spamLeft: 0
    property real maxStep: 0
    readonly property bool spamQuiet: !open && !busy
    property int opens: 0
    property int picks: 0
    property int outsideClicks: 0

    focus: true

    onOpenChanged: {
        if (open) {
            opens += 1;
            forceActiveFocus();
        } else {
            // Lo que se cambió de modo vuelve al cerrarse, ya invisible.
            resetSoon.restart();
        }
    }
    Timer {
        id: resetSoon
        interval: Motion.lingerMs
        onTriggered: {
            if (root.open)
                return;
            root.editing = false;
            root.showOthers = false;
        }
    }

    Keys.onPressed: event => {
        if (event.key !== Qt.Key_Escape)
            return;
        root.open = false;
        event.accepted = true;
    }

    // Elegir no cierra: Ferox suele estar probando cuál parlante es cuál
    // (2026-10-07). El tilde viaja a la nueva y el popup sigue abierto hasta
    // Esc, un click afuera o que el mouse se vaya (MaquetaWindow.pickLeft).
    function pick(name: string) {
        picks += 1;
        Services.Audio.setDefault(name);
    }

    // --- Espejo de las salidas -------------------------------------------------

    ListModel {
        id: rows
    }

    function rowIndex(name: string): int {
        for (let i = 0; i < rows.count; i++) {
            if (rows.get(i).name === name)
                return i;
        }
        return -1;
    }
    function keyOf(label: string, name: string): string {
        return (label + " " + name).toLowerCase();
    }

    function sync() {
        const list = Services.Audio.entries;
        const seen = new Set();
        for (const e of list) {
            seen.add(e.name);
            const i = rowIndex(e.name);
            const data = { name: e.name, label: e.label, icon: e.icon, live: e.live, pinned: e.pinned, hidden: e.hidden, active: e.active, alive: true };
            if (i >= 0) {
                rows.set(i, data);
                continue;
            }
            // Entra en su lugar del orden alfabético.
            const key = keyOf(e.label, e.name);
            let pos = rows.count;
            for (let k = 0; k < rows.count; k++) {
                if (keyOf(rows.get(k).label, rows.get(k).name) > key) {
                    pos = k;
                    break;
                }
            }
            data.shownRow = false;
            data.targetY = rowH;
            rows.insert(pos, data);
        }
        for (let i = 0; i < rows.count; i++) {
            if (!seen.has(rows.get(i).name))
                rows.setProperty(i, "alive", false);
        }
        layout();
    }

    function visibleRow(r: var): bool {
        if (!r.alive)
            return false;
        if (editing)
            return true;
        if (r.hidden)
            return false;
        return r.pinned || (showOthers && r.live);
    }

    function layout() {
        let y = rowH;
        let n = 0;
        let others = 0;
        for (let i = 0; i < rows.count; i++) {
            const r = rows.get(i);
            const show = visibleRow(r);
            rows.setProperty(i, "shownRow", show);
            if (show) {
                rows.setProperty(i, "targetY", y);
                y += rowH;
                n += 1;
            }
            if (r.alive && r.live && !r.pinned && !r.hidden)
                others += 1;
        }
        shownCount = n;
        othersCount = others;
        contentHeight = y + (!editing && others > 0 ? rowH : 0) + rowH; // + la fila del mezclador
    }

    // Terminó el fade de salida: la fila se va de verdad.
    function drop(name: string) {
        const i = rowIndex(name);
        if (i >= 0 && !rows.get(i).alive)
            rows.remove(i);
    }

    Component.onCompleted: {
        sync();
        if (register)
            Debug.register(root);
    }
    Component.onDestruction: Debug.unregister(root)
    Connections {
        target: Services.Audio
        function onEntriesChanged() {
            root.sync();
        }
    }
    onEditingChanged: layout()
    onShowOthersChanged: layout()

    Spring {
        id: heightSpring
        objectName: "salidas.alto"
        token: Motion.smooth
        to: root.contentHeight
    }
    Spring {
        id: editFade
        token: Motion.snappy
        to: root.editing ? 1 : 0
        fade: true
    }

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
        return `selector=${open ? "on" : "off"} edicion=${editing} otras=${othersCount} mostrarOtras=${showOthers} filas=${shownCount} alto=${contentHeight.toFixed(0)} animando=${busy} saltoMax=${maxStep.toFixed(4)} spam=${spamLeft} aperturas=${opens} elecciones=${picks} clicksAfuera=${outsideClicks}`;
    }

    // --- Contenido ---------------------------------------------------------------

    Item {
        id: content

        width: root.pickerW
        height: heightSpring.value
        clip: true

        // Cabecera: el título y el lápiz.
        Text {
            x: root.pad
            height: root.rowH
            verticalAlignment: Text.AlignVCenter
            text: I18n.tr("Output")
            font: Theme.type.label
            color: Theme.textMuted
            renderType: Theme.textRenderType
        }
        IconButton {
            x: content.width - width
            y: 0
            icon: "pencil"
            objectName: "salidas.editar"
            checked: root.editing
            onClicked: root.editing = !root.editing
        }

        Repeater {
            model: rows

            Item {
                id: row

                required property int index
                required property string name
                required property string label
                required property string icon
                required property bool live
                required property bool pinned
                required property bool hidden
                required property bool active
                required property bool alive
                required property bool shownRow
                required property real targetY

                // Elegible: enchufada y fuera del modo edición.
                readonly property bool choosable: row.live && !root.editing

                x: 0
                y: ry.running ? ry.value : Math.round(ry.value)
                width: content.width
                height: root.rowH
                opacity: presence.value
                enabled: shownRow
                visible: opacity > 0

                Component.onCompleted: presence.jump(0)

                Spring {
                    id: ry
                    objectName: "salidas.fila"
                    token: Motion.smooth
                    to: row.targetY
                    onRunningChanged: root.rowsMoving += running ? 1 : -1
                }
                Spring {
                    id: presence
                    token: row.shownRow ? Motion.snappy : Motion.snappyExit
                    to: row.shownRow ? 1 : 0
                    fade: true
                    onSettled: {
                        if (!row.alive)
                            Qt.callLater(root.drop, row.name);
                    }
                }
                Spring {
                    id: check
                    token: Motion.snappy
                    to: row.active && !root.editing ? 1 : 0
                    fade: true
                }
                Spring {
                    id: tone
                    token: Motion.snappy
                    to: row.live ? 1 : 0
                    fade: true
                }

                Pressable {
                    anchors.fill: parent
                    objectName: "salida." + row.label
                    radius: root.rowRadius
                    padding: 0
                    enabled: row.shownRow && (row.choosable || root.editing)
                    onClicked: {
                        if (root.editing)
                            Services.Audio.togglePinned(row.name);
                        else if (row.live)
                            root.pick(row.name);
                    }

                    Item {
                        anchors.fill: parent

                        // Los dos tonos del ícono y el texto se cruzan: gris
                        // si no está enchufada.
                        Icon {
                            x: root.pad + Math.round((root.iconSize - width) / 2)
                            y: Math.round((parent.height - height) / 2)
                            name: row.icon
                            color: Theme.textDisabled
                            opacity: 1 - tone.value
                        }
                        Icon {
                            x: root.pad + Math.round((root.iconSize - width) / 2)
                            y: Math.round((parent.height - height) / 2)
                            name: row.icon
                            opacity: tone.value
                        }
                        Text {
                            id: labelText

                            x: root.pad + root.iconSize + root.pad
                            y: Math.round((parent.height - height) / 2)
                            width: Math.max(0, tools.x - x - root.pad)
                            text: row.label
                            font: Theme.type.body
                            color: Theme.textDisabled
                            opacity: 1 - tone.value
                            renderType: Theme.textRenderType
                            elide: Text.ElideRight
                        }
                        Text {
                            x: labelText.x
                            y: labelText.y
                            width: labelText.width
                            text: row.label
                            font: Theme.type.body
                            color: Theme.text
                            opacity: tone.value
                            renderType: Theme.textRenderType
                            elide: Text.ElideRight
                        }
                        // El tilde de la activa.
                        Icon {
                            x: parent.width - root.pad - width
                            y: Math.round((parent.height - height) / 2)
                            name: "check"
                            color: Theme.accent
                            opacity: check.value
                            scale: Motion.scaleAt(check.value)
                        }
                        // Pin y ojo, solo en edición.
                        Row {
                            id: tools

                            x: parent.width - (root.editing ? width : Theme.space.lg + root.pad)
                            y: Math.round((parent.height - height) / 2)
                            opacity: editFade.value
                            enabled: root.editing && row.shownRow
                            visible: opacity > 0

                            IconButton {
                                icon: "pin"
                                objectName: "salidas.fijar"
                                checked: row.pinned
                                onClicked: Services.Audio.togglePinned(row.name)
                            }
                            IconButton {
                                icon: row.hidden ? "eyeOff" : "eye"
                                objectName: "salidas.ocultar"
                                onClicked: Services.Audio.toggleHidden(row.name)
                            }
                        }
                    }
                }
            }
        }

        // El pie: "+ otras (N)" muestra las no fijadas; de nuevo las esconde.
        Pressable {
            id: footerRow

            objectName: "salidas.otras"
            x: 0
            y: fy.running ? fy.value : Math.round(fy.value)
            width: content.width
            height: root.rowH
            radius: root.rowRadius
            padding: 0
            opacity: footerFade.value
            enabled: root.footer && root.open
            visible: opacity > 0
            onClicked: root.showOthers = !root.showOthers

            Spring {
                id: fy
                token: Motion.smooth
                to: root.rowH * (root.shownCount + 1)
            }
            Spring {
                id: footerFade
                token: root.footer ? Motion.snappy : Motion.snappyExit
                to: root.footer ? 1 : 0
                fade: true
            }

            Text {
                x: root.pad + root.iconSize + root.pad
                y: Math.round((parent.height - height) / 2)
                text: root.showOthers ? I18n.tr("− less") : I18n.tr("+ {n} more", { n: root.othersCount })
                font: Theme.type.body
                color: Theme.textMuted
                renderType: Theme.textRenderType
            }
        }

        // Última fila: abre el mezclador (`mixer/`) en el monitor que le toca y cierra el selector.
        Pressable {
            id: mixerRow

            objectName: "salidas.mezclador"
            x: 0
            y: my.running ? my.value : Math.round(my.value)
            width: content.width
            height: root.rowH
            radius: root.rowRadius
            padding: 0
            enabled: root.open
            onClicked: {
                Mixer.show();
                root.open = false;
            }

            Spring {
                id: my
                token: Motion.smooth
                to: root.rowH * (root.shownCount + 1) + (root.footer ? root.rowH : 0)
            }

            Text {
                x: root.pad + root.iconSize + root.pad
                y: Math.round((parent.height - height) / 2)
                text: I18n.tr("Mixer…")
                font: Theme.type.body
                color: Theme.textMuted
                renderType: Theme.textRenderType
            }
        }
    }
}
