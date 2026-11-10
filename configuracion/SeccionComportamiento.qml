pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.theme
import qs.services as Services

// "Comportamiento": lo que el shell hace solo (Services.Ajustes.generalSpec),
// en tres tarjetas: la barra, las notificaciones y el bloqueo. Los de sí o
// no van con un Interruptor (toda la fila es la zona de click); los números,
// con un Stepper por los `steps` del ajuste. Todo se aplica en vivo y se
// guarda en "comportamiento" de ajustes.json. En las notificaciones, además,
// en qué monitor salen (Ajustes.notifOutput, aparte del principal). En el
// bloqueo, el modo ausente del proyecto presencia (Services.Presencia: su
// propio archivo, no ajustes.json).
Flickable {
    id: root

    readonly property var groups: [
        {
            title: "Barra",
            names: ["glance", "volumeOsd", "wheelVolume", "hoverReveal"]
        },
        {
            title: "Notificaciones",
            names: ["notifSeconds", "dndAtStart"]
        },
        {
            title: "Bloqueo",
            names: ["autolockMinutes"]
        },
        {
            title: "Pantalla",
            names: ["nightLight", "nightIntensity", "grayscale", "grayIntensity"]
        }
    ]
    readonly property var symbols: ({
            glance: "visibility",
            volumeOsd: "volume_up",
            wheelVolume: "mouse",
            hoverReveal: "ads_click",
            notifSeconds: "timer",
            dndAtStart: "do_not_disturb_on",
            autolockMinutes: "lock_clock",
            nightLight: "bedtime",
            nightIntensity: "wb_twilight",
            grayscale: "filter_b_and_w",
            grayIntensity: "contrast"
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

                    Fila {
                        id: row

                        required property string modelData
                        required property int index
                        readonly property var spec: Services.Ajustes.spec(modelData)
                        readonly property bool isBool: spec?.kind === "bool"
                        readonly property var current: Services.Ajustes.setting(modelData)

                        width: column.width
                        divider: index > 0
                        symbol: root.symbols[modelData] ?? "tune"
                        name: spec?.label ?? modelData
                        detail: spec?.detail ?? ""
                        interactive: isBool
                        onActivated: Services.Ajustes.setSetting(modelData, !current)

                        Interruptor {
                            objectName: `comportamiento.${row.modelData}`
                            visible: row.isBool
                            checked: row.isBool && row.current === true
                            onToggled: on => Services.Ajustes.setSetting(row.modelData, on)
                        }
                        Stepper {
                            objectName: `comportamiento.${row.modelData}`
                            visible: !row.isBool
                            value: row.isBool ? 0 : row.current
                            unit: row.spec?.unit ?? ""
                            zeroText: row.modelData === "autolockMinutes" ? "Nunca" : ""
                            atMin: !row.isBool && row.current <= Math.min(...row.spec.steps)
                            atMax: !row.isBool && row.current >= Math.max(...row.spec.steps)
                            onStepped: dir => Services.Ajustes.stepSetting(row.modelData, dir)
                        }
                    }
                }

                // Modo ausente (Ferox 2026-10-09): lo cumple presencia, no
                // el shell. Por debajo del bloqueo automático se avisa, pero
                // se deja.
                Fila {
                    readonly property int autolock: Services.Ajustes.autolockMinutes
                    readonly property bool early: autolock > 0 && Services.Presencia.ausenteMin < autolock

                    visible: card.modelData.title === "Bloqueo"
                    width: column.width
                    divider: true
                    symbol: "bedtime"
                    name: "Modo ausente"
                    detail: early ? "Se apagan las pantallas antes de que aparezca el bloqueo" : "Apaga las pantallas y libera la GPU. Conviene después del bloqueo automático."
                    detailColor: early ? Theme.warning : Theme.textMuted

                    Stepper {
                        objectName: "comportamiento.ausenteMin"
                        value: Services.Presencia.ausenteMin
                        unit: "min"
                        atMin: Services.Presencia.ausenteMin <= Services.Presencia.steps[0]
                        atMax: Services.Presencia.ausenteMin >= Services.Presencia.steps[Services.Presencia.steps.length - 1]
                        onStepped: dir => Services.Presencia.step(dir)
                    }
                }

                // En qué monitor salen (Ferox 2026-10-09: aparte del
                // principal de la Barra); de entrada, siguen al principal.
                Fila {
                    readonly property string chosen: Services.Ajustes.notifOutput
                    readonly property bool connected: Quickshell.screens.some(s => s.name === chosen)
                    readonly property string mainName: Services.Ajustes.mainOutput !== "" && Quickshell.screens.some(s => s.name === Services.Ajustes.mainOutput) ? Services.Ajustes.mainOutput : (Quickshell.env("SHELL_MAIN_OUTPUT") || "HDMI-A-1")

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
