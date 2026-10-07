import QtQuick
import Quickshell.Widgets
import qs.motion
import qs.theme
import qs.ui
import qs.services as Services

// Los workspaces de un monitor, en fila. Cada uno es una ranura de click:
// vacío, un punto; con ventanas, los íconos de sus apps (hasta `maxIcons`,
// después un "+N" con las que sobran) y la ranura se ensancha lo que hagan
// falta. El activo lleva un relleno de acento detrás (una píldora chica si
// está vacío, el fondo entero si tiene ventanas) que viaja de uno a otro y
// cambia de forma con resortes. Cuando aparece o desaparece un workspace,
// la ranura entra o sale con un fade y los vecinos se corren; una ventana
// que entra o se va cambia el ancho de su ranura al mismo ritmo. Todo son
// resortes que cambian de destino: un cambio rápido (Super+rueda) redirige,
// nunca encola.
//
//     Workspaces { items: ws.shown; current: ws.active; onPicked: id => Workspaces.goTo(id) }
Item {
    id: root

    // [{ id, windows: [{ class, address }] }], ordenados por id.
    property var items: []
    // Id del activo.
    property int current: -1

    signal picked(int id)

    // Cada workspace ocupa al menos una zona de click entera.
    readonly property int slot: Theme.hitTarget
    readonly property int iconSize: Theme.space.lg
    readonly property int iconGap: Theme.space.xs
    readonly property int padX: Theme.space.sm
    // Íconos por workspace antes de resumir con "+N".
    readonly property int maxIcons: 4
    // Alto del relleno del activo con ventanas: los íconos con su aire.
    readonly property int fillH: slot - Theme.space.xs * 2
    // Ranuras a la vista (las que se están yendo no cuentan).
    property int alive: 0
    // El activo está entre las ranuras.
    property bool hasCurrent: false
    // Relleno del activo: destino.
    property real activeX: 0
    property real activeW: Theme.space.lg
    property real activeH: Theme.space.sm
    property real activeFill: 0

    implicitWidth: widthSpring.value
    implicitHeight: slot

    // El ancho pasa por un resorte, así la píldora que contiene esto se
    // acomoda al ritmo de las ranuras.
    Spring {
        id: widthSpring
        objectName: "workspaces.width"
        token: Motion.snappy
        to: root.totalW
    }
    property real totalW: 0

    // El "+N" se mide una vez por largo (dígitos tabulares): el layout lo
    // necesita antes de que exista el texto.
    TextMetrics {
        id: plus1
        font: Theme.type.caption
        text: "+9"
    }
    TextMetrics {
        id: plus2
        font: Theme.type.caption
        text: "+99"
    }
    function plusWidth(extra: int): real {
        return extra <= 0 ? 0 : Math.ceil(extra < 10 ? plus1.advanceWidth : plus2.advanceWidth);
    }
    // Ancho de una ranura con `n` ventanas.
    function slotWidth(n: int): real {
        if (n <= 0)
            return slot;
        const k = Math.min(n, maxIcons);
        const extra = n - k;
        return Math.max(slot, padX * 2 + k * iconSize + (k - 1) * iconGap + (extra > 0 ? iconGap + plusWidth(extra) : 0));
    }

    // Una fila por ranura, ordenadas por id. Un workspace que se fue queda
    // con alive = false hasta que su fade termina; si vuelve antes, revive
    // en el lugar.
    ListModel {
        id: rows
    }

    onItemsChanged: sync()
    onCurrentChanged: layout()
    Component.onCompleted: sync()

    function sync() {
        const want = items;
        let i = 0;
        // Dónde queda la próxima ranura viva: una nueva nace ahí, no en 0
        // (si no, entra deslizándose desde la punta).
        let x = 0;
        let last = -1;
        for (let k = 0; k < want.length; k++) {
            const it = want[k];
            const id = it.id;
            // Un id repetido (una lectura a medio actualizar de quien arma
            // `items`) haría una segunda fila del mismo workspace, que al
            // morir se queda con el relleno del activo.
            if (id === last)
                continue;
            last = id;
            const n = it.windows.length;
            // Un string, no un array: ListModel convierte los arrays en
            // modelos anidados y la ranura no podría leerlos.
            const classes = it.windows.slice(0, maxIcons).map(w => w.class).join("\n");
            while (i < rows.count && rows.get(i).wsId < id) {
                rows.setProperty(i, "alive", false);
                i++;
            }
            if (i < rows.count && rows.get(i).wsId === id) {
                rows.setProperty(i, "alive", true);
                rows.setProperty(i, "count", n);
                rows.setProperty(i, "classes", classes);
            } else {
                rows.insert(i, { wsId: id, targetX: x, targetW: slotWidth(n), alive: true, count: n, classes: classes });
            }
            x += slotWidth(n);
            i++;
        }
        for (; i < rows.count; i++)
            rows.setProperty(i, "alive", false);
        layout();
    }

    function layout() {
        let x = 0;
        let n = 0;
        let found = false;
        let foundAlive = false;
        for (let i = 0; i < rows.count; i++) {
            const row = rows.get(i);
            const w = slotWidth(row.count);
            rows.setProperty(i, "targetX", x);
            rows.setProperty(i, "targetW", w);
            // El que vale es el vivo: uno que se está yendo con el mismo id
            // no le saca el relleno.
            if (row.wsId === current && !foundAlive) {
                found = true;
                foundAlive = row.alive;
                if (row.count > 0) {
                    activeX = x;
                    activeW = w;
                    activeH = fillH;
                    activeFill = 1;
                } else {
                    activeX = x + (slot - Theme.space.lg) / 2;
                    activeW = Theme.space.lg;
                    activeH = Theme.space.sm;
                    activeFill = 0;
                }
            }
            if (row.alive) {
                x += w;
                n += 1;
            }
        }
        alive = n;
        totalW = x;
        hasCurrent = found;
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

    // El activo: una píldora chica en un workspace vacío, el fondo entero
    // en uno con ventanas. Va debajo de los íconos.
    Spring {
        id: ax
        objectName: "workspaces.active"
        token: Motion.snappy
        to: root.activeX
    }
    Spring {
        id: aw
        token: Motion.snappy
        to: root.activeW
    }
    Spring {
        id: ah
        token: Motion.snappy
        to: root.activeH
    }
    Spring {
        id: afill
        token: Motion.snappy
        to: root.activeFill
        fade: true
    }
    Rectangle {
        readonly property bool moving: ax.running || aw.running || ah.running

        x: moving ? ax.value : Math.round(ax.value)
        y: moving ? (root.slot - height) / 2 : Math.round((root.slot - height) / 2)
        width: moving ? aw.value : Math.round(aw.value)
        height: moving ? ah.value : Math.round(ah.value)
        radius: height / 2
        color: root._mix(Theme.accent, Theme.activeFill, afill.value)
        visible: root.hasCurrent
    }

    function _mix(a: color, b: color, t: real): color {
        const k = Math.max(0, Math.min(1, t));
        return Qt.rgba(a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k, a.a + (b.a - a.a) * k);
    }

    Repeater {
        model: rows

        Pressable {
            id: cell

            required property int index
            required property int wsId
            required property real targetX
            required property real targetW
            required property bool alive
            required property int count
            required property string classes

            readonly property list<string> classList: classes === "" ? [] : classes.split("\n")

            readonly property bool active: wsId === root.current
            readonly property int shownIcons: Math.min(count, root.maxIcons)
            readonly property int extra: count - shownIcons

            x: px.running ? px.value : Math.round(px.value)
            width: pw.running ? pw.value : Math.round(pw.value)
            height: root.slot
            radius: root.slot / 2
            padding: 0
            opacity: presence.value
            scale: Motion.scaleAt(presence.value)
            enabled: alive
            onClicked: root.picked(wsId)

            // Nace donde va a quedar, con los vecinos haciéndole lugar.
            Component.onCompleted: presence.jump(0)

            Spring {
                id: px
                token: Motion.snappy
                to: cell.targetX
            }
            Spring {
                id: pw
                objectName: "workspaces.slot"
                token: Motion.snappy
                to: cell.targetW
            }
            Spring {
                id: presence
                token: cell.alive ? Motion.snappy : Motion.snappyExit
                to: cell.alive ? 1 : 0
                fade: true
                // Diferido: sacar la fila destruye este item, y mejor no
                // desde adentro de su propia señal. Una función por fila:
                // Qt.callLater junta las llamadas a la misma función en el
                // mismo tick y solo sacaría la última que terminó.
                onSettled: {
                    if (!cell.alive) {
                        const id = cell.wsId;
                        Qt.callLater(() => root.drop(id));
                    }
                }
            }
            // El punto del vacío y los íconos se cruzan cuando llega o se va
            // la primera ventana.
            Spring {
                id: dotFade
                token: Motion.snappy
                to: cell.count > 0 ? 0 : 1
                fade: true
            }
            // Los íconos del activo a pleno; los demás, atenuados.
            Spring {
                id: dim
                token: Motion.snappy
                to: cell.active ? 1 : Theme.textMuted.a
                fade: true
            }

            Item {
                anchors.fill: parent

                Rectangle {
                    anchors.centerIn: parent
                    width: Theme.space.sm
                    height: width
                    radius: width / 2
                    color: Theme.textDisabled
                    opacity: dotFade.value
                }

                Repeater {
                    model: root.maxIcons

                    Item {
                        id: iconSlot

                        required property int index
                        readonly property string klass: index < cell.classList.length ? cell.classList[index] : ""
                        readonly property bool present: klass !== ""

                        x: root.padX + index * (root.iconSize + root.iconGap)
                        y: Math.round((cell.height - height) / 2)
                        width: root.iconSize
                        height: root.iconSize
                        opacity: iconPresence.value * dim.value
                        scale: Motion.scaleAt(iconPresence.value)
                        visible: opacity > 0

                        // La ruta se resuelve en el handler, no en un
                        // binding: iconForClass guarda en caché la primera
                        // vez (ver Applications).
                        onKlassChanged: {
                            if (klass !== "") {
                                icon.source = Services.Applications.iconForClass(klass);
                                fallback.visible = icon.source === "";
                            }
                        }

                        Spring {
                            id: iconPresence
                            token: iconSlot.present ? Motion.snappy : Motion.snappyExit
                            to: iconSlot.present ? 1 : 0
                            fade: true
                        }
                        Spring {
                            id: iconLoaded
                            token: Motion.snappy
                            to: icon.status === Image.Ready ? 1 : 0
                            fade: true
                        }

                        IconImage {
                            id: icon

                            anchors.fill: parent
                            asynchronous: true
                            opacity: iconLoaded.value
                        }
                        // Sin ícono en el tema: un punto en su lugar.
                        Rectangle {
                            id: fallback

                            anchors.centerIn: parent
                            width: Theme.space.sm
                            height: width
                            radius: width / 2
                            color: Theme.text
                            visible: false
                        }
                    }
                }

                Text {
                    x: root.padX + cell.shownIcons * (root.iconSize + root.iconGap)
                    y: Math.round((cell.height - height) / 2)
                    width: root.plusWidth(Math.max(cell.extra, 1))
                    text: "+" + Math.max(cell.extra, 1)
                    font: Theme.type.caption
                    color: Theme.text
                    renderType: Theme.textRenderType
                    opacity: plusFade.value * dim.value
                    visible: opacity > 0

                    Spring {
                        id: plusFade
                        token: cell.extra > 0 ? Motion.snappy : Motion.snappyExit
                        to: cell.extra > 0 ? 1 : 0
                        fade: true
                    }
                }
            }
        }
    }
}
