import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import qs
import qs.components
import qs.services

// Month calendar card shown under the clock.
ColumnLayout {
    id: root
    spacing: 10
    property int month: Time.now.getMonth()
    property int year: Time.now.getFullYear()

    function shift(n) {
        let m = month + n, y = year;
        if (m < 0) { m = 11; y--; } else if (m > 11) { m = 0; y++; }
        month = m; year = y;
    }

    Label {
        Layout.fillWidth: true
        text: Time.longDate
        color: Theme.textMuted
        font.pixelSize: 12
    }
    Label {
        text: Time.time
        font.family: Theme.fontHeading
        font.pixelSize: 40
        font.weight: Font.DemiBold
    }

    RowLayout {
        Layout.fillWidth: true
        IconButton { glyph: Icons.chevronL; size: 26; onClicked: root.shift(-1) }
        Label {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: Qt.locale().standaloneMonthName(root.month) + " " + root.year
            font.weight: Font.DemiBold
        }
        IconButton { glyph: Icons.chevronR; size: 26; onClicked: root.shift(1) }
    }

    DayOfWeekRow {
        Layout.fillWidth: true
        locale: Qt.locale("en_US")
        delegate: Label {
            required property string shortName
            text: shortName.slice(0, 2)
            horizontalAlignment: Text.AlignHCenter
            color: Theme.textMuted
            font.pixelSize: 11
        }
    }

    MonthGrid {
        Layout.fillWidth: true
        month: root.month
        year: root.year
        locale: Qt.locale("en_US")
        delegate: Item {
            required property var model
            implicitWidth: 32
            implicitHeight: 30
            readonly property bool today: model.today
            Rectangle {
                anchors.centerIn: parent
                width: 28; height: 28; radius: 14
                color: parent.today ? Theme.highlight : "transparent"
            }
            Label {
                anchors.centerIn: parent
                text: parent.model.day
                color: parent.today ? Theme.highlightText
                     : (parent.model.month === root.month ? Theme.text : Qt.rgba(Theme.textMuted.r, Theme.textMuted.g, Theme.textMuted.b, 0.5))
                font.pixelSize: 12
            }
        }
    }
}
