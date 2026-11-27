pragma ComponentBehavior: Bound
import QtQuick
import qs.i18n
import qs.theme
import qs.services as Services

// "Display and power" (Ferox 2026-11-15), depending on the machine:
// - Screen off: on the laptop (no presence) the shell does it (Services.Idle):
//   idle minutes and "Dim before turning off". On the PC the presence away
//   mode rules (Services.Presence, its own file): its minutes, with the warning
//   if it turns off before auto-lock.
// - Power: the power-profiles-daemon profile, only with an own battery
//   (Services.LaptopBattery; the same one the chip click changes).
// - Caffeine mode (Ferox 2026-11-19, Services.Caffeine): pauses screen off and
//   auto-lock for a while (30 min, 1 h, 2 h, until turned off, or a free
//   value).
// - Color: night light and grayscale (Services.Display), formerly in Behavior.
Flickable {
    id: root

    contentWidth: width
    contentHeight: column.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Column {
        id: column

        width: root.width
        spacing: Theme.space.xl

        Card {
            width: column.width
            title: I18n.tr("Caffeine mode")

            ListRow {
                width: column.width
                symbol: "coffee"
                name: I18n.tr("Keep the screen awake")
                detail: !Services.Caffeine.active ? I18n.tr("Pauses screen blanking and auto-lock; never suspends") : Services.Caffeine.remaining < 0 ? I18n.tr("On until you turn it off") : I18n.tr("On, {left} left", { left: Services.Caffeine.label() })
                interactive: true
                onActivated: Services.Caffeine.toggle()

                Toggle {
                    objectName: "pantalla.cafeina"
                    checked: Services.Caffeine.active
                    onToggled: on => Services.Caffeine.toggle()
                }
            }
            ListRow {
                width: column.width
                divider: true
                symbol: "timer"
                name: I18n.tr("How long")
                detail: I18n.tr("When time runs out it turns off and normal idle returns")

                Options {
                    objectName: "pantalla.cafeinaDuracion"
                    options: ["30", "60", "120", "0"]
                    labels: ({
                            "30": "30 min",
                            "60": "1 h",
                            "120": "2 h",
                            "0": I18n.tr("Until turned off")
                        })
                    current: String(Services.Caffeine.duration)
                    // When on, changing the duration restarts it; when off, it only picks it.
                    onPicked: name => Services.Caffeine.active ? Services.Caffeine.start(parseInt(name)) : Services.Caffeine.duration = parseInt(name)
                }
            }
            CaffeineCustomRow {
                width: column.width
                divider: true
            }
        }

        Card {
            width: column.width
            title: I18n.tr("Screen off")

            // The laptop: the shell does it.
            SettingRow {
                visible: Services.Idle.own
                width: column.width
                prefix: "pantalla"
                setting: "screenOffMinutes"
                symbol: "desktop_access_disabled"
            }
            SettingRow {
                visible: Services.Idle.own
                width: column.width
                divider: true
                prefix: "pantalla"
                setting: "screenDim"
                symbol: "brightness_low"
            }

            // The PC: presence's away mode (Ferox 2026-10-09). Below auto-lock it warns,
            // but allows it.
            ListRow {
                readonly property int autolock: Services.Settings.autolockMinutes
                readonly property bool early: autolock > 0 && Services.Presence.awayMin < autolock

                visible: !Services.Idle.own
                width: column.width
                symbol: "bedtime"
                name: I18n.tr("Away mode")
                detail: early ? I18n.tr("Screens turn off before the lock screen shows up") : I18n.tr("Turns the screens off and frees the GPU; they dim 5 min before. Best set after auto-lock.")
                detailColor: early ? Theme.warning : Theme.textMuted

                Stepper {
                    objectName: "pantalla.ausenteMin"
                    value: Services.Presence.awayMin
                    unit: "min"
                    atMin: Services.Presence.awayMin <= Services.Presence.steps[0]
                    atMax: Services.Presence.awayMin >= Services.Presence.steps[Services.Presence.steps.length - 1]
                    onStepped: dir => Services.Presence.step(dir)
                }
            }
        }

        Card {
            visible: Services.LaptopBattery.present
            width: column.width
            title: I18n.tr("Power")

            ListRow {
                width: column.width
                symbol: "bolt"
                name: I18n.tr("Power profile")
                detail: Services.LaptopBattery.profileFailed || I18n.tr("Also: click the battery in the bar")
                detailColor: Services.LaptopBattery.profileFailed ? Theme.warning : Theme.textMuted

                Options {
                    objectName: "pantalla.perfil"
                    options: Services.LaptopBattery.profiles.map(p => String(p))
                    labels: {
                        const l = {};
                        for (const p of Services.LaptopBattery.profiles)
                            l[String(p)] = Services.LaptopBattery.nameOf(p);
                        return l;
                    }
                    current: String(Services.LaptopBattery.profile)
                    onPicked: name => Services.LaptopBattery.setProfile(parseInt(name))
                }
            }
        }

        Card {
            width: column.width
            title: I18n.tr("Color")

            Repeater {
                model: [
                    {
                        name: "nightLight",
                        symbol: "bedtime"
                    },
                    {
                        name: "nightIntensity",
                        symbol: "wb_twilight"
                    },
                    {
                        name: "grayscale",
                        symbol: "filter_b_and_w"
                    },
                    {
                        name: "grayIntensity",
                        symbol: "contrast"
                    }
                ]

                SettingRow {
                    required property var modelData
                    required property int index

                    width: column.width
                    divider: index > 0
                    prefix: "pantalla"
                    setting: modelData.name
                    symbol: modelData.symbol
                }
            }
        }
    }
}
