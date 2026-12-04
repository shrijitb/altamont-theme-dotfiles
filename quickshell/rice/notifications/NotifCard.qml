import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Notifications
import qs
import qs.components
import qs.services

// One notification: icon/image, app · time, summary, body, actions, dismiss.
Item {
    id: root
    required property var notification
    property bool popup: false          // pop-ups time out and pause on hover

    implicitHeight: body.implicitHeight + 28
    implicitWidth: 380

    readonly property bool critical: notification && notification.urgency === NotificationUrgency.Critical
    readonly property string iconSrc: {
        if (!notification) return "";
        if (notification.appIcon) return Quickshell.iconPath(notification.appIcon, "dialog-information");
        return Apps.icon(notification.desktopEntry || notification.appName);
    }


    Glass {
        anchors.fill: parent
        fill: root.critical ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.28) : Theme.glass
        shadow: root.popup
    }

    HoverHandler {
        id: hover
        onHoveredChanged: if (root.popup && root.notification) Notifs.hold(root.notification, hovered)
    }
    MouseArea {
        anchors.fill: parent
        onClicked: Notifs.invokeDefault(root.notification)
    }

    RowLayout {
        id: body
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
        spacing: 12

        Item {
            Layout.alignment: Qt.AlignTop
            implicitWidth: 40; implicitHeight: 40
            ClippingRectangle {
                anchors.fill: parent
                radius: 10
                color: "transparent"
                visible: !!(root.notification && root.notification.image)
                Image {
                    anchors.fill: parent
                    source: root.notification && root.notification.image ? root.notification.image : ""
                    fillMode: Image.PreserveAspectCrop
                }
            }
            IconImage {
                anchors.centerIn: parent
                implicitSize: 30
                visible: !(root.notification && root.notification.image)
                source: root.iconSrc
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3
            RowLayout {
                Layout.fillWidth: true
                Label {
                    text: root.notification ? (root.notification.appName || "Notification") : ""
                    color: Theme.textMuted; font.pixelSize: 11
                    Layout.fillWidth: true
                }
                Label {
                    text: root.notification ? Notifs.timeOf(root.notification) : ""
                    color: Theme.textMuted; font.pixelSize: 11
                }
                IconButton {
                    glyph: Icons.close; size: 22; tint: Theme.textMuted
                    onClicked: root.notification.dismiss()
                }
            }
            Label {
                Layout.fillWidth: true
                text: root.notification ? root.notification.summary : ""
                font.pixelSize: 14
                font.weight: Font.DemiBold
                wrapMode: Text.Wrap
                maximumLineCount: 2
            }
            Label {
                Layout.fillWidth: true
                visible: text.length > 0
                text: root.notification ? root.notification.body : ""
                textFormat: Text.StyledText
                color: Theme.textMuted
                wrapMode: Text.Wrap
                maximumLineCount: 4
            }
            Flow {
                Layout.fillWidth: true
                Layout.topMargin: 4
                spacing: 6
                visible: root.notification && root.notification.actions.length > 0
                Repeater {
                    model: root.notification ? root.notification.actions.filter(a => a.identifier !== "default") : []
                    delegate: Rectangle {
                        id: act
                        required property var modelData
                        width: actLabel.implicitWidth + 24; height: 30; radius: 15
                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, actArea.containsMouse ? 0.14 : 0.07)
                        Label { id: actLabel; anchors.centerIn: parent; text: act.modelData.text; font.pixelSize: 12 }
                        MouseArea { id: actArea; anchors.fill: parent; hoverEnabled: true; onClicked: act.modelData.invoke() }
                    }
                }
            }
        }
    }
}
