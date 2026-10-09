pragma ComponentBehavior: Bound
import QtQuick
import qs.theme
import qs.services as Services

// "Comportamiento": lo que el shell hace solo (Services.Ajustes.generalSpec),
// en tres tarjetas: la barra, las notificaciones y el bloqueo. Los de sí o
// no van con un Interruptor (toda la fila es la zona de click); los números,
// con un Stepper por los `steps` del ajuste. Todo se aplica en vivo y se
// guarda en "comportamiento" de ajustes.json.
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
        }
    ]
    readonly property var symbols: ({
            glance: "visibility",
            volumeOsd: "volume_up",
            wheelVolume: "mouse",
            hoverReveal: "ads_click",
            notifSeconds: "timer",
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
            }
        }
    }
}
