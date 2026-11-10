pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import qs.motion
import qs.theme
import qs.ui
import qs.services as Services

// La vista de workspaces en un monitor (Overview): una capa Top de borde a
// borde (namespace shell-overview, con el blur de ^shell-.*$), mapeada desde
// el arranque, transparente y sin input hasta que Overview se abre acá
// (Overview.screenName). Entra con fade y escala 0,96 → 1 (`gentle`), sale con
// `gentleExit`; el velo de atrás (Theme.veil) acompaña al mismo resorte.
//
// Arriba, el panel de vidrio con una miniatura por workspace del monitor
// (Overview.workspaceIds), con la proporción del monitor y en grilla de 1 a
// Theme.overviewMaxRows filas: la que dé miniaturas más grandes. Las ventanas
// van en su lugar y con su contenido en vivo (ScreencopyView, que captura solo
// con la vista a la vista: cerrada, captureSource en null y cero costo). Las
// ventanas son un Repeater sobre Hyprland.toplevels, un delegado por ventana
// que vive siempre (cerrado, invisible y sin captura): abrir no crea nada.
// El activo lleva el acento; click en una miniatura va a ese workspace y la
// vista sigue abierta (se cierra al soltar Super).
//
// Abajo, la franja de atajos de Super (Overview.atajos), chips "tecla ·
// nombre" que entran en filas del ancho del panel.
//
// En un monitor con una ventana a pantalla completa se desmapea: la capa Top
// queda debajo de ella y mapeada le saca a un juego el direct scanout.
PanelWindow {
    id: win

    readonly property bool here: Overview.screenName === screen.name
    readonly property string outName: screen ? screen.name : ""
    readonly property bool on: Overview.open && here
    readonly property bool shown: here && reveal.value > 0.001

    // El ancho del panel y de la franja; la grilla se acomoda adentro.
    readonly property real panelW: Math.round(screen.width * Theme.overviewWidth)
    readonly property real pad: Theme.space.lg
    readonly property real gap: Theme.space.md
    readonly property real stripPad: Theme.space.md
    readonly property bool hasStrip: Overview.atajos.length > 0
    readonly property real stripH: hasStrip ? strip.height : 0
    readonly property real stripGap: hasStrip ? Theme.space.md : 0

    // La grilla: cuántos, qué tamaño de miniatura y cuántas filas.
    readonly property int count: Overview.workspaceIds.length
    readonly property real aspect: screen.width / screen.height
    readonly property var fit: fitGrid(count, panelW - pad * 2, screen.height * Theme.overviewHeight - stripH - stripGap - pad * 2)
    readonly property real tileW: fit.w
    readonly property real tileH: fit.h
    readonly property real tileRadius: Theme.innerRadius(Theme.radius.xl, pad)
    // Lo que se achica la pantalla en la miniatura.
    readonly property real k: screen.width > 0 ? tileW / screen.width : 0

    function fitGrid(n: int, w: real, h: real): var {
        let best = { rows: 1, cols: Math.max(1, n), w: 0, h: 0 };
        if (n < 1 || w <= 0 || h <= 0)
            return best;
        for (let r = 1; r <= Math.min(n, Theme.overviewMaxRows); r++) {
            const c = Math.ceil(n / r);
            const tw = Math.min((w - (c - 1) * gap) / c, (h - (r - 1) * gap) / r * aspect);
            if (tw > best.w)
                best = { rows: r, cols: c, w: tw, h: 0 };
        }
        best.w = Math.floor(best.w);
        best.h = Math.floor(best.w / aspect);
        return best;
    }

    // La esquina de la miniatura `i` dentro del panel. Una última fila
    // incompleta queda centrada.
    function slotX(i: int): real {
        const r = Math.floor(i / fit.cols);
        const inRow = Math.min(fit.cols, count - r * fit.cols);
        const rowW = inRow * tileW + (inRow - 1) * gap;
        return Math.round((panelW - rowW) / 2) + (i % fit.cols) * (tileW + gap);
    }
    function slotY(i: int): real {
        return pad + Math.floor(i / fit.cols) * (tileH + gap);
    }

    visible: !Services.Clients.fullscreenOn(outName)
    color: "transparent"
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    // Abierta toma todo el input (un click en el velo no le llega a las
    // ventanas de abajo); cerrada, ninguno.
    mask: Region {
        item: win.on ? veil : null
    }
    WlrLayershell.namespace: "shell-overview"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Spring {
        id: reveal

        objectName: "overview." + win.screen.name
        token: win.on ? Motion.gentle : Motion.gentleExit
        to: win.on ? 1 : 0
        fade: true
    }
    // 0 = el vidrio de siempre, 1 = el sólido del modo gamer.
    Spring {
        id: gamerFade

        objectName: "overview.gamer"
        token: Services.Gamer.active ? Motion.smooth : Motion.smoothExit
        to: Services.Gamer.active ? 1 : 0
        fade: true
    }

    Rectangle {
        id: veil

        anchors.fill: parent
        color: Theme.veil
        opacity: Math.max(0, Math.min(1, reveal.value))
        visible: opacity > 0
    }

    Item {
        id: stage

        width: win.panelW
        height: panel.height + win.stripGap + win.stripH
        x: Math.round((win.width - width) / 2)
        y: Math.round((win.height - height) / 2) + Motion.offsetAt(reveal.value)
        opacity: Math.max(0, Math.min(1, reveal.value))
        scale: Motion.scaleAt(reveal.value)
        visible: opacity > 0

        Surface {
            id: panel

            width: parent.width
            height: win.fit.rows * win.tileH + (win.fit.rows - 1) * win.gap + win.pad * 2
            material: Theme.material.thick
            radius: Theme.radius.xl
            solid: gamerFade.value

            // Las miniaturas vacías: el monitor apagado, con su número.
            Repeater {
                model: Overview.workspaceIds

                delegate: Item {
                    id: tile

                    required property int index
                    required property int modelData

                    x: win.slotX(index)
                    y: win.slotY(index)
                    width: win.tileW
                    height: win.tileH

                    Rectangle {
                        anchors.fill: parent
                        radius: win.tileRadius
                        color: Theme.scrim
                    }
                }
            }

            // Las ventanas de los workspaces de esta pantalla, en su lugar.
            Repeater {
                model: Hyprland.toplevels

                delegate: Item {
                    id: tw

                    required property var modelData

                    readonly property var info: modelData.lastIpcObject
                    readonly property var mon: modelData.monitor
                    readonly property int slot: Overview.workspaceIds.indexOf(modelData.workspace?.id ?? -1)
                    readonly property bool placed: win.here && slot >= 0 && !!mon && mon.name === win.screen.name && !!info && !!info.at && !!info.size

                    // El rectángulo de la ventana en el monitor, recortado a
                    // él (una flotante puede sobresalir).
                    readonly property real rx: placed ? info.at[0] - mon.x : 0
                    readonly property real ry: placed ? info.at[1] - mon.y : 0
                    readonly property real rw: placed ? info.size[0] : 0
                    readonly property real rh: placed ? info.size[1] : 0
                    readonly property real cx0: Math.max(0, rx)
                    readonly property real cy0: Math.max(0, ry)
                    readonly property real cx1: Math.min(win.screen.width, rx + rw)
                    readonly property real cy1: Math.min(win.screen.height, ry + rh)
                    readonly property bool inside: placed && cx1 > cx0 && cy1 > cy0
                    readonly property real offX: Math.round(cx0 * win.k)
                    readonly property real offY: Math.round(cy0 * win.k)

                    x: (slot >= 0 ? win.slotX(slot) : 0) + offX
                    y: (slot >= 0 ? win.slotY(slot) : 0) + offY
                    width: Math.max(1, Math.round(cx1 * win.k) - offX)
                    height: Math.max(1, Math.round(cy1 * win.k) - offY)
                    // Las flotantes arriba de las que están en mosaico, y
                    // entre ellas la más reciente arriba.
                    z: (info?.floating ? 1000 : 0) - (info?.focusHistoryID ?? 0)
                    opacity: Math.max(0, Math.min(1, presence.value))
                    visible: opacity > 0

                    Spring {
                        id: presence

                        token: Motion.snappy
                        to: tw.inside ? 1 : 0
                        fade: true
                    }

                    ClippingRectangle {
                        anchors.fill: parent
                        radius: Theme.radius.xs
                        color: Theme.tile

                        ScreencopyView {
                            id: view

                            // Entera aunque la ventana sobresalga: el
                            // ClippingRectangle la recorta.
                            x: Math.round((tw.rx - tw.cx0) * win.k)
                            y: Math.round((tw.ry - tw.cy0) * win.k)
                            width: Math.round(tw.rw * win.k)
                            height: Math.round(tw.rh * win.k)
                            // Solo captura con la vista a la vista.
                            captureSource: win.shown && tw.inside ? tw.modelData.wayland : null
                            live: true
                            paintCursor: false
                            constraintSize: Qt.size(Math.ceil(width * win.screen.devicePixelRatio), Math.ceil(height * win.screen.devicePixelRatio))
                            opacity: ready.value

                            Spring {
                                id: ready

                                token: Motion.snappy
                                to: view.hasContent ? 1 : 0
                                fade: true
                            }
                        }
                    }
                }
            }

            // Encima de todo: el número, el acento del activo y el
            // hover y el click de cada miniatura. Las ventanas de abajo no
            // toman input, así que acá llega todo.
            Repeater {
                model: Overview.workspaceIds

                delegate: Item {
                    id: slotTop

                    required property int index
                    required property int modelData

                    readonly property bool active: Services.Workspaces.of(win.screen.name).active === modelData

                    x: win.slotX(index)
                    y: win.slotY(index)
                    width: win.tileW
                    height: win.tileH

                    Spring {
                        id: activeFade

                        token: Motion.snappy
                        to: slotTop.active ? 1 : 0
                        fade: true
                    }
                    Spring {
                        id: hoverFade

                        token: hover.hovered ? Motion.snappy : Motion.hoverLeave
                        to: hover.hovered ? 1 : 0
                        fade: true
                    }
                    Spring {
                        id: pressFade

                        token: tap.pressed ? Motion.snappy : Motion.snappyExit
                        to: tap.pressed ? 1 : 0
                        fade: true
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: win.tileRadius
                        color: Theme.hoverTint
                        opacity: Math.max(0, hoverFade.value)
                    }
                    Rectangle {
                        anchors.fill: parent
                        radius: win.tileRadius
                        color: Theme.pressTint
                        opacity: Math.max(0, pressFade.value)
                    }
                    Rectangle {
                        anchors.fill: parent
                        radius: win.tileRadius
                        color: "transparent"
                        border.color: Theme.accent
                        border.width: Theme.focusWidth
                        opacity: Math.max(0, Math.min(1, activeFade.value))
                    }

                    // El número del workspace; el del activo, sobre el acento.
                    Rectangle {
                        x: Theme.space.sm
                        y: Theme.space.sm
                        width: Math.max(height, label.implicitWidth + Theme.space.md)
                        height: label.implicitHeight + Theme.space.xs * 2
                        radius: height / 2
                        color: Theme.mix(Theme.scrim, Theme.accent, Math.max(0, Math.min(1, activeFade.value)))

                        Text {
                            id: label

                            anchors.centerIn: parent
                            text: slotTop.modelData
                            font: Theme.type.labelStrong
                            color: Theme.mix(Theme.text, Theme.accentText, Math.max(0, Math.min(1, activeFade.value)))
                            renderType: Theme.textRenderType
                        }
                    }

                    HoverHandler {
                        id: hover
                    }
                    TapHandler {
                        id: tap

                        onTapped: Services.Workspaces.goTo(slotTop.modelData)
                    }
                }
            }
        }

        // La franja de atajos de Super.
        Surface {
            id: strip

            y: panel.height + win.stripGap
            width: parent.width
            height: flow.height + win.stripPad * 2
            visible: win.hasStrip
            material: Theme.material.thin
            radius: Theme.innerRadius(Theme.radius.xl, win.pad) + win.stripPad
            solid: gamerFade.value

            Flow {
                id: flow

                x: win.stripPad
                y: win.stripPad
                width: parent.width - win.stripPad * 2
                spacing: Theme.space.sm

                // El título de la franja: los chips no repiten "Super +".
                Text {
                    height: implicitHeight + Theme.space.xs * 2
                    verticalAlignment: Text.AlignVCenter
                    text: "Super +"
                    font: Theme.type.labelStrong
                    color: Theme.text
                    renderType: Theme.textRenderType
                    rightPadding: Theme.space.xs
                }

                Repeater {
                    model: Overview.atajos

                    delegate: Rectangle {
                        id: chip

                        required property var modelData

                        // "Super + T" va como "T": el prefijo lo dice el
                        // título de la franja.
                        readonly property string keys: modelData.keys.replace(/^Super \+ /, "")

                        width: row.implicitWidth + Theme.space.md * 2
                        height: row.implicitHeight + Theme.space.xs * 2
                        radius: height / 2
                        color: Theme.tile

                        Row {
                            id: row

                            anchors.centerIn: parent
                            spacing: Theme.space.xs

                            Text {
                                text: chip.keys
                                font: Theme.type.labelStrong
                                color: Theme.textMuted
                                renderType: Theme.textRenderType
                            }
                            Text {
                                text: "·"
                                font: Theme.type.label
                                color: Theme.textMuted
                                renderType: Theme.textRenderType
                            }
                            Text {
                                text: chip.modelData.label
                                font: Theme.type.label
                                color: Theme.textMuted
                                renderType: Theme.textRenderType
                            }
                        }
                    }
                }
            }
        }
    }
}
