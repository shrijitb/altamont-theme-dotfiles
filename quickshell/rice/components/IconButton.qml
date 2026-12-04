import QtQuick
import qs

// Round hover target for a glyph. Soft tint on hover, no bright outline.
Item {
    id: root
    property alias glyph: g.text
    property color tint: Theme.text
    property int size: 30
    property bool active: false
    signal clicked(var mouse)
    signal wheel(var event)

    implicitWidth: size
    implicitHeight: size

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: root.active ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.28)
                           : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, area.containsMouse ? 0.10 : 0)
        Behavior on color { ColorAnimation { duration: 140 } }
    }
    Glyph {
        id: g
        anchors.centerIn: parent
        color: root.tint
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: mouse => root.clicked(mouse)
        onWheel: event => root.wheel(event)
    }
}
