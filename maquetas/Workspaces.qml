import QtQuick
import qs.motion
import qs.theme
import qs.ui

// Los workspaces de un monitor como puntos: solo los ocupados y el activo,
// que es una píldora más ancha. Cuando aparece o desaparece un workspace el
// punto entra o sale con un fade y los vecinos se corren; la píldora viaja
// al activo con un resorte. Todo son resortes que cambian de destino: un
// cambio rápido (Super+rueda) redirige, nunca encola.
//
//     Workspaces { ids: ws.ids; current: ws.active; onPicked: id => Workspaces.goTo(id) }
Item {
    id: root

    // Ids a mostrar, ordenados.
    property var ids: []
    // Id del activo.
    property int current: -1

    signal picked(int id)

    // Cada punto ocupa una zona de click entera.
    readonly property int slot: Theme.hitTarget
    // Puntos a la vista (los que se están yendo no cuentan).
    property int alive: 0
    // x del activo.
    property real activeX: 0

    implicitWidth: widthSpring.value
    implicitHeight: slot

    // El ancho pasa por un resorte, así la píldora que contiene esto se
    // acomoda al ritmo de los puntos.
    Spring {
        id: widthSpring
        objectName: "workspaces.width"
        token: Motion.snappy
        to: root.alive * root.slot
    }
    Spring {
        id: pos
        objectName: "workspaces.active"
        token: Motion.snappy
        to: root.activeX
    }

    // Una fila por punto, ordenadas por id. Un workspace que se fue queda
    // con alive = false hasta que su fade termina; si vuelve antes, revive
    // en el lugar.
    ListModel {
        id: rows
    }

    onIdsChanged: sync()
    onCurrentChanged: layout()
    Component.onCompleted: sync()

    function sync() {
        const want = ids;
        let i = 0;
        for (let k = 0; k < want.length; k++) {
            const id = want[k];
            while (i < rows.count && rows.get(i).wsId < id) {
                rows.setProperty(i, "alive", false);
                i++;
            }
            if (i < rows.count && rows.get(i).wsId === id)
                rows.setProperty(i, "alive", true);
            else
                rows.insert(i, { wsId: id, targetX: 0, alive: true });
            i++;
        }
        for (; i < rows.count; i++)
            rows.setProperty(i, "alive", false);
        layout();
    }

    function layout() {
        let x = 0;
        let n = 0;
        for (let i = 0; i < rows.count; i++) {
            const row = rows.get(i);
            rows.setProperty(i, "targetX", x);
            if (row.wsId === current)
                activeX = x;
            if (row.alive) {
                x += slot;
                n += 1;
            }
        }
        alive = n;
    }

    // Terminó el fade de salida: la fila se va de verdad.
    function drop(id: int) {
        for (let i = 0; i < rows.count; i++) {
            if (rows.get(i).wsId === id && !rows.get(i).alive) {
                rows.remove(i);
                return;
            }
        }
    }

    Repeater {
        model: rows

        Pressable {
            id: dot

            required property int index
            required property int wsId
            required property real targetX
            required property bool alive

            x: px.running ? px.value : Math.round(px.value)
            width: root.slot
            height: root.slot
            radius: root.slot / 2
            opacity: presence.value
            scale: Motion.scaleAt(presence.value)
            enabled: alive
            onClicked: root.picked(wsId)

            // Nace donde va a quedar, con los vecinos haciéndole lugar.
            Component.onCompleted: presence.jump(0)

            Spring {
                id: px
                token: Motion.snappy
                to: dot.targetX
            }
            Spring {
                id: presence
                token: dot.alive ? Motion.snappy : Motion.snappyExit
                to: dot.alive ? 1 : 0
                fade: true
                // Diferido: sacar la fila destruye este item, y mejor no
                // desde adentro de su propia señal.
                onSettled: {
                    if (!dot.alive)
                        Qt.callLater(root.drop, dot.wsId);
                }
            }

            Rectangle {
                anchors.centerIn: parent
                width: Theme.space.sm
                height: width
                radius: width / 2
                color: Theme.textDisabled
            }
        }
    }

    // El activo.
    Rectangle {
        readonly property real rest: pos.value + (root.slot - width) / 2

        x: pos.running ? rest : Math.round(rest)
        y: Math.round((root.slot - height) / 2)
        width: Theme.space.lg
        height: Theme.space.sm
        radius: height / 2
        color: Theme.accent
        visible: root.alive > 0
    }
}
