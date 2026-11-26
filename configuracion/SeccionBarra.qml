pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.i18n
import qs.motion
import qs.theme
import qs.ui
import qs.services as Services

// "Barra": arriba qué pastilla se edita, en dos pestañas con sus monitores
// (la del principal o las de los laterales, Ferox 2026-10-09: cada una con
// lo suyo; Configuracion.barProfile) y el botón de copiar las piezas y el
// orden del principal a las laterales; después la vista previa de esa
// pastilla, con la hora en el centro y cada pieza en su lugar (al prenderla,
// apagarla o moverla, se corre con `snappy`; la fila con el mouse encima se
// marca en el esquema). Debajo las piezas en su orden, de izquierda a
// derecha, con flechas para moverlas (la hora no se mueve: es el ancla, va
// en el centro del monitor) y su interruptor; la forma (modo y repliegue);
// el monitor principal; y el comportamiento (mantener Super la despliega).
// Todo vive en Services.Ajustes. Toda la fila es la zona de click.
Flickable {
    id: root

    readonly property var symbols: ({
            workspaces: "space_dashboard",
            reloj: "schedule",
            notebook: "laptop",
            cafeina: "coffee",
            bandeja: "expand_circle_down",
            campanita: "notifications",
            bateria: "battery_5_bar",
            volumen: "volume_up",
            subtitulos: "closed_caption",
            ajustes: "settings",
            apagado: "power_settings_new"
        })
    readonly property var behaviorSymbols: ({
            superPeek: "keyboard_command_key"
        })
    readonly property var modeLabels: ({
            flotante: I18n.tr("Floating"),
            reservada: I18n.tr("Reserved"),
            muesca: I18n.tr("Notch")
        })
    readonly property var modeDetails: ({
            flotante: I18n.tr("Over the windows"),
            reservada: I18n.tr("Windows start below it"),
            muesca: I18n.tr("Stuck to the top, reserves its strip")
        })
    readonly property var collapseLabels: ({
            rayita: I18n.tr("Line"),
            compacta: I18n.tr("Compact"),
            nada: I18n.tr("Nothing")
        })
    readonly property var collapseDetails: ({
            rayita: I18n.tr("A glass line at the top"),
            compacta: I18n.tr("Workspaces, time and short date"),
            nada: I18n.tr("Hides; the mouse at the top brings it back")
        })

    // La pastilla que se edita (la misma en todas las ventanas).
    readonly property string profile: Configuracion.barProfile
    readonly property bool lateral: profile === "laterales"
    readonly property var laterals: Services.Ajustes.lateralScreenNames
    // Los monitores de cada perfil, para las pestañas y la vista previa.
    function screensOf(p: string): string {
        if (p === "principal")
            return Services.Ajustes.mainScreenName;
        return laterals.length > 0 ? laterals.join(" · ") : I18n.tr("None connected");
    }
    readonly property var order: Services.Ajustes.barOrder(profile)
    // La fila con el mouse encima: su pieza se marca en el esquema.
    property string hoveredPiece: ""

    contentWidth: width
    contentHeight: column.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    // --- El esquema: dónde va cada pieza, desde el centro de la hora ------

    readonly property int tileW: Theme.space.lg + Theme.space.xs
    readonly property int sketchGap: Theme.space.xs
    function natural(n: string): real {
        return n === "workspaces" ? tileW * 3 + Theme.space.xs * 2 + Theme.space.sm * 2 : n === "reloj" ? sketchClock.implicitWidth + Theme.space.md * 2 : Theme.hitTarget;
    }
    function shownIn(n: string): bool {
        return Services.Ajustes.barPiece(profile, n);
    }
    // nombre → borde izquierdo, medido desde el centro de la hora; y los
    // dos extremos de lo que se ve.
    readonly property var sketch: {
        const at = {};
        const clockAt = Math.max(0, order.indexOf("reloj"));
        const half = natural("reloj") / 2;
        at.reloj = -half;
        let x = -half;
        for (let i = clockAt - 1; i >= 0; i--) {
            const n = order[i];
            const w = shownIn(n) ? natural(n) : 0;
            if (w > 0)
                x -= sketchGap;
            x -= w;
            at[n] = x;
        }
        const left = x;
        x = half;
        for (let i = clockAt + 1; i < order.length; i++) {
            const n = order[i];
            const w = shownIn(n) ? natural(n) : 0;
            if (w > 0)
                x += sketchGap;
            at[n] = x;
            x += w;
        }
        return { at: at, left: left, right: x };
    }

    Column {
        id: column

        width: root.width
        spacing: Theme.space.xl

        // --- Qué pastilla ------------------------------------------------

        Tarjeta {
            width: column.width
            title: I18n.tr("Which pill you're editing")
            note: I18n.tr("Each with its own pieces, order and shape")
            inset: Theme.space.xs

            Pestanas {
                width: parent.width
            }
            Fila {
                width: parent.width
                divider: true
                symbol: "content_copy"
                name: root.lateral ? I18n.tr("Copy from the main one") : I18n.tr("Copy to the side ones")
                detail: root.laterals.length === 0 ? I18n.tr("No other displays connected") : root.lateral ? I18n.tr("The main one's pieces and order; the shape stays") : I18n.tr("Give the side ones these pieces and this order")

                BotonTexto {
                    objectName: "barra.copiar"
                    symbol: "content_copy"
                    label: I18n.tr("Copy")
                    enabled: root.laterals.length > 0
                    onClicked: Services.Ajustes.copyBar("principal", "laterales")
                }
            }
        }

        // --- El esquema -------------------------------------------------

        Tarjeta {
            width: column.width
            title: root.lateral ? I18n.tr("Preview · Side") : I18n.tr("Preview · Main")
            note: root.screensOf(root.profile)
            inset: Theme.space.lg

            Item {
                id: stage

                readonly property real cx: Math.round(width / 2)
                readonly property real shift: pillShift.value

                width: parent.width
                height: Theme.hitTarget * 2 + Theme.space.lg

                // La pastilla va centrada (Ferox 2026-10-09): la hora se corre
                // la mitad de lo que un lado le saca al otro.
                Spring {
                    id: pillShift
                    token: Motion.snappy
                    to: -(root.sketch.left + root.sketch.right) / 2
                }
                Spring {
                    id: pillLeft
                    token: Motion.snappy
                    to: root.sketch.left - Theme.space.md
                }
                Spring {
                    id: pillRight
                    token: Motion.snappy
                    to: root.sketch.right + Theme.space.md
                }
                Rectangle {
                    x: stage.cx + stage.shift + pillLeft.value
                    y: Theme.space.sm
                    width: pillRight.value - pillLeft.value
                    height: Theme.hitTarget + Theme.space.xs
                    radius: height / 2
                    color: Theme.material.thick
                    border.width: Theme.outlineWidth
                    border.color: Theme.outline
                }

                Repeater {
                    model: Services.Ajustes.barOrderDefault

                    Pieza {
                        required property string modelData

                        piece: modelData
                        y: Theme.space.sm + Theme.space.xs / 2
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    text: I18n.tr("The pill is centered on the display · volume and power show up on hover")
                    font: Theme.type.caption
                    color: Theme.textDisabled
                    renderType: Theme.textRenderType
                }
            }
        }

        // --- Piezas -----------------------------------------------------

        Tarjeta {
            width: column.width
            title: I18n.tr("Pieces")
            note: I18n.tr("Left to right; the arrows move them")

            Item {
                id: rows

                readonly property real rowH: Theme.hitTarget + Theme.space.lg

                width: column.width
                height: rowH * Services.Ajustes.barOrderDefault.length

                Repeater {
                    model: Services.Ajustes.barOrderDefault

                    Fila {
                        id: row

                        required property string modelData
                        readonly property int at: root.order.indexOf(modelData)
                        readonly property bool fixed: modelData === "reloj"

                        Spring {
                            id: rowY
                            token: Motion.snappy
                            to: row.at * rows.rowH
                        }

                        y: rowY.value
                        width: rows.width
                        height: rows.rowH
                        divider: at > 0
                        symbol: root.symbols[modelData] ?? ""
                        name: fixed ? I18n.tr("Time and date") : Services.Ajustes.pillLabels[modelData] ?? modelData
                        detail: fixed ? I18n.tr("Always, in the center") : Services.Ajustes.pillDetails[modelData] ?? ""
                        interactive: !fixed
                        onActivated: Services.Ajustes.setBarPiece(root.profile, modelData, !root.shownIn(modelData))
                        onHoveredChanged: {
                            if (hovered)
                                root.hoveredPiece = modelData;
                            else if (root.hoveredPiece === modelData)
                                root.hoveredPiece = "";
                        }

                        Row {
                            spacing: Theme.space.sm
                            visible: !row.fixed

                            Flecha {
                                anchors.verticalCenter: parent.verticalCenter
                                objectName: `barra.${row.modelData}.antes`
                                symbol: "arrow_upward"
                                enabled: row.at > 0
                                onClicked: Services.Ajustes.moveBarPiece(root.profile, row.modelData, -1)
                            }
                            Flecha {
                                anchors.verticalCenter: parent.verticalCenter
                                objectName: `barra.${row.modelData}.despues`
                                symbol: "arrow_downward"
                                enabled: row.at < root.order.length - 1
                                onClicked: Services.Ajustes.moveBarPiece(root.profile, row.modelData, 1)
                            }
                            Interruptor {
                                anchors.verticalCenter: parent.verticalCenter
                                objectName: `barra.${row.modelData}`
                                checked: root.shownIn(row.modelData)
                                onToggled: on => Services.Ajustes.setBarPiece(root.profile, row.modelData, on)
                            }
                        }
                    }
                }
            }
        }

        // --- Forma ------------------------------------------------------

        Tarjeta {
            width: column.width
            title: I18n.tr("Shape")

            Fila {
                width: column.width
                symbol: "view_agenda"
                name: I18n.tr("Mode")
                detail: root.modeDetails[Services.Ajustes.barMode(root.profile)] ?? ""

                Opciones {
                    objectName: "barra.modo"
                    options: Services.Ajustes.barModes
                    labels: root.modeLabels
                    current: Services.Ajustes.barMode(root.profile)
                    onPicked: name => Services.Ajustes.setBarMode(root.profile, name)
                }
            }
            Fila {
                id: collapseRow

                readonly property bool floats: Services.Ajustes.barMode(root.profile) === "flotante"

                width: column.width
                divider: true
                symbol: "unfold_less"
                name: I18n.tr("When a window covers it")
                detail: floats ? root.collapseDetails[Services.Ajustes.barCollapse(root.profile)] ?? "" : I18n.tr("Floating only")

                Opciones {
                    objectName: "barra.repliegue"
                    enabled: collapseRow.floats
                    options: Services.Ajustes.barCollapses
                    labels: root.collapseLabels
                    current: Services.Ajustes.barCollapse(root.profile)
                    onPicked: name => Services.Ajustes.setBarCollapse(root.profile, name)
                }
            }
            Fila {
                width: column.width
                divider: true
                symbol: "restart_alt"
                name: I18n.tr("Reset")
                detail: (root.profile === "principal" ? I18n.tr("The main one's pieces, order and shape back to default") : I18n.tr("The side ones' pieces, order and shape back to default"))

                BotonTexto {
                    objectName: "barra.restablecer"
                    label: I18n.tr("Reset")
                    onClicked: Services.Ajustes.resetBar(root.profile)
                }
            }
        }

        // --- Monitor principal --------------------------------------------

        Tarjeta {
            width: column.width
            title: I18n.tr("Main display")
            note: I18n.tr("The one with the main pill (notifications are in Behavior)")

            Fila {
                readonly property string fallback: Quickshell.env("SHELL_MAIN_OUTPUT") || (Quickshell.screens[0]?.name ?? "")

                width: column.width
                symbol: "desktop_windows"
                name: I18n.tr("Display")
                detail: Services.Ajustes.mainOutput === "" ? I18n.tr("Automatic: {name}", { name: fallback }) : Services.Ajustes.mainOutput

                Opciones {
                    objectName: "barra.principal"
                    options: [""].concat(Quickshell.screens.map(s => s.name))
                    labels: ({ "": I18n.tr("Automatic") })
                    current: Services.Ajustes.mainOutput
                    onPicked: name => Services.Ajustes.setMainOutput(name)
                }
            }
        }

        // --- Comportamiento ---------------------------------------------

        Tarjeta {
            width: column.width
            title: I18n.tr("Behavior")

            Repeater {
                model: Services.Ajustes.behaviorNames

                Fila {
                    id: brow

                    required property string modelData
                    required property int index

                    width: column.width
                    divider: index > 0
                    symbol: root.behaviorSymbols[modelData] ?? "tune"
                    name: Services.Ajustes.behaviorLabels[modelData] ?? modelData
                    detail: Services.Ajustes.behaviorDetails[modelData] ?? ""
                    interactive: true
                    onActivated: Services.Ajustes.setBehavior(modelData, !Services.Ajustes.behavior(modelData))

                    Interruptor {
                        objectName: `barra.${brow.modelData}`
                        checked: Services.Ajustes.behavior(brow.modelData)
                        onToggled: on => Services.Ajustes.setBehavior(brow.modelData, on)
                    }
                }
            }
        }
    }

    // Para medir el reloj del esquema.
    Text {
        id: sketchClock

        visible: false
        text: `${Services.Time.time}  ${Services.Time.date}`
        font: Theme.type.label
    }

    // Una pieza del esquema, en su lugar (desde el centro de la hora): al
    // apagarla su ancho se cierra y al moverla viaja, con `snappy`. Las que
    // solo salen al pasar el mouse van atenuadas.
    component Pieza: Item {
        id: pz

        property string piece
        readonly property bool on: root.shownIn(pz.piece)
        readonly property real natural: root.natural(pz.piece)
        readonly property bool hoverOnly: pz.piece === "bateria" || pz.piece === "volumen" || pz.piece === "subtitulos" || pz.piece === "ajustes" || pz.piece === "apagado"

        Spring {
            id: shown
            token: pz.on ? Motion.snappy : Motion.snappyExit
            to: pz.on ? 1 : 0
        }
        Spring {
            id: slot
            token: Motion.snappy
            to: root.sketch.at[pz.piece] ?? 0
        }
        Spring {
            id: mark
            token: Motion.snappy
            to: root.hoveredPiece === pz.piece ? 1 : 0
            fade: true
        }

        // Del lado izquierdo de la hora, lo que se cierra es el borde de
        // afuera: el de adentro queda junto a la vecina.
        readonly property bool leftSide: root.order.indexOf(pz.piece) < root.order.indexOf("reloj")
        x: stage.cx + stage.shift + slot.value + (leftSide ? pz.natural * (1 - shown.value) : 0)
        width: Math.max(0, pz.natural * shown.value)
        height: Theme.hitTarget
        clip: true

        Item {
            anchors.centerIn: parent
            width: pz.natural
            height: parent.height
            opacity: Math.max(0, Math.min(1, shown.value)) * (pz.hoverOnly ? Theme.mutedOpacity : 1)

            Rectangle {
                anchors.fill: parent
                anchors.margins: Theme.space.xs / 2
                radius: Theme.radius.sm
                color: Theme.activeFill
                opacity: mark.value
            }
            Row {
                anchors.centerIn: parent
                spacing: Theme.space.xs
                visible: pz.piece === "workspaces"

                Repeater {
                    model: 3

                    Rectangle {
                        required property int index

                        width: root.tileW
                        height: width
                        radius: Theme.radius.xs
                        color: index === 0 ? Theme.activeFill : Theme.tile
                    }
                }
            }
            Text {
                anchors.centerIn: parent
                visible: pz.piece === "reloj"
                text: sketchClock.text
                font: Theme.type.label
                color: Theme.text
                renderType: Theme.textRenderType
            }
            Simbolo {
                anchors.centerIn: parent
                name: root.symbols[pz.piece] ?? ""
                size: Theme.space.lg + Theme.space.xs
                color: pz.piece === "campanita" ? Theme.accent : Theme.text
                visible: pz.piece !== "workspaces" && pz.piece !== "reloj"
            }
        }
    }

    // Las pestañas de los perfiles: el nombre y sus monitores; la elegida,
    // llena del acento, que viaja de una a otra con `snappy`.
    component Pestanas: Item {
        id: tabs

        readonly property var names: Services.Ajustes.barProfiles
        readonly property real tabW: width / Math.max(1, names.length)

        height: Theme.hitTarget * 2

        Spring {
            id: tabX
            token: Motion.snappy
            to: Math.max(0, tabs.names.indexOf(root.profile)) * tabs.tabW
        }
        Rectangle {
            x: tabX.value
            width: tabs.tabW
            height: tabs.height
            radius: Theme.radius.md - Theme.space.xs
            color: Theme.accent
        }

        Repeater {
            model: tabs.names

            Pressable {
                id: tab

                required property string modelData
                required property int index
                readonly property bool selected: root.profile === modelData

                Spring {
                    id: sel
                    token: Motion.snappy
                    to: tab.selected ? 1 : 0
                    fade: true
                }

                objectName: `barra.perfil.${modelData}`
                x: index * tabs.tabW
                width: tabs.tabW
                height: tabs.height
                radius: Theme.radius.md - Theme.space.xs
                padding: 0
                onClicked: Configuracion.barProfile = modelData

                Column {
                    anchors.centerIn: parent
                    spacing: Theme.space.xs / 2

                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: Theme.space.sm

                        Simbolo {
                            anchors.verticalCenter: parent.verticalCenter
                            name: tab.modelData === "principal" ? "desktop_windows" : "view_week"
                            size: Theme.space.lg + Theme.space.xs
                            color: Theme.mix(Theme.text, Theme.accentText, sel.value)
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Services.Ajustes.barProfileLabels[tab.modelData] ?? tab.modelData
                            font: Theme.type.label
                            color: Theme.mix(Theme.text, Theme.accentText, sel.value)
                            renderType: Theme.textRenderType
                        }
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: root.screensOf(tab.modelData)
                        font: Theme.type.caption
                        color: Theme.mix(Theme.textMuted, Theme.accentText, sel.value)
                        renderType: Theme.textRenderType
                    }
                }
            }
        }
    }

    // Una flecha chica para mover una pieza.
    component Flecha: Pressable {
        id: fl

        property string symbol

        width: Theme.hitTarget
        height: Theme.hitTarget
        radius: height / 2
        padding: 0
        opacity: enabled ? 1 : Theme.mutedOpacity

        Simbolo {
            anchors.centerIn: parent
            name: fl.symbol
            size: Theme.space.lg + Theme.space.xs
            color: fl.enabled ? Theme.text : Theme.textDisabled
        }
    }
}
