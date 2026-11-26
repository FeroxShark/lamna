import QtQuick
import qs.i18n
import qs.services as Services

// Una fila de un ajuste de Services.Ajustes.generalSpec: los de sí o no van
// con un Interruptor (toda la fila es la zona de click); los números, con un
// Stepper por los `steps` del ajuste (I18n.tr("Never") en el 0). Se aplica en vivo y
// se guarda en "comportamiento" de ajustes.json. En Comportamiento y en
// Pantalla y energía.
//
//     FilaAjuste { setting: "glance"; symbol: "visibility"; divider: true }
Fila {
    id: row

    required property string setting
    // Prefijo del objectName del control (las pruebas lo buscan).
    property string prefix: "comportamiento"
    readonly property var spec: Services.Ajustes.spec(setting)
    readonly property bool isBool: spec?.kind === "bool"
    readonly property var current: Services.Ajustes.setting(setting)

    name: spec?.label ?? setting
    detail: spec?.detail ?? ""
    interactive: isBool
    onActivated: Services.Ajustes.setSetting(setting, !current)

    Interruptor {
        objectName: `${row.prefix}.${row.setting}`
        visible: row.isBool
        checked: row.isBool && row.current === true
        onToggled: on => Services.Ajustes.setSetting(row.setting, on)
    }
    Stepper {
        objectName: `${row.prefix}.${row.setting}`
        visible: !row.isBool
        value: row.isBool ? 0 : row.current
        unit: row.spec?.unit ?? ""
        zeroText: !row.isBool && row.spec?.min === 0 ? I18n.tr("Never") : ""
        atMin: !row.isBool && row.current <= Math.min(...row.spec.steps)
        atMax: !row.isBool && row.current >= Math.max(...row.spec.steps)
        onStepped: dir => Services.Ajustes.stepSetting(row.setting, dir)
    }
}
