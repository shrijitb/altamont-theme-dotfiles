import QtQuick
import QtQuick.Layouts
import qs

// Quick-settings toggle tile: glyph, title, sub-label. Olive tint when on.
Rectangle {
    id: root
    property alias glyph: g.text
    property string title: ""
    property string sub: ""
    property bool on: false
    signal clicked()
    signal rightClicked()

    implicitHeight: 62
    radius: Theme.radius
    color: on ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, area.containsMouse ? 0.40 : 0.30)
              : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, area.containsMouse ? 0.10 : 0.05)
    border.width: 1
    border.color: on ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35) : Theme.hairline
    Behavior on color { ColorAnimation { duration: 150 } }

    RowLayout {
        anchors { fill: parent; leftMargin: 14; rightMargin: 10 }
        spacing: 12
        Glyph { id: g; font.pixelSize: 20; color: root.on ? Theme.text : Theme.textMuted }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1
            Label { text: root.title; font.pixelSize: 13; font.weight: Font.DemiBold; Layout.fillWidth: true }
            Label { text: root.sub; visible: text.length > 0; color: Theme.textMuted; font.pixelSize: 11; Layout.fillWidth: true }
        }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: mouse => mouse.button === Qt.RightButton ? root.rightClicked() : root.clicked()
    }
}
