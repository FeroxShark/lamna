import QtQuick
import qs.i18n
import qs.services as Services

// A row for one setting of Services.Settings.generalSpec: yes/no ones get a
// Toggle (the whole row is the click area); numbers get a Stepper over the
// setting's `steps` (I18n.tr("Never") at 0). Applied live and saved under
// "general" in settings.json. Used in Behavior and in Display and power.
//
//     SettingRow { setting: "glance"; symbol: "visibility"; divider: true }
ListRow {
    id: row

    required property string setting
    // Prefix of the control's objectName (tests look it up).
    property string prefix: "behavior"
    readonly property var spec: Services.Settings.spec(setting)
    readonly property bool isBool: spec?.kind === "bool"
    readonly property var current: Services.Settings.setting(setting)

    name: spec?.label ?? setting
    detail: spec?.detail ?? ""
    interactive: isBool
    onActivated: Services.Settings.setSetting(setting, !current)

    Toggle {
        objectName: `${row.prefix}.${row.setting}`
        visible: row.isBool
        checked: row.isBool && row.current === true
        onToggled: on => Services.Settings.setSetting(row.setting, on)
    }
    Stepper {
        objectName: `${row.prefix}.${row.setting}`
        visible: !row.isBool
        value: row.isBool ? 0 : row.current
        unit: row.spec?.unit ?? ""
        zeroText: !row.isBool && row.spec?.min === 0 ? I18n.tr("Never") : ""
        atMin: !row.isBool && row.current <= Math.min(...row.spec.steps)
        atMax: !row.isBool && row.current >= Math.max(...row.spec.steps)
        onStepped: dir => Services.Settings.stepSetting(row.setting, dir)
    }
}
