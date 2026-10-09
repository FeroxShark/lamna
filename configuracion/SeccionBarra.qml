pragma ComponentBehavior: Bound
import QtQuick
import qs.motion
import qs.theme
import qs.services as Services

// "Barra": arriba un esquema de la pastilla con las piezas que se ven
// (cada una entra y sale con `snappy` al prenderla o apagarla, y se marca
// al pasar el mouse por su fila); debajo las piezas (Services.Ajustes, en
// los tres monitores; la hora y la fecha no se sacan) y el comportamiento
// (mantener Super la despliega). Toda la fila es la zona de click.
Flickable {
    id: root

    readonly property var symbols: ({
            workspaces: "space_dashboard",
            bandeja: "expand_circle_down",
            campanita: "notifications",
            volumen: "volume_up",
            apagado: "power_settings_new"
        })
    readonly property var behaviorSymbols: ({
            superPeek: "keyboard_command_key"
        })
    // La fila con el mouse encima: su pieza se marca en el esquema.
    property string hoveredPiece: ""

    contentWidth: width
    contentHeight: column.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Column {
        id: column

        width: root.width
        spacing: Theme.space.xl

        // --- El esquema -------------------------------------------------

        Tarjeta {
            width: column.width
            inset: Theme.space.lg

            Item {
                width: parent.width
                height: Theme.hitTarget * 2 + Theme.space.lg

                Rectangle {
                    id: pill

                    anchors.horizontalCenter: parent.horizontalCenter
                    y: Theme.space.sm
                    width: pieces.width + Theme.space.md * 2
                    height: Theme.hitTarget + Theme.space.xs
                    radius: height / 2
                    color: Theme.material.thick
                    border.width: Theme.outlineWidth
                    border.color: Theme.outline

                    Row {
                        id: pieces

                        anchors.centerIn: parent

                        Pieza {
                            piece: "workspaces"

                            Row {
                                anchors.centerIn: parent
                                spacing: Theme.space.xs

                                Repeater {
                                    model: 3

                                    Rectangle {
                                        required property int index

                                        width: Theme.space.lg + Theme.space.xs
                                        height: width
                                        radius: Theme.radius.xs
                                        color: index === 0 ? Theme.activeFill : Theme.tile
                                    }
                                }
                            }
                        }
                        Pieza {
                            piece: "reloj"
                            natural: clock.implicitWidth + Theme.space.md * 2

                            Text {
                                id: clock

                                anchors.centerIn: parent
                                text: `${Services.Time.time}  ${Services.Time.date}`
                                font: Theme.type.label
                                color: Theme.text
                                renderType: Theme.textRenderType
                            }
                        }
                        Pieza {
                            piece: "bandeja"
                        }
                        Pieza {
                            piece: "campanita"
                            tone: Theme.accent
                        }
                        Pieza {
                            piece: "volumen"
                        }
                        Pieza {
                            piece: "apagado"
                        }
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    text: "Volumen y apagado aparecen al pasar el mouse"
                    font: Theme.type.caption
                    color: Theme.textDisabled
                    renderType: Theme.textRenderType
                }
            }
        }

        // --- Piezas -----------------------------------------------------

        Tarjeta {
            width: column.width
            title: "Piezas"
            note: "La hora y la fecha están siempre"

            Repeater {
                model: Services.Ajustes.pillNames

                Fila {
                    id: row

                    required property string modelData
                    required property int index

                    width: column.width
                    divider: index > 0
                    symbol: root.symbols[modelData] ?? ""
                    name: Services.Ajustes.pillLabels[modelData] ?? modelData
                    detail: Services.Ajustes.pillDetails[modelData] ?? ""
                    interactive: true
                    onActivated: Services.Ajustes.setPill(modelData, !Services.Ajustes.pill(modelData))
                    onHoveredChanged: {
                        if (hovered)
                            root.hoveredPiece = modelData;
                        else if (root.hoveredPiece === modelData)
                            root.hoveredPiece = "";
                    }

                    Interruptor {
                        objectName: `barra.${row.modelData}`
                        checked: Services.Ajustes.pill(row.modelData)
                        onToggled: on => Services.Ajustes.setPill(row.modelData, on)
                    }
                }
            }
        }

        // --- Comportamiento ---------------------------------------------

        Tarjeta {
            width: column.width
            title: "Comportamiento"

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

    // Una pieza del esquema: su ancho se cierra con `snappy` al apagarla
    // (un Row chico fuera de todo Layout; la pastilla de muestra lo sigue).
    component Pieza: Item {
        id: pz

        property string piece
        property color tone: Theme.text
        property real natural: pz.piece === "workspaces" ? (Theme.space.lg + Theme.space.xs) * 3 + Theme.space.xs * 2 + Theme.space.sm * 2 : Theme.hitTarget
        readonly property bool on: pz.piece === "reloj" || Services.Ajustes.pill(pz.piece)
        default property alias body: holder.data

        Spring {
            id: shown
            token: pz.on ? Motion.snappy : Motion.snappyExit
            to: pz.on ? 1 : 0
        }
        Spring {
            id: mark
            token: Motion.snappy
            to: root.hoveredPiece === pz.piece ? 1 : 0
            fade: true
        }

        width: Math.max(0, natural * shown.value)
        height: Theme.hitTarget
        clip: true

        Item {
            id: holder

            anchors.centerIn: parent
            width: pz.natural
            height: parent.height
            opacity: Math.max(0, Math.min(1, shown.value))

            Rectangle {
                anchors.fill: parent
                anchors.margins: Theme.space.xs / 2
                radius: Theme.radius.sm
                color: Theme.activeFill
                opacity: mark.value
            }
            Simbolo {
                anchors.centerIn: parent
                name: root.symbols[pz.piece] ?? ""
                size: Theme.space.lg + Theme.space.xs
                color: pz.tone
                visible: pz.piece !== "workspaces" && pz.piece !== "reloj"
            }
        }
    }
}
