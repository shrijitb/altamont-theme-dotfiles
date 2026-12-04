import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Networking
import Quickshell.Services.Pipewire
import Quickshell.Bluetooth as BT
import qs
import qs.components
import qs.services

// Quick settings: toggles, volume/mic, output device, Bluetooth devices.
ColumnLayout {
    id: root
    spacing: 14

    // ---------- toggles ----------
    GridLayout {
        Layout.fillWidth: true
        columns: 2
        columnSpacing: 10
        rowSpacing: 10

        Tile {
            Layout.fillWidth: true
            glyph: Net.wired ? Icons.ethernet : (Networking.wifiEnabled ? Icons.wifi[3] : Icons.wifiOff)
            title: Net.wired ? "Ethernet" : "Wi-Fi"
            sub: Net.label
            on: Net.online
            onClicked: if (!Net.wired) Networking.wifiEnabled = !Networking.wifiEnabled
        }
        Tile {
            Layout.fillWidth: true
            glyph: Bluetooth.enabled ? Icons.bluetooth : Icons.bluetoothOff
            title: "Bluetooth"
            sub: {
                const c = Bluetooth.devices.filter(d => d.connected);
                return !Bluetooth.enabled ? "Off" : (c.length ? c.map(d => d.name).join(", ") : "On");
            }
            on: Bluetooth.enabled
            onClicked: if (Bluetooth.adapter) Bluetooth.adapter.enabled = !Bluetooth.adapter.enabled
        }
        Tile {
            Layout.fillWidth: true
            glyph: ThemeMode.mode === "day" ? Icons.sun : (ThemeMode.mode === "night" ? Icons.moon : Icons.auto)
            title: "Theme"
            sub: ThemeMode.label + (ThemeMode.mode === "auto" ? " · follows the sun" : "")
            on: ThemeMode.mode !== "auto"
            onClicked: ThemeMode.cycle()
        }
        Tile {
            Layout.fillWidth: true
            glyph: Power.profile === "power-saver" ? Icons.leaf : Icons.speedometer
            title: "Power"
            sub: Power.label
            on: Power.profile !== "balanced"
            onClicked: Power.cycle()
        }
        Tile {
            Layout.fillWidth: true
            glyph: Notifs.dnd ? Icons.bellOff : Icons.bell
            title: "Do Not Disturb"
            sub: Notifs.dnd ? "On" : "Off"
            on: Notifs.dnd
            onClicked: Notifs.dnd = !Notifs.dnd
        }
        Tile {
            Layout.fillWidth: true
            glyph: Icons.record
            title: "Record screen"
            sub: Recorder.recording ? "Recording · click to stop" : "Saves to ~/Videos"
            on: Recorder.recording
            onClicked: Recorder.toggle()
        }
    }

    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.hairline }

    // ---------- audio ----------
    Slider {
        Layout.fillWidth: true
        glyph: Audio.muted ? Icons.volMute : Icons.volHigh
        dimmed: Audio.muted
        value: Audio.volume
        onMoved: v => Audio.setVolume(v)
        onGlyphClicked: Audio.toggleMute()
    }
    Slider {
        Layout.fillWidth: true
        glyph: Audio.micMuted ? Icons.micOff : Icons.mic
        dimmed: Audio.micMuted
        value: Audio.micVolume
        onMoved: v => Audio.setMic(v)
        onGlyphClicked: Audio.toggleMic()
    }

    // output device
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 4
        Label { text: "Output"; color: Theme.textMuted; font.pixelSize: 11 }
        Repeater {
            model: Pipewire.nodes.values.filter(n => n.isSink && !n.isStream && n.audio)
            delegate: Rectangle {
                id: sinkRow
                required property var modelData
                readonly property bool current: Pipewire.defaultAudioSink === modelData
                Layout.fillWidth: true
                implicitHeight: 34
                radius: Theme.radiusSmall
                color: current ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20)
                               : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, sinkArea.containsMouse ? 0.06 : 0)
                Label {
                    anchors { verticalCenter: parent.verticalCenter; left: parent.left; leftMargin: 12; right: parent.right; rightMargin: 12 }
                    text: sinkRow.modelData.nickname || sinkRow.modelData.description || sinkRow.modelData.name
                    font.pixelSize: 12
                }
                MouseArea {
                    id: sinkArea
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: Pipewire.preferredDefaultAudioSink = sinkRow.modelData
                }
            }
        }
    }

    // ---------- controller pairing ----------
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 4
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 38
            radius: Theme.radiusSmall
            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, pairArea.containsMouse || Bluetooth.scanning ? 0.26 : 0.14)
            RowLayout {
                anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                Glyph { text: Icons.g(0xF0297); font.pixelSize: 16 }   // gamepad-variant
                Label { text: Bluetooth.scanning ? "Scanning… hold the pad's pair button until it flashes fast" : "Pair controller"; font.pixelSize: 12; Layout.fillWidth: true }
                Label { visible: Bluetooth.scanning; text: "Stop"; color: Theme.textMuted; font.pixelSize: 11 }
            }
            MouseArea {
                id: pairArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Bluetooth.scanning ? Bluetooth.stopScan() : Bluetooth.startScan()
            }
        }
    }

    // ---------- bluetooth devices ----------
    ColumnLayout {
        visible: Bluetooth.enabled && Bluetooth.devices.some(d => d.paired)
        Layout.fillWidth: true
        spacing: 4
        Label { text: "Bluetooth devices"; color: Theme.textMuted; font.pixelSize: 11 }
        Repeater {
            model: Bluetooth.devices.filter(d => d.paired)
            delegate: Rectangle {
                id: devRow
                required property var modelData
                Layout.fillWidth: true
                implicitHeight: 38
                radius: Theme.radiusSmall
                color: devRow.modelData.connected ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20)
                                                  : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, devArea.containsMouse ? 0.06 : 0)
                RowLayout {
                    anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                    Label { text: devRow.modelData.name; font.pixelSize: 12; Layout.fillWidth: true }
                    Label {
                        visible: devRow.modelData.batteryAvailable
                        text: Math.round(devRow.modelData.battery * 100) + "%"
                        color: Theme.textMuted; font.pixelSize: 11
                    }
                    Label {
                        text: devRow.modelData.connected ? "Connected" : "Connect"
                        color: devRow.modelData.connected ? Theme.text : Theme.textMuted; font.pixelSize: 11
                    }
                }
                MouseArea {
                    id: devArea
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: devRow.modelData.connected ? devRow.modelData.disconnect() : devRow.modelData.connect()
                }
            }
        }
    }
}
