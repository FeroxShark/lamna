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
// Agrandados (`expanded`, la vista de Super, Ferox 2026-11-11): cada ranura
// crece en su lugar a la miniatura en vivo de su workspace (WorkspaceTile, con
// la proporción del monitor), la fila se estira hacia abajo y el que está
// activo lleva el acento como anillo. Los íconos se apagan y la ranura entera
// vuelve a ser un botón que va a ese workspace. El ancho que suman las
// miniaturas sobre lo normal es `extraWidth`: quien contiene esto lo tiene que
// sumar al lado (la hora no se mueve). Las miniaturas nacen de la ranura: la
// ranura crece con resortes y las descubre (recorte), sin escalar desde 0 ni
// relayoutear. Solo capturan con la vista a la vista (cero costo en reposo).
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

    // La vista de Super: las ranuras se agrandan a miniaturas. El monitor al
    // que pertenece esto (tamaño lógico, densidad y nombre) da la proporción
    // y la escala de las ventanas en cada miniatura.
    property bool expanded: false
    property string screenName: ""
    property size screenSize: Qt.size(0, 0)
    property real dpr: 1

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

    // --- Agrandado (la vista de Super) ---------------------------------------

    // La miniatura: el alto es del tema y el ancho sale de la proporción del
    // monitor. Un anillo de `ring` la rodea (el acento del activo).
    readonly property real aspect: screenSize.height > 0 ? screenSize.width / screenSize.height : 16 / 9
    // Con más workspaces de los que entran en `maxWidth` (0 = sin límite), las
    // miniaturas se achican hasta Theme.wsTileMinHeight: la fila no se sale
    // de la pantalla ni mueve la hora.
    property real maxWidth: 0
    readonly property int tileH: {
        if (maxWidth <= 0 || alive <= 0)
            return Theme.wsTileHeight;
        const w = (maxWidth - (alive - 1) * boxGap) / alive - ring * 2;
        return Math.max(Theme.wsTileMinHeight, Math.min(Theme.wsTileHeight, Math.floor(w / aspect)));
    }
    readonly property int tileW: Math.round(tileH * aspect)
    readonly property int ring: Theme.wsActiveRing
    readonly property int boxW: tileW + ring * 2
    readonly property int boxH: tileH + ring * 2
    // Lo que la caja se separa de arriba y de abajo de la fila (el mismo
    // aire que el relleno del activo) y entre una y otra.
    readonly property int boxTop: Math.round((slot - fillH) / 2)
    readonly property int boxGap: Theme.space.xs
    // Alto de la fila agrandada, y el máximo que puede llegar a tener.
    readonly property int expandedH: boxH + boxTop * 2
    readonly property int expandedMaxH: Theme.wsTileHeight + ring * 2 + boxTop * 2
    // Radio de la caja: concéntrico con el vidrio de la pastilla (xl), a
    // `boxTop` del borde de la fila y otro tanto de la fila al borde.
    readonly property real boxRadius: Theme.innerRadius(Theme.radius.xl, boxTop * 2)

    // 0 = chips, 1 = miniaturas (puede pasarse un poco por el rebote). Mueve
    // geometría: con reducedMotion salta, y lo que se ve cruza con `exFade`.
    Spring {
        id: exSpring
        objectName: "workspaces.agrandado"
        token: root.expanded ? Motion.smooth : Motion.smoothExit
        to: root.expanded ? 1 : 0
    }
    Spring {
        id: exFadeSpring
        token: exSpring.token
        to: exSpring.to
        fade: true
    }
    readonly property real exV: exSpring.value
    readonly property real exFade: Math.max(0, Math.min(1, Motion.reducedMotion ? exFadeSpring.value : exSpring.value))
    readonly property bool exRunning: exSpring.running || exFadeSpring.running
    // Hay miniaturas (o salen): captura en vivo.
    readonly property bool capturing: expanded || exSpring.value > 0.001
    // Lo que se mueve al agrandar va con el resorte de la vista, no con el
    // de los cambios de siempre.
    readonly property SpringToken moveToken: expanded ? Motion.smooth : (capturing ? Motion.smoothExit : Motion.snappy)

    function lerp(a: real, b: real, t: real): real {
        return a + (b - a) * t;
    }
    // Ancho de la ranura de un workspace con `n` ventanas, según esté
    // agrandado o no, y lo que se separa de la siguiente.
    function cellW(n: int): real {
        return expanded ? boxW : slotWidth(n);
    }
    readonly property real cellGap: expanded ? boxGap : 0

    // Lo que ocupa la fila y cuánto más que sin agrandar (destinos): lo que
    // la pastilla le suma al lado, y cuánto más alto es.
    property real totalW: 0
    property real extraTarget: 0
    readonly property real extraHeightTarget: expanded ? expandedH - slot : 0
    // Los resortes de arriba, para quien contiene esto: cuánto más ancho
    // (`extraWidth`) y alto (`implicitHeight - slot`) que sin agrandar.
    readonly property real extraWidth: extraSpring.value

    implicitWidth: widthSpring.value + extraSpring.value
    implicitHeight: slot + (expandedH - slot) * exV

    // El ancho pasa por un resorte, así la píldora que contiene esto se
    // acomoda al ritmo de las ranuras. Lo que suma agrandar va aparte
    // (`extraWidth`): la pastilla tiene que poder separarlo para que la hora
    // no se mueva.
    Spring {
        id: widthSpring
        objectName: "workspaces.width"
        token: Motion.snappy
        to: root.totalW
    }
    Spring {
        id: extraSpring
        objectName: "workspaces.extra"
        token: root.moveToken
        to: root.extraTarget
    }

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
    onExpandedChanged: layout()
    onBoxWChanged: layout()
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
                rows.insert(i, { wsId: id, targetX: x, targetW: cellW(n), alive: true, count: n, classes: classes, addresses: addresses });
            }
            x += cellW(n) + cellGap;
            i++;
        }
        for (; i < rows.count; i++)
            rows.setProperty(i, "alive", false);
        layout();
    }

    function layout() {
        let x = 0;
        // Lo mismo sin agrandar: de ahí sale lo que suma agrandar.
        let plain = 0;
        let n = 0;
        let found = false;
        let foundAlive = false;
        let focusAt = -1;
        for (let i = 0; i < rows.count; i++) {
            const row = rows.get(i);
            const w = cellW(row.count);
            rows.setProperty(i, "targetX", x);
            rows.setProperty(i, "targetW", w);
            // El que vale es el vivo: uno que se está yendo con el mismo id
            // no le saca el relleno.
            if (row.wsId === current && !foundAlive) {
                found = true;
                foundAlive = row.alive;
                if (expanded) {
                    // La caja entera de la miniatura; el relleno se apaga y
                    // queda el anillo.
                    activeX = x;
                    activeW = w;
                    activeH = boxH;
                    activeFill = 0;
                } else if (row.count > 0) {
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
                x += w + cellGap;
                plain += slotWidth(row.count);
                n += 1;
            }
        }
        alive = n;
        // Agrandado, la fila mide lo que sus cajas y las separaciones entre
        // ellas (sin la de la punta).
        const filled = expanded && n > 0 ? x - cellGap : x;
        totalW = plain;
        extraTarget = expanded ? filled - plain : 0;
        hasCurrent = found;
        // Si la enfocada no es del activo, el círculo se apaga donde estaba.
        // Agrandado no hay íconos: no hay círculo.
        focusOn = focusAt >= 0 && !expanded;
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
        token: root.moveToken
        to: root.activeX
    }
    Spring {
        id: aw
        token: root.moveToken
        to: root.activeW
    }
    Spring {
        id: ah
        token: root.moveToken
        to: root.activeH
    }
    Spring {
        id: afill
        token: Motion.snappy
        to: root.activeFill
        fade: true
    }
    // Agrandado, el mismo rectángulo es la caja de la miniatura: el relleno
    // se apaga y queda su borde de acento, un anillo alrededor de ella.
    Item {
        id: activeBox

        readonly property bool moving: ax.running || aw.running || ah.running || root.exRunning
        readonly property real topY: root.lerp((root.slot - height) / 2, root.boxTop, root.exV)

        x: moving ? ax.value : Math.round(ax.value)
        y: moving ? topY : Math.round(topY)
        width: moving ? aw.value : Math.round(aw.value)
        height: moving ? ah.value : Math.round(ah.value)
        visible: root.hasCurrent

        Rectangle {
            anchors.fill: parent
            radius: root.lerp(height / 2, root.boxRadius, root.exFade)
            color: root._mix(Theme.accent, Theme.activeFill, afill.value)
            opacity: 1 - root.exFade
        }
        Rectangle {
            anchors.fill: parent
            radius: root.lerp(height / 2, root.boxRadius, root.exFade)
            color: "transparent"
            border.width: root.ring
            border.color: Theme.accent
            opacity: root.exFade
        }
    }

    // La enfocada: el mismo relleno otra vez, en círculo detrás de su ícono.
    Spring {
        id: fx
        objectName: "workspaces.focus"
        token: Motion.snappy
        to: root.focusX
    }
    Spring {
        id: fon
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
        opacity: fon.value
        scale: Motion.scaleAt(fon.value)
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
            // Agrandada es la caja de la miniatura, que nace del chip: la
            // ranura crece y la miniatura (de tamaño fijo) la descubre.
            y: root.exRunning ? root.boxTop * root.exV : Math.round(root.boxTop * root.exV)
            width: pw.running ? pw.value : Math.round(pw.value)
            height: root.exRunning ? root.lerp(root.slot, root.boxH, root.exV) : Math.round(root.lerp(root.slot, root.boxH, root.exV))
            radius: root.lerp(root.slot / 2, root.boxRadius, root.exFade)
            padding: 0
            opacity: presence.value
            scale: Motion.scaleAt(presence.value)
            enabled: alive
            onClicked: root.picked(wsId)

            // Nace donde va a quedar, con los vecinos haciéndole lugar.
            Component.onCompleted: presence.jump(0)

            Spring {
                id: px
                token: root.moveToken
                to: cell.targetX
            }
            Spring {
                id: pw
                objectName: "workspaces.slot"
                token: root.moveToken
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

            // La miniatura, de su tamaño final y centrada: la ranura, al
            // crecer, la descubre; el recorte es redondo, concéntrico con la
            // caja. Entra con el cuadrado del progreso (como lo revelado de
            // la pastilla): el vidrio ya hizo lugar.
            ClippingRectangle {
                id: thumb

                anchors.fill: parent
                anchors.margins: root.ring * root.exFade
                radius: Math.max(0, cell.radius - anchors.margins)
                color: "transparent"
                opacity: root.exFade * root.exFade
                visible: opacity > 0

                WorkspaceTile {
                    anchors.centerIn: parent
                    width: root.tileW
                    height: root.tileH
                    wsId: cell.wsId
                    addresses: cell.addressList
                    active: cell.active
                    screenName: root.screenName
                    screenSize: root.screenSize
                    dpr: root.dpr
                    capturing: root.capturing && cell.alive
                }
            }

            // Los chips: el punto y los íconos, que se apagan al agrandar.
            Item {
                anchors.fill: parent
                opacity: 1 - root.exFade
                visible: opacity > 0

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
                        enabled: cell.active && cell.alive && present && !root.expanded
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
                    enabled: cell.active && cell.alive && cell.extra > 0 && !root.expanded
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
                        enabled: cell.alive && key !== "" && !root.expanded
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
                    enabled: cell.alive && key !== "" && !root.expanded
                    onClicked: root.windowMenuRequested(plusZone)
                }
            }
        }
    }
}
