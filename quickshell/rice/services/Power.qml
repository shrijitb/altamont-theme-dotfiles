pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// power-profiles-daemon: power-saver / balanced / performance
Singleton {
    id: root
    property string profile: "balanced"
    readonly property var order: ["power-saver", "balanced", "performance"]
    readonly property string label: profile === "power-saver" ? "Saver" : (profile === "performance" ? "Performance" : "Balanced")

    function cycle() { set(order[(order.indexOf(profile) + 1) % order.length]); }
    function set(p) {
        setter.command = ["powerprofilesctl", "set", p];
        setter.running = true;
    }
    function refresh() { getter.running = true; }

    Process {
        id: getter
        command: ["powerprofilesctl", "get"]
        running: true
        stdout: SplitParser { onRead: line => root.profile = line.trim() }
    }
    Process {
        id: setter
        onExited: root.refresh()
    }
    Timer { interval: 30000; running: true; repeat: true; onTriggered: root.refresh() }
}
