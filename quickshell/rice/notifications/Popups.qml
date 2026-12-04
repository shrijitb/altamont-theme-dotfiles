import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs
import qs.services

// Glass pop-ups stacked at the top right of the focused screen.
PanelWindow {
    id: root
    screen: Quickshell.screens.find(s => Hyprland.focusedMonitor && s.name === Hyprland.focusedMonitor.name) ?? Quickshell.screens[0]
    visible: Notifs.popups.length > 0
    WlrLayershell.namespace: "rice-notif"
    WlrLayershell.layer: WlrLayer.Overlay
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; right: true }
    margins { top: Theme.gap * 2; right: Theme.gap * 2 }
    implicitWidth: 400
    implicitHeight: Math.max(1, stack.implicitHeight + 20)
    color: "transparent"

    ColumnLayout {
        id: stack
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10 }
        spacing: 10
        Repeater {
            model: Notifs.popups
            delegate: NotifCard {
                required property var modelData
                notification: modelData
                popup: true
                Layout.fillWidth: true
            }
        }
    }
}
