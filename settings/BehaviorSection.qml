pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.i18n
import qs.theme
import qs.services as Services

// "Comportamiento": el idioma y lo que el shell hace solo
// (Services.Ajustes.generalSpec), en tres tarjetas: la barra, las notificaciones y el bloqueo, cada ajuste
// en una FilaAjuste. En las notificaciones, además, en qué monitor salen
// (Ajustes.notifOutput, aparte del principal). La pantalla (apagado, modo
// ausente, luz nocturna y grises) pasó a su sección, Pantalla y energía
// (Ferox 2026-11-15).
Flickable {
    id: root

    readonly property var groups: [
        {
            key: "barra",
            title: I18n.tr("Bar"),
            names: ["glance", "volumeOsd", "wheelVolume", "hoverReveal"]
        },
        {
            key: "notifs",
            title: I18n.tr("Notifications"),
            names: ["notifSeconds", "notifSound", "dndAtStart"]
        },
        {
            key: "bloqueo",
            title: I18n.tr("Lock"),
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

        // El idioma de la interfaz (qs.i18n; Ajustes.language): primero,
        // porque es lo que busca quien no entiende el que está puesto.
        Card {
            width: column.width
            title: I18n.tr("Language")

            ListRow {
                width: column.width
                symbol: "translate"
                name: I18n.tr("Interface language")
                detail: I18n.tr("Menus, settings and messages of the shell")

                Options {
                    objectName: "comportamiento.idioma"
                    options: I18n.languages
                    labels: I18n.languageNames
                    current: Services.Settings.language
                    onPicked: name => Services.Settings.setLanguage(name)
                }
            }
        }

        // Ferox 2026-10-21: el efecto del cursor al cruzar de monitor.
        // Va primera: al final quedaba bajo el pliegue y no se veía.
        CursorCard {
            width: column.width
        }

        Repeater {
            model: root.groups

            Card {
                id: card

                required property var modelData

                width: column.width
                title: card.modelData.title

                Repeater {
                    model: card.modelData.names

                    SettingRow {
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
                ListRow {
                    readonly property string chosen: Services.Settings.notifOutput
                    readonly property bool connected: Quickshell.screens.some(s => s.name === chosen)
                    readonly property string mainName: Services.Settings.mainOutput !== "" && Quickshell.screens.some(s => s.name === Services.Settings.mainOutput) ? Services.Settings.mainOutput : (Quickshell.env("SHELL_MAIN_OUTPUT") || (Quickshell.screens[0]?.name ?? ""))

                    visible: card.modelData.key === "notifs"
                    width: column.width
                    divider: true
                    symbol: "desktop_windows"
                    name: I18n.tr("Notifications on")
                    detail: chosen === "" ? I18n.tr("Follow the main display: {name}", { name: mainName }) : connected ? chosen : I18n.tr("{name} isn't connected: they go to the main display", { name: chosen })

                    Options {
                        objectName: "comportamiento.notifOutput"
                        options: [""].concat(Quickshell.screens.map(s => s.name))
                        labels: ({ "": I18n.tr("The main one") })
                        current: Services.Settings.notifOutput
                        onPicked: name => Services.Settings.setNotifOutput(name)
                    }
                }
            }
        }
    }
}
