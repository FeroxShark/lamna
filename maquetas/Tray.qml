import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import qs.motion
import qs.theme
import qs.ui

// La bandeja del sistema: un ícono por app en segundo plano (Discord, Steam...),
// en fila. Click izquierdo la activa; derecho abre su menú (el nativo de
// Quickshell, anclado debajo del ícono). Las apps hablan por D-Bus
// (StatusNotifierItem) con Quickshell, que hace de watcher mientras el shell
// corre.
//
// Cuando un ícono llega o se va, entra o sale con un fade y los vecinos se
// corren por resorte; el ancho total también va por resorte, así la píldora
// que lo contiene se acomoda al mismo ritmo. La fila de un ítem que se fue
// se queda hasta que su fade termina (con la última ruta del ícono copiada,
// porque el objeto ya no existe).
//
//     Tray { window: root }
Item {
    id: root

    // La ventana (QsWindow) donde vive, para anclar los menús.
    required property var window

    readonly property int slot: Theme.hitTarget
    readonly property int iconSize: Theme.space.lg
    // Ítems a la vista (los que se están yendo no cuentan).
    property int alive: 0
    property real totalW: 0
    // Clicks recibidos (izquierdo y derecho), para verificar sin mirar.
    property int activations: 0
    property int menus: 0

    implicitWidth: widthSpring.value
    implicitHeight: slot

    Spring {
        id: widthSpring
        objectName: "tray.width"
        token: Motion.snappy
        to: root.totalW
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
                    found = true;
                    break;
                }
            }
            if (!found)
                rows.append({ trayId: it.id, icon: it.icon, targetX: 0, alive: true });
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

    Component.onCompleted: sync()
    Connections {
        target: SystemTray.items
        function onValuesChanged() {
            root.sync();
        }
    }

    Repeater {
        model: rows

        Pressable {
            id: cell

            required property int index
            required property string trayId
            required property string icon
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
            onClicked: {
                if (!item)
                    return;
                root.activations += 1;
                if (item.onlyMenu && item.hasMenu)
                    menu.open();
                else
                    item.activate();
            }
            onSecondaryClicked: {
                if (!item)
                    return;
                root.menus += 1;
                if (item.hasMenu)
                    menu.open();
                else
                    item.secondaryActivate();
            }

            Component.onCompleted: presence.jump(0)

            // El ícono cambia en vivo (estado de la app): la fila lo sigue.
            Connections {
                target: cell.item
                function onIconChanged() {
                    rows.setProperty(cell.index, "icon", cell.item.icon);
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
                to: image.status === Image.Ready ? 1 : 0
                fade: true
            }

            // El menú nativo, debajo del ícono.
            QsMenuAnchor {
                id: menu

                menu: cell.item?.menu ?? null
                anchor.window: root.window
                anchor.item: cell
                anchor.edges: Edges.Bottom
                anchor.gravity: Edges.Bottom
                anchor.margins.top: Theme.space.xs
            }

            IconImage {
                id: image

                anchors.centerIn: parent
                implicitSize: root.iconSize
                asynchronous: true
                source: cell.icon
                opacity: loaded.value
            }
        }
    }
}
