pragma Singleton
import QtQuick
import Quickshell

// 12-hour time everywhere: h:mm AM/PM
Singleton {
    id: root
    readonly property date now: clock.date
    readonly property string time: Qt.formatTime(clock.date, "h:mm AP")
    readonly property string date: Qt.formatDate(clock.date, "ddd d MMM")
    readonly property string longDate: Qt.formatDate(clock.date, "dddd, d MMMM yyyy")

    function fmt(d) { return Qt.formatTime(d, "h:mm AP"); }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }
}
