import QtQuick
import QtQuick.Layouts
import qs
import qs.components
import qs.services

// Compact: "9:20 PM · Mon". Full: "9:20 PM · Monday, 30 November".
RowLayout {
    property bool full: false
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: 120 } }
    signal primary()
    readonly property string pageName: "time"
    spacing: 10

    Rectangle {
        visible: Recorder.recording
        implicitWidth: 8; implicitHeight: 8; radius: 4
        color: Theme.danger
        SequentialAnimation on opacity {
            running: Recorder.recording; loops: Animation.Infinite
            NumberAnimation { to: 0.35; duration: 700 }
            NumberAnimation { to: 1; duration: 700 }
        }
    }
    Label {
        text: Time.time
        font.family: Theme.fontHeading
        font.pixelSize: 16
        font.weight: Font.DemiBold
    }
    Rectangle { implicitWidth: 3; implicitHeight: 3; radius: 1.5; color: Theme.textMuted }
    Label {
        text: parent.full ? Qt.formatDate(Time.now, "dddd, d MMMM") : Qt.formatDate(Time.now, "ddd")
        color: Theme.textMuted
    }
    Bubbles {
        Layout.leftMargin: 4
        bars: parent.full ? 16 : 10
    }
}
