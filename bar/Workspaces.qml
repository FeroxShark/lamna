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
// En el activo cada ícono es su propio botón (pedido 2026-10-07): click le
// da el foco a esa ventana, y la enfocada lleva un círculo del mismo relleno
// encima del del activo, concéntrico con él, que viaja de ícono en ícono
// como el relleno de workspace en workspace. Si la enfocada es de las que
// resume el "+N", el círculo va detrás del "+N", y click ahí recorre las
// escondidas. En los demás workspaces la ranura entera sigue siendo un solo
// botón que va a ese workspace. La geometría es la misma en los dos casos:
// nada se mueve bajo el mouse al revelar ni al cambiar de workspace.
//
// Click derecho sobre un ícono (en cualquier workspace, no solo el activo)
// pide el menú de esa ventana, `windowMenuRequested(zona)`; sobre el "+N", el
// de las que resume (pedido 2026-10-11, "Finalizar tarea"; el menú es
// WindowMenu y lo pone quien usa esto). Las zonas del derecho son aparte de
// los botones y solo toman ese botón: el izquierdo y el hover siguen igual.
//
//     Workspaces {
//         items: ws.shown; current: ws.active; focused: Workspaces.focused
//         onPicked: id => Workspaces.goTo(id)
//         onWindowPicked: address => Workspaces.focusWindow(address)
//         onWindowMenuRequested: zone => menu.toggle(zone, ...zone.addresses)
//     }
Item {
    id: root

    // [{ id, windows: [{ class, address }] }], ordenados por id.
    property var items: []
    // Id del activo.
    property int current: -1
    // Dirección de la ventana enfocada ("" ninguna): si es del activo, su
    // ícono lleva el círculo.
    property string focused: ""

    signal picked(int id)
    signal windowPicked(string address)
    // Click derecho sobre un ícono o sobre el "+N". `zone` es de dónde nace
    // el menú: tiene `addresses` (las ventanas que representa) y `key` (las
    // mismas en un string: si cambia, el menú ya no es de ese ícono).
    signal windowMenuRequested(Item zone)

    // La zona del click derecho que hoy muestra la ventana `address` (null
    // si no está), para abrir su menú sin mouse (IPC).
    function menuZone(address: string): Item {
        for (let i = 0; i < cells.count; i++) {
            const cell = cells.itemAt(i);
            const zone = cell && cell.alive ? cell.zoneOf(address) : null;
            if (zone)
                return zone;
        }
        return null;
    }
    // La primera zona con una ventana, o null (el spam test del menú).
    function firstMenuZone(): Item {
        for (let i = 0; i < cells.count; i++) {
            const cell = cells.itemAt(i);
            if (cell && cell.alive && cell.addressList.length > 0)
                return cell.zoneOf(cell.addressList[0]);
        }
        return null;
    }

    // Cada workspace ocupa al menos una zona de click entera.
    readonly property int slot: Theme.hitTarget
    readonly property int iconSize: Theme.space.lg
    readonly property int iconGap: Theme.space.xs
    readonly property int padX: Theme.space.sm
    // Paso entre íconos: lo que mide la zona de click de cada uno.
    readonly property int pitch: iconSize + iconGap
    // Íconos por workspace antes de resumir con "+N".
    readonly property int maxIcons: 4
    // Alto del relleno del activo con ventanas: los íconos con su aire.
    readonly property int fillH: slot - Theme.space.xs * 2
    // Aire de más entre ranura y ranura: el equilibrio de MaquetaA, para que
    // el lado de los workspaces mida justo lo que el otro.
    property real between: 0
    onBetweenChanged: layout()
    // Ranuras a la vista (las que se están yendo no cuentan).
    property int alive: 0
    // El activo está entre las ranuras.
    property bool hasCurrent: false
    // Relleno del activo: destino.
    property real activeX: 0
    property real activeW: Theme.space.lg
    property real activeH: Theme.space.sm
    property real activeFill: 0
    // Círculo de la enfocada: centro destino (x) y si está a la vista.
    property real focusX: 0
    property bool focusOn: false
    // Círculo de la enfocada: concéntrico con el relleno del activo.
    readonly property int focusSize: iconSize + iconGap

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
    onFocusedChanged: layout()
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
            // Todas, también las del "+N": click ahí recorre las escondidas.
            const addresses = it.windows.map(w => w.address).join("\n");
            while (i < rows.count && rows.get(i).wsId < id) {
                rows.setProperty(i, "alive", false);
                i++;
            }
            if (i < rows.count && rows.get(i).wsId === id) {
                rows.setProperty(i, "alive", true);
                rows.setProperty(i, "count", n);
                rows.setProperty(i, "classes", classes);
                rows.setProperty(i, "addresses", addresses);
            } else {
                rows.insert(i, { wsId: id, targetX: x, targetW: slotWidth(n), alive: true, count: n, classes: classes, addresses: addresses });
            }
            x += slotWidth(n);
            i++;
        }
        for (; i < rows.count; i++)
            rows.setProperty(i, "alive", false);
        layout();
    }

    function layout() {
        let live = 0;
        for (let i = 0; i < rows.count; i++) {
            if (rows.get(i).alive)
                live += 1;
        }
        let x = 0;
        let n = 0;
        let found = false;
        let foundAlive = false;
        let focusAt = -1;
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
                    const k = focused === "" ? -1 : row.addresses.split("\n").indexOf(focused);
                    if (k >= 0) {
                        const shown = Math.min(row.count, maxIcons);
                        focusAt = x + padX + (k < maxIcons ? k * pitch + iconSize / 2 : shown * pitch + plusWidth(row.count - shown) / 2);
                    }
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
                if (n < live)
                    x += between;
            }
        }
        alive = n;
        totalW = x;
        hasCurrent = found;
        // Si la enfocada no es del activo, el círculo se apaga donde estaba.
        focusOn = focusAt >= 0;
        if (focusOn)
            focusX = focusAt;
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

    // La enfocada: el mismo relleno otra vez, en círculo detrás de su ícono.
    Spring {
        id: fx
        objectName: "workspaces.focus"
        token: Motion.snappy
        to: root.focusX
    }
    Spring {
        id: focusFade
        token: root.focusOn ? Motion.snappy : Motion.snappyExit
        to: root.focusOn ? 1 : 0
        fade: true
    }
    Rectangle {
        x: fx.running ? fx.value - width / 2 : Math.round(fx.value - width / 2)
        y: Math.round((root.slot - height) / 2)
        width: root.focusSize
        height: width
        radius: width / 2
        color: Theme.activeFill
        opacity: focusFade.value
        scale: Motion.scaleAt(focusFade.value)
        visible: opacity > 0
    }

    function _mix(a: color, b: color, t: real): color {
        const k = Math.max(0, Math.min(1, t));
        return Qt.rgba(a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k, a.a + (b.a - a.a) * k);
    }

    Repeater {
        id: cells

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
            required property string addresses

            readonly property list<string> classList: classes === "" ? [] : classes.split("\n")
            readonly property list<string> addressList: addresses === "" ? [] : addresses.split("\n")

            readonly property bool active: wsId === root.current
            readonly property int shownIcons: Math.min(count, root.maxIcons)
            readonly property int extra: count - shownIcons

            function zoneOf(address: string): Item {
                const k = addressList.indexOf(address);
                if (k < 0)
                    return null;
                return k < root.maxIcons ? zones.itemAt(k) : plusZone;
            }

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

                    // Un botón por ícono, del tamaño del círculo de la
                    // enfocada; su zona de click es el paso entre íconos
                    // por el alto de la ranura. Solo en el activo: en los
                    // demás está apagado y el click lo toma la ranura.
                    Pressable {
                        id: iconSlot

                        required property int index
                        readonly property string klass: index < cell.classList.length ? cell.classList[index] : ""
                        readonly property bool present: klass !== ""

                        x: root.padX + index * root.pitch + (root.iconSize - width) / 2
                        y: Math.round((cell.height - height) / 2)
                        width: root.focusSize
                        height: root.focusSize
                        radius: width / 2
                        padding: 0
                        hitWidth: root.pitch
                        hitHeight: root.slot
                        enabled: cell.active && cell.alive && present
                        opacity: iconPresence.value * dim.value
                        scale: Motion.scaleAt(iconPresence.value)
                        visible: opacity > 0
                        onClicked: {
                            if (index < cell.addressList.length)
                                root.windowPicked(cell.addressList[index]);
                        }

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

                            anchors.centerIn: parent
                            width: root.iconSize
                            height: root.iconSize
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

                // En el activo, click en el "+N" le da el foco a la
                // siguiente escondida (después de la enfocada, si es una).
                Pressable {
                    id: plus

                    readonly property real textW: root.plusWidth(Math.max(cell.extra, 1))

                    x: Math.round(root.padX + cell.shownIcons * root.pitch + (textW - width) / 2)
                    y: Math.round((cell.height - height) / 2)
                    width: root.focusSize
                    height: root.focusSize
                    radius: width / 2
                    padding: 0
                    hitWidth: root.pitch
                    hitHeight: root.slot
                    enabled: cell.active && cell.alive && cell.extra > 0
                    opacity: plusFade.value * dim.value
                    visible: opacity > 0
                    onClicked: {
                        const hidden = cell.addressList.slice(root.maxIcons);
                        if (hidden.length === 0)
                            return;
                        const k = hidden.indexOf(root.focused);
                        root.windowPicked(hidden[(k + 1) % hidden.length]);
                    }

                    Text {
                        x: Math.round((plus.width - width) / 2)
                        y: Math.round((plus.height - height) / 2)
                        width: plus.textW
                        horizontalAlignment: Text.AlignHCenter
                        text: "+" + Math.max(cell.extra, 1)
                        font: Theme.type.caption
                        color: Theme.text
                        renderType: Theme.textRenderType
                    }

                    Spring {
                        id: plusFade
                        token: cell.extra > 0 ? Motion.snappy : Motion.snappyExit
                        to: cell.extra > 0 ? 1 : 0
                        fade: true
                    }
                }

                // El click derecho: una zona por ícono y una para el "+N",
                // encima de los botones y con su misma zona de click. Solo
                // toman el botón derecho (sin hover): el izquierdo les pasa
                // de largo.
                Repeater {
                    id: zones

                    model: root.maxIcons

                    MouseArea {
                        id: zone

                        required property int index
                        readonly property string key: index < cell.shownIcons && index < cell.addressList.length ? cell.addressList[index] : ""
                        readonly property list<string> addresses: key === "" ? [] : [key]

                        x: root.padX + index * root.pitch - root.iconGap / 2
                        width: root.pitch
                        height: cell.height
                        acceptedButtons: Qt.RightButton
                        enabled: cell.alive && key !== ""
                        onClicked: root.windowMenuRequested(zone)
                    }
                }
                MouseArea {
                    id: plusZone

                    readonly property list<string> addresses: cell.extra > 0 ? cell.addressList.slice(root.maxIcons) : []
                    readonly property string key: addresses.join("\n")

                    x: Math.round(root.padX + cell.shownIcons * root.pitch + (plus.textW - width) / 2)
                    width: root.pitch
                    height: cell.height
                    acceptedButtons: Qt.RightButton
                    enabled: cell.alive && key !== ""
                    onClicked: root.windowMenuRequested(plusZone)
                }
            }
        }
    }
}
