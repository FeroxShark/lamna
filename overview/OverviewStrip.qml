pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs.motion
import qs.theme
import qs.ui
import qs.maquetas
import qs.services as Services

// La vista de workspaces en un monitor (Overview, Ferox 2026-11-11, "tira
// aparte debajo"): la pastilla queda como en el reveal de siempre y debajo
// cuelga esta tira de vidrio, centrada en el monitor como ella, con una
// miniatura en vivo (WorkspaceTile) por workspace con ventanas, más el activo
// aunque esté vacío (para ver dónde estás). Click en una miniatura va a ese
// workspace (la tira sigue: se cierra al soltar Super). Una ventana propia
// por monitor, namespace shell-overview (el blur lo pone la layerrule de
// ^shell-.*$), de borde a borde pero solo del alto de la tira, mapeada desde
// el arranque: cerrada es transparente y sin input (máscara vacía).
//
// Dónde cuelga: `Overview.bottomOf(monitor)`, lo que MaquetaA publica de su
// vidrio revelado (-1 si la pastilla no puede, por el launcher, el apagado o
// no estar a la vista: entonces la tira no se abre).
//
// Entrada: nace de la pastilla, bajando `Motion.enterOffset` con fade y
// escala leve (`scaleAt`, nunca desde 0) desde el borde de arriba; resorte
// `smooth`, la salida `smoothExit`, más rápida. Las miniaturas capturan solo
// con la tira a la vista (`capturing`): cerrada, `captureSource` es null y no
// cuesta nada. Un workspace que llega o se va mientras está abierta entra y
// sale con fade, y el resto se acomoda con resortes.
//
// Con una ventana a pantalla completa en el monitor se desmapea cerrada: la
// capa Top mapeada, aunque transparente, le saca a un juego el direct
// scanout.
PanelWindow {
    id: win

    // Aparte de `screen.name`: el binding sobre `screen` (null un momento)
    // no puede depender de sí mismo vía `visible`.
    readonly property string outName: screen?.name ?? ""
    readonly property real bottom: Overview.bottomOf(outName)
    readonly property bool on: Overview.open && Overview.screenName === outName && bottom >= 0 && count > 0
    // Abierta o saliendo: con la tira a la vista (captura en vivo).
    readonly property bool shown: reveal.value > 0.001

    // --- Medidas --------------------------------------------------------

    readonly property real pad: Theme.space.md
    // Aire entre el vidrio de la pastilla y la tira, y entre cajas.
    readonly property real hang: Theme.space.sm
    readonly property real boxGap: Theme.space.sm
    readonly property int ring: Theme.wsActiveRing
    readonly property real aspect: screen && screen.height > 0 ? screen.width / screen.height : 16 / 9
    // Las cajas (miniatura + anillo) tienen que entrar en `wsStripMaxWidth`
    // del monitor: si no, se achican hasta `wsTileMinHeight`.
    readonly property int tileHTarget: {
        if (count <= 0 || !screen)
            return Theme.wsTileHeight;
        const room = screen.width * Theme.wsStripMaxWidth - pad * 2;
        const w = (room - (count - 1) * boxGap) / count - ring * 2;
        return Math.max(Theme.wsTileMinHeight, Math.min(Theme.wsTileHeight, Math.floor(w / aspect)));
    }
    readonly property int tileH: Math.round(tileHSpring.value)
    readonly property int tileW: Math.round(tileH * aspect)
    readonly property int boxW: tileW + ring * 2
    readonly property int boxH: tileH + ring * 2
    // Concéntrico con el vidrio de la tira (xl) a `pad` del borde.
    readonly property real boxRadius: Theme.innerRadius(Theme.radius.xl, pad)
    // Lo mismo con los destinos (donde van a quedar las cajas).
    readonly property int boxWTarget: Math.round(tileHTarget * aspect) + ring * 2
    readonly property real stripWTarget: count > 0 ? pad * 2 + count * boxWTarget + (count - 1) * boxGap : 0
    readonly property real stripH: boxH + pad * 2
    readonly property real maxStripH: Theme.wsTileHeight + ring * 2 + pad * 2

    // --- Los workspaces -------------------------------------------------

    // Una fila por workspace: { wsId, addresses (string: ListModel convierte
    // los arrays en modelos anidados), alive, targetX }.
    ListModel {
        id: rows
    }
    property int count: 0
    property int activeId: -1
    // Dónde está la caja del activo (destino), para el anillo.
    property real activeX: 0
    property bool hasActive: false

    readonly property var monitorData: Services.Workspaces.of(outName)
    onMonitorDataChanged: sync()
    Component.onCompleted: sync()

    function sync() {
        const m = monitorData;
        const want = m.shown.filter(s => s.windows.length > 0 || s.id === m.active);
        activeId = m.active;
        let i = 0;
        let last = -1;
        // Dónde queda la próxima caja viva: una nueva nace ahí, no en 0 (si
        // no, entra deslizándose desde la punta).
        let x = pad;
        for (let k = 0; k < want.length; k++) {
            const it = want[k];
            const id = it.id;
            if (id === last)
                continue;
            last = id;
            const addresses = it.windows.map(w => w.address).join("\n");
            while (i < rows.count && rows.get(i).wsId < id) {
                rows.setProperty(i, "alive", false);
                i++;
            }
            if (i < rows.count && rows.get(i).wsId === id) {
                rows.setProperty(i, "alive", true);
                rows.setProperty(i, "addresses", addresses);
            } else {
                rows.insert(i, { wsId: id, addresses: addresses, alive: true, targetX: x });
            }
            x += boxWTarget + boxGap;
            i++;
        }
        for (; i < rows.count; i++)
            rows.setProperty(i, "alive", false);
        layout();
    }

    function layout() {
        let x = pad;
        let n = 0;
        let found = false;
        for (let i = 0; i < rows.count; i++) {
            const row = rows.get(i);
            rows.setProperty(i, "targetX", x);
            if (row.wsId === activeId && row.alive) {
                activeX = x;
                found = true;
            }
            if (row.alive) {
                x += boxWTarget + boxGap;
                n += 1;
            }
        }
        count = n;
        hasActive = found;
    }
    onBoxWTargetChanged: layout()
    onActiveIdChanged: layout()

    // Terminó el fade de salida: la fila se va de verdad.
    function drop(id: int) {
        for (let i = 0; i < rows.count; i++) {
            if (rows.get(i).wsId === id && !rows.get(i).alive) {
                rows.remove(i);
                return;
            }
        }
    }

    // --- Ventana --------------------------------------------------------

    visible: !Services.Clients.fullscreenOn(outName)
    color: "transparent"
    anchors {
        top: true
        left: true
        right: true
    }
    // La tira cuelga a `bottom + hang`; el alto no depende de cuántas
    // miniaturas haya (cambiarlo es un reconfigure del compositor).
    implicitHeight: Math.ceil(Math.max(0, bottom) + hang + maxStripH + Theme.shadowMargin * 2)
    exclusionMode: ExclusionMode.Ignore
    // Abierta toma el input de la tira; cerrada, ninguno.
    mask: Region {
        item: win.on ? stage : null
    }
    WlrLayershell.namespace: "shell-overview"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Spring {
        id: reveal

        objectName: "overview." + win.outName
        token: win.on ? Motion.smooth : Motion.smoothExit
        to: win.on ? 1 : 0
        fade: true
    }
    // Tamaño de la miniatura y ancho de la tira, con el resorte de siempre:
    // solo se mueven si llega o se va un workspace con la tira abierta.
    Spring {
        id: tileHSpring

        objectName: "overview.tile"
        token: Motion.snappy
        to: win.tileHTarget
    }
    Spring {
        id: widthSpring

        objectName: "overview.width"
        token: Motion.snappy
        to: win.stripWTarget
    }
    // 0 = el vidrio de siempre, 1 = el sólido del modo gamer.
    Spring {
        id: gamerFade

        objectName: "overview.gamer"
        token: Services.Gamer.active ? Motion.smooth : Motion.smoothExit
        to: Services.Gamer.active ? 1 : 0
        fade: true
    }

    Item {
        id: stage

        readonly property real p: Math.max(0, Math.min(1, reveal.value))

        width: Math.round(widthSpring.value)
        height: win.stripH
        x: Math.round((win.width - width) / 2)
        // Nace de la pastilla: viene de arriba.
        y: Math.round(win.bottom + win.hang) - Motion.offsetAt(reveal.value)
        opacity: p
        scale: Motion.scaleAt(reveal.value)
        transformOrigin: Item.Top
        visible: opacity > 0

        Surface {
            anchors.fill: parent
            material: Theme.material.regular
            radius: Theme.radius.xl
            outline: Theme.outline
            sheen: Theme.sheen
            solid: gamerFade.value
        }

        // El anillo del activo: una sola caja que viaja de una miniatura a
        // otra (un cambio de workspace con la tira abierta).
        Spring {
            id: ringX

            objectName: "overview.ring"
            token: Motion.snappy
            to: win.activeX
        }
        Rectangle {
            x: ringX.value
            y: win.pad
            width: win.boxW
            height: win.boxH
            z: 10
            radius: win.boxRadius
            color: "transparent"
            border.width: win.ring
            border.color: Theme.accent
            opacity: win.hasActive ? 1 : 0
            visible: win.hasActive
        }

        Repeater {
            model: rows

            delegate: Pressable {
                id: cell

                required property int wsId
                required property string addresses
                required property bool alive
                required property real targetX

                readonly property var addressList: addresses === "" ? [] : addresses.split("\n")
                readonly property bool active: wsId === win.activeId

                x: px.running ? px.value : Math.round(px.value)
                y: win.pad
                width: win.boxW
                height: win.boxH
                radius: win.boxRadius
                padding: 0
                opacity: presence.value
                enabled: alive && win.on
                onClicked: Services.Workspaces.goTo(wsId)

                // Nace donde va a quedar, con los vecinos haciéndole lugar.
                // Con la tira cerrada, directo a su lugar y a pleno.
                Component.onCompleted: {
                    px.jump(targetX);
                    presence.jump(win.shown ? 0 : 1);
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
                    // Diferido: sacar la fila destruye este item. Una
                    // función por fila (Qt.callLater junta las llamadas a la
                    // misma función en el mismo tick).
                    onSettled: {
                        if (!cell.alive) {
                            const id = cell.wsId;
                            Qt.callLater(() => win.drop(id));
                        }
                    }
                }

                ClippingRectangle {
                    anchors.fill: parent
                    anchors.margins: win.ring
                    radius: Math.max(0, cell.radius - win.ring)
                    color: "transparent"

                    WorkspaceTile {
                        anchors.centerIn: parent
                        width: win.tileW
                        height: win.tileH
                        wsId: cell.wsId
                        addresses: cell.addressList
                        active: cell.active
                        screenName: win.outName
                        screenSize: win.screen ? Qt.size(win.screen.width, win.screen.height) : Qt.size(0, 0)
                        dpr: win.screen?.devicePixelRatio ?? 1
                        capturing: win.shown && cell.alive
                    }
                }
            }
        }
    }
}
