import QtQuick
import QtQuick.Layouts
import qs

// Soft slider: rounded track, olive fill, glyph button on the left (e.g. mute).
RowLayout {
    id: root
    property real value: 0          // 0..1
    property alias glyph: btn.glyph
    property bool dimmed: false
    signal moved(real v)
    signal glyphClicked()
    spacing: 10

    IconButton { id: btn; size: 32; tint: root.dimmed ? Theme.textMuted : Theme.text; onClicked: root.glyphClicked() }

    Item {
        id: track
        Layout.fillWidth: true
        implicitHeight: 28
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width; height: 8; radius: 4
            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.10)
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(8, parent.width * Math.min(1, root.value)); height: 8; radius: 4
            color: root.dimmed ? Theme.textMuted : Theme.accent
            Behavior on width { enabled: !drag.pressed; NumberAnimation { duration: 90 } }
        }
        Rectangle {
            x: Math.max(0, Math.min(parent.width - width, parent.width * root.value - width / 2))
            anchors.verticalCenter: parent.verticalCenter
            width: 16; height: 16; radius: 8
            color: Theme.surface
            border.width: 1; border.color: Theme.rim
        }
        MouseArea {
            id: drag
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            function set(x) { root.moved(Math.max(0, Math.min(1, x / width))); }
            onPressed: mouse => set(mouse.x)
            onPositionChanged: mouse => { if (pressed) set(mouse.x); }
            onWheel: wheel => root.moved(Math.max(0, Math.min(1, root.value + (wheel.angleDelta.y > 0 ? 0.05 : -0.05))))
        }
    }
    Label {
        text: Math.round(root.value * 100) + "%"
        color: Theme.textMuted; font.pixelSize: 11
        Layout.preferredWidth: 34
        horizontalAlignment: Text.AlignRight
    }
}
