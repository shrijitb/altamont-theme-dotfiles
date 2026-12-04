import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import qs
import qs.components
import qs.services

// Notification history with Do Not Disturb and Clear all. Lives under the pill.
ColumnLayout {
    id: root
    spacing: 10

    RowLayout {
        Layout.fillWidth: true
        Label { text: "Notifications"; font.pixelSize: 15; font.weight: Font.DemiBold; Layout.fillWidth: true }
        IconButton {
            glyph: Notifs.dnd ? Icons.bellOff : Icons.bell
            active: Notifs.dnd
            onClicked: Notifs.dnd = !Notifs.dnd
        }
        Rectangle {
            visible: Notifs.count > 0
            implicitWidth: clearLabel.implicitWidth + 22; implicitHeight: 28; radius: 14
            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, clearArea.containsMouse ? 0.14 : 0.07)
            Label { id: clearLabel; anchors.centerIn: parent; text: "Clear all"; font.pixelSize: 12 }
            MouseArea { id: clearArea; anchors.fill: parent; hoverEnabled: true; onClicked: Notifs.clearAll() }
        }
    }
    Label {
        visible: Notifs.dnd
        text: "Do Not Disturb is on — pop-ups are paused (urgent ones still show)"
        color: Theme.textMuted; font.pixelSize: 11
        Layout.fillWidth: true; wrapMode: Text.Wrap
    }

    Label {
        visible: Notifs.count === 0
        Layout.fillWidth: true
        Layout.topMargin: 16; Layout.bottomMargin: 16
        horizontalAlignment: Text.AlignHCenter
        text: "All caught up"
        color: Theme.textMuted
    }

    ScrollView {
        visible: Notifs.count > 0
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(list.implicitHeight, 420)
        clip: true
        ColumnLayout {
            id: list
            width: root.width
            spacing: 8
            Repeater {
                model: Notifs.history
                delegate: NotifCard {
                    required property var modelData
                    notification: modelData
                    Layout.fillWidth: true
                }
            }
        }
    }
}
