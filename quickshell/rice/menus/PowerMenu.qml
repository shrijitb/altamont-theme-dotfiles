import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs
import qs.components
import qs.services

// Power menu: Lock, Log out, Sleep, Restart, Shut down (keys 1-5).
// Log out / Restart / Shut down need a second click (or key press) within 3 s to confirm.
PanelWindow {
    id: root
    property bool open: false
    property string armed: ""

    screen: Quickshell.screens.find(s => Hyprland.focusedMonitor && s.name === Hyprland.focusedMonitor.name) ?? Quickshell.screens[0]
    visible: open
    WlrLayershell.namespace: "rice-menu"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    color: Qt.rgba(0, 0, 0, 0.18)

    readonly property var actions: [
        { id: "lock", label: "Lock", glyph: Icons.lock, confirm: false, cmd: ["sh", "-c", "pidof hyprlock || hyprlock"] },
        { id: "logout", label: "Log out", glyph: Icons.logout, confirm: true, cmd: ["uwsm", "stop"] },
        { id: "sleep", label: "Sleep", glyph: Icons.sleep, confirm: false, cmd: ["systemctl", "suspend"] },
        { id: "restart", label: "Restart", glyph: Icons.restart, confirm: true, cmd: ["systemctl", "reboot"] },
        { id: "shutdown", label: "Shut down", glyph: Icons.power, confirm: true, cmd: ["systemctl", "poweroff"] }
    ]

    function toggle() { open = !open; armed = ""; if (open) keys.forceActiveFocus(); }
    function trigger(a) {
        if (a.confirm && armed !== a.id) { armed = a.id; disarm.restart(); return; }
        open = false; armed = "";
        Quickshell.execDetached(a.cmd);
    }

    Timer { id: disarm; interval: 3000; onTriggered: root.armed = "" }

    MouseArea { anchors.fill: parent; onClicked: root.open = false }

    Item {
        id: keys
        focus: true
        Keys.onEscapePressed: root.open = false
        Keys.onPressed: event => {
            const n = event.key - Qt.Key_1;
            if (n >= 0 && n < root.actions.length) { root.trigger(root.actions[n]); event.accepted = true; }
        }
    }

    Glass {
        anchors.centerIn: parent
        width: row.implicitWidth + 40
        height: 150
        radius: 28
        MouseArea { anchors.fill: parent }

        RowLayout {
            id: row
            anchors.centerIn: parent
            spacing: 14
            Repeater {
                model: root.actions
                delegate: Rectangle {
                    id: btn
                    required property var modelData
                    required property int index
                    readonly property bool isArmed: root.armed === modelData.id
                    implicitWidth: 104; implicitHeight: 110
                    radius: Theme.radius
                    color: isArmed ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.35)
                         : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, area.containsMouse ? 0.12 : 0.05)
                    Behavior on color { ColorAnimation { duration: 140 } }
                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 8
                        Glyph { Layout.alignment: Qt.AlignHCenter; text: btn.modelData.glyph; font.pixelSize: 28 }
                        Label {
                            Layout.alignment: Qt.AlignHCenter
                            text: btn.isArmed ? "Confirm?" : btn.modelData.label
                            font.pixelSize: 12
                        }
                        Label {
                            Layout.alignment: Qt.AlignHCenter
                            text: String(btn.index + 1)
                            color: Theme.textMuted; font.pixelSize: 10
                        }
                    }
                    MouseArea {
                        id: area
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.trigger(btn.modelData)
                    }
                }
            }
        }
    }
}
