pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.theme
import qs.services as Services

// "Comportamiento": lo que el shell hace solo (Services.Ajustes.generalSpec),
// en tres tarjetas: la barra, las notificaciones y el bloqueo, cada ajuste
// en una FilaAjuste. En las notificaciones, además, en qué monitor salen
// (Ajustes.notifOutput, aparte del principal). La pantalla (apagado, modo
// ausente, luz nocturna y grises) pasó a su sección, Pantalla y energía
// (Ferox 2026-11-15).
Flickable {
    id: root

    readonly property var groups: [
        {
            title: "Barra",
            names: ["glance", "volumeOsd", "wheelVolume", "hoverReveal"]
        },
        {
            title: "Notificaciones",
            names: ["notifSeconds", "notifSound", "dndAtStart"]
        },
        {
            title: "Bloqueo",
            names: ["autolockMinutes"]
        }
    ]
    readonly property var symbols: ({
            glance: "visibility",
            volumeOsd: "volume_up",
            wheelVolume: "mouse",
            hoverReveal: "ads_click",
            notifSeconds: "timer",
            notifSound: "notifications_active",
            dndAtStart: "do_not_disturb_on",
            autolockMinutes: "lock_clock"
        })

    contentWidth: width
    contentHeight: column.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Column {
        id: column

        width: root.width
        spacing: Theme.space.xl

        // Ferox 2026-10-21: el efecto del cursor al cruzar de monitor.
        // Va primera: al final quedaba bajo el pliegue y no se veía.
        TarjetaCursor {
            width: column.width
        }

        Repeater {
            model: root.groups

            Tarjeta {
                id: card

                required property var modelData

                width: column.width
                title: card.modelData.title

                Repeater {
                    model: card.modelData.names

                    FilaAjuste {
                        required property string modelData
                        required property int index

                        width: column.width
                        divider: index > 0
                        setting: modelData
                        symbol: root.symbols[modelData] ?? "tune"
                    }
                }

                // En qué monitor salen (Ferox 2026-10-09: aparte del
                // principal de la Barra); de entrada, siguen al principal.
                Fila {
                    readonly property string chosen: Services.Ajustes.notifOutput
                    readonly property bool connected: Quickshell.screens.some(s => s.name === chosen)
                    readonly property string mainName: Services.Ajustes.mainOutput !== "" && Quickshell.screens.some(s => s.name === Services.Ajustes.mainOutput) ? Services.Ajustes.mainOutput : (Quickshell.env("SHELL_MAIN_OUTPUT") || (Quickshell.screens[0]?.name ?? ""))

                    visible: card.modelData.title === "Notificaciones"
                    width: column.width
                    divider: true
                    symbol: "desktop_windows"
                    name: "Notificaciones en"
                    detail: chosen === "" ? `Siguen al principal: ${mainName}` : connected ? chosen : `${chosen} no está conectado: van al principal`

                    Opciones {
                        objectName: "comportamiento.notifOutput"
                        options: [""].concat(Quickshell.screens.map(s => s.name))
                        labels: ({ "": "El principal" })
                        current: Services.Ajustes.notifOutput
                        onPicked: name => Services.Ajustes.setNotifOutput(name)
                    }
                }
            }
        }
    }
}
