import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs
import qs.components
import qs.services

// Volume / mic pop-up: a small glass pill near the bottom of the focused screen.
PanelWindow {
    id: root
    screen: Quickshell.screens.find(s => Hyprland.focusedMonitor && s.name === Hyprland.focusedMonitor.name) ?? Quickshell.screens[0]
    WlrLayershell.namespace: "rice-osd"
    WlrLayershell.layer: WlrLayer.Overlay
    exclusionMode: ExclusionMode.Ignore
    anchors { bottom: true }
    margins { bottom: 90 }
    implicitWidth: 300
    implicitHeight: 64
    color: "transparent"
    visible: shown

    property bool shown: false
    property string kind: "volume"     // volume | mic
    property bool ready: false          // ignore the initial values at startup

    function pop(k) {
        if (!ready) return;
        kind = k;
        shown = true;
        hide.restart();
    }

    Timer { interval: 1500; running: true; onTriggered: root.ready = true }
    Timer { id: hide; interval: 1400; onTriggered: root.shown = false }

    Connections {
        target: Audio
        function onVolumeChanged() { root.pop("volume"); }
        function onMutedChanged() { root.pop("volume"); }
        function onMicMutedChanged() { root.pop("mic"); }
    }

    Glass {
        anchors.fill: parent
        anchors.margins: 6
        radius: height / 2
        RowLayout {
            anchors { fill: parent; leftMargin: 18; rightMargin: 18 }
            spacing: 12
            Glyph {
                text: root.kind === "mic" ? (Audio.micMuted ? Icons.micOff : Icons.mic)
                    : (Audio.muted ? Icons.volMute : (Audio.volume < 0.34 ? Icons.volLow : (Audio.volume < 0.67 ? Icons.volMid : Icons.volHigh)))
                font.pixelSize: 20
            }
            Item {
                Layout.fillWidth: true
                implicitHeight: 8
                Rectangle { anchors.fill: parent; radius: 4; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) }
                Rectangle {
                    readonly property real v: root.kind === "mic" ? (Audio.micMuted ? 0 : Audio.micVolume) : (Audio.muted ? 0 : Audio.volume)
                    width: Math.max(8, parent.width * Math.min(1, v)); height: 8; radius: 4
                    color: Theme.accent
                    Behavior on width { NumberAnimation { duration: 90 } }
                }
            }
            Label {
                text: root.kind === "mic" ? (Audio.micMuted ? "Muted" : Math.round(Audio.micVolume * 100) + "%")
                                          : (Audio.muted ? "Muted" : Math.round(Audio.volume * 100) + "%")
                color: Theme.textMuted
                Layout.preferredWidth: 46
                horizontalAlignment: Text.AlignRight
            }
        }
    }
}
