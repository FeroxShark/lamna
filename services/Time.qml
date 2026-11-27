pragma Singleton

import QtQuick
import Quickshell
import qs.i18n

// Time and date of the always visible element, with the same API as
// maquetas/FakeData.qml. This is already real: it comes from the system clock.
Singleton {
    id: root

    // `clock` and `locale` may not exist yet on the first evaluation (when the
    // singleton reloads): "" for an instant instead of a WARN.
    readonly property string time: clock ? Qt.formatDateTime(clock.date, "HH:mm") : ""
    // Day as name and number: "Tuesday 6".
    readonly property string date: clock && locale ? locale.toString(clock.date, "dddd d") : ""
    // With the month, for the lock screen: "Tuesday, October 6".
    readonly property string longDate: clock && locale ? locale.toString(clock.date, I18n.trc("date format", "dddd, MMMM d")) : ""

    readonly property var locale: I18n.locale
    readonly property SystemClock clock: SystemClock {
        precision: SystemClock.Minutes
    }
}
