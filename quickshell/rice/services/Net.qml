pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Networking

Singleton {
    id: root
    readonly property var devices: Networking.devices ? Networking.devices.values : []

    readonly property var wired: devices.find(d => d.type === DeviceType.Wired && d.connected) ?? null
    readonly property var wifiDev: devices.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var wifiNet: {
        if (!wifiDev || !wifiDev.networks) return null;
        return wifiDev.networks.values.find(n => n.connected) ?? null;
    }
    readonly property bool online: wired !== null || wifiNet !== null
    readonly property string label: wired ? "Ethernet" : (wifiNet ? wifiNet.name : "Offline")
    readonly property real strength: wifiNet ? wifiNet.signalStrength : 0
}
