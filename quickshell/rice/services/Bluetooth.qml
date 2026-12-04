pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth as BT

Singleton {
    readonly property var adapter: BT.Bluetooth.defaultAdapter
    readonly property bool enabled: adapter ? adapter.enabled : false
    readonly property var devices: adapter && adapter.devices ? adapter.devices.values : []
    readonly property bool anyConnected: devices.some(d => d.connected)

    // ---- controller pairing: one flow (scan, pair WITH bonding, trust, connect) in
    // ~/.local/bin/rice-pair-controller; it notifies on success or failure.
    property bool scanning: pairer.running
    function startScan() { if (!pairer.running) pairer.running = true; }
    function stopScan() { pairer.running = false; }
    Process {
        id: pairer
        command: [Quickshell.env("HOME") + "/.local/bin/rice-pair-controller", "90"]
    }
}
