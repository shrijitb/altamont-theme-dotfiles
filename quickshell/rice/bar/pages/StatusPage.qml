import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import qs
import qs.components
import qs.services

// Compact: network · bluetooth · volume icons. Full: with labels, plus tray icons.
RowLayout {
    id: root
    property bool full: false
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: 120 } }
    property var window
    signal primary()
    signal quickSettings()
    readonly property string pageName: "status"
    spacing: 2

    onPrimary: quickSettings()

    IconButton {
        glyph: Net.wired ? Icons.ethernet
             : (Net.wifiNet ? Icons.wifi[Math.min(3, Math.floor(Net.strength * 4))] : Icons.offline)
        tint: Net.online ? Theme.text : Theme.textMuted
        onClicked: root.quickSettings()
    }
    Label { visible: root.full; text: Net.label; color: Theme.textMuted; Layout.maximumWidth: 140; Layout.rightMargin: 6 }

    IconButton {
        glyph: Bluetooth.anyConnected ? Icons.bluetoothOn : (Bluetooth.enabled ? Icons.bluetooth : Icons.bluetoothOff)
        tint: Bluetooth.enabled ? Theme.text : Theme.textMuted
        onClicked: root.quickSettings()
    }

    IconButton {
        glyph: Audio.muted ? Icons.volMute : (Audio.volume < 0.34 ? Icons.volLow : (Audio.volume < 0.67 ? Icons.volMid : Icons.volHigh))
        tint: Audio.muted ? Theme.textMuted : Theme.text
        onClicked: mouse => mouse.button === Qt.MiddleButton ? Audio.toggleMute() : root.quickSettings()
        onWheel: event => Audio.nudge(event.angleDelta.y > 0 ? 0.05 : -0.05)
    }
    Label { visible: root.full; text: Math.round(Audio.volume * 100) + "%"; color: Theme.textMuted; Layout.rightMargin: 4 }

    Rectangle {
        visible: root.full && SystemTray.items.values.length > 0
        implicitWidth: 1; implicitHeight: 16; color: Theme.hairline
        Layout.leftMargin: 6; Layout.rightMargin: 6
    }
    Repeater {
        model: root.full ? SystemTray.items : null
        delegate: Item {
            id: trayItem
            required property var modelData
            implicitWidth: 30; implicitHeight: 30
            Rectangle {
                anchors.fill: parent; radius: 15
                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, trayArea.containsMouse ? 0.10 : 0)
            }
            IconImage { anchors.centerIn: parent; implicitSize: 18; source: trayItem.modelData.icon }
            MouseArea {
                id: trayArea
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                onClicked: mouse => {
                    const item = trayItem.modelData;
                    if (mouse.button === Qt.LeftButton && !item.onlyMenu) item.activate();
                    else if (mouse.button === Qt.MiddleButton) item.secondaryActivate();
                    else if (item.hasMenu && root.window) {
                        const p = trayItem.mapToItem(null, 0, trayItem.height);
                        item.display(root.window, p.x, p.y + 6);
                    }
                }
            }
        }
    }
}
