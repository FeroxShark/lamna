import QtQuick
import Quickshell
import qs.i18n

// Fake data for the mockups (CLAUDE.md §6, Phase 3). The real parts are the
// time, the workspaces (services/Workspaces) and the volume
// (services/Audio). The three variants share a single instance, so
// switching variant does not lose the state.
QtObject {
    id: root

    // The background apps toggle.
    property bool backgroundApps: false

    readonly property string time: Qt.formatDateTime(clock.date, "HH:mm")
    // Day name and number: "Tuesday 6".
    readonly property string date: locale.toString(clock.date, "dddd d")
    // The short date of the compact pill: "Wed 7" (Ferox, 2026-10-07). Qt
    // abbreviates with a period in some languages (like a trailing dot): it is removed.
    readonly property string dateShort: locale.toString(clock.date, "ddd d").replace(/\./g, "")

    readonly property var locale: I18n.locale
    readonly property SystemClock clock: SystemClock {
        precision: SystemClock.Minutes
    }
}
