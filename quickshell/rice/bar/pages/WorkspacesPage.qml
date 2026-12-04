import QtQuick
import QtQuick.Layouts
import Quickshell.Hyprland
import qs
import qs.components
import ".."

// Compact: workspace dots. Full: dots + focused window title.
RowLayout {
    id: root
    property bool full: false
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: 120 } }
    property var screen
    signal primary()
    readonly property string pageName: "workspaces"
    spacing: 12

    Workspaces { screen: root.screen }
    Rectangle {
        visible: root.full && title.text.length > 0
        implicitWidth: 1; implicitHeight: 16
        color: Theme.hairline
    }
    Label {
        id: title
        readonly property var tl: Hyprland.activeToplevel
        text: tl ? tl.title : ""
        visible: root.full && text.length > 0
        color: Theme.textMuted
        Layout.maximumWidth: 420
    }
}
