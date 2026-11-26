pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import qs.debug
import qs.motion
import qs.theme

// El menú propio de la bandeja (pedido de Ferox 2026-10-09, en lugar del
// nativo de Qt): el DBusMenu de un ítem (SystemTrayItem.menu) en vidrio,
// debajo de su ícono, con los submenús en cascada al costado. Cubre la
// ventana de la pastilla y dibuja hasta cuatro niveles (TrayMenuPanel),
// creados al arrancar: abrir no crea nada.
//
// Mouse: la fila bajo el puntero se ilumina; quedarse Motion.submenuDelayMs
// sobre una con submenú lo abre (un click lo abre ya), y sobre otra cierra
// el abierto, así cruzar en diagonal hacia el submenú no lo cambia. Click en
// una fila habilitada sin submenú la activa y cierra todo.
//
// Teclado: ↑ ↓ recorren las filas habilitadas del nivel más profundo, → o
// Enter abren el submenú (y eligen su primera fila), ← cierra un nivel, Esc
// un nivel o, en el primero, el menú. Enter en una fila sin submenú la
// activa.
//
// Cerrar (`close()`) lo decide la ventana: click afuera, otro popup, la
// pastilla que se repliega. Se cierra solo si el ítem se va.
//
//     TrayMenu { anchors.fill: parent; under: ... }
//     menu.toggle(cell)    // la celda (Pressable) de Tray, con su `item`
Item {
    id: root

    // Donde arranca el primer nivel: debajo de la pastilla.
    property real under: 0
    // Mientras la pastilla o la bandeja se mueven, el primer nivel sigue al
    // ícono cuadro a cuadro.
    property bool tracking: false
    // Registrar el spam test en Debug (solo una pastilla por proceso).
    property bool spammable: false
    // La bandeja (Tray), para buscar celdas por id.
    property Item tray: null
    // Cuánto del sólido del modo gamer (0..1), para todos los niveles.
    property real solid: 0

    // La celda de la bandeja (Pressable con `item`, el SystemTrayItem) de la
    // que nació, y si está abierto.
    property Item origin: null
    property bool open: false
    // Niveles abiertos: 1 = solo el menú del ítem.
    property int depth: 0
    // Lo que dice el ítem, por si el menú se pide antes de abrir.
    readonly property string itemId: origin?.item?.id ?? ""

    readonly property int levels: 4
    readonly property bool busy: {
        for (let i = 0; i < panels.count; i++) {
            if (panels.itemAt(i)?.animating)
                return true;
        }
        return false;
    }
    // Los rectángulos de input: el primer nivel y los submenús abiertos.
    readonly property rect zone: open ? rectOf(0) : Qt.rect(0, 0, 0, 0)
    readonly property var extraZones: {
        const out = [];
        for (let i = 1; i < depth; i++)
            out.push(rectOf(i));
        return out;
    }

    // Veces que se abrió y entradas activadas, para verificar sin mirar.
    property int opens: 0
    property int triggers: 0

    function panel(level: int): TrayMenuPanel {
        return panels.itemAt(level) as TrayMenuPanel;
    }
    // Dónde va a quedar el nivel (sin resortes), en coordenadas de la ventana.
    function rectOf(level: int): rect {
        const p = panel(level);
        if (!p)
            return Qt.rect(0, 0, 0, 0);
        return Qt.rect(p.x, p.y, p.targetW, p.targetH);
    }

    // El ícono, en coordenadas propias.
    function originRect(): rect {
        if (!origin)
            return Qt.rect(0, 0, 0, 0);
        const p = origin.mapToItem(root, 0, 0);
        return Qt.rect(p.x, p.y, origin.width, origin.height);
    }
    function place() {
        const p = panel(0);
        if (!p)
            return;
        const r = originRect();
        p.anchorRect = r;
        p.gap = Math.max(0, under - r.y - r.height);
    }

    // Abre el menú de `cell` o, si ya es el abierto, lo cierra.
    function toggle(cell: Item) {
        if (open && origin === cell)
            close();
        else
            show(cell);
    }
    function show(cell: Item) {
        const item = cell?.item ?? null;
        if (!item || !item.hasMenu || !item.menu)
            return;
        truncate(0);
        origin = cell;
        const p = panel(0);
        p.handle = item.menu;
        p.edge = Qt.BottomEdge;
        p.current = -1;
        p.expanded = -1;
        place();
        depth = 1;
        open = true;
        opens += 1;
        forceActiveFocus();
    }
    function close() {
        hoverTimer.stop();
        open = false;
        depth = 0;
    }

    // Deja abiertos los niveles por debajo de `level`.
    function truncate(level: int) {
        if (depth > level)
            depth = level;
        if (level > 0)
            panel(level - 1).expanded = -1;
    }

    // Abre el submenú de la fila `index` del nivel `level`.
    function expand(level: int, index: int) {
        const parentPanel = panel(level);
        const entry = parentPanel.entries[index];
        if (!entry || !entry.hasChildren || !entry.enabled || level + 1 >= levels)
            return;
        if (parentPanel.expanded === index && depth > level + 1)
            return;
        truncate(level + 1);
        const sub = panel(level + 1);
        sub.handle = entry;
        // Hacia el mismo lado que su padre, si entra.
        sub.edge = level === 0 || parentPanel.side === Qt.RightEdge ? Qt.RightEdge : Qt.LeftEdge;
        sub.anchorRect = parentPanel.rowRect(index);
        sub.current = -1;
        sub.expanded = -1;
        parentPanel.expanded = index;
        depth = level + 2;
    }

    function activate(level: int, index: int) {
        const entry = panel(level).entries[index];
        if (!entry || entry.isSeparator || !entry.enabled)
            return;
        if (entry.hasChildren) {
            expand(level, index);
            return;
        }
        triggers += 1;
        entry.triggered();
        close();
    }

    // La siguiente fila habilitada desde `from` en el sentido `step`, con la
    // vuelta; -1 si no hay ninguna.
    function nextUsable(level: int, from: int, step: int): int {
        const list = panel(level).entries;
        const n = list.length;
        for (let k = 1; k <= n; k++) {
            const i = (((from + step * k) % n) + n) % n;
            const e = list[i];
            if (e && !e.isSeparator && e.enabled)
                return i;
        }
        return -1;
    }
    function select(level: int, index: int) {
        const p = panel(level);
        p.current = index;
        if (index >= 0)
            p.showRow(index);
    }

    // Una tecla: "arriba", "abajo", "derecha", "izquierda", "enter" o "esc".
    // Devuelve si la usó.
    function key(name: string): bool {
        if (!open || depth < 1)
            return false;
        hoverTimer.stop();
        const level = depth - 1;
        const p = panel(level);
        switch (name) {
        case "arriba":
        case "abajo":
            {
                const step = name === "abajo" ? 1 : -1;
                const from = p.current >= 0 ? p.current : (step > 0 ? -1 : 0);
                const i = nextUsable(level, from, step);
                if (i >= 0)
                    select(level, i);
                return true;
            }
        case "derecha":
        case "enter":
            {
                const e = p.entries[p.current];
                if (!e)
                    return true;
                if (e.hasChildren && e.enabled) {
                    expand(level, p.current);
                    panel(level + 1).selectFirst = true;
                } else if (name === "enter") {
                    activate(level, p.current);
                }
                return true;
            }
        case "izquierda":
            if (level > 0)
                truncate(level);
            return true;
        case "esc":
            if (level > 0)
                truncate(level);
            else
                close();
            return true;
        }
        return false;
    }

    Keys.onPressed: event => {
        const names = {
            [Qt.Key_Up]: "arriba",
            [Qt.Key_Down]: "abajo",
            [Qt.Key_Right]: "derecha",
            [Qt.Key_Left]: "izquierda",
            [Qt.Key_Return]: "enter",
            [Qt.Key_Enter]: "enter",
            [Qt.Key_Space]: "enter",
            [Qt.Key_Escape]: "esc"
        };
        const name = names[event.key];
        if (name !== undefined)
            event.accepted = key(name);
    }

    // El ítem se fue (o se quedó sin menú): el menú también.
    readonly property bool lost: open && (!origin || !origin.item || !origin.item.hasMenu)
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

    // La fila con el mouse encima, esperando para abrir (o cerrar) submenús.
    Timer {
        id: hoverTimer

        property int level: -1
        property int index: -1

        interval: Motion.submenuDelayMs
        onTriggered: {
            if (!root.open || level >= root.depth)
                return;
            const e = root.panel(level).entries[index];
            if (e && e.hasChildren && e.enabled)
                root.expand(level, index);
            else
                root.truncate(level + 1);
        }
    }

    Repeater {
        id: panels

        model: root.levels

        TrayMenuPanel {
            id: level

            required property int index

            open: root.open && index < root.depth
            solid: root.solid

            onRowHovered: i => {
                level.current = i;
                hoverTimer.level = level.index;
                hoverTimer.index = i;
                hoverTimer.restart();
            }
            onRowLeft: i => {
                if (level.current === i)
                    level.current = -1;
                if (hoverTimer.level === level.index && hoverTimer.index === i)
                    hoverTimer.stop();
            }
            onScrolled: root.truncate(level.index + 1)
            onRowClicked: i => {
                hoverTimer.stop();
                root.activate(level.index, i);
            }
        }
    }

    // --- Spam test (debug/Checklist) --------------------------------------

    readonly property string spamName: "bandeja.menu"
    property int spamLeft: 0
    readonly property bool spamQuiet: !open && !busy
    property real maxStep: 0

    // El primer ícono de la bandeja con menú, abierto y cerrado `perSecond`
    // veces por segundo durante `seconds`. No activa nada.
    property Item spamCell: null
    function firstMenuCell(): Item {
        const list = SystemTray.items.values;
        for (let i = 0; i < list.length; i++) {
            if (list[i].hasMenu)
                return tray?.cellFor(list[i].id) ?? null;
        }
        return null;
    }
    function spamTest(perSecond: real, seconds: real): string {
        spamCell = firstMenuCell();
        if (!spamCell)
            return "no tray icon with a menu"; // i18n: no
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
            root.toggle(root.spamCell);
            root.spamLeft -= 1;
            if (root.spamLeft <= 0) {
                stop();
                root.close();
            }
        }
    }
    // El salto más grande de un cuadro a otro del primer nivel, para ver
    // si la animación se quiebra.
    FrameAnimation {
        property real last: 0
        running: root.spamLeft > 0 || root.busy
        onTriggered: {
            const v = root.panel(0)?.progress ?? 0;
            root.maxStep = Math.max(root.maxStep, Math.abs(v - last));
            last = v;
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
        const parts = [];
        for (let i = 0; i < depth; i++) {
            const p = panel(i);
            const e = p.entries[p.current];
            parts.push(`${i}:${p.count} rows ${p.targetW}x${p.targetH}${e ? ` [${p.label(e.text)}]` : ""}`); // i18n: no
        }
        return `${itemId} ${parts.join(" > ")}`;
    }
}
