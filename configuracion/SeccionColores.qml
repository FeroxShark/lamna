pragma ComponentBehavior: Bound
import QtQuick
import qs.i18n
import qs.motion
import qs.theme
import qs.ui
import qs.services as Services

// "Colores": el acento. Arriba una vista previa (una pastilla de muestra
// con su contorno, el workspace activo y un interruptor, todo con el acento
// de verdad: es Theme.accent, el mismo que ve la barra); debajo las
// muestras (Theme.accentSwatches), el gotero (hyprpicker,
// Configuracion.pickAccent) y volver al de siempre. Uno sacado de la
// pantalla que no es muestra aparece como una muestra más, al final. El
// elegido lleva un anillo que viaja con `snappy`; el cambio de color se
// cruza en todo el shell (Services.Ajustes). Más abajo, la rueda
// (RuedaColor) para cualquier color, con brillo y código.
Flickable {
    id: root

    readonly property int swatch: Theme.hitTarget + Theme.space.xs
    readonly property int swatchGap: Theme.space.sm
    readonly property string current: Services.Ajustes.accent
    readonly property int customIndex: Theme.accentSwatches.length
    readonly property bool custom: current !== "" && !Theme.accentSwatches.some(c => Qt.colorEqual(c, current))
    readonly property int currentIndex: {
        // Siguiendo al fondo no hay muestra elegida: el anillo se va.
        if (Services.Ajustes.followsWall)
            return -1;
        if (custom)
            return customIndex;
        const list = Theme.accentSwatches;
        for (let i = 0; i < list.length; i++)
            if (Qt.colorEqual(list[i], current || Theme.accentDefault))
                return i;
        return -1;
    }

    contentWidth: width
    contentHeight: column.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Column {
        id: column

        width: root.width
        spacing: Theme.space.xl

        // --- Vista previa ---------------------------------------------------

        Tarjeta {
            width: root.width
            title: I18n.tr("Preview")
            inset: Theme.space.lg

            Item {
                width: parent.width
                height: Theme.hitTarget * 2

                // Una pastilla de muestra: el vidrio, el contorno con el acento
                // (Theme.outline), el workspace activo y la hora.
                Rectangle {
                    id: pill

                    anchors.verticalCenter: parent.verticalCenter
                    width: pillRow.implicitWidth + Theme.space.md * 2
                    height: Theme.hitTarget + Theme.space.xs
                    radius: height / 2
                    color: Theme.material.thick
                    border.width: Theme.outlineWidth
                    border.color: Theme.outline

                    Row {
                        id: pillRow

                        anchors.centerIn: parent
                        spacing: Theme.space.sm

                        Repeater {
                            model: 3

                            Rectangle {
                                required property int index

                                anchors.verticalCenter: parent.verticalCenter
                                width: Theme.space.xl
                                height: Theme.space.xl
                                radius: Theme.radius.sm
                                color: index === 0 ? Theme.activeFill : Theme.tile

                                Text {
                                    anchors.centerIn: parent
                                    text: parent.index + 1
                                    font: Theme.type.caption
                                    color: parent.index === 0 ? Theme.text : Theme.textMuted
                                    renderType: Theme.textRenderType
                                }
                            }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            leftPadding: Theme.space.sm
                            text: Services.Time.time
                            font: Theme.type.label
                            color: Theme.text
                            renderType: Theme.textRenderType
                        }
                    }
                }

                Interruptor {
                    anchors.left: pill.right
                    anchors.leftMargin: Theme.space.lg
                    anchors.verticalCenter: parent.verticalCenter
                    checked: true
                    enabled: false
                }

                // El color elegido y su código.
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Theme.space.md

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Theme.space.xs / 2

                        Text {
                            anchors.right: parent.right
                            text: String(Theme.accent).toUpperCase()
                            font: Theme.type.body
                            color: Theme.text
                            renderType: Theme.textRenderType
                        }
                        Text {
                            anchors.right: parent.right
                            text: Services.Ajustes.followsWall ? I18n.tr("From the wallpaper") : root.custom ? I18n.tr("From the screen") : root.current ? I18n.tr("Chosen") : I18n.tr("The default neutral")
                            font: Theme.type.caption
                            color: Theme.textMuted
                            renderType: Theme.textRenderType
                        }
                    }
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Theme.hitTarget + Theme.space.md
                        height: width
                        radius: width / 2
                        color: Theme.accent
                        border.width: Theme.outlineWidth
                        border.color: Theme.divider
                    }
                }
            }
        }

        // --- Muestras -------------------------------------------------------

        Tarjeta {
            width: root.width
            title: I18n.tr("Accent")
            note: I18n.tr("Picking a color stops following the wallpaper")
            inset: Theme.space.lg

            Column {
                width: parent.width
                spacing: Theme.space.lg

                // Seguir al fondo (Ferox 2026-11-10): el color dominante del
                // fondo del principal (fondo/Acento), con fundido al cambiar.
                Fila {
                    width: parent.width
                    symbol: "wallpaper"
                    name: I18n.tr("Follow the wallpaper")
                    detail: I18n.tr("Takes the wallpaper's dominant color and changes with it")
                    interactive: true
                    onActivated: Services.Ajustes.setFollowWall(!Services.Ajustes.followsWall)

                    Interruptor {
                        objectName: "colores.seguirFondo"
                        checked: Services.Ajustes.followsWall
                        onToggled: on => Services.Ajustes.setFollowWall(on)
                    }
                }

                Item {
                    width: parent.width
                    height: root.swatch

                    // El anillo del elegido: viaja de muestra en muestra.
                    Spring {
                        id: ringX
                        token: Motion.snappy
                        to: Math.max(0, root.currentIndex) * (root.swatch + root.swatchGap)
                    }
                    Spring {
                        id: ringFade
                        token: Motion.snappy
                        to: root.currentIndex >= 0 ? 1 : 0
                        fade: true
                    }
                    Rectangle {
                        x: ringX.running ? ringX.value : Math.round(ringX.value)
                        width: root.swatch
                        height: root.swatch
                        radius: width / 2
                        color: "transparent"
                        border.width: Theme.focusWidth
                        border.color: Theme.text
                        opacity: ringFade.value
                    }

                    Repeater {
                        model: Theme.accentSwatches

                        Muestra {
                            required property color modelData
                            required property int index

                            objectName: `colores.${index}`
                            x: index * (root.swatch + root.swatchGap)
                            tone: modelData
                            onClicked: Services.Ajustes.setAccent(index === 0 ? "" : String(modelData))
                        }
                    }
                    // El de la pantalla, si no es una muestra.
                    Muestra {
                        x: root.customIndex * (root.swatch + root.swatchGap)
                        tone: root.custom ? root.current : "transparent"
                        opacity: customFade.value
                        visible: opacity > 0
                        enabled: root.custom

                        Spring {
                            id: customFade
                            token: root.custom ? Motion.snappy : Motion.snappyExit
                            to: root.custom ? 1 : 0
                            fade: true
                        }
                    }
                }

                Row {
                    spacing: Theme.space.sm

                    BotonTexto {
                        objectName: "colores.gotero"
                        symbol: "colorize"
                        label: I18n.tr("Pick from the screen")
                        primary: true
                        onClicked: Configuracion.pickAccent()
                    }
                    BotonTexto {
                        objectName: "colores.restablecer"
                        symbol: "restart_alt"
                        label: I18n.tr("Reset")
                        enabled: Services.Ajustes.accent !== "" || Services.Ajustes.followsWall
                        onClicked: Services.Ajustes.setAccent("")
                    }
                }
            }
        }

        // --- Rueda --------------------------------------------------------

        Tarjeta {
            width: root.width
            title: I18n.tr("Any color")
            note: I18n.tr("Drag to preview it live")
            inset: Theme.space.lg

            RuedaColor {
                width: parent.width
            }
        }

        Text {
            x: Theme.space.xs
            width: root.width - x * 2
            text: I18n.tr("The accent tints the pill outlines, the active workspace, the switches and the bell. It saves itself.")
            font: Theme.type.caption
            color: Theme.textMuted
            renderType: Theme.textRenderType
            wrapMode: Text.Wrap
        }
    }

    component Muestra: Pressable {
        id: sw

        property color tone

        width: root.swatch
        height: root.swatch
        radius: width / 2
        padding: 0

        Rectangle {
            anchors.centerIn: parent
            width: root.swatch - Theme.space.sm
            height: width
            radius: width / 2
            color: sw.tone
        }
    }
}
