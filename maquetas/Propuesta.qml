pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.configuracion
import qs.i18n
import qs.motion
import qs.notifs
import qs.services as Services
import qs.theme
import qs.ui

// Propuesta de pastilla dividida (Ferox 2026-11-19): la pastilla en tres
// partes equilibradas. No reemplaza a la MaquetaA: es otra ventana que se
// elige con SHELL_PROPUESTA o `ipc call propuesta set a|b` (ver Propuestas).
//
//   izquierda  baterías (auriculares, mouse) y workspaces
//   centro     hora y fecha, campana con número y el clima (click: horas)
//   derecha    volumen compacto (ícono + valor; el slider, al pasar el
//              mouse), subtítulos, cafeína, ajustes y apagado
//
// Variante "a": tres pastillas separadas con aire entre ellas.
// Variante "b": una sola pastilla con divisiones internas sutiles.
//
// Dos estados: expandida (todo a la vista, como la pastilla revelada) y
// colapsada (la compacta: workspaces, hora con fecha corta y clima; el
// volumen, y subtítulos o cafeína solo si están prendidos; la campana solo con
// no leídas). Expande el mouse encima, Super no (no está cableada), un popup
// abierto o `pinned`. La hora queda siempre en el centro del monitor; con la
// pastilla colapsada los costados miden lo que tienen (como la compacta de la
// A, no es simétrica) y expandida los dos costados se igualan.
PanelWindow {
    id: win

    required property PropuestaDatos datos
    required property FakeData fake
    property string variant: "a"
    property bool shown: false
    property bool pinned: false

    readonly property bool tres: variant === "a"
    readonly property bool anyPopup: cal.open || clima.open || notif.open || pow.open
    property bool volOpen: false
    readonly property bool calendarioAbierto: cal.open
    readonly property bool climaAbierto: clima.open
    readonly property bool expanded: shown && (hover.hovered || linger || pinned || anyPopup || volOpen)
    property bool linger: false

    // Geometría.
    readonly property int edgeGap: Theme.space.xs
    readonly property int sectionGap: Theme.space.sm
    readonly property real p: Math.max(0, Math.min(1, reveal.value))
    readonly property real pillH: 36 + 4 * p
    readonly property real phSide: Theme.space.xs + 2
    readonly property real phCenter: Theme.space.sm
    readonly property real cx: width / 2
    readonly property real btnY: edgeGap + (pillH - Theme.hitTarget) / 2

    // Lo que miden los contenidos (sin el aire de atrás del último).
    readonly property real lNat: Math.max(0, lRow.width - Theme.space.xs)
    readonly property real cNat: Math.max(0, cRow.width - Theme.space.xs)
    readonly property real rNat: Math.max(0, rRow.width - Theme.space.xs)
    readonly property real side: Math.max(lNat, rNat)
    readonly property real lIn: lNat + (side - lNat) * p
    readonly property real rIn: rNat + (side - rNat) * p
    readonly property real lW: lIn + phSide * 2
    readonly property real rW: rIn + phSide * 2
    readonly property real cW: cNat + phCenter * 2
    readonly property real between: tres ? sectionGap : 0
    readonly property real cX: Math.round(cx - cW / 2)
    readonly property real lX: Math.round(cX - between - lW)
    readonly property real rX: Math.round(cX + cW + between)
    readonly property real totalX: lX
    readonly property real totalW: rX + rW - lX

    visible: shown || presence.running
    color: "transparent"
    implicitWidth: 1400
    implicitHeight: 660
    exclusionMode: ExclusionMode.Ignore
    anchors.top: true
    WlrLayershell.namespace: "shell-maqueta"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: anyPopup ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    mask: Region {
        item: win.shown ? zone : null
        regions: [cal.region, clima.region, notif.region, pow.region, vol.region]
    }

    // Para sacar capturas (Propuestas: `propuesta capturar RUTA`).
    function capturar(path: string) {
        body.grabToImage(r => r.saveToFile(path));
    }
    function cerrarTodo() {
        cal.open = false;
        clima.open = false;
        pow.open = false;
        if (Notifs.panelOpen)
            Notifs.hidePanel();
    }
    // Abre uno y cierra los otros (los popups no conviven).
    function abrir(name: string) {
        const was = { calendario: cal.open, clima: clima.open, apagado: pow.open, notifs: notif.open }[name];
        cerrarTodo();
        if (was)
            return;
        if (name === "calendario")
            cal.open = true;
        else if (name === "clima")
            clima.open = true;
        else if (name === "apagado")
            pow.open = true;
        else if (name === "notifs")
            Notifs.showPanel(win.screen.name);
    }

    Spring {
        id: reveal
        token: win.expanded ? Motion.smooth : Motion.smoothExit
        to: win.expanded ? 1 : 0
    }
    Spring {
        id: presence
        token: win.shown ? Motion.gentle : Motion.gentleExit
        to: win.shown ? 1 : 0
        fade: true
    }
    Timer {
        id: lingerTimer
        interval: Motion.lingerMs
        onTriggered: win.linger = false
    }
    Timer {
        id: volTimer
        interval: Motion.lingerMs
        onTriggered: win.volOpen = false
    }

    HyprlandFocusGrab {
        windows: [win]
        active: win.anyPopup
        onCleared: win.cerrarTodo()
    }

    // Cada pieza, con su lugar en la fila: entra y sale por resorte (ancho y
    // opacidad), así los vecinos se corren sin saltos.
    component Slot: Item {
        id: slot

        property bool on: true
        default property alias content: holder.data
        readonly property real show: Math.max(0, Math.min(1, sp.value))

        Spring {
            id: sp
            token: Motion.smooth
            to: slot.on ? 1 : 0
            fade: true
        }
        width: (holder.childrenRect.width + Theme.space.xs) * show
        height: Theme.hitTarget
        opacity: show * show
        visible: show > 0.001
        clip: show < 0.999

        Item {
            id: holder
            height: parent.height
        }
    }

    Item {
        id: body

        anchors.fill: parent
        opacity: Math.max(0, Math.min(1, presence.value))
        focus: win.anyPopup
        Keys.onEscapePressed: win.cerrarTodo()

        HoverHandler {
            id: hover
            onHoveredChanged: {
                if (hovered) {
                    lingerTimer.stop();
                    win.linger = true;
                } else {
                    lingerTimer.restart();
                }
            }
        }

        // Lo que recibe el mouse: el rectángulo de las pastillas.
        Item {
            id: zone

            x: win.totalX - Theme.space.xs
            y: 0
            width: win.totalW + Theme.space.xs * 2
            height: win.edgeGap + win.pillH + Theme.space.xs
        }

        // --- El vidrio ---------------------------------------------------------
        Repeater {
            model: win.tres ? [0, 1, 2] : [0]

            Surface {
                required property int modelData

                x: win.tres ? (modelData === 0 ? win.lX : modelData === 1 ? win.cX : win.rX) : win.totalX
                y: win.edgeGap
                width: win.tres ? (modelData === 0 ? win.lW : modelData === 1 ? win.cW : win.rW) : win.totalW
                height: win.pillH
                radius: height / 2
                material: Theme.mix(Theme.material.thin, Theme.material.regular, win.p)
                outline: Theme.outline
                sheen: Theme.sheen
            }
        }
        // Divisiones internas de la B: cortas y apenas visibles, en el borde
        // entre una parte y la otra.
        Repeater {
            model: win.tres ? [] : [win.lX + win.lW, win.cX + win.cW]

            Rectangle {
                required property real modelData

                x: Math.round(modelData)
                y: win.edgeGap + (win.pillH - height) / 2
                width: 1
                height: Math.round(win.pillH * 0.45)
                color: Theme.divider
            }
        }

        // --- Izquierda: baterías y workspaces -----------------------------------
        Row {
            id: lRow

            x: Math.round(win.lX + win.phSide + (win.lIn - win.lNat) / 2)
            y: win.btnY

            Slot {
                on: win.expanded && win.datos.baterias.length > 0
                BatteryDevice {
                    dev: win.datos.baterias[0] ?? null
                    shown: true
                    width: implicitWidth
                    height: Theme.hitTarget
                }
            }
            Slot {
                on: win.expanded && win.datos.baterias.length > 1
                BatteryDevice {
                    dev: win.datos.baterias[1] ?? null
                    shown: true
                    width: implicitWidth
                    height: Theme.hitTarget
                }
            }
            Slot {
                Workspaces {
                    items: win.datos.workspaces ?? Services.Workspaces.of(win.screen.name).shown
                    current: win.datos.demo ? win.datos.workspaceActivo : Services.Workspaces.of(win.screen.name).active
                    onPicked: id => {
                        if (!win.datos.demo)
                            Services.Workspaces.goTo(id);
                    }
                    width: implicitWidth
                    height: Theme.hitTarget
                }
            }
        }

        // --- Centro: hora, campana, clima ----------------------------------------
        Row {
            id: cRow

            x: Math.round(win.cX + win.phCenter)
            y: win.btnY

            Slot {
                Pressable {
                    id: clockBtn

                    readonly property real clockW: compactClock.implicitWidth + (fullClock.implicitWidth - compactClock.implicitWidth) * win.p

                    objectName: "reloj"
                    width: clockW + Theme.space.sm * 2
                    height: Theme.hitTarget
                    radius: height / 2
                    padding: 0
                    onClicked: win.abrir("calendario")

                    Clock {
                        id: fullClock

                        fake: win.fake
                        x: Theme.space.sm
                        y: (parent.height - height) / 2
                        width: implicitWidth
                        height: implicitHeight
                        opacity: win.p
                    }
                    Clock {
                        id: compactClock

                        fake: win.fake
                        compact: true
                        x: Theme.space.sm
                        y: (parent.height - height) / 2
                        width: implicitWidth
                        height: implicitHeight
                        opacity: 1 - win.p
                    }
                }
            }
            Slot {
                on: win.expanded || win.datos.sinLeer > 0 || win.datos.noMolestar
                CampanaChip {
                    id: bellBtn

                    datos: win.datos
                    panelOpen: notif.open
                    width: implicitWidth
                    height: Theme.hitTarget
                    onClicked: win.abrir("notifs")
                }
            }
            Slot {
                ClimaChip {
                    id: climaBtn

                    datos: win.datos
                    wide: win.p
                    popupOpen: clima.open
                    width: implicitWidth
                    height: Theme.hitTarget
                    onClicked: win.abrir("clima")
                }
            }
        }

        // --- Derecha: volumen, subtítulos, cafeína, ajustes, apagado -------------
        Row {
            id: rRow

            x: Math.round(win.rX + win.phSide + (win.rIn - win.rNat) / 2)
            y: win.btnY

            Slot {
                VolumenChip {
                    id: volBtn

                    datos: win.datos
                    width: implicitWidth
                    height: Theme.hitTarget
                    onOverChanged: {
                        if (over) {
                            volTimer.stop();
                            win.volOpen = true;
                        } else if (!vol.over) {
                            volTimer.restart();
                        }
                    }
                }
            }
            Slot {
                on: win.expanded || win.datos.subtitulos
                IconButton {
                    icon: "subtitulos"
                    objectName: "subtitulos"
                    checked: win.datos.subtitulos
                    onClicked: win.datos.alternarSubtitulos()
                }
            }
            Slot {
                on: win.expanded || win.datos.cafeina
                IconButton {
                    icon: "coffee"
                    objectName: "cafeina"
                    checked: win.datos.cafeina
                    onClicked: win.datos.alternarCafeina()
                }
            }
            Slot {
                on: win.expanded
                IconButton {
                    icon: "settings"
                    objectName: "ajustes"
                    onClicked: {
                        if (!win.datos.demo)
                            Configuracion.toggle(win.screen.name);
                    }
                }
            }
            Slot {
                on: win.expanded
                IconButton {
                    id: powBtn

                    icon: "power"
                    objectName: "apagado"
                    checked: pow.open
                    onClicked: win.abrir("apagado")
                }
            }
        }

        // --- Popups -----------------------------------------------------------------
        // Cuelgan debajo de la pastilla: el aire de abajo del botón más `sm`.
        Calendar {
            id: cal

            origin: clockBtn
            today: win.fake.clock.date
            register: false
            gap: (win.pillH - Theme.hitTarget) / 2 + Theme.space.sm
        }
        ClimaPopup {
            id: clima

            origin: climaBtn
            datos: win.datos
            gap: (win.pillH - Theme.hitTarget) / 2 + Theme.space.sm
        }
        NotifPanel {
            id: notif

            origin: bellBtn
            open: Notifs.panelOpen && Notifs.panelScreen === win.screen.name
            gap: (win.pillH - Theme.hitTarget) / 2 + Theme.space.sm
        }
        VolumenPopup {
            id: vol

            origin: volBtn
            datos: win.datos
            open: win.volOpen && !win.anyPopup
            gap: (win.pillH - Theme.hitTarget) / 2 + Theme.space.xs
            onOverChanged: {
                if (over) {
                    volTimer.stop();
                    win.volOpen = true;
                } else if (!volBtn.over) {
                    volTimer.restart();
                }
            }
        }
        Popup {
            id: pow

            origin: powBtn
            edge: Qt.BottomEdge
            material: Theme.material.regular
            radius: Theme.radius.lg
            padding: Theme.space.xs
            gap: (win.pillH - Theme.hitTarget) / 2 + Theme.space.sm

            Column {
                Repeater {
                    model: [
                        { action: "apagar", label: I18n.tr("Shut down"), icon: "power" },
                        { action: "reiniciar", label: I18n.tr("Restart"), icon: "restart" },
                        { action: "salir", label: I18n.tr("Log out"), icon: "logout" }
                    ]

                    Pressable {
                        required property var modelData

                        width: Theme.space.xxl * 5
                        height: Theme.hitTarget
                        radius: Theme.radius.md
                        onClicked: {
                            pow.open = false;
                            if (!win.datos.demo)
                                Services.Power.run(modelData.action);
                        }

                        Icon {
                            x: Theme.space.sm
                            y: (parent.height - height) / 2
                            name: modelData.icon
                        }
                        Text {
                            x: Theme.space.sm + Theme.space.lg + Theme.space.sm
                            y: (parent.height - height) / 2
                            text: modelData.label
                            font: Theme.type.body
                            color: Theme.text
                            renderType: Theme.textRenderType
                        }
                    }
                }
            }
        }
    }
}
