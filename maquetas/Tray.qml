import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import qs.motion
import qs.services as Services
import qs.theme
import qs.ui

// La bandeja del sistema, replegada (pedido de Ferox 2026-10-07): un botón
// con una flechita (como el "^" de Windows) y, al clickearlo, los íconos de
// las apps en segundo plano (Discord, Steam...) se despliegan a su derecha
// por resorte; otro click (o un click afuera, que lo decide la ventana con
// `open`) los repliega. En cada ícono, click izquierdo: si la app tiene una
// ventana abierta, la enfoca (Services.Bandeja.windowFor); si no, activate(),
// salvo en los AppIndicator de Ayatana (Spotify, Handy, Fatal Lyrics), que
// no lo implementan: ahí abre el menú. Derecho, siempre el menú. El menú no
// lo dibuja la bandeja: pide `menuRequested(celda)` y la ventana abre el
// suyo (TrayMenu, en vidrio, debajo del ícono). Las apps hablan por D-Bus
// (StatusNotifierItem) con Quickshell, que hace de watcher mientras el shell
// corre.
//
// El ícono que no carga (un nombre que el tema no tiene, como el
// dialog-warning de Fatal Lyrics) se reemplaza por la inicial del nombre de
// la app: nunca un hueco. Con el mouse encima, `hint` es la celda y
// `hintText` el nombre, para el cartelito que dibuja la ventana (MaquetaA).
//
// Sin ítems no hay botón: entra con el primero y se va con el último, por
// resorte. Cuando un ícono llega o se va, entra o sale con un fade y los
// vecinos se corren; el ancho total también va por resorte, así la píldora
// que lo contiene se acomoda al mismo ritmo. La fila de un ítem que se fue
// se queda hasta que su fade termina (con la última ruta del ícono copiada,
// porque el objeto ya no existe).
//
//     Tray { window: root }
Item {
    id: root

    // La ventana (QsWindow) donde vive.
    required property var window
    // Desplegada: los íconos a la vista.
    property bool open: false

    readonly property int slot: Theme.hitTarget
    readonly property int iconSize: Theme.space.lg
    // Ítems a la vista (los que se están yendo no cuentan).
    property int alive: 0
    property real totalW: 0
    // Sacada de la pastilla (la Configuración): no está aunque haya apps.
    property bool hidden: false
    // Hay botón: algún ítem vivo.
    readonly property bool present: alive > 0 && !hidden
    // Clicks recibidos (izquierdo y derecho) y veces que se desplegó, para
    // verificar sin mirar.
    property int activations: 0
    property int menus: 0
    property int opens: 0
    // La celda con el mouse encima (o null) y el nombre de su app.
    property Item hint: null
    property string hintText: ""
    // Replegada por la ventana (el launcher o el menú de apagado tomaron la
    // pastilla, o se replegó a la rayita): se cierra y no se abre.
    property bool blocked: false
    readonly property bool animating: buttonW.running || iconsW.running
    // Abrir (o cerrar, si es el abierto) el menú de la celda: un Pressable
    // con `item`, el SystemTrayItem.
    signal menuRequested(Item cell)
    // Un click fue a la app (su ventana o activate), no a un menú: el menú
    // abierto se cierra.
    signal activated()

    // El ancho destino, sin resortes: el botón y, desplegada, los íconos.
    readonly property real targetWidth: (present ? slot : 0) + (open && present ? totalW : 0)
    implicitWidth: buttonW.value + iconsW.value
    implicitHeight: slot

    onOpenChanged: {
        if (open)
            opens += 1;
    }
    onBlockedChanged: {
        if (blocked)
            open = false;
    }
    // Sin ítems no hay nada que desplegar.
    onPresentChanged: {
        if (!present)
            open = false;
    }

    // El botón entra con el primer ítem y se va con el último.
    Spring {
        id: buttonW
        objectName: "tray.button"
        token: root.present ? Motion.snappy : Motion.snappyExit
        to: root.present ? root.slot : 0
    }
    Spring {
        id: buttonFade
        token: buttonW.token
        to: root.present ? 1 : 0
        fade: true
    }
    // Los íconos se descubren al desplegar: replegarse es una salida. Un
    // ícono que llega o se va con la bandeja abierta mueve el mismo resorte.
    Spring {
        id: iconsW
        objectName: "tray.icons"
        token: root.open ? Motion.smooth : Motion.smoothExit
        to: root.open && root.present ? root.totalW : 0
    }
    Spring {
        id: iconsFade
        token: iconsW.token
        to: root.open && root.present ? 1 : 0
        fade: true
    }
    // La flechita gira al desplegar.
    Spring {
        id: flip
        token: root.open ? Motion.snappy : Motion.snappyExit
        to: root.open ? 1 : 0
    }
    // Una fila por ítem, en el orden en que llegaron. `icon` es una copia de
    // la ruta: la fila que se va la sigue dibujando sin el objeto.
    ListModel {
        id: rows
    }

    function find(id: string): SystemTrayItem {
        const list = SystemTray.items.values;
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === id)
                return list[i];
        }
        return null;
    }

    // La celda del ítem `id` (para el IPC), o null.
    function cellFor(id: string): Item {
        for (let i = 0; i < cells.count; i++) {
            const c = cells.itemAt(i);
            if (c && c.trayId === id && c.alive)
                return c;
        }
        return null;
    }

    function unhint(cell: Item) {
        if (hint === cell && !cell.hovered)
            hint = null;
    }

    // El nombre de la app: el del tooltip, el título o el id.
    function label(it: SystemTrayItem): string {
        return it.tooltipTitle || it.title || it.id;
    }

    // Si el ícono va a tener algo que dibujar. Un nombre del tema sin ruta
    // propia (`image://icon/<nombre>` sin `?path=`) se busca en el tema:
    // Quickshell carga uno que no existe como imagen vacía, sin error.
    function resolves(icon: string): bool {
        if (icon === "")
            return false;
        const prefix = "image://icon/";
        if (!icon.startsWith(prefix) || icon.includes("?path="))
            return true;
        return Quickshell.iconPath(decodeURIComponent(icon.slice(prefix.length)), true) !== "";
    }

    function sync() {
        const list = SystemTray.items.values;
        const seen = new Set();
        for (let k = 0; k < list.length; k++) {
            const it = list[k];
            seen.add(it.id);
            let found = false;
            for (let i = 0; i < rows.count; i++) {
                if (rows.get(i).trayId === it.id) {
                    rows.setProperty(i, "alive", true);
                    rows.setProperty(i, "icon", it.icon);
                    rows.setProperty(i, "name", label(it));
                    rows.setProperty(i, "broken", !resolves(it.icon));
                    found = true;
                    break;
                }
            }
            if (!found)
                rows.append({ trayId: it.id, icon: it.icon, name: label(it), broken: !resolves(it.icon), targetX: 0, alive: true });
        }
        for (let i = 0; i < rows.count; i++) {
            if (!seen.has(rows.get(i).trayId))
                rows.setProperty(i, "alive", false);
        }
        layout();
    }

    function layout() {
        let x = 0;
        let n = 0;
        for (let i = 0; i < rows.count; i++) {
            rows.setProperty(i, "targetX", x);
            if (rows.get(i).alive) {
                x += slot;
                n += 1;
            }
        }
        alive = n;
        totalW = x;
    }

    // Terminó el fade de salida: la fila se va de verdad.
    function drop(id: string) {
        for (let i = 0; i < rows.count; i++) {
            if (rows.get(i).trayId === id && !rows.get(i).alive) {
                rows.remove(i);
                return;
            }
        }
    }

    Component.onCompleted: {
        sync();
        // Que Bandeja lea el watcher ya, no recién en el primer click.
        Services.Bandeja.refresh();
    }
    Connections {
        target: SystemTray.items
        function onValuesChanged() {
            root.sync();
        }
    }

    // El botón de desplegar.
    Pressable {
        id: button

        objectName: "bandeja"
        x: 0
        width: root.slot
        height: root.slot
        radius: root.slot / 2
        padding: 0
        opacity: buttonFade.value
        scale: Motion.scaleAt(buttonFade.value)
        enabled: root.present && !root.blocked
        visible: opacity > 0
        onClicked: root.open = !root.open

        Icon {
            anchors.centerIn: parent
            name: "chevron"
            // Hacia arriba replegada; hacia abajo desplegada.
            rotation: 180 * flip.value
        }
    }

    // Los íconos, a la derecha del botón, recortados a lo que el resorte ya
    // descubrió.
    Item {
        id: icons

        x: buttonW.value
        width: iconsW.value
        height: root.slot
        clip: true
        opacity: iconsFade.value
        enabled: root.open
        visible: opacity > 0

        Repeater {
            id: cells

            model: rows

            Pressable {
                id: cell

                required property int index
                required property string trayId
                required property string icon
                required property string name
                required property bool broken
                required property real targetX
                required property bool alive

                // El objeto vivo, o null si ya se fue.
                readonly property SystemTrayItem item: alive ? root.find(trayId) : null

                x: px.running ? px.value : Math.round(px.value)
                width: root.slot
                height: root.slot
                radius: root.slot / 2
                padding: 0
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                opacity: presence.value
                scale: Motion.scaleAt(presence.value)
                enabled: alive
                // Sin ícono que cargue, la inicial.
                readonly property bool fallback: broken || image.status === Image.Error

                onClicked: {
                    if (!item)
                        return;
                    root.activations += 1;
                    if (item.onlyMenu && item.hasMenu) {
                        root.menuRequested(cell);
                        return;
                    }
                    const address = Services.Bandeja.windowFor(item);
                    if (address !== "") {
                        root.activated();
                        Services.Workspaces.focusWindow(address);
                    } else if (item.hasMenu && Services.Bandeja.isAyatana(item)) {
                        root.menuRequested(cell);
                    } else {
                        root.activated();
                        item.activate();
                    }
                }
                onHoveredChanged: {
                    if (hovered) {
                        root.hint = cell;
                        root.hintText = name;
                    } else {
                        // Después de que el vecino tome el mouse: pasar de
                        // un ícono a otro no apaga el cartelito.
                        Qt.callLater(root.unhint, cell);
                    }
                }
                Component.onDestruction: {
                    if (root.hint === cell)
                        root.hint = null;
                }
                onSecondaryClicked: {
                    if (!item)
                        return;
                    root.menus += 1;
                    if (item.hasMenu) {
                        root.menuRequested(cell);
                    } else {
                        root.activated();
                        item.secondaryActivate();
                    }
                }

                Component.onCompleted: presence.jump(0)

                // El ícono cambia en vivo (estado de la app): la fila lo sigue.
                Connections {
                    target: cell.item
                    function onIconChanged() {
                        rows.setProperty(cell.index, "icon", cell.item.icon);
                        rows.setProperty(cell.index, "broken", !root.resolves(cell.item.icon));
                    }
                }

                Spring {
                    id: px
                    token: Motion.snappy
                    to: cell.targetX
                }
                Spring {
                    id: presence
                    token: cell.alive ? Motion.snappy : Motion.snappyExit
                    to: cell.alive ? 1 : 0
                    fade: true
                    onSettled: {
                        if (!cell.alive)
                            Qt.callLater(root.drop, cell.trayId);
                    }
                }
                Spring {
                    id: loaded
                    token: Motion.snappy
                    to: image.status === Image.Ready && !cell.fallback ? 1 : 0
                    fade: true
                }
                Spring {
                    id: initial
                    token: Motion.snappy
                    to: cell.fallback ? 1 : 0
                    fade: true
                }

                IconImage {
                    id: image

                    anchors.centerIn: parent
                    implicitSize: root.iconSize
                    asynchronous: true
                    source: cell.icon
                    opacity: loaded.value
                }
                Text {
                    anchors.centerIn: parent
                    text: cell.name.charAt(0).toUpperCase()
                    font: Theme.type.title
                    color: Theme.text
                    renderType: Theme.textRenderType
                    opacity: initial.value
                    visible: opacity > 0
                }
            }
        }
    }
}
